import XCTest
@testable import PatchCore
final class UniversalSDKInvokeReviewTests:XCTestCase {
    func testInvokeAndRangeBoundaries() {
        let body = UniversalSDKInvokeReview.decode([0x0014,0x006e,0x0074,0x106e,2,0,0x0177,3,0,0x000e],methodCount:4)
        XCTAssertEqual(body?.calls.map(\.index),[2,3])
        XCTAssertEqual(body?.calls.map(\.opcode),["invoke-virtual","invoke-static/range"])
    }
    func testBinaryOpcodeInventoryExcludesOperandsAndPayload() {
        let body = UniversalSDKInvokeReview.decode([0x0014,0x006e,0x0074,0x000e,0x0100,1,0,0,0x006e,0x0074],methodCount:1,fieldCount:1,countOpcodes:true)
        XCTAssertEqual(body?.instructionCount,2)
        XCTAssertEqual(body?.payloadCount,1)
        XCTAssertEqual(body?.opcodeCounts,[0x14:1,0x0e:1])
        XCTAssertEqual(body?.calls.count,0)
        XCTAssertNil(UniversalSDKInvokeReview.decode([0x0052,1],methodCount:1,fieldCount:1,countOpcodes:true))
    }
    func testBinaryNormalControlFlow() {
        func cfg(_ code:[UInt16]) -> BinaryDEXControlFlow.Result? {
            guard let body = UniversalSDKInvokeReview.decode(code,methodCount:1,captureOffsets:true) else { return nil }
            return BinaryDEXControlFlow.inspect(code,offsets:body.instructionOffsets)
        }
        let loop = cfg([0x0012,0x0038,3,0xfd28,0x000e])
        XCTAssertEqual(loop?.instructions,4)
        XCTAssertEqual(loop?.edges,4)
        XCTAssertEqual(loop?.backwardEdges,1)
        XCTAssertEqual(loop?.unreachable,0)
        XCTAssertNil(cfg([0x0038,1,0x000e]))
        XCTAssertNil(cfg([0x0012]))
        XCTAssertEqual(cfg([0x0228,0x0012,0x000e])?.unreachable,1)
        let packed:[UInt16] = [0x002b,6,0,0x000e,0x000e,0,0x0100,1,0,0,4,0]
        XCTAssertEqual(cfg(packed)?.instructions,3)
        XCTAssertEqual(cfg(packed)?.edges,2)
        var wrong = packed; wrong[10] = 6
        XCTAssertNil(cfg(wrong))
        wrong = packed; wrong[10] = 5
        XCTAssertNil(cfg(wrong))
        XCTAssertNil(cfg([0x000e,0,0x0100,1,0,0,1,0]))
        XCTAssertEqual(cfg([0x0026,4,0,0x000e,0x0300,1,1,0,42])?.instructions,2)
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
