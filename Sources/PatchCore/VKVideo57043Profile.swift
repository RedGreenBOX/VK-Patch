import Foundation

/// Verified against VK Видео 2.0 (57043), package com.vk.vkvideo.
/// Avoid deleting SDK classes or disabling a generic transport.
enum VKVideo57043Profile {
    static let myTracker = "Lcom/my/tracker/MyTracker;"
    static let trackerEngine = "Lcom/my/tracker/obfuscated/g1;"
    static let trackerConfig = "Lcom/my/tracker/obfuscated/c3;"
    static let tracker = "Lcom/vk/metrics/eventtracking/VkMainTracker;"
    static let event = "Lcom/vk/metrics/eventtracking/Event;"
    static let banner = "Luf3/d;"

    // Shared Google wrappers have the same public signatures, but different
    // obfuscated delegate types in the two APKs.
    static let measurementAlternatives: [String: String] = [
        "Lxsna/uzg1;->b(Ljava/lang/String;)V": "Lzh/w5;->b(Ljava/lang/String;)V",
        "Lxsna/uzg1;->c(Ljava/lang/String;)V": "Lzh/w5;->c(Ljava/lang/String;)V",
        "Lxsna/uzg1;->a(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V":
            "Lzh/w5;->a(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V"
    ]

    static let bannerCalls = [
        banner + "->a()V",
        "Lnp/b;-><init>(ILuo/c;Landroid/content/Context;)V",
        "Lso/b;->e(Ljava/lang/String;Ljava/lang/String;)V",
        "Lnp/b;->m(Lnp/b$c;)V",
        "Lnp/b;->j(Lnp/b$b;)V",
        "Lnp/b;->h()V"
    ]
    static func clearBanner(owner: String, instructions: [String]) -> [String]? {
        guard owner == banner || owner == VKVideo58126Profile.banner else { return nil }
        let calls = Set(instructions.compactMap { line -> String? in
            guard line.hasPrefix("invoke-"), let range = line.range(of: "}, ") else { return nil }
            return String(line[range.upperBound...])
        })
        guard bannerCalls.allSatisfy({ calls.contains($0.replacingOccurrences(of: banner + "->", with: owner + "->")) }),
              ["request_id", "video_id", "device_id", "user_id"].allSatisfy({ value in
                  instructions.contains { line in
                      (line.hasPrefix("const-string ") || line.hasPrefix("const-string/jumbo ")) &&
                          line.hasSuffix(", \"" + value + "\"")
                  }
              }) else { return nil }
        // The original method calls a() to cancel/clear the previous banner.
        // a() emits the existing no-banner state when a request is active.
        return ["    invoke-virtual {p0}, \(owner)->a()V", "    return-void"]
    }

    static let rules: [PrivacyProfile.Rule] = {
        var result: [PrivacyProfile.Rule] = []
        let entries: [(String, String)] = [
            ("flush()V", trackerEngine + "->a()V"),
            ("trackAdEvent(Lcom/my/tracker/ads/AdEvent;)V", trackerEngine + "->a(Lcom/my/tracker/ads/AdEvent;)V"),
            ("trackAppGalleryPurchaseEvent(Ljava/lang/Object;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V", trackerEngine + "->a(Ljava/lang/Object;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackEvent(Ljava/lang/String;)V", myTracker + "->trackEvent(Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackEvent(Ljava/lang/String;Ljava/util/Map;)V", trackerEngine + "->a(Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackInviteEvent()V", myTracker + "->trackInviteEvent(Ljava/util/Map;)V"),
            ("trackInviteEvent(Ljava/util/Map;)V", trackerEngine + "->a(Ljava/util/Map;)V"),
            ("trackLaunchManually(Landroid/app/Activity;)V", trackerEngine + "->a(Landroid/app/Activity;)V"),
            ("trackLevelEvent()V", myTracker + "->trackLevelEvent(Ljava/util/Map;)V"),
            ("trackLevelEvent(ILjava/util/Map;)V", trackerEngine + "->a(ILjava/util/Map;)V"),
            ("trackLevelEvent(Ljava/util/Map;)V", trackerEngine + "->b(Ljava/util/Map;)V"),
            ("trackLoginEvent(Ljava/lang/String;Ljava/lang/String;)V", myTracker + "->trackLoginEvent(Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackLoginEvent(Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V", trackerEngine + "->a(Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackMiniAppEvent(Lcom/my/tracker/miniapps/MiniAppEvent;)V", trackerEngine + "->a(Lcom/my/tracker/miniapps/MiniAppEvent;)V"),
            ("trackPurchaseEvent(Lorg/json/JSONObject;Lorg/json/JSONObject;Ljava/lang/String;)V", myTracker + "->trackPurchaseEvent(Lorg/json/JSONObject;Lorg/json/JSONObject;Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackPurchaseEvent(Lorg/json/JSONObject;Lorg/json/JSONObject;Ljava/lang/String;Ljava/util/Map;)V", trackerEngine + "->a(Lorg/json/JSONObject;Lorg/json/JSONObject;Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackRegistrationEvent(Ljava/lang/String;Ljava/lang/String;)V", myTracker + "->trackRegistrationEvent(Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V"),
            ("trackRegistrationEvent(Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V", trackerEngine + "->b(Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;)V")
        ]
        for (signature, marker) in entries {
            result.append(.init(patch: .videoMyTracker, owner: myTracker, signature: signature,
                                action: .guardedNoReport(true, [marker])))
        }
        // c3's direct boolean field getters, traced from the public
        // isAutotrackingPurchaseEnabled/isTracking* configuration accessors.
        // Reuse the exact primitive boolean-field rewrite, not a name heuristic.
        for (signature, field) in [("s()Z", "h"), ("u()Z", "g"), ("v()Z", "e"), ("w()Z", "i"), ("x()Z", "j")] {
            result.append(.init(patch: .videoMyTrackerConfig, owner: trackerConfig, signature: signature,
                                action: .vpnGetter(field, false)))
        }
        result += [
            .init(patch: .videoVKTracker, owner: tracker, signature: "g(" + event + ")V",
                  action: .guardedNoReport(false, [
                    "Lzd/e;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V",
                    tracker + "->k()Ljava/util/List;",
                    "Ljava/util/List;->add(Ljava/lang/Object;)Z"
                  ])),
            .init(patch: .videoVKTracker, owner: tracker, signature: "r(" + event + ")V",
                  action: .guardedNoReport(false, [
                    event + "->a()Ljava/util/Set;",
                    tracker + "->m()Ljava/util/Set;",
                    "Ljava/util/Set;->containsAll(Ljava/util/Collection;)Z",
                    tracker + "->j(Lkotlin/jvm/functions/Function1;)V"
                  ])),
            .init(patch: .videoVKTracker, owner: "Low3/d;", signature: "g(" + event + ")V",
                  action: .guardedNoReport(false, [
                    "Ljava/util/LinkedHashMap;-><init>(Ljava/util/Map;)V",
                    "La33/u;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V",
                    "Low3/d;->k(Lkotlin/jvm/functions/Function0;)V"
                  ])),
            .init(patch: .videoBannerRequests, owner: banner, signature: "b(Ljava/lang/String;Ljava/lang/String;)V",
                  action: .guardedClearBanner)
        ]
        return result
    }()
}
