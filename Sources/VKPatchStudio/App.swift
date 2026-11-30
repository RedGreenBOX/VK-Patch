#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PatchCore

@main struct VKPatchStudioApp: App {
    var body: some Scene { WindowGroup("VK Patch Studio") { ContentView().frame(minWidth: 860, minHeight: 640) } }
}
@MainActor final class Model: ObservableObject {
    @Published var input: URL?
    @Published var identity: APKIdentity?
    @Published var selected = Set<Patch>()
    var profile: ApplicationProfile? { identity?.profile }
    var availablePatches: [Patch] { profile?.patches ?? [] }
    @Published var tools = Tools.discover()
    @Published var busy = false
    @Published var step = 0
    @Published var total = 0
    @Published var status = "Выберите исходный APK."
    @Published var report: Report?
    @Published var output: URL?
    @Published var failed = false
    @Published var activity = ""
    @Published var log = ""
    @Published var scanned: Int?
    @Published var matches: Int?
    @Published var startedAt: Date?
    @Published var lastMessageAt: Date?
    @Published var endedAt: Date?

    private func appendLog(_ text: String) {
        log += text.hasSuffix("\n") ? text : text + "\n"
        if log.count > 50_000 { log = String(log.suffix(50_000)) }
    }

    private func accept(_ event: Event) {
        lastMessageAt = Date()
        switch event.kind {
        case .stage:
            step = max(step, event.step); total = event.total
            status = event.message; activity = ""; appendLog(event.message)
        case .activity:
            activity = event.message
            if let n = event.scanned { scanned = n }
            if let n = event.matches { matches = n }
            if event.scanned == nil { appendLog(event.message) }
        case .output:
            appendLog(event.message)
            if let line = event.message.split(separator: "\n").last { activity = String(line) }
        }
    }
    func exportLog() {
        let panel = NSSavePanel(); panel.nameFieldStringValue = "vkpatch-log.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try log.write(to: url, atomically: true, encoding: .utf8) }
        catch { failed = true; status = error.localizedDescription }
    }
    init() {
        Task {
            let result = await Task.detached(priority: .utility) { Pipeline.cleanupStaleWorkspaces() }.value
            if !busy, input == nil, result.removed > 0 {
                status = "Автоочистка: удалено старых рабочих каталогов \(result.removed). Выберите APK."
            }
        }
    }
    func choose() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [UTType(filenameExtension: "apk") ?? .data]; panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        input = url; identity = nil; selected = []; report = nil; output = nil
        step = 0; total = 0; failed = false; activity = ""; log = ""
        scanned = nil; matches = nil; startedAt = nil; endedAt = nil; lastMessageAt = nil
        busy = true; status = "Распознавание APK…"
        Task {
            defer { busy = false }
            do {
                let info = try await Task.detached(priority: .userInitiated) { try APKInspector.identify(url) }.value
                identity = info
                if let profile = info.profile {
                    selected = profile.recommended
                    status = info.knownBuild ? "\(profile.title) распознано. Выберите модификации." :
                        "\(profile.title) распознано. Для этой сборки нужна проверка совместимости."
                } else {
                    failed = true
                    status = info.isSplit ? "Split APK не поддерживается. Выберите полный APK." :
                        "Неподдерживаемое приложение: \(info.package)."
                }
            } catch {
                failed = true; status = error.localizedDescription
            }
        }
    }
    func start(analysis: Bool) {
        guard let input, profile != nil, !busy, !selected.isEmpty else { return }
        var destination: URL? = nil
        if !analysis {
            let panel = NSSavePanel(); panel.allowedContentTypes = [UTType(filenameExtension: "apk") ?? .data]; panel.nameFieldStringValue = input.deletingPathExtension().lastPathComponent + "-patched.apk"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            destination = url
        }
        let settings = tools, patches = selected, target = destination
        busy = true; failed = false; step = 0; total = Pipeline.totalStages(analysis: analysis); report = nil; output = nil; status = "Запуск…"
        activity = ""; log = ""; scanned = nil; matches = nil
        startedAt = Date(); lastMessageAt = Date(); endedAt = nil
        let (events, continuation) = AsyncStream<Event>.makeStream()
        let consumer = Task { for await event in events { accept(event) } }
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    defer { continuation.finish() }
                    return try Pipeline.run(input: input, output: target, selected: patches, tools: settings) { event in
                        continuation.yield(event)
                    }
                }.value
                await consumer.value
                report = result
                if analysis { status = "Анализ завершён. APK не изменён." }
                else if !result.canApply { status = "Совместимость не подтверждена для всех выбранных правил. APK не создан; проверьте отчёт." }
                else { output = target; status = "APK собран, подписан и проверен." }
                if (analysis || result.canApply) && step < total {
                    status += " Очистка не завершена полностью."
                }
            } catch { await consumer.value; failed = true; status = error.localizedDescription; appendLog(status) }
            endedAt = Date(); busy = false
        }
    }
    func exportReport() {
        guard let report else { return }
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "vkpatch-report.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; try encoder.encode(report).write(to: url, options: .atomic) }
        catch { failed = true; status = error.localizedDescription }
    }
}
struct ContentView: View {
    @StateObject private var model = Model()
    @State private var showTools = false

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 22).padding(.vertical, 16)
            Divider()
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 12) {
                    sourceCard
                    patchCard
                }.frame(width: 350)
                VStack(spacing: 12) {
                    journalCard
                    reportCard
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            bottomPanel
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $showTools) { toolsSheet }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 42, height: 42)
                .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text("VK Patch Studio").font(.title2.bold())
                Text("Локальная модификация Android APK").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { showTools = true } label: { Label("Инструменты", systemImage: "gearshape") }
                .disabled(model.busy)
        }
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Исходное приложение", systemImage: "doc.zipper").font(.headline)
            if let info = model.identity {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: info.profile == nil ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(info.profile == nil ? Color.orange : Color.green)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(info.profile?.title ?? (info.isSplit ? "Split APK" : "Не поддерживается"))
                            .font(.subheadline.weight(.semibold))
                        Text("Версия \(info.versionName ?? "—") · Сборка \(info.versionCode ?? "—")")
                            .font(.caption).monospacedDigit()
                        Text(info.package).font(.caption2).foregroundStyle(.secondary).textSelection(.enabled)
                        if info.profile != nil && !info.knownBuild {
                            Text("Неизвестная сборка: нужна проверка совместимости.")
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            Text(model.input?.lastPathComponent ?? "APK не выбран")
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            Button { model.choose() } label: {
                Label("Выбрать APK…", systemImage: "folder").frame(maxWidth: .infinity)
            }.disabled(model.busy)
        }.padding(14).modifier(PanelStyle())
    }

    private var patchCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Модификации").font(.headline)
                Spacer()
                Text("\(model.selected.count) / \(model.availablePatches.count)")
                    .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button("Все") { model.selected = Set(model.availablePatches) }
                Button("Рекомендуемые") { model.selected = model.profile?.recommended ?? [] }
                Button("Снять") { model.selected.removeAll() }
                Spacer(minLength: 0)
            }.controlSize(.small).disabled(model.busy || model.profile == nil)
            Divider()
            if model.availablePatches.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checklist").font(.system(size: 26)).foregroundStyle(.secondary)
                    Text("Выберите поддерживаемый APK").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(model.availablePatches) { patch in
                            Toggle(isOn: Binding(get: { model.selected.contains(patch) }, set: { enabled in
                                if enabled { model.selected.insert(patch) } else { model.selected.remove(patch) }
                            })) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(patch.title).font(.subheadline.weight(.medium))
                                    Text(patch.detail).font(.caption).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.toggleStyle(.checkbox)
                        }
                    }.padding(.vertical, 2)
                }.disabled(model.busy)
            }
            Text("Патчи экспериментальные. Совместимость проверяется перед сборкой.")
                .font(.caption2).foregroundStyle(.secondary)
        }.padding(14).frame(maxHeight: .infinity).modifier(PanelStyle())
    }

    private var journalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Журнал выполнения", systemImage: "terminal").font(.headline)
                Spacer()
                if model.busy {
                    ProgressView().controlSize(.small)
                }
                Button { model.exportLog() } label: { Label("Сохранить", systemImage: "square.and.arrow.down") }
                    .controlSize(.small).disabled(model.log.isEmpty)
            }
            if !model.activity.isEmpty {
                Text(model.activity).font(.caption).lineLimit(2)
                    .truncationMode(.middle).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.log.isEmpty ? "Здесь появится ход выполнения операции." : model.log)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(model.log.isEmpty ? Color.secondary : Color.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(height: 1).id("journal-end")
                    }.padding(10)
                }
                .onChange(of: model.log) { _ in proxy.scrollTo("journal-end", anchor: .bottom) }
            }
            .frame(minHeight: 90, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.15)))
        }.padding(14).frame(maxHeight: .infinity).modifier(PanelStyle())
    }

    private var reportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Совместимость", systemImage: "checkmark.shield").font(.headline)
                Spacer()
                Button { model.exportReport() } label: { Label("Отчёт", systemImage: "square.and.arrow.down") }
                    .controlSize(.small).disabled(model.report == nil || model.busy)
            }
            if let report = model.report {
                HStack {
                    Label(report.canApply ? "Проверка пройдена" : "Неполное совпадение",
                          systemImage: report.canApply ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(report.canApply ? Color.green : Color.orange)
                    Spacer()
                    Text("\(report.hits.count) совпадений").font(.caption).monospacedDigit()
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(report.compatibility) { item in
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.status).font(.caption).foregroundStyle(.secondary)
                                    if item.candidateCount > 0 { Text("Кандидатов: \(item.candidateCount)").font(.caption) }
                                    ForEach(item.missingRules, id: \.self) { rule in Text("Нет: \(rule)").font(.caption2).textSelection(.enabled) }
                                    ForEach(item.ambiguousRules, id: \.self) { rule in Text("Дубликат: \(rule)").font(.caption2).textSelection(.enabled) }
                                    ForEach(item.unexpectedRules, id: \.self) { rule in Text("Неожиданно: \(rule)").font(.caption2).textSelection(.enabled) }
                                    ForEach(Array(report.hits.filter { $0.patch == item.patch }.enumerated()), id: \.offset) { _, hit in
                                        Text("\(hit.file): \(hit.target)").font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            } label: {
                                HStack {
                                    Text(item.patch.title).font(.caption)
                                    Spacer()
                                    Text("\(item.matched)/\(item.expected)").monospacedDigit().font(.caption.weight(.medium))
                                        .foregroundStyle(item.ready ? Color.green : Color.orange)
                                }
                            }
                        }
                    }.padding(.trailing, 4)
                }
            } else {
                Text("После анализа здесь появится результат проверки выбранных правил.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }.padding(14).frame(minHeight: 112, idealHeight: 160, maxHeight: 220).modifier(PanelStyle())
    }

    private var progressColor: Color {
        if model.failed { return .red }
        if model.total > 0 && model.step == model.total { return .green }
        if !model.busy && model.total > 0 && model.step < model.total { return .orange }
        return .accentColor
    }

    private var bottomPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button("Только анализ") { model.start(analysis: true) }
                    .disabled(model.busy || model.profile == nil || model.selected.isEmpty)
                Button { model.start(analysis: false) } label: { Label("Модифицировать APK", systemImage: "hammer") }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.busy || model.profile == nil || model.selected.isEmpty)
                Spacer()
                if let output = model.output {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([output]) } label: {
                        Label("Показать APK", systemImage: "folder")
                    }
                }
            }
            Divider()
            Text(model.status)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(model.failed ? Color.red : Color.primary)
                .lineLimit(3).textSelection(.enabled)
            if model.total > 0 {
                let done = min(max(model.step, 0), model.total)
                let percent = done * 100 / model.total
                HStack {
                    Text("Выполнено \(done) из \(model.total)").font(.caption.weight(.semibold))
                    Spacer()
                    if model.busy && done < model.total { Text("Этап \(done + 1) из \(model.total)").font(.caption).foregroundStyle(.secondary) }
                    Text("\(percent)%").font(.subheadline.weight(.semibold)).foregroundStyle(progressColor)
                }.monospacedDigit()
                ProgressView(value: Double(done), total: Double(model.total))
                    .tint(progressColor)
                    .accessibilityLabel("Выполнено этапов")
                    .accessibilityValue("\(done) из \(model.total)")
                HStack {
                    Text("Осталось: \(model.total - done)")
                    if let scanned = model.scanned {
                        Text("·  Файлов: \(scanned)  ·  Совпадений: \(model.matches ?? 0)")
                    }
                    Spacer()
                    elapsedView
                }.font(.caption).foregroundStyle(.secondary).monospacedDigit()
            } else if model.busy {
                ProgressView().progressViewStyle(.linear)
            } else {
                ProgressView(value: 0, total: 1).tint(.secondary)
                Text("Ожидание запуска").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 22).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial)
    }

    @ViewBuilder private var elapsedView: some View {
        if let start = model.startedAt {
            TimelineView(.periodic(from: start, by: 1)) { context in
                let end = model.endedAt ?? context.date
                let seconds = max(0, Int(end.timeIntervalSince(start)))
                let silent = max(0, Int(end.timeIntervalSince(model.lastMessageAt ?? start)))
                Text(model.busy ? "\(seconds / 60)м \(seconds % 60)с · вывод \(silent)с назад" : "\(seconds / 60)м \(seconds % 60)с")
            }
        }
    }

    private var toolsSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Пути к инструментам").font(.title2.bold())
            TextField("apktool", text: $model.tools.apktool)
            TextField("zipalign", text: $model.tools.zipalign)
            TextField("apksigner", text: $model.tools.apksigner)
            TextField("keytool", text: $model.tools.keytool)
            HStack {
                Button("Автопоиск") { model.tools = Tools.discover() }
                Spacer()
                Button("Готово") { showTools = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 600)
    }
}

private struct PanelStyle: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.13)))
    }
}

#else
import Foundation
@main struct UnsupportedPlatform { static func main() { print("GUI доступен на macOS 13 или новее. Для проверки ядра: swift test") } }
#endif
