import Foundation

/// Dedicated AppMetrica senders for assistant readiness in classes4.dex.
/// Preserve the lifecycle and the actual voice interaction state.
enum YandexVoiceAnalyticsProfile {
    static let owner = "Llaa0;"
    static let rules: [PrivacyProfile.Rule] = ["a()V", "b()V"].map {
        .init(patch: .yandexMetrica, owner: owner, signature: $0, action: .yandexVoiceAnalytics)
    }

    static func transform(signature: String, registers: String, code: [String]) -> [String]? {
        guard ["a()V", "b()V"].contains(signature),
              [".locals 2", ".registers 2"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        guard YandexCollectionStructure.matches(code, method: signature == "a()V" ? .voiceReady : .voiceNotReady, registers: registers) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(":") || $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") ||
            $0.hasPrefix(".packed-switch") || $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let instructions = lines.filter { !$0.isEmpty && !$0.hasPrefix(".") && !$0.hasPrefix("#") }.map {
            $0.replacingOccurrences(of: "const-string/jumbo ", with: "const-string ")
        }
        let flag = signature == "a()V" ? "TRUE" : "FALSE"
        guard instructions == [
            "const-string v0, \"is_ready\"",
            "sget-object v1, Ljava/lang/Boolean;->" + flag + ":Ljava/lang/Boolean;",
            "invoke-static {v0, v1}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;",
            "move-result-object v0",
            "invoke-static {v0}, Lkotlin/collections/MapsKt;->mapOf(Lkotlin/Pair;)Ljava/util/Map;",
            "move-result-object v0",
            "const-string v1, \"voice_interaction_service\"",
            "invoke-static {v1, v0}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V",
            "return-void"
        ] else { return nil }
        return ["    return-void"]
    }
}
