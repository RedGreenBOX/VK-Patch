import Foundation
import XCTest
@testable import PatchCore

final class GISMusicPruningTests: XCTestCase {
    let owner = "Lcom/zvuk/playersdk/core/pkg/ai0;"
    func testOnlyEmptyInterfaceAndExternalReferenceProtection() throws {
        let source = ".class public interface abstract \(owner)\n.super Ljava/lang/Object;\n"
        XCTAssertTrue(GISMusicPruning.emptyMarker(source, owner: owner))
        XCTAssertFalse(GISMusicPruning.emptyMarker(source + ".field public x:I\n", owner: owner))
        XCTAssertFalse(GISMusicPruning.emptyMarker(source + ".implements Lfoo/A;\n", owner: owner))
        var scan = GISMusicPruning.Scan()
        let url = URL(fileURLWithPath: "/tmp/fixture")
        try scan.add(source: source, url: url, expectedOwner: owner)
        XCTAssertTrue(scan.protected.isEmpty)
        let external = ".class public Lapp/A;\nconst-string v0, \"com.zvuk.playersdk.core.pkg.ai0\"\n"
        try scan.add(source: external, url: url, expectedOwner: "Lapp/A;")
        XCTAssertTrue(scan.protected.contains(owner))
        XCTAssertThrowsError(try scan.add(source: source, url: url, expectedOwner: owner))
    }

    func testFinalDexMustContainExactlyRemainingClassesAndNoRemovedTypes() throws {
        let original = GISMusicPruning.Snapshot(classes: [owner,"Lapp/A;"], types: [owner,"Lapp/A;"])
        let good = GISMusicPruning.Snapshot(classes: ["Lapp/A;"], types: ["Lapp/A;"])
        XCTAssertNoThrow(try GISMusicPruning.verify(good, original: original, removed: [owner]))
        XCTAssertThrowsError(try GISMusicPruning.verify(original, original: original, removed: [owner]))
        let dangling = GISMusicPruning.Snapshot(classes: ["Lapp/A;"], types: [owner,"Lapp/A;"])
        XCTAssertThrowsError(try GISMusicPruning.verify(dangling, original: original, removed: [owner]))
        XCTAssertThrowsError(try GISMusicPruning.verify(good, original: original, removed: ["Lapp/A;"]))
        XCTAssertThrowsError(try GISMusicPruning.verify(.init(), original: original, removed: [owner]))
    }
}
