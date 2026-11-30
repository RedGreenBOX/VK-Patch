import XCTest
@testable import PatchCore
final class APKComplexColorTests: XCTestCase {
    typealias A = APKVectorDrawable.Attribute
    typealias N = APKVectorDrawable.Node
    func n(_ value: Float) -> A { .init(type:4,value:value.bitPattern,text:nil) }
    func c(_ value: UInt32) -> A { .init(type:0x1c,value:value,text:nil) }
    func i(_ value: UInt32) -> A { .init(type:0x10,value:value,text:nil) }
    func node(_ name: String,_ attrs: [String:A] = [:]) -> N { .init(name:name,attributes:attrs,end:false) }
    func end(_ name: String) -> N { .init(name:name,attributes:[:],end:true) }
    func testLinearGradientAndStops() {
        let root = node("gradient",["startX":n(0),"endX":n(24)])
        let first = node("item",["offset":n(0.25),"color":c(0xffff0000)])
        let last = node("item",["offset":n(0.75),"color":c(0xff0000ff)])
        let nodes = [root,first,end("item"),last,end("item"),end("gradient")]
        guard case .gradient(let gradient)? = APKComplexColor.parse(nodes,resolve:{_ in nil}) else { return XCTFail() }
        XCTAssertEqual(gradient.kind,.linear)
        XCTAssertEqual(gradient.stops.map(\.offset),[0,0.25,0.75,1])
        XCTAssertNil(APKComplexColor.parse([root,last,end("item"),first,end("item"),end("gradient")],resolve:{_ in nil}))
    }
    func testRadialAndTileMode() {
        let attrs: [String:A] = ["type":i(1),"centerX":n(12),"centerY":n(12),"gradientRadius":n(10),
            "startColor":c(0xffffffff),"centerColor":c(0xffeeeeee),"endColor":c(0xff000000)]
        guard case .gradient(let gradient)? = APKComplexColor.parse([node("gradient",attrs),end("gradient")],resolve:{_ in nil}) else { return XCTFail() }
        XCTAssertEqual(gradient.kind,.radial)
        XCTAssertEqual(gradient.stops.count,3)
        var bad = attrs; bad["tileMode"] = i(1)
        XCTAssertNotNil(APKComplexColor.parse([node("gradient",bad),end("gradient")],resolve:{_ in nil}))
        bad["tileMode"] = i(3)
        XCTAssertNil(APKComplexColor.parse([node("gradient",bad),end("gradient")],resolve:{_ in nil}))
        bad = attrs; bad["gradientRadius"] = n(0)
        XCTAssertNil(APKComplexColor.parse([node("gradient",bad),end("gradient")],resolve:{_ in nil}))
    }
    func testSweepAndTiling() {
        let attrs: [String:A] = ["type":i(2),"startColor":c(0xff000000),"endColor":c(0xffffffff)]
        guard case .gradient(let sweep)? = APKComplexColor.parse([node("gradient",attrs),end("gradient")],resolve:{_ in nil}) else { return XCTFail() }
        XCTAssertEqual(APKComplexColor.position(sweep,x:0,y:1),0.25)
        XCTAssertEqual(APKComplexColor.position(sweep,x:0,y:-1),0.75)
        var repeated = APKComplexColor.Gradient(kind:.linear,tile:.repeat,startX:0,startY:0,endX:10,endY:0,radius:0,stops:sweep.stops)
        XCTAssertEqual(APKComplexColor.position(repeated,x:-5,y:0),0.5)
        XCTAssertEqual(APKComplexColor.position(repeated,x:12.5,y:0),0.25)
        repeated.tile = .mirror
        XCTAssertEqual(APKComplexColor.position(repeated,x:12.5,y:0),0.75)
        XCTAssertEqual(APKComplexColor.sample(sweep.stops,at:0.5),0xff808080)
    }
    func testSelectorNeutralStateAndReferences() {
        let pressed = node("item",["state_pressed":.init(type:0x12,value:1,text:nil),"color":c(0xffff0000)])
        let neutral = node("item",["state_pressed":.init(type:0x12,value:0,text:nil),
                                   "color":.init(type:1,value:0x7f010001,text:nil),"alpha":n(0.5)])
        let nodes = [node("selector"),pressed,end("item"),neutral,end("item"),end("selector")]
        XCTAssertEqual(APKComplexColor.parse(nodes,resolve:{_ in .solid(0xff123456)}),.solid(0x80123456))
        XCTAssertNil(APKComplexColor.parse(nodes,resolve:{_ in nil}))
        XCTAssertNil(APKComplexColor.parse([node("selector"),pressed,end("item"),end("selector")],resolve:{_ in nil}))
    }
    #if os(macOS)
    func testGradientVectorFill() {
        let root = node("vector",["viewportWidth":n(24),"viewportHeight":n(24)])
        let path = node("path",["pathData":.init(type:3,value:0,text:"M0 0L24 0L24 24L0 24Z"),
                               "fillColor":.init(type:1,value:0x7f010001,text:nil)])
        let gradient = APKComplexColor.parse([node("gradient",["endX":n(24),"startColor":c(0xffff0000),
                                                              "endColor":c(0xff0000ff)]),end("gradient")],resolve:{_ in nil})
        XCTAssertNotNil(gradient)
        XCTAssertNotNil(APKVectorDrawable.render([root,path,end("path"),end("vector")],resolvePaint:{_ in gradient}))
    }
    #endif
}
