import Foundation
import XCTest
@testable import PatchCore

final class GISMusicGraphTests: XCTestCase {
    func testExternalSitesAndTransitiveRoots() throws {
        var graph = GISMusicGraphScanner.Accumulator()
        for source in [
            ".class public Lapp/A;\ninvoke-static {}, Lcom/zvuk/A;->run()V\nsget v0, Lcom/zvuk/A;->field:I\ninvoke-static {}, Lapp/B;->other(Lcom/zvuk/C;)V",
            ".class public Lcom/zvuk/A;\n.super Lcom/zvuk/B;",
            ".class public Lcom/zvuk/B;\nconst-string v0, \"com.zvuk.C\"",
            ".class public Lcom/zvuk/C;",
            ".class public Lcom/zvuk/D;\n.super Lcom/zvuk/E;",
            ".class public Lcom/zvuk/E;\n.super Lcom/zvuk/D;"
        ] {
            try graph.add(GISMusicGraphScanner.inspect(source))
        }
        let result = graph.finish(expected: 6, expectedSDK: 5, manifest: [], error: nil)
        XCTAssertEqual(result.externalInvokeSites, 1)
        XCTAssertEqual(result.externalFieldSites, 1)
        XCTAssertEqual(result.externalRoots, 2)
        XCTAssertEqual(result.reachable, 3)
        XCTAssertEqual(result.reviewCandidates, 2)
        XCTAssertEqual(result.candidateExamples, ["Lcom/zvuk/D;","Lcom/zvuk/E;"])
        let evidence = GISMusicBinaryAudit.FileEvidence(path: "fixture", sdkClasses: ["Lcom/zvuk/D;"], integrationClasses: [], jniSymbols: [])
        let binary = GISMusicBinaryAudit(nativeScanned: 1, nativeExpected: 1, resourceScanned: 1, resourceExpected: 1,
            nativeEvidence: [evidence], resourceEvidence: [], resourceNames: [], sdkNamedFiles: 0, sdkNamedBytes: 0, error: nil)
        let protected = graph.finish(expected: 6, expectedSDK: 5, manifest: [], error: nil, binary: binary)
        XCTAssertEqual(protected.nativeRoots, 1)
        XCTAssertEqual(protected.reachable, 5)
        XCTAssertEqual(protected.reviewCandidates, 0)
        let incomplete = GISMusicBinaryAudit(nativeScanned: 0, nativeExpected: 1, resourceScanned: 0, resourceExpected: 1,
            nativeEvidence: [], resourceEvidence: [], resourceNames: [], sdkNamedFiles: 0, sdkNamedBytes: 0, error: "fixture failure")
        XCTAssertNil(graph.finish(expected: 6, expectedSDK: 5, manifest: [], error: nil, binary: incomplete).reviewCandidates)
        let rooted = graph.finish(expected: 6, expectedSDK: 5, manifest: ["Lcom/zvuk/D;"], error: nil)
        XCTAssertEqual(rooted.reachable, 5)
        XCTAssertEqual(rooted.reviewCandidates, 0)
        XCTAssertNil(graph.finish(expected: 7, expectedSDK: 5, manifest: [], error: nil).reviewCandidates)
        XCTAssertNil(graph.finish(expected: 6, expectedSDK: 5, manifest: ["Lcom/zvuk/Missing;"], error: nil).reviewCandidates)
        XCTAssertThrowsError(try graph.add(GISMusicGraphScanner.inspect(".class public Lcom/zvuk/A;")))
    }
}
