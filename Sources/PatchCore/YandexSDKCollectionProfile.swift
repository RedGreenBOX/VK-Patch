import Foundation

/// Dedicated AppsFlyer analytics collectors in classes3.dex.
/// Do not change Android network state or authentication checks.
enum YandexSDKCollectionProfile {
    static let gaidOwner = "Lcom/appsflyer/internal/AFe1dSDK;"
    static let gaidSignature = "unregisterClient()Lcom/appsflyer/internal/AFe1zSDK;"
    static let networkOwner = "Lcom/appsflyer/internal/AFg1kSDK;"
    static let networkSignature = "unregisterClient(Ljava/util/Map;)V"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexAppsFlyerPrivacy, owner: gaidOwner, signature: gaidSignature, action: .yandexSDKCollection),
        .init(patch: .yandexAppsFlyerPrivacy, owner: networkOwner, signature: networkSignature, action: .yandexSDKCollection)
    ]

    private static let config = "Lcom/appsflyer/internal/AFc1gSDK;"
    private static let logger = "Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;"
    private static let tag = "Lcom/appsflyer/sdk_base/logger/LogTag;->ADVERTISING_ID:Lcom/appsflyer/sdk_base/logger/LogTag;"
    private static let log = "Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->v$default(Lcom/appsflyer/sdk_base/logger/AFLoggerBase;Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;ZILjava/lang/Object;)V"
    private static let result = "Lcom/appsflyer/internal/AFe1zSDK;->AFLogger:Lcom/appsflyer/internal/AFe1zSDK;"
    private static let networkData = "Lcom/appsflyer/internal/AFi1mSDK;"
    private static let level = networkOwner + "->getLevel:I"
    private static let lib = networkOwner + "->AppsFlyerLib:I"
    private static let put = "Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
    private static let networkOps = "iget-object iget-object const/4 if-eqz sget add-int/lit8 rem-int/lit16 sput invoke-virtual move-result-object goto move-object if-eqz const-string iget-object invoke-interface iget-boolean invoke-static move-result-object const-string invoke-interface iget-object iget-boolean if-nez sget add-int/lit8 rem-int/lit16 sput iget-object if-eqz add-int/lit8 rem-int/lit16 sput rem-int/lit8 const-string if-eqz invoke-interface goto invoke-interface throw iget-object if-eqz sget add-int/lit8 rem-int/lit16 sput const-string invoke-interface return-void sget add-int/lit8 rem-int/lit16 sput return-void"
    private static let networkRefs = [
        networkOwner + "->w:Lcom/appsflyer/internal/AFi1oSDK;",
        "Lcom/appsflyer/internal/AFi1oSDK;->AFLogger:Lcom/appsflyer/internal/AFi1nSDK;",
        level, lib, "Lcom/appsflyer/internal/AFi1nSDK;->d()" + networkData,
        "\"network\"", networkData + "->unregisterClient:Ljava/lang/String;", put,
        networkData + "->AFLogger:Z", "Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;",
        "\"ivc\"", put, networkOwner + "->afInfoLog:" + config, config + "->afWarnLog:Z",
        lib, level, networkData + "->registerClient:Ljava/lang/String;", lib,
        "\"operator\"", put, put, networkData + "->AFKeystoreWrapper:Ljava/lang/String;",
        lib, level, "\"carrier\"", put, lib, level
    ]

    private static func opcode(_ line: String) -> String {
        let op = String(line.prefix(while: { !$0.isWhitespace }))
        if op == "const-string/jumbo" { return "const-string" }
        if ["goto/16", "goto/32"].contains(op) { return "goto" }
        return op
    }

    private static func references(_ lines: [String]) -> [String] {
        lines.compactMap { line in
            let op = opcode(line)
            if op == "const-string", let quote = line.firstIndex(of: "\"") { return String(line[quote...]) }
            if op.hasPrefix("invoke-"), let sep = line.range(of: "}, ") { return String(line[sep.upperBound...]) }
            if ["iget-object", "iget-boolean", "sget", "sput"].contains(op),
               let sep = line.range(of: ", ", options: .backwards) { return String(line[sep.upperBound...]) }
            return nil
        }
    }

    // Validate the actual early-return path and its branch target before
    // choosing it. No fabricated GAID, no changes to any SDK result enum.
    static func gaidSkipIndex(_ code: [String]) -> Int? {
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let ix = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix("#") &&
            !lines[$0].hasPrefix(".") && !lines[$0].hasPrefix(":") }
        let ins = ix.map {
            lines[$0].replacingOccurrences(of: #"\bp0\b"#, with: "v23", options: .regularExpression)
                .replacingOccurrences(of: "const-string/jumbo ", with: "const-string ")
        }
        guard ins.count >= 14, ins[0] == "move-object/from16 v0, v23",
              ins[1] == "iget-object v1, v0, " + gaidOwner + "->w:" + config,
              ins[2] == "iget-boolean v1, v1, " + config + "->setUserEmail:Z",
              ins[3].hasPrefix("if-eqz v1, :"),
              Array(ins[4...12]) == [
                  "sget-object v2, " + logger, "sget-object v3, " + tag,
                  "const/4 v6, 0x4", "const/4 v7, 0x0",
                  "const-string v4, \"QUEUE: Advertising ID collection is disabled. Skipping fetching... \"",
                  "const/4 v5, 0x0",
                  "invoke-static/range {v2 .. v7}, " + log,
                  "sget-object v0, " + result, "return-object v0"
              ],
              ins[13] == "invoke-static {}, Ljava/lang/System;->currentTimeMillis()J",
              !lines[ix[0]..<ix[12]].contains(where: { $0.hasPrefix(":") }) else { return nil }
        let label = String(ins[3].dropFirst("if-eqz v1, ".count))
        let targets = lines.indices.filter { lines[$0] == label }
        guard targets.count == 1, let target = targets.first,
              target > ix[12], target < ix[13] else { return nil }
        return ix[3]
    }

    static func transform(owner: String, signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") || $0.hasPrefix(".packed-switch") ||
            $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let instructions = lines.filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix(".") && !$0.hasPrefix(":") }
        if owner == gaidOwner && signature == gaidSignature {
            guard [".locals 23", ".registers 24"].contains(reg), instructions.count == 190,
                  instructions.last == "return-object v3",
                  YandexCollectionStructure.matches(code, method: .gaid),
                  let index = gaidSkipIndex(code),
                  [
                    "\"GAID fetched using Samsung Cloud dev SDK\"", "\"Trying to fetch GAID...\"",
                    "\"AF_ENABLE_GP_SERVICE_FALLBACK\"", "\"GAID fetched using GMS\"",
                    gaidOwner + "->unregisterClient(Landroid/content/Context;)I",
                    gaidOwner + "->unregisterClient(Landroid/content/Context;Lcom/appsflyer/internal/AFe1dSDK$AFa1ySDK;)Z",
                    gaidOwner + "->AFKeystoreWrapper(Landroid/content/Context;Lcom/appsflyer/internal/AFe1dSDK$AFa1ySDK;)Z",
                    config + "->updateServerUninstallToken:Lcom/appsflyer/internal/AFh1hSDK;"
                  ].allSatisfy({ marker in instructions.contains { $0.hasSuffix(marker) } }) else { return nil }
            var output = code
            output[index] = "    nop"
            return output
        }
        if owner == networkOwner && signature == networkSignature {
            guard [".locals 4", ".registers 6"].contains(reg),
                  instructions.map(opcode) == networkOps.split(separator: " ").map(String.init),
                  references(instructions) == networkRefs,
                  YandexCollectionStructure.matches(code, method: .network) else { return nil }
            return ["    return-void"]
        }
        return nil
    }
}
