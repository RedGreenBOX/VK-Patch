import Foundation
import XCTest
@testable import PatchCore

final class StudioReleaseTests: XCTestCase {
    private let fixtureDigest = String(repeating: "a", count: 64)
    private func payload(build: Int = 20, digest: String? = nil, notes: String? = nil, name: String = StudioRelease.assetName, draft: Bool = false) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "tag_name": "dev", "draft": draft, "prerelease": true,
            "body": notes ?? "Build: \(build)\nDMG SHA256: \(fixtureDigest)",
            "assets": [["id": 123, "name": name, "size": 1024, "state": "uploaded", "digest": digest ?? "sha256:" + fixtureDigest]]
        ])
    }
    func testRollingBuildComparison() throws {
        let release = try StudioRelease.parse(payload())
        XCTAssertTrue(release.isNewer(than: 19))
        XCTAssertFalse(release.isNewer(than: 20))
        XCTAssertFalse(release.isNewer(than: 21))
        XCTAssertFalse(release.isNewer(than: 0))
        XCTAssertEqual(release.assetID, 123)
        XCTAssertEqual(release.sha256, fixtureDigest)
    }
    func testRejectsInconsistentPublication() throws {
        XCTAssertThrowsError(try StudioRelease.parse(payload(digest: "sha256:" + String(repeating: "b", count: 64))))
        XCTAssertThrowsError(try StudioRelease.parse(payload(notes: "Build: 20")))
        XCTAssertThrowsError(try StudioRelease.parse(payload(notes: "Build: 20\nBuild: 21\nDMG SHA256: \(fixtureDigest)")))
        XCTAssertThrowsError(try StudioRelease.parse(payload(name: "other.dmg")))
        XCTAssertThrowsError(try StudioRelease.parse(payload(draft: true)))
    }
}
