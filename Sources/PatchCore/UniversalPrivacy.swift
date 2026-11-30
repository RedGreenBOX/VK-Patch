import Foundation

public enum PrivacyCategory: String, Codable, CaseIterable, Sendable {
    case advertising, banners, analytics, telemetry, crashes, statistics, microphone, assistant, vpn, installedApps, identifiers, location, camera, contacts, clipboard, accessibility, background, sensors, tracking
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
        }
    }
}

public enum PrivacyEvidenceKind: String, Codable, CaseIterable, Sendable {
    case permission, manifest, sdk, api, literal, heuristic, nativeLiteral, archiveName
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
        }
    }
}

public struct UniversalPrivacyAudit: Codable, Sendable {
    public struct Evidence: Codable, Sendable, Identifiable {
        public var id: String { kind.rawValue + ":" + file + ":" + String(line) + ":" + target }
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
    public var total: Int { categories.reduce(0) { $0 + $1.total } }
    public var lines: [String] {
        ["Приватность: \(categories.filter { $0.total > 0 }.count)/\(categories.count) категорий с признаками · \(total) статических находок.",
         "Нативные библиотеки: \(nativeScanned)/\(nativeExpected) проверено по строковым маркерам; пропущено \(nativeSkipped.count). Имена записей APK: \(archiveEntries).",
         "Разрешение, наличие SDK или вызов API не доказывают выполнение, передачу данных или постоянную прослушку. Нулевой результат не гарантирует отсутствия функции. Все новые категории только диагностические."] +
        categories.filter { $0.total > 0 }.map { item in
            item.category.title + ": " + item.counts.map { "\($0.kind.title) \($0.count)" }.joined(separator: " · ")
        }
    }
}

enum UniversalPrivacy {
    typealias Category = PrivacyCategory
    typealias Kind = PrivacyEvidenceKind
    struct Signal: Equatable {
        let category: Category
        let kind: Kind
        let explanation: String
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
        "ACCESS_FINE_LOCATION":.location, "ACCESS_COARSE_LOCATION":.location, "ACCESS_BACKGROUND_LOCATION":.location,
        "FOREGROUND_SERVICE_LOCATION":.location, "CAMERA":.camera, "FOREGROUND_SERVICE_CAMERA":.camera,
        "READ_CONTACTS":.contacts, "WRITE_CONTACTS":.contacts, "READ_CALL_LOG":.contacts, "READ_SMS":.contacts,
        "RECEIVE_SMS":.contacts, "READ_PHONE_NUMBERS":.identifiers, "READ_PHONE_STATE":.identifiers,
        "READ_PRIVILEGED_PHONE_STATE":.identifiers, "BIND_VPN_SERVICE":.vpn, "ACCESS_NETWORK_STATE":.vpn,
        "BIND_ACCESSIBILITY_SERVICE":.accessibility, "BIND_NOTIFICATION_LISTENER_SERVICE":.accessibility,
        "FOREGROUND_SERVICE_MEDIA_PROJECTION":.accessibility, "RECEIVE_BOOT_COMPLETED":.background,
        "FOREGROUND_SERVICE":.background, "WAKE_LOCK":.background, "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS":.background,
        "SCHEDULE_EXACT_ALARM":.background, "USE_EXACT_ALARM":.background,
        "BODY_SENSORS":.sensors, "BODY_SENSORS_BACKGROUND":.sensors, "ACTIVITY_RECOGNITION":.sensors,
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
        ("telemetry",.telemetry),("analytics",.analytics),("usagestats",.statistics)
    ]
    static func nameSignals(_ value: String, kind: Kind = .heuristic) -> [Signal] {
        let text = value.lowercased()
        var seen = Set<Category>()
        return namedHeuristics.compactMap { marker, category in
            guard text.contains(marker), seen.insert(category).inserted else { return nil }
            return Signal(category: category, kind: kind, explanation: "Имя содержит " + marker + "; назначение требует проверки.")
        }
    }
    static func classSignals(_ owner: String) -> [Signal] {
        var signals = nameSignals(owner)
        if let sdk = UniversalAds.sdk(owner) {
            signals.append(.init(category: .advertising, kind: .sdk, explanation: sdk))
        }
        if let family = families.first(where: { owner.hasPrefix($0.prefix) }) {
            signals.append(.init(category: family.category, kind: .sdk, explanation: family.name))
        }
        return signals
    }
    static func manifestSignals(node: String, name: String?, permission: String?, inQueries: Bool) -> [Signal] {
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
        if node == "queries" || inQueries && ["package","intent","provider"].contains(node) {
            signals.append(.init(category: .installedApps, kind: .manifest, explanation: "Объявленная видимость других пакетов; не факт просмотра."))
        }
        return signals
    }

    static func callSignals(_ target: String, vpnConstant: Bool = false) -> [Signal] {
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
        if owner.hasPrefix("Landroid/location/") || owner.hasPrefix("Lcom/google/android/gms/location/") ||
            owner.hasPrefix("Lcom/huawei/hms/location/") { add(.location, "API геолокации.") }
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
        // Never classify arbitrary substring matches as API evidence.
        result += nameSignals(method)
        if ["logEvent","trackEvent","sendEvent","recordEvent","reportEvent","sendTelemetry","uploadMetrics"].contains(method) &&
            !result.contains(where: { $0.category == .analytics || $0.category == .telemetry }) {
            add(.telemetry, "Название метода похоже на отправку событий; назначение не подтверждено.", .heuristic)
        }
        return result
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
        let category: Category
        switch value.lowercased() {
        case "android_id","advertising_id","oaid","gaid","device_id","imei","imsi": category = .identifiers
        case "tun0","ppp0","wg0","transport_vpn","vpn": category = .vpn
        case "content://contacts","content://com.android.contacts","content://call_log/calls","content://sms": category = .contacts
        case "hotword","wakeword","wake_word","keyword_spotting": category = .assistant
        case "android.speech.action.recognize_speech","android.speech.recognitionservice": category = .assistant
        case "android.intent.action.boot_completed","android.intent.action.locked_boot_completed": category = .background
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
        mutating func record(_ signals: [Signal], file: String, line: Int, target: String) {
            for s in signals {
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
                ("AAudioStream_requestStart",.microphone),("AudioRecord",.microphone),
                ("SL_IID_RECORD",.microphone),("startRecording",.microphone),
                ("HotwordDetectionService",.assistant),("wakeword",.assistant),
                ("TRANSPORT_VPN",.vpn),("getInstalledPackages",.installedApps),
                ("getInstalledApplications",.installedApps),("getAdvertisingId",.identifiers),
                ("getDeviceId",.identifiers),("FirebaseAnalytics",.analytics),
                ("Crashlytics",.crashes),("AppsFlyer",.tracking),("telemetry",.telemetry),
                ("ANativeActivity",.background)
            ]
            var budget: UInt64 = 512 * 1024 * 1024
            let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
            for path in paths where path.hasPrefix("res/") || path.hasPrefix("assets/") || path.hasPrefix("lib/") {
                record(UniversalPrivacy.nameSignals(path, kind: .archiveName), file:path,line:0,target:path)
            }
            for path in native {
                defer { progress(nativeScanned + nativeSkipped.count, nativeExpected) }
                let url = root.appendingPathComponent(path)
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
        }
        func report() -> UniversalPrivacyAudit {
            let categories = Category.allCases.map { category in
                UniversalPrivacyAudit.Category(category:category,counts:Kind.allCases.compactMap { kind in
                    guard let n = counts[category]?[kind], n > 0 else { return nil }
                    return .init(kind:kind,count:n)
                }, examples:Kind.allCases.flatMap { examples[category]?[$0] ?? [] })
            }
            return .init(categories:categories,nativeScanned:nativeScanned,nativeExpected:nativeExpected,
                         nativeSkipped:nativeSkipped.sorted(),archiveEntries:archiveEntries)
        }
    }
}
