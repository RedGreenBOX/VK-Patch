import Foundation
import XCTest
@testable import PatchCore

final class SelectiveDEXRebuildTests: XCTestCase {
    private let dex: Set<String> = ["classes.dex", "classes2.dex", "classes21.dex"]
    private func hit(_ file: String, patch: Patch = .music) -> Hit {
        Hit(patch: patch, file: file, target: "test", ruleID: "test")
    }

    func testOnlyAppliedPartitionsAreRebuilt() throws {
        XCTAssertEqual(try SelectiveDEXRebuild.unchanged(dex: dex, hits: [
            hit("smali_classes21/x/A.smali"), hit("smali/x/B.smali", patch: .video)
        ], applied: [.music]), ["classes.dex", "classes2.dex"])
        XCTAssertEqual(try SelectiveDEXRebuild.unchanged(dex: dex, hits: [
            hit("smali/x/B.smali"), hit("smali_classes2/x/B.smali"),
            hit("smali_classes2/x/C.smali")
        ], applied: [.music]), ["classes21.dex"])
    }

    func testManifestOnlyDoesNotReassembleBytecode() throws {
        XCTAssertEqual(try SelectiveDEXRebuild.unchanged(dex: dex,
            hits: [hit("AndroidManifest.xml", patch: .manifestPrivacy)],
            applied: [.manifestPrivacy]), dex)
    }

    func testAmbiguousPathsAndMissingEvidenceAreRejected() {
        for path in ["smali_classes3/x.smali", "smali/../x.smali", "smali//x.smali", "/smali/x.smali", "smali_classes02/x.smali", "smali/x.xml"] {
            XCTAssertThrowsError(try SelectiveDEXRebuild.unchanged(dex: dex, hits: [hit(path)], applied: [.music]), path)
        }
        XCTAssertThrowsError(try SelectiveDEXRebuild.unchanged(dex: dex, hits: [], applied: [.music]))
        XCTAssertThrowsError(try SelectiveDEXRebuild.unchanged(dex: dex,
            hits: [Hit(patch: .music, file: "smali/x.smali", target: "heuristic")], applied: [.music]))
    }
}
