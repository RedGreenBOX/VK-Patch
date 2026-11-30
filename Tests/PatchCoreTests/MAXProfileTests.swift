import Foundation
import XCTest
@testable import PatchCore
#if canImport(FoundationXML)
import FoundationXML
#endif

final class MAXProfileTests: XCTestCase {
    func testProfileDoesNotExposeUnrelatedPatches() throws {
        XCTAssertEqual(ApplicationProfile(rawValue: "ru.oneme.app"), .maxMessenger)
        XCTAssertEqual(Set(ApplicationProfile.maxMessenger.patches), [.videoMyTracker, .maxTrackerStartup, .maxTracer, .maxOneLog, .manifestPrivacy])
        XCTAssertEqual(ApplicationProfile.maxMessenger.recommended, [.videoMyTracker])
        XCTAssertFalse(ApplicationProfile.vk.patches.contains(.maxTracer))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.maxTrackerStartup))
        try RuleCatalog.validate()
    }

    func testOneLogRequiresAllThreeGuardedEntries() throws {
        let cases: [(String, [String])] = [
            ("Lru/ok/android/onelog/GlobalOneLogAppender;", ["Lnid;->a(Lpid;)V"]),
            ("Lnid;", ["Lpid;->b()Ljava/lang/String;", "Lzo4;->f(Ljava/lang/String;)Lzo4;", "Lzo4;->a(Lpid;)V"]),
            ("Lzo4;", ["Lzo4;->h()Lc2n;", "Lc2n;->a(Lpid;)V"])
        ]
        var hits: [Hit] = []
        for (owner, calls) in cases {
            let code = calls.map { "    invoke-virtual {v0, p1}, " + $0 }.joined(separator: "\n")
            let flush = ".method public flush()V\n    .locals 0\n    invoke-static {}, Lzo4;->d()V\n    return-void\n.end method\n"
            let source = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public final a(Lpid;)V\n    .locals 1\n" + code + "\n    return-void\n.end method\n" + flush
            let (output, matched) = Engine.transformSmali(source, selected: [.maxOneLog], file: "fixture", structuralOnly: true)
            XCTAssertEqual(matched.count, 1)
            XCTAssertTrue(output.contains(flush))
            XCTAssertTrue(output.contains(".locals 0\n    return-void"))
            hits += matched
            let wrong = source.replacingOccurrences(of: calls[0], with: "Lunknown;->a()V")
            XCTAssertEqual(Engine.transformSmali(wrong, selected: [.maxOneLog], file: "fixture", structuralOnly: true).0, wrong)
            let other = Engine.transformSmali(source, selected: [.videoMyTracker], file: "fixture", structuralOnly: true)
            XCTAssertEqual(other.0, source)
        }
        XCTAssertEqual(hits.count, 3)
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.maxOneLog], hits: hits, candidates: [], profile: .maxMessenger)[0].ready)
        XCTAssertFalse(CompatibilityCatalog.assess(selected: [.maxOneLog], hits: Array(hits.dropLast()), candidates: [], profile: .maxMessenger)[0].ready)
        XCTAssertFalse(ApplicationProfile.vk.patches.contains(.maxOneLog))
        XCTAssertFalse(ApplicationProfile.gis.patches.contains(.maxOneLog))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.maxOneLog))
        XCTAssertFalse(ApplicationProfile.maxMessenger.recommended.contains(.maxOneLog))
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
