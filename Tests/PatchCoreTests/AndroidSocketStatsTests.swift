import Foundation
import XCTest
@testable import PatchCore

final class AndroidSocketStatsTests: XCTestCase {
    let header = "sl local_address rem_address st tx_queue rx_queue tr tm->when retrnsmt uid timeout inode\n"
    let uid = 10234
    func row(_ n: Int, _ state: String, _ owner: Int, _ inode: Int, remote: String = "0100007F:01BB", ipv6: Bool = false) -> String {
        let address = ipv6 ? String(repeating:"0",count:32) + ":1234" : "0100007F:1234"
        return "\(n): \(address) \(remote) \(state) 00000000:00000000 00:00000000 00000000 \(owner) 0 \(inode) 1 0\n"
    }
    func fixture() -> [AndroidSocketStats.Table:String] {
        let remote6 = "00000000000000000000000001000000:01BB"
        let tcp = header + row(0,"01",uid,123) + row(1,"0A",uid,124,remote:"00000000:0000")
            + row(2,"06",uid,0) + row(3,"01",10235,126)
        let tcp6 = header.replacingOccurrences(of:"rem_address",with:"remote_address") + row(0,"02",uid,127,remote:remote6,ipv6:true)
        let udp = header + row(0,"07",uid,128,remote:"00000000:0000") + row(1,"01",uid,129)
        return [.tcp:tcp,.tcp6:tcp6,.udp:udp,.udp6:header]
    }
    func testCountsAndPrivacy() throws {
        let counts = try AndroidSocketStats.parse(fixture(),uid:uid)
        XCTAssertEqual(counts.tcpEstablished,1)
        XCTAssertEqual(counts.tcpListening,1)
        XCTAssertEqual(counts.tcpOther,1)
        XCTAssertEqual(counts.udpConnected,1)
        XCTAssertEqual(counts.udpUnconnected,1)
        XCTAssertEqual(counts.total,5)
        let json = String(decoding:try JSONEncoder().encode(counts),as:UTF8.self)
        XCTAssertFalse(json.contains("0100007F"))
        XCTAssertFalse(json.contains("10234"))
    }
    func testMissingMalformedAndDuplicateTables() throws {
        var tables = fixture()
        tables.removeValue(forKey:.udp6)
        XCTAssertThrowsError(try AndroidSocketStats.parse(tables,uid:uid))
        tables[.udp6] = "Permission denied"
        XCTAssertThrowsError(try AndroidSocketStats.parse(tables,uid:uid))
        tables = fixture()
        tables[.tcp,default:""] += row(4,"01",uid,123)
        XCTAssertThrowsError(try AndroidSocketStats.parse(tables,uid:uid))
        tables = Dictionary(uniqueKeysWithValues: AndroidSocketStats.Table.allCases.map { ($0,header) })
        XCTAssertEqual(try AndroidSocketStats.parse(tables,uid:uid).total,0)
    }
    func testUIDChecksAndAccessDenied() {
        let result = AndroidSocketStats.snapshot(call: { args in
            if args.contains("packages") { return "package:ru.dublgis.dgismobile uid:10234" }
            return "Permission denied"
        },uid:uid,package:"ru.dublgis.dgismobile")
        XCTAssertNil(result)
    }
}
