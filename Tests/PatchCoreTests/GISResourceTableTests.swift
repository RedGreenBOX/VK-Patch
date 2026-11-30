import Foundation
import XCTest
@testable import PatchCore

final class GISResourceTableTests: XCTestCase {
    private func fixture(compact: Bool = false, encoding: Int = 0) -> Data {
        func h(_ n: Int) -> [UInt8] { [UInt8(truncatingIfNeeded: n), UInt8(truncatingIfNeeded: n >> 8)] }
        func w(_ n: Int) -> [UInt8] { h(n) + h(n >> 16) }
        func chunk(_ kind: Int, _ header: Int, _ body: [UInt8]) -> [UInt8] {
            h(kind) + h(header) + w(body.count+8) + body
        }
        func pool(_ strings: [String]) -> [UInt8] {
            var offsets: [UInt8] = [], data: [UInt8] = []
            for s in strings {
                offsets += w(data.count)
                data += [UInt8(s.utf16.count), UInt8(s.utf8.count)] + Array(s.utf8) + [0]
            }
            while data.count % 4 != 0 { data.append(0) }
            return chunk(1,28,w(strings.count)+w(0)+w(256)+w(28+offsets.count)+w(0)+offsets+data)
        }
        func entry(_ key: Int,_ kind: UInt8,_ value: Int) -> [UInt8] {
            if compact { return h(key)+h(8 | Int(kind)<<8)+w(value) }
            return h(8)+h(0)+w(key)+h(8)+[0,kind]+w(value)
        }
        let globals = pool(["res/a.xml","res/b.xml"])
        let types = pool(["layout"])
        let keys = pool(["other","zvuk_a","zvuk_b"])
        let stride = compact ? 8 : 16
        let offsets: [UInt8]
        if encoding == 1 { offsets = h(0)+h(0)+h(1)+h(stride/4)+h(2)+h(stride/2) }
        else if encoding == 2 { offsets = h(0)+h(stride/4)+h(stride/2)+h(0) }
        else { offsets = w(0)+w(stride)+w(stride*2) }
        let header = [UInt8(1),UInt8(encoding),0,0] + w(3) + w(24+offsets.count) + w(4)
        let table = chunk(0x201,24,header+offsets+entry(0,1,0x7f010001)+entry(1,3,0)+entry(2,3,1))
        var package = w(127)+Array(repeating: UInt8(0),count:256)
        package += w(288)+w(0)+w(288+types.count)+w(0)+w(0)
        return Data(chunk(2,12,w(1)+globals+chunk(0x200,288,package+types+keys+table)))
    }

    func testIconLookupResolvesObfuscatedPathsAndAliases() throws {
        let table = try GISResourceTable.iconValues(fixture())
        XCTAssertEqual(table[0x7f010000]?.first?.value, .reference(0x7f010001))
        XCTAssertEqual(table[0x7f010001]?.first?.value, .file("res/a.xml"))
        XCTAssertEqual(table[0x7f010002]?.first?.value, .file("res/b.xml"))
        XCTAssertThrowsError(try GISResourceTable.iconValues(Data(fixture().dropLast())))
    }

    func testCompactIconEntries() throws {
        let values = try GISResourceTable.iconValues(fixture(compact:true))
        XCTAssertEqual(values[0x7f010000]?.first?.value,.reference(0x7f010001))
        XCTAssertEqual(values[0x7f010001]?.first?.value,.file("res/a.xml"))
        XCTAssertEqual(values[0x7f010002]?.first?.value,.file("res/b.xml"))
    }
    func testGeneralTableEncodingsAndSelector() throws {
        for encoding in [0,1,2] {
            for compact in [false,true] {
                let report = try GISResourceTable.inspect(fixture(compact:compact,encoding:encoding),
                    files:["res/a.xml":10,"res/b.xml":20],matches:{$0 == "zvuk_b"})
                XCTAssertEqual(report.resourceCount,3)
                XCTAssertEqual(report.sdkResources.map(\.id),[0x7f010002])
                XCTAssertEqual(report.reviewFiles,["res/b.xml"])
            }
        }
    }
    func testUniversalResourceNameTokens() {
        let index: [String:Set<UInt32>] = ["sentry_icon":[0x7f010001],"mixpanel_logo":[0x7f010002]]
        var bytes = Data("@drawable/sentry_icon\0other_sentry_icon\0".utf8)
        bytes.append(0xff)
        bytes.append(contentsOf:"mixpanel_logo".utf8.flatMap{[$0,0]})
        var budget = 100
        XCTAssertEqual(UniversalSDKResources.names(bytes,index:index,budget:&budget),[0x7f010001,0x7f010002])
        XCTAssertNil(UniversalSDKResources.family("ad_banner"))
        XCTAssertEqual(UniversalSDKResources.family("sentry_icon"),"Sentry")
    }
    func testTableRootsAndRegisteredFiles() throws {
        let data = fixture()
        let report = try GISResourceTable.inspect(data, files: ["res/a.xml":10,"res/b.xml":20,"res/orphan":4])
        XCTAssertEqual(report.resourceCount,3)
        XCTAssertEqual(report.variantCount,3)
        XCTAssertEqual(report.sdkResources.count,2)
        XCTAssertEqual(report.directExternalRoots,1)
        XCTAssertEqual(report.protectedByTable,1)
        XCTAssertEqual(report.sdkOnlyFiles,2)
        XCTAssertEqual(report.sdkOnlyBytes,30)
        XCTAssertEqual(report.reviewFiles,["res/b.xml"])
        XCTAssertEqual(report.unregisteredFiles,["res/orphan"])
        XCTAssertEqual(report.referencedFiles,2)
        let missing = try GISResourceTable.inspect(data, files: ["res/a.xml":10])
        XCTAssertEqual(missing.missingFiles,["res/b.xml"])
        XCTAssertTrue(missing.reviewFiles.isEmpty)
        XCTAssertNotNil(missing.error)
        XCTAssertThrowsError(try GISResourceTable.inspect(Data(data.dropLast()), files: [:]))
    }
}
