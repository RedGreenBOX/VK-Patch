import Foundation
import XCTest
@testable import PatchCore
import VKPatchCoreABI

final class CoreAPITests: XCTestCase {
    func testProfilesAndVersion() throws {
        let response = try CoreAPI.execute(.init(operation: "profiles"))
        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.profiles?.count, ApplicationProfile.allCases.count)
        XCTAssertThrowsError(try CoreAPI.execute(.init(operation: "profiles", version: 99)))
    }
    func testMalformedJSONAndMissingRequest() throws {
        for data in [Data("invalid".utf8), try JSONEncoder().encode(CoreAPI.Request(operation: "run"))] {
            let response = try JSONDecoder().decode(CoreAPI.Response.self, from: CoreAPI.executeJSON(data))
            XCTAssertFalse(response.ok)
            XCTAssertNotNil(response.error)
        }
    }
    func testCABIResultOwnership() throws {
        XCTAssertEqual(vkpatch_core_api_version(), 1)
        let result = "{\"version\":1,\"operation\":\"profiles\"}".withCString { vkpatch_core_execute($0, nil, nil) }
        guard let result else { return XCTFail("No C ABI result") }
        defer { vkpatch_core_free(result) }
        let response = try JSONDecoder().decode(CoreAPI.Response.self, from: Data(String(cString: result).utf8))
        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.profiles?.count, ApplicationProfile.allCases.count)
    }
    func testPrivateSessionPreferences() async {
        await MainActor.run {
            var preferences = StudioPreferences()
            preferences.workers = 2
            let session = StudioSession(cleanupStaleWorkspaces: false, preferences: preferences, preferenceDefaults: nil)
            XCTAssertEqual(session.preferences.workers, 2)
        }
    }
}
