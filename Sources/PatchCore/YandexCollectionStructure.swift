import Foundation

/// Structural fingerprints of verified methods decoded from the original DEX files.
/// FNV-1a is a compatibility check, not a cryptographic integrity guarantee.
/// Each caller additionally checks the method identity and its own patch anchors.
enum YandexCollectionStructure {
    enum Method {
        case gaid, network, battery, build, touch, feed, pinned, dialog
        case tabletBind, tabletSchedule, tabletStats, tabletImpression, adsConsent, adsLocation
        case afAnonymize, afAndroidID, afAdvertisingID, afNetwork, quarkEnable, quarkStart, crashComplete, crashCallback, pushNonFatal
        case pushAdditionalAction, pushDismiss, pushExpired, pushIgnored, pushOpen, pushProcess, pushReceive, pushRemoved, pushShown
        case vkPushSend, metricaWebView, pushReportEvent, afLogEvent, afLogSession, aliceSilent, voiceReady, voiceNotReady, spotterEnable, spotterStart
        var spec: (locals: Int, parameters: Int, count: Int, digest: UInt64) {
            switch self {
            case .gaid: return (23, 1, 190, 0x0415fdde7d4f9381)
            case .network: return (4, 2, 54, 0x447b0d24e276f431)
            case .battery: return (3, 2, 32, 0xbb420dd0467f19d6)
            case .build: return (4, 1, 43, 0xb17ac425d8c70637)
            case .touch: return (6, 5, 104, 0xaefe0c53e25188c3)
            case .feed: return (5, 4, 38, 0x731b5b0c8bc51e13)
            case .pinned: return (4, 2, 57, 0x2c6f59962422afca)
            case .dialog: return (4, 2, 31, 0x1695890f5f2d6699)
            case .tabletBind: return (14, 1, 150, 0x2fe30bfd083d24c2)
            case .tabletSchedule: return (10, 3, 55, 0x18e6262a43d02ab1)
            case .tabletStats: return (6, 1, 49, 0xdf58a005595f3f0c)
            case .tabletImpression: return (4, 2, 64, 0x968a92368792b7d7)
            case .adsConsent: return (2, 1, 12, 0xf908cd8de1d01a3e)
            case .adsLocation: return (2, 1, 25, 0x5b20d33799c8d5eb)
            case .afAnonymize: return (3, 2, 14, 0x07236eb0d1bd2b01)
            case .afAndroidID: return (3, 2, 14, 0x44b9908c7f61ff71)
            case .afAdvertisingID: return (4, 2, 29, 0x8b70a37a9119ded2)
            case .afNetwork: return (4, 2, 13, 0x10dc2e1aa2b1e7b4)
            case .quarkEnable: return (4, 2, 12, 0x9dad59cc1fe192c1)
            case .quarkStart: return (4, 2, 12, 0xed9bc0725725556c)
            case .crashComplete: return (2, 1, 10, 0x2180bde393858818)
            case .crashCallback: return (1, 2, 6, 0x84a93f19aeb7772e)
            case .pushNonFatal: return (6, 3, 11, 0x984bce5f61194630)
            case .pushAdditionalAction: return (6, 4, 24, 0xa85689ee4a39331d)
            case .pushDismiss: return (2, 3, 15, 0x44af53313891602a)
            case .pushExpired: return (1, 4, 15, 0x9eb2f12b6f5a0988)
            case .pushIgnored: return (6, 5, 24, 0xcf1b9a550e8ebcdc)
            case .pushOpen: return (2, 3, 15, 0xbdb97b625350a67d)
            case .pushProcess: return (2, 3, 15, 0x75f1c60ac8bf721d)
            case .pushReceive: return (2, 3, 15, 0x39d604354575f704)
            case .pushRemoved: return (6, 5, 24, 0x5fcf09e84b4f3829)
            case .pushShown: return (2, 3, 15, 0x880caa3e78602a94)
            case .vkPushSend: return (2, 2, 7, 0xeed86abdcd8a8b43)
            case .metricaWebView: return (3, 2, 52, 0xa6eaf45f82e08e0c)
            case .pushReportEvent: return (8, 2, 159, 0xb990a68178e5560b)
            case .afLogEvent: return (1, 4, 3, 0x9bab3d5bf200f883)
            case .afLogSession: return (3, 2, 33, 0xf70380bee8217e9d)
            case .aliceSilent: return (2, 3, 25, 0xada4a19cd30cdc25)
            case .voiceReady: return (2, 0, 9, 0x999682ca0cba6fea)
            case .voiceNotReady: return (2, 0, 9, 0xb71c6360e017121b)
            case .spotterEnable: return (0, 1, 2, 0x43573c81ec9a604a)
            case .spotterStart: return (0, 1, 2, 0x9d1c873899f7745d)
            }
        }
        var exceptionRegions: [String] {
            switch self {
            case .quarkEnable, .quarkStart: return ["3:6:8"]
            case .adsConsent: return ["4:7:9"]
            case .adsLocation: return ["4:9:10", "19:20:22"]
            case .pushAdditionalAction, .pushIgnored, .pushRemoved: return ["0:1:11", "6:7:8"]
            case .pushDismiss, .pushExpired, .pushOpen, .pushProcess, .pushReceive, .pushShown: return ["0:3:4"]
            case .metricaWebView: return ["9:25:35", "25:33:30", "33:42:35"]
            default: return []
            }
        }
    }
    static func matchesPushTracker(signature: String, registers: String, code: [String]) -> Bool {
        let method: Method
        switch signature {
        case "reportAdditionalAction(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V": method = .pushAdditionalAction
        case "reportDismiss(Ljava/lang/String;Ljava/lang/String;)V": method = .pushDismiss
        case "reportExpired(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V": method = .pushExpired
        case "reportIgnored(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V": method = .pushIgnored
        case "reportOpen(Ljava/lang/String;Ljava/lang/String;)V": method = .pushOpen
        case "reportProcess(Ljava/lang/String;Ljava/lang/String;)V": method = .pushProcess
        case "reportReceive(Ljava/lang/String;Ljava/lang/String;)V": method = .pushReceive
        case "reportRemoved(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V": method = .pushRemoved
        case "reportShown(Ljava/lang/String;Ljava/lang/String;)V": method = .pushShown
        default: return false
        }
        let spec = method.spec
        guard [".locals \(spec.locals)", ".registers \(spec.locals + spec.parameters)"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        return matches(code, method: method)
    }

    /// Only catalog-listed remaining methods are eligible for this additional guard.
    static func remainingMethod(owner: String, signature: String, patch: Patch) -> Method? {
        switch (owner, signature, patch) {
        case ("Lcom/vk/push/core/analytics/BaseAnalyticsSender;", "send(Lcom/vk/push/common/analytics/BaseAnalyticsEvent;)V", .yandexPushAnalytics): return .vkPushSend
        case ("Lio/appmetrica/analytics/impl/W0;", "a(Landroid/webkit/WebView;)V", .yandexMetricaWebView): return .metricaWebView
        case ("Lio/appmetrica/analytics/push/AppMetricaPush;", "reportPushEvent(Landroid/content/Context;Lio/appmetrica/analytics/push/event/PushEvent;)V", .yandexPushAnalytics): return .pushReportEvent
        case ("Lcom/appsflyer/internal/AFa1tSDK;", "logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V", .yandexAppsFlyerEvents): return .afLogEvent
        case ("Lcom/appsflyer/internal/AFa1tSDK;", "logSession(Landroid/content/Context;)V", .yandexAppsFlyerEvents): return .afLogSession
        case ("Ljb1;", "a(Ljava/lang/String;Ljava/lang/String;)V", .yandexAliceSilentPush): return .aliceSilent
        case ("Lcom/yandex/io/JniSpotterCapability;", "enable()V", .yandexAliceWakeup): return .spotterEnable
        case ("Lcom/yandex/io/JniSpotterCapability;", "start()V", .yandexAliceWakeup): return .spotterStart
        default: return nil
        }
    }

    static func matches(_ code: [String], method: Method, registers: String) -> Bool {
        let spec = method.spec
        guard [".locals \(spec.locals)", ".registers \(spec.locals + spec.parameters)"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        return matches(code, method: method)
    }

    private static let registers = try! NSRegularExpression(pattern: #"(?<=[ {,])([pv])([0-9]+)(?=[ ,}]|$)"#)

    static func matches(_ code: [String], method: Method) -> Bool {
        let spec = method.spec
        var labels: [String: Int] = [:], instructions: [String] = [], catches: [String] = []
        for raw in code {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix(":") {
                guard !line.contains(where: \.isWhitespace), labels.updateValue(instructions.count, forKey: line) == nil else { return false }
            } else if line.hasPrefix(".catchall ") {
                catches.append(line)
            } else if line.hasPrefix(".") {
                guard [".line ", ".local ", ".end local ", ".restart local ", ".prologue", ".epilogue"].contains(where: { line.hasPrefix($0) }) else { return false }
            } else {
                instructions.append(line)
            }
        }
        guard instructions.count == spec.count else { return false }
        var regions: [String] = []
        for entry in catches {
            let fields = entry.replacingOccurrences(of: "{", with: " ")
                .replacingOccurrences(of: "}", with: " ")
                .split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count == 5, fields[0] == ".catchall", fields[2] == "..",
                  let start = labels[fields[1]], let end = labels[fields[3]],
                  let handler = labels[fields[4]], start < end, end <= instructions.count,
                  handler < instructions.count else { return false }
            regions.append("\(start):\(end):\(handler)")
        }
        guard regions.sorted() == method.exceptionRegions.sorted() else { return false }
        var hash: UInt64 = 14695981039346656037
        for (index, original) in instructions.enumerated() {
            var line = original
            // baksmali may annotate the literal with its floating-point value.
            if line.hasPrefix("const/high16 "), let comment = line.range(of: " #") {
                line = String(line[..<comment.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            if line.hasPrefix("const-string/jumbo ") { line = "const-string " + line.dropFirst("const-string/jumbo ".count) }
            for op in ["goto/16 ", "goto/32 "] where line.hasPrefix(op) { line = "goto " + line.dropFirst(op.count) }
            if method == .tabletBind && line.hasPrefix("const-string ") {
                // Accept the escaped form of the exact em dash in log messages.
                line = line.replacingOccurrences(of: #"load \u2014 "#, with: "load — ")
            }
            if line.hasPrefix("const-wide/16 ") && line.hasSuffix("L") { line.removeLast() }
            // Normalize only register operands, not descriptors, labels or strings.
            let end = [", L", ", [", ", \"", ", :"].compactMap { line.range(of: $0)?.lowerBound }.min() ?? line.endIndex
            var prefix = String(line[..<end])
            let ns = prefix as NSString
            let matches = registers.matches(in: prefix, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                guard let n = Int(ns.substring(with: match.range(at: 2))), let range = Range(match.range, in: prefix) else { return false }
                let parameter = ns.substring(with: match.range(at: 1)) == "p"
                guard n >= 0, parameter ? n < spec.parameters : n < spec.locals + spec.parameters else { return false }
                prefix.replaceSubrange(range, with: "v" + String(parameter ? spec.locals + n : n))
            }
            line = prefix + String(line[end...])
            // The one obfuscated BRAND-key string is intentionally opaque:
            // the patch neither modifies nor interprets its contents.
            if method == .build && index == 12 {
                guard line.hasPrefix("const-string v3, \""), line.hasSuffix("\"") else { return false }
                line = "const-string v3, \"<opaque>\""
            }
            if line.hasPrefix("if-") || line.hasPrefix("goto ") {
                guard let target = line.split(whereSeparator: \.isWhitespace).last,
                      let destination = labels[String(target)], destination < instructions.count else { return false }
                line = String(line.dropLast(target.count)) + "@" + String(destination)
            }
            if index != 0 { hash = (hash ^ 10) &* 1099511628211 }
            for byte in line.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        }
        return hash == spec.digest
    }
}
