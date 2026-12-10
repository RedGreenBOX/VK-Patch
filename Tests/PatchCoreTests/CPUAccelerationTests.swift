import Foundation
import XCTest
import CPatchMapping
import CZlib
@testable import PatchCore

final class CPUAccelerationTests: XCTestCase {
    func testCRC32KnownVectorAndIncrementalReference() {
        let text = Data("123456789".utf8)
        XCTAssertEqual(text.withUnsafeBytes {
            vkpatch_crc32_arm_update(0,$0.bindMemory(to:UInt8.self).baseAddress,$0.count)
        },0xcbf43926)
        var crc: UInt32 = 0
        var reference = crc32(0,nil,0)
        for size in [0,1,7,8,15,64,65539] {
            let data = Data((0..<size).map { UInt8(truncatingIfNeeded:$0*17+3) })
            data.withUnsafeBytes { bytes in
                let base = bytes.bindMemory(to:UInt8.self).baseAddress
                crc = vkpatch_crc32_arm_update(crc,base,bytes.count)
                if bytes.count > 0 { reference = crc32(reference,base,uInt(bytes.count)) }
            }
            XCTAssertEqual(crc,UInt32(truncatingIfNeeded:reference))
        }
    }
}
