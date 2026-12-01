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
    func testPreviewInventoryAcceptsCaseDistinctResources() throws {
        let url = try archive(["AndroidManifest.xml", "classes.dex", "res/a.png", "res/A.png"])
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertThrowsError(try APKArchive.read(url))
        let inventory = try APKArchive.read(url, requireCaseInsensitivePaths: false)
        XCTAssertNotNil(inventory.entries["res/a.png"])
        XCTAssertNotNil(inventory.entries["res/A.png"])
    }

    func testSinglePassCaseConflictDetection() throws {
        for names in [["res/A.png", "res/a.png"], ["Assets/X", "assets/Y"], ["assets/X", "assets/x/file"]] {
            let url = try archive(["AndroidManifest.xml", "classes.dex"] + names)
            defer { try? FileManager.default.removeItem(at: url) }
            let inventory = try APKArchive.read(url, requireCaseInsensitivePaths: false, detectCaseConflicts: true)
            XCTAssertTrue(inventory.requiresCaseSensitiveWorkspace, "\(names)")
            XCTAssertEqual(inventory.entries.count, 4)
            XCTAssertThrowsError(try APKArchive.read(url))
        }
        let clean = try archive(["AndroidManifest.xml", "classes.dex", "res/a.png", "res/b.png"])
        defer { try? FileManager.default.removeItem(at: clean) }
        XCTAssertFalse(try APKArchive.read(clean, requireCaseInsensitivePaths: false, detectCaseConflicts: true).requiresCaseSensitiveWorkspace)
        let unsafe = try archive(["AndroidManifest.xml", "classes.dex", "res/A.png", "res/a.png", "res/a.png/x"])
        defer { try? FileManager.default.removeItem(at: unsafe) }
        XCTAssertThrowsError(try APKArchive.read(unsafe, requireCaseInsensitivePaths: false, detectCaseConflicts: true))
    }

    func testCaseDistinctResourcesPreservedInRebuiltArchive() throws {
        let names = ["AndroidManifest.xml", "classes.dex", "resources.arsc", "res/-L.png", "res/-l.png"]
        let original = try archive(names), rebuilt = try archive(Array(names.reversed()))
        defer { try? FileManager.default.removeItem(at: original); try? FileManager.default.removeItem(at: rebuilt) }
        let a = try APKArchive.read(original, requireCaseInsensitivePaths: false)
        let b = try APKArchive.read(rebuilt, requireCaseInsensitivePaths: false)
        XCTAssertNoThrow(try a.verifyRebuilt(b, preserveResources: true))
        let missing = try archive(names.filter { $0 != "res/-L.png" })
        defer { try? FileManager.default.removeItem(at: missing) }
        XCTAssertThrowsError(try a.verifyRebuilt(APKArchive.read(missing, requireCaseInsensitivePaths: false), preserveResources: true))
        for paths in [["res/-L.png", "res/-L.png"], ["res/-L.png", "res/-L.png/x"], ["../evil"]] {
            let bad = try archive(["AndroidManifest.xml", "classes.dex"] + paths)
            defer { try? FileManager.default.removeItem(at: bad) }
            XCTAssertThrowsError(try APKArchive.read(bad, requireCaseInsensitivePaths: false))
        }
    }

    func testCaseSensitiveProcessingWorkspace() throws {
        let workspace = try Workspace()
        defer { _ = workspace.cleanup() }
        let root = try workspace.processingRoot(caseSensitive: true, requiredBytes: 16 * 1024 * 1024)
        XCTAssertTrue(try CaseSensitiveWorkspace.probe(root))
        let resources = root.appendingPathComponent("res")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: false)
        let lower = resources.appendingPathComponent("-l.png"), upper = resources.appendingPathComponent("-L.png")
        try Data([1]).write(to: lower, options: .withoutOverwriting)
        try Data([2]).write(to: upper, options: .withoutOverwriting)
        XCTAssertEqual(try Data(contentsOf: lower), Data([1]))
        XCTAssertEqual(try Data(contentsOf: upper), Data([2]))
        XCTAssertTrue(workspace.cleanup())
        XCTAssertFalse(FileManager.default.fileExists(atPath: workspace.root.path))
    }

    func testIconResourcesReadApplicationAttributesOnly() {
        let manifest = """
        E: manifest (line=2)
          E: application (line=12)
            A: http://schemas.android.com/apk/res/android:icon(0x01010002)=@0x7f100000
            A: http://schemas.android.com/apk/res/android:roundIcon(0x0101052c)=@0x7f100003
            E: activity (line=15)
              A: http://schemas.android.com/apk/res/android:icon(0x01010002)=@0x7f100002
        """
        let ids = APKPresentation.iconResourceIDs(from: manifest)
        XCTAssertEqual(ids, ["0x7f100000", "0x7f100003"])
        let table = """
          resource 0x7f100000 mipmap/icon
            (anydpi-v26) (file) res/2r.xml type=XML
          resource 0x7f100002 mipmap/other
            (mdpi) (file) res/other.png type=PNG
          resource 0x7f100003 mipmap/icon_round
            (mdpi) (file) res/icon.png type=PNG
        """
        XCTAssertEqual(APKPresentation.resourcePaths(from: table, ids: ids),
                       ["0x7f100000": ["res/2r.xml"], "0x7f100003": ["res/icon.png"]])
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
