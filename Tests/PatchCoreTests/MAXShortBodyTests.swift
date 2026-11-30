import XCTest
@testable import PatchCore

final class MAXShortBodyTests: XCTestCase {
    func testNormalizesSymbolIndicesAndBranches() throws {
        let a: [UInt16] = [0x0052,1,0x0228,0x0012,0x000f]
        let b: [UInt16] = [0x0052,9,0x0029,3,0x0012,0x000f]
        let x = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:1,tries:0,words:a) { _,_ in "Ltest/A;->value:I" })
        let y = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:1,tries:0,words:b) { _,_ in "Ltest/A;->value:I" })
        XCTAssertEqual(x,y)
        let z = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:1,tries:0,words:b) { _,_ in "Ltest/A;->other:I" })
        XCTAssertNotEqual(x,z)
    }

    func testRejectsStringsPayloadsAndUnsupportedBodies() throws {
        func decode(_ words: [UInt16], registers: Int = 1, incoming: Int = 0, tries: Int = 0) throws -> MAXShortBody.Body? {
            try MAXShortBody.decode(registers:registers,incoming:incoming,tries:tries,words:words) { _,_ in "Ltest/A;" }
        }
        XCTAssertNotNil(try decode([0x000e],registers:0))
        XCTAssertNil(try decode([0x001a,1,0x000e]))
        XCTAssertNil(try decode([0x0100]))
        XCTAssertNil(try decode([0x000e],tries:1))
        XCTAssertNil(try decode([0x000e],registers:0,incoming:1))
        XCTAssertNil(try decode(Array(repeating:0,count:33)))
        XCTAssertNil(try MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x001c,1,0x0011]) { _,_ in "Ltest/非;" })
    }

    func testCoverageAndDifferencesAreReportedSeparately() throws {
        let a = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x0012,0x000f]) { _,_ in "" })
        let b = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x1012,0x000f]) { _,_ in "" })
        var source = MAXShortBody.Inventory(), candidate = MAXShortBody.Inventory()
        try source.add("same",a); try source.add("changed",a); try source.add("missing",a)
        try candidate.add("same",a); try candidate.add("changed",b); try candidate.add("new",a)
        let result = MAXShortBody.compare(original:source,rebuilt:candidate,originalCodeMethods:10)
        XCTAssertEqual(result.originalCaptured,3)
        XCTAssertEqual(result.compared,2)
        XCTAssertEqual(result.equal,1)
        XCTAssertEqual(result.different,1)
        XCTAssertEqual(result.unavailable,1)
        XCTAssertEqual(result.candidateOnly,1)
        XCTAssertFalse(result.budgetLimited)
        XCTAssertThrowsError(try source.add("same",b))
    }
}
