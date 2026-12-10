import Foundation

/// VK Video 57043: dedicated ad request and telemetry boundaries.
/// Empty results are taken from the original methods' own fallback paths.
enum VKVideoNetworkProfile {
    static let fetchOwner = "Ll83/w;"
    static let adsService = "Ll83/r;"
    static let optionalFactory = "Lv52/x0$a;->a()Lv52/x0;"
    static let emptyCompletable = "Lio/reactivex/rxjava3/internal/operators/completable/i;->a:Lio/reactivex/rxjava3/internal/operators/completable/i;"
    static let fetchCalls = [
        "Lokhttp3/internal/connection/e;->execute()Lokhttp3/d0;",
        "Lokhttp3/d0;->o()Z",
        "Lorg/json/JSONObject;->optJSONArray(Ljava/lang/String;)Lorg/json/JSONArray;",
        "Ll83/x$a;-><init>(Lz83/q;Ljava/util/ArrayList;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/Long;)V",
        optionalFactory
    ]
    static let fetchStrings = ["trackingLink", "statistics", "playheadViewabilityValue"]
    static let trackingCalls = [
        "Ls43/i;-><init>(Ljava/lang/String;Ljs/b;Ljs/c;)V",
        "Ls43/i;->n(Ls43/i;Ljava/lang/String;Ljava/lang/String;II)V",
        "Ls43/g;->a(Ljs/a;)Ls43/a;",
        "Lqt/e;->V(Lqt/e;)Lio/reactivex/rxjava3/internal/operators/observable/p0;"
    ]
    static let trackingStrings = ["video.trackAdEvent", "banner_id", "section_key", "device_id"]

    static let rules: [PrivacyProfile.Rule] = {
        var r: [PrivacyProfile.Rule] = [
            .init(patch: .videoNetworkAds, owner: fetchOwner, signature: "call()Ljava/lang/Object;", action: .videoEmptyAdResponse),
            .init(patch: .videoAdStats, owner: adsService, signature: "b(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Lio/reactivex/rxjava3/core/a;", action: .videoEmptyAdTracking),
            .init(patch: .videoAdStats, owner: "Luf3/d;",
                  signature: "d(Lcom/vk/stat/scheme/MobileOfficialAppsVideoStat$TypeAdsBottomBanner$EventSubtype;Ljava/lang/String;Ljava/lang/Long;)V",
                  action: .guardedNoReport(false, [
                    "Lcom/vk/stat/scheme/MobileOfficialAppsVideoStat$TypeAdsBottomBanner;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsVideoStat$TypeAdsBottomBanner$EventSubtype;Ljava/lang/String;Ljava/lang/Long;Ljava/lang/Long;Ljava/lang/Long;Lcom/vk/stat/scheme/CommonVideoStat$TypeVsidItem;)V",
                    "Lwj5/n;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeView;)V",
                    "Ltj5/a;->g()Lvj5/d;"
                  ])),
            .init(patch: .videoUsageStats, owner: "Lly0/b;",
                  signature: "g(Lly0/b;Lcom/vk/stat/scheme/CommonOnboardingRecomThemesStat$TypeRecomThemesItem$EventType;)V",
                  action: .guardedNoReport(true, [
                    "Lcom/vk/stat/scheme/CommonOnboardingRecomThemesStat$TypeRecomThemesItem;-><init>(Lcom/vk/stat/scheme/CommonOnboardingRecomThemesStat$TypeRecomThemesItem$EventType;Ljava/util/List;)V",
                    "Lwj5/i;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeAction;)V",
                    "Ltj5/a;->g()Lvj5/d;"
                  ]))
        ]
        let my = VKVideo57043Profile.myTracker
        let engine = VKVideo57043Profile.trackerEngine
        for (signature, marker) in [
            ("incrementEventTimeSpent(I)V", engine + "->a(I)V"),
            ("startAnytimeTimeSpent(I)V", my + "->a(IZ)V"),
            ("startForegroundTimeSpent(I)V", my + "->a(IZ)V"),
            ("stopAnytimeTimeSpent(I)V", engine + "->b(IZ)V"),
            ("stopForegroundTimeSpent(I)V", engine + "->b(IZ)V")
        ] {
            r.append(.init(patch: .videoUsageStats, owner: my, signature: signature, action: .guardedNoReport(true, [marker])))
        }
        return r
    }()

    static func replacement(rule: PrivacyProfile.Rule, isStatic: Bool, instructions: [String], actualOwner: String? = nil) -> [String]? {
        let calls = Set(instructions.compactMap { line -> String? in
            guard line.hasPrefix("invoke-"), let range = line.range(of: "}, ") else { return nil }
            return String(line[range.upperBound...])
        })
        func hasStrings(_ values: [String]) -> Bool {
            values.allSatisfy { value in instructions.contains { line in
                (line.hasPrefix("const-string ") || line.hasPrefix("const-string/jumbo ")) &&
                    line.hasSuffix(", \"" + value + "\"")
            } }
        }
        switch rule.action {
        case .videoEmptyAdResponse:
            let current = actualOwner == VKVideo58126Profile.fetchOwner
            let factory = current ? VKVideo58126Profile.optionalFactory : optionalFactory
            let required = current ? [
                "Lokhttp3/internal/connection/e;->execute()Lokhttp3/e0;", "Lokhttp3/e0;->o()Z",
                "Lorg/json/JSONObject;->optJSONArray(Ljava/lang/String;)Lorg/json/JSONArray;",
                "Lk83/w$a;-><init>(Ly83/q;Ljava/util/ArrayList;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/Long;)V", factory
            ] : fetchCalls
            guard rule.owner == fetchOwner, !isStatic, Set(required).isSubset(of: calls),
                  hasStrings(fetchStrings), instructions.contains(where: { $0.hasPrefix("return-object ") }) else { return nil }
            return ["    invoke-static {}, \(factory)", "    move-result-object v0", "    return-object v0"]
        case .videoEmptyAdTracking:
            let required = actualOwner == VKVideo58126Profile.adsService ? trackingCalls.map {
                $0.replacingOccurrences(of: "Lqt/e;->V(Lqt/e;)", with: "Lqt/k;->V(Lqt/k;)")
            } : trackingCalls
            guard rule.owner == adsService, isStatic, Set(required).isSubset(of: calls),
                  hasStrings(trackingStrings),
                  instructions.contains(where: { $0.hasPrefix("sget-object ") && $0.hasSuffix(", " + emptyCompletable) }) else { return nil }
            return ["    sget-object v0, \(emptyCompletable)", "    return-object v0"]
        default: return nil
        }
    }
}
