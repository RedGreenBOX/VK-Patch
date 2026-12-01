import XCTest
@testable import PatchCore

final class MAXDEXPayloadTests: XCTestCase {
    private func body(_ words: [UInt16], tries: Int = 0,
                      read: ((MAXPartialDEX.Body) throws -> [MAXExceptionDEX.Region])? = nil) throws -> MAXShortBody.Body? {
        try MAXShortBody.decode(registers:2,incoming:0,tries:tries,words:words,readExceptions:read) { _,_ in "" }
    }
    func testSwitchKeyAndTargetNormalization() throws {
        // switch at 0, fallthrough at 3, case targets 4 and 5, payload at 6.
        let packed: [UInt16] = [0x002b,6,0,0x000e,0x000e,0x000e,0x0100,2,7,0,4,0,5,0]
        let sparse: [UInt16] = [0x002c,6,0,0x000e,0x000e,0x000e,0x0200,2,7,0,8,0,4,0,5,0]
        let a = try XCTUnwrap(body(packed))
        XCTAssertEqual(a,try body(sparse))
        var changed = sparse; changed[10] = 9
        XCTAssertNotEqual(a,try body(changed))
        changed = packed; changed[10] = 5
        XCTAssertNotEqual(a,try body(changed))
        changed = packed; changed[10] = 1
        XCTAssertNil(try body(changed)) // middle of switch instruction
        changed = packed; changed[10] = 6
        XCTAssertNil(try body(changed)) // payload is not an instruction target
        changed = sparse; changed[10] = 7
        XCTAssertNil(try body(changed)) // duplicate keys
        changed = packed; changed[1] = 7
        XCTAssertNil(try body(changed)) // misdirected payload reference
        XCTAssertNil(try body(Array(packed.dropLast())))
        XCTAssertNil(try MAXPartialDEX.decode(registers:2,incoming:1,tries:0,words:packed) { _,_ in "" })
    }

    func testArrayPayloadAndMalformedBounds() throws {
        let data: [UInt16] = [0x0026,4,0,0x000e,0x0300,1,3,0,0x0201,0x0003]
        let a = try XCTUnwrap(body(data))
        var changed = data; changed[9] = 4
        XCTAssertNotEqual(a,try body(changed))
        changed = data; changed[9] = 0x0103
        XCTAssertNil(try body(changed))
        changed = data; changed[6] = 0xffff
        XCTAssertNil(try body(changed))
        changed = data; changed[5] = 3
        XCTAssertNil(try body(changed))
        XCTAssertNil(try body([0x000e,0,0x0300,1,0,0]))
        XCTAssertNil(try body([0x0028,0x000e,0x0300,1,0,0]))
    }

    func testExceptionChangesAndMissingEvidence() throws {
        let words: [UInt16] = [0x0012,0x000e,0x000d,0x000e]
        let raw: [UInt8] = [0,0,0,0,2,0,1,0,1,1,0,2]
        let read: (MAXPartialDEX.Body) throws -> [MAXExceptionDEX.Region] = { decoded in
            try MAXExceptionDEX.parse(raw,body:decoded) { _ in "Ljava/lang/Exception;" }
        }
        let a = try XCTUnwrap(body(words,tries:1,read:read))
        XCTAssertEqual(a.exceptionRegions.count,1)
        XCTAssertNotEqual(a,try body(words,tries:1,read:{ decoded in
            try MAXExceptionDEX.parse(raw,body:decoded) { _ in "Ljava/lang/Throwable;" }
        }))
        XCTAssertNil(try body(words,tries:1))
        XCTAssertNil(try body(words,tries:1,read:{ _ in [] }))
        XCTAssertNil(try body(words,tries:1,read:{ _ in throw PatchError("bad") }))
        XCTAssertNil(try body(words,tries:9,read:read))
    }

    func testExceptionCannotTargetPayload() throws {
        let data: [UInt16] = [0x0026,4,0,0x000e,0x0300,1,1,0,1]
        let raw: [UInt8] = [0,0,0,0,3,0,1,0,1,0,4]
        XCTAssertNil(try body(data,tries:1,read:{ decoded in
            try MAXExceptionDEX.parse(raw,body:decoded) { _ in "" }
        }))
    }
}
