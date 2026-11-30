#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PatchCore

@main struct VKPatchStudioApp: App {
    var body: some Scene { WindowGroup("VK Patch Studio") { ContentView().frame(minWidth: 760, minHeight: 680) } }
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
        busy = true; failed = false; step = 0; total = analysis ? 2 : 7; report = nil; output = nil; status = "Запуск…"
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
                if analysis { step = 2; status = "Анализ завершён. APK не изменён." }
                else if !result.canApply { step = 2; status = "Совместимость не подтверждена для всех выбранных правил. APK не создан; проверьте отчёт." }
                else { step = 7; output = target; status = "APK собран, подписан и проверен." }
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
    @State private var showLog = true
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { VStack(alignment: .leading) { Text("VK Patch Studio").font(.largeTitle.bold()); Text("Локальный модификатор Android APK").foregroundStyle(.secondary) }; Spacer(); Button("Инструменты") { showTools.toggle() }.disabled(model.busy) }
            GroupBox("Исходное приложение") { HStack { Image(systemName: "shippingbox").font(.title2); Text(model.input?.lastPathComponent ?? "APK не выбран").lineLimit(1).truncationMode(.middle); Spacer(); Button("Выбрать APK…") { model.choose() }.disabled(model.busy) }.padding(8) }.frame(maxWidth: .infinity)
            if let info = model.identity {
                GroupBox("Распознанное приложение") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(info.profile?.title ?? (info.isSplit ? "Split APK" : "Неподдерживаемое приложение"))
                            .font(.headline)
                        Text("\(info.package) · Версия \(info.versionName ?? "не определена") · Сборка \(info.versionCode ?? "не определена")")
                            .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        if info.profile != nil && !info.knownBuild {
                            Text("Сборка не исследована; требуется структурная проверка.").font(.caption).foregroundStyle(.secondary)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                }
            }
            GroupBox("Модификации и приватность (экспериментальные)") {
                ScrollView { VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.availablePatches) { patch in
                        Toggle(isOn: Binding(get: { model.selected.contains(patch) }, set: { enabled in if enabled { model.selected.insert(patch) } else { model.selected.remove(patch) } })) { VStack(alignment: .leading, spacing: 2) { Text(patch.title); Text(patch.detail).font(.caption).foregroundStyle(.secondary) } }.toggleStyle(.checkbox)
                    }
                    HStack { Button("Выбрать все") { model.selected = Set(model.availablePatches) }; Button("Снять все") { model.selected.removeAll() }; Spacer(); Text("Выбрано: \(model.selected.count) из \(model.availablePatches.count)").foregroundStyle(.secondary) }
                }.padding(8) }.frame(maxHeight: model.busy ? 150 : 260).disabled(model.busy || model.profile == nil)
            }
            HStack { Button("Только анализ") { model.start(analysis: true) }; Button("Модифицировать APK…") { model.start(analysis: false) }.buttonStyle(.borderedProminent); Spacer(); if model.busy { ProgressView().controlSize(.small) } }.disabled(model.busy || model.profile == nil || model.selected.isEmpty)
            if model.total > 0 { ProgressView(value: Double(model.step), total: Double(model.total)); Text("Всего: \(model.total) · Сделано: \(model.step) · Осталось: \(max(0, model.total-model.step))").font(.caption).foregroundStyle(.secondary) }
            Text(model.status).foregroundColor(model.failed ? .red : .primary).textSelection(.enabled).lineLimit(5)
            if let start = model.startedAt {
                GroupBox("Выполнение") {
                    VStack(alignment: .leading, spacing: 6) {
                        TimelineView(.periodic(from: start, by: 1)) { context in
                            let end = model.endedAt ?? context.date
                            let seconds = max(0, Int(end.timeIntervalSince(start)))
                            let silent = max(0, Int(end.timeIntervalSince(model.lastMessageAt ?? start)))
                            HStack {
                                Text("Прошло: \(seconds / 60) мин \(seconds % 60) с").monospacedDigit()
                                Spacer()
                                if model.busy { Text("Последнее сообщение: \(silent) с назад").monospacedDigit() }
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                        if !model.activity.isEmpty { Text(model.activity).lineLimit(2).truncationMode(.middle).textSelection(.enabled) }
                        if let scanned = model.scanned { Text("Проверено файлов: \(scanned) · Совпадений: \(model.matches ?? 0)").font(.caption).monospacedDigit() }
                        HStack {
                            Toggle("Журнал", isOn: $showLog)
                            Spacer()
                            Button("Сохранить журнал…") { model.exportLog() }.disabled(model.log.isEmpty)
                        }
                        if showLog {
                            ScrollViewReader { proxy in
                                ScrollView {
                                    VStack(alignment: .leading) {
                                        Text(model.log.isEmpty ? "Ожидание вывода инструмента…" : model.log)
                                            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Color.clear.frame(height: 1).id("end")
                                    }
                                }.frame(height: 100)
                                    .onChange(of: model.log) { _ in proxy.scrollTo("end", anchor: .bottom) }
                            }
                        }
                    }.padding(4)
                }
            }
            GroupBox("Отчёт") {
                ScrollView { VStack(alignment: .leading, spacing: 6) {
                    if let report = model.report {
                        Text("Версия: \(report.versionName ?? "не определена") · Код: \(report.versionCode ?? "не определён")")
                        Text("Проверено файлов: \(report.scannedFiles) · Пропущено: \(report.skippedFiles)")
                        Text("Структурная проверка: \(report.canApply ? "пройдена" : "не пройдена")").foregroundColor(report.canApply ? .primary : .orange)
                        ForEach(report.compatibility) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(item.patch.title): \(item.matched)/\(item.expected) · \(item.status)").foregroundColor(item.ready ? .primary : .orange)
                                if item.candidateCount > 0 { Text("Непроверенных кандидатов: \(item.candidateCount)").font(.caption).foregroundStyle(.secondary) }
                                ForEach(item.missingRules, id: \.self) { rule in Text("Нет: \(rule)").font(.caption).textSelection(.enabled) }
                                ForEach(item.ambiguousRules, id: \.self) { rule in Text("Дубликат: \(rule)").font(.caption).textSelection(.enabled) }
                                ForEach(item.unexpectedRules, id: \.self) { rule in Text("Неожиданное правило: \(rule)").font(.caption).textSelection(.enabled) }
                            }
                        }
                        if !report.candidates.isEmpty { Text("Кандидаты не применяются: \(report.candidates.count)").foregroundStyle(.secondary) }
                        ForEach(Array(report.hits.enumerated()), id: \.offset) { _, hit in Text("\(hit.file): \(hit.target)").font(.system(.caption, design: .monospaced)).textSelection(.enabled) }
                    } else { Text("Здесь появятся совпадения. Их наличие не доказывает устранение рекламы.").foregroundStyle(.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6) }.frame(minHeight: 100)
            }
            HStack { Button("Сохранить отчёт…") { model.exportReport() }.disabled(model.report == nil || model.busy); if let output = model.output { Button("Показать APK в Finder") { NSWorkspace.shared.activateFileViewerSelecting([output]) } }; Spacer() }
        }.padding(24).sheet(isPresented: $showTools) { VStack(alignment: .leading, spacing: 12) { Text("Пути к инструментам").font(.title2.bold()); TextField("apktool", text: $model.tools.apktool); TextField("zipalign", text: $model.tools.zipalign); TextField("apksigner", text: $model.tools.apksigner); TextField("keytool", text: $model.tools.keytool); HStack { Button("Автопоиск") { model.tools = Tools.discover() }; Spacer(); Button("Готово") { showTools = false }.keyboardShortcut(.defaultAction) } }.padding(24).frame(width: 600) }
    }
}
#else
import Foundation
@main struct UnsupportedPlatform { static func main() { print("GUI доступен на macOS 13 или новее. Для проверки ядра: swift test") } }
#endif
