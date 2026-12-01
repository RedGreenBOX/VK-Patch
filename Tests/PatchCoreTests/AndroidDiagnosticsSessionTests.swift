import Foundation
import XCTest
@testable import PatchCore

final class AndroidDiagnosticsSessionTests: XCTestCase {
    func testInputChangesAndGuards() async {
        await MainActor.run {
            let session = AndroidDiagnosticsSession(adb: "")
            session.serial = "test"
            session.selectAPK(URL(fileURLWithPath: "/tmp/example.apk"))
            XCTAssertNotNil(session.installAPK)
            session.profileChanged()
            XCTAssertNil(session.installAPK)
            session.adbChanged()
            XCTAssertTrue(session.serial.isEmpty)
            XCTAssertTrue(session.devices.isEmpty)
            session.run()
            session.install()
            XCTAssertFalse(session.busy)
            XCTAssertNil(session.comparison)
        }
    }
}
