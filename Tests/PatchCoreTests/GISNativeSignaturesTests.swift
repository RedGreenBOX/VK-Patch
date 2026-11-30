import Foundation
import XCTest
@testable import PatchCore

final class GISNativeSignaturesTests: XCTestCase {
    func testCatalogMatchesOriginalWords() throws {
        let plan = try GISNativePlan(GISNativeOptions(rawValue: 63))
        let patterns = GISNativeSignatures.patterns
        XCTAssertEqual(patterns.count, 22)
        XCTAssertEqual(Set(patterns.map(\.offset)), Set(plan.edits.map(\.offset)))
        for edit in plan.edits {
            let pattern = try XCTUnwrap(patterns.first { $0.offset == edit.offset })
            XCTAssertEqual(pattern.bytes.count, 36)
            XCTAssertEqual(Data(pattern.bytes[16..<20]), GISNativePlan.bytes(edit.old))
        }
    }

    func testRelocatedMissingAmbiguousAndUnaligned() throws {
        let pattern = try XCTUnwrap(GISNativeSignatures.patterns.first)
        var data = Data(repeating: 0, count: 512)
        let ranges = [GISNativeScanner.Segment(flags: 5, offset: 64, va: 0x1000, length: 256)]
        func scan() -> GISNativeSignatureMatch {
            GISNativeSignatures.locate(data, ranges: ranges, patterns: [pattern])[0]
        }
        XCTAssertTrue(scan().offsets.isEmpty)
        data.replaceSubrange(100..<136, with: pattern.bytes)
        XCTAssertEqual(scan().offsets, [116])
        XCTAssertTrue(scan().unique)
        data.replaceSubrange(201..<237, with: pattern.bytes)
        XCTAssertEqual(scan().offsets, [116])
        data.replaceSubrange(200..<236, with: pattern.bytes)
        XCTAssertEqual(scan().offsets, [116, 216])
        XCTAssertFalse(scan().unique)
        data[100] ^= 1
        XCTAssertEqual(scan().offsets, [216])
        let nonExecutable = [GISNativeScanner.Segment(flags: 4, offset: 64, va: 0x1000, length: 256)]
        XCTAssertTrue(GISNativeSignatures.locate(data, ranges: nonExecutable, patterns: [pattern])[0].offsets.isEmpty)
    }

    func testWindowMustFitWithinRange() throws {
        let pattern = try XCTUnwrap(GISNativeSignatures.patterns.first)
        var data = Data(repeating: 0, count: 128)
        data.replaceSubrange(32..<68, with: pattern.bytes)
        let range = GISNativeScanner.Segment(flags: 5, offset: 0, va: 0, length: 64)
        XCTAssertTrue(GISNativeSignatures.locate(data, ranges: [range], patterns: [pattern])[0].offsets.isEmpty)
    }
}
