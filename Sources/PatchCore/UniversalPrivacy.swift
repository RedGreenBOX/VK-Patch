import Foundation

public enum PrivacyCategory: String, Codable, CaseIterable, Sendable {
    case advertising, banners, analytics, telemetry, crashes, statistics, microphone, assistant, vpn, installedApps, identifiers, location, camera, contacts, clipboard, accessibility, background, sensors, tracking, backgroundLocation, geofencing, nearbyDevices, movement, networkTransfer, locationTransfer, filesMedia, accounts
    public var title: String {
        switch self {
        case .advertising: return "Реклама"
        case .banners: return "Баннеры"
        case .analytics: return "Аналитика"
        case .telemetry: return "Телеметрия"
        case .crashes: return "Диагностика и сбои"
        case .statistics: return "Статистика использования"
        case .microphone: return "Микрофон и запись звука"
        case .assistant: return "Ассистенты и распознавание речи"
        case .vpn: return "VPN и параметры сети"
        case .installedApps: return "Другие приложения"
        case .identifiers: return "Идентификаторы и модель устройства"
        case .location: return "Геолокация"
        case .camera: return "Камера"
        case .contacts: return "Контакты, звонки и SMS"
        case .clipboard: return "Буфер обмена"
        case .accessibility: return "Специальные возможности и захват экрана"
        case .background: return "Фоновые задачи"
        case .sensors: return "Датчики и физическая активность"
        case .tracking: return "Атрибуция и трекеры"
        case .backgroundLocation: return "Фоновая геолокация"
        case .geofencing: return "Геозоны и GNSS"
        case .nearbyDevices: return "Wi-Fi, Bluetooth и сотовые сети"
        case .movement: return "Движение и физическая активность"
        case .networkTransfer: return "Сетевые операции"
        case .locationTransfer: return "Возможная передача геоданных"
        case .filesMedia: return "Файлы и медиатека"
        case .accounts: return "Аккаунты устройства"
        }
    }
}

public enum PrivacyEvidenceKind: String, Codable, CaseIterable, Sendable {
    case permission, manifest, sdk, api, literal, heuristic, nativeLiteral, archiveName, registerFlow, interproceduralFlow, controlFlow, storageFlow, nativeImport, nativeRelocation, nativeReference, resolvedString, reflectionLookup, configurationKey
    public var title: String {
        switch self {
        case .permission: return "Разрешение"
        case .manifest: return "Компонент манифеста"
        case .sdk: return "Класс SDK"
        case .api: return "Вызов API / доступ к полю"
        case .literal: return "Точная строка / константа"
        case .heuristic: return "Эвристика имени"
        case .nativeLiteral: return "Строка нативной библиотеки"
        case .archiveName: return "Имя файла APK"
        case .registerFlow: return "Локальная цепочка регистров"
        case .interproceduralFlow: return "Межпроцедурная цепочка"
        case .controlFlow: return "Цепочка через граф управления (CFG)"
        case .storageFlow: return "Локальная цепочка через хранилище"
        case .nativeImport: return "Импорт ELF"
        case .nativeRelocation: return "Динамическая релокация ELF"
        case .nativeReference: return "Кандидат адресной ссылки ARM64"
        case .resolvedString: return "Восстановленный аргумент строки"
        case .reflectionLookup: return "Рефлексивный поиск метода"
        case .configurationKey: return "Ключ файла конфигурации"
        }
    }
}

public struct UniversalPrivacyAudit: Codable, Sendable {
    public struct Evidence: Codable, Sendable, Identifiable {
        public var id: String { kind.rawValue + ":" + file + ":" + String(line) + ":" + target + ":" + explanation }
        public let kind: PrivacyEvidenceKind
        public let file: String
        public let line: Int
        public let target: String
        public let explanation: String
    }
    public struct Count: Codable, Sendable, Identifiable {
        public var id: String { kind.rawValue }
        public let kind: PrivacyEvidenceKind
        public let count: Int
    }
    public struct Category: Codable, Sendable, Identifiable {
        public var id: String { category.rawValue }
        public let category: PrivacyCategory
        public let counts: [Count]
        public let examples: [Evidence]
        public var total: Int { counts.reduce(0) { $0 + $1.count } }
    }
    public let categories: [Category]
    public let nativeScanned: Int
    public let nativeExpected: Int
    public let nativeSkipped: [String]
    public let archiveEntries: Int
    public let interprocedural: UniversalInterproceduralAudit?
    public let controlFlow: UniversalControlFlowAudit?
    public let storageFlow: UniversalStorageAudit?
    public let nativeELF: UniversalNativeAudit?
    public var networkFlow: UniversalNetworkFlowAudit? = nil
    public var configReview: UniversalConfigCoverage? = nil
    public var total: Int { categories.reduce(0) { $0 + $1.total } }
    public var lines: [String] {
        let found = categories.filter { $0.total > 0 }
        var result: [String] = ["Приватность: \(found.count)/\(categories.count) категорий с признаками · \(total) статических находок.",
         "Нативные библиотеки: \(nativeScanned)/\(nativeExpected) проверено по строковым маркерам; пропущено \(nativeSkipped.count). Имена записей APK: \(archiveEntries).",
         "Разрешение, наличие SDK или вызов API не доказывают выполнение, передачу данных или постоянную прослушку. Нулевой результат не гарантирует отсутствия функции. Модифицируются только выбранные точные вызовы из каталога; остальные признаки диагностические."]
        result.append(contentsOf: interprocedural?.lines ?? [])
        result.append(contentsOf: controlFlow?.lines ?? [])
        result.append(contentsOf: storageFlow?.lines ?? [])
        result.append(contentsOf: nativeELF?.lines ?? [])
        result.append(contentsOf: networkFlow?.lines ?? [])
        if let configReview { result.append(configReview.line) }
        for item in found {
            let counts = item.counts.map { "\($0.kind.title) \($0.count)" }
            result.append(item.category.title + ": " + counts.joined(separator: " · "))
        }
        return result
    }
}

enum UniversalPrivacy {
    typealias Category = PrivacyCategory
    typealias Kind = PrivacyEvidenceKind
    struct Signal: Equatable {
        let category: Category
        let kind: Kind
        let explanation: String
        var networkFlow: UniversalNetworkFlowAudit.Relation? = nil
    }
    private struct Family {
        let prefix: String
        let name: String
        let category: Category
    }
    private static let families: [Family] = [
        .init(prefix:"Lcom/google/firebase/analytics/",name:"Firebase Analytics",category:.analytics),
        .init(prefix:"Lcom/google/android/gms/measurement/",name:"Google Measurement",category:.analytics),
        .init(prefix:"Lcom/google/firebase/crashlytics/",name:"Crashlytics",category:.crashes),
        .init(prefix:"Lcom/google/firebase/perf/",name:"Firebase Performance",category:.telemetry),
        .init(prefix:"Lio/sentry/",name:"Sentry",category:.crashes),
        .init(prefix:"Lcom/bugsnag/",name:"Bugsnag",category:.crashes),
        .init(prefix:"Lcom/datadog/android/",name:"Datadog",category:.telemetry),
        .init(prefix:"Lcom/appsflyer/",name:"AppsFlyer",category:.tracking),
        .init(prefix:"Lcom/adjust/sdk/",name:"Adjust",category:.tracking),
        .init(prefix:"Lio/branch/referral/",name:"Branch",category:.tracking),
        .init(prefix:"Lcom/my/tracker/",name:"MyTracker",category:.analytics),
        .init(prefix:"Lio/appmetrica/analytics/",name:"AppMetrica",category:.analytics),
        .init(prefix:"Lcom/yandex/metrica/",name:"Yandex Metrica",category:.analytics),
        .init(prefix:"Lcom/huawei/hms/analytics/",name:"Huawei Analytics",category:.analytics),
        .init(prefix:"Lcom/amplitude/",name:"Amplitude",category:.analytics),
        .init(prefix:"Lcom/mixpanel/",name:"Mixpanel",category:.analytics),
        .init(prefix:"Lcom/segment/analytics/",name:"Segment",category:.analytics),
        .init(prefix:"Lcom/flurry/",name:"Flurry",category:.analytics),
        .init(prefix:"Lcom/microsoft/appcenter/analytics/",name:"App Center Analytics",category:.analytics),
        .init(prefix:"Lcom/microsoft/appcenter/crashes/",name:"App Center Crashes",category:.crashes),
        .init(prefix:"Lru/ok/tracer/",name:"Tracer",category:.crashes),
        .init(prefix:"Lio/opentelemetry/",name:"OpenTelemetry",category:.telemetry)
    ]
    private static let permissions: [String: Category] = [
        "RECORD_AUDIO":.microphone, "CAPTURE_AUDIO_OUTPUT":.microphone, "FOREGROUND_SERVICE_MICROPHONE":.microphone,
        "CAPTURE_AUDIO_HOTWORD":.assistant, "BIND_VOICE_INTERACTION":.assistant, "BIND_SPEECH_RECOGNITION_SERVICE":.assistant,
        "QUERY_ALL_PACKAGES":.installedApps, "PACKAGE_USAGE_STATS":.statistics,
        "ACCESS_FINE_LOCATION":.location, "ACCESS_COARSE_LOCATION":.location, "ACCESS_BACKGROUND_LOCATION":.backgroundLocation,
        "FOREGROUND_SERVICE_LOCATION":.backgroundLocation,
        "ACCESS_WIFI_STATE":.nearbyDevices, "CHANGE_WIFI_STATE":.nearbyDevices, "NEARBY_WIFI_DEVICES":.nearbyDevices,
        "BLUETOOTH_SCAN":.nearbyDevices, "BLUETOOTH_CONNECT":.nearbyDevices, "BLUETOOTH_ADVERTISE":.nearbyDevices,
        "BLUETOOTH_ADMIN":.nearbyDevices, "UWB_RANGING":.nearbyDevices,
        "READ_EXTERNAL_STORAGE":.filesMedia, "WRITE_EXTERNAL_STORAGE":.filesMedia, "MANAGE_EXTERNAL_STORAGE":.filesMedia,
        "READ_MEDIA_IMAGES":.filesMedia, "READ_MEDIA_VIDEO":.filesMedia, "READ_MEDIA_AUDIO":.filesMedia,
        "READ_MEDIA_VISUAL_USER_SELECTED":.filesMedia, "ACCESS_MEDIA_LOCATION":.location,
        "GET_ACCOUNTS":.accounts, "MANAGE_ACCOUNTS":.accounts, "INTERNET":.networkTransfer, "CAMERA":.camera, "FOREGROUND_SERVICE_CAMERA":.camera,
        "READ_CONTACTS":.contacts, "WRITE_CONTACTS":.contacts, "READ_CALL_LOG":.contacts, "READ_SMS":.contacts,
        "RECEIVE_SMS":.contacts, "READ_PHONE_NUMBERS":.identifiers, "READ_PHONE_STATE":.identifiers,
        "READ_PRIVILEGED_PHONE_STATE":.identifiers, "BIND_VPN_SERVICE":.vpn, "ACCESS_NETWORK_STATE":.vpn,
        "BIND_ACCESSIBILITY_SERVICE":.accessibility, "BIND_NOTIFICATION_LISTENER_SERVICE":.accessibility,
        "FOREGROUND_SERVICE_MEDIA_PROJECTION":.accessibility, "RECEIVE_BOOT_COMPLETED":.background,
        "FOREGROUND_SERVICE":.background, "WAKE_LOCK":.background, "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS":.background,
        "SCHEDULE_EXACT_ALARM":.background, "USE_EXACT_ALARM":.background,
        "BODY_SENSORS":.sensors, "BODY_SENSORS_BACKGROUND":.sensors, "ACTIVITY_RECOGNITION":.movement,
        "HIGH_SAMPLING_RATE_SENSORS":.sensors, "ACCESS_ADSERVICES_AD_ID":.identifiers,
        "ACCESS_ADSERVICES_ATTRIBUTION":.tracking, "ACCESS_ADSERVICES_TOPICS":.tracking
    ]
    private static let namedHeuristics: [(String,Category)] = [
        ("hotword",.assistant),("wakeword",.assistant),("wake_word",.assistant),("voiceassistant",.assistant),
        ("voice_assistant",.assistant),("alwayslistening",.assistant),("keywordspotting",.assistant),
        ("vpncheck",.vpn),("vpn_check",.vpn),("vpn_detect",.vpn),("isvpn",.vpn),("detectvpn",.vpn),
        ("installedpackages",.installedApps),("installedapps",.installedApps),
        ("adbanner",.banners),("ad_banner",.banners),("bannerad",.banners),("banner_ad",.banners),
        ("interstitialad",.advertising),("rewardedad",.advertising),("nativead",.advertising),
        ("telemetry",.telemetry),("analytics",.analytics),("usagestats",.statistics),
        ("backgroundlocation",.backgroundLocation),("background_location",.backgroundLocation),
        ("locationtracking",.location),("location_tracker",.location),("locationhistory",.location),
        ("geofence",.geofencing),("geofencing",.geofencing),("gnss",.geofencing),
        ("wifiscan",.nearbyDevices),("bluetoothscan",.nearbyDevices),("cellinfo",.nearbyDevices),
        ("activityrecognition",.movement),("stepcounter",.movement),
        ("uploadlocation",.locationTransfer),("sendlocation",.locationTransfer),("reportlocation",.locationTransfer)
    ]
    static func nameSignals(_ value: String, kind: Kind = .heuristic) -> [Signal] {
        let text = value.lowercased()
        var seen = Set<Category>()
        return namedHeuristics.compactMap { marker, category in
            guard text.contains(marker), seen.insert(category).inserted else { return nil }
            return Signal(category: category, kind: kind, explanation: "Имя содержит " + marker + "; назначение требует проверки.")
        }
    }
    static var dependencyPrefixes: [String] {
        Array(Set(families.map(\.prefix) + UniversalAds.sdks.map { $0.0 })).sorted()
    }
    static func dependencyFamily(_ owner: String) -> String? {
        UniversalAds.sdk(owner) ?? families.first(where: { owner.hasPrefix($0.prefix) })?.name
    }
    static func classSignals(_ owner: String) -> [Signal] {
        var signals = nameSignals(owner)
        if let sdk = UniversalAds.sdk(owner) {
            signals.append(.init(category: owner.contains("/identifier/") ? .identifiers : .advertising, kind: .sdk, explanation: sdk))
        }
        if let family = families.first(where: { owner.hasPrefix($0.prefix) }) {
            signals.append(.init(category: family.category, kind: .sdk, explanation: family.name))
        }
        return signals
    }
    static func manifestSignals(node: String, name: String?, permission: String?, inQueries: Bool, foregroundServiceType: UInt32? = nil) -> [Signal] {
        var signals: [Signal] = []
        func checkPermission(_ value: String, kind: Kind) {
            if value == "com.google.android.gms.permission.AD_ID" {
                signals.append(.init(category: .identifiers, kind: kind, explanation: "Рекламный идентификатор Google."))
            } else if value.hasPrefix("android.permission."), let category = permissions[String(value.dropFirst("android.permission.".count))] {
                signals.append(.init(category: category, kind: kind, explanation: "Декларация " + value + "; не подтверждает использование."))
            }
        }
        if let name, node == "uses-permission" || node.hasPrefix("uses-permission-sdk-") {
            checkPermission(name, kind: .permission)
        } else if let name {
            let descriptor = "L" + name.replacingOccurrences(of: ".", with: "/") + ";"
            if let family = families.first(where: { descriptor.hasPrefix($0.prefix) }) {
                signals.append(.init(category: family.category, kind: .manifest, explanation: family.name))
            }
            if let sdk = UniversalAds.sdk(descriptor) {
                signals.append(.init(category: .advertising, kind: .manifest, explanation: sdk))
            }
            signals += nameSignals(name)
        }
        if let permission { checkPermission(permission, kind: .manifest) }
        if node == "service", let flags = foregroundServiceType {
            if flags & 0x8 != 0 {
                signals.append(.init(category:.backgroundLocation,kind:.manifest,explanation:"foregroundServiceType=location; служба может получать координаты при свёрнутом приложении, факт работы не установлен."))
            }
            if flags & 0x80 != 0 {
                signals.append(.init(category:.microphone,kind:.manifest,explanation:"foregroundServiceType=microphone; декларация типа службы, не факт записи."))
            }
            if flags & 0x40 != 0 {
                signals.append(.init(category:.camera,kind:.manifest,explanation:"foregroundServiceType=camera; декларация типа службы, не факт записи."))
            }
        }
        if node == "queries" || inQueries && ["package","intent","provider"].contains(node) {
            signals.append(.init(category: .installedApps, kind: .manifest, explanation: "Объявленная видимость других пакетов; не факт просмотра."))
        }
        return signals
    }

    static func callSignals(_ target: String, vpnConstant: Bool = false, notVPNConstant: Bool = false) -> [Signal] {
        guard let sep = target.range(of: ";->"), let open = target[sep.upperBound...].firstIndex(of: "(") else { return [] }
        let owner = String(target[..<sep.lowerBound]) + ";"
        let method = String(target[sep.upperBound..<open])
        var result: [Signal] = []
        func add(_ category: Category, _ why: String, _ kind: Kind = .api) {
            result.append(.init(category: category, kind: kind, explanation: why))
        }
        func isAPI(_ cls: String, _ methods: [String]) -> Bool {
            owner == cls && methods.contains(method)
        }
        if let family = families.first(where: { owner.hasPrefix($0.prefix) }) {
            add(family.category, "Вызов API " + family.name + "; фактическая отправка не установлена.")
        }
        if UniversalAds.bannerCalls[target] != nil {
            add(.banners, "Точная сигнатура загрузки баннера.")
        } else if let sdk = UniversalAds.sdk(owner) {
            if owner.contains("/identifier/") {
                add(.identifiers, "API рекламного идентификатора.")
            } else {
                add(.advertising, "Вызов SDK " + sdk + "; назначение конкретного вызова требует проверки.")
            }
        }
        if isAPI("Landroid/media/AudioRecord;",["startRecording","read","<init>","getMinBufferSize"]) ||
            isAPI("Landroid/media/MediaRecorder;",["setAudioSource","start","setOutputFile"]) ||
            isAPI("Landroid/media/AudioRecord$Builder;",["setAudioSource","build"]) {
            add(.microphone, "Аудиозахват или его настройка; длительность, источник и фоновой режим не установлены.")
        }
        if owner.hasPrefix("Landroid/speech/") || owner.hasPrefix("Landroid/service/voice/") ||
            owner.hasPrefix("Landroid/media/soundtrigger/") ||
            owner.hasPrefix("Landroid/hardware/soundtrigger/") {
            add(.assistant, "Речевой API или механизм распознавания; не доказательство постоянной прослушки.")
        }
        if isAPI("Landroid/net/NetworkCapabilities;",["hasTransport","hasCapability"]) ||
            isAPI("Landroid/net/ConnectivityManager;",["getNetworkCapabilities","getAllNetworks","getActiveNetwork","registerNetworkCallback","getNetworkInfo"]) ||
            isAPI("Landroid/net/NetworkInfo;",["getType","getTypeName"]) {
            add(.vpn, vpnConstant && method == "hasTransport" ? "Вызов hasTransport с непосредственно предшествующей константой 4 (TRANSPORT_VPN); линейная эвристика." : "Общий сетевой API; может быть нужен для нормальной работы, не доказательство VPN-проверки.", vpnConstant && method == "hasTransport" ? .literal : .api)
        }
        if notVPNConstant && target == "Landroid/net/NetworkCapabilities;->hasCapability(I)Z" {
            add(.vpn,"Вызов hasCapability с непосредственно предшествующей константой 15 (NET_CAPABILITY_NOT_VPN); линейная эвристика.",.literal)
        }
        if !result.contains(where:{ $0.category == .vpn }), let signal = UniversalVPNReview.call(owner,method) {
            result.append(signal)
        }
        if owner == "Landroid/net/VpnService;" || owner == "Landroid/net/VpnService$Builder;" {
            add(.vpn, "API создания или настройки VPN, не обязательно обнаружение VPN.")
        }
        if isAPI("Landroid/content/pm/PackageManager;",["getInstalledPackages","getInstalledApplications","queryIntentActivities","queryIntentServices","queryBroadcastReceivers","getPackageInfo","getApplicationInfo","getPackagesForUid","getLaunchIntentForPackage","getInstalledModules","getPackageUid"]) ||
            isAPI("Landroid/content/pm/LauncherApps;",["getActivityList","getApplicationInfo","isPackageEnabled"]) ||
            isAPI("Landroid/app/ActivityManager;",["getRunningAppProcesses","getRunningTasks","getRunningServices"]) {
            add(.installedApps, "Запрос сведений о пакетах или других процессах; не доказательство массового сбора.")
        }
        if owner == "Landroid/app/usage/UsageStatsManager;" {
            add(.statistics, "API статистики использования приложений.")
        }
        if isAPI("Landroid/provider/Settings$Secure;",["getString","getInt","getLong"]) ||
            isAPI("Landroid/telephony/TelephonyManager;",["getDeviceId","getImei","getMeid","getSubscriberId","getSimSerialNumber","getLine1Number","getNetworkOperator","getNetworkCountryIso"]) ||
            isAPI("Landroid/os/Build;",["getSerial"]) ||
            isAPI("Landroid/net/wifi/WifiInfo;",["getMacAddress","getSSID","getBSSID"]) ||
            isAPI("Landroid/bluetooth/BluetoothAdapter;",["getAddress"]) ||
            owner.hasPrefix("Lcom/google/android/gms/appset/") ||
            owner.hasPrefix("Lcom/huawei/hms/ads/identifier/") ||
            owner.hasPrefix("Landroid/adservices/adid/") ||
            owner.hasPrefix("Lcom/google/firebase/installations/") {
            add(.identifiers, "Чтение параметров или идентификаторов; конкретное значение и отправка требуют анализа.")
        }
        let locationAPI = owner.hasPrefix("Landroid/location/") ||
            owner.hasPrefix("Lcom/google/android/gms/location/") ||
            owner.hasPrefix("Lcom/huawei/hms/location/") ||
            owner.hasPrefix("Lcom/yandex/mapkit/location/") ||
            owner.hasPrefix("Lcom/amap/api/location/") ||
            owner.hasPrefix("Lcom/baidu/location/") ||
            owner.hasPrefix("Lcom/mapbox/android/core/location/")
        if locationAPI {
            if ["requestLocationUpdates","requestLocation","startLocation","subscribeForLocationUpdates"].contains(method) {
                add(.location, "Запрос регулярных или разовых обновлений координат; частота и работа в фоне не установлены.")
            } else if ["getLastKnownLocation","getLastLocation","getCurrentLocation","getLatitude","getLongitude","getAltitude","getAccuracy","getSpeed","getBearing","getLocations"].contains(method) {
                add(.location, "Получение координат, данных о точности или движении; передача не установлена.")
            } else {
                add(.location, "API геолокации; назначение вызова требует проверки.")
            }
        }
        if owner.hasPrefix("Landroid/location/Gnss") || owner.hasPrefix("Landroid/location/GpsStatus") ||
            isAPI("Landroid/location/LocationManager;",["addProximityAlert","removeProximityAlert","registerGnssStatusCallback","registerGnssMeasurementsCallback","addNmeaListener","registerGnssNavigationMessageCallback"]) ||
            (locationAPI && (owner.contains("Geofenc") || ["addGeofences","removeGeofences","createGeofencingClient"].contains(method))) {
            add(.geofencing, "API геозон, спутниковых измерений или GNSS; может быть штатной функцией навигации.")
        }
        if isAPI("Landroid/net/wifi/WifiManager;",["startScan","getScanResults","getConnectionInfo","getConfiguredNetworks"]) ||
            owner.hasPrefix("Landroid/net/wifi/rtt/") ||
            isAPI("Landroid/net/wifi/WifiInfo;",["getBSSID","getSSID","getMacAddress"]) ||
            isAPI("Landroid/telephony/TelephonyManager;",["getAllCellInfo","requestCellInfoUpdate","getCellLocation","getNeighboringCellInfo"]) ||
            owner.hasPrefix("Landroid/telephony/CellIdentity") || owner.hasPrefix("Landroid/telephony/CellInfo") ||
            owner.hasPrefix("Landroid/bluetooth/le/") ||
            isAPI("Landroid/bluetooth/BluetoothAdapter;",["startDiscovery","getBondedDevices","getBluetoothLeScanner"]) ||
            owner.hasPrefix("Landroid/uwb/") {
            add(.nearbyDevices, "Данные ближайших сетей или устройств; могут использоваться для оценки местоположения, но цель не установлена.")
        }
        if owner.hasPrefix("Lcom/google/android/gms/location/ActivityRecognition") ||
            owner.hasPrefix("Lcom/google/android/gms/location/ActivityTransition") ||
            owner.hasPrefix("Lcom/huawei/hms/location/ActivityIdentification") ||
            isAPI("Landroid/location/Location;",["getSpeed","getBearing"]) {
            add(.movement, "API активности, скорости или направления; назначение требует проверки.")
        }
        if isNetworkOperation(target) {
            add(.networkTransfer, "Сетевой вызов или запуск запроса; не подтверждает отправку персональных данных.")
        }
        if isAPI("Landroid/content/ContentResolver;",["openInputStream","openOutputStream","openFileDescriptor","openAssetFileDescriptor","query"]) ||
            owner.hasPrefix("Landroid/provider/MediaStore") ||
            isAPI("Landroid/os/Environment;",["getExternalStorageDirectory","getExternalStoragePublicDirectory","isExternalStorageManager"]) ||
            isAPI("Ljava/io/FileInputStream;",["<init>","read"]) ||
            isAPI("Ljava/io/FileOutputStream;",["<init>","write"]) ||
            owner.hasPrefix("Landroidx/documentfile/provider/") {
            add(.filesMedia, "Доступ к файлам, медиатеке или контент-провайдеру; возможна штатная работа приложения.")
        }
        if isAPI("Landroid/accounts/AccountManager;",["getAccounts","getAccountsByType","getAccountsByTypeAndFeatures","getAuthToken","peekAuthToken"]) {
            add(.accounts, "API сведений об аккаунтах или авторизационных токенах; значения не извлекаются.")
        }
        if owner == "Landroid/hardware/Camera;" || owner.hasPrefix("Landroid/hardware/camera2/") {
            add(.camera, "API камеры; не подтверждает запись.")
        }
        if owner == "Landroid/content/ClipboardManager;" || owner == "Landroid/text/ClipboardManager;" {
            add(.clipboard, "API буфера обмена.")
        }
        if owner.hasPrefix("Landroid/accessibilityservice/") || owner.hasPrefix("Landroid/view/accessibility/") ||
            owner.hasPrefix("Landroid/media/projection/") || owner.hasPrefix("Landroid/service/notification/") {
            add(.accessibility, "API accessibility, уведомлений или захвата экрана; возможна штатная функция.")
        }
        if owner == "Landroid/app/job/JobScheduler;" || owner == "Landroid/app/AlarmManager;" ||
            owner == "Landroidx/work/WorkManager;" || isAPI("Landroid/content/Context;",["startForegroundService","startService","bindService"]) {
            add(.background, "Планирование задач или запуск службы; не доказательство скрытого сбора.")
        }
        if owner == "Landroid/hardware/SensorManager;" { add(.sensors, "API датчиков устройства.") }
        if owner == "Landroid/provider/CallLog$Calls;" || owner.hasPrefix("Landroid/provider/ContactsContract") {
            add(.contacts, "API контактов или журнала звонков.")
        }
        if let rule = UniversalModificationRules.additional[target],
           !result.contains(where: { $0.category == rule.category.privacyCategory && $0.kind == .api }) {
            add(rule.category.privacyCategory, "Точная сигнатура API " + rule.sdk + "; факт передачи не установлен.")
        }
        // Never classify arbitrary substring matches as API evidence.
        result += nameSignals(method)
        if ["logEvent","trackEvent","sendEvent","recordEvent","reportEvent","sendTelemetry","uploadMetrics"].contains(method) &&
            !result.contains(where: { $0.category == .analytics || $0.category == .telemetry }) {
            add(.telemetry, "Название метода похоже на отправку событий; назначение не подтверждено.", .heuristic)
        }
        return result
    }

    // Narrow source/sink indicators for same-method review, not taint tracking.
    static func isCoordinateSource(_ target: String) -> Bool {
        let prefixes = ["Landroid/location/Location;->getLatitude()D","Landroid/location/Location;->getLongitude()D",
                        "Landroid/location/LocationManager;->getLastKnownLocation(",
                        "Lcom/google/android/gms/location/FusedLocationProviderClient;->getLastLocation(",
                        "Lcom/google/android/gms/location/FusedLocationProviderClient;->getCurrentLocation(",
                        "Lcom/huawei/hms/location/FusedLocationProviderClient;->getLastLocation("]
        return prefixes.contains { target.hasPrefix($0) }
    }
    static func isNetworkOperation(_ target: String) -> Bool {
        let prefixes = ["Ljava/net/HttpURLConnection;->connect(", "Ljava/net/URLConnection;->connect(",
                        "Ljava/net/HttpURLConnection;->getOutputStream(", "Ljava/net/URLConnection;->getOutputStream(",
                        "Ljava/net/Socket;->connect(", "Ljava/net/Socket;->getOutputStream(",
                        "Lokhttp3/Call;->execute(", "Lokhttp3/Call;->enqueue(",
                        "Lokhttp3/RealCall;->execute(", "Lokhttp3/RealCall;->enqueue(",
                        "Lretrofit2/Call;->execute(", "Lretrofit2/Call;->enqueue(",
                        "Landroid/webkit/WebView;->postUrl(", "Lio/grpc/ClientCall;->sendMessage("]
        return prefixes.contains { target.hasPrefix($0) }
    }
    struct MethodEvidence {
        var startLine = 0
        var method = ""
        private var coordinate: String?
        private var network: String?
        mutating func begin(_ name: String, line: Int) {
            self = MethodEvidence()
            startLine = line; method = name
        }
        mutating func observe(_ target: String) {
            if coordinate == nil, UniversalPrivacy.isCoordinateSource(target) { coordinate = target }
            if network == nil, UniversalPrivacy.isNetworkOperation(target) { network = target }
        }
        var cooccurrence: Signal? {
            guard let coordinate, let network else { return nil }
            return Signal(category:.locationTransfer,kind:.heuristic,
                explanation:"В одном методе найдены " + coordinate + " и " + network + ". Связь между значениями, достижимость и факт отправки не проверены.")
        }
    }

    static func literalSignals(_ line: String) -> [Signal] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("sget"), trimmed.contains(", Landroid/os/Build;->") {
            return [.init(category: .identifiers, kind: .api, explanation: "Чтение статического поля Build.")]
        }
        if trimmed.hasPrefix("sget"), trimmed.contains(", Landroid/provider/ContactsContract") ||
            trimmed.hasPrefix("sget") && trimmed.contains(", Landroid/provider/CallLog") ||
            trimmed.hasPrefix("sget") && trimmed.contains(", Landroid/provider/Telephony$Sms") {
            return [.init(category: .contacts, kind: .api, explanation: "Ссылка на системный контракт контактов, звонков или SMS.")]
        }
        guard trimmed.hasPrefix("const-string ") || trimmed.hasPrefix("const-string/jumbo "),
              let start = trimmed.range(of: ", \""), trimmed.hasSuffix("\"") else { return [] }
        let value = String(trimmed[start.upperBound...].dropLast())
        if let signal = UniversalVPNReview.literal(value) { return [signal] }
        let category: Category
        switch value.lowercased() {
        case "android_id","advertising_id","oaid","gaid","device_id","imei","imsi": category = .identifiers
        case "tun0","ppp0","wg0","transport_vpn","vpn": category = .vpn
        case "content://contacts","content://com.android.contacts","content://call_log/calls","content://sms": category = .contacts
        case "hotword","wakeword","wake_word","keyword_spotting": category = .assistant
        case "android.speech.action.recognize_speech","android.speech.recognitionservice": category = .assistant
        case "android.intent.action.boot_completed","android.intent.action.locked_boot_completed": category = .background
        case "latitude","longitude","gps_latitude","gps_longitude","last_known_location","location_history": category = .location
        case "background_location","android.permission.access_background_location": category = .backgroundLocation
        case "geofence","geofencing","gnss": category = .geofencing
        case "bssid","ssid","cell_id","cellid","bluetooth_scan": category = .nearbyDevices
        case "step_count","activity_recognition","walking","running": category = .movement
        default: return []
        }
        return [.init(category: category, kind: .literal, explanation: "Точное строковое совпадение; связь с исполнением не установлена.")]
    }
    // Only the immediate preceding instruction and the actual argument register.
    static func nearbyVPNConstant(previous: String, registers: String, opcode: String) -> Bool {
        guard opcode == "invoke-virtual" else { return false }
        let args = registers.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard args.count == 2, args[0] != args[1] else { return false }
        let line = previous.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = line.replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
        return words.count == 3 && ["const/4","const/16","const"].contains(words[0]) &&
            words[1] == args[1] && ["0x4","4"].contains(words[2])
    }

    struct Accumulator {
        private var counts: [Category:[Kind:Int]] = [:]
        private var examples: [Category:[Kind:[UniversalPrivacyAudit.Evidence]]] = [:]
        var nativeScanned = 0
        var nativeExpected = 0
        var nativeSkipped: [String] = []
        var archiveEntries = 0
        var interprocedural: UniversalInterproceduralAudit?
        var controlFlow: UniversalControlFlowAudit?
        var storageFlow: UniversalStorageAudit?
        var nativeELF: UniversalNativeAudit?
        var jniIndex = UniversalJNIBridge.Index()
        var networkFlow = UniversalNetworkFlowAudit()
        var configReview = UniversalConfigCoverage()
        mutating func record(_ signals: [Signal], file: String, line: Int, target: String) {
            for s in signals {
                if let relation = s.networkFlow { networkFlow.record(relation,file:file,line:line,kind:s.kind) }
                counts[s.category, default: [:]][s.kind, default: 0] += 1
                if (examples[s.category]?[s.kind]?.count ?? 0) < 12 {
                    examples[s.category,default: [:]][s.kind,default: []].append(.init(kind:s.kind,file:file,line:line,target:String(target.prefix(500)),explanation:s.explanation))
                }
            }
        }
        mutating func inspectArchive(root: URL, archive: APKArchive, progress: (Int,Int) -> Void) {
            let paths = archive.entries.keys.sorted()
            archiveEntries = paths.count
            let native = paths.filter { $0.hasPrefix("lib/") && $0.hasSuffix(".so") }
            nativeExpected = native.count
            let markers: [(String,Category)] = [
                ("AudioRecord",.microphone),
                ("SL_IID_RECORD",.microphone),("startRecording",.microphone),
                ("HotwordDetectionService",.assistant),("wakeword",.assistant),
                ("TRANSPORT_VPN",.vpn),("getInstalledPackages",.installedApps),
                ("getInstalledApplications",.installedApps),("getAdvertisingId",.identifiers),
                ("getDeviceId",.identifiers),("FirebaseAnalytics",.analytics),
                ("Crashlytics",.crashes),("AppsFlyer",.tracking),("telemetry",.telemetry),
                ("requestLocationUpdates",.location),("getLastKnownLocation",.location),
                ("getLatitude",.location),("getLongitude",.location),
                ("ACCESS_BACKGROUND_LOCATION",.backgroundLocation),("GeofencingClient",.geofencing),
                ("registerGnssStatusCallback",.geofencing),("getAllCellInfo",.nearbyDevices),
                ("getScanResults",.nearbyDevices),("ActivityRecognitionClient",.movement)
            ] + UniversalVPNReview.nativeMarkers.map { ($0,Category.vpn) }
            var budget: UInt64 = 512 * 1024 * 1024
            var elfBudget = UniversalNativeELF.totalBytes
            var xrefBudget = UniversalNativeELF.totalXrefBytes
            var elf = UniversalNativeAudit()
            elf.expectedARM64 = native.filter { $0.hasPrefix("lib/arm64-v8a/") }.count
            let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
            for path in paths where path.hasPrefix("res/") || path.hasPrefix("assets/") || path.hasPrefix("lib/") {
                record(UniversalPrivacy.nameSignals(path, kind: .archiveName), file:path,line:0,target:path)
            }
            let configPaths = paths.filter(UniversalConfigReview.isCandidate)
            configReview.expected = configPaths.count
            var configBudget = UniversalConfigReview.totalBytes
            for path in configPaths {
                let url = root.appendingPathComponent(path)
                guard configReview.attempted < UniversalConfigReview.maxFiles,
                      let entry = archive.entries[path],entry.size > 0,
                      entry.size <= UInt64(UniversalConfigReview.maxFileBytes),entry.size <= UInt64(configBudget),
                      let info = try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                      info.isRegularFile == true,info.isSymbolicLink != true,info.fileSize == Int(entry.size),
                      Engine.scanPath(url.resolvingSymlinksInPath().path) == rootPath + "/" + path else { continue }
                configReview.attempted += 1; configBudget -= Int(entry.size)
                guard let data = try? Data(contentsOf:url),UInt64(data.count) == entry.size,
                      let keys = UniversalConfigReview.inspect(data,path:path) else { continue }
                configReview.parsed += 1
                for key in keys {
                    record([UniversalConfigReview.signal(key)],file:path,line:0,target:key)
                }
            }
            for path in native {
                defer { progress(nativeScanned + nativeSkipped.count, nativeExpected) }
                let url = root.appendingPathComponent(path)
                if path.hasPrefix("lib/arm64-v8a/") {
                    if elf.libraries.count < UniversalNativeELF.maxLibraries,
                       let entry = archive.entries[path], entry.size > 0,
                       entry.size <= UInt64(UniversalNativeELF.maxBytes), entry.size <= UInt64(elfBudget),
                       let info = try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                       info.isRegularFile == true, info.isSymbolicLink != true, info.fileSize == Int(entry.size),
                       Engine.scanPath(url.resolvingSymlinksInPath().path) == rootPath + "/" + path,
                       let data = try? Data(contentsOf:url,options:.mappedIfSafe), UInt64(data.count) == entry.size {
                        elfBudget -= data.count
                        let xrefs = data.count <= UniversalNativeELF.maxXrefBytes && data.count <= xrefBudget
                        if xrefs { xrefBudget -= data.count }
                        do {
                            let item = try UniversalNativeELF.inspect(data,path:path,xrefKeys:markers.map { $0.0 },scanXrefs:xrefs)
                            elf.libraries.append(item)
                            for feature in item.xrefFeatures ?? [] {
                                guard let category = markers.first(where: { $0.0 == feature.key })?.1 else { continue }
                                for reference in feature.references {
                                    let offsets = "ADRP file+0x" + String(reference.adrpOffset,radix:16) + ", ADD file+0x" + String(reference.addOffset,radix:16)
                                    record([.init(category:category,kind:.nativeReference,
                                        explanation:offsets + ". Кандидат по шаблону инструкций; промежуточные изменения регистров и исполнение не доказаны.")],
                                        file:path,line:0,target:feature.key)
                                }
                            }
                            for imp in item.imports {
                                record([.init(category:imp.category,kind:.nativeImport,
                                    explanation:"Динамический символ ELF; назначение и фактический вызов не установлены.")],
                                    file:path,line:0,target:imp.name+" @ file+0x"+String(imp.symbolOffset,radix:16))
                                if imp.relocationCount > 0 {
                                    record([.init(category:imp.category,kind:.nativeRelocation,
                                        explanation:"\(imp.relocationCount) GLOB_DAT/JUMP_SLOT; адреса VA: "+imp.relocationSlots.map { "0x"+String($0,radix:16) }.joined(separator:", ")+". Это ссылки загрузчика, не вызовы.")],
                                        file:path,line:0,target:imp.name)
                                }
                            }
                        } catch { elf.libraries.append(UniversalNativeELF.failure(path,error)) }
                    } else { elf.skipped.append(path) }
                }
                guard let entry = archive.entries[path], entry.size <= 128 * 1024 * 1024, entry.size <= budget,
                      let info = try? url.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                      info.isRegularFile == true, info.isSymbolicLink != true, info.fileSize == Int(entry.size),
                      Engine.scanPath(url.resolvingSymlinksInPath().path) == rootPath + "/" + path,
                      let data = try? Data(contentsOf: url, options: .mappedIfSafe), UInt64(data.count) == entry.size else {
                    nativeSkipped.append(path); continue
                }
                budget -= entry.size
                for (marker,category) in markers where data.range(of: Data(marker.utf8)) != nil {
                    record([.init(category:category,kind:.nativeLiteral,explanation:"ASCII-маркер в бинарном файле; не подтверждает вызов или поток данных.")],
                        file:path,line:0,target:marker)
                }
                nativeScanned += 1
            }
            elf.bridge = jniIndex.correlate(elf)
            nativeELF = elf
        }
        func report() -> UniversalPrivacyAudit {
            let categories = Category.allCases.map { category in
                UniversalPrivacyAudit.Category(category:category,counts:Kind.allCases.compactMap { kind in
                    guard let n = counts[category]?[kind], n > 0 else { return nil }
                    return .init(kind:kind,count:n)
                }, examples:Kind.allCases.flatMap { examples[category]?[$0] ?? [] })
            }
            return .init(categories:categories,nativeScanned:nativeScanned,nativeExpected:nativeExpected,
                         nativeSkipped:nativeSkipped.sorted(),archiveEntries:archiveEntries,interprocedural:interprocedural,controlFlow:controlFlow,storageFlow:storageFlow,nativeELF:nativeELF,networkFlow:networkFlow,configReview:configReview)
        }
    }
}
