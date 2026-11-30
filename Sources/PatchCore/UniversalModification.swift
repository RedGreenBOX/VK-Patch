import Foundation

public enum UniversalModification: String, Codable, CaseIterable, Sendable {
    case banners, analytics, attribution, crashes, telemetry, locationSharing
    public var title: String {
        switch self {
        case .banners: return "Загрузка баннеров"
        case .analytics: return "События и свойства аналитики"
        case .attribution: return "События рекламной атрибуции"
        case .crashes: return "Отчёты об ошибках и сбоях"
        case .telemetry: return "Диагностические события"
        case .locationSharing: return "Передача координат в SDK аналитики"
        }
    }
    public var detail: String {
        switch self {
        case .banners: return "Точные вызовы загрузки баннеров; рекламный контейнер может остаться."
        case .analytics: return "Firebase Analytics и AppMetrica: отдельные события и пользовательские свойства."
        case .attribution: return "AppsFlyer и Adjust: точные вызовы регистрации событий."
        case .crashes: return "Crashlytics: запись исключений и диагностических сообщений; автоматический сбор SDK может остаться."
        case .telemetry: return "Sentry: добавление диагностических breadcrumbs; не отключает весь SDK."
        case .locationSharing: return "AppMetrica/Yandex Metrica: явная передача Location в SDK; системная геолокация и собственная отправка приложения не изменяются."
        }
    }
    public var privacyCategory: PrivacyCategory {
        switch self {
        case .banners: return .banners
        case .analytics: return .analytics
        case .attribution: return .tracking
        case .crashes: return .crashes
        case .telemetry: return .telemetry
        case .locationSharing: return .locationTransfer
        }
    }
}

public struct UniversalModificationCount: Codable, Sendable, Identifiable {
    public var id: String { category.rawValue }
    public let category: UniversalModification
    public let available: Int
    public let selected: Bool
    public let changed: Int
}

enum UniversalModificationRules {
    struct Rule {
        let category: UniversalModification
        let sdk: String
        let opcode: String
        let registers: Int
    }
    static let additional: [String: Rule] = [
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V": .init(category:.analytics,sdk:"Firebase Analytics",opcode:"invoke-virtual",registers:3),
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V": .init(category:.analytics,sdk:"Firebase Analytics",opcode:"invoke-virtual",registers:2),
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserProperty(Ljava/lang/String;Ljava/lang/String;)V": .init(category:.analytics,sdk:"Firebase Analytics",opcode:"invoke-virtual",registers:3),
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V": .init(category:.analytics,sdk:"AppMetrica",opcode:"invoke-static",registers:1),
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/lang/String;)V": .init(category:.analytics,sdk:"AppMetrica",opcode:"invoke-static",registers:2),
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V": .init(category:.analytics,sdk:"AppMetrica",opcode:"invoke-static",registers:2),
        "Lcom/yandex/metrica/YandexMetrica;->reportEvent(Ljava/lang/String;)V": .init(category:.analytics,sdk:"Yandex Metrica",opcode:"invoke-static",registers:1),
        "Lcom/yandex/metrica/YandexMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V": .init(category:.analytics,sdk:"Yandex Metrica",opcode:"invoke-static",registers:2),
        "Lcom/appsflyer/AppsFlyerLib;->logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V": .init(category:.attribution,sdk:"AppsFlyer",opcode:"invoke-virtual",registers:4),
        "Lcom/adjust/sdk/Adjust;->trackEvent(Lcom/adjust/sdk/AdjustEvent;)V": .init(category:.attribution,sdk:"Adjust",opcode:"invoke-static",registers:1),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;)V": .init(category:.crashes,sdk:"Crashlytics",opcode:"invoke-virtual",registers:2),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->log(Ljava/lang/String;)V": .init(category:.crashes,sdk:"Crashlytics",opcode:"invoke-virtual",registers:2),
        "Lio/sentry/Sentry;->addBreadcrumb(Lio/sentry/Breadcrumb;)V": .init(category:.telemetry,sdk:"Sentry",opcode:"invoke-static",registers:1),
        "Lio/sentry/Sentry;->addBreadcrumb(Ljava/lang/String;)V": .init(category:.telemetry,sdk:"Sentry",opcode:"invoke-static",registers:1),
        "Lio/appmetrica/analytics/AppMetrica;->setLocation(Landroid/location/Location;)V": .init(category:.locationSharing,sdk:"AppMetrica",opcode:"invoke-static",registers:1),
        "Lcom/yandex/metrica/YandexMetrica;->setLocation(Landroid/location/Location;)V": .init(category:.locationSharing,sdk:"Yandex Metrica",opcode:"invoke-static",registers:1)
    ]
    static func rule(_ target: String) -> Rule? {
        if let n = UniversalAds.bannerCalls[target] {
            return .init(category:.banners,sdk:UniversalAds.sdk(target) ?? "Banner SDK",opcode:"invoke-virtual",registers:n)
        }
        return additional[target]
    }
    static func isSDKInternal(_ owner: String) -> Bool {
        UniversalAds.sdk(owner) != nil || UniversalPrivacy.classSignals(owner).contains { $0.kind == .sdk }
    }
}
