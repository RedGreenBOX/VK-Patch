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
    private static let rulesByPatch = Dictionary(grouping: RuleCatalog.entries, by: \.patch)
        .mapValues { Set($0.map(\.ruleID)) }

    static func expected(_ patch: Patch) -> Set<String> { rulesByPatch[patch] ?? [] }

    /// Coordinated feed and design rules must never be applied partially,
    /// even when the caller explicitly requests legacy heuristic mode.
    static func requiresStrictModification(_ selected: Set<Patch>) -> Bool {
        !selected.isDisjoint(with: [.vkSmartFeed, .vkOldDesign, .vkNewDesign, .videoDownload])
    }
    static func assess(selected: [Patch], hits: [Hit], candidates: [Hit], profile: ApplicationProfile? = nil, versionCode: String? = nil) -> [Compatibility] {
        let rules = Dictionary(grouping: hits, by: \.patch)
        let leads = Dictionary(grouping: candidates, by: \.patch)
        return selected.map { patch in
            let groups = Dictionary(grouping: (rules[patch] ?? []).compactMap(\.ruleID), by: { $0 })
            var expected = expected(patch)
            if patch == .vkSmartFeed {
                let exact = Set(VKChronology62293.sites.map(VKChronology62293.id))
                let usesCoordinatedFeed = versionCode.flatMap(Int.init).map { $0 >= 62293 } ?? false
                expected = usesCoordinatedFeed || !Set(groups.keys).isDisjoint(with: exact) ? exact : [VKNewsfeedProfile.smartID]
            }
            if profile == .video { expected.remove(VKFeatureRules.clipsTabID) }
            if profile == .video, versionCode != VKVideo58126Profile.versionCode {
                let additional = Set(VKVideo58126Profile.additionalAdRules.filter { $0.patch == patch }.map(\.id))
                if additional.isDisjoint(with: groups.keys) { expected.subtract(additional) }
            }
            if profile == .maxMessenger && patch == .videoMyTracker { expected = MAX6936Profile.eventIDs }
            if let policy = PrivacyCallSites.policyIDs[patch] {
                let sites = groups.keys.filter { $0.hasPrefix(policy + ":") }
                if !sites.isEmpty { expected = Set(sites) }
            }
            let refused = Dictionary(grouping: (leads[patch] ?? []).compactMap(\.rejectedRuleID), by: { $0 })
            let ambiguous = expected.filter { id in
                (groups[id]?.count ?? 0) + (refused[id]?.count ?? 0) > 1
            }
            let matched = expected.filter { groups[$0]?.count == 1 && !ambiguous.contains($0) }
            return Compatibility(patch: patch, expected: expected.count, matched: matched.count,
                                 missingRules: expected.filter { groups[$0] == nil }.sorted(),
                                 ambiguousRules: ambiguous.sorted(),
                                 unexpectedRules: Set(groups.keys).subtracting(expected).sorted(),
                                 candidateCount: leads[patch]?.count ?? 0)
        }
    }
}
