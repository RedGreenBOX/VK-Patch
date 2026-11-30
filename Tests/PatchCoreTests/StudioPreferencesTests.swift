import Foundation
import XCTest
@testable import PatchCore

final class StudioPreferencesTests: XCTestCase {
    func testDefaultsAndPersistence() throws {
        let suite = "VKPatchStudio.preferences.tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(StudioPreferences.load(defaults: defaults), StudioPreferences())
        var p = StudioPreferences()
        p.workers = 4; p.appearance = .dark; p.destination = .ask
        p.followJournal = false; p.animateJournal = false; p.journalTimestamps = false
        p.revealResult = true
        p.customTools = Tools(apktool: "/a", zipalign: "/b", apksigner: "/c", keytool: "/d")
        p.save(defaults: defaults)
        XCTAssertEqual(StudioPreferences.load(defaults: defaults), p)
        XCTAssertLessThanOrEqual(p.effectiveWorkers, 4)
        p.workers = 99
        p.save(defaults: defaults)
        XCTAssertEqual(StudioPreferences.load(defaults: defaults).workers, 0)
        defaults.set(Data([0xff]), forKey: StudioPreferences.storageKey)
        XCTAssertEqual(StudioPreferences.load(defaults: defaults), StudioPreferences())
    }
}
