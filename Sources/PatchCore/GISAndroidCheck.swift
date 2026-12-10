import Foundation
#if os(macOS)
import Darwin
#elseif os(Linux)
import Glibc
#endif

public struct GISAndroidDevice: Identifiable, Sendable {
    public let id: String
}

public struct GISAndroidReport: Codable, Sendable {
    public let package: String
    public let label: String
    public let versionCode: String
    public let versionName: String
    public let androidSDK: Int
    public let abis: [String]
    public let seconds: Int
    public let alreadyRunning: Bool
    public let launchOK: Bool
    public let foregroundSeen: Bool
    public let samples: Int
    public let samplesWithProcess: Int
    public let distinctProcesses: Int
    public let errors: [String: Int]
    public let anrEvents: Int
    public let crashEvents: Int
    public let logTailSaturated: Bool
    public let conclusion: String
    public let manualCases: [String: String]
    public let performance: AndroidPerformance?
    public let lifecycle: AndroidLifecycle?
    public let network: AndroidNetworkObservation?
}

public enum GISAndroidCheck {
    public static let package = "ru.dublgis.dgismobile"
    static let manualCases = ["map_render","search","place_card","route_build","navigation","offline_map","background_resume","music_ui_absent"]
    static func scenarios(_ profile: ApplicationProfile) -> [String] {
        switch profile {
        case .gis: return manualCases
        case .vk: return ["login","feed","feed_refresh","feed_pagination","subscription_posts","recommendations_absent","chronological_order","design_bottom_bar","design_main_menu","design_avatars_icons","design_feed_profile","design_light_dark","design_restart_persistence","messages","media","search","background_resume"]
        case .video: return ["login","catalog","search","playback","fullscreen","background_resume"]
        case .maxMessenger: return ["login","chats","message_delivery","media","calls","background_resume"]
        case .yandexBrowser: return ["startup","navigation","search","tabs","downloads","background_resume"]
        }
    }

    private static let invalid = PatchError("ADB: неполный или неподдерживаемый ответ устройства.")
    private static let logLimit = 2000
    public typealias Runner = @Sendable (String, [String]) throws -> String
    private static func matches(_ text: String, _ pattern: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).map { match in
            (0..<match.numberOfRanges).map { i in
                Range(match.range(at: i), in: text).map { String(text[$0]) } ?? ""
            }
        }
    }

    /// No PATH shell invocation, no raw ADB output in shared reports.
    /// Temporary files are private and removed even after timeout.
    public static func command(_ executable: String, _ args: [String]) throws -> String {
        #if os(Android)
        throw PatchError("ADB diagnostics require a host-provided runner on Android")
        #else
        guard executable.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: executable) else {
            throw PatchError("Укажите исполняемый файл adb из Android Platform Tools.")
        }
        let workspace = try Workspace()
        defer { workspace.cleanup() }
        let file = workspace.root.appendingPathComponent("adb-output")
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw invalid }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = args
        process.standardOutput = handle
        let installing = args.count > 2 && args[2] == "install"
        process.standardError = installing ? handle : FileHandle.nullDevice
        do { try process.run() } catch { throw PatchError("Не удалось запустить adb.") }
        let limit = 8 * 1024 * 1024
        let deadline = ProcessInfo.processInfo.systemUptime + (args.count > 2 && args[2] == "install" ? 300 : 30)
        while process.isRunning {
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > limit || ProcessInfo.processInfo.systemUptime >= deadline {
                #if os(macOS) || os(Linux)
                _ = kill(process.processIdentifier, SIGKILL)
                #else
                process.terminate()
                #endif
                process.waitUntilExit()
                throw PatchError("ADB: превышен предел времени или объёма ответа.")
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        process.waitUntilExit()
        guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else { throw invalid }
        let data = try Data(contentsOf: file)
        guard data.count <= limit, let output = String(data: data, encoding: .utf8) else { throw invalid }
        guard process.terminationStatus == 0 else {
            if installing, let detail = AndroidAPKInstall.failure(output) { throw PatchError(detail) }
            throw PatchError("Команда ADB завершилась ошибкой. Проверьте подключение и разрешения.")
        }
        return output
        #endif
    }

    public static func devices(adb: String, runner: Runner = command) throws -> [GISAndroidDevice] {
        let output = try runner(adb, ["devices"])
        var seen = Set<String>(), found: [GISAndroidDevice] = []
        for line in output.split(whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard words.count == 2, ["device","offline","unauthorized","recovery","sideload","bootloader"].contains(words[1]) else { continue }
            guard !matches(words[0], #"^[A-Za-z0-9._:\[\]-]{1,200}$"#).isEmpty,
                  !words[0].hasPrefix("-"), seen.insert(words[0]).inserted else { throw invalid }
            if words[1] == "device" { found.append(.init(id: words[0])) }
        }
        return found.sorted { $0.id < $1.id }
    }

    static func parsePIDs(_ output: String) throws -> Set<Int> {
        let words = output.split(whereSeparator: \.isWhitespace)
        let ints = words.compactMap { Int($0) }
        guard ints.count == words.count, ints.allSatisfy({ $0 > 0 }) else { throw invalid }
        return Set(ints)
    }

    static func foreground(_ output: String, profile: ApplicationProfile = .gis) -> Bool {
        let target = #"(?<![\w.])"# + NSRegularExpression.escapedPattern(for: profile.rawValue) + "/"
        return output.split(whereSeparator: \.isNewline).contains { line in
            !matches(String(line), #"\b(?:topResumedActivity|mResumedActivity|ResumedActivity)\s*[:=]"#).isEmpty &&
            !matches(String(line), target).isEmpty
        }
    }

    struct Evidence {
        var errors: [String: Int]
        var anr: Int
        var crashes: Int
        var saturated: Bool
    }
    private struct Entry {
        let stamp: Double
        let pid: Int
        let tag: String
        var body: String
    }
    private static func entries(_ text: String) throws -> [Entry] {
        var result: [Entry] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let value = String(line)
            if value.hasPrefix("---------") || value.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if let m = matches(value, #"^\s*(\d{9,12}(?:\.\d+)?)\s+(\d+)\s+\d+\s+[VDIWEFAS]\s+([^:]+):\s?(.*)$"#).first,
               let stamp = Double(m[1]), let pid = Int(m[2]) {
                result.append(.init(stamp: stamp, pid: pid, tag: m[3].trimmingCharacters(in: .whitespaces), body: m[4]))
            } else {
                // Unexpected format is not evidence of a clean log.
                throw invalid
            }
        }
        return result
    }

    static func evidence(crash: String, events: String, start: Double, end: Double, pids: Set<Int>, profile: ApplicationProfile = .gis) throws -> Evidence {
        let patterns = [
            "class_not_found": #"\b(?:ClassNotFoundException|NoClassDefFoundError)\b"#,
            "verification": #"\b(?:VerifyError|ClassFormatError|IncompatibleClassChangeError)\b"#,
            "member_linkage": #"\b(?:NoSuchMethodError|NoSuchFieldError|AbstractMethodError|IllegalAccessError)\b"#,
            "jni_linkage": #"(?i)\b(?:UnsatisfiedLinkError|JNI DETECTED ERROR|JNI ERROR)\b"#,
            "resource_not_found": #"Resources\$NotFoundException|InflateException"#,
            "native_crash": #"Fatal signal\s+\d+|signal \d+ \((?:SIG[A-Z]+)\)|Abort message:"#,
            "java_fatal": "FATAL EXCEPTION"
        ]
        let target = #"(?<![\w.])"# + NSRegularExpression.escapedPattern(for: profile.rawValue) + #"(?::[A-Za-z0-9_.$-]+)?(?![\w.])"#
        let allCrashes = try entries(crash), allEvents = try entries(events)
        let current = allCrashes.filter { $0.stamp >= start && $0.stamp <= end + 1 }
        var attributed = pids
        for e in current where !matches(e.body,target).isEmpty && !matches(e.body,"Process:|>>>|Cmdline:").isEmpty {
            attributed.insert(e.pid)
        }
        var errors = patterns.mapValues { _ in 0 }
        for e in current where attributed.contains(e.pid) {
            for (key,pattern) in patterns { errors[key, default: 0] += matches(e.body,pattern).count }
        }
        let relevant = allEvents.filter { $0.stamp >= start && $0.stamp <= end + 1 && !matches($0.body,target).isEmpty }
        return .init(errors: errors, anr: relevant.filter { $0.tag == "am_anr" }.count,
                     crashes: relevant.filter { $0.tag == "am_crash" }.count,
                     saturated: allCrashes.count >= logLimit || allEvents.count >= logLimit)
    }

    static func conclusion(launch: Bool, samples: [Set<Int>], foreground: Bool, evidence: Evidence) -> String {
        if evidence.errors.values.contains(where: { $0 > 0 }) || evidence.anr > 0 || evidence.crashes > 0 { return "failure_evidence" }
        if !launch || samples.last?.isEmpty != false { return "launch_or_process_failure" }
        if samples.contains(where: \.isEmpty) || samples.reduce(into: Set<Int>(), { $0.formUnion($1) }).count != 1 { return "process_interrupted" }
        return evidence.saturated || !foreground ? "incomplete" : "no_failure_observed"
    }

    public static func run(adb: String, serial: String, label: String, seconds: Int,
                           profile: ApplicationProfile = .gis, measurePerformance: Bool = false,
                           exerciseLifecycle: Bool = false, measureNetwork: Bool = false, runner: Runner = command,
                           now: @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime },
                           pause: @Sendable (Double) -> Void = { Thread.sleep(forTimeInterval: $0) },
                           progress: @Sendable (Int) -> Void = { _ in }) throws -> GISAndroidReport {
        guard ["original","candidate"].contains(label), (10...120).contains(seconds),
              try devices(adb: adb, runner: runner).contains(where: { $0.id == serial }) else {
            throw PatchError("Выбранное устройство не подключено или не авторизовано.")
        }
        let package = profile.rawValue
        func call(_ args: String...) throws -> String { try runner(adb, ["-s",serial] + args) }
        func epoch() throws -> Double {
            let s = try call("shell","date","+%s").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !matches(s,#"^\d{9,12}$"#).isEmpty, let value = Double(s) else { throw invalid }
            return value
        }
        func process() throws -> Set<Int> {
            try parsePIDs(call("shell","pidof " + package + " || true"))
        }
        let sdk = try call("shell","getprop","ro.build.version.sdk").trimmingCharacters(in: .whitespacesAndNewlines)
        let abis = try call("shell","getprop","ro.product.cpu.abilist").trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ",")
        guard let api = Int(sdk), (1...999).contains(api),
              !abis.isEmpty, abis.allSatisfy({ !matches($0,#"^[A-Za-z0-9_-]{1,40}$"#).isEmpty }) else { throw invalid }
        let paths = try call("shell","pm","path","--user","0",package)
        guard paths.split(whereSeparator: \.isNewline).contains(where: { $0.hasPrefix("package:") }) else { throw PatchError(profile.title + " не установлен у основного пользователя Android.") }
        let dump = try call("shell","dumpsys","package",package)
        let codes = Set(matches(dump,#"(?m)^\s*versionCode=(\d+)(?:\s|$)"#).map { $0[1] })
        let names = Set(matches(dump,#"(?m)^\s*versionName=([0-9][0-9A-Za-z._+-]{0,79})\s*$"#).map { $0[1] })
        guard codes.count == 1, names.count == 1, let code = codes.first, let name = names.first else { throw invalid }
        let resolution = try call("shell","cmd","package","resolve-activity","--brief","--user","0","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER","-p",package)
        let components = matches(resolution,"(?m)^" + NSRegularExpression.escapedPattern(for: package) + #"/[.A-Za-z0-9_$]+\s*$"#).map { $0[0].trimmingCharacters(in: .whitespacesAndNewlines) }
        guard components.count == 1, let component = components.first else { throw invalid }
        let networkUID: Int? = measureNetwork ? (try? AndroidNetworkStats.uid(call("shell","pm","list","packages","-U","--user","0"),package:package)) : nil
        func networkSnapshot() -> AndroidNetworkStats.Snapshot? {
            guard let networkUID else { return nil }
            return AndroidNetworkStats.snapshot(call: { try runner(adb,["-s",serial]+$0) },uid:networkUID,package:package)
        }
        func socketSnapshot() -> AndroidSocketCounts? {
            guard let networkUID else { return nil }
            return AndroidSocketStats.snapshot(call: { try runner(adb,["-s",serial]+$0) },uid:networkUID,package:package)
        }
        let socketsBefore = socketSnapshot()
        let netBefore = networkSnapshot(), netStart = now()
        let before = try process(), start = try epoch()
        // The launcher name may contain a dollar sign; ADB shell concatenates
        // arguments into a remote shell command. Quote only validated names.
        let remoteComponent = component.contains("$") ? "'" + component + "'" : component
        let launch = try call("shell","am","start","-W","--user","0","-n",remoteComponent)
        let ok = !matches(launch,#"(?m)^Status:\s*ok\s*$"#).isEmpty && !launch.contains("Error:")
        let began = now(), deadline = began + Double(seconds)
        var samples: [Set<Int>] = [], visible = false
        var pss: [Int] = [], cpu: [Double] = [], attempts = 0
        var lastMetric = -Double.infinity
        repeat {
            samples.append(try process())
            let active = try call("shell","dumpsys","activity","activities")
            visible = visible || foreground(active, profile: profile)
            // Bound expensive dumpsys calls; sample only a single main PID.
            // A PID change during collection invalidates that sample.
            if measurePerformance, attempts < 12, now() - lastMetric >= 9,
               let pids = samples.last, pids.count == 1, let pid = pids.first {
                attempts += 1
                lastMetric = now()
                let memory = try? call("shell","dumpsys","meminfo",String(pid))
                let usage = try? call("shell","dumpsys","cpuinfo")
                if let after = try? process(), after == pids {
                    if let memory, let value = AndroidPerformanceParser.pss(memory,pid:pid,package:package) { pss.append(value) }
                    if let usage, let value = AndroidPerformanceParser.cpu(usage,pid:pid,package:package) { cpu.append(value) }
                }
            }
            let elapsed = max(0,now()-began)
            progress(min(seconds,Int(elapsed)))
            let left = deadline - now()
            if left <= 0 || samples.count >= 61 { break }
            pause(min(2,left))
        } while true
        let observationComplete = now() >= deadline
        let netAfter = networkSnapshot(), netEnd = now()
        let socketsAfter = socketSnapshot()
        var lifecycle: AndroidLifecycle?
        var backgroundTraffic: AndroidTraffic?, backgroundSeconds: Double?
        var backgroundPSS: Int?, backgroundCPU: Double?
        var backgroundSockets: AndroidSocketCounts?
        // The optional lifecycle action is explicitly enabled by the user.
        // Never send keys if a different application is already foreground.
        if exerciseLifecycle, ok, let initial = samples.last, initial.count == 1,
           try foreground(call("shell","dumpsys","activity","activities"), profile: profile) {
            _ = try call("shell","input","keyevent","KEYCODE_HOME")
            pause(2)
            let background = try !foreground(call("shell","dumpsys","activity","activities"), profile: profile)
            if measureNetwork, background, let pid = initial.first {
                let bgBefore = networkSnapshot(), bgStart = now()
                pause(10)
                if let p = try? process(), p == initial,
                   let active = try? call("shell","dumpsys","activity","activities"),
                   !foreground(active,profile:profile) {
                    let memory = try? call("shell","dumpsys","meminfo",String(pid))
                    let usage = try? call("shell","dumpsys","cpuinfo")
                    let bgAfter = networkSnapshot(), bgEnd = now()
                    let sockets = socketSnapshot()
                    if let p = try? process(), p == initial,
                       let active = try? call("shell","dumpsys","activity","activities"),
                       !foreground(active,profile:profile) {
                        backgroundTraffic = AndroidNetworkStats.delta(bgBefore,bgAfter)
                        backgroundSeconds = bgEnd-bgStart
                        backgroundSockets = sockets
                        if let memory { backgroundPSS = AndroidPerformanceParser.pss(memory,pid:pid,package:package) }
                        if let usage { backgroundCPU = AndroidPerformanceParser.cpu(usage,pid:pid,package:package) }
                    }
                }
            }
            let resumed = try call("shell","am","start","-W","--user","0","-n",remoteComponent)
            pause(2)
            let final = try process()
            let active = try call("shell","dumpsys","activity","activities")
            lifecycle = .init(backgroundObserved: background,
                resumeObserved: !matches(resumed,#"(?m)^Status:\s*ok\s*$"#).isEmpty && !resumed.contains("Error:") && foreground(active,profile:profile),
                sameProcess: final == initial)
            samples.append(final)
        }
        let end = try epoch()
        guard end >= start else { throw invalid }
        let crash = try call("logcat","-d","-b","crash","-v","epoch","-t",String(logLimit))
        let events = try call("logcat","-d","-b","events","-v","epoch","-t",String(logLimit),"am_anr:I","am_crash:I","*:S")
        let allPIDs = samples.reduce(into: Set<Int>(), { $0.formUnion($1) })
        let result = try evidence(crash: crash, events: events, start: start, end: end, pids: allPIDs, profile: profile)
        var state = conclusion(launch: ok, samples: samples, foreground: visible, evidence: result)
        if state == "no_failure_observed" && !observationComplete { state = "incomplete" }
        if state == "no_failure_observed", exerciseLifecycle, lifecycle?.passed != true { state = "incomplete" }
        let performance: AndroidPerformance? = measurePerformance ? .init(
            launchTotalMilliseconds: ok ? AndroidPerformanceParser.launch(launch,field:"TotalTime") : nil,
            launchWaitMilliseconds: ok ? AndroidPerformanceParser.launch(launch,field:"WaitTime") : nil,
            sampleAttempts: attempts, pssKiB: pss, cpuPercent: cpu) : nil
        let network: AndroidNetworkObservation? = measureNetwork ? .init(
            launchAndObservation: AndroidNetworkStats.delta(netBefore,netAfter),
            observationSeconds: netBefore != nil && netAfter != nil ? netEnd-netStart : nil,
            background: backgroundTraffic, backgroundSeconds: backgroundSeconds,
            backgroundPSSKiB: backgroundPSS, backgroundCPUPercent: backgroundCPU,
            backgroundRequested: exerciseLifecycle, socketsBeforeLaunch: socketsBefore,
            socketsAfterObservation: socketsAfter, socketsInBackground: backgroundSockets,
            limitations: AndroidNetworkStats.limitations) : nil
        return .init(package: package, label: label, versionCode: code, versionName: name,
                     androidSDK: api, abis: abis, seconds: seconds, alreadyRunning: !before.isEmpty,
                     launchOK: ok, foregroundSeen: visible, samples: samples.count,
                     samplesWithProcess: samples.filter { !$0.isEmpty }.count, distinctProcesses: allPIDs.count,
                     errors: result.errors, anrEvents: result.anr, crashEvents: result.crashes,
                     logTailSaturated: result.saturated, conclusion: state,
                     manualCases: Dictionary(uniqueKeysWithValues: scenarios(profile).map { ($0,"not_run") }),
                     performance: performance, lifecycle: lifecycle, network: network)
    }
}
