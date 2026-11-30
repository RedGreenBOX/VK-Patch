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

    func testFullInventoryProtectsUnselectedClassesFieldsAndMethods() throws {
        let owner = "Lone/me/Test;"
        let field = owner + "->state:I"
        let ordinary = owner + "->send()V"
        let existingStub = owner + "->empty()V"
        let shape = GISMusicMembers.Shape(flags: 1, superclass: "Ljava/lang/Object;", interfaces: ["Ljava/lang/Runnable;"])
        let before = MAXDEXVerification.Snapshot(classes: [owner],
            methods: [ordinary: method(10), existingStub: method(1, stub: true)],
            fullInventory: true, fields: [field: .init(flags: 2, isStatic: false)],
            shapes: [owner: shape])
        var after = before
        after.methods[ordinary] = method(11)
        let result = try MAXDEXVerification.verify(original: before, rebuilt: after, selected: [])
        XCTAssertEqual(result.preservedClasses, 1)
        XCTAssertEqual(result.preservedFields, 1)
        XCTAssertEqual(result.preservedDeclarations, 2)
        after.methods[ordinary] = method(1, stub: true)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
        after = before; after.fields.removeValue(forKey: field)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
        after = before; after.fields[field] = .init(flags: 10, isStatic: true)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
        after = before; after.shapes[owner] = .init(flags: 1, superclass: "Ljava/lang/Object;", interfaces: [])
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
        after = before; after.shapes[owner] = .init(flags: 1, superclass: "Lother/Base;", interfaces: shape.interfaces)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
        after = before; after.methods.removeValue(forKey: ordinary)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
        after = before; after.shapes = [:]
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
        after = before; after.fullInventory = false
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
    }

    func testFullInventoryAllowsOnlySelectedNewStubs() throws {
        let owner = "Lcom/my/tracker/MyTracker;"
        let methods = Dictionary(uniqueKeysWithValues: MAXDEXVerification.eventIDs.map { ($0, method(12)) })
        let before = MAXDEXVerification.Snapshot(classes: [owner], methods: methods,
            fullInventory: true, shapes: [owner: .init(flags: 1, superclass: "Ljava/lang/Object;", interfaces: [])])
        var after = before
        for id in MAXDEXVerification.eventIDs { after.methods[id] = method(1, stub: true) }
        XCTAssertEqual(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: [.videoMyTracker]).verifiedVoidStubs, 3)
        XCTAssertThrowsError(try MAXDEXVerification.verify(original: before, rebuilt: after, selected: []))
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
