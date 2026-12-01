import XCTest
@testable import PatchCore
final class UniversalSDKDEXReviewTests:XCTestCase {
    func testMultiDEXIDsAndClassInventory() {
        var a = UniversalSDKDEXReview.FileInventory(), b = UniversalSDKDEXReview.FileInventory()
        a.classes = ["Lsdk/A;"]; a.types = ["Lsdk/A;"]; a.methods = ["Lsdk/A;->event"]
        b.classes = ["Lapp/Main;"]; b.types = ["Lsdk/A;"]; b.methods = ["Lsdk/A;->event"]; b.fields = ["Lsdk/A;->flag"]
        let result = UniversalSDKDEXReview.summarize(["classes.dex":a,"classes2.dex":b],
            expected:["Lsdk/A;","Lapp/Main;"],batches:[["Lsdk/A;"]])
        XCTAssertTrue(result.complete)
        XCTAssertEqual(result.groups.first?.typeIDs,2)
        XCTAssertEqual(result.groups.first?.methodIDs,2)
        XCTAssertEqual(result.groups.first?.crossDEXTypes,1)
        XCTAssertEqual(result.groups.first?.crossDEXMethods,1)
        XCTAssertEqual(result.groups.first?.crossDEXFields,1)
    }
    func testMismatchDuplicateAndUnknownGroup() {
        var a = UniversalSDKDEXReview.FileInventory()
        a.classes = ["Lsdk/A;"]
        XCTAssertFalse(UniversalSDKDEXReview.summarize(["a":a],expected:["Lsdk/B;"],batches:[]).complete)
        XCTAssertFalse(UniversalSDKDEXReview.summarize(["a":a,"b":a],expected:["Lsdk/A;"],batches:[]).complete)
        XCTAssertFalse(UniversalSDKDEXReview.summarize(["a":a],expected:["Lsdk/A;"],batches:[["Lsdk/B;"]]).complete)
    }
}
