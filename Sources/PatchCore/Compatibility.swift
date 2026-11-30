import Foundation

/// Structural compatibility, not evidence of runtime effectiveness.
public struct Compatibility: Codable, Sendable, Identifiable {
    public let patch: Patch
    public let expected: Int
    public let matched: Int
    public let missingRules: [String]
    public let ambiguousRules: [String]
    public let candidateCount: Int
    public var id: Patch { patch }
    public var ready: Bool { expected > 0 && missingRules.isEmpty && ambiguousRules.isEmpty }
    public var status: String {
        if !ambiguousRules.isEmpty { return "Неоднозначно" }
        if ready { return "Структурно совместимо" }
        if matched > 0 { return "Частичное совпадение" }
        return candidateCount > 0 ? "Только кандидаты" : "Не найдено"
    }
}
enum CompatibilityCatalog {
    static let sdkRules: Set<String> = [
        "Lcom/my/target/ads/MyTargetView;->load()V",
        "Lcom/my/target/ads/MyTargetView;->loadFromBid(Ljava/lang/String;)V"
    ]
    static func expected(_ patch: Patch) -> Set<String> {
        var result = Set<String>()
        for (owner, spec) in VK62209Profile.fields where spec.0 == patch {
            result.formUnion(spec.1.map { owner + "->" + $0 })
        }
        for rule in ListFilterProfile.rules where rule.patch == patch {
            result.insert(rule.owner + "->items")
        }
        if patch == .banners { result.formUnion(sdkRules) }
        result.formUnion(PrivacyProfile.rules.filter { $0.patch == patch }.map(\.id))
        if patch == .manifestPrivacy { result.formUnion(ManifestPrivacy.ruleIDs) }
        if patch == .localMusicLimit { result.insert(MusicLimitProfile.ruleID) }
        return result
    }
    static func assess(selected: [Patch], hits: [Hit], candidates: [Hit]) -> [Compatibility] {
        selected.map { patch in
            let expected = expected(patch)
            let groups = Dictionary(grouping: hits.filter { $0.patch == patch }.compactMap(\.ruleID), by: { $0 })
            let matched = expected.filter { groups[$0]?.count == 1 }
            return Compatibility(patch: patch, expected: expected.count, matched: matched.count,
                                 missingRules: expected.filter { groups[$0] == nil }.sorted(),
                                 ambiguousRules: expected.filter { (groups[$0]?.count ?? 0) > 1 }.sorted(),
                                 candidateCount: candidates.filter { $0.patch == patch }.count)
        }
    }
}
