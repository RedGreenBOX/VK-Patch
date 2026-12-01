import Foundation
import XCTest
@testable import PatchCore
final class APKEntryStreamTests:XCTestCase {
    func testExactLimitAndStreaming() throws {
        let blocks = [Data(repeating:1,count:APKEntryStream.blockSize),Data([2,3])]
        var cursor = 0, sizes:[Int] = []
        let size = UInt64(blocks.reduce(0) { $0+$1.count })
        try APKEntryStream.consume(limit:size,exactSize:size,read:{
            guard cursor < blocks.count else { return nil }
            defer { cursor += 1 }
            return blocks[cursor]
        },write:{ sizes.append($0.count) })
        XCTAssertEqual(sizes,[APKEntryStream.blockSize,2])
    }
    func testOverflowAndShortEntry() {
        var delivered = 0
        XCTAssertThrowsError(try APKEntryStream.consume(limit:2,read:{ Data([1,2,3]) },
            write:{ delivered += $0.count }))
        XCTAssertEqual(delivered,0)
        XCTAssertThrowsError(try APKEntryStream.consume(limit:10,exactSize:1,read:{ nil },write:{ _ in }))
        XCTAssertThrowsError(try APKEntryStream.consume(limit:0,exactSize:1,read:{
            XCTFail("Must validate before reading"); return nil
        },write:{ _ in }))
    }
    func testBoundedDiagnosticHeadAndTail() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:url) }
        let text = "BEGIN\n"+String(repeating:"x",count:APKCommandLog.diagnosticBytes*2)+"\nEND"
        try text.write(to:url,atomically:true,encoding:.utf8)
        let result = APKCommandLog.diagnostic(url)
        XCTAssertTrue(result.hasPrefix("BEGIN"))
        XCTAssertTrue(result.hasSuffix("END"))
        XCTAssertLessThan(result.utf8.count,APKCommandLog.diagnosticBytes+256)
    }
}
