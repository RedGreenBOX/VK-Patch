import XCTest
@testable import PatchCore
final class UniversalSDKInvokeReviewTests:XCTestCase {
    func testInvokeAndRangeBoundaries() {
        let body = UniversalSDKInvokeReview.decode([0x0014,0x006e,0x0074,0x106e,2,0,0x0177,3,0,0x000e],methodCount:4)
        XCTAssertEqual(body?.calls.map(\.index),[2,3])
        XCTAssertEqual(body?.calls.map(\.opcode),["invoke-virtual","invoke-static/range"])
    }
    func testPayloadAndUnsupportedCode() {
        let body = UniversalSDKInvokeReview.decode([0x0100,1,0,0,0x006e,0x0074,0x000e],methodCount:1)
        XCTAssertEqual(body?.calls.count,0)
        XCTAssertNil(UniversalSDKInvokeReview.decode([0x006e,0],methodCount:1))
        XCTAssertNil(UniversalSDKInvokeReview.decode([0x006e,1,0],methodCount:1))
        XCTAssertNil(UniversalSDKInvokeReview.decode([0x003e],methodCount:1))
        XCTAssertNil(UniversalSDKInvokeReview.decode([0x0300,8,0xffff,0xffff],methodCount:1))
    }
    func testOnlyCataloguedEventsAndIncompleteBodies() throws {
        var index = UniversalSDKInvokeReview.Index()
        try index.add(caller:"Lexample/Main;->f()V",words:[0x0171,0,0,0x0171,1,0,0x000e],methodCount:2) {
            $0 == 0 ? "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V" : "Lexample/Other;->work()V"
        }
        try index.add(caller:"Lexample/Main;->g()V",words:[0x006e],methodCount:2) { _ in nil }
        XCTAssertEqual(index.audit.sdkCalls,1)
        XCTAssertEqual(index.audit.scannedBodies,1)
        XCTAssertEqual(index.audit.skippedBodies,1)
        XCTAssertFalse(index.audit.complete)
        XCTAssertEqual(index.audit.examples.first?.opcode,"invoke-static")
    }
}
