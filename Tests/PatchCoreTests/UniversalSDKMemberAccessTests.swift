import XCTest
@testable import PatchCore
final class UniversalSDKMemberAccessTests:XCTestCase {
    func testFieldOpcodesAndPayload() {
        let body = UniversalSDKInvokeReview.decode([0x0052,0,0x005f,1,0x0060,0,0x006d,1,0x000e],methodCount:0,fieldCount:2)
        XCTAssertEqual(body?.fields.map(\.opcode),["iget","iput-short","sget","sput-short"])
        XCTAssertEqual(body?.fields.map(\.write),[false,true,false,true])
        XCTAssertNil(UniversalSDKInvokeReview.decode([0x0052,2],methodCount:0,fieldCount:2))
        XCTAssertEqual(UniversalSDKInvokeReview.decode([0x0100,1,0,0,0x0052,0x006d,0x000e],methodCount:0,fieldCount:1)?.fields.count,0)
    }
    func testInheritedFieldAndNearestSuper() {
        let root = "Lio/sentry/Base;", mid = "Lio/sentry/Middle;", child = "Lexample/Child;"
        var index = UniversalSDKMemberAccess.Index()
        index.shape(root,.init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[]))
        index.shape(mid,.init(flags:1,superclass:root,interfaces:[]))
        index.shape(child,.init(flags:1,superclass:mid,interfaces:[]))
        index.field(root+"->value:I",value:.init(flags:1,isStatic:false))
        index.method(root+"->run()V",flags:1)
        index.method(mid+"->run()V",flags:1)
        index.reference(child+"->value:I",write:false,isStatic:false)
        index.superCall(caller:child+"->run()V",target:root+"->run()V")
        let report = index.finish(expected:3,complete:true)
        XCTAssertTrue(report.complete)
        XCTAssertEqual(report.inheritedSDKFieldSites,1)
        XCTAssertEqual(report.protectedFields,1)
        XCTAssertEqual(report.resolvedSuperSites,1)
        XCTAssertEqual(report.examples.last?.resolved,mid+"->run()V")
        XCTAssertFalse(index.finish(expected:4,complete:true).complete)
    }
    func testInterfaceSuperStaysUnresolved() {
        let iface = "Lio/sentry/Interface;", child = "Lexample/Child;"
        var index = UniversalSDKMemberAccess.Index()
        index.shape(iface,.init(flags:0x601,superclass:"Ljava/lang/Object;",interfaces:[]))
        index.shape(child,.init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[iface]))
        index.superCall(caller:child+"->run()V",target:iface+"->run()V")
        let report = index.finish(expected:2,complete:true)
        XCTAssertEqual(report.resolvedSuperSites,0)
        XCTAssertEqual(report.unresolvedSuperSites,1)
    }
}
