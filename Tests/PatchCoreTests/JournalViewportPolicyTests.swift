import Foundation
import XCTest
@testable import PatchCore
final class JournalViewportPolicyTests: XCTestCase {
    func testScrollOnlyOnLiveAppendOrExplicitRequest() {
        func reveal(_ active: Bool, _ follow: Bool, _ selected: Bool, _ appended: Bool, _ resumed: Bool = false, _ jump: Bool = false) -> Bool {
            JournalViewportPolicy.shouldRevealTail(explicitJump: jump, active: active, following: follow,
                                                    hasSelection: selected, appended: appended, resumed: resumed)
        }
        XCTAssertTrue(reveal(true,true,false,true))
        XCTAssertFalse(reveal(false,true,false,true))
        XCTAssertFalse(reveal(true,false,false,true))
        XCTAssertFalse(reveal(true,true,true,true))
        XCTAssertFalse(reveal(true,true,false,false))
        XCTAssertTrue(reveal(true,true,false,false,true))
        XCTAssertTrue(reveal(false,false,false,false,false,true))
    }
    func testAppendVersusReset() {
        var journal = OperationJournal()
        let time = Date(timeIntervalSince1970: 1)
        journal.append("one\ntwo", at: time)
        let prior = journal.lines
        journal.append("three", at: time)
        XCTAssertTrue(JournalViewportPolicy.canAppend(previousCount: prior.count, first: prior.first, last: prior.last, to: journal.lines, sameStyle: true))
        XCTAssertFalse(JournalViewportPolicy.canAppend(previousCount: prior.count, first: prior.first, last: prior.last, to: journal.lines, sameStyle: false))
        XCTAssertFalse(JournalViewportPolicy.canAppend(previousCount: prior.count, first: prior.first, last: prior.last, to: Array(journal.lines.dropFirst()), sameStyle: true))
        var reset = OperationJournal()
        reset.append("one\ntwo", at: Date(timeIntervalSince1970: 2))
        XCTAssertFalse(JournalViewportPolicy.canAppend(previousCount: prior.count, first: prior.first, last: prior.last, to: reset.lines, sameStyle: true))
    }
}
