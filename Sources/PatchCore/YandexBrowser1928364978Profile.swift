import Foundation

/// Exact methods in com.yandex.browser 26.11.2.59 (1928364978).
/// Source SHA-256: 47bffca901ebd71e913e2a7d16ea261bf06e0a23a5a9e4c8c165a66b55d00537.
/// Never alter Passport, Safe Browsing, package verification or Chromium networking.
enum YandexBrowser1928364978Profile {
    static let versionCode = "1928364978"

    /// The original APK identity is checked before decoding; any version
    /// retained in the decoded XML must also match it. apktool can omit
    /// this attribute from XML, so absence there alone is not a mismatch.
    static func validateModificationBuild(versionCode build: String?, decodedVersionCode: String? = nil, strict: Bool) throws {
        guard strict, build == versionCode,
              decodedVersionCode == nil || decodedVersionCode == versionCode else {
            throw PatchError("Профиль Яндекс Браузера проверен только для сборки 1928364978 в строгом режиме. Для других сборок доступен анализ.")
        }
    }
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

    private static let contextRules: [PrivacyProfile.Rule] = {
        let config = "Lio/appmetrica/analytics/impl/F0;->c()Lio/appmetrica/analytics/impl/Bd;"
        let delegate = "Lio/appmetrica/analytics/impl/Bd;"
        let active = owner + "->i()Lio/appmetrica/analytics/impl/ad;"
        let opens = "Lio/appmetrica/analytics/impl/E7;->a(Ljava/lang/String;Z)V"
        return [
            ("a", "Landroid/location/Location;", [config, delegate + "->a(Landroid/location/Location;)V"]),
            ("d", "Ljava/lang/String;", [config, delegate + "->setUserProfileID(Ljava/lang/String;)V"]),
            ("a", "Ljava/lang/String;Ljava/lang/String;", [config, delegate + "->putAppEnvironmentValue(Ljava/lang/String;Ljava/lang/String;)V"]),
            ("b", "Ljava/lang/String;Ljava/lang/String;", [config, delegate + "->putErrorEnvironmentValue(Ljava/lang/String;Ljava/lang/String;)V"]),
            ("a", "Landroid/content/Intent;", [active, "Landroid/content/Intent;->getDataString()Ljava/lang/String;", opens]),
            ("b", "Landroid/content/Intent;", [active, "Landroid/content/Intent;->getDataString()Ljava/lang/String;", opens]),
            ("a", "Ljava/lang/String;", [active, opens]),
            ("a", "Lio/appmetrica/analytics/ExternalAttribution;", [active, "Lio/appmetrica/analytics/impl/hb;->a(Lio/appmetrica/analytics/ExternalAttribution;)V"]),
            ("e", "", [active, reporter + "->sendEventsBuffer()V"])
        ].map { name, args, targets in
            .init(patch: .yandexMetricaContext, owner: owner, signature: name + "(" + owner + args + ")V",
                  action: .guardedNoReport(true, targets))
        }
    }()

    // This is the SDK's own WebView registration method, not the general
    // Android API. Both analytics bridge constructors and registration
    // must be present. Keep the browser's other JS interfaces intact.
    private static let webViewRules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexMetricaWebView, owner: owner,
              signature: "a(Landroid/webkit/WebView;)V",
              action: .guardedNoReport(false, [
                "Lio/appmetrica/analytics/internal/js/AppMetricaJsInterface;-><init>(" + owner + ")V",
                "Lio/appmetrica/analytics/internal/js/AppMetricaInitializerJsInterface;-><init>(" + owner + ")V",
                "Landroid/webkit/WebView;->addJavascriptInterface(Ljava/lang/Object;Ljava/lang/String;)V",
                "Landroid/webkit/WebSettings;->getJavaScriptEnabled()Z"]))
    ]

    private static let configRules: [PrivacyProfile.Rule] = [
        ("a", 1, "invoke-interface {p0, p1, v0}, Lio/appmetrica/analytics/impl/Bd;->a(ZZ)V"),
        ("b", 0, "invoke-interface {p0, p1}, Lio/appmetrica/analytics/impl/Bd;->setDataSendingEnabled(Z)V"),
        ("c", 0, "invoke-interface {p0, p1}, Lio/appmetrica/analytics/impl/Bd;->a(Z)V")
    ].map { name, locals, target in
        .init(patch: .yandexMetricaOptOut, owner: owner, signature: name + "(" + owner + "Z)V",
              action: .yandexOptOut(locals, target))
    }

    static let configOwner = "Lio/appmetrica/analytics/AppMetricaConfig;"
    static let reporterConfigOwner = "Lio/appmetrica/analytics/ReporterConfig;"
    private static let defaultsRules: [PrivacyProfile.Rule] = [configOwner, reporterConfigOwner].flatMap { cls in
        [false, true].map { copy in
            let parameter = copy ? cls : String(cls.dropLast()) + "$Builder;"
            return .init(patch: .yandexMetricaOptOut, owner: cls, signature: "<init>(" + parameter + ")V",
                         action: .yandexConfigDefaults(copy))
        }
    }

    // Only the SDK's own configuration objects. Preserve the API key,
    // map copies, custom hosts, initialization and all unrelated fields.
    private static let mainDefaults: [(field: String, getter: String, type: String)] = [
        ("crashReporting", "x", "Ljava/lang/Boolean;"),
        ("nativeCrashReporting", "y", "Ljava/lang/Boolean;"),
        ("location", "z", "Landroid/location/Location;"),
        ("locationTracking", "A", "Ljava/lang/Boolean;"),
        ("advIdentifiersTracking", "B", "Ljava/lang/Boolean;"),
        ("dataSendingEnabled", "d", "Ljava/lang/Boolean;"),
        ("revenueAutoTrackingEnabled", "h", "Ljava/lang/Boolean;"),
        ("sessionsAutoTrackingEnabled", "i", "Ljava/lang/Boolean;"),
        ("appOpenTrackingEnabled", "j", "Ljava/lang/Boolean;"),
        ("anrMonitoring", "r", "Ljava/lang/Boolean;")
    ]
    private static let reporterDefaults: [(field: String, getter: String, type: String)] = [
        ("dataSendingEnabled", "e", "Ljava/lang/Boolean;")
    ]

    static func configDefaultsBody(owner: String, copy: Bool, registers: String, code: [String]) -> [String]? {
        guard owner == configOwner || owner == reporterConfigOwner,
              [".locals 1", ".registers 3"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let fields = owner == configOwner ? mainDefaults : reporterDefaults
        let builder = String(owner.dropLast()) + "$Builder;"
        let indices = code.indices.filter { !VK62209Profile.instructions([code[$0]]).isEmpty }
        let lines = indices.map { canonicalMetricaRegisters(code[$0].trimmingCharacters(in: .whitespacesAndNewlines), locals: 1) }
        let fieldCount = owner == configOwner ? 28 : 11
        let expected = 2 + fieldCount * (copy ? 2 : 3) + (copy ? 0 : 6)
        guard lines.count == expected,
              lines.first == "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
              lines.last == "return-void",
              lines.filter({ $0.hasPrefix("iput-object ") && $0.contains(", p0, " + owner + "->") }).count == fieldCount,
              lines.allSatisfy({ $0 == "return-void" || $0.hasPrefix("invoke-direct ") || $0.hasPrefix("invoke-static ") || $0.hasPrefix("move-result-object ") || $0.hasPrefix("iget-object ") || $0.hasPrefix("iput-object ") }) else { return nil }
        var replacements: [(Int, String)] = []
        for field in fields {
            let ref = owner + "->" + field.field + ":" + field.type
            let matches = lines.indices.filter { lines[$0] == "iput-object v0, p0, " + ref }
            guard matches.count == 1, let i = matches.first, i >= 2 else { return nil }
            if copy {
                guard lines[i-1] == "iget-object v0, p1, " + ref else { return nil }
            } else {
                guard lines[i-1] == "move-result-object v0",
                      lines[i-2] == "invoke-static {p1}, " + builder + "->" + field.getter + "(" + builder + ")" + field.type else { return nil }
            }
            let instruction = field.type == "Ljava/lang/Boolean;" ? "    sget-object v0, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;" : "    const/4 v0, 0x0"
            replacements.append((indices[i], instruction))
        }
        var result = code
        for (index, instruction) in replacements.sorted(by: { $0.0 > $1.0 }) {
            result.insert(instruction, at: index)
        }
        return result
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

    private static let additionalPushRules: [PrivacyProfile.Rule] = [
        ("reportExpired", 3, "onNotificationExpired", 4),
        ("reportIgnored", 4, "onNotificationIgnored", 5),
        ("reportProcess", 2, "onSilentPushProcessed", 3),
        ("reportReceive", 2, "onMessageReceived", 3),
        ("reportRemoved", 4, "onRemovingSilentPushProcessed", 5),
        ("reportShown", 2, "onNotificationShown", 3)
    ].map { name, args, destination, destinationArgs in
        .init(patch: .yandexPushAnalytics, owner: pushTracker,
              signature: name + "(" + String(repeating: "Ljava/lang/String;", count: args) + ")V",
              action: .guardedNoReport(false, [
                pushDispatch + "->" + destination + "(" + String(repeating: "Ljava/lang/String;", count: destinationArgs) + ")V",
                "Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V"]))
    }

    private static let wakeupRules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexAliceWakeup, owner: spotter, signature: "enable()V",
              action: .guardedNoReport(false, [spotter + "->nativeEnable()V"])),
        .init(patch: .yandexAliceWakeup, owner: spotter, signature: "start()V",
              action: .guardedNoReport(false, [spotter + "->nativeStart()V"]))
    ]

    static let quarkSpotterOwner = "Lcom/yandex/quark/spotter/internal/jni/JniSpotterCapabilityNativeMethodsImpl;"
    static let quarkNativeOwner = "Lcom/yandex/quark/spotter/internal/jni/JniSpotterCapabilityNativeMethods;"
    private static let ptr = "Lcom/yandex/quark/utils/jni/NativeSharedPtr;"
    private static let scope = "Lcom/yandex/quark/utils/jni/NativePointerScopes;"
    private static let quarkSpotterRules: [PrivacyProfile.Rule] = ["nativeEnable", "nativeStart"].map { name in
        .init(patch: .yandexAliceWakeup, owner: quarkSpotterOwner, signature: name + "(" + ptr + ")V",
              action: .yandexQuarkSpotter(name))
    }

    /// The Quark wrapper retains pointer lifetime and handles exceptions.
    /// Suppress only the call into the voice-activation engine; do not skip
    /// the wrapper's normal or exceptional NativePointerScopes.exit calls.
    static func quarkSpotterBody(name: String, registers: String, code: [String]) -> [String]? {
        guard ["nativeEnable", "nativeStart"].contains(name),
              [".locals 4", ".registers 6"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        guard YandexCollectionStructure.matches(code, method: name == "nativeEnable" ? .quarkEnable : .quarkStart) else { return nil }
        let trimmed = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let indices = trimmed.indices.filter { !trimmed[$0].isEmpty && !trimmed[$0].hasPrefix("#") &&
            !trimmed[$0].hasPrefix(".") && !trimmed[$0].hasPrefix(":") }
        let lines = indices.map { trimmed[$0].replacingOccurrences(of: #"\bp0\b"#, with: "v4", options: .regularExpression)
            .replacingOccurrences(of: #"\bp1\b"#, with: "v5", options: .regularExpression) }
        let instance = "sget-object v0, " + scope + "->INSTANCE:" + scope
        let cleanup = "invoke-virtual {v0, v5, v1, v1}, " + scope + "->exit(Ljava/lang/Object;Ljava/lang/Object;Lcom/yandex/quark/utils/jni/RetainedPointers;)V"
        let target = "invoke-virtual {v4, v2, v3}, " + quarkNativeOwner + "->" + name + "(J)V"
        guard lines == [
            instance,
            "invoke-virtual {v0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
            "const/4 v1, 0x0",
            "iget-wide v2, v5, " + ptr + "->address:J",
            "iget-object v4, v4, " + quarkSpotterOwner + "->nativeMethods:" + quarkNativeOwner,
            target, cleanup, "return-void", "move-exception v4", instance, cleanup, "throw v4"
        ], trimmed.filter({ $0.hasPrefix(".catchall ") }).count == 1,
           !trimmed.contains(where: { $0.hasPrefix(".catch ") }) else { return nil }
        var result = code
        result[indices[5]] = "    nop"
        return result
    }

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

    static let rules = metricaRules + contextRules + webViewRules + configRules + defaultsRules + pushRules + additionalPushRules + wakeupRules + quarkSpotterRules + silentPushRules + appsFlyerRules + YandexSDKPrivacyProfile.rules + YandexTabletBannerProfile.rules + YandexAliceAdsProfile.rules + YandexFeedBulkAdsProfile.rules + YandexTouchPrivacyProfile.rules + YandexExplicitIdentifiersProfile.rules + YandexAutomaticAdvertisingIDProfile.rules + YandexSDKCollectionProfile.rules + YandexDeviceCollectionProfile.rules + YandexHardwareAnalyticsProfile.rules + YandexCrashlyticsProfile.rules + YandexPushDiagnosticsProfile.rules + YandexVoiceAnalyticsProfile.rules + YandexEnterpriseStatsProfile.rules + YandexCrashLogcatProfile.rules + YandexNativeVoiceTelemetryProfile.rules + YandexNetworkDiagnosticsProfile.rules + YandexAdRevenueDispatchProfile.rules
    static let ruleIDs = Set(rules.map(\.id))

    /// DEX physical registers and baksmali parameter aliases are equivalent.
    /// Normalize only standalone operand tokens, never member/class names.
    /// Keep the original text for output and use canonical operands for matching.
    static func canonicalMetricaRegisters(_ instruction: String, locals: Int) -> String {
        var result = instruction
        for parameter in 0..<2 {
            let physical = "v" + String(locals + parameter)
            let pattern = #"(?<=[{ ,])"# + physical + #"(?=\s*[,}]|$)"#
            result = result.replacingOccurrences(of: pattern, with: "p" + String(parameter), options: .regularExpression)
        }
        return result
    }

    static func optOutBody(registers: String, code: [String], locals: Int, target: String) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        guard locals == 0 || locals == 1,
              [".locals \(locals)", ".registers \(locals + 2)"].contains(reg) else { return nil }
        let targets = locals == 1
            ? ["invoke-interface {p0, p1, v0}, Lio/appmetrica/analytics/impl/Bd;->a(ZZ)V"]
            : ["invoke-interface {p0, p1}, Lio/appmetrica/analytics/impl/Bd;->setDataSendingEnabled(Z)V",
               "invoke-interface {p0, p1}, Lio/appmetrica/analytics/impl/Bd;->a(Z)V"]
        guard targets.contains(target) else { return nil }
        let indices = code.indices.filter { !VK62209Profile.instructions([code[$0]]).isEmpty }
        let instructions = indices.map { canonicalMetricaRegisters(code[$0].trimmingCharacters(in: .whitespacesAndNewlines), locals: locals) }
        let prefix = [
            "iget-object p0, p0, Lio/appmetrica/analytics/impl/D2;->a:Lio/appmetrica/analytics/impl/G0;",
            "invoke-virtual {p0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
            "invoke-static {}, Lio/appmetrica/analytics/impl/F0;->c()Lio/appmetrica/analytics/impl/Bd;",
            "move-result-object p0"
        ]
        let expected = prefix + (locals == 1 ? ["const/4 v0, 0x1"] : []) + [target, "return-void"]
        guard instructions == expected else { return nil }
        var result = code
        result.insert("    const/4 p1, 0x0", at: indices[expected.count - 2])
        return result
    }
}
