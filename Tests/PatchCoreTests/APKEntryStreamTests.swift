import Foundation
import XCTest
import CZlib
@testable import PatchCore
final class APKEntryStreamTests:XCTestCase {
    func testExactLimitAndStreaming() throws {
        let blocks = [Data(repeating:1,count:APKEntryStream.blockSize),Data([2,3])]
        var cursor = 0, sizes:[Int] = []
        let size = UInt64(blocks.reduce(0) { $0+$1.count })
        try APKEntryStream.consume(limit:size,exactSize:size,read:{
            guard cursor < blocks.count else { return nil }
            defer { cursor += 1 }
            return blocks[cursor]
        },write:{ sizes.append($0.count) })
        XCTAssertEqual(sizes,[APKEntryStream.blockSize,2])
    }
    func testOverflowAndShortEntry() {
        var delivered = 0
        XCTAssertThrowsError(try APKEntryStream.consume(limit:2,read:{ Data([1,2,3]) },
            write:{ delivered += $0.count }))
        XCTAssertEqual(delivered,0)
        XCTAssertThrowsError(try APKEntryStream.consume(limit:10,exactSize:1,read:{ nil },write:{ _ in }))
        XCTAssertThrowsError(try APKEntryStream.consume(limit:0,exactSize:1,read:{
            XCTFail("Must validate before reading"); return nil
        },write:{ _ in }))
    }
    func testBoundedDiagnosticHeadAndTail() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:url) }
        let text = "BEGIN\n"+String(repeating:"x",count:APKCommandLog.diagnosticBytes*2)+"\nEND"
        try text.write(to:url,atomically:true,encoding:.utf8)
        let result = APKCommandLog.diagnostic(url)
        XCTAssertTrue(result.hasPrefix("BEGIN"))
        XCTAssertTrue(result.hasSuffix("END"))
        XCTAssertLessThan(result.utf8.count,APKCommandLog.diagnosticBytes+256)
    }
    // Build a literal stored ZIP with a correct local and central header.
    // The test damages only its far tail to prove prefix retention never
    // bypasses the whole-entry checksum.
    func testPrefixRequiresFullCRCAndExactLength() throws {
        var payload = Data(repeating:0x5a,count:APKEntryStream.blockSize*2+19)
        payload.replaceSubrange(0..<4,with:[1,2,3,4])
        let crc = payload.withUnsafeBytes { bytes in
            UInt32(truncatingIfNeeded: CZlib.crc32(0,bytes.bindMemory(to:UInt8.self).baseAddress,uInt(bytes.count)))
        }
        let name = Data("classes.dex".utf8)
        var zip = Data()
        func u16(_ n:UInt16) { zip.append(UInt8(truncatingIfNeeded:n)); zip.append(UInt8(truncatingIfNeeded:n>>8)) }
        func u32(_ n:UInt32) { u16(UInt16(truncatingIfNeeded:n)); u16(UInt16(truncatingIfNeeded:n>>16)) }
        let size = UInt32(payload.count)
        u32(0x04034b50); u16(20); u16(0); u16(0); u16(0); u16(0)
        u32(crc); u32(size); u32(size); u16(UInt16(name.count)); u16(0); zip.append(name)
        let dataStart = zip.count
        zip.append(payload)
        let central = UInt32(zip.count)
        u32(0x02014b50); u16(20); u16(20); u16(0); u16(0); u16(0); u16(0)
        u32(crc); u32(size); u32(size); u16(UInt16(name.count)); u16(0); u16(0)
        u16(0); u16(0); u32(0); u32(0); zip.append(name)
        let centralSize = UInt32(zip.count)-central
        u32(0x06054b50); u16(0); u16(0); u16(1); u16(1)
        u32(centralSize); u32(central); u16(0)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".apk")
        defer { try? FileManager.default.removeItem(at:file) }
        try zip.write(to:file)
        var observed = 0
        let header = try APKEntryStream.prefix(file,name:"classes.dex",size:UInt64(size),count:112) { observed += $0.count }
        XCTAssertEqual(header,Data(payload.prefix(112)))
        XCTAssertEqual(observed,payload.count)
        XCTAssertThrowsError(try APKEntryStream.prefix(file,name:"classes.dex",size:UInt64(size)-1,count:112))
        zip[dataStart+payload.count-1] ^= 1
        try zip.write(to:file)
        XCTAssertThrowsError(try APKEntryStream.prefix(file,name:"classes.dex",size:UInt64(size),count:112))
    }

}
