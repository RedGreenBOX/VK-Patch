import Foundation

/// Application-specific selections. Shared rules are reused only where their
/// structural predicates have been checked for the target application.
public enum ApplicationProfile: String, CaseIterable, Identifiable, Sendable {
    case vk = "com.vkontakte.android"
    case video = "com.vk.vkvideo"
    case gis = "ru.dublgis.dgismobile"
    case maxMessenger = "ru.oneme.app"
    case yandexBrowser = "com.yandex.browser"
    public var id: String { rawValue }
    public var title: String { switch self { case .vk: return "ВКонтакте"; case .video: return "VK Видео"; case .gis: return "2ГИС"; case .maxMessenger: return "MAX"; case .yandexBrowser: return "Яндекс Браузер" } }
    private static let gisOnly: Set<Patch> = [.gisAppsFlyer, .gisMyTracker, .gisClickstream, .gisAdvertisingID, .gisTracer, .gisAIAnalytics, .gisHuaweiAnalytics, .gisAnalyticsMaster, .gisAssistant, .gisCrashlytics, .gisNativeCrashlytics, .gisClickstreamInit, .gisDeviceStats]

    private static let videoOnly: Set<Patch> = [
        .videoSportAds, .videoBannerRequests, .videoMyTracker, .videoMyTrackerConfig, .videoVKTracker, .videoNetworkAds, .videoAdStats, .videoUsageStats,
        .videoIndependentInstall, .videoDownload
    ]
    private static let maxOnly: Set<Patch> = [.maxTrackerStartup, .maxTracer, .maxOneLog, .maxTrackerConfig, .maxDailyAnalytics, .maxTrackerLocation, .maxTracerStorage, .maxOneLogScheduling, .maxProfilerUpload]
    private static let yandexOnly: Set<Patch> = [.yandexMetrica, .yandexMetricaOptOut, .yandexPushAnalytics, .yandexAliceWakeup, .yandexAliceSilentPush, .yandexAppsFlyerEvents, .yandexMetricaContext, .yandexMetricaWebView, .yandexAppsFlyerPrivacy, .yandexAdsConsent, .yandexTabletBanner, .yandexAdsLocation, .yandexTabletAdStats, .yandexAliceAds, .yandexFeedBulkAds, .yandexTouchPrivacy, .yandexExplicitIdentifiers, .yandexAliceSystemAssistant, .yandexCrashlyticsAutoEnable, .yandexEnterpriseStats, .yandexCrashLogcat, .yandexNativeVoiceTelemetry, .yandexNetworkDiagnostics]
    public var patches: [Patch] {
        switch self {
        case .vk: return Patch.allCases.filter { !Self.videoOnly.contains($0) && !Self.gisOnly.contains($0) && !Self.maxOnly.contains($0) && !Self.yandexOnly.contains($0) }
        case .yandexBrowser: return Patch.allCases.filter { Self.yandexOnly.contains($0) || $0 == .manifestPrivacy }
        case .maxMessenger: return Patch.allCases.filter { Self.maxOnly.contains($0) || [.videoMyTracker, .manifestPrivacy].contains($0) }
        case .gis: return Patch.allCases.filter { Self.gisOnly.contains($0) || [.manifestPrivacy, .deviceData, .installedApps].contains($0) }
        case .video:
            let supported: Set<Patch> = Self.videoOnly.union([
                .video, .feed, .clips, .manifestPrivacy, .nativeDiagnostics, .measurementTelemetry, .installedApps, .deviceData, .vkClips, .vkMarusia
            ])
            return Patch.allCases.filter { supported.contains($0) }
        }
    }
    /// Design variants, removal of Android assistant integration and network log redaction are explicit choices.
    public var allCompatibleSelection: Set<Patch> { allCompatibleSelection(versionCode: nil) }
    func allCompatibleSelection(versionCode: String?) -> Set<Patch> {
        var excluded: Set<Patch> = [.vkOldDesign, .vkNewDesign, .yandexAliceSystemAssistant, .yandexNetworkDiagnostics]
        if self == .video && versionCode != VKVideo58126Profile.versionCode {
            excluded.formUnion([.videoIndependentInstall, .videoDownload])
        }
        return Set(patches).subtracting(excluded)
    }
    /// One policy for the decoded engine and APK pipeline. Analysis can
    /// inspect every Yandex category without enabling it for modification.
    /// Automatic Yandex modifications use the conservative preset; an
    /// explicit selection is never silently expanded or narrowed.
    func selectionForOperation(requested: Set<Patch>, autoSelect: Bool, analysisOnly: Bool,
                               versionCode: String? = nil) -> Set<Patch> {
        guard autoSelect else { return requested }
        if self == .yandexBrowser {
            return analysisOnly ? Set(patches) : recommended
        }
        return allCompatibleSelection(versionCode: versionCode)
    }

    public var recommended: Set<Patch> { recommended(versionCode: nil) }
    func recommended(versionCode: String?) -> Set<Patch> {
        switch self {
        case .vk: return [.music, .video, .feed, .clips, .banners]
        case .video: return allCompatibleSelection(versionCode: versionCode)
            .subtracting([.nativeDiagnostics, .installedApps, .deviceData, .vkClips, .vkMarusia, .videoDownload])
        case .yandexBrowser: return [.yandexMetrica, .yandexMetricaOptOut, .yandexPushAnalytics, .yandexMetricaContext, .manifestPrivacy, .yandexCrashlyticsAutoEnable]
        case .maxMessenger: return [.videoMyTracker]
        case .gis: return [.gisClickstream, .gisAIAnalytics, .gisAdvertisingID]
        }
    }
}
