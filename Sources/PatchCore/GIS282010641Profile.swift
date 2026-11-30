import Foundation

/// 2GIS 7.32.0.641.22 / 282010641. Exact DEX definitions and invoke
/// references inspected from the supplied APK. No native library patching.
enum GIS282010641Profile {
    static let apps = "Lru/dublgis/statistic/providers/AppsFlyerProvider;"
    static let my = "Lru/dublgis/statistic/providers/MyTrackerProvider;"
    static let cs = "Lru/dublgis/statistic/providers/ClickstreamProvider;"
    static let options = "Lru/dublgis/qsdk/V4options;->contains(Landroid/content/Context;Ljava/lang/String;)Z"
    static let rules: [PrivacyProfile.Rule] = baseRules + huaweiRules + additionalRules
    private static let baseRules: [PrivacyProfile.Rule] = [
        .init(patch: .gisAppsFlyer, owner: apps, signature: "isDisabled(Landroid/content/Context;)Z",
              action: .gisReturn(true, [options], ["--gatest"], "true")),
        .init(patch: .gisAppsFlyer, owner: apps, signature: "getAppsFlyerUID(Landroid/content/Context;)Ljava/lang/String;",
              action: .gisReturn(true, ["Lcom/appsflyer/AppsFlyerLib;->getAppsFlyerUID(Landroid/content/Context;)Ljava/lang/String;"],
                                 ["No instance, won't get UID"], "null")),
        .init(patch: .gisAppsFlyer, owner: apps, signature: "trackEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V",
              action: .guardedNoReport(false, ["Lcom/appsflyer/AppsFlyerLib;->logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V"])),
        .init(patch: .gisMyTracker, owner: my, signature: "start(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Lru/dublgis/statistic/providers/MyTrackerProvider;",
              action: .gisReturn(true, [options, "Lcom/my/tracker/MyTracker;->initTracker(Ljava/lang/String;Landroid/app/Application;)V"],
                                 ["Not starting MyTracker for analytics test mode."], "null")),
        .init(patch: .gisMyTracker, owner: my, signature: "setUserProperty(Ljava/lang/String;Ljava/lang/String;)V",
              action: .guardedNoReport(false, ["Lcom/my/tracker/MyTrackerParams;->setCustomParam(Ljava/lang/String;Ljava/lang/String;)Lcom/my/tracker/MyTrackerParams;"])),
        .init(patch: .gisMyTracker, owner: my, signature: "trackEvent(Ljava/lang/String;Ljava/util/Map;)V",
              action: .guardedNoReport(false, ["Lcom/my/tracker/MyTracker;->trackEvent(Ljava/lang/String;Ljava/util/Map;)V"])),
        .init(patch: .gisClickstream, owner: cs, signature: "trackTechEvent(Ljava/lang/String;Ljava/util/Map;)V",
              action: .guardedNoReport(false, ["Lvg2;-><init>(Ljava/lang/String;Ljava/util/HashMap;I)V", cs + "->enqueue(Ljava/lang/Runnable;)V"])),
        .init(patch: .gisAdvertisingID, owner: "Lru/dublgis/qsdk/AdvertisementInfoGMS;",
              signature: "getAdvertisingIdInfo(Landroid/content/Context;)Lru/dublgis/qsdk/AdvertisementInfo;",
              action: .gisReturn(true, ["Lcom/google/android/gms/ads/identifier/AdvertisingIdClient;->getAdvertisingIdInfo(Landroid/content/Context;)Lcom/google/android/gms/ads/identifier/AdvertisingIdClient$Info;",
                                       "Lru/dublgis/qsdk/AdvertisementInfo;-><init>(Ljava/lang/String;Z)V"],
                                 ["getAdvertisingIdInfo: Google Play Services are not available."], "null")),
        .init(patch: .gisAdvertisingID, owner: "Lru/dublgis/qsdk/AdvertisementInfoHMS;",
              signature: "getAdvertisingIdInfo(Landroid/content/Context;)Lru/dublgis/qsdk/AdvertisementInfo;",
              action: .gisReturn(true, ["Lcom/huawei/hms/ads/identifier/AdvertisingIdClient;->getAdvertisingIdInfo(Landroid/content/Context;)Lcom/huawei/hms/ads/identifier/AdvertisingIdClient$Info;",
                                       "Lru/dublgis/qsdk/AdvertisementInfo;-><init>(Ljava/lang/String;Z)V"],
                                 ["[OAID] API is not available, avoid reading."], "null")),
        .init(patch: .gisTracer, owner: "Lru/dublgis/dgismobile/TracerApplicationManifest;", signature: "isDisabled()Z",
              action: .gisReturn(false, [], [], "true")),
        .init(patch: .gisAIAnalytics, owner: "Lru/dublgis/ai/agent/integration/analytics/AnalyticsPluginImpl;",
              signature: "dispatch(La40;)V",
              action: .guardedNoReport(false, ["La40;->getName()Ljava/lang/String;", "La40;->getParams()Ljava/util/Map;",
                                               "Lkotlin/jvm/functions/Function1;->invoke(Ljava/lang/Object;)Ljava/lang/Object;"]))
    ]

    private static let huaweiRules: [PrivacyProfile.Rule] = {
        let hatool = "Lcom/huawei/hms/hatool/HmsHiAnalyticsUtils;"
        let delegate = "Lcom/huawei/hms/hatool/a;"
        let support = "Lcom/huawei/hms/support/hianalytics/HiAnalyticsUtils;"
        let cp = "Lcom/huawei/hms/stats/HiAnalyticsOfCpUtils;"
        let switcher = "Lcom/huawei/hms/utils/AnalyticsSwitchHolder;->getAndRefreshAnalyticsState(Landroid/content/Context;)I"
        var result: [PrivacyProfile.Rule] = []
        for (signature, target) in [
            ("onEvent(ILjava/lang/String;Ljava/util/LinkedHashMap;)V", "a(ILjava/lang/String;Ljava/util/LinkedHashMap;)V"),
            ("onEvent(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)V", "a(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)V"),
            ("onReport()V", "c()V"),
            ("onStreamEvent(ILjava/lang/String;Ljava/util/LinkedHashMap;)V", "b(ILjava/lang/String;Ljava/util/LinkedHashMap;)V")
        ] {
            result.append(.init(patch: .gisHuaweiAnalytics, owner: hatool, signature: signature,
                                action: .guardedNoReport(true, [delegate + "->" + target])))
        }
        let args = "Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;"
        for (name, stream, typed) in [("onEvent", false, false), ("onNewEvent", false, false), ("onNewEvent", false, true), ("onReport", true, false), ("onReport", true, true)] {
            let method = stream ? "onStreamEvent" : "onEvent"
            result.append(.init(patch: .gisHuaweiAnalytics, owner: support,
                signature: name + "(" + args + (typed ? "I" : "") + ")V",
                action: .guardedNoReport(false, [switcher,
                    hatool + "->" + method + "(ILjava/lang/String;Ljava/util/LinkedHashMap;)V",
                    cp + "->" + method + "(Landroid/content/Context;ILjava/lang/String;Ljava/util/LinkedHashMap;)V"])))
        }
        result.append(.init(patch: .gisHuaweiAnalytics, owner: support,
            signature: "onEvent2(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)V",
            action: .guardedNoReport(false, [switcher,
                hatool + "->onEvent(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)V",
                cp + "->onEvent(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)V"])))
        return result
    }()

    static let analytics = "Lru/dublgis/statistic/AnalyticsTracker;"
    static let assistant = "Lru/dublgis/ai/agent/AgentBridge;"
    private static let additionalRules: [PrivacyProfile.Rule] = [
        .init(patch: .gisAnalyticsMaster, owner: analytics, signature: "enabled(Landroid/content/Context;)Z",
              action: .gisReturn(true, [options, "Lru/dublgis/qsdk/Jurisdiction;->anonymize(Landroid/content/Context;)Z"], ["--gadisable"], "false")),
        .init(patch: .gisAssistant, owner: assistant,
              signature: "startInitialization(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z",
              action: .gisReturn(false, [
                "Ljava/util/concurrent/atomic/AtomicReference;->compareAndSet(Ljava/lang/Object;Ljava/lang/Object;)Z",
                assistant + "->notifyStateChanged(Lru/dublgis/ai/agent/InitializationState;)V",
                "Lru/dublgis/ai/agent/AgentBridge$startInitialization$1;-><init>(Lru/dublgis/ai/agent/AgentBridge;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Lf13;)V"
              ], ["Starting AI Agent initialization in background"], "false")),
        .init(patch: .gisAssistant, owner: assistant,
              signature: "launchAssistant(Ljava/lang/String;Ljava/lang/String;)Z",
              action: .gisReturn(false, [
                "Ljava/util/concurrent/atomic/AtomicReference;->get()Ljava/lang/Object;",
                assistant + "->getAgent()Lru/dublgis/ai/agent/api/IAgent;",
                "Lru/dublgis/ai/agent/api/IAgent;->launch(Ljava/lang/String;Ljava/lang/String;)V"
              ], ["Failed to launch assistant"], "false"))
    ]

    static func replacement(rule: PrivacyProfile.Rule, instructions: [String], calls: [String],
                            literals: [String], result: String) -> [String]? {
        let references = Set(instructions.compactMap { line -> String? in
            guard line.hasPrefix("invoke-"), let range = line.range(of: "}, ") else { return nil }
            return String(line[range.upperBound...])
        })
        guard Set(calls).isSubset(of: references), literals.allSatisfy({ literal in
            instructions.contains { line in
                (line.hasPrefix("const-string ") || line.hasPrefix("const-string/jumbo ")) &&
                (line.hasSuffix(", \"" + literal + "\"") || line.hasSuffix(", \"" + literal.replacingOccurrences(of: "'", with: "\\'") + "\""))
            }
        }) else { return nil }
        if result == "true" {
            guard rule.signature.hasSuffix(")Z") else { return nil }
            if rule.patch == .gisTracer {
                guard instructions == ["const/4 p0, 0x0", "return p0"] ||
                      instructions == ["const/4 v0, 0x0", "return v0"] else { return nil }
            } else {
                guard !calls.isEmpty, instructions.contains(where: { $0.hasPrefix("return ") }) else { return nil }
            }
            return ["    const/4 v0, 0x1", "    return v0"]
        }
        if result == "false" {
            guard rule.signature.hasSuffix(")Z"), !calls.isEmpty, !literals.isEmpty,
                  [.gisAnalyticsMaster, .gisAssistant].contains(rule.patch),
                  instructions.contains(where: { line in
                      guard line.hasPrefix("const/4 "), line.hasSuffix(", 0x0") else { return false }
                      let register = String(line.dropFirst(8).dropLast(5))
                      return instructions.contains("return " + register)
                  }) else { return nil }
            return ["    const/4 v0, 0x0", "    return v0"]
        }
        // These exact methods already have a null-return fallback in the
        // supplied DEX. Check that the zero register and return still exist.
        guard result == "null", let ret = rule.signature.split(separator: ")").last, ret.hasPrefix("L"),
              instructions.contains(where: { line in
                  guard line.hasPrefix("const/4 "), line.hasSuffix(", 0x0") else { return false }
                  let register = String(line.dropFirst(8).dropLast(5))
                  return instructions.contains("return-object " + register)
              }) else { return nil }
        return ["    const/4 v0, 0x0", "    return-object v0"]
    }
}
