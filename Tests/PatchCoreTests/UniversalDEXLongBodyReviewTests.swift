import Foundation
import XCTest
@testable import PatchCore
final class UniversalDEXLongBodyReviewTests:XCTestCase {
    func testLongBodyOptInOnly() throws {
        let words = Array(repeating:UInt16(0),count:1500)+[0x000e]
        XCTAssertNil(try MAXShortBody.decode(registers:1,incoming:0,tries:0,words:words) { _,_ in "" })
        let body = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:words,
            maxUnits:UniversalDEXBodyReview.maxUnits) { _,_ in "" })
        XCTAssertEqual(body.ops.count,1501)
        let encoded = try XCTUnwrap(UniversalDEXBodyReview.compact(body))
        XCTAssertLessThan(encoded.count,MAXShortBody.encode(body).count)
        XCTAssertEqual(encoded,UniversalDEXBodyReview.compact(body))
        var changed = words; changed[2] = 0x1012
        let other = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:changed,
            maxUnits:UniversalDEXBodyReview.maxUnits) { _,_ in "" })
        XCTAssertNotEqual(encoded,UniversalDEXBodyReview.compact(other))
    }
    func testBudget() {
        var inventory = UniversalDEXBodyReview.Inventory()
        let units = UniversalDEXBodyReview.maxUnits
        for _ in 0..<(UniversalDEXBodyReview.maxAttemptedWords/units) {
            XCTAssertTrue(inventory.reserve(units))
        }
        XCTAssertFalse(inventory.reserve(units))
        XCTAssertTrue(inventory.limited)
        XCTAssertFalse(inventory.reserve(1))
    }
}
