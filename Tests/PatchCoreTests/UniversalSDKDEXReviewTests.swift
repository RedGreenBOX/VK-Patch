import Foundation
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
    func testSharedReadFailureDoesNotRereadDEX() {
        let archive = APKArchive(entries:["classes.dex":.init(size:112,crc:0,method:0),
            "classes2.dex":.init(size:112,crc:0,method:0)],archiveSize:224)
        let session = UniversalSDKDEXReview.ScanSession(archive:archive,expected:["Lsdk/A;"],batches:[])
        session.consume("classes.dex",Data(repeating:0,count:112),shared:true)
        var reads = 0
        let result = session.finish(read:{ _,_ in
            reads += 1; return Data(repeating:0,count:112)
        },progress:{ _,_ in })
        XCTAssertFalse(result.complete)
        XCTAssertNotNil(result.error)
        XCTAssertEqual(result.sharedDEXReads,1)
        XCTAssertEqual(result.separateDEXReads,0)
        XCTAssertEqual(reads,0)
        let again = session.finish(read:{ _,_ in
            XCTFail("Finished session must not read again"); return Data()
        },progress:{ _,_ in XCTFail("Finished session must not repeat progress") })
        XCTAssertEqual(again.error,result.error)
        XCTAssertEqual(again.sharedDEXReads,result.sharedDEXReads)
    }
    func testStandaloneFallbackAndEmptyArchive() {
        let archive = APKArchive(entries:["classes.dex":.init(size:112,crc:0,method:0)],archiveSize:112)
        let session = UniversalSDKDEXReview.ScanSession(archive:archive,expected:["Lsdk/A;"],batches:[])
        var requested:[String] = []
        let result = session.finish(read:{ name,_ in
            requested.append(name); return Data(repeating:0,count:112)
        },progress:{ _,_ in })
        XCTAssertEqual(requested,["classes.dex"])
        XCTAssertEqual(result.sharedDEXReads,0)
        XCTAssertEqual(result.separateDEXReads,1)
        XCTAssertFalse(result.complete)
        let empty = UniversalSDKDEXReview.ScanSession(archive:.init(entries:[:],archiveSize:0),expected:[],batches:[])
        XCTAssertFalse(empty.finish(read:{ _,_ in
            XCTFail("Unexpected DEX read"); return Data()
        },progress:{ _,_ in }).complete)
    }
    func testMismatchDuplicateAndUnknownGroup() {
        var a = UniversalSDKDEXReview.FileInventory()
        a.classes = ["Lsdk/A;"]
        XCTAssertFalse(UniversalSDKDEXReview.summarize(["a":a],expected:["Lsdk/B;"],batches:[]).complete)
        XCTAssertFalse(UniversalSDKDEXReview.summarize(["a":a,"b":a],expected:["Lsdk/A;"],batches:[]).complete)
        XCTAssertFalse(UniversalSDKDEXReview.summarize(["a":a],expected:["Lsdk/A;"],batches:[["Lsdk/B;"]]).complete)
    }
}
