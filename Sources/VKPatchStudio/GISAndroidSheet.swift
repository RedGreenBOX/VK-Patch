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
    @State private var profile: ApplicationProfile = .gis
    @State private var label = "candidate"
    @State private var original: GISAndroidReport?
    @State private var candidate: GISAndroidReport?
    @State private var installAPK: URL?
    @State private var confirmInstall = false
    @State private var installed: AndroidInstallReceipt?
    @State private var installing = false
    @State private var duration = 30
    @State private var measurePerformance = true
    @State private var exerciseLifecycle = false
    @State private var measureNetwork = false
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
                    Text("Проверка установленных приложений").font(.caption).foregroundStyle(.secondary)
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
                                .onChange(of: adb) { _ in devices = []; serial = ""; resetReports(); error = nil }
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
                        .onChange(of: serial) { _ in resetReports() }
                        Picker("Приложение", selection: $profile) {
                            ForEach(ApplicationProfile.allCases) { app in Text(app.title).tag(app) }
                        }
                        .onChange(of: profile) { _ in resetReports(); installAPK = nil }
                        Text("Разрешите USB-отладку на устройстве. ADB устанавливается отдельно (Android Platform Tools).")
                            .font(.caption).foregroundStyle(.secondary)
                        Picker("Установленная версия", selection: $label) {
                            Text("Модифицированная").tag("candidate")
                            Text("Оригинальная").tag("original")
                        }.pickerStyle(.segmented)
                        Picker("Наблюдение", selection: $duration) {
                            ForEach([10,30,60,120], id: \.self) { Text("\($0) сек").tag($0) }
                        }.pickerStyle(.segmented)
                        Toggle("Измерять время запуска, память и CPU", isOn: $measurePerformance).toggleStyle(StudioRowToggleStyle())
                        Toggle("Проверить сворачивание и возврат", isOn: $exerciseLifecycle).toggleStyle(StudioRowToggleStyle())
                        Toggle("Измерять трафик и сокеты по UID", isOn: $measureNetwork).toggleStyle(StudioRowToggleStyle())
                        Text("Сетевой замер опрашивает системную статистику. Вместе с проверкой сворачивания добавляет 10 секунд фонового наблюдения.")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Дополнительный сценарий отправит HOME и повторно откроет приложение. Замеры увеличивают нагрузку; используйте одинаковые условия.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.padding(12).modifier(GlassPanel()).disabled(busy)
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Установка APK").font(.headline)
                        HStack {
                            Text(installAPK?.lastPathComponent ?? "Файл не выбран").lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button("Выбрать APK…") { chooseAPK() }
                            Button("Установить…") { confirmInstall = true }
                                .disabled(serial.isEmpty || adb.isEmpty || installAPK == nil)
                        }
                        Text("Устанавливается только APK выбранного приложения. Android проверяет подпись и версию; при конфликте установка прекращается. Приложение и данные не удаляются.")
                            .font(.caption).foregroundStyle(.secondary)
                        if let installed {
                            Text("ADB подтвердил установку · сборка \(installed.versionCode)").font(.caption)
                        }
                    }.padding(12).modifier(GlassPanel()).disabled(busy)
                    if installing {
                        ProgressView("Проверка APK и установка…").padding(12)
                    } else if busy {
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
                    if let original, let candidate, let comparison = try? AndroidRunComparison.compare(original: original, candidate: candidate) {
                        comparisonView(comparison)
                    }
                }
            }
            Divider()
            HStack {
                Text("Проверка откроет выбранное приложение. Данные не очищаются.")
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
        .confirmationDialog("Установить APK на выбранное устройство?", isPresented: $confirmInstall, titleVisibility: .visible) {
            Button("Установить") { install() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Будет установлено или обновлено \(profile.title): \(installAPK?.lastPathComponent ?? ""). Android может отклонить несовместимую подпись. Перед обновлением сделайте резервную копию важных данных.")
        }
    }

    private func results(_ result: GISAndroidReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(status(result.conclusion), systemImage: result.conclusion == "no_failure_observed" ? "checkmark.seal" : "exclamationmark.triangle")
                .font(.headline)
                .foregroundStyle(result.conclusion == "no_failure_observed" ? Color.primary : .orange)
            Text("\(ApplicationProfile(rawValue: result.package)?.title ?? result.package) \(result.versionName) · сборка \(result.versionCode) · Android API \(result.androidSDK)")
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
            if let perf = result.performance {
                Divider()
                Text("Производительность").fontWeight(.semibold)
                Text("TotalTime: " + metric(perf.launchTotalMilliseconds.map(Double.init), unit: "мс") + " · WaitTime: " + metric(perf.launchWaitMilliseconds.map(Double.init), unit: "мс"))
                Text("Среднее PSS: " + metric(perf.averagePSSKiB.map { $0 / 1024 },unit:"МиБ") + " (\(perf.pssKiB.count)/\(perf.sampleAttempts) замеров)")
                Text("Среднее CPU: " + metric(perf.averageCPUPercent,unit:"%") + " (\(perf.cpuPercent.count)/\(perf.sampleAttempts) замеров)")
                Text("Выборочные показания основного процесса. Не полная память приложения; CPU может превышать 100%.").foregroundStyle(.secondary)
            }
            if let network = result.network {
                Divider()
                Text("Сетевая активность").fontWeight(.semibold)
                trafficRow("Запуск и наблюдение", network.launchAndObservation, network.observationSeconds)
                socketRow("До запуска", network.socketsBeforeLaunch)
                socketRow("После наблюдения", network.socketsAfterObservation)
                if network.backgroundRequested {
                    trafficRow("Фоновый интервал", network.background, network.backgroundSeconds)
                    socketRow("В фоне", network.socketsInBackground)
                    Text("Фон · PSS: " + metric(network.backgroundPSSKiB.map { Double($0)/1024 },unit:"МиБ") + " · CPU: " + metric(network.backgroundCPUPercent,unit:"%"))
                }
                ForEach(network.limitations, id: \.self) { Text($0).foregroundStyle(.secondary) }
            }
            if let lifecycle = result.lifecycle {
                Divider()
                Text("Сворачивание и возврат: " + (lifecycle.passed ? "пройдено" : "не подтверждено"))
                    .foregroundStyle(lifecycle.passed ? Color.primary : .orange)
                Text("Фон: \(lifecycle.backgroundObserved ? "да" : "нет") · возврат: \(lifecycle.resumeObserved ? "да" : "нет") · тот же процесс: \(lifecycle.sameProcess ? "да" : "нет")")
            }
            Divider()
            Text("Ручные сценарии: 0/\(result.manualCases.count), осталось \(result.manualCases.count)").fontWeight(.semibold)
            Text(result.manualCases.keys.sorted().joined(separator: " · ")).textSelection(.enabled)
                .foregroundStyle(.secondary)
            Text("Выбор версии — отметка пользователя, не проверка подписи. Отсутствие найденных ошибок не гарантирует стабильность.")
                .foregroundStyle(.secondary)
        }.font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(12).modifier(GlassPanel())
    }

    @ViewBuilder private func socketRow(_ title: String, _ counts: AndroidSocketCounts?) -> some View {
        if let counts {
            Text(title + ": \(counts.total) сокетов").fontWeight(.medium)
            Text("TCP: \(counts.tcpEstablished) установленных · \(counts.tcpListening) слушающих · \(counts.tcpOther) прочих")
                .monospacedDigit()
            Text("UDP: \(counts.udpConnected) подключённых · \(counts.udpUnconnected) неподключённых")
                .monospacedDigit()
        } else {
            Text(title + ": таблицы сокетов недоступны").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func trafficRow(_ title: String, _ traffic: AndroidTraffic?, _ seconds: Double?) -> some View {
        Text(title + " · " + metric(seconds,unit:"сек")).fontWeight(.medium)
        if let traffic {
            Text("Получено \(traffic.receivedBytes) Б · отправлено \(traffic.sentBytes) Б").monospacedDigit()
            Text("Пакеты: \(traffic.receivedPackets) входящих · \(traffic.sentPackets) исходящих").monospacedDigit()
        } else { Text("Статистика недоступна или неоднозначна").foregroundStyle(.secondary) }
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
                if !devices.contains(where: { $0.id == serial }) { serial = devices.count == 1 ? devices[0].id : "" }
                if devices.isEmpty { error = "Нет авторизованных устройств." }
            } catch {
                devices = []; serial = ""; self.error = error.localizedDescription
            }
        }
    }

    private func run() {
        guard !busy, !serial.isEmpty else { return }
        busy = true; error = nil; report = nil; elapsed = 0
        let path = adb, device = serial, mode = label, seconds = duration, app = profile
        let performance = measurePerformance, lifecycle = exerciseLifecycle, network = measureNetwork
        if mode == "original" { original = nil } else { candidate = nil }
        let (updates, continuation) = AsyncStream<Int>.makeStream()
        Task {
            let consume = Task { for await value in updates { elapsed = value } }
            defer { busy = false }
            do {
                let value = try await Task.detached(priority: .utility) {
                    defer { continuation.finish() }
                    return try GISAndroidCheck.run(adb: path, serial: device, label: mode, seconds: seconds, profile: app, measurePerformance: performance, exerciseLifecycle: lifecycle, measureNetwork: network) { value in
                        continuation.yield(value)
                    }
                }.value
                await consume.value
                report = value
                if mode == "original" { original = value } else { candidate = value }
            } catch { await consume.value; self.error = error.localizedDescription }
        }
    }

    private func resetReports() {
        report = nil; original = nil; candidate = nil; installed = nil
    }

    private func chooseAPK() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "apk") ?? .data]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK { installAPK = panel.url; installed = nil }
    }

    private func install() {
        guard !busy, let apk = installAPK, !serial.isEmpty else { return }
        busy = true; installing = true; error = nil; installed = nil; report = nil; candidate = nil
        let path = adb, device = serial, app = profile
        Task {
            defer { busy = false; installing = false }
            do {
                installed = try await Task.detached(priority: .utility) {
                    try AndroidAPKInstall.install(adb: path, serial: device, apk: apk, profile: app)
                }.value
                report = nil
                candidate = nil
                label = "candidate"
            } catch { self.error = error.localizedDescription }
        }
    }

    private func comparisonView(_ value: AndroidRunComparison) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Сравнение запусков").font(.headline)
                Spacer()
                Button("Сохранить сравнение") { export(value, name: "android-comparison.json") }
            }
            Text("Оригинал: " + status(value.original.conclusion))
            Text("Модификация: " + status(value.candidate.conclusion))
            Text(value.comparableConditions ? "Условия по метаданным совпадают" : "Условия различаются или тест неполный")
                .foregroundStyle(value.comparableConditions ? Color.secondary : .orange)
            ForEach(value.errorDeltas.keys.sorted(), id: \.self) { key in
                HStack {
                    Text(errorTitle(key))
                    Spacer()
                    Text("\(value.original.errors[key] ?? 0) → \(value.candidate.errors[key] ?? 0)").monospacedDigit()
                }
            }
            Text("ANR: \(value.original.anrEvents) → \(value.candidate.anrEvents) · падения: \(value.original.crashEvents) → \(value.candidate.crashEvents)")
            Divider()
            Text("Изменения производительности (модификация − оригинал)").fontWeight(.semibold)
            Text("Запуск: " + metric(value.launchDeltaMilliseconds.map(Double.init),unit:"мс"))
            Text("PSS: " + metric(value.averagePSSDeltaKiB.map { $0 / 1024 },unit:"МиБ"))
            Text("CPU: " + metric(value.averageCPUDeltaPercentagePoints,unit:"п.п."))
            if value.original.network != nil || value.candidate.network != nil {
                Text("Сеть Δ RX: " + metric(value.networkReceivedDeltaBytes.map(Double.init),unit:"Б") + " · TX: " + metric(value.networkSentDeltaBytes.map(Double.init),unit:"Б"))
                Text("Фон Δ RX: " + metric(value.backgroundReceivedDeltaBytes.map(Double.init),unit:"Б") + " · TX: " + metric(value.backgroundSentDeltaBytes.map(Double.init),unit:"Б"))
                socketComparison("TCP установлено после наблюдения", value.original.network?.socketsAfterObservation?.tcpEstablished, value.candidate.network?.socketsAfterObservation?.tcpEstablished)
                socketComparison("UDP сокеты после наблюдения", udpCount(value.original.network?.socketsAfterObservation), udpCount(value.candidate.network?.socketsAfterObservation))
                socketComparison("TCP установлено в фоне", value.original.network?.socketsInBackground?.tcpEstablished, value.candidate.network?.socketsInBackground?.tcpEstablished)
            }
            ForEach(value.limitations, id: \.self) { Text($0).foregroundStyle(.secondary) }
        }.font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(12).modifier(GlassPanel())
    }

    private func udpCount(_ counts: AndroidSocketCounts?) -> Int? {
        counts.map { $0.udpConnected + $0.udpUnconnected }
    }

    private func socketComparison(_ title: String, _ original: Int?, _ candidate: Int?) -> some View {
        let before = original.map { String($0) } ?? "нет данных"
        let after = candidate.map { String($0) } ?? "нет данных"
        return Text("\(title): \(before) → \(after)")
    }

    private func metric(_ value: Double?, unit: String) -> String {
        guard let value else { return "нет данных" }
        return String(format: "%.1f",value) + " " + unit
    }

    private func save(_ value: GISAndroidReport) {
        export(value, name: "android-report.json")
    }

    private func export<T: Encodable>(_ value: T, name: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = name
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(value).write(to: url, options: .atomic)
        } catch { self.error = error.localizedDescription }
    }
}
#endif
