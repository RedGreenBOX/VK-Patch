import XCTest
@testable import PatchCore
final class UniversalNativeIndirectTests: XCTestCase {
    func testAdjacentPointerPatterns() {
        let adr: UInt32 = 0xb0000010 // page 0x2000 from 0x1000
        let load: UInt32 = 0xf9400000 | (28<<10) | (16<<5) | 17
        let call: UInt32 = 0xd63f0220
        XCTAssertEqual(UniversalNativeIndirect.pointer([adr,load],call:call,pc:0x1008),
                       .init(slot:0x20e0,fixedTable:false))
        let add: UInt32 = 0x91000000 | (0x80<<10) | (16<<5) | 16
        XCTAssertEqual(UniversalNativeIndirect.pointer([adr,add,load],call:call,pc:0x100c),
                       .init(slot:0x2160,fixedTable:true))
        XCTAssertNil(UniversalNativeIndirect.pointer([adr,0xd503201f,load],call:call,pc:0x100c))
        XCTAssertNil(UniversalNativeIndirect.pointer([adr,load],call:0xd63f0200,pc:0x1008))
        XCTAssertNil(UniversalNativeIndirect.pointer([adr,load],call:call,pc:4))
        XCTAssertNil(UniversalNativeIndirect.pointer([adr,load],call:0xd61f0220,pc:0x1008))
    }
    func testRegisterNativesShape() {
        let table: UInt32 = 0xf9400008 // LDR x8,[x0]
        let load: UInt32 = 0xf9400000 | (215<<10) | (8<<5) | 9
        XCTAssertTrue(UniversalNativeIndirect.registrationShape([table,load],call:0xd63f0120))
        XCTAssertFalse(UniversalNativeIndirect.registrationShape([table|32,load],call:0xd63f0120))
        XCTAssertFalse(UniversalNativeIndirect.registrationShape([table,load],call:0xd63f0100))
    }
}
