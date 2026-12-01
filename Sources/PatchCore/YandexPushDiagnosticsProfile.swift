import Foundation

/// Dedicated diagnostic coroutine launcher in classes7.dex. Do not edit the
/// shared synthetic coroutine, registration, delivery or notification handlers.
enum YandexPushDiagnosticsProfile {
    static let owner = "Lcom/vk/push/core/data/repository/CrashSenderImpl;"
    static let signature = "nonFatalReport(Ljava/lang/Throwable;Lcom/vk/push/core/data/repository/IssueKey;)V"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexPushAnalytics, owner: owner, signature: signature, action: .yandexPushNonFatal)
    ]
    private static let fingerprint = [
        "new-instance v0, Lu1;",
        "const/16 v5, 0xa",
        "const/4 v4, 0x0",
        "move-object v2, v6",
        "move-object v3, v7",
        "move-object v1, v8",
        "invoke-direct/range {v0 .. v5}, Lu1;-><init>(Ljava/lang/Object;Ljava/lang/Object;Ljava/io/Serializable;Lj6a;B)V",
        "const/4 v6, 0x3",
        "iget-object v7, v2, " + owner + "->c:Lrea;",
        "invoke-static {v7, v4, v4, v0, v6}, Lo6a;->o0(Lrea;Lkotlin/coroutines/CoroutineContext;Luea;Lkotlin/jvm/functions/Function2;I)Ly540;",
        "return-void"
    ]

    static func transform(registers: String, code: [String]) -> [String]? {
        guard [".locals 6", ".registers 9"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        guard YandexCollectionStructure.matches(code, method: .pushNonFatal) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(":") || $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") ||
            $0.hasPrefix(".packed-switch") || $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let instructions = lines.filter { !$0.isEmpty && !$0.hasPrefix(".") && !$0.hasPrefix("#") }.map { original -> String in
            var line = original
            for p in 0..<3 {
                line = line.replacingOccurrences(of: "\\bp" + String(p) + "\\b",
                    with: "v" + String(p + 6), options: .regularExpression)
            }
            return line
        }
        guard instructions == fingerprint else { return nil }
        return ["    return-void"]
    }
}
