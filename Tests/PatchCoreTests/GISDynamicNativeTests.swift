import Foundation
import XCTest
@testable import PatchCore

final class GISDynamicNativeTests: XCTestCase {
    func testCRC32KnownVectorAndChunking() {
        var c = GISDynamicNative.CRC32()
        c.update(Data("1234".utf8))
        c.update(Data("56789".utf8))
        XCTAssertEqual(c.value, 0xcbf43926)
    }

    func testCompleteCatalogRequiredForSelectedGroup() throws {
        let catalog = try GISNativePlan(GISNativeOptions(rawValue: 63))
        var bytes = Data()
        var matches: [GISNativeRelocationMatch] = []
        for edit in catalog.edits {
            matches.append(.init(originalOffset: edit.offset, offsets: [UInt64(bytes.count)], searchLimited: false))
            bytes.append(GISNativePlan.bytes(edit.old))
        }
        let selected = try GISDynamicNative.approvedEdits(data: bytes, options: .adStories, sha: "test", matches: matches)
        XCTAssertEqual(selected.count, 2)
        XCTAssertTrue(selected.allSatisfy { $0.new == 0xd503201f })
        XCTAssertThrowsError(try GISDynamicNative.approvedEdits(data: bytes, options: .adStories, sha: "test", matches: Array(matches.dropLast())))
        var bad = matches
        bad[0] = .init(originalOffset: bad[0].originalOffset, offsets: bad[0].offsets, searchLimited: true)
        XCTAssertThrowsError(try GISDynamicNative.approvedEdits(data: bytes, options: .adStories, sha: "test", matches: bad))
        XCTAssertThrowsError(try GISDynamicNative.approvedEdits(data: bytes, options: [], sha: "test", matches: matches))
    }

    func testIndependentOverlayAndArchiveVerification() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let src = root.appendingPathComponent("source")
        let out = root.appendingPathComponent("expected")
        let original = Data(repeating: 0, count: 1_048_584)
        try original.write(to: src)
        var crc = GISDynamicNative.CRC32(); crc.update(original)
        let edits = [
            GISNativePlan.Edit(offset: 1_048_572, old: 0, new: 0x11223344),
            GISNativePlan.Edit(offset: 1_048_576, old: 0, new: 0x55667788)
        ]
        let actualCRC = try GISDynamicNative.expectedFile(source: src, target: out,
            length: UInt64(original.count), originalCRC: crc.value, edits: edits)
        var expected = original
        expected.replaceSubrange(1_048_572..<1_048_580, with: GISNativePlan.bytes(edits[0].new) + GISNativePlan.bytes(edits[1].new))
        XCTAssertEqual(try Data(contentsOf: out), expected)
        XCTAssertEqual(try Data(contentsOf: src), original)
        var patchedCRC = GISDynamicNative.CRC32(); patchedCRC.update(expected)
        XCTAssertEqual(actualCRC, patchedCRC.value)
        let plan = GISNativePlan(dynamicOptions: .adStories, edits: edits, sourceLength: UInt64(original.count),
            sourceCRC: crc.value, sourceSHA: "source", crc: actualCRC, sha: "result")
        let path = GISNativePlan.path
        let a = APKArchive(entries: [path: .init(size: UInt64(original.count), crc: crc.value, method: 8)], archiveSize: 1)
        let b = APKArchive(entries: [path: .init(size: UInt64(original.count), crc: actualCRC, method: 8)], archiveSize: 1)
        XCTAssertNoThrow(try plan.validateOriginal(a))
        XCTAssertNoThrow(try plan.validateResult(b))
        XCTAssertThrowsError(try plan.validateResult(a))
        try fm.removeItem(at: out)
        XCTAssertThrowsError(try GISDynamicNative.expectedFile(source: src, target: out,
            length: UInt64(original.count), originalCRC: crc.value ^ 1, edits: edits))
        XCTAssertFalse(fm.fileExists(atPath: out.path))
        XCTAssertThrowsError(try GISDynamicNative.expectedFile(source: src, target: out,
            length: UInt64(original.count), originalCRC: crc.value,
            edits: [.init(offset: 0, old: 1, new: 2)]))
        XCTAssertFalse(fm.fileExists(atPath: out.path))
    }
}
