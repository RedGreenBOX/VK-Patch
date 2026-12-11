import Foundation

/// Reference changes verified against VK Video 2.2 (58126).
enum VKVideo58126Profile {
    static let versionCode = "58126"
    static let banner = "Ltf3/d;"
    static let fetchOwner = "Lk83/u;"
    static let adsService = "Lk83/p;"
    static let optionalFactory = "Lv52/a1$a;->a()Lv52/a1;"

    private static let searchBanner = "Lcom/vk/catalog2/common/ui/holders/ads/AdSearchBannerVh;"
    static let additionalAdRules: [PrivacyProfile.Rule] = {
        let response = "Lcom/vk/api/generated/video/dto/"
        let getters = [
            ("a", "VideoVideoAdsBannersDto", "banners"),
            ("b", "VideoVideoAdsMobileDto", "mobileInstream"),
            ("c", "VideoVideoAdsSportDto", "sport")
        ].map { method, type, field in
            PrivacyProfile.Rule(patch: .videoNetworkAds, owner: response + "VideoGetAdsResponseDto;",
                                signature: method + "()" + response + type + ";", action: .videoNullableAdField(field))
        }
        return getters + [
            .init(patch: .videoBannerRequests, owner: searchBanner,
                  signature: "y5(Lcom/vk/catalog2/common/dto/api/ui/UIBlock;)V",
                  action: .guardedNoReport(false, [
                    "Ls33/g;->setPlaceholderImage(I)V",
                    "Lcom/vk/catalog2/common/ui/holders/ads/a;->a(Ljava/lang/String;Ljava/lang/String;Lkotlin/jvm/functions/Function1;)V"
                  ])),
            .init(patch: .videoBannerRequests, owner: searchBanner,
                  signature: "d4(Landroid/view/LayoutInflater;Landroid/view/ViewGroup;Landroid/os/Bundle;)Landroid/view/View;",
                  action: .videoSearchBannerLayout)
        ]
    }()

    static func hideSearchBanner(registers: String, code: [String]) -> [String]? {
        let instructions = VK62209Profile.instructions(code)
        let declaration = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        // Both literals are layouts dedicated to catalog search ads in 58126.
        guard [".locals 3", ".registers 7"].contains(declaration),
              instructions.contains("const v0, 0x7f0e07d6"),
              instructions.contains("const v0, 0x7f0e0121"),
              instructions.contains("invoke-virtual {p1, v0, p2, v1}, Landroid/view/LayoutInflater;->inflate(ILandroid/view/ViewGroup;Z)Landroid/view/View;"),
              instructions.filter({ $0.hasPrefix("return") }) == ["return-object p1"],
              instructions.last == "return-object p1",
              let index = code.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "return-object p1" }) else { return nil }
        var result = code
        result.insert(contentsOf: [
            "    const/16 v0, 0x8",
            "    invoke-virtual {p1, v0}, Landroid/view/View;->setVisibility(I)V"
        ], at: index)
        return result
    }

    private static let types = ["Luf3/d;": banner, "Ll83/w;": fetchOwner, "Ll83/r;": adsService,
                                "Low3/d;": "Lnw3/e;", "Lly0/b;": "Lmy0/b;"]

    static let aliases = Dictionary(uniqueKeysWithValues: (VKVideo57043Profile.rules + VKVideoNetworkProfile.rules).compactMap { rule -> (String, String)? in
        guard let owner = types[rule.owner] else { return nil }
        return (owner + "->" + rule.signature.replacingOccurrences(of: rule.owner, with: owner), rule.id)
    })

    static func invokeAlternative(for patch: Patch, owner: String, marker: String) -> String? {
        switch patch {
        case .videoVKTracker where owner == VKVideo57043Profile.tracker:
            return marker == "Lzd/e;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" ? "Lo40/c;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" : nil
        case .videoVKTracker where owner == "Lnw3/e;":
            if marker == "La33/u;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" { return "Lc0;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" }
            return marker.replacingOccurrences(of: "Low3/d;->", with: "Lnw3/e;->")
        case .videoAdStats, .videoUsageStats:
            guard owner == banner || owner == "Lmy0/b;" else { return nil }
            if marker == "Ltj5/a;->g()Lvj5/d;" { return "Luj5/a;->g()Lwj5/d;" }
            return marker.replacingOccurrences(of: "Lwj5/", with: "Lxj5/")
        default:
            return nil
        }
    }
}
