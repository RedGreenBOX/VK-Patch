import Foundation
import XCTest
@testable import PatchCore

final class GPUByteSearchTests: XCTestCase {
    func testPrefixWordAndCPUReference() {
        XCTAssertNil(GPUByteSearch.word(Data([1,2,3])))
        XCTAssertEqual(GPUByteSearch.word(Data([1,2,3,4,5])),0x04030201)
        XCTAssertEqual(GPUByteSearch.cpu(Data([0,1,2,3,4,0]),patterns:[0x04030201,0x11111111]),1)
    }

    func testHardwareParityWhenAvailable() throws {
        let chunk = GPUByteSearch.chunkBytes
        var data = Data(repeating:0,count:chunk+11)
        data.replaceSubrange(1..<5,with:[1,2,3,4])
        data.replaceSubrange((chunk-2)..<(chunk+2),with:[5,6,7,8])
        data.replaceSubrange((data.count-4)..<data.count,with:[9,10,11,12])
        let patterns: [UInt32] = [0x04030201,0x08070605,0x0c0b0a09,0xffffffff]
        let reference = GPUByteSearch.cpu(data,patterns:patterns)
        XCTAssertEqual(reference,7)
        guard let gpu = GPUByteSearch.gpu(data,patterns:patterns) else { throw XCTSkip("No supported compute device") }
        XCTAssertEqual(gpu,reference)
    }
}
