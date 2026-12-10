import XCTest
@testable import PatchCore

final class BinaryRuleScannerTests: XCTestCase {
    func testReviewedCatalogIncludesAliases() throws {
        let selected: Set<Patch> = [.telemetry]
        let owners = try XCTUnwrap(Pipeline.selectiveAnalysisOwners(profile: .vk, selected: selected,
            analysis: true, universal: false, split: false))
        let ids = try XCTUnwrap(BinaryRuleScanner.identities(selected: selected, owners: owners))
        let alias = "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/aip;)V"
        XCTAssertEqual(ids[alias], VK62293Aliases.canonical[alias])
        XCTAssertEqual(Set(ids.values), CompatibilityCatalog.expected(.telemetry))
        for (alias, canonical) in PrivacyProfile.aliases where ids[canonical] != nil {
            XCTAssertEqual(ids[alias],canonical,alias)
        }
        XCTAssertNil(BinaryRuleScanner.identities(selected: selected, owners: []))
    }

    func testIncompleteAuditNeverReportsAbsence() {
        var audit = BinaryRuleAudit(expected: ["rule"], expectedPartitions: 2)
        audit.partitions = 1
        XCTAssertFalse(audit.complete)
        XCTAssertTrue(audit.missing.isEmpty)
        audit.partitions = 2
        XCTAssertTrue(audit.complete)
        XCTAssertEqual(audit.missing, ["rule"])
        audit.error = "invalid"
        XCTAssertTrue(audit.missing.isEmpty)
    }

    func testUnsupportedMixedCategoryDoesNotUseReviewedPath() {
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile: .vk, selected: [.telemetry,.music],
            analysis: true, universal: false, split: false))
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile: .vk, selected: [.telemetry],
            analysis: false, universal: false, split: false))
    }
}
