import Foundation
import XCTest
@testable import PatchCore

final class GISMusicCleanupTests: XCTestCase {
    private func manifest(duplicate: Bool = false, foreignParent: Bool = false) -> Data {
        let strings = ["manifest","package","ru.dublgis.dgismobile","application","provider","meta-data",
                       "name","value",ManifestPrivacy.uri,"android",GISMusicManifest.provider,
                       GISMusicManifest.initializer,"androidx.startup","other.initializer","service",
                       GISMusicManifest.service,"receiver",GISMusicManifest.receiver,"other.Provider"]
        let none = 0xffffffff
        func h(_ n: Int) -> [UInt8] { [UInt8(truncatingIfNeeded: n),UInt8(truncatingIfNeeded: n >> 8)] }
        func w(_ n: Int) -> [UInt8] { h(n)+h(n >> 16) }
        func chunk(_ k: Int,_ header: Int,_ payload: [UInt8]) -> [UInt8] { h(k)+h(header)+w(payload.count+8)+payload }
        var offsets: [UInt8] = [], bytes: [UInt8] = []
        for string in strings {
            offsets += w(bytes.count)
            bytes += [UInt8(string.utf16.count),UInt8(string.utf8.count)] + Array(string.utf8) + [0]
        }
        while bytes.count % 4 != 0 { bytes.append(0) }
        let pool = w(strings.count)+w(0)+w(0x100)+w(28+offsets.count)+w(0)+offsets+bytes
        let head = w(1)+w(none)
        func attr(_ ns: Int,_ key: Int,_ value: Int) -> [UInt8] {
            w(ns)+w(key)+w(value)+h(8)+[0,3]+w(value)
        }
        func start(_ name: Int,_ attrs: [[UInt8]]) -> [UInt8] {
            var p = head+w(none)+w(name)+h(20)+h(20)+h(attrs.count)+h(0)+h(0)+h(0)
            for a in attrs { p += a }
            return chunk(0x102,16,p)
        }
        func end(_ name: Int) -> [UInt8] { chunk(0x103,16,head+w(none)+w(name)) }
        let target = start(5,[attr(8,6,11),attr(8,7,12)])+end(5)
        var payload = chunk(1,28,pool)+chunk(0x100,16,head+w(9)+w(8))
        payload += start(0,[attr(none,1,2)])+start(3,[])
        payload += start(4,[attr(8,6,10)])
        if !foreignParent { payload += target; if duplicate { payload += target } }
        payload += start(5,[attr(8,6,13),attr(8,7,12)])+end(5)+end(4)
        if foreignParent { payload += start(4,[attr(8,6,18)])+target+end(4) }
        payload += start(14,[attr(8,6,15)])+end(14)+start(16,[attr(8,6,17)])+end(16)
        payload += end(3)+end(0)+chunk(0x101,16,head+w(9)+w(8))
        return Data(chunk(3,8,payload))
    }

    func testInitializerLeafOnlyAndIdempotence() throws {
        let source = manifest()
        let inspection = try GISMusicManifest.inspect(source)
        XCTAssertEqual(inspection.components.count, 3)
        let range = try XCTUnwrap(inspection.initializerRange)
        XCTAssertEqual(range.count, 100)
        let updated = try XCTUnwrap(GISMusicManifest.removeInitializer(source))
        XCTAssertEqual(updated.count, source.count - 100)
        XCTAssertEqual(Data(updated[8..<range.lowerBound]), Data(source[8..<range.lowerBound]))
        XCTAssertEqual(Data(updated[range.lowerBound...]), Data(source[range.upperBound...]))
        XCTAssertEqual(try APKInspector.parse(source), try APKInspector.parse(updated))
        XCTAssertEqual(try GISMusicManifest.inspect(updated).components.count, 2)
        XCTAssertNil(try GISMusicManifest.removeInitializer(updated))
        XCTAssertThrowsError(try GISMusicManifest.removeInitializer(manifest(duplicate: true)))
        XCTAssertThrowsError(try GISMusicManifest.removeInitializer(manifest(foreignParent: true)))
        XCTAssertThrowsError(try GISMusicManifest.removeInitializer(Data(source.dropLast())))
    }

    func testOnlyNumericLineDirectivesRemoved() {
        let original = ".class public Lcom/zvuk/A;\r\n.method public f()V\r\n    .line 123\r\n    const-string v0, \".line 456\"\r\n    # .line 99\r\n    .line 7 # debug\n    return-void\n.end method\n"
        let (result,count) = GISMusicCleanup.stripLines(original)
        XCTAssertEqual(count, 2)
        XCTAssertEqual(result, original.replacingOccurrences(of: "    .line 123\r\n", with: "").replacingOccurrences(of: "    .line 7 # debug\n", with: ""))
    }

    func testDexClassInventoryAndMalformedBounds() throws {
        let names = ["Lcom/zvuk/A;","Lru/dublgis/zvuk/B;","Ljava/lang/Object;"]
        var data = Data(repeating: 0, count: 224)
        func put(_ value: UInt32,_ offset: Int) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.replaceSubrange(offset..<(offset+4), with: $0) }
        }
        data.replaceSubrange(0..<8, with: [0x64,0x65,0x78,0x0a,0x30,0x33,0x35,0])
        put(112,36); put(0x12345678,40)
        put(3,56); put(112,60); put(3,64); put(124,68); put(2,96); put(136,100)
        put(0,136); put(2,144)
        put(1,168); put(0,176)
        for (i,name) in names.enumerated() {
            put(UInt32(data.count),112+i*4); put(UInt32(i),124+i*4)
            data.append(UInt8(name.utf16.count)); data.append(contentsOf: name.utf8); data.append(0)
        }
        put(UInt32(data.count),32)
        let result = try GISMusicDEX.inspect(data,name:"classes.dex")
        XCTAssertEqual(result.classCount,2)
        XCTAssertEqual(result.sdkClasses,1)
        XCTAssertEqual(result.integrationClasses,1)
        XCTAssertEqual(result.externalEdges,1)
        XCTAssertEqual(result.externalOwners,1)
        XCTAssertEqual(result.examples,["Lru/dublgis/zvuk/B; → Lcom/zvuk/A;"])
        put(.max,176)
        XCTAssertEqual(try GISMusicDEX.inspect(data,name:"classes.dex").externalEdges,0)
        put(100,176)
        XCTAssertThrowsError(try GISMusicDEX.inspect(data,name:"classes.dex"))
    }
}
