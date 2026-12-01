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
