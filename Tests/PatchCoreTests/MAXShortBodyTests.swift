import XCTest
@testable import PatchCore

final class MAXShortBodyTests: XCTestCase {
    func testNormalizesSymbolIndicesAndBranches() throws {
        let a: [UInt16] = [0x0052,1,0x0228,0x0012,0x000f]
        let b: [UInt16] = [0x0052,9,0x0029,3,0x0012,0x000f]
        let x = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:1,tries:0,words:a) { _,_ in "Ltest/A;->value:I" })
        let y = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:1,tries:0,words:b) { _,_ in "Ltest/A;->value:I" })
        XCTAssertEqual(x,y)
        let z = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:1,tries:0,words:b) { _,_ in "Ltest/A;->other:I" })
        XCTAssertNotEqual(x,z)
    }

    func testRejectsNonASCIIStringsPayloadsAndUnsupportedBodies() throws {
        func decode(_ words: [UInt16], registers: Int = 1, incoming: Int = 0, tries: Int = 0) throws -> MAXShortBody.Body? {
            try MAXShortBody.decode(registers:registers,incoming:incoming,tries:tries,words:words) { _,_ in "Ltest/A;" }
        }
        XCTAssertNotNil(try decode([0x000e],registers:0))
        XCTAssertNotNil(try decode([0x001a,1,0x000e]))
        XCTAssertNil(try MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x001a,1,0x000e]) { _,_ in "не ASCII" })
        XCTAssertNil(try decode([0x0100]))
        XCTAssertNil(try decode([0x000e],tries:1))
        XCTAssertNil(try decode([0x000e],registers:0,incoming:1))
        XCTAssertNil(try decode(Array(repeating:0,count:513)))
        XCTAssertNil(try MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x001c,1,0x0011]) { _,_ in "Ltest/非;" })
    }

    func testEquivalentMoveConstAndWideEncodings() throws {
        func body(_ words: [UInt16], registers: Int = 4) throws -> MAXShortBody.Body {
            try XCTUnwrap(MAXShortBody.decode(registers:registers,incoming:0,tries:0,words:words) { _,_ in "" })
        }
        XCTAssertEqual(try body([0x2101,0x000e]), try body([0x0102,2,0x000e]))
        XCTAssertEqual(try body([0x2101,0x000e]), try body([0x0003,1,2,0x000e]))
        XCTAssertEqual(try body([0xf012,0x000f]), try body([0x0013,0xffff,0x000f]))
        XCTAssertEqual(try body([0x0015,0x8000,0x000f]), try body([0x0014,0,0x8000,0x000f]))
        XCTAssertEqual(try body([0x0016,0xffff,0x0010]), try body([0x0018,0xffff,0xffff,0xffff,0xffff,0x0010]))
        XCTAssertEqual(try body([0x0019,0x8000,0x0010]), try body([0x0018,0,0,0,0x8000,0x0010]))
        XCTAssertNotEqual(try body([0x1012,0x000f]), try body([0x2012,0x000f]))
        XCTAssertNil(try MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x0016,1,0x0010]) { _,_ in "" })
    }

    func testInvokeRangeAndStringReferences() throws {
        func body(_ words: [UInt16], value: String) throws -> MAXShortBody.Body {
            try XCTUnwrap(MAXShortBody.decode(registers:4,incoming:0,tries:0,words:words) { _,_ in value })
        }
        let method = "Ltest/A;->f(I)V"
        XCTAssertEqual(try body([0x206e,1,0x0021,0x000e],value:method),
                       try body([0x0274,9,1,0x000e],value:method))
        XCTAssertNotEqual(try body([0x206e,1,0x0021,0x000e],value:method),
                          try body([0x0274,9,0,0x000e],value:method))
        XCTAssertEqual(try body([0x001a,1,0x000e],value:"a b"),
                       try body([0x001b,1,1,0x000e],value:"a b"))
        XCTAssertNotEqual(try body([0x001a,1,0x000e],value:"a b"),
                          try body([0x001b,1,1,0x000e],value:"a  b"))
        XCTAssertNotNil(try body([0x001a,1,0x000e],value:""))
        XCTAssertNil(try MAXShortBody.decode(registers:2,incoming:0,tries:0,words:[0x0274,1,1,0x000e]) { _,_ in method })
    }

    func testLongerBodiesAndArrayEncodings() throws {
        func body(_ words: [UInt16], value: String = "[I") throws -> MAXShortBody.Body? {
            try MAXShortBody.decode(registers:4,incoming:0,tries:0,words:words) { _,_ in value }
        }
        XCTAssertNotNil(try body(Array(repeating:0,count:127) + [0x000e]))
        XCTAssertNotNil(try body(Array(repeating:0,count:511) + [0x000e]))
        XCTAssertNil(try body(Array(repeating:0,count:512) + [0x000e]))
        XCTAssertNotNil(try body([0x1021,0x000f]))
        XCTAssertNil(try body([0x5021,0x000f]))
        let normal = try XCTUnwrap(body([0x2024,1,0x0021,0x000c,0x0011]))
        let ranged = try XCTUnwrap(body([0x0225,9,1,0x000c,0x0011]))
        XCTAssertEqual(normal,ranged)
        XCTAssertNotEqual(normal,try body([0x0225,9,0,0x000c,0x0011]))
        XCTAssertNil(try body([0x2024,1,0x0021,0x000c,0x0011],value:"Ltest/A;"))
        XCTAssertNil(try MAXPartialDEX.decode(registers:4,incoming:1,tries:0,
            words:[0x1021,0x000f]) { _,_ in "" })
    }

    func testExpandedRegisterBoundsAndArithmeticEncodings() throws {
        func body(_ words: [UInt16], registers: Int = 8) throws -> MAXShortBody.Body? {
            try MAXShortBody.decode(registers:registers,incoming:0,tries:0,words:words) { _,_ in "" }
        }
        XCTAssertNotNil(try body([0xff13,1,0x000e],registers:256))
        XCTAssertNil(try body([0xff13,1,0x000e],registers:255))
        XCTAssertNil(try body([0x000e],registers:257))
        XCTAssertEqual(try body([0x2190,0x0301,0x000e],registers:64)?.ops.first?.words,[0x90,0x21,1,3])
        XCTAssertEqual(try body([0x0190,0x0201,0x000e]),try body([0x21b0,0x000e]))
        XCTAssertNotEqual(try body([0x0191,0x0102,0x000e]),try body([0x21b1,0x000e]))
        XCTAssertEqual(try body([0x019b,0x0301,0x000e]),try body([0x31bb,0x000e]))
        XCTAssertNil(try body([0x71bb,0x000e]))
        XCTAssertNotNil(try body([0x71c3,0x000e])) // long shift uses a narrow right operand
    }

    func testCompactEncodingDistinguishesAllOptionalAndStructuredValues() {
        typealias Body = MAXShortBody.Body
        typealias Op = MAXPartialDEX.Op
        let plain = Op(words:[0x1a])
        func make(_ op: Op, registers: Int = 1, incoming: Int = 0,
                  regions: [MAXExceptionDEX.Region] = []) -> Body {
            .init(registers:registers,incoming:incoming,ops:[op],exceptionRegions:regions)
        }
        let base = make(plain)
        XCTAssertEqual(MAXShortBody.encode(base),MAXShortBody.encode(base))
        let variants = [
            make(.init(words:[0x1a],reference:"")),
            make(.init(words:[0x1a],branch:0)),
            make(.init(words:[0x1a],payload:[0,-1])),
            make(.init(words:[0x1a,0])),
            make(plain,registers:2),
            make(plain,incoming:1),
            make(plain,regions:[.init(start:0,end:1,handlers:[.init(type:nil,target:0)])]),
            make(plain,regions:[.init(start:0,end:1,handlers:[.init(type:"Ljava/lang/Exception;",target:0)])])
        ]
        let encodings = variants.map(MAXShortBody.encode)
        XCTAssertEqual(Set(encodings + [MAXShortBody.encode(base)]).count,variants.count+1)
    }

    func testCoverageAndDifferencesAreReportedSeparately() throws {
        let a = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x0012,0x000f]) { _,_ in "" })
        let b = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x1012,0x000f]) { _,_ in "" })
        var source = MAXShortBody.Inventory(), candidate = MAXShortBody.Inventory()
        try source.add("same",a); try source.add("changed",a); try source.add("missing",a)
        try candidate.add("same",a); try candidate.add("changed",b); try candidate.add("new",a)
        let result = MAXShortBody.compare(original:source,rebuilt:candidate,originalCodeMethods:10)
        XCTAssertEqual(result.originalCaptured,3)
        XCTAssertEqual(result.compared,2)
        XCTAssertEqual(result.equal,1)
        XCTAssertEqual(result.different,1)
        XCTAssertEqual(result.unavailable,1)
        XCTAssertEqual(result.candidateOnly,1)
        XCTAssertFalse(result.budgetLimited)
        XCTAssertGreaterThan(result.originalEncodedBytes ?? 0,0)
        XCTAssertEqual(result.originalEncodedBytes,source.encodedBytes)
        XCTAssertThrowsError(try source.add("same",b))
    }
}
