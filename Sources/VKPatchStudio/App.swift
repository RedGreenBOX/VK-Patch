#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PatchCore

@main @MainActor struct VKPatchStudioApp: App {
    @StateObject private var model = Model()
    var body: some Scene {
        Window("VK Patch Studio", id: "main") {
            ContentView(model: model).frame(minWidth: 720, minHeight: 650)
                .preferredColorScheme(model.preferences.appearance.scheme)
        }
        Settings {
            StudioSettingsView(model: model)
                .preferredColorScheme(model.preferences.appearance.scheme)
        }
    }
}
@MainActor final class Model: ObservableObject {
    @Published var input: URL?
    @Published var identity: APKIdentity?
    @Published var selected = Set<Patch>()
    var profile: ApplicationProfile? { identity?.profile }
    var availablePatches: [Patch] { profile?.patches ?? [] }
    @Published var preferences = StudioPreferences.load() {
        didSet { preferences.save() }
    }
    var tools: Tools { preferences.tools }
    @Published var checkingTools = false
    @Published var toolChecks: [ToolCheck] = []
    @Published var toolCheckError: String?
    @Published var aapt2Check: AAPT2Check?
    func diagnoseAAPT2() {
        guard !busy, !checkingTools else { return }
        let snapshot = tools
        checkingTools = true
        aapt2Check = nil
        Task {
            let result = await Task.detached(priority: .utility) { Pipeline.checkAAPT2(tools: snapshot) }.value
            aapt2Check = result
            checkingTools = false
        }
    }
    func diagnoseTools() {
        guard !busy, !checkingTools else { return }
        let snapshot = tools
        checkingTools = true; toolChecks = []; toolCheckError = nil
        let (events, continuation) = AsyncStream<ToolCheck>.makeStream()
        Task {
            let consumer = Task { for await check in events { toolChecks.append(check) } }
            do {
                try await Task.detached(priority: .utility) {
                    defer { continuation.finish() }
                    try Pipeline.diagnose(tools: snapshot) { continuation.yield($0) }
                }.value
            } catch { toolCheckError = error.localizedDescription }
            await consumer.value
            checkingTools = false
        }
    }
    func resetToolChecks() {
        toolChecks = []; toolCheckError = nil; aapt2Check = nil
    }
    @Published var busy = false
    @Published var step = 0
    @Published var total = 0
    @Published var status = "Выберите исходный APK."
    @Published var report: Report?
    @Published var output: URL?
    @Published var failed = false
    @Published var activity = ""
    @Published var operationJournal = OperationJournal()
    @Published var scanned: Int?
    @Published var matches: Int?
    @Published var startedAt: Date?
    @Published var lastMessageAt: Date?
    @Published var endedAt: Date?

    private func appendLog(_ text: String, level: JournalLine.Level = .info) {
        operationJournal.append(text, level: level)
    }

    private func accept(_ event: Event) {
        lastMessageAt = Date()
        switch event.kind {
        case .stage:
            step = max(step, event.step); total = event.total
            status = event.message; activity = ""; appendLog(event.message, level: event.step == event.total ? .success : .stage)
        case .activity:
            activity = event.message
            if let n = event.scanned { scanned = n }
            if let n = event.matches { matches = n }
            appendLog(event.message)
        case .output:
            appendLog(event.message)
            if let line = event.message.split(separator: "\n").last { activity = String(line) }
        }
    }
    func exportLog() {
        let panel = NSSavePanel(); panel.nameFieldStringValue = "vkpatch-log.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try operationJournal.text.write(to: url, atomically: true, encoding: .utf8) }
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
        load(url)
    }
    func load(_ url: URL) {
        guard !busy, !checkingTools else { return }
        input = url; identity = nil; selected = []; report = nil; output = nil
        step = 0; total = 0; failed = false; activity = ""; operationJournal = OperationJournal()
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
    func start(analysis: Bool, chooseDestination: Bool = false, compatibleOnly: Bool = false) {
        guard let input, profile != nil, !busy, !checkingTools, !selected.isEmpty else { return }
        var destination: URL? = nil
        if !analysis {
            let suggested = OutputNaming.next(to: input)
            if !chooseDestination, preferences.destination == .besideSource, let suggested,
               FileManager.default.isWritableFile(atPath: suggested.deletingLastPathComponent().path) {
                destination = suggested
            } else {
                let panel = NSSavePanel()
                panel.allowedContentTypes = [UTType(filenameExtension: "apk") ?? .data]
                panel.directoryURL = input.deletingLastPathComponent()
                panel.nameFieldStringValue = suggested?.lastPathComponent ?? input.deletingPathExtension().lastPathComponent + "-patched.apk"
                guard panel.runModal() == .OK, let url = panel.url else { return }
                destination = url
            }
        }
        let settings = tools, patches = selected, target = destination
        let workers: Int? = preferences.workers == 0 ? nil : preferences.workers
        let revealResult = preferences.revealResult
        busy = true; failed = false; step = 0; total = Pipeline.totalStages(analysis: analysis); report = nil; output = nil; status = "Запуск…"
        activity = ""; operationJournal = OperationJournal(); scanned = nil; matches = nil
        if let target { appendLog("Результат: " + target.path) }
        startedAt = Date(); lastMessageAt = Date(); endedAt = nil
        let (events, continuation) = AsyncStream<Event>.makeStream()
        let consumer = Task { for await event in events { accept(event) } }
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    defer { continuation.finish() }
                    return try Pipeline.run(input: input, output: target, selected: patches, tools: settings, compatibleOnly: compatibleOnly, scanWorkers: workers) { event in
                        continuation.yield(event)
                    }
                }.value
                await consumer.value
                report = result
                if analysis { status = "Анализ завершён. APK не изменён." }
                else if !result.canPublish { status = "APK не создан: \(result.compatiblePatches.count) из \(result.selected.count) категорий совместимы. Подробности в журнале." }
                else {
                    output = target
                    if revealResult, let target { NSWorkspace.shared.activateFileViewerSelecting([target]) }
                    status = result.excludedPatches.isEmpty ? "APK собран, подписан и проверен." :
                        "APK собран частично: \(result.appliedPatches?.count ?? 0)/\(result.selected.count) категорий. Исключено: \(result.excludedPatches.count)."
                }
                if (analysis || result.canPublish) && step < total {
                    status += " Очистка не завершена полностью."
                }
            } catch { await consumer.value; failed = true; status = error.localizedDescription; appendLog(status, level: .error) }
            if !failed { appendLog(status, level: step == total && (analysis || output != nil) ? .success : .warning) }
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
    @ObservedObject var model: Model
    @State private var showTools = false
    @State private var showPatches = false
    @State private var showReport = false
    @State private var dropTarget = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var ready: Bool { model.profile != nil && !model.selected.isEmpty && !model.busy && !model.checkingTools }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 24).padding(.vertical, 16)
            Divider()
            VStack(spacing: 14) {
                source
                if model.profile != nil { presets.transition(.opacity.combined(with: .offset(y: 6))) }
                journal
                if model.report != nil || model.output != nil { result.transition(.opacity.combined(with: .offset(y: 6))) }
            }
            .padding(22)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .background { StudioBackdrop() }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: model.profile != nil)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: model.report != nil)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: dropTarget)
        .sheet(isPresented: $showTools) { StudioSettingsView(model: model, isSheet: true) }
        .sheet(isPresented: $showPatches) { patchesSheet }
        .sheet(isPresented: $showReport) { reportSheet }
    }

    private var header: some View {
        HStack(spacing: 12) {
            StudioGlyph(symbol: "checkmark.shield.fill", size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text("VK Patch Studio").font(.title2.bold())
                Text("ВКонтакте и VK Видео").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            LiveIndicator(active: model.busy)
            if #available(macOS 14.0, *) {
                SettingsLink { Image(systemName: "gearshape").font(.system(size: 16, weight: .medium)) }
                    .help("Настройки").accessibilityLabel("Настройки")
            } else {
                Button { showTools = true } label: { Image(systemName: "gearshape").font(.system(size: 16, weight: .medium)) }
                    .help("Настройки").accessibilityLabel("Настройки")
            }
        }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let info = model.identity {
                HStack(spacing: 14) {
                    StudioGlyph(symbol: info.profile == nil ? "exclamationmark.triangle.fill" : info.profile == .video ? "play.rectangle.fill" : "bubble.left.and.bubble.right.fill",
                                color: info.profile == nil ? .orange : info.profile == .video ? StudioPalette.violet : StudioPalette.blue, size: 54)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(info.profile?.title ?? (info.isSplit ? "Split APK" : "Неподдерживаемый APK"))
                            .font(.title3.weight(.semibold))
                        Text("Версия \(info.versionName ?? "—") · Сборка \(info.versionCode ?? "—")")
                            .font(.caption).foregroundStyle(.secondary)
                        Text(model.input?.lastPathComponent ?? info.package)
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 4)
                    Button("Заменить…") { model.choose() }.disabled(model.busy)
                }
                if info.profile != nil && !info.knownBuild {
                    Label("Новая сборка: совместимость будет проверена перед обработкой.", systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.orange)
                }
            } else {
                HStack(spacing: 14) {
                    StudioGlyph(symbol: "arrow.down.doc.fill", color: StudioPalette.cyan, size: 54)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(model.busy ? "Распознавание APK…" : "Выберите или перетащите APK")
                            .font(.title3.weight(.semibold))
                        Text("Приложение и доступные патчи определяются автоматически.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Button("Выбрать APK…") { model.choose() }
                        .buttonStyle(StudioPrimaryStyle()).disabled(model.busy)
                }
            }
        }
        .padding(16).modifier(GlassPanel())
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(dropTarget ? Color.accentColor : Color.clear, lineWidth: 2))
        .dropDestination(for: URL.self) { urls, _ in
            guard !model.busy, urls.count == 1, let url = urls.first, url.isFileURL,
                  url.pathExtension.lowercased() == "apk" else { return false }
            model.load(url)
            return true
        } isTargeted: { dropTarget = $0 && !model.busy }
    }

    private var presets: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Модификации").font(.headline)
                Spacer()
                Text("\(model.selected.count) из \(model.availablePatches.count) выбрано")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            HStack(spacing: 8) {
                preset("Рекомендуемые", icon: "checkmark.shield",
                       detail: "Подбор для этого приложения",
                       active: model.selected == model.profile?.recommended) {
                    model.selected = model.profile?.recommended ?? []
                }
                preset("Все патчи", icon: "square.stack.3d.up",
                       detail: "Расширенная обработка",
                       active: model.selected == Set(model.availablePatches)) {
                    model.selected = Set(model.availablePatches)
                }
                preset("Настроить", icon: "slider.horizontal.3",
                       detail: "Выбор отдельных правил",
                       active: model.selected != model.profile?.recommended && model.selected != Set(model.availablePatches)) {
                    showPatches = true
                }
            }.disabled(model.busy)
        }.padding(14).modifier(GlassPanel())
    }

    private func preset(_ title: String, icon: String, detail: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    StudioGlyph(symbol: icon, color: active ? StudioPalette.blue : StudioPalette.violet, size: 32)
                    Spacer(minLength: 0)
                    if active { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                }
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                .background(active ? Color.accentColor.opacity(0.08) : Color.secondary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(active ? StudioPalette.blue.opacity(0.72) : Color.secondary.opacity(0.13), lineWidth: active ? 1.5 : 1))
        }.buttonStyle(.plain)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: active)
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Image(systemName: "terminal.fill").foregroundStyle(StudioPalette.blue)
                Text("Журнал выполнения").font(.headline)
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Text("\(model.operationJournal.lines.count) строк").font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                Button { model.exportLog() } label: { Image(systemName: "square.and.arrow.down") }
                    .help("Сохранить полный журнал").accessibilityLabel("Сохранить полный журнал").disabled(model.operationJournal.lines.isEmpty)
            }
            if !model.activity.isEmpty {
                Text(model.activity).font(.caption).lineLimit(2).truncationMode(.middle)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            StudioJournalView(lines: model.operationJournal.lines, follow: $model.preferences.followJournal,
                              animate: model.preferences.animateJournal, showTimestamps: model.preferences.journalTimestamps)
            .frame(minHeight: 75, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.12)))
        }.padding(14).frame(maxHeight: .infinity).modifier(GlassPanel())
    }

    private var result: some View {
        HStack(spacing: 10) {
            StudioGlyph(symbol: model.output != nil ? "checkmark" : "doc.text.magnifyingglass",
                        color: model.output != nil && model.report?.excludedPatches.isEmpty != false ? .green : .orange, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(model.output != nil ? (model.report?.excludedPatches.isEmpty == false ? "APK готов с частью патчей" : "APK готов") : model.report?.canApply == true ? "Совместимость подтверждена" : "Требуется проверка")
                    .font(.subheadline.weight(.semibold))
                if let output = model.output {
                    Text(output.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else if let report = model.report {
                    Text("\(report.hits.count) совпадений · \(report.compatiblePatches.count) из \(report.selected.count) категорий")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Button("Подробности") { showReport = true }.disabled(model.report == nil || model.busy)
            if let report = model.report, model.output == nil, !report.canApply,
               !report.compatiblePatches.isEmpty, Set(report.selected) == model.selected {
                Button("Только совместимые") { model.start(analysis: false, compatibleOnly: true) }
                    .disabled(model.busy).help("Исключить неполные категории, повторно проверить и собрать APK")
            }
            if let output = model.output {
                Button("Показать APK") { NSWorkspace.shared.activateFileViewerSelecting([output]) }
                    .buttonStyle(.borderedProminent)
            }
        }.padding(12).modifier(GlassPanel())
    }

    private var progressColor: Color {
        if model.failed { return .red }
        if model.total > 0 && model.step == model.total { return .green }
        if !model.busy && model.total > 0 && model.step < model.total { return .orange }
        return StudioPalette.blue
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.status).font(.subheadline.weight(.medium))
                        .foregroundStyle(model.failed ? Color.red : Color.primary)
                        .lineLimit(2).textSelection(.enabled)
                    if model.total == 0 && !model.busy {
                        Text(model.preferences.destination == .besideSource ? "Готовый APK сохраняется рядом с исходным, без перезаписи." : "Перед сборкой будет предложено выбрать место сохранения.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Menu {
                    Button("Только анализ") { model.start(analysis: true) }
                    Button("Применить только совместимые категории") { model.start(analysis: false, compatibleOnly: true) }
                    Button("Сохранить APK в другом месте…") { model.start(analysis: false, chooseDestination: true) }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).fixedSize().disabled(!ready)
                    .help("Дополнительные действия")
                Button {
                    model.start(analysis: false)
                } label: {
                    Label(model.busy ? "Обработка…" : "Модифицировать APK", systemImage: "wand.and.stars")
                        .padding(.horizontal, 7).padding(.vertical, 4)
                }.buttonStyle(StudioPrimaryStyle()).disabled(!ready)
            }
            if model.total > 0 {
                let done = min(max(model.step, 0), model.total)
                HStack {
                    Text("Выполнено \(done) из \(model.total)").font(.caption.weight(.semibold))
                    Text("·  Осталось \(model.total - done)").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(done * 100 / model.total)%").font(.subheadline.weight(.semibold)).foregroundStyle(progressColor)
                }.monospacedDigit()
                StageTrack(done: done, total: model.total, active: model.busy, tint: progressColor)
                HStack {
                    if let scanned = model.scanned {
                        Text("Файлов: \(scanned) · Совпадений: \(model.matches ?? 0)")
                    } else if model.busy && done < model.total { Text("Этап \(done + 1) из \(model.total)") }
                    Spacer()
                    elapsedView
                }.font(.caption).foregroundStyle(.secondary).monospacedDigit()
            } else if model.busy {
                ProgressView().progressViewStyle(.linear)
            } else {
                StageTrack(done: 0, total: 8, active: false, tint: .secondary)
            }
        }.padding(.horizontal, 24).padding(.vertical, 14)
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

    private var patchesSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Выбор модификаций").font(.title2.bold())
                Spacer()
                Text("\(model.selected.count) / \(model.availablePatches.count)").monospacedDigit().foregroundStyle(.secondary)
            }
            HStack {
                Button("Все") { model.selected = Set(model.availablePatches) }
                Button("Рекомендуемые") { model.selected = model.profile?.recommended ?? [] }
                Button("Снять все") { model.selected.removeAll() }
                Spacer()
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(model.availablePatches) { patch in
                        Toggle(isOn: Binding(get: { model.selected.contains(patch) }, set: { enabled in
                            if enabled { model.selected.insert(patch) } else { model.selected.remove(patch) }
                        })) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(patch.title).font(.subheadline.weight(.medium))
                                Text(patch.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.toggleStyle(.checkbox)
                    }
                }.padding(4)
            }.frame(height: 340)
            HStack {
                Text("Патчи экспериментальные. Строгая проверка обязательна.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Готово") { showPatches = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 620)
    }

    private var reportSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Отчёт совместимости").font(.title2.bold())
            if let report = model.report {
                Text("\(report.hits.count) совпадений · \(report.scannedFiles) файлов · \(report.skippedFiles) пропущено")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                if let applied = report.appliedPatches {
                    Text("Применено: \(applied.count)/\(report.selected.count) · Исключено: \(report.excludedPatches.count)")
                        .font(.caption).foregroundStyle(report.excludedPatches.isEmpty ? Color.secondary : Color.orange)
                    if !report.excludedPatches.isEmpty {
                        Text(report.excludedPatches.map(\.title).joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(report.compatibility) { item in
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.status).font(.caption).foregroundStyle(.secondary)
                                    if item.candidateCount > 0 { Text("Кандидатов: \(item.candidateCount)").font(.caption) }
                                    ForEach(item.missingRules, id: \.self) { Text("Нет: \($0)").font(.caption2).textSelection(.enabled) }
                                    ForEach(item.ambiguousRules, id: \.self) { Text("Дубликат: \($0)").font(.caption2).textSelection(.enabled) }
                                    ForEach(item.unexpectedRules, id: \.self) { Text("Неожиданно: \($0)").font(.caption2).textSelection(.enabled) }
                                    ForEach(Array(report.hits.filter { $0.patch == item.patch }.enumerated()), id: \.offset) { _, hit in
                                        Text("\(hit.file): \(hit.target)").font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            } label: {
                                HStack {
                                    Text(item.patch.title)
                                    Spacer()
                                    Text("\(item.matched)/\(item.expected)").monospacedDigit()
                                        .foregroundStyle(item.ready ? Color.green : Color.orange)
                                }.font(.subheadline)
                            }
                        }
                    }.padding(4)
                }.frame(height: 340)
            }
            HStack {
                Button("Сохранить JSON…") { model.exportReport() }
                Spacer()
                Button("Закрыть") { showReport = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 660)
    }


}


#else
import Foundation
@main struct UnsupportedPlatform { static func main() { print("GUI доступен на macOS 13 или новее. Для проверки ядра: swift test") } }
#endif
