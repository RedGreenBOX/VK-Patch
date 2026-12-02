import Foundation
import XCTest
@testable import PatchCore

final class StudioActionsTests: XCTestCase {
    func testMutuallyExclusiveDesignsAndModeReset() async {
        await MainActor.run {
            let s = StudioSession(cleanupStaleWorkspaces: false)
            s.setPatch(.vkOldDesign, enabled: true)
            s.setPatch(.vkNewDesign, enabled: true)
            XCTAssertEqual(s.selected, [.vkNewDesign])
            s.setPatch(.vkOldDesign, enabled: true)
            XCTAssertEqual(s.selected, [.vkOldDesign])
            s.clearSelection()
            XCTAssertTrue(s.selected.isEmpty)
            s.setUniversalCategory(.banners, enabled: true)
            s.setUniversalMode(true)
            XCTAssertTrue(s.universalAdMode)
            XCTAssertTrue(s.universalCategories.isEmpty)
            XCTAssertFalse(s.ready)
            s.busy = true
            XCTAssertTrue(s.locked)
        }
    }

    func testRuntimeConfiguration() throws {
        let key = URL(fileURLWithPath: "/tmp/example.p12")
        let runtime = PatchRuntime(runner: DesktopCommandRunner(), zip: "zip-test", unzip: "unzip-test", signingKey: { key })
        XCTAssertEqual(runtime.zip, "zip-test")
        XCTAssertEqual(runtime.unzip, "unzip-test")
        XCTAssertEqual(try runtime.signingKey(), key)
    }
}
