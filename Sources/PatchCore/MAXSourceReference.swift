import Foundation

public struct MAXSourceReferenceAudit: Codable, Sendable {
    public let exactSourceSHA256: Bool
    public let expectedMethods: Int
    public let matchingMethods: Int
    public let methodMismatches: [String]
    public let expectedTracerEntries: Int
    public let matchingTracerEntries: Int
    public var lines: [String] {
        ["Эталон MAX 6936: SHA-256 исходника \(exactSourceSHA256 ? "совпадает" : "отличается"); объявления/размеры кода \(matchingMethods)/\(expectedMethods); Tracer \(matchingTracerEntries)/\(expectedTracerEntries).",
         "Это проверка структуры эталона, не доказательство применимости Smali или работы Android."] +
        methodMismatches.map { "Отличие от эталона: " + $0 }
    }
}

enum MAXSourceReference {
    static let sourceSHA = "14a42734c4c29478dca777014f6f13507b6fe42c5b6288edd45a9ef880e76f3e"
    // Independently measured from class_data_item/code_item in the supplied
    // original 26.42.0 (6936). Values are flags and instruction code units,
    // not byte hashes or proof of identical behavior.
    static let expected: [String: (flags: Int, units: Int)] = [
        "Lc2n;->d()V": (17,111),
        "Lcom/my/tracker/MyTracker;->flush()V": (9,21),
        "Lcom/my/tracker/MyTracker;->initTracker(Ljava/lang/String;Landroid/app/Application;)V": (9,177),
        "Lcom/my/tracker/MyTracker;->trackEvent(Ljava/lang/String;)V": (9,5),
        "Lcom/my/tracker/MyTracker;->trackEvent(Ljava/lang/String;Ljava/util/Map;)V": (9,29),
        "Lcom/my/tracker/MyTrackerConfig;->setAutotrackingPurchaseEnabled(Z)Lcom/my/tracker/MyTrackerConfig;": (1,5),
        "Lcom/my/tracker/MyTrackerConfig;->setLocationTrackingMode(I)Lcom/my/tracker/MyTrackerConfig;": (1,5),
        "Lcom/my/tracker/MyTrackerConfig;->setTrackingEnvironmentEnabled(Z)Lcom/my/tracker/MyTrackerConfig;": (1,5),
        "Lcom/my/tracker/MyTrackerConfig;->setTrackingLaunchEnabled(Z)Lcom/my/tracker/MyTrackerConfig;": (1,5),
        "Lcom/my/tracker/MyTrackerConfig;->setTrackingPreinstallEnabled(Z)Lcom/my/tracker/MyTrackerConfig;": (1,5),
        "Lcom/my/tracker/MyTrackerConfig;->setTrackingPreinstallThirdPartyEnabled(Z)Lcom/my/tracker/MyTrackerConfig;": (1,5),
        "Lnid;->a(Lpid;)V": (17,12),
        "Lone/me/android/DailyAnalyticsWorker;->e()Ltka;": (17,347),
        "Lru/ok/android/onelog/GlobalOneLogAppender;->a(Lpid;)V": (17,6),
        "Lru/ok/tracer/upload/SampleUploadWorker;->e()Ltka;": (17,149),
        "Lssk;-><init>()V": (65537,77),
        "Lzo4;->a(Lpid;)V": (17,8)
    ]
    static func assess(snapshot: MAXDEXVerification.Snapshot, entries: [MAXManifestVerification.Entry], sha: String) -> MAXSourceReferenceAudit {
        let mismatches = expected.keys.sorted().filter { key in
            guard let reference = expected[key], let method = snapshot.methods[key] else { return true }
            return method.flags != reference.flags || method.codeUnits != reference.units || method.returnVoidOnly
        }
        let rules = MAXManifestVerification.tracerRules
        let matching = rules.filter { rule in
            let nodes = entries.filter { $0.isTracer(rule) }
            return nodes.count == 1 && nodes.first?.value == rule.exactValue
        }.count
        return .init(exactSourceSHA256: sha == sourceSHA,
                     expectedMethods: expected.count, matchingMethods: expected.count - mismatches.count,
                     methodMismatches: mismatches, expectedTracerEntries: rules.count, matchingTracerEntries: matching)
    }
}

public struct MAXManifestVerificationResult: Codable, Sendable {
    public let preservedStartElements: Int
    public let removedTracerEntries: Int
    public let manifestPrivacyChecked: Bool
    public var lines: [String] {
        ["MAX манифест: сохранено \(preservedStartElements) прочих начальных XML-элементов; удалено \(removedTracerEntries) записей Tracer.",
         manifestPrivacyChecked ? "Политика приватности повторно проверена." : "Общая политика приватности не выбрана.",
         "Проверка бинарных XML-элементов не доказывает доступность сервисов или работу Android."]
    }
}

enum MAXManifestVerification {
    struct Entry: Equatable {
        let parents: [String]
        let tag: String
        let name: String?
        let value: String?
        let raw: Data
        func isTracer(_ rule: FeatureManifest.Rule) -> Bool {
            parents == ["manifest", "application"] && tag == rule.element && name == rule.component
        }
        var isPrivacyPermission: Bool {
            parents == ["manifest"] &&
                ["uses-permission", "uses-permission-sdk-23", "uses-permission-sdk-m"].contains(tag) &&
                name.map(ManifestPrivacy.removedPermissions.contains) == true
        }
        var isPrivacyMetadata: Bool {
            parents == ["manifest", "application"] && tag == "meta-data" &&
                name.map { ManifestPrivacy.values[$0] != nil } == true
        }
    }

    static let tracerRules = FeatureManifest.rules.filter { $0.patch == .maxTracer || $0.patch == .maxTracerStorage }
    private static let invalid = PatchError("MAX: итоговый манифест содержит непредусмотренное изменение. APK не опубликован.")
    static func capture(_ data: Data) throws -> [Entry] {
        var entries: [Entry] = [], stack: [String] = []
        let identity = try APKInspector.parse(data) { node in
            guard node.depth <= stack.count, node.offset >= 0, node.size > 0,
                  node.offset <= data.count, node.size <= data.count - node.offset,
                  entries.count < 100_000 else { throw invalid }
            if node.depth < stack.count { stack.removeLast(stack.count - node.depth) }
            entries.append(.init(parents: stack, tag: node.name, name: node.androidStrings["name"],
                                 value: node.androidStrings["value"], raw: data.subdata(in: node.offset..<(node.offset + node.size))))
            stack.append(node.name)
        }
        guard identity.package == "ru.oneme.app" else { throw invalid }
        return entries
    }

    /// The compiled-manifest editor preserves old string indices and all
    /// unrelated start elements. Compare their complete bytes, not just
    /// component names. Ignore only the explicitly selected leaf entries.
    static func compare(original: [Entry], rebuilt: [Entry], selected: Set<Patch>) throws -> MAXManifestVerificationResult {
        let rules = tracerRules.filter { selected.contains($0.patch) }
        let privacy = selected.contains(.manifestPrivacy)
        var removed = 0
        for rule in rules {
            let old = original.filter { $0.isTracer(rule) }
            guard old.count <= 1, old.allSatisfy({ $0.value == rule.exactValue }),
                  !rebuilt.contains(where: { $0.isTracer(rule) }) else { throw invalid }
            removed += old.count
        }
        if privacy && rebuilt.contains(where: \.isPrivacyPermission) { throw invalid }
        func targeted(_ entry: Entry) -> Bool {
            rules.contains(where: { entry.isTracer($0) }) ||
                (privacy && (entry.isPrivacyPermission || entry.isPrivacyMetadata))
        }
        let protected = original.filter { !targeted($0) }
        guard protected == rebuilt.filter({ !targeted($0) }) else { throw invalid }
        return .init(preservedStartElements: protected.count, removedTracerEntries: removed, manifestPrivacyChecked: privacy)
    }

    static func verify(original: Data, rebuilt: Data, selected: Set<Patch>) throws -> MAXManifestVerificationResult {
        let result = try compare(original: capture(original), rebuilt: capture(rebuilt), selected: selected)
        let manifestPatches = selected.intersection([.manifestPrivacy, .maxTracer, .maxTracerStorage])
        if !manifestPatches.isEmpty {
            guard try BinaryManifestPrivacy.plan(rebuilt, selected: manifestPatches).updated == nil else { throw invalid }
        }
        return result
    }
}
