import XCTest
@testable import PatchCore
final class UniversalDEXStructureTests:XCTestCase {
    let owner = "Lexample/Main;"
    func testCaptureFilterKeepsLocalAndUnchangedBodies() {
        let plan = UniversalDEXBodyPlan(changed:["a","b"],complete:true)
        XCTAssertEqual(UniversalDEXBodyReview.excludedFromCapture(plan,localKeys:["a"]),["b"])
        XCTAssertTrue(UniversalDEXBodyReview.excludedFromCapture(nil,localKeys:[]).isEmpty)
        XCTAssertTrue(UniversalDEXBodyReview.excludedFromCapture(.init(changed:["a","a"]),localKeys:[]).isEmpty)
        XCTAssertTrue(UniversalDEXBodyReview.excludedFromCapture(plan,localKeys:["c"]).isEmpty)
    }

    func testUnexpectedMethodCannotReplaceOriginal() throws {
        var original = UniversalDEXStructure.Snapshot()
        original.classes = [owner]
        original.shapes[owner] = .init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[])
        original.methods[owner+"->run()V"] = .init(flags:1,hasCode:true)
        var rebuilt = original
        rebuilt.methods.removeAll()
        rebuilt.methods[owner+"->unexpected()V"] = .init(flags:1,hasCode:true)
        XCTAssertThrowsError(try UniversalDEXStructure.verify(original:original,rebuilt:rebuilt,removedClasses:[],delta:.init()))
    }

    func testExactDeltaWithOverloads() throws {
        let before = ".class public Lexample/Main;\n.method private static event(I)V\n.end method\n.method private static event(J)V\n.end method"
        let after = ".class public Lexample/Main;\n.method private static event(J)V\n.end method\n.method private static vkpatch$privacy$1(Z)V\n.end method"
        let delta = try UniversalDEXStructure.delta(before:before,after:after)
        XCTAssertEqual(delta.removed,["Lexample/Main;->event(I)V"])
        XCTAssertEqual(delta.added,["Lexample/Main;->vkpatch$privacy$1(Z)V"])
    }
    func testPreserveDeclarationsAndFlags() throws {
        var original = UniversalDEXStructure.Snapshot()
        original.classes = [owner]
        original.shapes[owner] = .init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[])
        original.fields[owner+"->value:I"] = .init(flags:2,isStatic:false)
        original.methods[owner+"->run()V"] = .init(flags:1,hasCode:true)
        original.methods[owner+"->event(I)V"] = .init(flags:10,hasCode:true)
        var rebuilt = original
        rebuilt.methods.removeValue(forKey:owner+"->event(I)V")
        let helper = owner+"->vkpatch$privacy$1(Z)V"
        rebuilt.methods[helper] = .init(flags:10,hasCode:true)
        rebuilt.verifiedHelpers.insert(helper)
        let delta = UniversalDEXDeclarationDelta(added:[helper],removed:[owner+"->event(I)V"])
        XCTAssertEqual(try UniversalDEXStructure.verify(original:original,rebuilt:rebuilt,removedClasses:[],delta:delta).methods,2)
        rebuilt.verifiedHelpers.remove(helper)
        XCTAssertThrowsError(try UniversalDEXStructure.verify(original:original,rebuilt:rebuilt,removedClasses:[],delta:delta))
        rebuilt.verifiedHelpers.insert(helper)
        rebuilt.methods[owner+"->run()V"] = .init(flags:2,hasCode:true)
        XCTAssertThrowsError(try UniversalDEXStructure.verify(original:original,rebuilt:rebuilt,removedClasses:[],delta:delta))
        rebuilt = original
        rebuilt.fields.removeAll()
        XCTAssertThrowsError(try UniversalDEXStructure.verify(original:original,rebuilt:rebuilt,removedClasses:[],delta:.init()))
    }
}
