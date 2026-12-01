import XCTest
@testable import PatchCore

final class VKDesignTests: XCTestCase {
    func testModesAndConflict() {
        let cls = "Lcom/vk/home/HomeFragment2;"
        let input = [".class public " + cls, ".super Ljava/lang/Object;",
                     ".method public " + VKDesignProfile.signature, "    .locals 12",
                     "    sget-object v11, " + VKDesignProfile.flag,
                     "    invoke-virtual {v11}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
                     "    sget-object v0, " + VKDesignProfile.manager,
                     "    invoke-virtual {v0, v11}, " + VKDesignProfile.check,
                     "    move-result v11", "    return-object v0", ".end method", ""].joined(separator: "\n")
        for (patch, value) in [(Patch.vkOldDesign, "0x0"), (.vkNewDesign, "0x1")] {
            let (output, hits) = Engine.transformSmali(input, selected: [patch], file: "x", structuralOnly: true)
            XCTAssertTrue(output.contains("move-result v11\n    const/16 v11, " + value))
            XCTAssertEqual(hits.count, 1)
            XCTAssertEqual(Engine.transformSmali(output, selected: [patch], file: "x", structuralOnly: true).1, [])
        }
        XCTAssertEqual(Engine.transformSmali(input, selected: [.vkOldDesign, .vkNewDesign], file: "x", structuralOnly: true).0, input)
        XCTAssertFalse(ApplicationProfile.vk.allCompatibleSelection.contains(.vkOldDesign))
        XCTAssertFalse(ApplicationProfile.vk.allCompatibleSelection.contains(.vkNewDesign))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.vkOldDesign))
        let unrelated = input.replacingOccurrences(of: VKDesignProfile.flag, with: "Lfoo;->OTHER:Lfoo;")
        XCTAssertEqual(Engine.transformSmali(unrelated, selected: [.vkOldDesign], file: "x", structuralOnly: true).0, unrelated)
    }
    func testAliasesRetainCatalogIdentity() {
        for (alternative, original) in VK62293Aliases.canonical {
            XCTAssertEqual(PrivacyProfile.resolve(alternative)?.id, original)
            XCTAssertNotNil(PrivacyProfile.byID[original])
        }
    }
}
