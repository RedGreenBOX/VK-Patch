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

    func testSimpleNoReportBodyAndMetadata() throws {
        let id = PrivacyProfile.metrica + "->reportAnr(Ljava/util/Map;)V"
        func state(_ words:[UInt16], flags:Int = 9, registers:Int = 2,
                   incoming:Int = 1, outgoing:Int = 0, tries:Int = 0,
                   debug:Int = 0, annotations:Int = 0) throws -> BinaryRuleBody.State {
            try BinaryRuleBody.classify(actualID:id,header:.init(flags:flags,registers:registers,
                incoming:incoming,outgoing:outgoing,tries:tries,debugInfo:debug,annotations:annotations),
                words:words) { _ in "Lexample/Target;->accept(Ljava/util/Map;)V" }
        }
        XCTAssertEqual(try state([0x0012,0x000e]),.confirmed)
        XCTAssertEqual(try state([0x000e],registers:1),.alreadyStub)
        XCTAssertEqual(try state([0x000e]),.confirmed)
        XCTAssertEqual(try state([0x0212,0x000e]),.needsSmali)
        XCTAssertEqual(try state([0x0028,0x000e]),.needsSmali)
        XCTAssertEqual(try state([0x000e,0x0000]),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],debug:1),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],annotations:1),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],tries:1),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],flags:0x29),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],incoming:0),.needsSmali)
        XCTAssertEqual(try state([0x1071,0,1,0x000e],outgoing:1),.confirmed)
        XCTAssertEqual(try state([0x0177,0,1,0x000e],outgoing:1),.confirmed)
        XCTAssertEqual(try state([0x2071,0,1,0x000e],outgoing:2),.needsSmali)
        XCTAssertEqual(try state([0x1071,0,2,0x000e],outgoing:1),.needsSmali)
        XCTAssertEqual(try state([0x1071,0,1,0x000e]),.needsSmali)
        XCTAssertEqual(BinaryRuleBody.argumentWidths("Lx;->f(J[D[[JLjava/lang/String;D)V"),[2,1,1,1,2])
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
