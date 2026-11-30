import Foundation
import XCTest
@testable import PatchCore
final class GISNativePlanTests: XCTestCase {
    func testExactVariantsAndArchiveGuards() throws {
        let ads = try GISNativePlan(.adStories)
        let salute = try GISNativePlan(.saluteFlag)
        let both = try GISNativePlan([.adStories,.saluteFlag])
        XCTAssertEqual(ads.edits.count, 1)
        XCTAssertEqual(salute.edits.count, 2)
        XCTAssertEqual(both.edits.count, 3)
        XCTAssertThrowsError(try GISNativePlan([]))
        XCTAssertThrowsError(try GISNativePlan(GISNativeOptions(rawValue: 4)))
        let arm32 = "lib/armeabi-v7a/libv4android.so"
        let ordinary = APKArchive.Entry(size: 1, crc: 1, method: 8)
        let originalEntry = APKArchive.Entry(size: GISNativePlan.length, crc: GISNativePlan.originalCRC, method: 8)
        let changedEntry = APKArchive.Entry(size: GISNativePlan.length, crc: both.crc, method: 8)
        let original = APKArchive(entries: ["AndroidManifest.xml":ordinary, "classes.dex":ordinary, GISNativePlan.path:originalEntry, arm32:ordinary], archiveSize: 1)
        let result = APKArchive(entries: ["AndroidManifest.xml":ordinary, "classes.dex":ordinary, GISNativePlan.path:changedEntry], archiveSize: 1)
        XCTAssertNoThrow(try original.verifyRebuilt(result, preserveResources: true, removedARM32: [arm32], nativePlan: both))
        XCTAssertThrowsError(try original.verifyRebuilt(result, preserveResources: true, removedARM32: [arm32]))
        XCTAssertThrowsError(try original.verifyRebuilt(result, preserveResources: true, removedARM32: [arm32], nativePlan: ads))
        XCTAssertThrowsError(try original.verifyRebuilt(result, preserveResources: true, nativePlan: both))
        XCTAssertThrowsError(try both.validateOriginal(result))
    }

    func testAllWordsCheckedBeforeWrite() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let a = GISNativePlan.Edit(offset: 0, old: 0x36000460, new: 0xd503201f)
        let b = GISNativePlan.Edit(offset: 4, old: 0x12000101, new: 0x2a1f03e1)
        let original = GISNativePlan.bytes(a.old) + GISNativePlan.bytes(0)
        try original.write(to: url)
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        XCTAssertThrowsError(try GISNativePlan.rewrite(handle, edits: [a,b]))
        XCTAssertEqual(try Data(contentsOf: url), original)
        try handle.seek(toOffset: 4)
        try handle.write(contentsOf: GISNativePlan.bytes(b.old))
        try GISNativePlan.rewrite(handle, edits: [a,b])
        XCTAssertEqual(try Data(contentsOf: url), GISNativePlan.bytes(a.new) + GISNativePlan.bytes(b.new))
    }
}
