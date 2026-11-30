import Foundation
import XCTest
@testable import PatchCore

final class GISMusicGroupPruningTests: XCTestCase {
    let a = "Lcom/zvuk/playersdk/core/pkg/a;"
    let b = "Lcom/zvuk/playersdk/core/pkg/b;"
    let c = "Lcom/zvuk/playersdk/core/pkg/c;"
    let d = "Lcom/zvuk/playersdk/core/pkg/d;"

    func testCyclesAndChainsAreAtomic() throws {
        var p = GISMusicGroupPruning.Planner(candidates: [a,b,c,d])
        p.record(owner: a, refs: [b], protect: false)
        p.record(owner: b, refs: [a,c], protect: false)
        p.record(owner: c, refs: [], protect: false)
        p.record(owner: d, refs: [], protect: false)
        XCTAssertEqual(try p.groups(), [[a,b,c],[d]])
        XCTAssertEqual(try p.groups(maxGroup: 2), [[d]])
        XCTAssertEqual(try p.groups(maxTotal: 2), [[d]])
        p.record(owner: "Lapp/A;", refs: [a], protect: false)
        XCTAssertEqual(try p.groups(), [[d]])
    }

    func testRetainedCallerProtectsWholeReachableChain() throws {
        var p = GISMusicGroupPruning.Planner(candidates: [a,b,c])
        p.record(owner: a, refs: [b], protect: true)
        p.record(owner: b, refs: [c], protect: false)
        p.record(owner: c, refs: [], protect: false)
        XCTAssertTrue(try p.groups().isEmpty)
        p.edges.removeValue(forKey: c)
        XCTAssertThrowsError(try p.groups())
    }

    func testInnerClassAndLiteralsProtected() throws {
        let inner = "Lcom/zvuk/playersdk/core/pkg/a$Inner;"
        let candidates: Set<String> = [a,b,inner]
        var p = GISMusicGroupPruning.Planner(candidates: candidates)
        p.record(owner: a, refs: [], protect: false)
        p.record(owner: inner, refs: [], protect: true)
        p.record(owner: b, refs: [], protect: false)
        XCTAssertEqual(try p.groups(), [[b]])
        let refs = GISMusicGroupPruning.references("com.zvuk.playersdk.core.pkg.a$Inner com/zvuk/playersdk/core/pkg/b", candidates: candidates)
        XCTAssertEqual(refs, candidates)
        XCTAssertTrue(GISMusicGroupPruning.protectedImplementation(".method public native f()V"))
        XCTAssertTrue(GISMusicGroupPruning.protectedImplementation(".method static constructor <clinit>()V"))
        XCTAssertTrue(GISMusicGroupPruning.protectedImplementation("invoke-static {}, Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;"))
        XCTAssertTrue(GISMusicGroupPruning.allowed(inner))
        XCTAssertFalse(GISMusicGroupPruning.allowed("Lcom/zvuk/playersdk/ui/A;"))
    }

    func testFinalVerificationGroupScope() throws {
        let original = GISMusicPruning.Snapshot(classes: [a,b,c], types: [a,b,c])
        let actual = GISMusicPruning.Snapshot(classes: [c], types: [c])
        XCTAssertNoThrow(try GISMusicPruning.verify(actual, original: original, removed: [a,b], grouped: true))
        XCTAssertThrowsError(try GISMusicPruning.verify(actual, original: original, removed: [a,b]))
        XCTAssertThrowsError(try GISMusicPruning.verify(.init(classes: [c], types: [a,c]), original: original, removed: [a,b], grouped: true))
    }
}
