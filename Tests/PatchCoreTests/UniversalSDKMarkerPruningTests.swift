import XCTest
@testable import PatchCore
final class UniversalSDKMarkerPruningTests: XCTestCase {
    let owner = "Lio/sentry/UnusedMarker;"
    func testStrictMarkerAndReferenceGuards() {
        let source = ".class public interface abstract \(owner)\n.super Ljava/lang/Object;\n"
        XCTAssertTrue(UniversalSDKMarkerPruning.isMarker(source,owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.isMarker(source+".method public abstract f()V\n.end method\n",owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.isMarker(source+".field public static x:I\n",owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.isMarker(source+".annotation runtime Lexample/Keep;\n.end annotation\n",owner:owner))
        XCTAssertTrue(UniversalSDKMarkerPruning.mentions("io.sentry.UnusedMarkerHelper",owner:owner))
        XCTAssertTrue(UniversalSDKMarkerPruning.hasDynamic(".method\tpublic native f()V"))
        XCTAssertTrue(UniversalSDKMarkerPruning.hasDynamic("Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;"))
        XCTAssertFalse(UniversalSDKMarkerPruning.hasDynamic(source))
    }
    func testExactDEXSetAndTypeVerification() throws {
        var original = GISMusicPruning.Snapshot()
        original.classes = [owner,"Lexample/Main;"]
        var rebuilt = GISMusicPruning.Snapshot()
        rebuilt.classes = ["Lexample/Main;"]
        rebuilt.types = ["Lexample/Main;"]
        XCTAssertNoThrow(try UniversalSDKMarkerPruning.verify(original:original,rebuilt:rebuilt,removed:[owner]))
        rebuilt.types.insert(owner)
        XCTAssertThrowsError(try UniversalSDKMarkerPruning.verify(original:original,rebuilt:rebuilt,removed:[owner]))
        rebuilt.types.remove(owner)
        rebuilt.classes.insert("Lexample/Unexpected;")
        XCTAssertThrowsError(try UniversalSDKMarkerPruning.verify(original:original,rebuilt:rebuilt,removed:[owner]))
    }
}
