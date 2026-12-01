import Foundation
import XCTest
@testable import PatchCore
final class UniversalDEXPayloadReviewTests:XCTestCase {
    let target = "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V"
    let method = "Lexample/Main;->a()V"

    func testSwitchWithAlignmentAndPreservedTargets() throws {
        for kind in ["packed-switch","sparse-switch"] {
            let rows = kind == "packed-switch" ? ".packed-switch 0x1\n:case\n.end packed-switch" :
                ".sparse-switch\n0x1 -> :case\n.end sparse-switch"
            let before = ".method public a()V\n.locals 1\ninvoke-static {v0}, "+target+"\n"+kind+" v0, :table\nreturn-void\n:case\nreturn-void\n:table\n"+rows+"\n.end method"
            let after = before.replacingOccurrences(of:"invoke-static {v0}, "+target,with:"nop # VKPatch: analytics disabled")
            let edit = try XCTUnwrap(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after))
            XCTAssertEqual(edit.tables?.first?.targets,[3])
            let original = MAXShortBody.Body(registers:2,incoming:1,
                ops:[.init(words:[0x71,1,0],reference:target),.init(words:[0x2b],payload:[5,1,3]),
                     .init(words:[0x0e]),.init(words:[0x0e]),.init(words:[0]),.init(words:[0x0100])],exceptionRegions:[])
            let expected = try XCTUnwrap(UniversalDEXLocalEditReview.project(original,edit:edit))
            XCTAssertEqual(expected.ops.count,5)
            XCTAssertEqual(expected.ops[1].payload,[4,1,3])
            XCTAssertEqual(expected.ops[0].words,[0])
            var bad = original.ops; bad[1].payload = [5,1,4]
            XCTAssertNil(UniversalDEXPayloadReview.align(.init(registers:2,incoming:1,ops:bad,exceptionRegions:[]),edit:edit))
        }
    }

    func testArrayBytesRemainInComparison() throws {
        let before = ".method public a()V\n.locals 1\ninvoke-static {v0}, "+target+"\nfill-array-data v0, :data\nreturn-void\n:data\n.array-data 1\n0x1t\n-0x2t\n.end array-data\n.end method"
        let after = before.replacingOccurrences(of:"invoke-static {v0}, "+target,with:"nop # VKPatch: analytics disabled")
        let edit = try XCTUnwrap(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after))
        let original = MAXShortBody.Body(registers:2,incoming:1,
            ops:[.init(words:[0x71,1,0],reference:target),.init(words:[0x26],payload:[3]),
                 .init(words:[0x0e]),.init(words:[0x0300,1,2,0,0xfe01])],exceptionRegions:[])
        let expected = try XCTUnwrap(UniversalDEXLocalEditReview.project(original,edit:edit))
        XCTAssertEqual(edit.tables?.first?.sourceWords,[0x0300,1,2,0,0xfe01])
        var wrongSource = original.ops; wrongSource[3].words[4] = 0xfe02
        XCTAssertNil(UniversalDEXLocalEditReview.project(.init(registers:2,incoming:1,ops:wrongSource,exceptionRegions:[]),edit:edit))
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before.replacingOccurrences(of:"0x1t",with:"0x100t"),
            after:after.replacingOccurrences(of:"0x1t",with:"0x100t")))
        let encoded = try JSONEncoder().encode(edit)
        XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains("sourceWords"))
        let decoded = try JSONDecoder().decode(UniversalDEXLocalEdit.self,from:encoded)
        XCTAssertNil(UniversalDEXLocalEditReview.project(original,edit:decoded))
        var changed = expected.ops; changed[3].words[4] = 0xfe02
        let rebuilt = MAXShortBody.Body(registers:2,incoming:1,ops:changed,exceptionRegions:[])
        XCTAssertNotEqual(UniversalDEXBodyReview.compact(expected),UniversalDEXBodyReview.compact(rebuilt))
        XCTAssertNil(UniversalDEXLocalEditReview.plan(method:method,before:before,after:after.replacingOccurrences(of:"0x1t",with:"0x3t")))
    }
}
