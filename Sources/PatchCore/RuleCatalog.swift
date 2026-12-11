import Foundation

public struct CatalogEntry: Codable, Sendable, Equatable {
    public let patch: Patch
    public let ruleID: String
    public init(patch: Patch, ruleID: String) { self.patch = patch; self.ruleID = ruleID }
}

public enum RuleCatalog {
    /// Preserve raw declarations before converting to sets so collisions cannot
    /// disappear. No version or rule count is hard-coded in runtime validation.
    public static let entries: [CatalogEntry] = {
        var entries = PrivacyProfile.rules.map { CatalogEntry(patch: $0.patch, ruleID: $0.id) }
        for (owner, spec) in VK62209Profile.fields {
            entries += spec.1.map { CatalogEntry(patch: spec.0, ruleID: owner + "->" + $0) }
        }
        entries.append(CatalogEntry(patch: .vkClips, ruleID: VKFeatureRules.clipsTabID))
        entries.append(CatalogEntry(patch: .vkClips, ruleID: VKFeatureRules.clipsRecommendationID))
        entries.append(CatalogEntry(patch: .vkClips, ruleID: VKFeatureRules.channelClipsID))
        entries += FeatureManifest.rules.map { CatalogEntry(patch: $0.patch, ruleID: $0.id) }
        entries.append(CatalogEntry(patch: .videoIndependentInstall, ruleID: VKVideoIndependentInstall.ruleID))
        entries.append(CatalogEntry(patch: .videoDownload, ruleID: VKVideoDownload.ruleID))
        entries.append(CatalogEntry(patch: .videoDownload, ruleID: VKVideoDownload.payloadRuleID))
        entries += VKFeatureRules.marusiaLists.map { CatalogEntry(patch: .vkMarusia, ruleID: $0.id) }
        entries += VKFeatureRules.rules.map { CatalogEntry(patch: .vkPopups, ruleID: $0.id) }
        entries.append(CatalogEntry(patch: .vkRecommendations, ruleID: VKNewsfeedProfile.recommendationID))
        entries.append(CatalogEntry(patch: .vkSmartFeed, ruleID: VKNewsfeedProfile.smartID))
        entries += VKChronology62293.sites.map { CatalogEntry(patch: .vkSmartFeed, ruleID: VKChronology62293.id($0)) }
        for patch in [Patch.vkOldDesign, .vkNewDesign] {
            entries += VKDesignProfile.sites.map { CatalogEntry(patch: patch, ruleID: VKDesignProfile.id(patch, $0)) }
        }
        entries += ListFilterProfile.rules.map { CatalogEntry(patch: $0.patch, ruleID: $0.owner + "->items") }
        entries += CompatibilityCatalog.sdkRules.map { CatalogEntry(patch: .banners, ruleID: $0) }
        entries += PrivacyCallSites.policyIDs.map { CatalogEntry(patch: $0.key, ruleID: $0.value) }
        entries += ManifestPrivacy.ruleIDs.map { CatalogEntry(patch: .manifestPrivacy, ruleID: $0) }
        entries.append(CatalogEntry(patch: .localMusicLimit, ruleID: MusicLimitProfile.ruleID))
        return entries.sorted { ($0.patch.rawValue, $0.ruleID) < ($1.patch.rawValue, $1.ruleID) }
    }()

    public static func validate() throws { try validate(entries) }
    static func validate(_ entries: [CatalogEntry]) throws {
        let duplicates = Dictionary(grouping: entries, by: \.ruleID)
            .filter { $0.value.count != 1 }.keys.sorted()
        guard duplicates.isEmpty else {
            throw PatchError("Дублирующиеся правила: " + duplicates.joined(separator: ", "))
        }
        let covered = Set(entries.map(\.patch))
        guard covered == Set(Patch.allCases), entries.allSatisfy({ !$0.ruleID.isEmpty }) else {
            throw PatchError("Неполный каталог правил.")
        }
    }
}
