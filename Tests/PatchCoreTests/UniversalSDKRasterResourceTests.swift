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
