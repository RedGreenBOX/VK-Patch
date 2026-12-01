import Foundation
import XCTest
@testable import PatchCore

@MainActor
private final class ObservedSession: StudioSession {
    private(set) var notifications = 0
    override func stateWillChange() { notifications += 1 }
}

final class StudioSessionTests: XCTestCase {
    func testStateObservationAndMissingInputGuard() async {
        await MainActor.run {
            let session = ObservedSession(cleanupStaleWorkspaces: false)
            XCTAssertFalse(session.busy)
            session.start(analysis: true, selectDestination: { _, _ in
                XCTFail("No input must not request a destination")
                return nil
            })
            XCTAssertFalse(session.busy)
            XCTAssertEqual(session.notifications, 0)
            session.status = "test"
            XCTAssertEqual(session.notifications, 1)
            session.selected.removeAll()
            XCTAssertGreaterThan(session.notifications, 1)
        }
    }

    func testLogExportDoesNotRequireUI() async throws {
        try await MainActor.run {
            let session = StudioSession(cleanupStaleWorkspaces: false)
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: file) }
            session.operationJournal.append("core journal")
            session.exportLog(to: file)
            XCTAssertFalse(session.failed)
            XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("core journal"))
        }
    }
}
