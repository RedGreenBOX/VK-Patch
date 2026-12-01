import XCTest
@testable import PatchCore
final class UniversalSDKDispatchReviewTests:XCTestCase {
    func testInterfaceInheritedAndOverriddenImplementations() throws {
        let iface = "Lexample/Interface;", base = "Lio/sentry/Base;", child = "Lio/sentry/Child;"
        let subclass = "Lio/sentry/Subclass;", other = "Lio/sentry/Other;"
        var index = UniversalSDKDispatchReview.Index()
        index.shape(iface,.init(flags:0x601,superclass:"Ljava/lang/Object;",interfaces:[]))
        index.shape(base,.init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[]))
        index.shape(child,.init(flags:1,superclass:base,interfaces:[iface]))
        index.shape(subclass,.init(flags:1,superclass:child,interfaces:[]))
        index.shape(other,.init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[]))
        index.method(base+"->event(I)V",flags:1)
        index.method(subclass+"->event(I)V",flags:1)
        index.method(child+"->event(I)V",flags:2)
        index.method(child+"->event(J)V",flags:1)
        index.method(other+"->event(I)V",flags:1)
        try index.body([0x2072,0,0,0x000e],methodCount:1){ _ in iface+"->event(I)V" }
        let result = index.finish(expected:5,inventoryComplete:true)
        XCTAssertTrue(result.complete)
        XCTAssertEqual(result.interfaceSites,1)
        XCTAssertEqual(result.sdkDeclarationsReferenced,2)
        XCTAssertEqual(result.targets.first?.examples,[base+"->event(I)V",subclass+"->event(I)V"])
    }
    func testAbstractAndIncompleteCoverage() throws {
        let owner = "Lio/sentry/Abstract;"
        var index = UniversalSDKDispatchReview.Index()
        index.shape(owner,.init(flags:0x401,superclass:"Ljava/lang/Object;",interfaces:[]))
        index.method(owner+"->event()V",flags:0x401)
        try index.body([0x016e,0,0,0x000e],methodCount:1){_ in owner+"->event()V"}
        try index.body([0x006e],methodCount:1){_ in nil}
        let result = index.finish(expected:1,inventoryComplete:true)
        XCTAssertFalse(result.complete)
        XCTAssertEqual(result.targets.first?.possibleSDKDeclarations,1)
        XCTAssertEqual(result.targets.first?.nonAbstractSDKDeclarations,0)
        XCTAssertTrue(index.finish(expected:2,inventoryComplete:true).targets.isEmpty)
    }
}
