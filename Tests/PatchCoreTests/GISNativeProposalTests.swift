import Foundation
import XCTest
@testable import PatchCore

final class GISNativeProposalTests: XCTestCase {
    func testBranchReplacementPreservesNewDestination() {
        let original = GISNativePlan.Edit(offset: 0, old: 0x364000c0, new: 0x14000006)
        XCTAssertEqual(GISNativeProposalBuilder.replacement(original: original, candidate: 0x36400200), 0x14000010)
        XCTAssertEqual(GISNativeProposalBuilder.replacement(original: original, candidate: 0x3647ffe0), 0x17ffffff)
        XCTAssertNil(GISNativeProposalBuilder.replacement(original: original, candidate: 0x37400200))
        let bad = GISNativePlan.Edit(offset: 0, old: 0x364000c0, new: 0x14000007)
        XCTAssertNil(GISNativeProposalBuilder.replacement(original: bad, candidate: 0x36400200))
    }

    func testIncompleteAndCollidingGroupsDoNotQualify() throws {
        let plan = try GISNativePlan(.adStories)
        var data = GISNativePlan.bytes(plan.edits[0].old) + GISNativePlan.bytes(plan.edits[1].old)
        let a = GISNativeRelocationMatch(originalOffset: plan.edits[0].offset, offsets: [0], searchLimited: false)
        let b = GISNativeRelocationMatch(originalOffset: plan.edits[1].offset, offsets: [4], searchLimited: false)
        func build(_ matches: [GISNativeRelocationMatch]) throws -> GISNativeProposal {
            try GISNativeProposalBuilder.build(data, sha: "fixture", matches: matches)
        }
        XCTAssertEqual(try build([a]).completeGroups, 0)
        let good = try build([a,b])
        XCTAssertTrue(good.diagnosticOnly)
        XCTAssertEqual(good.resolved, 2)
        XCTAssertEqual(good.expected, 22)
        XCTAssertEqual(good.completeGroups, 1)
        XCTAssertEqual(good.groups[0].changes.map(\.newWord), [0xd503201f,0xd503201f])
        let collision = GISNativeRelocationMatch(originalOffset: b.originalOffset, offsets: [0], searchLimited: false)
        XCTAssertEqual(try build([a,collision]).resolved, 0)
        let ambiguous = GISNativeRelocationMatch(originalOffset: b.originalOffset, offsets: [0,4], searchLimited: false)
        XCTAssertEqual(try build([a,ambiguous]).resolved, 0)
        XCTAssertEqual(try build([a,a,b]).resolved, 1)
        let limited = GISNativeRelocationMatch(originalOffset: b.originalOffset, offsets: [4], searchLimited: true)
        XCTAssertEqual(try build([a,limited]).completeGroups, 0)
        data[0] ^= 1
        XCTAssertEqual(try build([a,b]).completeGroups, 0)
    }
}
