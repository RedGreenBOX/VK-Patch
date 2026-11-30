import XCTest
@testable import PatchCore
final class APKVectorDrawableTests: XCTestCase {
    func testTokenizer() {
        XCTAssertEqual(APKVectorDrawable.tokens("M1e1,-.5L2-3z"),[.command(77),.number(10),.number(-0.5),.command(76),.number(2),.number(-3),.command(122)])
        XCTAssertNil(APKVectorDrawable.tokens("M 1e L 2 3"))
        XCTAssertNil(APKVectorDrawable.tokens("M 1e99 0"))
        XCTAssertNil(APKVectorDrawable.tokens("M 1 2 X"))
    }
    func testPackedColors() {
        XCTAssertEqual(APKVectorDrawable.Attribute(type:0x1e,value:0xf123,text:nil).color,0xff112233)
        XCTAssertEqual(APKVectorDrawable.Attribute(type:0x1f,value:0xabc,text:nil).color,0xffaabbcc)
    }
    #if os(macOS)
    func testPathsAndVectorRendering() {
        XCTAssertNotNil(APKVectorDrawable.path("M1 1L20 1A9 9 0 0 1 20 19Q10 30 1 19Z"))
        XCTAssertNotNil(APKVectorDrawable.path("M0 0 10 10h2v3c1 2 3 4 5 6s2 3 4 5t2 3z"))
        XCTAssertNil(APKVectorDrawable.path("L1 2"))
        XCTAssertNil(APKVectorDrawable.path("M0 0A2 2 0 2 1 4 4"))
        XCTAssertNil(APKVectorDrawable.path("M0 0L1"))
        typealias A = APKVectorDrawable.Attribute
        typealias N = APKVectorDrawable.Node
        let size = A(type:4,value:Float(24).bitPattern,text:nil)
        let root = N(name:"vector",attributes:["viewportWidth":size,"viewportHeight":size],end:false)
        let path = N(name:"path",attributes:["pathData":A(type:3,value:0,text:"M0 0L24 0L24 24L0 24Z"),
            "fillColor":A(type:1,value:0x7f010001,text:nil)],end:false)
        let nodes = [root,path,N(name:"path",attributes:[:],end:true),N(name:"vector",attributes:[:],end:true)]
        XCTAssertNotNil(APKVectorDrawable.render(nodes,resolveColor:{_ in 0xffff0000}))
        XCTAssertNil(APKVectorDrawable.render(nodes,resolveColor:{_ in nil}))
    }
    #endif
}
