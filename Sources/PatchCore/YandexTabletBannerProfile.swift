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
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let event: String
        let refs: [String]
        if cls == owner && signature == "a()V" {
            guard [".locals 6", ".registers 7"].contains(reg) else { return nil }
            event = "a_morda_exists_on_ntp"
            refs = ["Lron;->d(Ljava/util/concurrent/CancellationException;)V", "Ljava/lang/System;->currentTimeMillis()J",
                    "Lqx50;->k(Landroid/view/View;)I", owner + "->o:Ljava/lang/Long;", owner + "->p:Ljava/lang/Integer;"]
            guard lines.contains(where: { $0.hasPrefix("const-string") && $0.hasSuffix(", \"duration\"") }) else { return nil }
        } else if cls == "Lej30;" && signature == "n(Lcom/yandex/mobile/ads/common/ImpressionData;)V" {
            guard [".locals 4", ".registers 6"].contains(reg) else { return nil }
            event = "a_morda"
            refs = [owner + "->d()Z", "Landroid/view/View;->getVisibility()I", "Lqx50;->k(Landroid/view/View;)I",
                    "Lron;->d(Ljava/util/concurrent/CancellationException;)V", launch, owner + "->n:Ly540;"]
            guard lines.contains(where: { $0.hasPrefix("const-string") && $0.hasSuffix(", \"session: onNativeAdImpression dataPresent=\"") }) else { return nil }
        } else { return nil }
        let matches = lines.indices.filter { lines[$0].hasPrefix("invoke-static ") && lines[$0].hasSuffix("}, " + eventDispatch) }
        guard matches.count == 1, let index = matches.first,
              refs.allSatisfy({ ref in lines.contains { $0.hasSuffix(ref) } }),
              lines.contains(where: { $0.hasPrefix("const-string") && $0.hasSuffix(", \"visibility_percentage\"") }),
              let eventIndex = lines[..<index].lastIndex(where: { $0.hasPrefix("const-string") && $0.hasSuffix(", \"" + event + "\"") }),
              index - eventIndex <= 12,
              !lines[(eventIndex + 1)..<index].contains(where: { $0.hasPrefix(":") || $0.hasPrefix("invoke-") || $0.hasPrefix("goto") || $0.hasPrefix("if-") }),
              !lines.contains(where: { $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") }) else { return nil }
        var output = code
        output[index] = "    nop"
        return output
    }

    static func replacement(signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = VK62209Profile.instructions(code)
        let refs: [String]
        let literals: [String]
        switch signature {
        case "g()V":
            guard [".locals 14", ".registers 15"].contains(reg) else { return nil }
            refs = [schedule, launch, "Ljb4;->x()V", owner + "->d()Z",
                    "Lron;->d(Ljava/util/concurrent/CancellationException;)V"]
            literals = ["NtpTabletAdBanner", "session: bindAndStart", "force_on_ntp_return",
                        "request_on_open_interval_minutes", "refresh_interval_sec"]
        case "h(IZ)V":
            guard [".locals 10", ".registers 13"].contains(reg) else { return nil }
            refs = ["Lcom/yandex/mobile/ads/common/AdRequest$Builder;-><init>(Ljava/lang/String;)V",
                    "Lcom/yandex/mobile/ads/common/AdRequest$Builder;->setParameters(Ljava/util/Map;)Lcom/yandex/mobile/ads/common/AdRequest$Builder;",
                    "Lcom/yandex/mobile/ads/common/AdRequest$Builder;->build()Lcom/yandex/mobile/ads/common/AdRequest;",
                    "Lcm60;-><init>(Ldm60;IZLcom/yandex/mobile/ads/common/AdRequest;Lj6a;)V", launch]
            literals = ["NtpTabletAdBanner", "ad_unit_id", "ad_request_configuration_parameters",
                        "session: scheduleNativeAdLoad adUnitId="]
        default: return nil
        }
        guard lines.last == "return-void",
              !lines.contains(where: { $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") }),
              refs.allSatisfy({ ref in lines.contains { $0.hasPrefix("invoke-") && $0.hasSuffix("}, " + ref) } }),
              literals.allSatisfy({ literal in lines.contains { $0.hasPrefix("const-string") && $0.hasSuffix(", \"" + literal + "\"") } }) else { return nil }
        return ["    invoke-virtual {p0}, " + hide, "    return-void"]
    }
}
