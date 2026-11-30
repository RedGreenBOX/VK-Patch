import XCTest
@testable import PatchCore

final class MAXSetterDEXTests: XCTestCase {
    func testExactSourceAndRebuiltFormsWithRenumberedFields() throws {
        XCTAssertEqual(MAXSetterDEX.specs.count,6)
        for (id, spec) in MAXSetterDEX.specs {
            let source: [UInt16] = [0x1054,12,spec.write,42,0x0111]
            let target: [UInt16] = [0x1054,78,0x0212,spec.write,91,0x0111]
            let a = try MAXSetterDEX.classify(id:id,registers:3,incoming:2,outgoing:0,tries:0,words:source) { i in
                i == 12 ? MAXSetterDEX.sourceField : i == 42 ? spec.field : "wrong"
            }
            let b = try MAXSetterDEX.classify(id:id,registers:3,incoming:2,outgoing:0,tries:0,words:target) { i in
                i == 78 ? MAXSetterDEX.sourceField : i == 91 ? spec.field : "wrong"
            }
            XCTAssertEqual(a,.original)
            XCTAssertEqual(b,.zeroed)
            XCTAssertEqual(try MAXSetterDEX.verify(original:[id:a],rebuilt:[id:b],selected:[id]),1)
            XCTAssertThrowsError(try MAXSetterDEX.verify(original:[id:a],rebuilt:[id:a],selected:[id]))
            XCTAssertThrowsError(try MAXSetterDEX.verify(original:[id:a],rebuilt:[id:b],selected:[]))
            XCTAssertThrowsError(try MAXSetterDEX.verify(original:[id:a],rebuilt:[:],selected:[id]))
        }
    }

    func testRejectsWrongLiteralRegisterFieldAndControlFlow() throws {
        let id = try XCTUnwrap(MAX6936Profile.locationRules.first?.id)
        let spec = try XCTUnwrap(MAXSetterDEX.specs[id])
        let correct: [UInt16] = [0x1054,12,0x0212,0x0259,42,0x0111]
        func state(_ words: [UInt16], regs: Int = 3, tries: Int = 0, wrongField: Bool = false) throws -> MAXSetterDEX.State {
            try MAXSetterDEX.classify(id:id,registers:regs,incoming:2,outgoing:0,tries:tries,words:words) { i in
                i == 12 ? MAXSetterDEX.sourceField : i == 42 && !wrongField ? spec.field : "wrong"
            }
        }
        XCTAssertEqual(try state(correct),.zeroed)
        let mutations: [(Int, UInt16)] = [(0,0x2054),(2,0x1212),(2,0x0112),(3,0x025c),(5,0x0011)]
        for (index, replacement) in mutations {
            var changed = correct
            changed[index] = replacement
            XCTAssertEqual(try state(changed),.unsupported)
        }
        XCTAssertEqual(try state(correct,regs:4),.unsupported)
        XCTAssertEqual(try state(correct,tries:1),.unsupported)
        XCTAssertEqual(try state(correct,wrongField:true),.unsupported)
        XCTAssertEqual(try state(correct+[0]),.unsupported)
        XCTAssertEqual(try state([]),.unsupported)
    }
}
