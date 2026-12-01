import Foundation

/// Dedicated AppsFlyer collectors with an existing "identifier unavailable"
/// return contract. No system identifiers or shared device APIs are changed.
enum YandexAutomaticAdvertisingIDProfile {
    static let owner = "Lcom/appsflyer/internal/AFb1jSDK;"
    static let amazon = "i_(Landroid/content/ContentResolver;)Lcom/appsflyer/internal/AFb1mSDK;"
    static let oaid = "registerClient(Landroid/content/Context;)Lcom/appsflyer/internal/AFb1mSDK;"
    static let rules: [PrivacyProfile.Rule] = [amazon, oaid].map {
        .init(patch: .yandexAppsFlyerPrivacy, owner: owner, signature: $0, action: .yandexAutomaticAdvertisingID)
    }

    private static let flag = owner + "->AFKeystoreWrapper:Ljava/lang/Boolean;"
    private static let sdk = "Lcom/appsflyer/internal/AFa1tSDK;"
    private static let dep = "Lcom/appsflyer/internal/AFd1xSDK;"
    private static let result = "Lcom/appsflyer/internal/AFb1mSDK;"
    private static let constructor = result + "-><init>(Ljava/lang/String;Ljava/lang/Boolean;)V"
    private static let logger = "Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;"
    private static let tag = "Lcom/appsflyer/sdk_base/logger/LogTag;->ADVERTISING_ID:Lcom/appsflyer/sdk_base/logger/LogTag;"
    private static let secure = "Landroid/provider/Settings$Secure;"
    private static let client = "Lcom/appsflyer/oaid/OaidClient;"
    private static let info = "Lcom/appsflyer/oaid/OaidClient$Info;"
    private static let level = "Lcom/appsflyer/AFLogger$LogLevel;"
    private static let amazonRefs = [
        flag, "Ljava/lang/Boolean;->booleanValue()Z",
        sdk + "->d()" + sdk, sdk + "->d:Lcom/appsflyer/internal/AFd1ySDK;",
        dep + "->v()Lcom/appsflyer/AppsFlyerProperties;", "\"amazon_aid\"",
        "Lcom/appsflyer/AppsFlyerProperties;->getString(Ljava/lang/String;)Ljava/lang/String;",
        "\"Amazon\"", "Landroid/os/Build;->MANUFACTURER:Ljava/lang/String;",
        "Ljava/lang/Object;->equals(Ljava/lang/Object;)Z", "\"limit_ad_tracking\"",
        secure + "->getInt(Landroid/content/ContentResolver;Ljava/lang/String;I)I",
        "\"advertising_id\"", secure + "->getString(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;",
        result, "Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;", constructor,
        secure + "->getString(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;",
        logger, tag, "\"Failed to fetch Amazon Advertising ID: ad tracking may be limited\"",
        "Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->e(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;Ljava/lang/Throwable;)V",
        "\"\"", result, "Ljava/lang/Boolean;->TRUE:Ljava/lang/Boolean;", constructor
    ]
    private static let oaidRefs = [
        sdk + "->d()" + sdk, sdk + "->d:Lcom/appsflyer/internal/AFd1ySDK;",
        dep + "->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;",
        owner + "->registerClient:Ljava/lang/String;", flag, "Ljava/lang/Boolean;->booleanValue()Z",
        client, client + "-><init>(Landroid/content/Context;)V",
        "Lcom/appsflyer/internal/AFc1gSDK;->getInstance:" + level, level + "->getLevel()I",
        level + "->NONE:" + level, level + "->getLevel()I",
        client + "->setLogging(Z)V", client + "->fetch()" + info,
        info + "->getId()Ljava/lang/String;", info + "->getLat()Ljava/lang/Boolean;",
        logger, tag, "\"OAID library not available in application\"",
        "Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->d(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V",
        result, constructor, "Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;",
        result + "->unregisterClient:Ljava/lang/Boolean;"
    ]

    // Opcodes are normalized only for equivalent smali encodings.
    private static let amazonOps = "sget-object const/4 if-eqz invoke-virtual move-result if-eqz goto return-object if-nez return-object invoke-static move-result-object iget-object invoke-interface move-result-object const-string invoke-virtual move-result-object if-nez const-string sget-object invoke-virtual move-result if-eqz const-string const/4 invoke-static move-result const-string if-nez invoke-static move-result-object new-instance sget-object invoke-direct return-object if-ne return-object invoke-static move-result-object goto move-exception sget-object sget-object const-string invoke-virtual const-string new-instance sget-object invoke-direct return-object return-object"
    private static let oaidOps = "invoke-static move-result-object iget-object invoke-interface move-result-object sget-object const/4 const/4 if-eqz move goto move const/4 if-eqz move-object goto sget-object if-eqz invoke-virtual move-result if-eqz goto move-object move-object goto new-instance invoke-direct iget-object invoke-virtual move-result sget-object invoke-virtual move-result if-le move invoke-virtual invoke-virtual move-result-object if-eqz invoke-virtual move-result-object invoke-virtual move-result-object move-object goto move-object goto move-object sget-object sget-object const-string invoke-virtual goto if-eqz new-instance invoke-direct invoke-static move-result-object iput-object return-object return-object"

    static func transform(signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let isAmazon = signature == amazon
        guard isAmazon || signature == oaid else { return nil }
        guard (isAmazon ? [".locals 4", ".registers 5"] : [".locals 6", ".registers 7"]).contains(reg) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix("monitor-") || $0.hasPrefix(".packed-switch") ||
            $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }),
        lines.contains(where: { $0.hasPrefix(".catch ") || $0.hasPrefix(".catchall ") }) else { return nil }
        let instructions = lines.filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix(".") && !$0.hasPrefix(":") }
        var ops: [String] = []
        var refs: [String] = []
        for line in instructions {
            let raw = String(line.prefix(while: { !$0.isWhitespace }))
            let op: String
            if raw == "const-string/jumbo" { op = "const-string" }
            else if ["goto/16", "goto/32"].contains(raw) { op = "goto" }
            else if raw.hasSuffix("/range") { op = String(raw.dropLast(6)) }
            else { op = raw }
            ops.append(op)
            if op == "const-string" {
                guard let quote = line.firstIndex(of: "\""), line.hasSuffix("\"") else { return nil }
                refs.append(String(line[quote...]))
            } else if op.hasPrefix("invoke-") {
                guard let sep = line.range(of: "}, ") else { return nil }
                refs.append(String(line[sep.upperBound...]))
            } else if ["sget-object", "iget-object", "iput-object", "new-instance"].contains(op) {
                guard let sep = line.range(of: ", ", options: .backwards) else { return nil }
                refs.append(String(line[sep.upperBound...]))
            }
        }
        let expected = (isAmazon ? amazonOps : oaidOps).split(separator: " ").map(String.init)
        let zero = isAmazon ? "v1" : "v5"
        guard ops == expected, refs == (isAmazon ? amazonRefs : oaidRefs),
              instructions.contains("const/4 " + zero + ", 0x0"),
              instructions.last == "return-object " + zero else { return nil }
        return ["    const/4 v0, 0x0", "    return-object v0"]
    }
}
