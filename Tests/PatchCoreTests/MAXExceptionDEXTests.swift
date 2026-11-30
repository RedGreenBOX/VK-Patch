import XCTest
@testable import PatchCore

final class MAXExceptionDEXTests: XCTestCase {
    func body(_ offsets: [Int], units: Int, tries: Int = 1) -> MAXPartialDEX.Body {
        .init(registers: 2, incoming: 1, tries: tries, offsets: offsets, units: units,
              ops: offsets.map { _ in .init(words: [0x000e]) })
    }
    func testNormalizationWithChangedInstructionWidths() throws {
        let a = body([0,2,3,4],units:5)
        let b = body([0,3,4,5],units:6)
        // one try, typed handler and catch-all; handler offset 1 is after list count
        let x: [UInt8] = [0,0,0,0,3,0,1,0, 1,0x7f,7,3,4]
        let y: [UInt8] = [0,0,0,0,4,0,1,0, 1,0x7f,9,4,5]
        let first = try MAXExceptionDEX.parse(x,body:a) { _ in "Ljava/lang/Exception;" }
        let second = try MAXExceptionDEX.parse(y,body:b) { _ in "Ljava/lang/Exception;" }
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.first?.end, 2)
        XCTAssertEqual(first.first?.handlers.map(\.target), [2,3])
        XCTAssertNotEqual(first, try MAXExceptionDEX.parse(y,body:b) { _ in "Ljava/lang/Throwable;" })
    }

    func testCatchAllAndEndOfMethod() throws {
        let a = body([0,1,2],units:3)
        let bytes: [UInt8] = [0,0,0,0,3,0,1,0, 1,0,2]
        let regions = try MAXExceptionDEX.parse(bytes,body:a) { _ in throw PatchError("unused") }
        XCTAssertEqual(regions, [.init(start:0,end:3,handlers:[.init(type:nil,target:2)])])
    }

    func testRejectsMalformedTables() throws {
        let a = body([0,2,3],units:4)
        let valid: [UInt8] = [0,0,0,0,2,0,1,0, 1,0,3]
        func parse(_ bytes: [UInt8]) throws -> [MAXExceptionDEX.Region] {
            try MAXExceptionDEX.parse(bytes,body:a) { _ in "Ljava/lang/Exception;" }
        }
        XCTAssertThrowsError(try parse(Array(valid.dropLast())))
        var wrong = valid; wrong[6] = 2
        XCTAssertThrowsError(try parse(wrong))
        wrong = valid; wrong[4] = 1
        XCTAssertThrowsError(try parse(wrong))
        wrong = valid; wrong[10] = 1
        XCTAssertThrowsError(try parse(wrong))
        wrong = valid; wrong[8] = 0
        XCTAssertThrowsError(try parse(wrong))
        wrong = valid; wrong[9] = 0x80
        XCTAssertThrowsError(try parse(wrong))
        wrong = valid; wrong[4] = 0
        XCTAssertThrowsError(try parse(wrong))
    }
}
