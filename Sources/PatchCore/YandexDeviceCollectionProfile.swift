import Foundation

/// Narrow, build-specific SDK privacy rules. Preserve the existing opt-out
/// contract and do not touch the event's signature or shared Android APIs.
enum YandexDeviceCollectionProfile {
    static let owner = "Lcom/appsflyer/internal/AFg1kSDK;"
    static let identifiers = "registerClient(Ljava/util/Map;Ljava/lang/String;)V"
    static let device = "registerClient(Lcom/appsflyer/internal/AFh1eSDK;)V"
    static let rules: [PrivacyProfile.Rule] = [identifiers, device].map {
        .init(patch: .yandexAppsFlyerPrivacy, owner: owner, signature: $0, action: .yandexDeviceCollection)
    }

    private static let config = "Lcom/appsflyer/internal/AFc1gSDK;"
    private static let put = "Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
    private static let eventMap = "Lcom/appsflyer/internal/AFh1eSDK;->AFKeystoreWrapper:Ljava/util/Map;"
    private static let cell = """
    invoke-direct {v4, v1}, Lcom/appsflyer/internal/AFg1kSDK;->getSdkVersion(Ljava/util/Map;)V
    iget-object v5, v4, Lcom/appsflyer/internal/AFg1kSDK;->d:Landroid/content/Context;
    invoke-virtual {v5}, Landroid/content/Context;->getResources()Landroid/content/res/Resources;
    move-result-object v5
    invoke-virtual {v5}, Landroid/content/res/Resources;->getConfiguration()Landroid/content/res/Configuration;
    move-result-object v5
    iget v5, v5, Landroid/content/res/Configuration;->mcc:I
    invoke-static {v5}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v5
    const-string v0, "mcc"
    invoke-static {v0, v5}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v5
    iget-object v0, v4, Lcom/appsflyer/internal/AFg1kSDK;->d:Landroid/content/Context;
    invoke-virtual {v0}, Landroid/content/Context;->getResources()Landroid/content/res/Resources;
    move-result-object v0
    invoke-virtual {v0}, Landroid/content/res/Resources;->getConfiguration()Landroid/content/res/Configuration;
    move-result-object v0
    iget v0, v0, Landroid/content/res/Configuration;->mnc:I
    invoke-static {v0}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v0
    const-string v2, "mnc"
    invoke-static {v2, v0}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v0
    filled-new-array {v5, v0}, [Lkotlin/Pair;
    move-result-object v5
    invoke-static {v5}, Lkotlin/collections/a;->d([Lkotlin/Pair;)Ljava/util/Map;
    move-result-object v5
    const-string v0, "cell"
    invoke-interface {v1, v0, v5}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    """.components(separatedBy: "\n")
    private static let signatureBlock = """
    filled-new-array {v4}, [Ljava/lang/Object;
    move-result-object v5
    invoke-static {v4}, Ljava/lang/System;->identityHashCode(Ljava/lang/Object;)I
    move-result v4
    const v0, 0x438d61b0
    const v2, -0x438d61af
    invoke-static {v5, v0, v2, v4}, Lcom/appsflyer/internal/AFg1kSDK;->AFLogger([Ljava/lang/Object;III)Ljava/lang/Object;
    move-result-object v4
    check-cast v4, Ljava/lang/String;
    const-string v5, "sig"
    invoke-interface {v1, v5, v4}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    """.components(separatedBy: "\n")
    private static let tail = """
    invoke-static {}, Lcom/appsflyer/internal/AFg1kSDK;->d()J
    move-result-wide v4
    invoke-static {v4, v5}, Ljava/lang/Long;->valueOf(J)Ljava/lang/Long;
    move-result-object v4
    const-string v5, "last_boot_time"
    invoke-interface {v1, v5, v4}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    const-string v4, "disk"
    invoke-static {}, Lcom/appsflyer/internal/AFg1kSDK;->w()Ljava/lang/String;
    move-result-object v5
    invoke-interface {v1, v4, v5}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
    """.components(separatedBy: "\n")

    static func transform(signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let isID = signature == identifiers
        guard isID || signature == device,
              (isID ? [".locals 7", ".registers 10"] : [".locals 4", ".registers 6"]).contains(reg) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") || $0.hasPrefix(".packed-switch") ||
            $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let ix = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix(".") &&
            !lines[$0].hasPrefix(":") && !lines[$0].hasPrefix("#") }
        let ins = ix.map { index -> String in
            var line = lines[index]
            for p in 0..<(isID ? 3 : 2) {
                line = line.replacingOccurrences(of: "\\bp" + String(p) + "\\b",
                    with: "v" + String(p + (isID ? 7 : 4)), options: .regularExpression)
            }
            return line.replacingOccurrences(of: "const-string/jumbo ", with: "const-string ")
        }
        var output = code
        if isID {
            guard ins.count == 63,
                  ins[0] == "iget-object v0, v7, " + owner + "->afInfoLog:" + config,
                  ins[1] == "iget-boolean v1, v0, " + config + "->values:Z",
                  ins[2].hasPrefix("if-eqz v1, :"),
                  Array(ins[3...7]) == [
                      "const-string v7, \"deviceTrackingDisabled\"", "const-string v9, \"true\"",
                      "invoke-interface {v8, v7, v9}, " + put, "return-void",
                      "iget-object v0, v0, " + config + "->afErrorLog:Ljava/lang/String;"
                  ],
                  ins.last == "return-void",
                  !lines[0..<ix[6]].contains(where: { $0.hasPrefix(":") }),
                  [
                    "const-string v1, \"imei\"", "const-string v1, \"androidIdCached\"",
                    "const-string v0, \"android_id\"", "const-string v7, \"oaid\"",
                    "invoke-direct {v7, v9}, " + owner + "->AFLogger(Ljava/lang/String;)Ljava/lang/String;",
                    "invoke-static {v7}, Lcom/appsflyer/internal/AFb1jSDK;->registerClient(Landroid/content/Context;)Lcom/appsflyer/internal/AFb1mSDK;"
                  ].allSatisfy({ ins.contains($0) }) else { return nil }
            let target = String(ins[2].dropFirst("if-eqz v1, ".count))
            let positions = lines.indices.filter { lines[$0] == target }
            guard positions.count == 1, let pos = positions.first, pos > ix[6], pos < ix[7] else { return nil }
            output[ix[2]] = "    nop"
            return output
        }
        let suffix = cell + signatureBlock + tail
        guard ins.count == 81, ins.count >= suffix.count,
              Array(ins.suffix(suffix.count)) == suffix,
              ins.filter({ $0 == "iget-object v1, v5, " + eventMap }).count == 1 else { return nil }
        let start = ins.count - suffix.count
        // No incoming edges or payloads into the contiguous tail. Every
        // removed register definition is overwritten before its next use.
        guard !lines[ix[start]...].contains(where: { $0.hasPrefix(":") }) else { return nil }
        for i in (start + 1)..<(start + cell.count) { output[ix[i]] = "    nop" }
        let tailStart = start + cell.count + signatureBlock.count
        for i in tailStart..<(ins.count - 1) { output[ix[i]] = "    nop" }
        return output
    }
}
