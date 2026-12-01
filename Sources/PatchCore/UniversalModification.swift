import Foundation

public enum UniversalModification: String, Codable, CaseIterable, Sendable {
    case banners, analytics, attribution, crashes, telemetry, locationSharing, sdkLocation, sdkCollection, sdkIdentifiers, sdkNetworkData, networkTelemetry, sdkStartupCollection, sdkEmptyMarkers
    public var title: String {
        switch self {
        case .banners: return "Загрузка баннеров"
        case .analytics: return "События и свойства аналитики"
        case .attribution: return "События рекламной атрибуции"
        case .crashes: return "Отчёты об ошибках и сбоях"
        case .telemetry: return "Диагностические события"
        case .locationSharing: return "Передача координат в SDK аналитики"
        case .sdkLocation: return "Сбор геолокации аналитическими SDK"
        case .sdkCollection: return "Автоматический сбор и отправка аналитики"
        case .sdkIdentifiers: return "Сбор рекламных и аппаратных идентификаторов SDK"
        case .sdkNetworkData: return "Сбор данных оператора связи SDK"
        case .networkTelemetry: return "Передача сетевых параметров в SDK телеметрии"
        case .sdkStartupCollection: return "Сбор Firebase при запуске (манифест)"
        case .sdkEmptyMarkers: return "Очистка изолированных классов SDK (эксперимент)"
        }
    }
    public var detail: String {
        switch self {
        case .banners: return "Точные вызовы загрузки баннеров; рекламный контейнер может остаться."
        case .analytics: return "Firebase Analytics, AppMetrica и Mixpanel: отдельные события и пользовательские свойства."
        case .attribution: return "AppsFlyer и Adjust: точные вызовы регистрации событий."
        case .crashes: return "Crashlytics и AppMetrica: явная запись исключений и сообщений; автоматический сбор SDK может остаться."
        case .telemetry: return "Sentry и Crashlytics: диагностические breadcrumbs, теги, дополнительные поля и идентификатор отчёта. Не отключает весь SDK."
        case .locationSharing: return "AppMetrica/Yandex Metrica: явная передача Location в SDK; системная геолокация и собственная отправка приложения не изменяются."
        case .sdkLocation: return "AppMetrica: передаёт false в существующий setLocationTracking. Не меняет системные разрешения."
        case .sdkCollection: return "Firebase Analytics/Performance и AppMetrica: существующие переключатели сбора/отправки переводятся в false. Без найденного вызова изменения не выполняются."
        case .sdkIdentifiers: return "AppsFlyer: штатные переключатели Android ID, IMEI, OAID и рекламных ID. Не подменяет системные значения."
        case .sdkNetworkData: return "AppsFlyer: штатное отключение сбора имени мобильного и SIM-оператора."
        case .networkTelemetry: return "Отдельные известные события SDK с локально прослеженным сетевым аргументом. Эти вызовы учитываются отдельно от общих категорий аналитики и диагностики. Не меняет сетевые проверки, маршрутизацию или авторизацию."
        case .sdkStartupCollection: return "Штатные флаги Firebase Analytics, Performance и Crashlytics при наличии классов SDK. Провайдеры, разрешения и общая инициализация остаются."
        case .sdkEmptyMarkers: return "Пустые интерфейсы и простые final-классы с примитивными константами и тривиальными методами. Запускается отдельно от других категорий. Допускаются проверенные бинарные XML, таблица ресурсов и ограниченные PNG/NinePatch, WebP и JPEG в drawable/mipmap. Assets, raw, native и динамическая загрузка исключаются. Проверяются все сохранённые объявления DEX."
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
        case .sdkLocation: return .backgroundLocation
        case .sdkCollection: return .analytics
        case .sdkIdentifiers: return .identifiers
        case .sdkNetworkData: return .telemetry
        case .networkTelemetry: return .telemetry
        case .sdkStartupCollection: return .analytics
        case .sdkEmptyMarkers: return .analytics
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
        var forcedBoolean: Bool? = nil
    }
    static let additional: [String: Rule] = [
        "Lcom/mixpanel/android/mpmetrics/MixpanelAPI;->track(Ljava/lang/String;)V": .init(category:.analytics,sdk:"Mixpanel",opcode:"invoke-virtual",registers:2),
        "Lcom/mixpanel/android/mpmetrics/MixpanelAPI;->track(Ljava/lang/String;Lorg/json/JSONObject;)V": .init(category:.analytics,sdk:"Mixpanel",opcode:"invoke-virtual",registers:3),
        "Lio/appmetrica/analytics/AppMetrica;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V": .init(category:.crashes,sdk:"AppMetrica",opcode:"invoke-static",registers:2),
        "Lio/appmetrica/analytics/AppMetrica;->reportError(Ljava/lang/String;Ljava/lang/String;)V": .init(category:.crashes,sdk:"AppMetrica",opcode:"invoke-static",registers:2),
        "Lio/appmetrica/analytics/AppMetrica;->reportError(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V": .init(category:.crashes,sdk:"AppMetrica",opcode:"invoke-static",registers:3),
        "Lcom/google/firebase/perf/FirebasePerformance;->setPerformanceCollectionEnabled(Z)V": .init(category:.sdkCollection,sdk:"Firebase Performance",opcode:"invoke-virtual",registers:2,forcedBoolean:false),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setUserId(Ljava/lang/String;)V": .init(category:.telemetry,sdk:"Crashlytics",opcode:"invoke-virtual",registers:2),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKey(Ljava/lang/String;Ljava/lang/String;)V": .init(category:.telemetry,sdk:"Crashlytics",opcode:"invoke-virtual",registers:3),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKey(Ljava/lang/String;Z)V": .init(category:.telemetry,sdk:"Crashlytics",opcode:"invoke-virtual",registers:3),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKey(Ljava/lang/String;F)V": .init(category:.telemetry,sdk:"Crashlytics",opcode:"invoke-virtual",registers:3),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKey(Ljava/lang/String;I)V": .init(category:.telemetry,sdk:"Crashlytics",opcode:"invoke-virtual",registers:3),
        "Lio/sentry/Sentry;->addBreadcrumb(Ljava/lang/String;Ljava/lang/String;)V": .init(category:.telemetry,sdk:"Sentry",opcode:"invoke-static",registers:2),
        "Lio/sentry/Sentry;->addBreadcrumb(Lio/sentry/Breadcrumb;Lio/sentry/Hint;)V": .init(category:.telemetry,sdk:"Sentry",opcode:"invoke-static",registers:2),
        "Lio/sentry/Sentry;->setExtra(Ljava/lang/String;Ljava/lang/String;)V": .init(category:.telemetry,sdk:"Sentry",opcode:"invoke-static",registers:2),
        "Lio/sentry/Sentry;->setTag(Ljava/lang/String;Ljava/lang/String;)V": .init(category:.telemetry,sdk:"Sentry",opcode:"invoke-static",registers:2),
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
        "Lcom/yandex/metrica/YandexMetrica;->setLocation(Landroid/location/Location;)V": .init(category:.locationSharing,sdk:"Yandex Metrica",opcode:"invoke-static",registers:1),
        "Lio/appmetrica/analytics/AppMetrica;->setLocationTracking(Z)V": .init(category:.sdkLocation,sdk:"AppMetrica",opcode:"invoke-static",registers:1,forcedBoolean:false),
        "Lio/appmetrica/analytics/AppMetrica;->setDataSendingEnabled(Z)V": .init(category:.sdkCollection,sdk:"AppMetrica",opcode:"invoke-static",registers:1,forcedBoolean:false),
        "Lio/appmetrica/analytics/AppMetrica;->setStatisticsSending(Z)V": .init(category:.sdkCollection,sdk:"AppMetrica (legacy)",opcode:"invoke-static",registers:1,forcedBoolean:false),
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->setAnalyticsCollectionEnabled(Z)V": .init(category:.sdkCollection,sdk:"Firebase Analytics",opcode:"invoke-virtual",registers:2,forcedBoolean:false),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCrashlyticsCollectionEnabled(Z)V": .init(category:.crashes,sdk:"Crashlytics",opcode:"invoke-virtual",registers:2,forcedBoolean:false),
        "Lcom/appsflyer/AppsFlyerLib;->setCollectAndroidID(Z)V": .init(category:.sdkIdentifiers,sdk:"AppsFlyer",opcode:"invoke-virtual",registers:2,forcedBoolean:false),
        "Lcom/appsflyer/AppsFlyerLib;->setCollectIMEI(Z)V": .init(category:.sdkIdentifiers,sdk:"AppsFlyer",opcode:"invoke-virtual",registers:2,forcedBoolean:false),
        "Lcom/appsflyer/AppsFlyerLib;->setCollectOaid(Z)V": .init(category:.sdkIdentifiers,sdk:"AppsFlyer",opcode:"invoke-virtual",registers:2,forcedBoolean:false),
        "Lcom/appsflyer/AppsFlyerLib;->setDisableAdvertisingIdentifiers(Z)V": .init(category:.sdkIdentifiers,sdk:"AppsFlyer",opcode:"invoke-virtual",registers:2,forcedBoolean:true),
        "Lcom/appsflyer/AppsFlyerLib;->setDisableNetworkData(Z)V": .init(category:.sdkNetworkData,sdk:"AppsFlyer",opcode:"invoke-virtual",registers:2,forcedBoolean:true)
    ]
    static func rule(_ target: String) -> Rule? {
        if let n = UniversalAds.bannerCalls[target] {
            return .init(category:.banners,sdk:UniversalAds.sdk(target) ?? "Banner SDK",opcode:"invoke-virtual",registers:n)
        }
        return additional[target]
    }
    // Each private helper has the same argument word layout as the original
    // invoke, including the receiver for virtual calls. The caller's live
    // registers are never overwritten, even if the SDK setter throws.
    static let helperPrefix = "vkpatch$privacy$"
    private static let helperIndices = Dictionary(uniqueKeysWithValues: additional.keys.sorted().enumerated().map { ($0.element,$0.offset) })
    struct Helper {
        let signature: String
        let body: String
    }
    static func helper(_ target: String, rule: Rule) -> Helper? {
        guard let value = rule.forcedBoolean, target.hasSuffix("(Z)V"),
              let split = target.range(of: ";->"),
              let index = helperIndices[target] else { return nil }
        let receiver = String(target[..<split.lowerBound]) + ";"
        let virtual = rule.opcode == "invoke-virtual"
        guard (virtual && rule.registers == 2) ||
              (rule.opcode == "invoke-static" && rule.registers == 1) else { return nil }
        let signature = helperPrefix + String(index) + "(" + (virtual ? receiver : "") + "Z)V"
        let args = virtual ? "p0, v0" : "v0"
        let body = """
        .method private static \(signature)
            .locals 1
            const/4 v0, \(value ? "0x1" : "0x0")
            \(rule.opcode) {\(args)}, \(target)
            return-void
        .end method
        """
        return .init(signature:signature,body:body)
    }
    static func isSDKInternal(_ owner: String) -> Bool {
        UniversalAds.sdk(owner) != nil || UniversalPrivacy.classSignals(owner).contains { $0.kind == .sdk }
    }
}
