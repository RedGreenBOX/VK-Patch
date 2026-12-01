import XCTest
@testable import PatchCore
final class UniversalSDKCleanupCoordinatorTests:XCTestCase {
    func testWatchedFieldAndSuperReferencesAreNotLimitedToExamples() {
        let owner = "Lio/sentry/Base;"
        var index = UniversalSDKMemberAccess.Index()
        index.watch([owner])
        index.shape(owner,.init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[]))
        index.field(owner+"->value:I",value:.init(flags:1,isStatic:false))
        index.reference(owner+"->value:I",write:false,isStatic:false)
        let audit = index.finish(expected:1,complete:true)
        XCTAssertEqual(audit.referencedWatchedOwners,[owner])
    }
    func testOverlappingGroupsRejectedAndCountersPreserved() {
        let a = "Lio/sentry/Alpha;", b = "Lio/sentry/Beta;"
        var first = UniversalSDKDEXReview.FileInventory()
        first.classes = [a,b]; first.types = [a,b]
        var second = UniversalSDKDEXReview.FileInventory()
        second.methods = [a+"->run()V"]; second.fields = [b+"->value:I"]
        let files = ["classes.dex":first,"classes2.dex":second]
        let result = UniversalSDKDEXReview.summarize(files,expected:[a,b],batches:[[a],[b]])
        XCTAssertTrue(result.complete)
        XCTAssertEqual(result.groups.map(\.crossDEXMethods),[1,0])
        XCTAssertEqual(result.groups.map(\.crossDEXFields),[0,1])
        XCTAssertFalse(UniversalSDKDEXReview.summarize(files,expected:[a,b],batches:[[a],[a,b]]).complete)
    }
    func testSymbolicInvokeProtection() throws {
        let owner = "Lio/sentry/Alpha;"
        var index = UniversalSDKDispatchReview.Index()
        index.watch([owner])
        index.shape(owner,.init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[]))
        try index.body([0x0071,0,0,0x000e],methodCount:1){ _ in owner+"->run()V" }
        let audit = index.finish(expected:1,inventoryComplete:true)
        XCTAssertEqual(audit.watchedOwners,[owner])
        XCTAssertEqual(audit.referencedWatchedOwners,[owner])
    }
}
