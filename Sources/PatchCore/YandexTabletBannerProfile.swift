import Foundation

/// Browser-owned NtpTabletAdBanner (classes.dex, build 1928364978).
/// Use its existing hide path rather than fabricating a network response
/// or suppressing all SDK callbacks.
enum YandexTabletBannerProfile {
    static let owner = "Ldm60;"
    static let hide = owner + "->c()V"
    static let schedule = owner + "->h(IZ)V"
    static let launch = "Lo6a;->o0(Lrea;Lkotlin/coroutines/CoroutineContext;Luea;Lkotlin/jvm/functions/Function2;I)Ly540;"
    static let rules: [PrivacyProfile.Rule] = ["g()V", "h(IZ)V"].map {
        .init(patch: .yandexTabletBanner, owner: owner, signature: $0, action: .yandexTabletBanner)
    } + [
        .init(patch: .yandexTabletAdStats, owner: owner, signature: "a()V", action: .yandexTabletAdStats),
        .init(patch: .yandexTabletAdStats, owner: "Lej30;", signature: "n(Lcom/yandex/mobile/ads/common/ImpressionData;)V", action: .yandexTabletAdStats)
    ]

    static let eventDispatch = "Lqlr;->y(Lqlr;Ljava/lang/String;Ljava/util/Map;Ljava/util/Map;I)V"

    /// Only discard the specific statistics invocation, not the method's
    /// coroutine scheduling, cancellation, timestamp and field cleanup.
    static func statsBody(owner cls: String, signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let method: YandexCollectionStructure.Method
        if cls == owner && signature == "a()V" {
            guard [".locals 6", ".registers 7"].contains(reg) else { return nil }
            method = .tabletStats
        } else if cls == "Lej30;" && signature == "n(Lcom/yandex/mobile/ads/common/ImpressionData;)V" {
            guard [".locals 4", ".registers 6"].contains(reg) else { return nil }
            method = .tabletImpression
        } else { return nil }
        guard YandexCollectionStructure.matches(code, method: method) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let matches = lines.indices.filter { lines[$0].hasPrefix("invoke-static ") && lines[$0].hasSuffix("}, " + eventDispatch) }
        guard matches.count == 1, let index = matches.first else { return nil }
        var output = code
        output[index] = "    nop"
        return output
    }

    static func replacement(signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let method: YandexCollectionStructure.Method
        switch signature {
        case "g()V":
            guard [".locals 14", ".registers 15"].contains(reg) else { return nil }
            method = .tabletBind
        case "h(IZ)V":
            guard [".locals 10", ".registers 13"].contains(reg) else { return nil }
            method = .tabletSchedule
        default: return nil
        }
        guard YandexCollectionStructure.matches(code, method: method) else { return nil }
        return ["    invoke-virtual {p0}, " + hide, "    return-void"]
    }
}
