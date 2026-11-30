import Foundation

/// Exact methods in com.yandex.browser 26.11.2.59 (1928364978).
/// Source SHA-256: 47bffca901ebd71e913e2a7d16ea261bf06e0a23a5a9e4c8c165a66b55d00537.
/// Never alter Passport, Safe Browsing, package verification or Chromium networking.
enum YandexBrowser1928364978Profile {
    static let versionCode = "1928364978"
    static let owner = "Lio/appmetrica/analytics/impl/W0;"
    private static let reporter = "Lio/appmetrica/analytics/IReporter;"
    private static let spotter = "Lcom/yandex/io/JniSpotterCapability;"
    private static let pushTracker = "Lio/appmetrica/analytics/push/AppMetricaPushTracker;"
    private static let pushDispatch = "Lio/appmetrica/analytics/push/impl/T0;"
    private static let metricaRules: [PrivacyProfile.Rule] = [
        ("a", "Lio/appmetrica/analytics/AdRevenue;", "reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;)V"),
        ("a", "Lio/appmetrica/analytics/Revenue;", "reportRevenue(Lio/appmetrica/analytics/Revenue;)V"),
        ("a", "Lio/appmetrica/analytics/coreapi/event/AppMetricaEvent;", "reportEvent(Lio/appmetrica/analytics/coreapi/event/AppMetricaEvent;)V"),
        ("a", "Lio/appmetrica/analytics/ecommerce/ECommerceEvent;", "reportECommerce(Lio/appmetrica/analytics/ecommerce/ECommerceEvent;)V"),
        ("a", "Lio/appmetrica/analytics/profile/UserProfile;", "reportUserProfile(Lio/appmetrica/analytics/profile/UserProfile;)V"),
        ("a", "Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;", "reportError(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V"),
        ("a", "Ljava/lang/String;Ljava/lang/Throwable;", "reportError(Ljava/lang/String;Ljava/lang/Throwable;)V"),
        ("a", "Ljava/lang/String;Ljava/util/List;", "reportEvent(Ljava/lang/String;Ljava/util/Map;)V"),
        ("a", "Ljava/lang/Throwable;", "reportUnhandledException(Ljava/lang/Throwable;)V"),
        ("a", "Ljava/util/List;", "reportAnr(Ljava/util/Map;)V"),
        ("b", "Ljava/lang/String;", "reportEvent(Ljava/lang/String;)V"),
        ("c", "Ljava/lang/String;Ljava/lang/String;", "reportEvent(Ljava/lang/String;Ljava/lang/String;)V")
    ].map { name, args, target in
        .init(patch: .yandexMetrica, owner: owner, signature: name + "(" + owner + args + ")V",
              action: .guardedNoReport(true, [owner + "->i()Lio/appmetrica/analytics/impl/ad;", reporter + "->" + target]))
    }

    private static let configRules: [PrivacyProfile.Rule] = [
        ("a", 1, "invoke-interface {p0, p1, v0}, Lio/appmetrica/analytics/impl/Bd;->a(ZZ)V"),
        ("b", 0, "invoke-interface {p0, p1}, Lio/appmetrica/analytics/impl/Bd;->setDataSendingEnabled(Z)V"),
        ("c", 0, "invoke-interface {p0, p1}, Lio/appmetrica/analytics/impl/Bd;->a(Z)V")
    ].map { name, locals, target in
        .init(patch: .yandexMetricaOptOut, owner: owner, signature: name + "(" + owner + "Z)V",
              action: .yandexOptOut(locals, target))
    }

    private static let pushRules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexPushAnalytics, owner: "Lcom/vk/push/core/analytics/BaseAnalyticsSender;",
              signature: "send(Lcom/vk/push/common/analytics/BaseAnalyticsEvent;)V",
              action: .guardedNoReport(false, [
                "Lcom/vk/push/common/analytics/AnalyticsTimingsStore;->storeTiming(Ljava/lang/Class;)V",
                "Lki10;->e(Ljava/lang/Object;)Ljava/lang/Object;"])),
        .init(patch: .yandexPushAnalytics, owner: "Lio/appmetrica/analytics/push/AppMetricaPush;",
              signature: "reportPushEvent(Landroid/content/Context;Lio/appmetrica/analytics/push/event/PushEvent;)V",
              action: .guardedNoReport(true, [
                "Lio/appmetrica/analytics/push/event/AdditionalActionPushEvent;->getPushId()Ljava/lang/String;",
                pushDispatch + "->onNotificationCleared(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V",
                pushDispatch + "->onNotificationExpired(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V"])),
        .init(patch: .yandexPushAnalytics, owner: pushTracker,
              signature: "reportAdditionalAction(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V",
              action: .guardedNoReport(false, [pushDispatch + "->a(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V"])),
        .init(patch: .yandexPushAnalytics, owner: pushTracker,
              signature: "reportDismiss(Ljava/lang/String;Ljava/lang/String;)V",
              action: .guardedNoReport(false, [pushDispatch + "->onNotificationCleared(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V"])),
        .init(patch: .yandexPushAnalytics, owner: pushTracker,
              signature: "reportOpen(Ljava/lang/String;Ljava/lang/String;)V",
              action: .guardedNoReport(false, [pushDispatch + "->a(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V"]))
    ]

    private static let wakeupRules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexAliceWakeup, owner: spotter, signature: "enable()V",
              action: .guardedNoReport(false, [spotter + "->nativeEnable()V"])),
        .init(patch: .yandexAliceWakeup, owner: spotter, signature: "start()V",
              action: .guardedNoReport(false, [spotter + "->nativeStart()V"]))
    ]

    private static let silentPushRules: [PrivacyProfile.Rule] = [
        // AliceRemindersRefresher is one of two direct implementations of
        // the browser silent-push observer in the supplied APK. Do not block
        // the receiver or the other observer (force_fetch_config).
        .init(patch: .yandexAliceSilentPush, owner: "Ljb1;",
              signature: "a(Ljava/lang/String;Ljava/lang/String;)V",
              action: .guardedNoReport(false, [
                "Landroid/net/Uri;->parse(Ljava/lang/String;)Landroid/net/Uri;",
                "Landroid/net/Uri;->getQueryParameter(Ljava/lang/String;)Ljava/lang/String;",
                "Lf9f0;->s(Landroid/content/Context;Ljava/lang/String;)V"]))
    ]

    private static let appsFlyerOwner = "Lcom/appsflyer/internal/AFa1tSDK;"
    private static let appsFlyerRules: [PrivacyProfile.Rule] = [
        // The three-argument overload forwards with a null listener.
        // Leave the four-argument overload intact; its listener may be
        // necessary for caller completion. Do not fake the network state.
        .init(patch: .yandexAppsFlyerEvents, owner: appsFlyerOwner,
              signature: "logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V",
              action: .guardedNoReport(false, [appsFlyerOwner + "->logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;Lcom/appsflyer/share/attribution/AppsFlyerRequestListener;)V"])),
        .init(patch: .yandexAppsFlyerEvents, owner: appsFlyerOwner,
              signature: "logSession(Landroid/content/Context;)V",
              action: .guardedNoReport(false, [
                "Lcom/appsflyer/internal/AFi1zSDK;-><init>()V",
                "Lcom/appsflyer/internal/AFg1wSDK;->d(Lcom/appsflyer/internal/AFh1eSDK;)V"]))
    ]

    static let rules = metricaRules + configRules + pushRules + wakeupRules + silentPushRules + appsFlyerRules

    static func optOutBody(registers: String, code: [String], locals: Int, target: String) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let instructions = VK62209Profile.instructions(code)
        // The original method is straight-line, with only 2 parameter registers.
        // Match the exact final interface invocation and preserve its receiver.
        guard [".locals \(locals)", ".registers \(locals + 2)"].contains(reg),
              instructions.count == (locals == 0 ? 6 : 7),
              instructions.suffix(2) == [target, "return-void"],
              instructions.contains("invoke-static {}, Lio/appmetrica/analytics/impl/F0;->c()Lio/appmetrica/analytics/impl/Bd;"),
              !instructions.contains(where: { $0.hasPrefix(":") || $0.hasPrefix(".catch") || $0.hasPrefix("if-") || $0.hasPrefix("goto") }),
              !instructions.contains("const/4 p1, 0x0") else { return nil }
        let matches = code.indices.filter { code[$0].trimmingCharacters(in: .whitespacesAndNewlines) == target }
        guard matches.count == 1, let index = matches.first else { return nil }
        var result = code
        result.insert("    const/4 p1, 0x0", at: index)
        return result
    }
}
