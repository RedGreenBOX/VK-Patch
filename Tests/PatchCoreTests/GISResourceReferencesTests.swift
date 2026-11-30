import Foundation
import XCTest
@testable import PatchCore

final class GISResourceReferencesTests: XCTestCase {
    let a: UInt32 = 0x7f010012
    let b: UInt32 = 0x7f010013
    func testUnalignedDexNumericMatches() {
        let data = Data([0,0x12,0,1,0x7f,0x13,0,1,0x7f,0xff])
        XCTAssertEqual(GISResourceReferences.numericMatches(data, candidates: [a,b]), [a,b])
        XCTAssertTrue(GISResourceReferences.numericMatches(Data([1,2]), candidates: [a]).isEmpty)
    }

    func testBinaryXMLTypedReferencesAndMalformedChunk() throws {
        func h(_ n: Int) -> [UInt8] { [UInt8(truncatingIfNeeded:n),UInt8(truncatingIfNeeded:n>>8)] }
        func w(_ n: Int) -> [UInt8] { h(n)+h(n>>16) }
        func chunk(_ kind: Int,_ header: Int,_ body: [UInt8]) -> [UInt8] { h(kind)+h(header)+w(body.count+8)+body }
        let pool = chunk(1,28,Array(repeating:0,count:20))
        let map = chunk(0x180,8,w(Int(a)))
        let node = w(1)+w(0xffffffff)
        var attr: [UInt8] = w(0xffffffff)
        attr += w(0)
        attr += w(0xffffffff)
        attr += h(8)
        attr += [0,1]
        attr += w(Int(b))
        var startBody = node
        startBody += w(0xffffffff)
        startBody += w(0)
        for value in [20, 20, 1, 0, 0, 0] { startBody += h(value) }
        startBody += attr
        let start = chunk(0x102, 16, startBody)
        var textBody = node
        for _ in 0..<3 { textBody += w(0) }
        let text = chunk(0x104,16,textBody)
        var endBody = node
        endBody += w(0xffffffff)
        endBody += w(0)
        let end = chunk(0x103,16,endBody)
        var body = pool
        body += map
        body += start
        let incomplete = Data(chunk(3,8,body))
        body += text
        body += end
        let data = Data(chunk(3,8,body))
        XCTAssertEqual(try GISResourceReferences.binaryXML(data,candidates:[a,b]),[a,b])
        XCTAssertThrowsError(try GISResourceReferences.binaryXML(Data(data.dropLast()),candidates:[a,b]))
        XCTAssertThrowsError(try GISResourceReferences.binaryXML(incomplete,candidates:[a,b]))
    }
}
