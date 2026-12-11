import Foundation

/// Evidence for exact catalog identities, not an authorization to modify.
public struct BinaryDEXRegisterFlowSummary: Codable, Sendable {
    public let reachableInstructions: Int
    public let constantReads: Int
    public let maybeUndefinedReads: Int
    public let iterations: Int
}
public struct BinaryRuleAudit: Codable, Sendable {
    public struct Site: Codable, Sendable {
        public let ruleID: String
        public let actualID: String
        public let dex: String
        public let flags: Int
        public let codeWords: Int
        public var instructions: Int? = nil
        public var invokes: Int? = nil
        public var state: String = "declaration"
        public var registerFlow: BinaryDEXRegisterFlowSummary? = nil
        public var inPlaceEligible: Bool? = nil
    }
    public let expected: [String]
    public var sites: [Site] = []
    public var partitions = 0
    public var expectedPartitions: Int
    public var error: String? = nil
    public var sourceHashes: [String:String]? = nil
    public var complete: Bool { error == nil && expectedPartitions > 0 && partitions == expectedPartitions }
    public var missing: [String] {
        complete ? Array(Set(expected).subtracting(sites.map(\.ruleID))).sorted() : []
    }
    /// Only complete, explicitly classified sites may substitute for Smali.
    var directHits: [Hit]? {
        guard complete, sites.allSatisfy({ $0.state == "confirmed" || $0.state == "alreadyStub" }),
              Set(sites.map(\.ruleID)).count == sites.count else { return nil }
        var hits:[Hit] = []
        for site in sites where site.state == "confirmed" {
            guard let rule = PrivacyProfile.byID[site.ruleID],
                  PrivacyProfile.resolve(site.actualID)?.id == rule.id else { return nil }
            hits.append(.init(patch:rule.patch,file:site.dex,target:site.actualID,ruleID:rule.id))
        }
        return hits
    }
    struct WritePartition: Codable {
        let sha256: String
        let methods: [String]
    }

    /// The plan contains all partitions, even those with no edits. A host
    /// must validate every source digest before accepting the staged project.
    func writePlan(applied: Set<Patch>) -> [String:WritePartition]? {
        // Manifest edits are planned independently from DEX methods.
        let applied = applied.subtracting([.manifestPrivacy])
        guard !applied.isEmpty, let hits = directHits,
              let sourceHashes, sourceHashes.count == expectedPartitions else { return nil }
        let targets = hits.filter { applied.contains($0.patch) }
        guard !targets.isEmpty, Set(targets.map(\.patch)) == applied, targets.count <= 4096 else { return nil }
        let byID = Dictionary(uniqueKeysWithValues:sites.map { ($0.actualID,$0) })
        guard targets.allSatisfy({ hit in
            byID[hit.target]?.inPlaceEligible == true && sourceHashes[hit.file] != nil
        }) else { return nil }
        let grouped = Dictionary(grouping:targets,by:\.file)
        return sourceHashes.mapValues { WritePartition(sha256:$0,methods:[]) }.merging(
            Dictionary(uniqueKeysWithValues:grouped.map { (name,hits) in
                (name,WritePartition(sha256:sourceHashes[name]!,methods:hits.map(\.target).sorted()))
            }), uniquingKeysWith: { _,updated in updated })
    }

    public var lines: [String] {
        var result = ["DEX · точные правила: \(expected.count), объявлений \(sites.count), разделов \(partitions)/\(expectedPartitions)."]
        if complete { result.append("  Отсутствуют объявления: \(missing.count).") }
        else { result.append("  Покрытие неполное: " + (error ?? "не все DEX прочитаны")) }
        let decoded = sites.filter { $0.instructions != nil }.count
        let confirmed = sites.filter { $0.state == "confirmed" }.count
        let stub = sites.filter { $0.state == "alreadyStub" }.count
        result.append("  Декодировано тел: \(decoded)/\(sites.count); бинарные условия: \(confirmed), уже пустых: \(stub), остальные требуют Smali. Модификация проверяется отдельно.")
        let flow = sites.compactMap(\.registerFlow)
        if !flow.isEmpty {
            result.append("  Регистры: ограниченный анализ \(flow.count)/\(sites.count) тел; чтений известных констант \(flow.reduce(0) { $0 + $1.constantReads }), возможно неопределённых \(flow.reduce(0) { $0 + $1.maybeUndefinedReads }). Диагностика, не ART-верификация.")
        }
        return result
    }
}

enum BinaryRuleScanner {
    /// Only the reviewed, owner-local catalog subset participates. Do not
    /// infer exclusions from raw strings, GPU results or unresolved references.
    static func identities(selected: Set<Patch>, owners: Set<String>) -> [String:String]? {
        let rules = RuleCatalog.entries.filter { selected.contains($0.patch) }
        var result: [String:String] = [:]
        for rule in rules where !ManifestPrivacy.ruleIDs.contains(rule.ruleID) {
            guard let exact = PrivacyProfile.byID[rule.ruleID], exact.patch == rule.patch,
                  owners.contains(exact.owner), result.updateValue(rule.ruleID, forKey: rule.ruleID) == nil else { return nil }
        }
        guard !result.isEmpty else { return nil }
        for (alias, canonical) in PrivacyProfile.aliases where result[canonical] != nil {
            guard let split = alias.range(of: "->"), owners.contains(String(alias[..<split.lowerBound])),
                  result.updateValue(canonical, forKey: alias) == nil else { return nil }
        }
        return result
    }

    static func scan(apk: URL, archive: APKArchive, identities: [String:String],
                     prepareWrite: Bool = false,
                     cancellation: @escaping () throws -> Void,
                     progress: (Int,Int) -> Void) throws -> BinaryRuleAudit {
        let names = archive.dex.sorted()
        var audit = BinaryRuleAudit(expected: Set(identities.values).sorted(), expectedPartitions: names.count)
        guard !names.isEmpty, names.count <= 64,
              !archive.entries.keys.contains(where: { $0.hasSuffix(".dex") && !APKArchive.isDex($0) }) else {
            audit.error = "Число или расположение DEX вне проверенного формата"; return audit
        }
        let owners = Set(identities.keys.compactMap { key in
            key.range(of: "->").map { String(key[..<$0.lowerBound]) }
        })
        if prepareWrite { audit.sourceHashes = [:] }
        var seenClasses = Set<String>(), seenSites = Set<String>()
        var classCount = 0
        var bytes: UInt64 = 512 * 1024 * 1024
        var words = 8_000_000
        var flowWords = 1_000_000
        var classificationWords = 8_000_000
        let source = APKEntryStream.Reader(apk, names: names)
        for name in names {
            try cancellation()
            do {
                guard let size = archive.entries[name]?.size, size <= UInt64(GISMusicDEX.maxDexBytes),
                      size <= bytes else { throw PatchError("Превышен бюджет DEX") }
                bytes -= size
                let data = try APKInspector.readDEX(source, name: name, maxBytes: GISMusicDEX.maxDexBytes, expectedSize: size)
                var duplicate = false
                var indices: [String:Int] = [:]
                var visited = 0
                let info = try GISMusicDEX.inspect(data, name: name, visitClass: { owner in
                    if owners.contains(owner), !seenClasses.insert(owner).inserted { duplicate = true }
                }, visitMethod: { key, method in
                    visited += 1
                    if visited % 256 == 0 { try cancellation() }
                    guard let rule = identities[key] else { return }
                    guard seenSites.insert(key).inserted, audit.sites.count < 8192 else {
                        throw PatchError("Дублирование или лимит целевых методов DEX")
                    }
                    indices[key] = audit.sites.count
                    var site = BinaryRuleAudit.Site(ruleID: rule, actualID: key, dex: name, flags: method.flags, codeWords: method.codeUnits)
                    if method.codeUnits == 0 || method.flags & 0x20520 != 0 { site.state = "unsupportedFlagsOrNoCode" }
                    else if method.returnVoidOnly { site.state = "returnVoidOnly" }
                    audit.sites.append(site)
                }, memberOwnerFilter: { owners.contains($0) }, visitDependencyCode: { key, code, methodCount, fieldCount, _, _ in
                    guard let i = indices[key], let code, code.count <= words else { return }
                    words -= code.count
                    guard let body = UniversalSDKInvokeReview.decode(code, methodCount: methodCount, fieldCount: fieldCount, countOpcodes: true) else { return }
                    audit.sites[i].instructions = body.instructionCount
                    audit.sites[i].invokes = body.calls.count + body.dynamic
                }, dependencyCodeFilter: { identities[$0] != nil }, visitRuleCode: { key,header,code,resolve,field,exceptions in
                    try cancellation()
                    guard let i = indices[key], code.count <= classificationWords else { return }
                    classificationWords -= code.count
                    let state = try BinaryRuleBody.classify(actualID:key,header:header,words:code,field:field,exceptions:exceptions,resolve:resolve)
                    audit.sites[i].state = state.rawValue
                    if prepareWrite {
                        audit.sites[i].inPlaceEligible = state == .confirmed && header.tries == 0 &&
                            header.debugInfo == 0 && code.count <= 256
                    }
                    if code.count <= BinaryDEXRegisterFlow.maxUnits, code.count <= flowWords {
                        flowWords -= code.count
                        if let flow = BinaryDEXRegisterFlow.inspect(code,header:header,resolve:resolve,field:field) {
                            audit.sites[i].registerFlow = .init(reachableInstructions:flow.reachableInstructions,
                                constantReads:flow.constantReads,maybeUndefinedReads:flow.maybeUndefinedReads,iterations:flow.iterations)
                        }
                    }
                })
                guard !duplicate else { throw PatchError("Повторное объявление целевого класса") }
                classCount += info.classCount
                if prepareWrite {
                    var hash = FileSHA256()
                    hash.update(data)
                    audit.sourceHashes?[name] = hash.finish()
                }
                audit.partitions += 1
                progress(audit.partitions,names.count)
            } catch {
                try cancellation()
                audit.error = error.localizedDescription
                break
            }
        }
        if classCount == 0 && audit.error == nil { audit.error = "В DEX отсутствуют классы" }
        return audit
    }
}
