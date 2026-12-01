import Foundation

/// Shared orchestration for the desktop Android-device diagnostics screen.
@MainActor open class AndroidDiagnosticsSession {
    public var adb: String { willSet { stateWillChange() } }
    public var devices: [GISAndroidDevice] = [] { willSet { stateWillChange() } }
    public var serial = "" { willSet { stateWillChange() } }
    public var profile: ApplicationProfile = .gis { willSet { stateWillChange() } }
    public var label = "candidate" { willSet { stateWillChange() } }
    public var original: GISAndroidReport? { willSet { stateWillChange() } }
    public var candidate: GISAndroidReport? { willSet { stateWillChange() } }
    public var installAPK: URL? { willSet { stateWillChange() } }
    public var installed: AndroidInstallReceipt? { willSet { stateWillChange() } }
    public var installing = false { willSet { stateWillChange() } }
    public var duration = 30 { willSet { stateWillChange() } }
    public var measurePerformance = true { willSet { stateWillChange() } }
    public var exerciseLifecycle = false { willSet { stateWillChange() } }
    public var measureNetwork = false { willSet { stateWillChange() } }
    public var elapsed = 0 { willSet { stateWillChange() } }
    public var busy = false { willSet { stateWillChange() } }
    public var error: String? { willSet { stateWillChange() } }
    public var report: GISAndroidReport? { willSet { stateWillChange() } }

    public init(adb: String) { self.adb = adb }
    open func stateWillChange() {}

    public func adbChanged() {
        devices = []; serial = ""; resetReports(); error = nil
    }
    public func serialChanged() { resetReports() }
    public func profileChanged() { resetReports(); installAPK = nil }

    public var comparison: AndroidRunComparison? {
        guard let original, let candidate else { return nil }
        return try? AndroidRunComparison.compare(original: original, candidate: candidate)
    }

    public func refresh() {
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

    public func run() {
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

    public func resetReports() {
        report = nil; original = nil; candidate = nil; installed = nil
    }

    public func selectAPK(_ url: URL) { installAPK = url; installed = nil }

    public func install() {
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

    public func export<T: Encodable>(_ value: T, to url: URL) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(value).write(to: url, options: .atomic)
        } catch { self.error = error.localizedDescription }
    }
}
