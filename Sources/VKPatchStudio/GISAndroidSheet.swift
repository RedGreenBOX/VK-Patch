#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PatchCore

struct GISAndroidSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var adb = Self.findADB()
    @State private var devices: [GISAndroidDevice] = []
    @State private var serial = ""
    @State private var label = "candidate"
    @State private var duration = 30
    @State private var elapsed = 0
    @State private var busy = false
    @State private var error: String?
    @State private var report: GISAndroidReport?

    private static func findADB() -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [home + "/Library/Android/sdk/platform-tools/adb", "/opt/homebrew/bin/adb", "/usr/local/bin/adb"]
            .first { FileManager.default.isExecutableFile(atPath: $0) } ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                StudioGlyph(symbol: "iphone.and.arrow.forward", size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Диагностика Android").font(.title2.weight(.semibold))
                    Text("2ГИС · проверка установленного приложения").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Закрыть") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Подключение").font(.headline)
                        HStack {
                            TextField("Путь к adb", text: $adb)
                                .textFieldStyle(.roundedBorder)
                                .onChange(of: adb) { _ in devices = []; serial = ""; report = nil; error = nil }
                            Button("Выбрать…") {
                                let panel = NSOpenPanel()
                                panel.canChooseDirectories = false
                                panel.allowsMultipleSelection = false
                                if panel.runModal() == .OK, let url = panel.url { adb = url.path }
                            }
                            Button("Обновить") { refresh() }.disabled(adb.isEmpty)
                        }
                        Picker("Устройство", selection: $serial) {
                            Text("Не выбрано").tag("")
                            ForEach(devices) { device in Text(device.id).tag(device.id) }
                        }
                        Text("Разрешите USB-отладку на устройстве. ADB устанавливается отдельно (Android Platform Tools).")
                            .font(.caption).foregroundStyle(.secondary)
                        Picker("Установленная версия", selection: $label) {
                            Text("Модифицированная").tag("candidate")
                            Text("Оригинальная").tag("original")
                        }.pickerStyle(.segmented)
                        Picker("Наблюдение", selection: $duration) {
                            ForEach([10,30,60,120], id: \.self) { Text("\($0) сек").tag($0) }
                        }.pickerStyle(.segmented)
                    }.padding(12).modifier(GlassPanel()).disabled(busy)
                    if busy {
                        VStack(alignment: .leading, spacing: 5) {
                            ProgressView(value: Double(elapsed), total: Double(duration))
                            Text("Наблюдение: \(elapsed)/\(duration) сек · осталось \(max(0,duration-elapsed)) сек")
                                .font(.caption.monospacedDigit())
                            Text("Подключение и сбор журналов могут занимать дополнительное время.")
                                .font(.caption2).foregroundStyle(.secondary)
                        }.padding(12).modifier(GlassPanel())
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                    }
                    if let report { results(report) }
                }
            }
            Divider()
            HStack {
                Text("Не устанавливает APK и не очищает данные. Откроет 2ГИС на выбранном устройстве.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let report { Button("Сохранить JSON") { save(report) }.disabled(busy) }
                Button("Запустить проверку") { run() }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy || serial.isEmpty || adb.isEmpty)
            }
        }
        .padding(20).frame(width: 650, height: 610)
        .background { StudioBackdrop() }
        .interactiveDismissDisabled(busy)
    }

    private func results(_ result: GISAndroidReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(status(result.conclusion), systemImage: result.conclusion == "no_failure_observed" ? "checkmark.seal" : "exclamationmark.triangle")
                .font(.headline)
                .foregroundStyle(result.conclusion == "no_failure_observed" ? Color.primary : .orange)
            Text("2ГИС \(result.versionName) · сборка \(result.versionCode) · Android API \(result.androidSDK)")
                .font(.caption).foregroundStyle(.secondary)
            Text("Запуск: \(result.launchOK ? "подтверждён" : "не подтверждён") · окно: \(result.foregroundSeen ? "обнаружено" : "не обнаружено")")
            Text("Процесс: \(result.samplesWithProcess)/\(result.samples) замеров · осталось без процесса \(result.samples-result.samplesWithProcess) · PID: \(result.distinctProcesses)")
                .monospacedDigit()
            if result.alreadyRunning { Text("Приложение уже работало до теста: холодный запуск не проверен.").foregroundStyle(.secondary) }
            ForEach(result.errors.keys.sorted(), id: \.self) { key in
                HStack {
                    Text(errorTitle(key))
                    Spacer()
                    Text(String(result.errors[key] ?? 0)).monospacedDigit()
                }
            }
            Text("ANR: \(result.anrEvents) · события падений: \(result.crashEvents)")
            if result.logTailSaturated { Text("Выборка журналов ограничена: результат неполный.").foregroundStyle(.orange) }
            Divider()
            Text("Ручные сценарии: 0/\(result.manualCases.count), осталось \(result.manualCases.count)").fontWeight(.semibold)
            Text("Карта, поиск, карточки, маршруты, навигация, офлайн-карты, возобновление и отсутствие музыкального интерфейса не проверены автоматически.")
                .foregroundStyle(.secondary)
            Text("Выбор версии — отметка пользователя, не проверка подписи. Отсутствие найденных ошибок не гарантирует стабильность.")
                .foregroundStyle(.secondary)
        }.font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(12).modifier(GlassPanel())
    }

    private func status(_ value: String) -> String {
        switch value {
        case "no_failure_observed": return "За время наблюдения ошибок не обнаружено"
        case "failure_evidence": return "Обнаружены признаки сбоев"
        case "launch_or_process_failure": return "Запуск или процесс не подтверждён"
        case "process_interrupted": return "Процесс прерывался"
        default: return "Проверка неполная"
        }
    }

    private func errorTitle(_ key: String) -> String {
        ["class_not_found":"Загрузка классов","verification":"Проверка DEX","member_linkage":"Методы и поля","jni_linkage":"JNI","resource_not_found":"Ресурсы","native_crash":"Нативные сбои","java_fatal":"Java-сбои"][key] ?? key
    }

    private func refresh() {
        guard !busy else { return }
        busy = true; error = nil; report = nil; elapsed = 0
        let path = adb
        Task {
            defer { busy = false }
            do {
                devices = try await Task.detached(priority: .utility) { try GISAndroidCheck.devices(adb: path) }.value
                serial = devices.count == 1 ? devices[0].id : ""
                if devices.isEmpty { error = "Нет авторизованных устройств." }
            } catch {
                devices = []; serial = ""; self.error = error.localizedDescription
            }
        }
    }

    private func run() {
        guard !busy, !serial.isEmpty else { return }
        busy = true; error = nil; report = nil; elapsed = 0
        let path = adb, device = serial, mode = label, seconds = duration
        let (updates, continuation) = AsyncStream<Int>.makeStream()
        Task {
            let consume = Task { for await value in updates { elapsed = value } }
            defer { busy = false }
            do {
                let value = try await Task.detached(priority: .utility) {
                    defer { continuation.finish() }
                    return try GISAndroidCheck.run(adb: path, serial: device, label: mode, seconds: seconds) { value in
                        continuation.yield(value)
                    }
                }.value
                await consume.value
                report = value
            } catch { await consume.value; self.error = error.localizedDescription }
        }
    }

    private func save(_ value: GISAndroidReport) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "2gis-android-report.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(value).write(to: url, options: .atomic)
        } catch { self.error = error.localizedDescription }
    }
}
#endif
