import XCTest
@testable import PatchCore

final class MAXDEXStringTests: XCTestCase {
    func testExactCodeUnitsAndJavaNUL() {
        XCTAssertEqual(MAXDEXString.canonical([0],utf16Length:0),"u16:")
        XCTAssertEqual(MAXDEXString.canonical([0x41,0xc0,0x80,0xd0,0x96,0],utf16Length:3),"u16:004100000416")
        XCTAssertEqual(MAXDEXString.canonical([0xed,0xa0,0xbd,0xed,0xb8,0x80,0],utf16Length:2),"u16:d83dde00")
        XCTAssertEqual(MAXDEXString.canonical([0xed,0xa0,0x80,0],utf16Length:1),"u16:d800")
        XCTAssertEqual(MAXDEXString.canonical([0xef,0xbf,0xbd,0],utf16Length:1),"u16:fffd")
    }

    func testCanonicalEquivalenceDoesNotHideJavaStringDifferences() throws {
        let a = try XCTUnwrap(MAXDEXString.canonical([0xc3,0xa9,0],utf16Length:1))
        let b = try XCTUnwrap(MAXDEXString.canonical([0x65,0xcc,0x81,0],utf16Length:2))
        XCTAssertNotEqual(a,b)
        let x = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,
            words:[0x001a,1,0x0011]) { _,_ in a })
        let y = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,
            words:[0x001b,9,0,0x0011]) { _,_ in b })
        XCTAssertNotEqual(x,y)
        XCTAssertEqual(x,try MAXShortBody.decode(registers:1,incoming:0,tries:0,
            words:[0x001b,9,0,0x0011]) { _,_ in a })
    }

    func testNonZeroBasedSliceMatchesArrayWithoutCopy() {
        let bytes: [UInt8] = [9, 8, 0x41, 0xc0, 0x80, 0xed, 0xa0, 0x80, 0, 7]
        let payload = bytes[2..<9]
        XCTAssertEqual(MAXDEXString.canonical(payload, utf16Length: 3), "u16:00410000d800")
        XCTAssertEqual(MAXDEXString.canonical(payload, utf16Length: 3),
                       MAXDEXString.canonical(Array(payload), utf16Length: 3))
        XCTAssertNil(MAXDEXString.canonical(bytes[2..<8], utf16Length: 3))
        XCTAssertNil(MAXDEXString.canonical(bytes[2..<2], utf16Length: 0))
        bytes.withUnsafeBytes { raw in
            XCTAssertEqual(MAXDEXString.canonical(raw[2..<9], utf16Length: 3), "u16:00410000d800")
        }
    }

    func testMalformedAndOversizedStringsExcluded() {
        for bytes: [UInt8] in [[0xc1,0x81,0],[0xc0,0x81,0],[0xe0,0x80,0x80,0],
                              [0xf0,0x9f,0x98,0x80,0],[0xd0,0],[0x41],[0],[0x41,0x42,0]] {
            XCTAssertNil(MAXDEXString.canonical(bytes,utf16Length:1))
        }
        XCTAssertNil(MAXDEXString.canonical([0],utf16Length:-1))
        XCTAssertNil(MAXDEXString.canonical([0],utf16Length:4097))
        let max = MAXDEXString.canonical(Array(repeating:0x41,count:4096)+[0],utf16Length:4096)
        XCTAssertEqual(max?.utf8.count,MAXDEXString.maxTokenBytes)
    }
}
