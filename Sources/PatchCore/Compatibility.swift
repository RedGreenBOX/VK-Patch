import Foundation

/// Structural compatibility, not evidence of runtime effectiveness.
public struct Compatibility: Codable, Sendable, Identifiable {
    public let patch: Patch
    public let expected: Int
    public let matched: Int
    public let missingRules: [String]
    public let ambiguousRules: [String]
    public let unexpectedRules: [String]
    public let candidateCount: Int
    public var id: Patch { patch }
    public var ready: Bool { expected > 0 && missingRules.isEmpty && ambiguousRules.isEmpty && unexpectedRules.isEmpty }
    public var status: String {
        if !ambiguousRules.isEmpty || !unexpectedRules.isEmpty { return "Неоднозначно" }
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
        Set(RuleCatalog.entries.filter { $0.patch == patch }.map(\.ruleID))
    }
    static func assess(selected: [Patch], hits: [Hit], candidates: [Hit], profile: ApplicationProfile? = nil) -> [Compatibility] {
        selected.map { patch in
            var expected = expected(patch)
            if profile == .video { expected.remove(VKFeatureRules.clipsTabID) }
            let groups = Dictionary(grouping: hits.filter { $0.patch == patch }.compactMap(\.ruleID), by: { $0 })
            let matched = expected.filter { groups[$0]?.count == 1 }
            return Compatibility(patch: patch, expected: expected.count, matched: matched.count,
                                 missingRules: expected.filter { groups[$0] == nil }.sorted(),
                                 ambiguousRules: expected.filter { (groups[$0]?.count ?? 0) > 1 }.sorted(),
                                 unexpectedRules: Set(groups.keys).subtracting(expected).sorted(),
                                 candidateCount: candidates.filter { $0.patch == patch }.count)
        }
    }
}
