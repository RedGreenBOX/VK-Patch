import XCTest
@testable import PatchCore

final class VKChronology62293Tests: XCTestCase {
    func testLegacyBothSortValues() {
        let owner = "Lxsna/cah0;"
        let input = [".class public " + owner, ".super Lxsna/aiu0;",
            ".method public constructor " + VKChronology62293.legacySignature,
            "    .locals 7",
            "    const-string v0, \"newsfeed.getFeed\"",
            "    invoke-direct {p0, v0}, Lxsna/aiu0;-><init>(Ljava/lang/String;)V",
            "    const-string v1, \"recent\"", "    const-string v2, \"top\"",
            "    move-object v1, v2",
            "    const-string p1, \"feed_type\"",
            "    invoke-virtual {p0, p1, v1}, Lxsna/aiu0;->S(Ljava/lang/String;Ljava/lang/String;)V",
            "    const-string p1, \"forced_feed_type\"",
            "    invoke-virtual {p0, p1, v1}, Lxsna/aiu0;->S(Ljava/lang/String;Ljava/lang/String;)V",
            "    return-void", ".end method", ""].joined(separator: "\n")
        let (output, hits) = Engine.transformSmali(input, selected: [.vkSmartFeed], file: "x", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("const-string/jumbo v2, \"recent\""))
        XCTAssertFalse(output.contains("\"top\""))
        XCTAssertEqual(Engine.transformSmali(output, selected: [.vkSmartFeed], file: "x", structuralOnly: true).1, [])
        let incompatible = input.replacingOccurrences(of: "forced_feed_type", with: "different")
        XCTAssertEqual(Engine.transformSmali(incompatible, selected: [.vkSmartFeed], file: "x", structuralOnly: true).0, incompatible)
    }

    func testGeneratedBothParametersAndNoDoubleApplication() {
        let owner = "Lxsna/ysh0;"
        let input = [".class public " + owner, ".super Ljava/lang/Object;",
            ".method public f" + VKChronology62293.generatedSignature("Feed"),
            "    .locals 6",
            "    const-string v3, \"newsfeed.getFeed\"",
            "    const-string p2, \"forced_feed_type\"",
            "    const/4 p4, 0x0",
            "    move-object/from16 p3, p14",
            "    invoke-static/range {p1 .. p6}, Lxsna/u350;->n(Lxsna/u350;Ljava/lang/String;Ljava/lang/String;III)V",
            "    const-string p2, \"feed_type\"",
            "    const/4 p4, 0x0",
            "    move-object/from16 p3, p15",
            "    invoke-static/range {p1 .. p6}, Lxsna/u350;->n(Lxsna/u350;Ljava/lang/String;Ljava/lang/String;III)V",
            "    return-object p1", ".end method", ""].joined(separator: "\n")
        let (output, hits) = Engine.transformSmali(input, selected: [.vkSmartFeed], file: "x", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(output.components(separatedBy: "const-string/jumbo p3, \"recent\"").count, 3)
        XCTAssertEqual(Engine.transformSmali(output, selected: [.vkSmartFeed], file: "x", structuralOnly: true).1, [])
    }

    func testStrict62293RequiresEverySite() {
        let hits = VKChronology62293.sites.map { Hit(patch: .vkSmartFeed, file: "x", target: $0, ruleID: VKChronology62293.id($0)) }
        XCTAssertEqual(hits.count, 5)
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.vkSmartFeed], hits: hits, candidates: [], profile: .vk, versionCode: "62293")[0].ready)
        XCTAssertFalse(CompatibilityCatalog.assess(selected: [.vkSmartFeed], hits: Array(hits.dropLast()), candidates: [], profile: .vk, versionCode: "62293")[0].ready)
    }
}
