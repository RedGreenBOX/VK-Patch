import Foundation

public struct MAXPrivacyAudit: Codable, Sendable {
    public struct Family: Codable, Sendable {
        public let name: String
        public let classCount: Int
    }
    public let scannedDEX: Int
    public let expectedDEX: Int
    public let families: [Family]
    public let tracerInitializers: [String]
    public let tracerProviders: [String]
    public let oneLogServices: [String]
    public let errors: [String]

    public var lines: [String] {
        var result = ["MAX: проверено DEX \(scannedDEX)/\(expectedDEX). Именованные классы SDK:"]
        result += families.map { "  \($0.name): \($0.classCount)" }
        result += tracerInitializers.map { "Tracer: " + $0 }
        result += tracerProviders.map { "Provider: " + $0 }
        result += oneLogServices.map { "Service: " + $0 }
        result += errors.map { "Неполная диагностика: " + $0 }
        result.append("Имена классов не доказывают запуск SDK, наличие рекламы или отсутствие скрытых компонентов.")
        return result
    }
}

enum MAXPrivacyScanner {
    // Separate advertising-ID client from ad rendering SDK classes.
    static let families: [(String, String)] = [
        ("Google Advertising ID", "Lcom/google/android/gms/ads/identifier/"),
        ("Google Mobile Ads (кроме ID)", "Lcom/google/android/gms/ads/"),
        ("AppLovin", "Lcom/applovin/"), ("Meta Ads", "Lcom/facebook/ads/"),
        ("Yandex Ads", "Lcom/yandex/mobile/ads/"), ("myTarget", "Lcom/my/target/"),
        ("Unity Ads", "Lcom/unity3d/ads/"),
        ("Firebase Messaging", "Lcom/google/firebase/messaging/"),
        ("Tracer", "Lru/ok/tracer/"), ("OneLog", "Lru/ok/android/onelog/"),
        ("MyTracker", "Lcom/my/tracker/")
    ]
    static func familyIndex(_ descriptor: String) -> Int? {
        families.firstIndex { descriptor.hasPrefix($0.1) }
    }
    static func inspect(_ apk: URL, archive: APKArchive) -> MAXPrivacyAudit {
        var counts = Array(repeating: 0, count: families.count)
        var initializers: [String] = [], providers: [String] = [], services: [String] = [], errors: [String] = []
        var scanned = 0
        do {
            let identity = try APKInspector.parse(APKInspector.readManifest(apk)) { node in
                guard node.depth == 2, let name = node.androidStrings["name"] else { return }
                if node.name == "meta-data", name.hasPrefix("ru.ok.tracer.startup.Initializer@"),
                   let value = node.androidStrings["value"] { initializers.append(value) }
                if node.name == "provider", name == "ru.ok.tracer.startup.InitializationProvider" ||
                    (name == "androidx.startup.InitializationProvider" && node.androidStrings["authorities"]?.hasSuffix(".tracer-startup") == true) {
                    providers.append(name)
                }
                if node.name == "service", name == "ru.ok.android.onelog.UploadService" { services.append(name) }
            }
            guard identity.profile == .maxMessenger else { throw PatchError("Не MAX.") }
        } catch { errors.append(error.localizedDescription) }
        let names = archive.dex.sorted()
        do {
            guard !names.isEmpty, names.count <= 32,
                  names.reduce(UInt64(0), { $0 + (archive.entries[$1]?.size ?? 0) }) <= 256 * 1024 * 1024 else {
                throw PatchError("Превышен предел анализа DEX.")
            }
            for name in names {
                guard let entry = archive.entries[name], entry.size <= UInt64(GISMusicDEX.maxDexBytes) else {
                    throw PatchError("Превышен предел DEX: " + name)
                }
                let data = try APKInspector.readDEX(apk,name:name,maxBytes:GISMusicDEX.maxDexBytes,expectedSize:entry.size)
                guard UInt64(data.count) == entry.size else { throw PatchError("Размер DEX не совпал: " + name) }
                var perFile = Array(repeating: 0, count: families.count)
                _ = try GISMusicDEX.inspect(data, name: name, visitClass: { descriptor in
                    if let index = familyIndex(descriptor) { perFile[index] += 1 }
                })
                for i in counts.indices { counts[i] += perFile[i] }
                scanned += 1
            }
        } catch { errors.append(error.localizedDescription) }
        return .init(scannedDEX: scanned, expectedDEX: names.count,
            families: families.enumerated().map { .init(name: $0.element.0, classCount: counts[$0.offset]) },
            tracerInitializers: initializers.sorted(), tracerProviders: providers.sorted(),
            oneLogServices: services.sorted(), errors: errors)
    }
}
