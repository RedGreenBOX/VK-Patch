import Foundation
import XCTest
@testable import PatchCore
#if canImport(FoundationXML)
import FoundationXML
#endif

final class MAXProfileTests: XCTestCase {
    func testProfileDoesNotExposeUnrelatedPatches() throws {
        XCTAssertEqual(ApplicationProfile(rawValue: "ru.oneme.app"), .maxMessenger)
        XCTAssertEqual(Set(ApplicationProfile.maxMessenger.patches), [.videoMyTracker, .maxTrackerStartup, .maxTracer, .manifestPrivacy])
        XCTAssertEqual(ApplicationProfile.maxMessenger.recommended, [.videoMyTracker])
        XCTAssertFalse(ApplicationProfile.vk.patches.contains(.maxTracer))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.maxTrackerStartup))
        try RuleCatalog.validate()
    }

    func testSharedTrackerGuardsAndMAXCompatibility() {
        let owner = "Lcom/my/tracker/MyTracker;"
        func transform(_ signature: String, _ call: String) -> [Hit] {
            let input = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public static " + signature +
                "\n    .locals 1\n    invoke-virtual {v0, v0}, " + call + "\n    return-void\n.end method\n"
            return Engine.transformSmali(input, selected: [.videoMyTracker], file: "fixture", structuralOnly: true).1
        }
        let hits = transform("flush()V", "Lp6n;->c(Lr95;)V") +
            transform("trackEvent(Ljava/lang/String;)V", owner + "->trackEvent(Ljava/lang/String;Ljava/util/Map;)V") +
            transform("trackEvent(Ljava/lang/String;Ljava/util/Map;)V", "Lp6n;->c(Lr95;)V")
        XCTAssertEqual(hits.count, 3)
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.videoMyTracker], hits: hits, candidates: [], profile: .maxMessenger)[0].ready)
        XCTAssertFalse(CompatibilityCatalog.assess(selected: [.videoMyTracker], hits: hits, candidates: [], profile: .video)[0].ready)
        XCTAssertTrue(transform("flush()V", "Lunknown;->c(Lr95;)V").isEmpty)
    }

    func testTracerMetadataDoesNotRemovePush() throws {
        let rule = try XCTUnwrap(FeatureManifest.rules.first { $0.patch == .maxTracer })
        let name = rule.component, value = try XCTUnwrap(rule.exactValue)
        let xml = "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"ru.oneme.app\"><application><meta-data android:name=\"\(name)\" android:value=\"\(value)\"/><service android:name=\"com.google.firebase.messaging.FirebaseMessagingService\"/></application></manifest>"
        let source = try XMLDocument(xmlString: xml)
        let result = ManifestPrivacy.plan(source, selected: [.maxTracer])
        let updated = try XCTUnwrap(result.updated)
        XCTAssertFalse(updated.contains(name))
        XCTAssertTrue(updated.contains("FirebaseMessagingService"))
        let wrong = try XMLDocument(xmlString: xml.replacingOccurrences(of: value, with: "unexpected"))
        XCTAssertNil(ManifestPrivacy.plan(wrong, selected: [.maxTracer]).updated)
        XCTAssertTrue(ManifestPrivacy.plan(wrong, selected: [.maxTracer]).hits.isEmpty)
    }
}
