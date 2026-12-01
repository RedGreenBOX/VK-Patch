import Foundation

/// Remove only dedicated AppsFlyer hardware telemetry. Keep SDK version,
/// original control flow and obfuscation counters intact.
enum YandexHardwareAnalyticsProfile {
    static let owner = "Lcom/appsflyer/internal/AFg1kSDK;"
    static let battery = "afErrorLog(Ljava/util/Map;)V"
    static let build = "afWarnLog(Ljava/util/Map;)V"
    static let rules: [PrivacyProfile.Rule] = [battery, build].map {
        .init(patch: .yandexAppsFlyerPrivacy, owner: owner, signature: $0, action: .yandexHardwareAnalytics)
    }

    private static let batteryBlock = [
        "invoke-interface {v1, v3}, Lcom/appsflyer/internal/AFg1rSDK;->AFKeystoreWrapper(Landroid/content/Context;)Lcom/appsflyer/internal/AFg1rSDK$AFa1ySDK;",
        "move-result-object v3",
        "iget v3, v3, Lcom/appsflyer/internal/AFg1rSDK$AFa1ySDK;->AFLogger:F",
        "invoke-static {v3}, Ljava/lang/String;->valueOf(F)Ljava/lang/String;",
        "move-result-object v3",
        "invoke-interface {v4, v2, v3}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
    ]
    private static let put = "invoke-interface {v4, v0, v1}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
    private static let brandBlock = ["sget-object v1, Landroid/os/Build;->BRAND:Ljava/lang/String;", put]
    private static func buildBlock(_ key: String, _ field: String) -> [String] {
        ["const-string v0, \"" + key + "\"", "sget-object v1, Landroid/os/Build;->" + field + ":Ljava/lang/String;", put]
    }
    private static let sdkBlock = [
        "sget v0, Landroid/os/Build$VERSION;->SDK_INT:I",
        "invoke-static {v0}, Ljava/lang/String;->valueOf(I)Ljava/lang/String;",
        "move-result-object v0", "const-string v1, \"sdk\"",
        "invoke-interface {v4, v1, v0}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
    ]

    static func transform(signature: String, isStatic: Bool, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let isBattery = signature == battery
        guard isBattery ? (!isStatic && [".locals 3", ".registers 5"].contains(reg)) :
                (signature == build && isStatic && [".locals 4", ".registers 5"].contains(reg)) else { return nil }
        guard YandexCollectionStructure.matches(code, method: isBattery ? .battery : .build) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") || $0.hasPrefix(".packed-switch") ||
            $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let ix = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix(".") &&
            !lines[$0].hasPrefix(":") && !lines[$0].hasPrefix("#") }
        let ins = ix.map { index -> String in
            var line = lines[index]
            for p in 0..<(isBattery ? 2 : 1) {
                line = line.replacingOccurrences(of: "\\bp" + String(p) + "\\b",
                    with: "v" + String(p + (isBattery ? 3 : 4)), options: .regularExpression)
            }
            return line.replacingOccurrences(of: "const-string/jumbo ", with: "const-string ")
        }
        var ranges: [Range<Int>] = []
        if isBattery {
            guard ins.count == 32, ins[5] == "iget-object v1, v3, " + owner + "->unregisterClient:Lcom/appsflyer/internal/AFg1rSDK;",
                  ins[6] == "iget-object v3, v3, " + owner + "->d:Landroid/content/Context;",
                  ins[7] == "const-string v2, \"batteryLevel\"", ins[8].hasPrefix("if-nez v0, :"),
                  Array(ins[9..<15]) == batteryBlock, Array(ins[24..<30]) == batteryBlock,
                  ins[15] == "sget v3, " + owner + "->getLevel:I",
                  ins[20].hasPrefix("if-nez v3, :"),
                  ins[23] == "return-void", ins[30] == "const/4 v3, 0x0", ins[31] == "throw v3" else { return nil }
            func target(_ line: String, prefix: String) -> Int? {
                let name = String(line.dropFirst(prefix.count))
                let matches = lines.indices.filter { lines[$0] == name }
                guard matches.count == 1, let pos = matches.first else { return nil }
                return ix.firstIndex(where: { $0 > pos })
            }
            guard target(ins[8], prefix: "if-nez v0, ") == 24,
                  target(ins[20], prefix: "if-nez v3, ") == 23 else { return nil }
            ranges = [9..<15, 24..<30]
        } else {
            guard ins.count == 43 else { return nil }
            let first = brandBlock + buildBlock("device", "DEVICE") + buildBlock("product", "PRODUCT")
            let second = buildBlock("model", "MODEL") + buildBlock("deviceType", "TYPE")
            let suffix = first + sdkBlock + second + [
                "sget v4, " + owner + "->getLevel:I",
                "add-int/lit8 v4, v4, 0x1f", "rem-int/lit16 v4, v4, 0x80",
                "sput v4, " + owner + "->AppsFlyerLib:I", "return-void"
            ]
            let start = ins.count - suffix.count
            guard start >= 2, Array(ins.suffix(suffix.count)) == suffix,
                  ins[start-2] == "invoke-virtual {v0}, Ljava/lang/String;->intern()Ljava/lang/String;",
                  ins[start-1] == "move-result-object v0",
                  !lines[ix[start]...].contains(where: { $0.hasPrefix(":") }) else { return nil }
            let secondStart = start + first.count + sdkBlock.count
            ranges = [start..<(start + first.count), secondStart..<(secondStart + second.count)]
        }
        var output = code
        for range in ranges {
            // Existing labels at the first instruction remain valid; an
            // incoming edge into the middle of a removed sequence is rejected.
            guard let first = range.first, let last = range.last,
                  !lines[ix[first]...ix[last]].contains(where: { $0.hasPrefix(":") }) else { return nil }
            for i in range { output[ix[i]] = "    nop" }
        }
        return output
    }
}
