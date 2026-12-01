import XCTest
@testable import PatchCore
final class UniversalSDKInvokeReconciliationTests:XCTestCase {
    let source = """
    .class public Lexample/Main;
    .super Ljava/lang/Object;
    .method public f()V
        .locals 1
        invoke-static {v0}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V
        invoke-static/range {v0 .. v0}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V
        return-void
    .end method
    """
    func testCountsAndUnexpectedChanges() throws {
        let before = try XCTUnwrap(UniversalSDKInvokeReconciliation.smali(source))
        let afterText = source.replacingOccurrences(of:"invoke-static {v0}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V",with:"nop")
        let after = try XCTUnwrap(UniversalSDKInvokeReconciliation.smali(afterText))
        XCTAssertEqual(before.values.first,2)
        XCTAssertEqual(after.values.first,1)
        var planner = UniversalSDKInvokeReconciliation.Planner()
        planner.add(before:source,after:afterText)
        let plan = planner.finish()
        XCTAssertEqual(plan.changes.first?.count,-1)
        XCTAssertTrue(UniversalSDKInvokeReconciliation.compare(original:before,rebuilt:after,plan:plan,originalComplete:true,rebuiltComplete:true).confirmed)
        let unexpected = UniversalSDKInvokeReconciliation.compare(original:before,rebuilt:[:],plan:plan,originalComplete:true,rebuiltComplete:true)
        XCTAssertEqual(unexpected.differences,1)
        XCTAssertEqual(unexpected.examples.first?.actual,-2)
    }
    func testMissingCoverageAndNoChanges() throws {
        let counts = try XCTUnwrap(UniversalSDKInvokeReconciliation.smali(source))
        let plan = UniversalSDKInvokeDelta()
        XCTAssertTrue(UniversalSDKInvokeReconciliation.compare(original:counts,rebuilt:counts,plan:plan,originalComplete:true,rebuiltComplete:true).confirmed)
        XCTAssertFalse(UniversalSDKInvokeReconciliation.compare(original:counts,rebuilt:counts,plan:plan,originalComplete:true,rebuiltComplete:false).confirmed)
        XCTAssertNotNil(UniversalSDKInvokeReconciliation.compare(original:nil,rebuilt:counts,plan:plan,originalComplete:true,rebuiltComplete:true).limitation)
    }
}
