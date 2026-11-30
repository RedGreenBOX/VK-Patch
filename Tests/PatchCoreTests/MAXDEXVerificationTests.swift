import XCTest
@testable import PatchCore

final class MAXDEXVerificationTests: XCTestCase {
    let key = "Lcom/my/tracker/MyTracker;->flush()V"
    let shared = "Lru/ok/tracer/TracerInitializer;->b(Landroid/content/Context;)Ljava/lang/Object;"
    func method(_ units: Int, stub: Bool = false, flags: Int = 9) -> MAXDEXVerification.Method {
        .init(flags: flags, codeUnits: units, returnVoidOnly: stub)
    }

    func testAllSelectedStubsAndUnselectedDeclarations() throws {
        let originals = Dictionary(uniqueKeysWithValues: MAXDEXVerification.eventIDs.map { ($0, method(12)) })
        let before = MAXDEXVerification.Snapshot(classes: ["Lcom/my/tracker/MyTracker;","Lru/ok/tracer/TracerInitializer;"],
            methods: originals.merging([shared:method(232,flags:17)]) { a,_ in a })
        var after = before
        for id in MAXDEXVerification.eventIDs { after.methods[id] = method(1,stub:true) }
        after.methods[shared] = method(233,flags:17) // assembly width may differ
        let result = try MAXDEXVerification.verify(original: before, rebuilt: after, selected: [.videoMyTracker])
        XCTAssertEqual(result.verifiedVoidStubs,3)
        XCTAssertEqual(result.preservedDeclarations,4)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original:before,rebuilt:before,selected:[.videoMyTracker]))
        XCTAssertThrowsError(try MAXDEXVerification.verify(original:before,rebuilt:after,selected:[]))
        after.methods[shared] = method(1,stub:true,flags:17)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original:before,rebuilt:after,selected:[.videoMyTracker]))
        after.methods.removeValue(forKey:shared)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original:before,rebuilt:after,selected:[.videoMyTracker]))
    }

    func testPartialChangesAreNotMisrepresentedAsVoidStubs() throws {
        let id = try XCTUnwrap(MAX6936Profile.locationRules.first?.id)
        let before = MAXDEXVerification.Snapshot(classes: [MAX6936Profile.configOwner],methods:[id:method(5,flags:1)], setters:[id:.original])
        var after = before
        after.methods[id] = method(6,flags:1)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original:before,rebuilt:after,selected:[.maxTrackerLocation]))
        after.setters[id] = .zeroed
        let result = try MAXDEXVerification.verify(original:before,rebuilt:after,selected:[.maxTrackerLocation])
        XCTAssertEqual(result.selectedMethodTargets,1)
        XCTAssertEqual(result.verifiedVoidStubs,0)
        XCTAssertEqual(result.verifiedPartialSetters,1)
        after.methods[id] = method(6,flags:9)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original:before,rebuilt:after,selected:[.maxTrackerLocation]))
        XCTAssertThrowsError(try MAXDEXVerification.verify(original:before,rebuilt:before,selected:[.maxOneLog]))
    }
}
