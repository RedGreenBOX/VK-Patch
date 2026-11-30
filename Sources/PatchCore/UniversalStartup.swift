import Foundation

public struct UniversalStartupAudit: Codable, Sendable {
    public struct Setting: Codable, Sendable {
        public let sdk: String
        public let key: String
        public let desired: String
        public let status: String
    }
    public let settings: [Setting]
    public let available: Int
    public let changed: Int
    public let providerReview: [String]
    public var lines: [String] {
        ["Автосбор Firebase: доступно \(available), изменено \(changed). Общие провайдеры и разрешения не меняются."] +
        settings.map { "  " + $0.sdk + ": " + $0.key + "=" + $0.desired + " — " + $0.status } +
        providerReview.map { "  Автозапуск, только диагностика: " + $0 }
    }
}

/// Opt-in SDK collection settings, not blanket component removal. A class
/// must actually occur in the complete original Smali inventory. Existing
/// resource-backed metadata and unsupported binary XML are not overwritten.
enum UniversalStartup {
    struct Rule {
        let owner: String
        let sdk: String
        let key: String
        let desired: String
    }
    static let rules: [Rule] = [
        .init(owner:"Lcom/google/firebase/analytics/FirebaseAnalytics;",sdk:"Firebase Analytics",key:"firebase_analytics_collection_deactivated",desired:"true"),
        .init(owner:"Lcom/google/firebase/perf/FirebasePerformance;",sdk:"Firebase Performance",key:"firebase_performance_collection_deactivated",desired:"true"),
        .init(owner:"Lcom/google/firebase/crashlytics/FirebaseCrashlytics;",sdk:"Firebase Crashlytics",key:"firebase_crashlytics_collection_enabled",desired:"false")
    ]
    static func plan(_ input: Data,owners: Set<String>,apply: Bool) throws -> (updated:Data?,audit:UniversalStartupAudit) {
        var inApp = false, inStartup = false
        var entries: [String:Int] = [:], resourceBacked = Set<String>(), review = Set<String>()
        let identity = try APKInspector.parse(input) { node in
            if node.depth <= 1 { inApp = node.depth == 1 && node.name == "application" }
            if node.depth <= 2 { inStartup = false }
            guard inApp else { return }
            if node.depth == 2, node.name == "provider",let name = node.androidStrings["name"] {
                let canonical = FeatureManifest.canonical(name,package:"")
                if canonical == "androidx.startup.InitializationProvider" || canonical == "com.google.firebase.provider.FirebaseInitProvider" ||
                    canonical.hasPrefix("io.sentry.android.core.") || canonical.hasPrefix("io.appmetrica.analytics.") {
                    review.insert(canonical)
                }
                inStartup = canonical == "androidx.startup.InitializationProvider"
            }
            if inStartup,node.depth == 3,node.name == "meta-data",node.androidStrings["value"] == "androidx.startup",
               let name = node.androidStrings["name"] {
                review.insert("AndroidX Startup: " + name)
            }
            guard node.depth == 2,node.name == "meta-data",let key = node.androidStrings["name"],
                  rules.contains(where:{$0.key == key}) else { return }
            entries[key,default:0] += 1
            if node.androidReferences["value"] != nil || node.androidReferences["resource"] != nil ||
                node.androidStrings["resource"] != nil { resourceBacked.insert(key) }
        }
        var values: [String:String] = [:], settings: [UniversalStartupAudit.Setting] = []
        for rule in rules where owners.contains(rule.owner) {
            let status: String
            if entries[rule.key,default:0] > 1 || resourceBacked.contains(rule.key) {
                status = "неоднозначный или ресурсный параметр; пропущен"
            } else {
                do {
                    let result = try BinaryManifestPrivacy.plan(input,selected:[],metadataOverrides:[rule.key:rule.desired])
                    if result.updated == nil { status = "уже отключено" }
                    else { values[rule.key] = rule.desired; status = apply ? "запланировано" : "доступно" }
                } catch { status = "неподдерживаемая структура бинарного XML" }
            }
            settings.append(.init(sdk:rule.sdk,key:rule.key,desired:rule.desired,status:status))
        }
        let updated: Data?
        if apply && !values.isEmpty {
            updated = try BinaryManifestPrivacy.plan(input,selected:[],metadataOverrides:values).updated
            guard let updated,try APKInspector.parse(updated) == identity else { throw PatchError("Не удалось проверить параметры автосбора SDK.") }
        } else { updated = nil }
        return (updated,.init(settings:settings,available:values.count,changed:updated == nil ? 0 : values.count,providerReview:Array(review.sorted().prefix(128))))
    }
}
