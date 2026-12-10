import Foundation
import XCTest
@testable import PatchCore
final class GISNativePlanTests: XCTestCase {
    func testPortableSHA256KnownVectorsAndStreaming() throws {
        for (bytes, expected) in [
            (Data(), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
            (Data("abc".utf8), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
            (Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8), "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
            (Data(repeating: 97, count: 1_000_000), "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
        ] {
            var hash = FileSHA256()
            var offset = 0
            while offset < bytes.count {
                let end = min(offset + 113, bytes.count)
                hash.update(bytes.subdata(in: offset..<end))
                offset = end
            }
            hash.update(Data())
            XCTAssertEqual(hash.finish(), expected)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: url) }
            try bytes.write(to: url)
            XCTAssertEqual(try GISNativePlan.digestFile(url), expected)
        }
    }

    func testExactVariantsAndArchiveGuards() throws {
        let ads = try GISNativePlan(.adStories)
        let salute = try GISNativePlan(.saluteFlag)
        let both = try GISNativePlan([.adStories,.saluteFlag])
        XCTAssertEqual(ads.edits.count, 2)
        XCTAssertEqual(salute.edits.count, 4)
        XCTAssertEqual(both.edits.count, 6)
        XCTAssertThrowsError(try GISNativePlan([]))
        XCTAssertThrowsError(try GISNativePlan(GISNativeOptions(rawValue: 64)))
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

    func testAllNativeCombinations() throws {
        var hashes = Set<String>(), crcs = Set<UInt32>()
        for mask in UInt8(1)...UInt8(63) {
            let plan = try GISNativePlan(GISNativeOptions(rawValue: mask))
            let counts = [2, 4, 5, 6, 4, 1]
            let expected = counts.enumerated().reduce(0) { total, pair in
                total + (mask & (UInt8(1) << pair.offset) != 0 ? pair.element : 0)
            }
            XCTAssertEqual(plan.edits.count, expected)
            XCTAssertEqual(Set(plan.edits.map(\.offset)).count, expected)
            XCTAssertTrue(plan.edits.allSatisfy { $0.offset % 4 == 0 && $0.offset + 4 <= GISNativePlan.length })
            XCTAssertEqual(plan.sha.count, 64)
            XCTAssertTrue(hashes.insert(plan.sha).inserted)
            XCTAssertTrue(crcs.insert(plan.crc).inserted)
        }
        XCTAssertEqual(try GISNativePlan(GISNativeOptions(rawValue: 63)).sha, "f8e5d383544e0de4571e746c5c10ae7f4f7ca3ad18b7c96c778dfce18c8d6186")
    }

    func testIndependentMapAndNavigationGates() throws {
        let map = try GISNativePlan(.commercialMarkers)
        let nav = try GISNativePlan(.navigationAds)
        let stories = try GISNativePlan(.adStories)
        XCTAssertEqual(map.edits.map(\.offset), [0x0ee76b6c, 0x0fed47c8, 0x10c6894c, 0x10d3a894])
        XCTAssertEqual(map.edits.first(where: { $0.offset == 0x10c6894c })?.old, 0x37000c60)
        XCTAssertEqual(map.edits.first(where: { $0.offset == 0x10c6894c })?.new, 0x14000063)
        XCTAssertEqual(nav.edits.map(\.offset), [0x0f853bd0])
        XCTAssertEqual(nav.edits.first?.old, 0x360002e0)
        XCTAssertEqual(nav.edits.first?.new, 0x14000017)
        XCTAssertEqual(stories.edits.map(\.offset), [0x0e88629c, 0x0e8868fc])
        XCTAssertEqual(try GISNativePlan([.commercialMarkers, .navigationAds]).sha,
                       "0449e52fdd19276c6d79ddaab974aa1df4a48b691f498780c979882de808ca77")
    }

    func testExpandedPromoGates() throws {
        let map = try GISNativePlan(.commercialMarkers)
        let banners = try GISNativePlan(.brandedBanners)
        let music = try GISNativePlan(.zvukFlags)
        XCTAssertTrue(map.edits.contains { $0.offset == 0x0fed47c8 && $0.new == 0x2a1f03e0 })
        XCTAssertTrue(banners.edits.contains { $0.offset == 0x0d233c10 && $0.new == 0x140000f3 })
        XCTAssertEqual(music.edits.count, 6)
        XCTAssertTrue(music.edits.contains { $0.offset == 0x0c80a864 && $0.new == 0x2a1f03e8 })
        XCTAssertTrue(music.edits.contains { $0.offset == 0x0c8167b8 && $0.new == 0x140000ee })
        XCTAssertTrue(music.edits.contains { $0.offset == 0x0c81ed38 && $0.new == 0x1400000b })
    }

    func testAdditionalAvailabilityAndAdFields() throws {
        let salute = try GISNativePlan(.saluteFlag)
        let ads = try GISNativePlan(.brandedBanners)
        let map = try GISNativePlan(.commercialMarkers)
        for offset in [UInt64(0x0d38245c), 0x0d382548] {
            XCTAssertTrue(salute.edits.contains { $0.offset == offset && $0.new == 0x2a1f03e0 })
        }
        XCTAssertTrue(ads.edits.contains { $0.offset == 0x107a9518 && $0.new == 0x2a1f03e8 })
        XCTAssertTrue(ads.edits.contains { $0.offset == 0x0de97190 && $0.new == 0x2a1f03f6 })
        for offset in [UInt64(0x0ee76b6c), 0x10d3a894] {
            XCTAssertTrue(map.edits.contains { $0.offset == offset && $0.new == 0x2a1f03e8 })
        }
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
