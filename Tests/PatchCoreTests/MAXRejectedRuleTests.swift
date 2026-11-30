import Foundation
import XCTest
@testable import PatchCore

final class MAXRejectedRuleTests: XCTestCase {
    let patch = Patch.maxTrackerLocation
    func source(registers: String = ".locals 1", modifiers: String = "public",
                field: String = "f", extra: String = "") -> String {
        let owner = MAX6936Profile.configOwner
        let settings = MAX6936Profile.settingsOwner
        return """
        .class public \(owner)
        .super Ljava/lang/Object;
        .method \(modifiers) setLocationTrackingMode(I)\(owner)
            \(registers)
            iget-object v0, p0, \(owner)->a:\(settings)
            iput p1, v0, \(settings)->\(field):I
            return-object p0
            \(extra)
        .end method
        """
    }
    func testRejectedTargetsAreDiagnosticOnly() throws {
        for (input, reason) in [
            (source(registers: ".locals 2"), "схема регистров"),
            (source(modifiers: "public static"), "тип метода"),
            (source(modifiers: "public synchronized"), "модификаторы"),
            (source(extra: ".locals 1"), "метаданных"),
            (source(field: "other"), "точному шаблону")
        ] {
            let (output, hits) = Engine.transformSmali(input, selected: [patch], file: "test")
            XCTAssertEqual(output, input)
            let diagnostic = try XCTUnwrap(hits.first)
            XCTAssertEqual(hits.count, 1)
            XCTAssertNil(diagnostic.ruleID)
            XCTAssertEqual(diagnostic.rejectedRuleID, MAX6936Profile.locationRules.first?.id)
            XCTAssertTrue(diagnostic.target.contains(reason), diagnostic.target)
            XCTAssertTrue(Engine.transformSmali(input, selected: [patch], file: "test", structuralOnly: true).1.isEmpty)
            let compatibility = CompatibilityCatalog.assess(selected: [patch], hits: [], candidates: hits, profile: .maxMessenger)[0]
            XCTAssertFalse(compatibility.ready)
            XCTAssertEqual(compatibility.matched, 0)
            XCTAssertEqual(compatibility.candidateCount, 1)
        }
    }

    func testMatchedAndRejectedDuplicateBlocksCategory() throws {
        let accepted = Engine.transformSmali(source(), selected: [patch], file: "one").1
        let rejected = Engine.transformSmali(source(field: "other"), selected: [patch], file: "two").1
        XCTAssertEqual(accepted.count, 1)
        XCTAssertNotNil(accepted.first?.ruleID)
        XCTAssertNil(accepted.first?.rejectedRuleID)
        let compatibility = CompatibilityCatalog.assess(selected: [patch], hits: accepted, candidates: rejected, profile: .maxMessenger)[0]
        XCTAssertFalse(compatibility.ready)
        XCTAssertEqual(compatibility.ambiguousRules, accepted.compactMap(\.ruleID))
        XCTAssertEqual(compatibility.matched, 0)
        let unrelated = CompatibilityCatalog.assess(selected: [patch], hits: accepted,
            candidates: [Hit(patch: patch, file: "other", target: "heuristic")], profile: .maxMessenger)[0]
        XCTAssertTrue(unrelated.ready)
    }

    func testOldJSONRemainsReadable() throws {
        let json = #"{"patch":"maxTrackerLocation","file":"a","target":"b"}"#
        let hit = try JSONDecoder().decode(Hit.self, from: Data(json.utf8))
        XCTAssertNil(hit.rejectedRuleID)
        XCTAssertNil(hit.ruleID)
    }
}
