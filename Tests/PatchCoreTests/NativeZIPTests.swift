import Foundation
import XCTest
@testable import PatchCore

final class NativeZIPTests: XCTestCase {
    private struct Fixture {
        let name: String
        let payload: Data
        let size: UInt32
        let crc: UInt32
        var method: UInt16 = 0
        var descriptor = false
        var badLocalName = false
    }

    // Independent ZIP32 fixture, optionally using the streaming descriptor.
    private func archive(name: String = "res/a[1].png", payload: Data,
                         size: UInt32, crc: UInt32, method: UInt16,
                         descriptor: Bool = false, badLocalName: Bool = false,
                         duplicate: Bool = false) throws -> URL {
        let fixture = Fixture(name: name, payload: payload, size: size, crc: crc,
                              method: method, descriptor: descriptor, badLocalName: badLocalName)
        return try archive(duplicate ? [fixture, fixture] : [fixture])
    }

    private func archive(_ fixtures: [Fixture]) throws -> URL {
        func u16(_ n: UInt16) -> Data {
            Data([UInt8(truncatingIfNeeded:n), UInt8(truncatingIfNeeded:n >> 8)])
        }
        func u32(_ n: UInt32) -> Data {
            u16(UInt16(truncatingIfNeeded:n)) + u16(UInt16(truncatingIfNeeded:n >> 16))
        }
        var local = Data(), central = Data()
        for item in fixtures {
            let bytes = Data(item.name.utf8)
            let flags: UInt16 = item.descriptor ? 8 : 0
            let compressed = UInt32(item.payload.count), localOffset = UInt32(local.count)
            local += u32(0x04034b50) + u16(20) + u16(flags) + u16(item.method) + u32(0)
            local += u32(item.descriptor ? 0 : item.crc) + u32(item.descriptor ? 0 : compressed)
            local += u32(item.descriptor ? 0 : item.size) + u16(UInt16(bytes.count)) + u16(0)
            local += item.badLocalName ? Data(repeating: 65, count: bytes.count) : bytes
            local += item.payload
            if item.descriptor { local += u32(0x08074b50) + u32(item.crc) + u32(compressed) + u32(item.size) }
            central += u32(0x02014b50) + u16(20) + u16(20)
            central += u16(flags) + u16(item.method) + u32(0)
            central += u32(item.crc) + u32(compressed) + u32(item.size)
            central += u16(UInt16(bytes.count)) + u16(0) + u16(0)
            central += u16(0) + u16(0) + u32(0) + u32(localOffset)
            central += bytes
        }
        let offset = UInt32(local.count)
        let count = UInt16(fixtures.count)
        var end = u32(0x06054b50) + u16(0) + u16(0) + u16(count) + u16(count)
        end += u32(UInt32(central.count)) + u32(offset) + u16(0)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".apk")
        try (local + central + end).write(to:url)
        return url
    }

    private func read(_ url: URL, name: String = "res/a[1].png", limit: UInt64 = 200_000, exactSize: UInt64? = nil) throws -> Data {
        var result = Data()
        try APKEntryStream.extract(url, name:name, limit:limit, exactSize:exactSize) { block in
            XCTAssertLessThanOrEqual(block.count,APKEntryStream.blockSize)
            result += block
        }
        return result
    }

    func testStoredAndLiteralName() throws {
        let data = Data("hello".utf8)
        let url = try archive(payload:data,size:5,crc:0x3610a686,method:0)
        defer { try? FileManager.default.removeItem(at:url) }
        XCTAssertEqual(try read(url,exactSize:5),data)
        XCTAssertThrowsError(try read(url,name:"res/a1.png"))
        XCTAssertThrowsError(try read(url,limit:4))
        XCTAssertThrowsError(try read(url,exactSize:4))
    }

    func testDeflateAndDataDescriptor() throws {
        let payload = Data(base64Encoded:"y0jNyckHAA==")!
        let url = try archive(payload:payload,size:5,crc:0x3610a686,method:8,descriptor:true)
        defer { try? FileManager.default.removeItem(at:url) }
        XCTAssertEqual(try read(url),Data("hello".utf8))
    }

    func testDeflateAcrossOutputBlocks() throws {
        let payload = Data(base64Encoded:"7cFBAQAwCACh2ufSa4n9gAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAOA8AAAAAAAAAAAAAAAAAAAAAAICvFg==")!
        let url = try archive(payload:payload,size:150_000,crc:0xe7d4acf5,method:8)
        defer { try? FileManager.default.removeItem(at:url) }
        var blocks = [Data]()
        try APKEntryStream.extract(url, name:"res/a[1].png", limit:150_000, exactSize:150_000) { blocks.append($0) }
        let blockSize = APKEntryStream.blockSize
        XCTAssertEqual(blocks, [Data(repeating:120,count:blockSize), Data(repeating:121,count:blockSize),
                                Data(repeating:122,count:150_000 - 2 * blockSize)])
    }

    func testSharedReaderMatchesExactBytesAndSupportsRepeatedReads() throws {
        let composed = "res/café.png", decomposed = "res/cafe\u{301}.png"
        let hello = Data("hello".utf8), world = Data("world".utf8)
        let url = try archive([
            .init(name: composed, payload: Data(base64Encoded: "y0jNyckHAA==")!, size: 5,
                  crc: 0x3610a686, method: 8, descriptor: true),
            .init(name: decomposed, payload: world, size: 5, crc: 0x3a771143)
        ])
        defer { try? FileManager.default.removeItem(at: url) }
        let source = APKEntryStream.Reader(url, names: [composed, decomposed])
        XCTAssertEqual(try source.prefix(name: decomposed, size: 5, count: 5), world)
        XCTAssertEqual(try source.prefix(name: composed, size: 5, count: 5), hello)
        XCTAssertEqual(try source.prefix(name: decomposed, size: 5, count: 5), world)
    }

    func testSharedReaderRejectsBadMembersWithoutLosingOtherEntries() throws {
        let data = Data("hello".utf8)
        let good = Fixture(name: "classes.dex", payload: data, size: 5, crc: 0x3610a686)
        let ambiguous = Fixture(name: "classes2.dex", payload: data, size: 5, crc: 0x3610a686)
        let badCRC = Fixture(name: "classes3.dex", payload: data, size: 5, crc: 0)
        let badHeader = Fixture(name: "classes4.dex", payload: data, size: 5, crc: 0x3610a686, badLocalName: true)
        let fixtures = [good, ambiguous, badCRC, ambiguous, badHeader]
        let url = try archive(fixtures)
        defer { try? FileManager.default.removeItem(at: url) }
        let source = APKEntryStream.Reader(url, names: fixtures.map(\.name))
        for item in [ambiguous, badCRC, badHeader] {
            XCTAssertThrowsError(try source.prefix(name: item.name, size: 5, count: 1))
            XCTAssertEqual(try source.prefix(name: good.name, size: 5, count: 5), data)
        }
    }

    func testCorruptionAndAmbiguityRejected() throws {
        let payload = Data("hello".utf8)
        let compressed = Data(base64Encoded:"y0jNyckHAA==")!
        let fixtures = [
            try archive(payload:payload,size:5,crc:0,method:0),
            try archive(payload:payload,size:5,crc:0x3610a686,method:0,badLocalName:true),
            try archive(payload:payload,size:5,crc:0x3610a686,method:0,duplicate:true),
            try archive(payload:Data(compressed.dropLast()),size:5,crc:0x3610a686,method:8),
            try archive(payload:compressed+Data([0]),size:5,crc:0x3610a686,method:8),
            try archive(payload:compressed,size:4,crc:0x3610a686,method:8)
        ]
        defer { for url in fixtures { try? FileManager.default.removeItem(at:url) } }
        for url in fixtures { XCTAssertThrowsError(try read(url)) }
    }
}
