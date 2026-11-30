import XCTest
@testable import PatchCore

final class MAXPartialDEXTests: XCTestCase {
    func testCoverageAndAllExpectedEdits() throws {
        XCTAssertEqual(MAXPartialDEX.specs.count,4)
        XCTAssertEqual(Set(MAXPartialDEX.specs.keys).union(MAXSetterDEX.specs.keys).union(MAXDEXVerification.stubIDs),MAXDEXVerification.targetIDs)
        for (id,spec) in MAXPartialDEX.specs {
            // Synthetic body for the verifier. Decoder exercised separately.
            let prefix = MAXPartialDEX.Op(words:[0x0012])
            let suffix = MAXPartialDEX.Op(words:[0x000e])
            var before = MAXPartialDEX.Body(registers:spec.registers,incoming:1,tries:spec.tries,
                offsets:[0,spec.offset]+(spec.expected.count == 2 ? [spec.offset+1] : [])+[spec.units-1],
                units:spec.units,ops:[prefix]+spec.expected+[suffix])
            var after = MAXPartialDEX.Body(registers:spec.registers,incoming:1,tries:spec.tries,
                offsets:before.offsets,units:spec.units,ops:[prefix]+spec.replacement+[suffix])
            before.exceptionRegions = (0..<spec.tries).map { _ in
                .init(start: 0, end: 1, handlers: [.init(type: nil, target: 1)])
            }
            after.exceptionRegions = before.exceptionRegions
            XCTAssertEqual(try MAXPartialDEX.verify(original:[id:before],rebuilt:[id:after],selected:[id]),1)
            XCTAssertThrowsError(try MAXPartialDEX.verify(original:[id:before],rebuilt:[id:before],selected:[id]))
            XCTAssertThrowsError(try MAXPartialDEX.verify(original:[id:before],rebuilt:[id:after],selected:[]))
            XCTAssertThrowsError(try MAXPartialDEX.verify(original:[id:before],rebuilt:[:],selected:[id]))
            var changedHandler = after
            if !changedHandler.exceptionRegions.isEmpty {
                changedHandler.exceptionRegions[0] = .init(start: 0, end: 1, handlers: [.init(type: nil, target: 0)])
                XCTAssertThrowsError(try MAXPartialDEX.verify(original:[id:before],rebuilt:[id:changedHandler],selected:[id]))
            }
            let wrong = MAXPartialDEX.Body(registers:spec.registers,incoming:1,tries:spec.tries,
                offsets:after.offsets,units:after.units,ops:[.init(words:[0x1012])]+spec.replacement+[suffix])
            XCTAssertThrowsError(try MAXPartialDEX.verify(original:[id:before],rebuilt:[id:wrong],selected:[id]))
        }
    }

    func testDecoderNormalizesJumboReferencesAndBranches() throws {
        let a: [UInt16] = [0x001a,1,0x0038,3,0x0012,0x000e]
        let b: [UInt16] = [0x001b,0,1,0x0038,3,0x0012,0x000e]
        let x = try XCTUnwrap(MAXPartialDEX.decode(registers:2,incoming:1,tries:0,words:a) { _,_ in "same" })
        let y = try XCTUnwrap(MAXPartialDEX.decode(registers:2,incoming:1,tries:0,words:b) { _,_ in "same" })
        XCTAssertEqual(x.ops,y.ops)
        XCTAssertEqual(x.ops[1].branch,3)
        XCTAssertNil(try MAXPartialDEX.decode(registers:2,incoming:1,tries:0,words:[0x0038,1,0x000e]) { _,_ in "" })
        XCTAssertNil(try MAXPartialDEX.decode(registers:2,incoming:1,tries:0,words:[0x0100]) { _,_ in "" })
        XCTAssertNil(try MAXPartialDEX.decode(registers:2,incoming:1,tries:0,words:[0x006e]) { _,_ in "" })
    }
}
