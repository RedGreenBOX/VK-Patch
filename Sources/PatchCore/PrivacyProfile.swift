import Foundation

/// Exact SDK entry points and DTO fields observed in VK 10.0 (62209).
/// No wildcard network interception; do not alter routing or server entitlements.
enum PrivacyProfile {
    enum Action {
        case noReport
        case forceArgument(String, String)
        case builder([String])
        case vpnGetter(String, Bool)
        case musicPopup
        case guardedNoReport(Bool, [String])
        case vpnFieldWrite(String, Int)
        case vpnPrimitiveWrite(String, Int)
        case sequenceQueue
        case sequenceSender
        case sakWrite
        case sakRead
        case guardedClearBanner
        case videoEmptyAdResponse
        case videoEmptyAdTracking
        case videoNullableAdField(String)
        case videoSearchBannerLayout
        case gisReturn(Bool, [String], [String], String)
        case gisCrashCollection
        case maxTrackerDefaults
        case maxTrackerSetter(String)
        case maxTrackerLocation
        case maxDailyPermissionEvent
        case maxOneLogEnqueue
        case maxProfilerUpload
        case yandexOptOut(Int, String)
        case yandexConfigDefaults(Bool)
        case yandexQuarkSpotter(String)
        case yandexSDKPrivacy
        case yandexTabletBanner
        case yandexTabletAdStats
        case yandexAliceAds
        case yandexFeedBulkAds
        case yandexTouchPrivacy
        case yandexExplicitIdentifiers
        case yandexAutomaticAdvertisingID
        case yandexSDKCollection
        case yandexDeviceCollection
        case yandexHardwareAnalytics
        case yandexCrashlyticsAutoEnable
        case yandexPushNonFatal
        case yandexVoiceAnalytics
        case yandexEnterpriseStats
        case yandexCrashLogcat
        case yandexNativeVoiceTelemetry
        case yandexNetworkDiagnostics
        case yandexAdRevenueDispatch
    }
    struct Rule {
        let patch: Patch
        let owner: String
        let signature: String
        let action: Action
        var id: String { owner + "->" + signature }
    }
    static let metrica = "Lio/appmetrica/analytics/AppMetrica;"
    static let crash = "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;"
    static let builder = "Lio/appmetrica/analytics/AppMetricaConfig$Builder;"
    static let reporter = "Lio/appmetrica/analytics/ReporterConfig$Builder;"
    static let music = "Lcom/vk/api/generated/account/dto/AccountMusicBackgroundDto;"
    static let rules: [Rule] = {
        var r = [Rule]()
        for sig in ["reportEvent(Ljava/lang/String;)V", "reportEvent(Ljava/lang/String;Ljava/lang/String;)V", "reportEvent(Ljava/lang/String;Ljava/util/Map;)V", "reportAppOpen(Landroid/app/Activity;)V", "reportAppOpen(Landroid/content/Intent;)V", "reportAppOpen(Ljava/lang/String;)V", "reportError(Ljava/lang/String;Ljava/lang/String;)V", "reportError(Ljava/lang/String;Ljava/lang/Throwable;)V", "reportError(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V", "reportUnhandledException(Ljava/lang/Throwable;)V", "sendEventsBuffer()V"] {
            r.append(Rule(patch: .telemetry, owner: metrica, signature: sig, action: .noReport))
        }
        for sig in ["log(Ljava/lang/String;)V", "recordException(Ljava/lang/Throwable;)V", "recordException(Ljava/lang/Throwable;Lxsna/hep;)V", "sendUnsentReports()V", "setUserId(Ljava/lang/String;)V"] {
            r.append(Rule(patch: .telemetry, owner: crash, signature: sig, action: .noReport))
        }
        r.append(Rule(patch: .telemetry, owner: crash, signature: "setCrashlyticsCollectionEnabled(Z)V", action: .forceArgument("p1", "const/4 p1, 0x0")))
        r.append(Rule(patch: .telemetry, owner: crash, signature: "setCrashlyticsCollectionEnabled(Ljava/lang/Boolean;)V", action: .forceArgument("p1", "sget-object p1, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;")))
        for name in ["setDataSendingEnabled", "setAdvIdentifiersTracking", "setLocationTracking"] {
            r.append(Rule(patch: .tracking, owner: metrica, signature: name + "(Z)V", action: .forceArgument("p0", "const/4 p0, 0x0")))
        }
        for sig in ["setLocation(Landroid/location/Location;)V", "setUserProfileID(Ljava/lang/String;)V", "reportUserProfile(Lio/appmetrica/analytics/profile/UserProfile;)V", "reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;)V", "reportExternalAdRevenue([Ljava/lang/Object;)V", "reportExternalAttribution(Lio/appmetrica/analytics/ExternalAttribution;)V", "reportReferralUrl(Ljava/lang/String;)V"] {
            r.append(Rule(patch: .tracking, owner: metrica, signature: sig, action: .noReport))
        }
        r.append(Rule(patch: .tracking, owner: builder, signature: "build()Lio/appmetrica/analytics/AppMetricaConfig;", action: .builder(["withDataSendingEnabled", "withAdvIdentifiersTracking", "withLocationTracking", "withAppOpenTrackingEnabled", "withRevenueAutoTrackingEnabled"])))
        r.append(Rule(patch: .tracking, owner: reporter, signature: "build()Lio/appmetrica/analytics/ReporterConfig;", action: .builder(["withDataSendingEnabled"])))
        for (owner, signature, boxed) in [
            ("CommonAudioStat$TypeAudioInputLagItem", "v()Z", false),
            ("CommonAudioStat$TypeNetworkAudioStallItem", "h()Ljava/lang/Boolean;", true),
            ("MobileOfficialAppsMiniappsStat$TypeMiniAppsPerformance", "A()Ljava/lang/Boolean;", true),
            ("SchemeStat$TypeAppStarts", "F0()Ljava/lang/Boolean;", true),
            ("SchemeStat$TypeSuperappScreenItem", "u()Ljava/lang/Boolean;", true)
        ] {
            let cls = "Lcom/vk/stat/scheme/" + owner + ";"
            r.append(Rule(patch: .vpnPrivacy, owner: cls, signature: signature, action: .vpnGetter("isVpn", boxed)))
        }
        r.append(Rule(patch: .musicPopup, owner: music, signature: "<init>(Ljava/lang/Boolean;Ljava/lang/Integer;)V", action: .musicPopup))
        for sig in ["reportAnr(Ljava/util/Map;)V", "putAppEnvironmentValue(Ljava/lang/String;Ljava/lang/String;)V", "putErrorEnvironmentValue(Ljava/lang/String;Ljava/lang/String;)V", "reportECommerce(Lio/appmetrica/analytics/ecommerce/ECommerceEvent;)V", "reportRevenue(Lio/appmetrica/analytics/Revenue;)V", "enableActivityAutoTracking(Landroid/app/Application;)V", "initWebViewReporting(Landroid/webkit/WebView;)V"] {
            r.append(Rule(patch: .extendedTelemetry, owner: metrica, signature: sig, action: .noReport))
        }
        for sig in ["setCustomKey(Ljava/lang/String;D)V", "setCustomKey(Ljava/lang/String;F)V", "setCustomKey(Ljava/lang/String;I)V", "setCustomKey(Ljava/lang/String;J)V", "setCustomKey(Ljava/lang/String;Ljava/lang/String;)V", "setCustomKey(Ljava/lang/String;Z)V", "setCustomKeys(Lxsna/hep;)V"] {
            r.append(Rule(patch: .extendedTelemetry, owner: crash, signature: sig, action: .noReport))
        }
        r.append(Rule(patch: .extendedTelemetry, owner: "Lcom/google/firebase/analytics/FirebaseAnalytics;", signature: "setCurrentScreen(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)V", action: .noReport))
        r.append(Rule(patch: .vkStats, owner: "Lcom/vk/stat/AppStartReporter;", signature: "e(Lxsna/zx3;)V", action: .guardedNoReport(true, ["Lcom/vk/stat/model/DevNullEventKey;->h()Ljava/lang/String;", "Lcom/vk/stat/scheme/SchemeStat$TypeDevNullItem;-><init>("])))
        let calls = "Lru/ok/android/externcalls/analytics/CallAnalyticsSender;"
        r.append(Rule(patch: .vkStats, owner: calls, signature: "forceSendScheduledEvents()V", action: .noReport))
        r.append(Rule(patch: .vkStats, owner: calls, signature: "send(Lru/ok/android/externcalls/analytics/events/CallAnalyticsEvent;)V", action: .noReport))
        // Direct constructor field writes verified in the supplied DEX, independent of getters.
        r.append(Rule(patch: .vpnPayload, owner: "Lcom/vk/stat/scheme/CommonAudioStat$TypeNetworkAudioStallItem;", signature: "<init>(JJJLjava/lang/Integer;Ljava/lang/Boolean;Ljava/lang/String;Lcom/vk/stat/scheme/CommonCoreNetworkStat$NetworkType;Lcom/vk/stat/scheme/CommonCoreNetworkStat$NetworkEffectiveType;Ljava/lang/String;)V", action: .vpnFieldWrite("p8", 13)))
        r.append(Rule(patch: .vpnPayload, owner: "Lcom/vk/stat/scheme/MobileOfficialAppsCoreWhitelistStat$TypeShutdownDetectionActionItem;", signature: "<init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreWhitelistStat$TypeShutdownDetectionActionItem$NetworkType;Ljava/lang/String;Ljava/lang/Boolean;Ljava/lang/Boolean;Ljava/util/List;)V", action: .vpnFieldWrite("p4", 6)))
        r.append(Rule(patch: .vpnPayload, owner: "Lcom/vk/stat/scheme/SchemeStat$TypeNetworkAudioItem;", signature: "<init>(Lcom/vk/stat/scheme/SchemeStat$TypeNetworkAudioItem$EventType;JIILjava/lang/Integer;Ljava/lang/Integer;Ljava/lang/Integer;Ljava/lang/Integer;Ljava/lang/Integer;Lcom/vk/stat/scheme/MobileOfficialAppsCoreDeviceStat$NetworkInfo;Ljava/lang/String;Ljava/lang/Integer;Lcom/vk/stat/scheme/SchemeStat$TypeNetworkProtocol;Ljava/lang/Boolean;)V", action: .vpnFieldWrite("p15", 16)))
        let audioLag = "Lcom/vk/stat/scheme/CommonAudioStat$TypeAudioInputLagItem;"
        let audioLagInit = "<init>(IIJLcom/vk/stat/scheme/CommonAudioStat$TypeAudioInputLagItem$EventType;Lcom/vk/stat/scheme/CommonAudioStat$AudioListeningPlayEventSubtypes;Lcom/vk/stat/scheme/CommonStat$TypeTrackCodeItem;Lcom/vk/stat/scheme/CommonCoreNetworkStat$NetworkType;ZLcom/vk/stat/scheme/CommonAudioStat$AudioListeningNavInfo;Lcom/vk/stat/scheme/CommonCoreNetworkStat$NetworkEffectiveType;Ljava/lang/String;Lcom/vk/stat/scheme/CommonAudioStat$TypeAudioInputLagItem$LoadSource;Ljava/lang/Integer;Ljava/lang/Integer;Lcom/vk/stat/scheme/CommonAudioStat$TypeAudioInputLagItem$Shuffle;Ljava/lang/Integer;Ljava/lang/Integer;Ljava/lang/Integer;Ljava/lang/Integer;Ljava/lang/Integer;Lcom/vk/stat/scheme/CommonAudioStat$TypeAudioInputLagItem$StreamingType;Lcom/vk/stat/scheme/CommonAudioStat$TypeAudioInputLagItem$StreamingSource;Ljava/lang/String;)V"
        r.append(Rule(patch: .vpnPayload, owner: audioLag, signature: audioLagInit, action: .vpnPrimitiveWrite("p9", 25)))
        r.append(contentsOf: InternalTelemetryProfile.rules)
        r.append(contentsOf: NativeTelemetryProfile.rules)
        r.append(contentsOf: SequenceTelemetryProfile.rules)
        r.append(contentsOf: AnalyticsDispatchProfile.rules)
        r.append(contentsOf: SAKDatabaseProfile.rules)
        r.append(contentsOf: VKVideo57043Profile.rules)
        r.append(contentsOf: VKVideoNetworkProfile.rules)
        r.append(contentsOf: VKVideo58126Profile.additionalAdRules)
        r.append(contentsOf: GIS282010641Profile.rules)
        r.append(contentsOf: MAX6936Profile.rules)
        r.append(contentsOf: YandexBrowser1928364978Profile.rules)
        return r
    }()
    // Duplicate declarations must fail preflight, not crash the Swift process.
    static let byID = Dictionary(grouping: rules, by: \.id).compactMapValues { $0.count == 1 ? $0.first : nil }

    // Preserve method metadata and baksmali parameter annotations. Parameter
    // references must use p-registers, which remain stable if locals change.
    // Malformed or nested annotation blocks still fail closed.
    static func parse(_ body: [String]) -> (registers: String, metadata: [String], code: [String])? {
        var registers: String?, metadata: [String] = [], code: [String] = []
        var inAnnotation = false
        var parameter: String?
        var parameterAnnotated = false
        var seenParameters = Set<String>()
        for line in body {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if inAnnotation {
                if t.hasPrefix(".annotation") || t.hasPrefix(".subannotation") ||
                    t.hasPrefix(".param") || t == ".end param" { return nil }
                metadata.append(line)
                if t == ".end annotation" { inAnnotation = false }
                continue
            }
            if t.hasPrefix(".annotation ") {
                if parameter != nil { parameterAnnotated = true }
                inAnnotation = true
                metadata.append(line)
                continue
            }
            if t == ".end param" {
                guard parameter != nil else { return nil }
                metadata.append(line)
                parameter = nil
                parameterAnnotated = false
                continue
            }
            if let _ = parameter {
                // A plain .param (debug name) needs no terminator, but a
                // parameter annotation block must end explicitly.
                if t.isEmpty || t.hasPrefix("#") { metadata.append(line); continue }
                guard !parameterAnnotated else { return nil }
                parameter = nil
            }
            if t.hasPrefix(".param ") {
                let tail = t.dropFirst(".param ".count).drop(while: { $0.isWhitespace })
                let register = String(tail.prefix(while: { !$0.isWhitespace && $0 != "," && $0 != "#" }))
                guard register.hasPrefix("p"), let index = Int(register.dropFirst()), index >= 0,
                      register == "p\(index)", seenParameters.insert(register).inserted else { return nil }
                parameter = register
                parameterAnnotated = false
                metadata.append(line)
            } else if t.hasPrefix(".param") || t.hasPrefix(".parameter") || t == ".end annotation" {
                return nil
            } else if t.hasPrefix(".locals ") || t.hasPrefix(".registers ") {
                guard registers == nil else { return nil }
                registers = line
            } else {
                code.append(line)
            }
        }
        guard !inAnnotation, !parameterAnnotated, let registers else { return nil }
        return (registers, metadata, code)
    }
    static let aliases = VK62293Aliases.canonical.merging(VK62837Profile.aliases) { old, _ in old }
        .merging(VKVideo58126Profile.aliases) { old, _ in old }

    static func resolve(_ identity: String) -> Rule? { byID[identity] ?? aliases[identity].flatMap { byID[$0] } }
    static func transform(cls: String, signature: String, modifiers: [String], body: [String]) -> (Rule, [String])? {
        guard let rule = resolve(cls + "->" + signature),
              !modifiers.contains("native"), !modifiers.contains("abstract"),
              !modifiers.contains("synchronized"), !modifiers.contains("declared-synchronized"),
              let parsed = parse(body) else { return nil }
        let instructions = VK62209Profile.instructions(parsed.code)
        let isStatic = modifiers.contains("static")
        var replacement: [String]
        switch rule.action {
        case .maxTrackerDefaults, .maxTrackerSetter, .maxTrackerLocation, .maxDailyPermissionEvent, .maxOneLogEnqueue, .maxProfilerUpload:
            guard !isStatic, let code = MAX6936Profile.privacyBody(rule: rule, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + code
        case .gisCrashCollection:
            guard !isStatic, let prefix = GIS282010641Profile.crashCollectionPrefix(registers: parsed.registers, instructions: instructions) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + prefix + parsed.code
        case let .gisReturn(expectedStatic, calls, literals, result):
            guard expectedStatic == isStatic,
                  let code = GIS282010641Profile.replacement(rule: rule, instructions: instructions,
                      calls: calls, literals: literals, result: result) else { return nil }
            replacement = ["    .locals 1"] + parsed.metadata + code
        case .sakWrite, .sakRead:
            guard !isStatic, let prefix = SAKDatabaseProfile.prefix(rule: rule, registers: parsed.registers, code: instructions, actualOwner: cls) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + prefix + parsed.code
        case .videoEmptyAdResponse, .videoEmptyAdTracking:
            guard let body = VKVideoNetworkProfile.replacement(rule: rule, isStatic: isStatic, instructions: instructions, actualOwner: cls) else { return nil }
            replacement = ["    .locals 1"] + parsed.metadata + body
        case .guardedClearBanner:
            guard !isStatic, signature == "b(Ljava/lang/String;Ljava/lang/String;)V",
                  let replacementBody = VKVideo57043Profile.clearBanner(owner: cls, instructions: instructions) else { return nil }
            replacement = ["    .locals 0"] + parsed.metadata + replacementBody
        case let .videoNullableAdField(field):
            guard !isStatic, let type = signature.split(separator: ")").last,
                  instructions == ["iget-object v0, p0, \(cls)->\(field):\(type)", "return-object v0"] else { return nil }
            replacement = ["    .locals 1"] + parsed.metadata + ["    const/4 v0, 0x0", "    return-object v0"]
        case .videoSearchBannerLayout:
            guard !isStatic, let body = VKVideo58126Profile.hideSearchBanner(registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .sequenceQueue, .sequenceSender:
            guard !isStatic, let instructions = SequenceTelemetryProfile.replacement(rule: rule, code: instructions) else { return nil }
            replacement = Array(instructions.prefix(1)) + parsed.metadata + Array(instructions.dropFirst())
        case .yandexAdRevenueDispatch:
            guard !isStatic, let body = YandexAdRevenueDispatchProfile.transform(owner: cls, signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexNetworkDiagnostics:
            guard isStatic, let body = YandexNetworkDiagnosticsProfile.transform(registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexNativeVoiceTelemetry:
            guard !isStatic, let body = YandexNativeVoiceTelemetryProfile.transform(owner: cls, signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexCrashLogcat:
            guard isStatic, let body = YandexCrashLogcatProfile.transform(registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexEnterpriseStats:
            guard !isStatic, let body = YandexEnterpriseStatsProfile.transform(registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexVoiceAnalytics:
            guard isStatic, let body = YandexVoiceAnalyticsProfile.transform(signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexPushNonFatal:
            guard !isStatic, let body = YandexPushDiagnosticsProfile.transform(registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexCrashlyticsAutoEnable:
            guard isStatic, let body = YandexCrashlyticsProfile.transform(signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexHardwareAnalytics:
            guard let body = YandexHardwareAnalyticsProfile.transform(signature: signature, isStatic: isStatic, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexDeviceCollection:
            guard !isStatic, let body = YandexDeviceCollectionProfile.transform(signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexSDKCollection:
            guard !isStatic, let body = YandexSDKCollectionProfile.transform(owner: cls, signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexAutomaticAdvertisingID:
            guard isStatic, let body = YandexAutomaticAdvertisingIDProfile.transform(signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexExplicitIdentifiers:
            guard !isStatic, let body = YandexExplicitIdentifiersProfile.transform(signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexTouchPrivacy:
            guard !isStatic, let body = YandexTouchPrivacyProfile.transform(registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexFeedBulkAds:
            guard !isStatic, let body = YandexFeedBulkAdsProfile.replacement(registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexAliceAds:
            guard !isStatic, let body = YandexAliceAdsProfile.transform(owner: cls, signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexTabletAdStats:
            guard !isStatic, let body = YandexTabletBannerProfile.statsBody(owner: cls, signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + body
        case .yandexTabletBanner:
            guard !isStatic, let body = YandexTabletBannerProfile.replacement(signature: signature, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = ["    .locals 0"] + parsed.metadata + body
        case .yandexSDKPrivacy:
            guard let code = YandexSDKPrivacyProfile.transform(owner: cls, signature: signature, isStatic: isStatic, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + code
        case let .yandexQuarkSpotter(name):
            guard !isStatic, let code = YandexBrowser1928364978Profile.quarkSpotterBody(name: name, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + code
        case let .yandexConfigDefaults(copy):
            guard !isStatic, let code = YandexBrowser1928364978Profile.configDefaultsBody(owner: cls, copy: copy, registers: parsed.registers, code: parsed.code) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + code
        case let .yandexOptOut(locals, target):
            guard isStatic, let code = YandexBrowser1928364978Profile.optOutBody(registers: parsed.registers, code: parsed.code, locals: locals, target: target) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + code
        case .noReport:
            guard signature.hasSuffix(")V"), !signature.hasPrefix("<"), isStatic == (cls == metrica), !instructions.isEmpty else { return nil }
            replacement = ["    .locals 0"] + parsed.metadata + ["    return-void"]
        case let .guardedNoReport(expectedStatic, markers):
            if let method = YandexCollectionStructure.remainingMethod(owner: cls, signature: signature, patch: rule.patch) {
                guard YandexCollectionStructure.matches(parsed.code, method: method, registers: parsed.registers) else { return nil }
            }
            if rule.patch == .yandexPushAnalytics && cls == "Lio/appmetrica/analytics/push/AppMetricaPushTracker;" {
                guard YandexCollectionStructure.matchesPushTracker(signature: signature, registers: parsed.registers,
                                                                   code: parsed.code) else { return nil }
            }
            if cls == YandexBrowser1928364978Profile.owner &&
                (rule.patch == .yandexMetrica || rule.patch == .yandexMetricaContext) {
                guard let target = markers.last,
                      YandexMetricaDispatchStructure.matches(signature: signature, target: target,
                                                             registers: parsed.registers, code: parsed.code) else { return nil }
            }
            guard isStatic == expectedStatic, signature.hasSuffix(")V"),
                  (NativeTelemetryProfile.isMeasurementForwarder(rule: rule, instructions: instructions) ||
                   markers.allSatisfy({ marker in instructions.contains(where: { line in
                      guard line.hasPrefix("invoke-"), let range = line.range(of: "}, ") else { return false }
                      let reference = String(line[range.upperBound...])
                      if marker.hasSuffix("(") ? reference.hasPrefix(marker) : reference == marker { return true }
                      if rule.patch == .contactStats && cls == "Lxsna/lpn;" && VK62293Aliases.contactMarkers[marker] == reference { return true }
                      if VK62555Guards.matches(rule: rule, owner: cls, marker: marker, reference: reference) { return true }
                      if VK62837Profile.invokeAlternative(for: rule.patch, owner: cls, marker: marker) == reference { return true }
                      if VKVideo58126Profile.invokeAlternative(for: rule.patch, owner: cls, marker: marker) == reference { return true }
                      if rule.patch == .videoMyTracker && MAX6936Profile.eventAlternatives[rule.id]?[marker] == reference { return true }
                      return rule.patch == .measurementTelemetry &&
                          cls == NativeTelemetryProfile.measurement &&
                          VKVideo57043Profile.measurementAlternatives[marker] == reference
                  }) })) else { return nil }
            replacement = ["    .locals 0"] + parsed.metadata + ["    return-void"]
        case let .vpnPrimitiveWrite(register, total):
            guard !isStatic, signature.hasPrefix("<init>("),
                  [".locals 0", ".registers \(total)"].contains(parsed.registers.trimmingCharacters(in: .whitespacesAndNewlines)),
                  instructions.first == "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
                  !instructions.contains(where: { $0.hasPrefix(":") || $0.hasPrefix("if-") || $0.hasPrefix("goto") || $0.hasPrefix(".catch") || $0.hasPrefix("throw") }) else { return nil }
            let field = "iput-boolean \(register), p0, \(cls)->isVpn:Z"
            let indices = parsed.code.indices.filter { parsed.code[$0].trimmingCharacters(in: .whitespacesAndNewlines) == field }
            guard indices.count == 1, let index = indices.first else { return nil }
            let assignment = "const/4 \(register), 0x0"
            let alias = "v" + register.dropFirst()
            guard !instructions.contains(assignment),
                  !parsed.code.dropFirst(index + 1).contains(where: { line in
                      let tokens = line.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "_" })
                      return tokens.contains(Substring(register)) || tokens.contains(Substring(alias))
                  }) else { return nil }
            var code = parsed.code
            code.insert("    " + assignment, at: index)
            replacement = [parsed.registers] + parsed.metadata + code
        case let .vpnFieldWrite(register, total):
            guard !isStatic, signature.hasPrefix("<init>("),
                  [".locals 0", ".registers \(total)"].contains(parsed.registers.trimmingCharacters(in: .whitespacesAndNewlines)),
                  instructions.first == "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
                  !instructions.contains(where: { $0.hasPrefix(":") || $0.hasPrefix("if-") || $0.hasPrefix("goto") || $0.hasPrefix(".catch") || $0.hasPrefix("throw") }) else { return nil }
            let field = "iput-object \(register), p0, \(cls)->isVpn:Ljava/lang/Boolean;"
            let indices = parsed.code.indices.filter { parsed.code[$0].trimmingCharacters(in: .whitespacesAndNewlines) == field }
            guard indices.count == 1, let index = indices.first else { return nil }
            let assignment = "sget-object \(register), Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;"
            guard !instructions.contains(assignment),
                  !parsed.code.dropFirst(index + 1).contains(where: { line in
                      line.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "_" }).contains(Substring(register))
                  }) else { return nil }
            var code = parsed.code
            code.insert("    " + assignment, at: index)
            replacement = [parsed.registers] + parsed.metadata + code
        case let .forceArgument(register, instruction):
            guard isStatic == (cls == metrica), !instructions.isEmpty, instructions.contains(where: { $0.contains(register) }) else { return nil }
            // Preserve original implementation, replacing only the supplied opt-in value.
            guard !instructions.contains(instruction) else { return nil }
            replacement = [parsed.registers] + parsed.metadata + ["    " + instruction] + parsed.code
        case let .builder(setters):
            guard !isStatic, instructions.count == 4,
                  instructions[0].hasPrefix("new-instance v0, "),
                  instructions[1] == "const/4 v1, 0x0",
                  instructions[2].hasPrefix("invoke-direct {v0, p0, v1}, "),
                  instructions[3] == "return-object v0",
                  [".locals 2", ".registers 3"].contains(parsed.registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
            let injected = ["    const/4 v0, 0x0"] + setters.map { "    invoke-virtual {p0, v0}, \(cls)->\($0)(Z)\(cls)" }
            replacement = [parsed.registers] + parsed.metadata + injected + parsed.code
        case let .vpnGetter(field, boxed):
            guard !isStatic, instructions.count == 2 else { return nil }
            let parts = instructions[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
            let type = boxed ? "Ljava/lang/Boolean;" : "Z"
            guard parts.count == 4, parts[0] == (boxed ? "iget-object" : "iget-boolean"), parts[2] == "p0", parts[3] == cls + "->" + field + ":" + type, instructions[1] == (boxed ? "return-object " : "return ") + parts[1] else { return nil }
            replacement = ["    .locals 1"] + parsed.metadata + (boxed ? ["    sget-object v0, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;", "    return-object v0"] : ["    const/4 v0, 0x0", "    return v0"])
        case .musicPopup:
            guard !isStatic, instructions.count == 4, instructions[0] == "invoke-direct {p0}, Ljava/lang/Object;-><init>()V", instructions[1] == "iput-object p1, p0, \(cls)->showSubscriptionWindow:Ljava/lang/Boolean;", instructions[2] == "iput-object p2, p0, \(cls)->audioBackgroundLimit:Ljava/lang/Integer;", instructions[3] == "return-void" else { return nil }
            replacement = [parsed.registers] + parsed.metadata + ["    " + instructions[0], "    sget-object p1, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;"] + instructions.dropFirst().map { "    " + $0 }
        }
        let clean: ([String]) -> [String] = { $0.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }
        guard clean(body) != clean(replacement) else { return nil }
        return (rule, replacement)
    }
}
