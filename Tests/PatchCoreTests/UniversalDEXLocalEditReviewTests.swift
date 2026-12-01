import XCTest
@testable import PatchCore
final class UniversalDEXLocalEditReviewTests:XCTestCase {
    let target = "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V"
    let method = "Lexample/Main;->a()V"
    func testExactLocalPlanAndProjection() throws {
        let before = ".method public a()V\n.locals 1\nconst/4 v0, 0x0\ninvoke-static {v0}, "+target+"\nreturn-void\n.end method"
        let after = before.replacingOccurrences(of:"invoke-static {v0}, "+target,with:"nop # VKPatch: analytics disabled")
        let edit = try XCTUnwrap(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after))
        XCTAssertEqual(edit.instructionCount,3)
        XCTAssertEqual(edit.sites.first?.ordinal,1)
        let original = MAXShortBody.Body(registers:2,incoming:1,
            ops:[.init(words:[0x14,0,0,0]),.init(words:[0x71,1,0],reference:target),.init(words:[0x0e])],exceptionRegions:[])
        let expected = try XCTUnwrap(UniversalDEXLocalEditReview.project(original,edit:edit))
        XCTAssertEqual(expected.ops[1].words,[0])
        XCTAssertEqual(expected.ops[0],original.ops[0])
        XCTAssertEqual(expected.ops[2],original.ops[2])
        var a = UniversalDEXBodyReview.Inventory(), b = UniversalDEXBodyReview.Inventory()
        a.add(method,expected); b.add(method,expected)
        let plan = UniversalDEXBodyPlan(changed:[method],complete:true,localEdits:[edit])
        XCTAssertEqual(UniversalDEXLocalEditReview.compare(original:a,rebuilt:b,commonCode:[method],plan:plan).matched,1)
        var altered = UniversalDEXBodyReview.Inventory()
        altered.add(method,.init(registers:2,incoming:1,
            ops:[.init(words:[0x14,0,1,0]),expected.ops[1],expected.ops[2]],exceptionRegions:[]))
        XCTAssertEqual(UniversalDEXLocalEditReview.compare(original:a,rebuilt:altered,commonCode:[method],plan:plan).different,1)
    }
    func testRejectOtherEdits() {
        let before = ".method public a()V\n.locals 1\ninvoke-static {v0}, "+target+"\nreturn-void\n.end method"
        let after = before.replacingOccurrences(of:"invoke-static {v0}, "+target,with:"nop # VKPatch: analytics disabled")
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after.replacingOccurrences(of:".locals 1",with:".locals 2")))
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before+"\n:label",after:after+"\n:label"))
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before,after:before))
    }
}
