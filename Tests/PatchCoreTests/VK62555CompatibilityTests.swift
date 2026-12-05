import XCTest
@testable import PatchCore

final class VK62555CompatibilityTests: XCTestCase {
    func testSevenNewIdentitiesPreserveCanonicalRuleIDs() {
        let cases: [String: String] = [
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/sfp;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/hep;)V",
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/sfp;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/hep;)V",
        "Lcom/vk/stat/AppStartReporter;->e(Lxsna/hx3;)V":
            "Lcom/vk/stat/AppStartReporter;->e(Lxsna/zx3;)V",
        "Lxsna/bln;->a()V":
            "Lxsna/ojn;->a()V",
        "Lxsna/bln;->b()V":
            "Lxsna/ojn;->b()V",
        "Lxsna/bln;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V":
            "Lxsna/ojn;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V",
        "Lxsna/irp;->c(Ljava/util/ArrayList;)V":
            "Lxsna/cqp;->c(Ljava/util/ArrayList;)V"
        ]
        for (alias, canonical) in cases {
            guard let rule = PrivacyProfile.byID[canonical] else { XCTFail(canonical); continue }
            XCTAssertEqual(PrivacyProfile.resolve(alias)?.id, canonical)
            XCTAssertTrue(VK62293Aliases.identities(selected: [rule.patch]).contains(alias))
            XCTAssertNil(PrivacyProfile.resolve(alias + "unexpected"))
        }
    }

    func testChangedGuardedBodiesKeepCanonicalIDsAndRejectUnknownCalls() {
        let rules = InternalTelemetryProfile.rules.filter { $0.patch == .contactStats }
            + NativeTelemetryProfile.rules.filter { $0.patch == .measurementTelemetry || $0.patch == .vkEventTracking }
            + AnalyticsDispatchProfile.rules.filter { $0.patch == .vkTrackerDispatch }
        XCTAssertEqual(rules.count, 8)
        for rule in rules {
            guard case let .guardedNoReport(isStatic, markers) = rule.action else { XCTFail(rule.id); continue }
            let owner = rule.patch == .contactStats ? "Lxsna/bln;" : rule.owner
            let modifiers = isStatic ? ["public", "static"] : ["public"]
            let references = markers.map { VK62555Guards.alternatives[$0] ?? $0 }
            let body = ["    .locals 1"] + references.map { "    invoke-virtual {v0}, " + $0 } + ["    return-void"]
            XCTAssertEqual(PrivacyProfile.transform(cls: owner, signature: rule.signature, modifiers: modifiers, body: body)?.0.id, rule.id)
            for index in references.indices {
                var invalid = body
                invalid[index + 1] = "    invoke-virtual {v0}, Lexample/Other;->unrelated()V"
                XCTAssertNil(PrivacyProfile.transform(cls: owner, signature: rule.signature, modifiers: modifiers, body: invalid), rule.id)
            }
        }
    }
}
