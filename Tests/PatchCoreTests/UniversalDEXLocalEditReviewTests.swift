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
    func testBranchAndExceptionPreservation() throws {
        let before = """
        .method public a()V
            .locals 1
            :try_start
            if-eqz v0, :done
            invoke-static {v0}, \(target)
            goto :try_start
            :done
            :try_end
            return-void
            .catch Ljava/lang/Exception; {:try_start .. :try_end} :handler
            :handler
            move-exception v0
            return-void
        .end method
        """
        let after = before.replacingOccurrences(of:"invoke-static {v0}, "+target,with:"nop # VKPatch: analytics disabled")
        let edit = try XCTUnwrap(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after))
        XCTAssertEqual(edit.instructionCount,6)
        XCTAssertEqual(edit.branches?.map(\.to),[3,0])
        XCTAssertEqual(edit.regions?.first?.handlers.first?.target,4)
        let region = MAXExceptionDEX.Region(start:0,end:3,handlers:[.init(type:"Ljava/lang/Exception;",target:4)])
        let body = MAXShortBody.Body(registers:2,incoming:1,
            ops:[.init(words:[0x38],branch:3),.init(words:[0x71,1,0],reference:target),
                 .init(words:[0x28],branch:0),.init(words:[0x0e]),.init(words:[0x0d]),.init(words:[0x0e])],
            exceptionRegions:[region])
        let expected = try XCTUnwrap(UniversalDEXLocalEditReview.project(body,edit:edit))
        XCTAssertEqual(expected.exceptionRegions,[region])
        XCTAssertEqual(expected.ops[0],body.ops[0])
        XCTAssertEqual(expected.ops[2],body.ops[2])
        var altered = body.ops
        altered[2].branch = 3
        XCTAssertNil(UniversalDEXLocalEditReview.project(.init(registers:2,incoming:1,ops:altered,exceptionRegions:[region]),edit:edit))
        XCTAssertNil(UniversalDEXLocalEditReview.project(.init(registers:2,incoming:1,ops:body.ops,exceptionRegions:[]),edit:edit))
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after.replacingOccurrences(of:"goto :try_start",with:"goto :done")))
    }

    func testRejectOtherEdits() {
        let before = ".method public a()V\n.locals 1\ninvoke-static {v0}, "+target+"\nreturn-void\n.end method"
        let after = before.replacingOccurrences(of:"invoke-static {v0}, "+target,with:"nop # VKPatch: analytics disabled")
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after.replacingOccurrences(of:".locals 1",with:".locals 2")))
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before+"\n:label",after:after+"\n:label"))
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before,after:before))
    }
}
