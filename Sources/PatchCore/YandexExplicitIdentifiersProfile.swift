import Foundation

/// Exact SDK-owned setters from classes3.dex of build 1928364978.
/// Do not modify Android identifiers or any authentication API.
enum YandexExplicitIdentifiersProfile {
    static let owner = "Lcom/appsflyer/internal/AFa1tSDK;"
    static let config = "Lcom/appsflyer/internal/AFc1gSDK;"
    static let staticField = "Lcom/appsflyer/internal/AFb1jSDK;->registerClient:Ljava/lang/String;"
    private static let dependency = owner + "->d:Lcom/appsflyer/internal/AFd1ySDK;"
    private static let configGetter = "Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()" + config
    private static let logGetter = "Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;"
    private static let logCall = "Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V"
    private static let logger = "sget-object Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;"
    private static let tag = "sget-object Lcom/appsflyer/sdk_base/logger/LogTag;->GENERAL:Lcom/appsflyer/sdk_base/logger/LogTag;"
    private static let logInfo = "invoke-virtual Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->i(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V"
    private static let hash1 = "invoke-static Lcom/appsflyer/internal/AFk1wSDK;->AFKeystoreWrapper(Ljava/lang/String;)Ljava/lang/String;"
    private static let hash2 = "invoke-static Lcom/appsflyer/internal/AFj1cSDK;->unregisterClient(Ljava/lang/String;)Ljava/lang/String;"
    private static let hash3 = "invoke-static Lcom/appsflyer/internal/AFk1wSDK;->registerClient(Ljava/lang/String;)Ljava/lang/String;"
    private static let getter = ["iget-object " + dependency, "invoke-interface " + configGetter, "move-result-object"]
    private static let logPrefix = ["iget-object " + dependency, "invoke-interface " + logGetter, "move-result-object"]
    private static func field(_ name: String) -> String { config + "->" + name + ":Ljava/lang/String;" }
    private static func prefix(_ name: String) -> [String] {
        logPrefix + ["const-string \"" + name + "\"", "filled-new-array [Ljava/lang/String;", "move-result-object", "invoke-interface " + logCall]
    }
    private struct Spec {
        let name: String
        let locals: Int
        let fields: [String]
        let fingerprint: [String]
    }

    private static let specs: [Spec] = [
        .init(name: "setAndroidIdData", locals: 3, fields: [field("afDebugLog")],
              fingerprint: prefix("setAndroidIdData") + getter + ["iput-object " + field("afDebugLog"), "return-void"]),
        .init(name: "setImeiData", locals: 3, fields: [field("afErrorLog")],
              fingerprint: prefix("setImeiData") + getter + ["iput-object " + field("afErrorLog"), "return-void"]),
        .init(name: "setOaidData", locals: 2, fields: [staticField],
              fingerprint: prefix("setOaidData") + ["sput-object " + staticField, "return-void"]),
        .init(name: "setCustomerUserId", locals: 4, fields: [field("getEntries")],
              fingerprint: prefix("setCustomerUserId") + [logger, tag, "const-string \"setCustomerUserId = \"",
                  "invoke-static Ljava/lang/String;->valueOf(Ljava/lang/Object;)Ljava/lang/String;", "move-result-object",
                  "invoke-virtual Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;", "move-result-object", logInfo]
                  + getter + ["iput-object " + field("getEntries"), "return-void"]),
        .init(name: "setUserEmail", locals: 3, fields: [field("unregisterClient"), field("registerClient")],
              fingerprint: ["if-nez", logger, tag, "const-string \"setUserEmail called with null email\"",
                  "invoke-virtual Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->d(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V", "return-void"]
                  + logPrefix + ["const/4", "new-array [Ljava/lang/String;", "const-string \"setUserEmail\"",
                      "invoke-interface " + logCall, logger, tag, logInfo] + getter
                  + [hash1, "move-result-object", hash2, "move-result-object", "iput-object " + field("unregisterClient"),
                      hash1, "move-result-object", hash3, "move-result-object", hash2, "move-result-object",
                      "iput-object " + field("registerClient"), "return-void"])
    ]

    static let rules: [PrivacyProfile.Rule] = specs.map {
        .init(patch: .yandexExplicitIdentifiers, owner: owner, signature: $0.name + "(Ljava/lang/String;)V", action: .yandexExplicitIdentifiers)
    }

    private static func fingerprint(_ line: String) -> String {
        let raw = String(line.prefix(while: { !$0.isWhitespace }))
        let op = raw == "const-string/jumbo" ? "const-string" : (raw.hasSuffix("/range") ? String(raw.dropLast(6)) : raw)
        if op == "const-string", let quote = line.firstIndex(of: "\"") {
            return op + " " + String(line[quote...])
        }
        if op.hasPrefix("invoke-") || op == "filled-new-array" {
            guard let sep = line.range(of: "}, ") else { return line }
            return op + " " + String(line[sep.upperBound...])
        }
        if ["iget-object", "iput-object", "sget-object", "sput-object", "new-array"].contains(op) {
            guard let sep = line.range(of: ", ", options: .backwards) else { return line }
            return op + " " + String(line[sep.upperBound...])
        }
        return op
    }

    // Register vectors decoded directly from classes3.dex. Validate both the
    // reference sequence and actual data flow, not only the opcodes.
    private static let operands: [String: String] = [
        "setAndroidIdData": "0,3|0|0|1|4|2|0,1,2|3,3|3|3|4,3|",
        "setImeiData": "0,3|0|0|1|4|2|0,1,2|3,3|3|3|4,3|",
        "setOaidData": "2,2|2|2|0|3|1|2,0,1|3|",
        "setCustomerUserId": "0,4|0|0|1|5|2|0,1,2|0|1|2|5|3|2,3|2|0,1,2|4,4|4|4|5,4|",
        "setUserEmail": "4|3|4|0|3,4,0||0,3|0|0|1|1,1|2|0,2,1|0|1|0,1,2|3,3|3|3|4|0|0|0|0,3|4|4|4|4|4|4|4,3|"
    ]
    private static let registerToken = try! NSRegularExpression(pattern: #"(?:^|[ {,])([pv])([0-9]+)(?=[ ,}]|$)"#)

    static func registerVector(_ instruction: String, locals: Int) -> String? {
        // Only operands, never the quoted value, descriptor or branch label.
        let boundaries = [", L", ", [", ", \"", ", :"].compactMap { instruction.range(of: $0)?.lowerBound }
        let prefix = String(instruction[..<(boundaries.min() ?? instruction.endIndex)])
        let ns = prefix as NSString
        let matches = registerToken.matches(in: prefix, range: NSRange(location: 0, length: ns.length))
        var result: [String] = []
        for match in matches {
            guard let index = Int(ns.substring(with: match.range(at: 2))) else { return nil }
            let parameter = ns.substring(with: match.range(at: 1)) == "p"
            guard parameter ? index < 2 : index < locals + 2 else { return nil }
            result.append(String(parameter ? locals + index : index))
        }
        return result.joined(separator: ",")
    }

    private static func matchesOperands(_ name: String, locals: Int, lines: [String]) -> Bool {
        guard let expected = operands[name] else { return false }
        let indices = lines.indices.filter {
            !lines[$0].isEmpty && !lines[$0].hasPrefix("#") &&
                !lines[$0].hasPrefix(".") && !lines[$0].hasPrefix(":")
        }
        let instructions = indices.map { lines[$0] }
        let vectors = instructions.compactMap { registerVector($0, locals: locals) }
        guard vectors.count == instructions.count, vectors.joined(separator: "|") == expected else { return false }
        let labels = lines.indices.filter { lines[$0].hasPrefix(":") }
        if name == "setUserEmail" {
            guard instructions.count == 32, labels.count == 1, let label = labels.first,
                  label > indices[5], label < indices[6],
                  instructions[0].hasSuffix(", " + lines[label]),
                  instructions[9] == "const/4 v1, 0x0" else { return false }
        } else {
            guard labels.isEmpty else { return false }
        }
        return true
    }

    static func transform(signature: String, registers: String, code: [String]) -> [String]? {
        guard let spec = specs.first(where: { signature == $0.name + "(Ljava/lang/String;)V" }),
              [".locals \(spec.locals)", ".registers \(spec.locals + 2)"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") || $0.hasPrefix(".packed-switch") ||
            $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let instructions = lines.filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix(".") && !$0.hasPrefix(":") }
        guard instructions.map(fingerprint) == spec.fingerprint,
              matchesOperands(spec.name, locals: spec.locals, lines: lines) else { return nil }
        if spec.fields == [staticField] {
            return ["    const/4 v0, 0x0", "    sput-object v0, " + staticField, "    return-void"]
        }
        return [
            "    iget-object v0, p0, " + dependency,
            "    invoke-interface {v0}, " + configGetter,
            "    move-result-object v0", "    const/4 v1, 0x0"
        ] + spec.fields.map { "    iput-object v1, v0, " + $0 } + ["    return-void"]
    }
}
