import XCTest
@testable import PatchCore
final class UniversalNativeBufferFlowTests: XCTestCase {
    func testSameBufferAndOverwrite() {
        let function = UniversalNativeCallGraph.Function(start:0x1000,size:24,offset:0)
        let calls: [UniversalNativeGraphAudit.Edge] = [
            .init(caller:0x1000,instruction:0x1004,target:0x2000,importedName:"AAudioStream_read"),
            .init(caller:0x1000,instruction:0x1010,target:0x3000,importedName:"send")
        ]
        let words: [UInt32] = [0xaa1303e1,0x94000000,0xaa1303e1,0xd503201f,0x94000000,0xd65f03c0]
        var audit = UniversalNativeBufferAudit()
        UniversalNativeBufferFlow.inspect(function:function,calls:calls,word:{words[$0/4]},audit:&audit)
        XCTAssertEqual(audit.candidates,1)
        XCTAssertEqual(audit.findings.first?.preservedRegister,19)
        var changed = words
        changed[3] = 0xaa1403e1
        audit = .init()
        UniversalNativeBufferFlow.inspect(function:function,calls:calls,word:{changed[$0/4]},audit:&audit)
        XCTAssertEqual(audit.candidates,0)
        changed = words; changed[3] = 0x14000001
        audit = .init()
        UniversalNativeBufferFlow.inspect(function:function,calls:calls,word:{changed[$0/4]},audit:&audit)
        XCTAssertEqual(audit.candidates,0)
    }
}
