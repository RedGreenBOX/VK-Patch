import Foundation

public struct MAXMethodAudit: Codable, Sendable {
    public struct Method: Codable, Sendable {
        public let signature: String
        public let flags: Int
        public let codeUnits: Int
        public let returnVoidOnly: Bool
    }
    public let package: String
    public let versionCode: String?
    public let methods: [Method]
    public let expectedTargets: Int
    public let presentTargets: Int
    public let exactStubTargets: Int
    public let missingTargets: [String]
    public let sourceReference: MAXSourceReferenceAudit?
    public var lines: [String] {
        ["MAX DEX: \(presentTargets)/\(expectedTargets) целевых объявлений, \(exactStubTargets) уже имеют тело return-void.",
         "Проверено объявлений выбранных классов: \(methods.count). Размер кода не доказывает семантическую эквивалентность."] +
        missingTargets.map { "Не найдено объявление: " + $0 } + (sourceReference?.lines ?? [])
    }

    /// Does not need Apktool, only reads the input archive.
    public static func inspect(_ input: URL) throws -> MAXMethodAudit {
        let identity = try APKInspector.identify(input)
        guard identity.profile == .maxMessenger, !identity.isSplit, input.pathExtension.lowercased() == "apk" else {
            throw PatchError("MAX: нужен самостоятельный APK.")
        }
        let snapshot = try MAXDEXVerification.snapshot(apk: input,
            archive: APKArchive.read(input, requireCaseInsensitivePaths: false))
        let reference: MAXSourceReferenceAudit?
        if identity.versionCode == "6936" {
            reference = MAXSourceReference.assess(snapshot: snapshot,
                entries: try MAXManifestVerification.capture(APKInspector.readManifest(input)),
                sha: try GISNativePlan.digestFile(input))
        } else { reference = nil }
        return MAXDEXVerification.audit(snapshot, identity: identity, reference: reference)
    }
}

public struct MAXDEXVerificationResult: Codable, Sendable {
    public let preservedDeclarations: Int
    public let expectedVoidStubs: Int
    public let verifiedVoidStubs: Int
    public let selectedMethodTargets: Int
    public let verifiedPartialSetters: Int?
    public let verifiedPartialBodies: Int?
    public let limitation: String
    public var preservedClasses: Int? = nil
    public var preservedFields: Int? = nil
    public var shortBodies: MAXShortBodyAudit? = nil
    public var lines: [String] {
        ["MAX DEX: сохранено \(preservedDeclarations) объявлений; заглушки \(verifiedVoidStubs)/\(expectedVoidStubs); целевые методы \(selectedMethodTargets).",
         "Проверено точных изменений сеттеров: \(verifiedPartialSetters.map(String.init) ?? "не проверено"); других тел: \(verifiedPartialBodies.map(String.init) ?? "не проверено").", limitation] +
        (preservedClasses.map { ["MAX: сохранено классов \($0), полей \(preservedFields ?? 0), методов \(preservedDeclarations)."] } ?? []) +
        (shortBodies?.lines ?? [])
    }
}

enum MAXDEXVerification {
    typealias Method = GISMusicCompaction.Method
    struct Snapshot {
        var classes = Set<String>()
        var methods: [String: Method] = [:]
        var setters: [String: MAXSetterDEX.State] = [:]
        var partialBodies: [String: MAXPartialDEX.Body] = [:]
        var fullInventory = false
        var fields: [String: GISMusicMembers.Field] = [:]
        var shapes: [String: GISMusicMembers.Shape] = [:]
        var shortBodies = MAXShortBody.Inventory()
    }
    private static let invalid = PatchError("MAX: проверка объявлений или тел методов итогового DEX не пройдена. APK не опубликован.")
    // Only the precise MAX rules and three shared tracker event entries.
    static let eventIDs = MAX6936Profile.eventIDs
    static let rules = MAX6936Profile.rules
    static let targetIDs = eventIDs.union(rules.map(\.id))
    static let stubIDs = eventIDs.union(rules.compactMap { rule in
        if case .guardedNoReport = rule.action { return rule.id }
        return nil
    })
    static let protectedOwners: Set<String> = [
        "Lru/ok/tracer/TracerInitializer;",
        "Lru/ok/tracer/utils/LoggerInitializer;",
        "Lru/ok/tracer/startup/InitializationProvider;",
        "Lru/ok/tracer/crash/report/CrashReportInitializer;",
        "Lru/ok/tracer/performance/metrics/PerformanceMetricsInitializer;",
        "Lru/ok/tracer/heap/dumps/HeapDumpInitializer;",
        "Lru/ok/tracer/disk/usage/DiskUsageInitializer;",
        "Lru/ok/tracer/profiler/sampling/SamplingProfilerInitializer;",
        "Lru/ok/tracer/upload/SampleUploadWorker;",
        "Lru/ok/android/onelog/UploadService;"
    ]
    static let owners = protectedOwners.union(rules.map(\.owner))
        .union(["Lcom/my/tracker/MyTracker;"])
    static func selectedTargets(_ patches: Set<Patch>) -> Set<String> {
        var result = Set(rules.filter { patches.contains($0.patch) }.map(\.id))
        if patches.contains(.videoMyTracker) { result.formUnion(eventIDs) }
        return result
    }

    static func snapshot(apk: URL, archive: APKArchive, fullInventory: Bool = false) throws -> Snapshot {
        let names = archive.dex.sorted()
        guard !names.isEmpty, names.count <= 32,
              names.reduce(UInt64(0), { $0 + (archive.entries[$1]?.size ?? 0) }) <= 256 * 1024 * 1024 else { throw invalid }
        var result = Snapshot(fullInventory: fullInventory)
        // Bound both count and retained descriptor bytes across all DEX files.
        var descriptorBytes = 0
        func account(_ key: String) throws {
            descriptorBytes += key.utf8.count
            guard descriptorBytes <= 128 * 1024 * 1024 else { throw invalid }
        }
        let source = APKEntryStream.Reader(apk, names: names)
        for name in names {
            guard let entry = archive.entries[name], entry.size <= UInt64(GISMusicDEX.maxDexBytes) else { throw invalid }
            let data = try APKInspector.readDEX(source, name: name, maxBytes: GISMusicDEX.maxDexBytes, expectedSize: entry.size)
            guard UInt64(data.count) == entry.size else { throw invalid }
            var classError = false
            _ = try GISMusicDEX.inspect(data, name: name, visitClass: { owner in
                if fullInventory || owners.contains(owner) {
                    guard !classError, result.classes.count < 100_000,
                          result.classes.insert(owner).inserted else { classError = true; return }
                    if owner.utf8.count > 128 * 1024 * 1024 - descriptorBytes { classError = true }
                    else { descriptorBytes += owner.utf8.count }
                }
            }, visitMethod: { key, method in
                guard result.methods[key] == nil, result.methods.count < (fullInventory ? 500_000 : 4096) else { throw invalid }
                try account(key)
                result.methods[key] = method
            }, visitField: fullInventory ? { key, field in
                guard result.fields[key] == nil, result.fields.count < 500_000 else { throw invalid }
                try account(key)
                result.fields[key] = field
            } : nil, visitShape: fullInventory ? { key, shape in
                guard result.shapes[key] == nil, result.shapes.count < 100_000 else { throw invalid }
                try account(key)
                if let superclass = shape.superclass { try account(superclass) }
                for name in shape.interfaces { try account(name) }
                result.shapes[key] = shape
            } : nil, visitMAXSetter: { key, state in
                guard result.setters[key] == nil else { throw invalid }
                result.setters[key] = state
            }, visitMAXPartial: { key, body in
                guard result.partialBodies[key] == nil else { throw invalid }
                result.partialBodies[key] = body
            }, visitMAXShortBody: fullInventory ? { key, body in
                try result.shortBodies.add(key, body)
            } : nil, visitAllShapes: fullInventory, memberOwnerFilter: { fullInventory || owners.contains($0) })
            guard !classError else { throw invalid }
        }
        if fullInventory {
            guard !result.classes.isEmpty, Set(result.shapes.keys) == result.classes else { throw invalid }
        }
        return result
    }

    static func audit(_ snapshot: Snapshot, identity: APKIdentity, reference: MAXSourceReferenceAudit? = nil) -> MAXMethodAudit {
        let present = targetIDs.intersection(snapshot.methods.keys)
        let stubs = stubIDs.filter { snapshot.methods[$0]?.returnVoidOnly == true }
        return .init(package: identity.package, versionCode: identity.versionCode,
            methods: snapshot.methods.keys.sorted().compactMap { key in
                snapshot.methods[key].map { .init(signature: key, flags: $0.flags,
                    codeUnits: $0.codeUnits, returnVoidOnly: $0.returnVoidOnly) }
            }, expectedTargets: targetIDs.count, presentTargets: present.count,
            exactStubTargets: stubs.count, missingTargets: targetIDs.subtracting(present).sorted(), sourceReference: reference)
    }

    static func verify(original: Snapshot, rebuilt: Snapshot, selected: Set<Patch>) throws -> MAXDEXVerificationResult {
        let targets = selectedTargets(selected)
        let expected = targets.intersection(stubIDs)
        guard original.fullInventory == rebuilt.fullInventory else { throw invalid }
        if original.fullInventory {
            guard Set(original.shapes.keys) == original.classes,
                  Set(rebuilt.shapes.keys) == rebuilt.classes,
                  original.shapes == rebuilt.shapes,
                  original.fields == rebuilt.fields else {
                throw PatchError("MAX: изменился состав полей, флаги классов, наследование или интерфейсы. APK не опубликован.")
            }
        }
        guard !original.methods.isEmpty,
              original.classes == rebuilt.classes,
              Set(original.methods.keys) == Set(rebuilt.methods.keys),
              targets.isSubset(of: Set(original.methods.keys)) else { throw invalid }
        for (key, before) in original.methods {
            guard let after = rebuilt.methods[key], before.flags == after.flags,
                  (before.codeUnits == 0) == (after.codeUnits == 0) else { throw invalid }
            if expected.contains(key) {
                guard after.returnVoidOnly, after.codeUnits == 1 else { throw invalid }
            } else {
                // Instruction widths/indices may legitimately change during
                // assembly. Do not compare lengths as if they were hashes.
                guard before.returnVoidOnly == after.returnVoidOnly else { throw invalid }
            }
        }
        let partial = try MAXSetterDEX.verify(original: original.setters, rebuilt: rebuilt.setters, selected: targets)
        let knownPartial = Set(original.methods.keys).intersection(MAXPartialDEX.specs.keys)
        guard knownPartial.isSubset(of: Set(original.partialBodies.keys)),
              knownPartial.isSubset(of: Set(rebuilt.partialBodies.keys)) else { throw invalid }
        let bodies = try MAXPartialDEX.verify(original:original.partialBodies,rebuilt:rebuilt.partialBodies,selected:targets)
        let shortAudit: MAXShortBodyAudit? = original.fullInventory ? MAXShortBody.compare(
            original: original.shortBodies, rebuilt: rebuilt.shortBodies,
            originalCodeMethods: original.methods.reduce(0) { count, entry in
                count + (entry.value.codeUnits > 0 && !targetIDs.contains(entry.key) ? 1 : 0)
            }) : nil
        return .init(preservedDeclarations: original.methods.count, expectedVoidStubs: expected.count,
            verifiedVoidStubs: expected.count, selectedMethodTargets: targets.count, verifiedPartialSetters: partial, verifiedPartialBodies: bodies,
            limitation: "Проверены объявления, выбранные заглушки, сеттеры и четыре частичных тела. Для четырёх частичных тел сравнены также защищённые диапазоны и обработчики исключений. Часть нецелевых тел сопоставляется диагностически. Не проверены остальные инструкции, значения полей, аннотации, JNI, семантика и работа Android.",
            preservedClasses: original.fullInventory ? original.classes.count : nil,
            preservedFields: original.fullInventory ? original.fields.count : nil, shortBodies: shortAudit)
    }
}
