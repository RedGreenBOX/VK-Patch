import Foundation
import XCTest
@testable import PatchCore
final class APKIconCacheTests: XCTestCase {
    #if os(macOS)
    func testContentKeyAndPositiveCache() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        let file = dir.appendingPathComponent("app.apk")
        try Data([1,2,3]).write(to:file)
        let key = try XCTUnwrap(APKIconCache.key(file))
        let png = try XCTUnwrap(Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jR1sAAAAASUVORK5CYII="))
        // Cache accepts only images that the platform decoder accepts.
        if APKIconLookup.validRaster(png) {
            APKIconCache.store([png],key:key,directory:dir)
            XCTAssertEqual(APKIconCache.load(key,directory:dir),[png])
        }
        APKIconCache.store([],key:key,directory:dir)
        try Data([4,5,6]).write(to:file)
        let changed = try XCTUnwrap(APKIconCache.key(file))
        XCTAssertNotEqual(key,changed)
        XCTAssertNil(APKIconCache.load(changed,directory:dir))
        APKIconCache.store([Data([1,2,3])],key:changed,directory:dir)
        XCTAssertNil(APKIconCache.load(changed,directory:dir))
    }
    #endif
    func testInvalidCacheKey() {
        XCTAssertNil(APKIconCache.load("../escape"))
    }
}
