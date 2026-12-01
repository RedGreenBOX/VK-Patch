import XCTest
@testable import PatchCore

final class VKNewsfeedTests: XCTestCase {
    private let owner = VKNewsfeedProfile.owner
    private var ad: String { ListFilterProfile.rules[0].excluded[0] }
    private var recommendation: String { VKNewsfeedProfile.recommendationTypes[0] }

    private func getter(_ cls: String, _ signature: String, _ instruction: String, _ ret: String) -> String {
        [".class public final " + cls, ".super Ljava/lang/Object;", "",
         ".method public " + signature, "    .locals 1", "    " + instruction,
         "    " + ret, ".end method", ""].joined(separator: "\n")
    }

    private var input: String {
        getter(owner, "a()Ljava/util/List;", "iget-object v0, p0, " + owner + "->items:Ljava/util/List;", "return-object v0")
    }

    func testRecommendationOnlyAndUnresolvedTypes() {
        let (output, hits) = Engine.transformSmali(input, selected: [.vkRecommendations], file: "x", availableClasses: [recommendation, ad], structuralOnly: true)
        XCTAssertEqual(hits.map(\.patch), [.vkRecommendations])
        XCTAssertTrue(output.contains(recommendation))
        XCTAssertFalse(output.contains(ad))
        XCTAssertTrue(output.contains("ArrayList;->add"))
        XCTAssertTrue(output.contains("if-eqz v0, :vkpatch_null"))
        XCTAssertEqual(Engine.transformSmali(input, selected: [.vkRecommendations], file: "x", availableClasses: [ad], structuralOnly: true).0, input)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.vkRecommendations], file: "x", structuralOnly: true).0, input)
        XCTAssertEqual(Engine.transformSmali(output, selected: [.vkRecommendations], file: "x", availableClasses: [recommendation], structuralOnly: true).1, [])
    }

    func testCombinedFiltersAndStrictCompatibility() {
        let (output, hits) = Engine.transformSmali(input, selected: [.feed, .vkRecommendations], file: "x", availableClasses: [ad, recommendation], structuralOnly: true)
        XCTAssertEqual(Set(hits.map(\.patch)), [.feed, .vkRecommendations])
        XCTAssertEqual(Set(hits.map(\.target)).count, 2)
        XCTAssertTrue(output.contains(ad))
        XCTAssertTrue(output.contains(recommendation))
        XCTAssertEqual(output.components(separatedBy: "ArrayList;->add").count, 2)
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.feed, .vkRecommendations], hits: hits, candidates: []).allSatisfy(\.ready))
        let onlyAds = Engine.transformSmali(input, selected: [.feed], file: "x", availableClasses: [ad, recommendation], structuralOnly: true).0
        XCTAssertFalse(onlyAds.contains(recommendation))
    }

    func testOrdinaryPostsAndOtherListsAreNotRemoved() {
        let normal = ListFilterProfile.news + "NewsfeedNewsfeedItemDto$NewsfeedItemPostDto;"
        XCTAssertEqual(Engine.transformSmali(input, selected: [.vkRecommendations], file: "x", availableClasses: [normal], structuralOnly: true).0, input)
        let other = input.replacingOccurrences(of: "->items:", with: "->other:")
        XCTAssertEqual(Engine.transformSmali(other, selected: [.vkRecommendations], file: "x", availableClasses: [recommendation], structuralOnly: true).0, other)
    }

    func testSmartFeedLocalGetterAndScope() {
        let cls = "Lcom/vk/newsfeed/settings/FeedSettings;"
        let sig = "isSmartFeedEnabled()Z"
        let source = getter(cls, sig, "iget-boolean v0, p0, " + cls + "->smartFeedEnabled:Z", "return v0")
        let (output, hits) = Engine.transformSmali(source, selected: [.vkSmartFeed], file: "x", structuralOnly: true)
        XCTAssertEqual(hits.map(\.ruleID), [VKNewsfeedProfile.smartID])
        XCTAssertTrue(output.contains("const/4 v0, 0x0"))
        XCTAssertEqual(Engine.transformSmali(output, selected: [.vkSmartFeed], file: "x", structuralOnly: true).1, [])
        XCTAssertEqual(Engine.transformSmali(source, selected: [.vkRecommendations], file: "x", structuralOnly: true).0, source)
        let unrelated = source.replacingOccurrences(of: cls, with: "Lcom/vk/video/Settings;")
        XCTAssertEqual(Engine.transformSmali(unrelated, selected: [.vkSmartFeed], file: "x", structuralOnly: true).0, unrelated)
        let wrongField = source.replacingOccurrences(of: "->smartFeedEnabled:", with: "->other:")
        XCTAssertEqual(Engine.transformSmali(wrongField, selected: [.vkSmartFeed], file: "x", structuralOnly: true).0, wrongField)
        let nontrivial = source.replacingOccurrences(of: "    return v0", with: "    xor-int/lit8 v0, v0, 0x1\n    return v0")
        XCTAssertEqual(Engine.transformSmali(nontrivial, selected: [.vkSmartFeed], file: "x", structuralOnly: true).0, nontrivial)
    }

    func testChronologicalSelectorIsEnabled() {
        let cls = "Lcom/vk/newsfeed/settings/FeedSettings;"
        let input = getter(cls, "isChronologicalFeedEnabled()Z", "iget-boolean v0, p0, " + cls + "->chronologicalFeedEnabled:Z", "return v0")
        let (output, hits) = Engine.transformSmali(input, selected: [.vkSmartFeed], file: "x", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("const/4 v0, 0x1"))
        XCTAssertEqual(Engine.transformSmali(output, selected: [.vkSmartFeed], file: "x", structuralOnly: true).1, [])
    }

    func testNewsfeedAuditIsReadOnlyAndScoped() {
        let cls = "Lx/Obfuscated;"
        let source = getter(cls, "a()V", "const-string v0, \"newsfeed.get\"", "const-string/jumbo v0, \"smart_feed\"\n    return-void")
        let selected: Set<Patch> = [.vkSmartFeed, .vkRecommendations]
        let candidates = VKNewsfeedProfile.audit(source, selected: selected, file: "x")
        XCTAssertEqual(candidates.count, 2)
        XCTAssertTrue(candidates.allSatisfy { $0.ruleID == nil && $0.patch == .vkSmartFeed })
        XCTAssertEqual(Engine.transformSmali(source, selected: selected, file: "x", structuralOnly: true).0, source)
        let unrelated = source.replacingOccurrences(of: "newsfeed.get", with: "video.get")
        XCTAssertTrue(VKNewsfeedProfile.audit(unrelated, selected: selected, file: "x").isEmpty)
        let recommended = source.replacingOccurrences(of: "newsfeed.get", with: "newsfeed.getRecommended")
        XCTAssertEqual(VKNewsfeedProfile.audit(recommended, selected: [.vkRecommendations], file: "x").count, 1)
        XCTAssertTrue(VKNewsfeedProfile.audit(source, selected: [.feed], file: "x").isEmpty)
    }

    func testOptionsOnlyForVK() {
        XCTAssertTrue(ApplicationProfile.vk.patches.contains(.vkRecommendations))
        XCTAssertTrue(ApplicationProfile.vk.patches.contains(.vkSmartFeed))
        for profile in ApplicationProfile.allCases where profile != .vk {
            XCTAssertFalse(profile.patches.contains(.vkRecommendations))
            XCTAssertFalse(profile.patches.contains(.vkSmartFeed))
        }
    }
}
