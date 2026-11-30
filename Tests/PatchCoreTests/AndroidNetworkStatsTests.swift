import XCTest
@testable import PatchCore

final class AndroidNetworkStatsTests: XCTestCase {
    let package = "ru.dublgis.dgismobile"
    func testUIDIsolation() throws {
        XCTAssertEqual(try AndroidNetworkStats.uid("package:ru.dublgis.dgismobile uid:10234\npackage:other uid:10235",package:package),10234)
        XCTAssertThrowsError(try AndroidNetworkStats.uid("package:ru.dublgis.dgismobile uid:10234\npackage:other uid:10234",package:package))
        XCTAssertThrowsError(try AndroidNetworkStats.uid("permission denied",package:package))
    }
    func fixture(_ rx: Int, _ tx: Int) -> String {
        """
        UID stats:
          Pending bytes: 0
          History since boot:
            ident=[{type=WIFI,networkId=private}] uid=10234 set=DEFAULT tag=0x0
              NetworkStatsHistory: bucketDuration=7200
                st=1700000000 rb=\(rx) rp=10 tb=\(tx) tp=5 op=0
            ident=[{type=WIFI}] uid=10235 set=DEFAULT tag=0x0
              NetworkStatsHistory: bucketDuration=7200
                st=1700000000 rb=999999 rp=100 tb=999999 tp=100 op=0
        UID tag stats:
            ident=[{type=WIFI}] uid=10234 set=DEFAULT tag=0x1234
              NetworkStatsHistory: bucketDuration=7200
                st=1700000000 rb=500 rp=100 tb=500 tp=100 op=0
        """
    }
    func testDeltaAndInvalidHistory() throws {
        let a = try AndroidNetworkStats.parse(fixture(100,50),uid:10234)
        let b = try AndroidNetworkStats.parse(fixture(160,70),uid:10234)
        XCTAssertEqual(AndroidNetworkStats.delta(a,b)?.receivedBytes,60)
        XCTAssertEqual(AndroidNetworkStats.delta(a,b)?.sentBytes,20)
        XCTAssertNil(AndroidNetworkStats.delta(b,a))
        XCTAssertNil(AndroidNetworkStats.delta(a,nil))
        XCTAssertThrowsError(try AndroidNetworkStats.parse(fixture(1,2).replacingOccurrences(of:"rp=10 tb=",with:"tb="),uid:10234))
        XCTAssertThrowsError(try AndroidNetworkStats.parse(fixture(1,2),uid:12345))
    }
    func testPollRequiresConfirmation() {
        let result = AndroidNetworkStats.snapshot(call: { args in
            if args.contains("packages") { return "package:ru.dublgis.dgismobile uid:10234" }
            return "Permission denied"
        },uid:10234,package:package)
        XCTAssertNil(result)
    }
}
