import Foundation
import XCTest
@testable import PatchCore

final class GISNativeScannerTests: XCTestCase {
    // Two disjoint PT_LOAD segments with different file offsets and VAs.
    private func fixture() -> Data {
        var data = Data(repeating: 0, count: 0x500)
        func put<T: FixedWidthInteger>(_ x: T, _ pos: Int) {
            var v = x.littleEndian
            withUnsafeBytes(of: &v) { data.replaceSubrange(pos..<(pos + $0.count), with: $0) }
        }
        put(UInt32(0x464c457f), 0)
        data[4] = 2; data[5] = 1; data[6] = 1
        put(UInt16(183), 18); put(UInt64(64), 32)
        put(UInt16(56), 54); put(UInt16(2), 56)
        func segment(_ p: Int, _ flags: UInt32, _ offset: UInt64, _ va: UInt64) {
            put(UInt32(1), p); put(flags, p+4); put(offset, p+8); put(va, p+16)
            put(UInt64(0x100), p+32); put(UInt64(0x100), p+40)
        }
        segment(64, 4, 0x200, 0x1000)
        segment(120, 5, 0x300, 0x2000)
        let key = Data("features/test/enabled".utf8) + Data([0])
        data.replaceSubrange(0x220..<(0x220 + key.count), with: key)
        // ADRP x0, -1 page; ADD x0,x0,#0x20.
        put(UInt32(0xf0ffffe0), 0x310)
        put(UInt32(0x91008000), 0x314)
        return data
    }

    func testNonIdentityMappingAndNegativePage() throws {
        let found = try GISNativeScanner.scan(fixture(), keys: ["features/test/enabled", "features/missing"])
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(found[0].anchors, [0x220])
        XCTAssertEqual(found[0].references, [.init(adrpOffset: 0x310, addOffset: 0x314)])
        XCTAssertTrue(found[1].anchors.isEmpty)
        XCTAssertTrue(found[1].references.isEmpty)
    }

    func testExecutableSegmentMayAlsoContainStrings() throws {
        var data = fixture()
        data[68] = 5 // first PT_LOAD is now readable + executable
        let result = try GISNativeScanner.scan(data, keys: ["features/test/enabled"])
        XCTAssertEqual(result[0].anchors, [0x220])
        XCTAssertEqual(result[0].references, [.init(adrpOffset: 0x310, addOffset: 0x314)])
    }

    func testWrongRegisterAndIncompleteELF() throws {
        var data = fixture()
        data[0x314] = 0x20 // ADD x0,x1,#0x20
        XCTAssertTrue(try GISNativeScanner.scan(data, keys: ["features/test/enabled"])[0].references.isEmpty)
        XCTAssertThrowsError(try GISNativeScanner.scan(Data(data.prefix(80))))
        data[18] = 0
        XCTAssertThrowsError(try GISNativeScanner.scan(data))
    }

    func testMissingTerminator() throws {
        var data = fixture()
        data[0x220 + "features/test/enabled".utf8.count] = 1
        XCTAssertTrue(try GISNativeScanner.scan(data, keys: ["features/test/enabled"])[0].anchors.isEmpty)
    }

    func testOverflowAndOverlappingSegmentsRejected() throws {
        var data = fixture()
        data.replaceSubrange(72..<80, with: [UInt8](repeating: 255, count: 8))
        XCTAssertThrowsError(try GISNativeScanner.scan(data))
        data = fixture()
        data[128] = 0; data[129] = 2
        XCTAssertThrowsError(try GISNativeScanner.scan(data))
    }
}
