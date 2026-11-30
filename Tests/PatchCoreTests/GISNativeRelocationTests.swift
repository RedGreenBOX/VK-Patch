import Foundation
import XCTest
@testable import PatchCore

final class GISNativeRelocationTests: XCTestCase {
    func testCenterPreservesRegisterBitAndOpcode() {
        let old: UInt32 = 0x36000460
        let mask = GISNativeRelocation.wordMask(old, center: true)
        XCTAssertEqual(mask, 0xfff8001f)
        XCTAssertEqual(old & mask, UInt32(0x36000860) & mask)
        XCTAssertNotEqual(old & mask, UInt32(0x37000460) & mask)
        XCTAssertNotEqual(old & mask, UInt32(0x36000461) & mask)
        XCTAssertEqual(GISNativeRelocation.wordMask(0x12000101, center: true), .max)
        XCTAssertEqual(GISNativeRelocation.testBranchDestination(0x36ffffe0, at: 100), 96)
        XCTAssertNil(GISNativeRelocation.testBranchDestination(0xd503201f, at: 100))
    }

    func testChangedBranchDisplacementRequiresDestinationContext() throws {
        let p = try XCTUnwrap(GISNativeSignatures.patterns.first)
        let target = try XCTUnwrap(GISNativeRelocation.destinations[p.offset])
        var data = Data(repeating: 0, count: 1024)
        let range = GISNativeScanner.Segment(flags: 5, offset: 0, va: 0, length: data.count)
        func put(_ word: UInt32, _ at: Int) {
            data.replaceSubrange(at..<(at+4), with: GISNativePlan.bytes(word))
        }
        func site(_ start: Int, _ dest: Int) {
            data.replaceSubrange(start..<(start+36), with: p.bytes)
            let center = start + 16
            let imm = UInt32((dest - center) / 4) & 0x3fff
            put((0x36000460 & 0xfff8001f) | (imm << 5), center)
            for (i,w) in target.enumerated() { put(w, dest + i*4) }
        }
        func scan() -> GISNativeRelocationMatch {
            GISNativeRelocation.locate(data, ranges: [range], patterns: [p])[0]
        }
        site(64, 256)
        XCTAssertEqual(scan().offsets, [80])
        XCTAssertTrue(scan().unique)
        data[256] ^= 1
        XCTAssertTrue(scan().offsets.isEmpty)
        site(64, 256)
        site(400, 800)
        XCTAssertEqual(scan().offsets, [80,416])
        XCTAssertFalse(scan().unique)
        // Target outside the executable range must not qualify.
        let narrow = GISNativeScanner.Segment(flags: 5, offset: 0, va: 0, length: 192)
        XCTAssertTrue(GISNativeRelocation.locate(data, ranges: [narrow], patterns: [p])[0].offsets.isEmpty)
    }

    func testDirectCallRelocationAndFixedCenter() throws {
        let p = try XCTUnwrap(GISNativeSignatures.patterns.first { $0.offset == 0x0dcec5f0 })
        var data = Data(repeating: 0, count: 256)
        data.replaceSubrange(64..<100, with: p.bytes)
        data.replaceSubrange(84..<88, with: GISNativePlan.bytes(0x94000001))
        let range = GISNativeScanner.Segment(flags: 5, offset: 0, va: 0, length: data.count)
        XCTAssertEqual(GISNativeRelocation.locate(data, ranges: [range], patterns: [p])[0].offsets, [80])
        data[80] ^= 1
        XCTAssertTrue(GISNativeRelocation.locate(data, ranges: [range], patterns: [p])[0].offsets.isEmpty)
    }
}
