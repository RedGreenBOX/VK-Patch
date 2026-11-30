import Foundation
import XCTest
@testable import PatchCore

final class APKArchiveTests: XCTestCase {
    // Minimal central directory fixture; read() validates structure and names,
    // not payload CRC (the pipeline invokes unzip -tq for the signed APK).
    private func archive(_ names: [String]) throws -> URL {
        var local = Data(), central = Data()
        func u16(_ x: UInt16) -> Data { Data([UInt8(truncatingIfNeeded: x), UInt8(truncatingIfNeeded: x >> 8)]) }
        func u32(_ x: UInt32) -> Data { u16(UInt16(truncatingIfNeeded: x)) + u16(UInt16(truncatingIfNeeded: x >> 16)) }
        for name in names {
            let n = Data(name.utf8), offset = UInt32(local.count)
            local += u32(0x04034b50) + Data(repeating: 0, count: 26) + n + Data([1])
            var header = Data()
            header += u32(0x02014b50) + u16(20) + u16(20)
            header += u16(0) + u16(0) + u32(0)
            header += u32(123) + u32(1) + u32(1)
            header += u16(UInt16(n.count)) + u16(0) + u16(0)
            header += u16(0) + u16(0) + u32(0) + u32(offset)
            central += header + n
        }
        let offset = UInt32(local.count)
        var end = u32(0x06054b50) + u16(0) + u16(0)
        end += u16(UInt16(names.count)) + u16(UInt16(names.count))
        end += u32(UInt32(central.count)) + u32(offset) + u16(0)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".apk")
        try (local + central + end).write(to: url)
        return url
    }
    func testInventoryAndRawPreservation() throws {
        let original = try archive(["AndroidManifest.xml", "classes.dex", "classes2.dex", "resources.arsc", "res/a.xml", "lib/arm64-v8a/libx.so", "META-INF/ru.ok.android:commons-app_release.kotlin_module", "META-INF/X.RSA"])
        defer { try? FileManager.default.removeItem(at: original) }
        let rebuilt = try archive(["AndroidManifest.xml", "classes.dex", "classes2.dex", "resources.arsc", "lib/arm64-v8a/libx.so", "META-INF/ru.ok.android:commons-app_release.kotlin_module"])
        defer { try? FileManager.default.removeItem(at: rebuilt) }
        let source = try APKArchive.read(original), target = try APKArchive.read(rebuilt)
        XCTAssertEqual(source.dex.count, 2)
        XCTAssertThrowsError(try source.verifyRebuilt(target, preserveResources: true))
        XCTAssertNoThrow(try source.verifyRebuilt(target, preserveResources: false))
    }
    func testRejectsUnsafeOrAmbiguousArchive() throws {
        for names in [["assets/X", "assets/x"], ["Assets/X", "assets/Y"], ["../evil"], ["C:/evil"], ["assets/a", "assets/a"], ["assets/a", "assets/a/b"], ["assets\\bad"]] {
            let url = try archive(["AndroidManifest.xml", "classes.dex"] + names)
            defer { try? FileManager.default.removeItem(at: url) }
            XCTAssertThrowsError(try APKArchive.read(url), "\(names)")
        }
    }
    func testMissingDexAndDiagnosticClassification() throws {
        let url = try archive(["AndroidManifest.xml", "resources.arsc"])
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertThrowsError(try APKArchive.read(url))
        XCTAssertNotNil(ToolDiagnostics.hint("java.lang.OutOfMemoryError: Java heap space"))
        XCTAssertNotNil(ToolDiagnostics.hint("error: invalid entry name"))
        XCTAssertNotNil(ToolDiagnostics.hint("No space left on device"))
        XCTAssertNil(ToolDiagnostics.hint("completed"))
    }
}
