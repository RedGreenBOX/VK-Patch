import Foundation
import XCTest
@testable import PatchCore
final class UniversalSDKResourcePruningTests:XCTestCase {
    func testRestrictedArchivePathsAndBudgets() {
        let entry = APKArchive.Entry(size:64,crc:0,method:0)
        var entries = ["AndroidManifest.xml":entry,"classes.dex":entry,"resources.arsc":entry,"res/layout/main.xml":entry]
        XCTAssertTrue(UniversalSDKResourcePruning.eligibleArchive(.init(entries:entries,archiveSize:256)))
        XCTAssertFalse(UniversalSDKMarkerPruning.eligibleArchive(.init(entries:entries,archiveSize:256)))
        for path in ["assets/config.xml","res/raw/code.xml","lib/arm64-v8a/libx.so","res/layout/a*.xml","res/drawable/icon.gif","res/layout/icon.png","res/raw/icon.webp"] {
            entries[path] = entry
            XCTAssertFalse(UniversalSDKResourcePruning.eligibleArchive(.init(entries:entries,archiveSize:256)))
            entries.removeValue(forKey:path)
        }
        entries["res/drawable/icon.png"] = entry
        entries["res/mipmap-hdpi/icon.webp"] = entry
        XCTAssertTrue(UniversalSDKResourcePruning.eligibleArchive(.init(entries:entries,archiveSize:384)))
        entries["res/drawable/photo.jpg"] = entry
        entries["res/mipmap/photo.jpeg"] = entry
        XCTAssertTrue(UniversalSDKResourcePruning.eligibleArchive(.init(entries:entries,archiveSize:512)))
        entries["res/layout/big.xml"] = .init(size:UInt64(UniversalSDKResourcePruning.maxXML)+1,crc:0,method:0)
        XCTAssertFalse(UniversalSDKResourcePruning.eligibleArchive(.init(entries:entries,archiveSize:256)))
    }
    func testSimpleNameReferencesAndCoverage() {
        let owner = "Lio/sentry/UnusedMarker;"
        XCTAssertTrue(UniversalSDKResourcePruning.matches(Data("prefixUnusedMarkerSuffix".utf8),path:"res/layout/a.xml",owner:owner))
        XCTAssertTrue(UniversalSDKResourcePruning.matches(Data("UnusedMarker".utf16.flatMap{[UInt8(truncatingIfNeeded:$0),UInt8(truncatingIfNeeded:$0>>8)]}),path:"resources.arsc",owner:owner))
        XCTAssertTrue(UniversalSDKResourcePruning.matches(Data(),path:"res/xml/unusedmarker.xml",owner:owner))
        XCTAssertFalse(UniversalSDKResourcePruning.matches(Data("OtherClass".utf8),path:"res/layout/a.xml",owner:owner))
        var audit = UniversalSDKResourcePruningAudit()
        audit.expectedFiles = 1; audit.checkedOwners = [owner]
        XCTAssertFalse(audit.complete)
        audit.scannedFiles = 1
        XCTAssertTrue(audit.complete)
        audit.error = "unsupported"
        XCTAssertFalse(audit.complete)
    }
}
