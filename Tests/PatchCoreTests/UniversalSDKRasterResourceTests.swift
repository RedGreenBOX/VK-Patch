import Foundation
import XCTest
@testable import PatchCore
final class UniversalSDKRasterResourceTests:XCTestCase {
    private func be(_ n:UInt32) -> [UInt8] {
        [UInt8(truncatingIfNeeded:n>>24),UInt8(truncatingIfNeeded:n>>16),UInt8(truncatingIfNeeded:n>>8),UInt8(truncatingIfNeeded:n)]
    }
    private func chunk(_ kind:String,_ payload:[UInt8]) -> Data {
        let body = Data(Array(kind.utf8)+payload)
        return Data(be(UInt32(payload.count)))+body+Data(be(UniversalSDKRasterResource.crc(body,0..<body.count)))
    }
    private func fixture(_ width:UInt32 = 1,extra:Data = Data()) -> Data {
        Data([137,80,78,71,13,10,26,10])+chunk("IHDR",be(width)+be(1)+[8,6,0,0,0])+extra+chunk("IDAT",[1])+chunk("IEND",[])
    }
    func testPNGContainerGates() {
        let bytes = fixture()
        XCTAssertTrue(UniversalSDKRasterResource.png(bytes)) // Container only, not a decodable pixel stream.
        XCTAssertFalse(UniversalSDKRasterResource.png(fixture(4097)))
        XCTAssertFalse(UniversalSDKRasterResource.png(fixture(extra:chunk("tEXt",[1,2]))))
        XCTAssertFalse(UniversalSDKRasterResource.png(bytes+Data([0])))
        var changed = bytes; changed[20] ^= 1
        XCTAssertFalse(UniversalSDKRasterResource.png(changed))
        XCTAssertFalse(UniversalSDKRasterResource.validate(bytes,path:"res/drawable/bad.webp"))
        XCTAssertEqual(UniversalSDKRasterResource.crc(Data("123456789".utf8),0..<9),0xcbf43926)
    }
    func testNinePatchBoundsAndOffsets() {
        func le(_ value:UInt32) -> [UInt8] { Array(be(value).reversed()) }
        var patch = Data([0,2,2,1]+le(32)+le(40))
        patch += Data(be(0)+be(0)+be(0)+be(0)+le(48))
        patch += Data(be(0)+be(1)+be(0)+be(1)+be(1))
        XCTAssertTrue(UniversalSDKRasterResource.ninePatch(patch,width:1,height:1))
        XCTAssertTrue(UniversalSDKRasterResource.png(fixture(extra:chunk("npTc",Array(patch)))))
        var changed = patch; changed[4] = 31
        XCTAssertFalse(UniversalSDKRasterResource.ninePatch(changed,width:1,height:1))
        changed = patch; changed[39] = 2
        XCTAssertFalse(UniversalSDKRasterResource.ninePatch(changed,width:1,height:1))
        XCTAssertFalse(UniversalSDKRasterResource.ninePatch(patch+Data([0]),width:1,height:1))
    }
    func testExtendedWebP() {
        let header:[UInt8] = [0,0,0,0,0,0,0,0,0,0]
        let payload = Array("VP8X".utf8)+[10,0,0,0]+header+Array("VP8L".utf8)+[6,0,0,0,0x2f,0,0,0,0,0]
        let bytes = Data(Array("RIFF".utf8)+[36,0,0,0]+Array("WEBP".utf8)+payload)
        XCTAssertTrue(UniversalSDKRasterResource.webp(bytes))
        var changed = bytes; changed[20] = 2
        XCTAssertFalse(UniversalSDKRasterResource.webp(changed))
        changed = bytes; changed[24] = 1
        XCTAssertFalse(UniversalSDKRasterResource.webp(changed))
        XCTAssertFalse(UniversalSDKRasterResource.webp(bytes+Data([0])))
    }
    func testBaselineJPEGStructure() {
        func segment(_ marker:UInt8,_ payload:[UInt8]) -> Data {
            let n = payload.count+2
            return Data([0xff,marker,UInt8(n>>8),UInt8(n&255)]+payload)
        }
        var bytes = Data([0xff,0xd8])
        bytes += segment(0xdb,[0]+Array(repeating:1,count:64))
        bytes += segment(0xc0,[8,0,1,0,1,1,1,0x11,0])
        let dc:[UInt8] = [0,1]+Array(repeating:0,count:15)+[0]
        let ac:[UInt8] = [0x10,1]+Array(repeating:0,count:15)+[0]
        bytes += segment(0xc4,dc+ac)
        bytes += segment(0xda,[1,1,0,0,63,0])
        bytes += Data([0x3f,0xff,0xd9])
        XCTAssertTrue(UniversalSDKRasterResource.jpeg(bytes))
        XCTAssertFalse(UniversalSDKRasterResource.jpeg(bytes+Data([0])))
        XCTAssertFalse(UniversalSDKRasterResource.jpeg(Data([0xff,0xd8])+segment(0xe1,[1,2])+bytes.dropFirst(2)))
        XCTAssertFalse(UniversalSDKRasterResource.jpeg(Data(bytes.dropLast())))
    }
    func testWebPContainerGates() {
        // Minimal structural VP8L header. Not a decodable image.
        let bytes = Data(Array("RIFF".utf8)+[18,0,0,0]+Array("WEBPVP8L".utf8)+[6,0,0,0,0x2f,0,0,0,0,0])
        XCTAssertTrue(UniversalSDKRasterResource.webp(bytes))
        XCTAssertFalse(UniversalSDKRasterResource.webp(bytes+Data([0])))
        var changed = bytes; changed[24] = 0x20
        XCTAssertFalse(UniversalSDKRasterResource.webp(changed))
        XCTAssertFalse(UniversalSDKRasterResource.validate(bytes,path:"res/drawable/bad.png"))
    }
}
