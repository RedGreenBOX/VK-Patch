import Foundation
import XCTest
@testable import PatchCore
#if canImport(FoundationXML)
import FoundationXML
#endif

final class MAXProfileTests: XCTestCase {
    func testProfileDoesNotExposeUnrelatedPatches() throws {
        XCTAssertEqual(ApplicationProfile(rawValue: "ru.oneme.app"), .maxMessenger)
        XCTAssertEqual(Set(ApplicationProfile.maxMessenger.patches), [.videoMyTracker, .maxTrackerStartup, .maxTracer, .maxOneLog, .maxTrackerConfig, .maxDailyAnalytics, .maxTrackerLocation, .maxTracerStorage, .maxOneLogScheduling, .maxProfilerUpload, .manifestPrivacy])
        XCTAssertEqual(ApplicationProfile.maxMessenger.recommended, [.videoMyTracker])
        XCTAssertFalse(ApplicationProfile.vk.patches.contains(.maxTracer))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.maxTrackerStartup))
        try RuleCatalog.validate()
    }

    func testOneLogSchedulerPreservesJobHandlingAndRejectsSharedJobs() throws {
        let rule = try XCTUnwrap(MAX6936Profile.schedulingRules.first)
        let body = [
            "const-string v2, \"ru.ok.android.onelog.action.UPLOAD\"",
            "invoke-virtual {v1, v2}, Landroid/content/Intent;->setAction(Ljava/lang/String;)Landroid/content/Intent;",
            "const-string v2, \"one-log\"",
            "const-string v1, \"trigger\"",
            "const-class v1, Lru/ok/android/onelog/UploadService;",
            "invoke-virtual {p0, v0, v1}, Landroid/content/Intent;->setClass(Landroid/content/Context;Ljava/lang/Class;)Landroid/content/Intent;",
            "monitor-enter v1", ":try_start_0",
            "invoke-direct {v3, p0}, Landroid/app/job/JobWorkItem;-><init>(Landroid/content/Intent;)V",
            MAX6936Profile.enqueueCall, "monitor-exit v1", ":try_end_0",
            ".catchall {:try_start_0 .. :try_end_0} :catchall_0",
            "return-void", ":catchall_0", "move-exception p0", "monitor-exit v1", "throw p0"
        ]
        let output = try XCTUnwrap(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 5", code: body))
        var expected = body; expected[9] = "    nop"
        XCTAssertEqual(output, expected)
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 5", code: output))
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 5", code: body + [MAX6936Profile.enqueueCall]))
        var wrong = body; wrong[4] = "const-class v1, Lother/Service;"
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 5", code: wrong))
        wrong = body; wrong.insert("move-result v0", at: 10)
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 5", code: wrong))
        let input = ".class public Lc2n;\n.super Ljava/lang/Object;\n.method public final d()V\n    .locals 5\n" + body.joined(separator: "\n") + "\n.end method\n"
        let (patched, hits) = Engine.transformSmali(input, selected: [.maxOneLogScheduling], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(patched.contains(MAX6936Profile.enqueueCall))
        XCTAssertTrue(patched.contains("monitor-exit v1"))
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.maxOneLogScheduling], hits: hits, candidates: [], profile: .maxMessenger)[0].ready)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.maxOneLog], file: "fixture", structuralOnly: true).0, input)
        XCTAssertFalse(ApplicationProfile.maxMessenger.recommended.contains(.maxOneLogScheduling))
    }

    func testTrackerLocationSetterOnly() throws {
        let rule = try XCTUnwrap(MAX6936Profile.locationRules.first)
        let owner = MAX6936Profile.configOwner, settings = MAX6936Profile.settingsOwner
        let body = ["iget-object v0, p0, " + owner + "->a:" + settings,
                    "iput p1, v0, " + settings + "->f:I", "return-object p0"]
        let result = try XCTUnwrap(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 1", code: body))
        XCTAssertEqual(result, [body[0], "    const/4 p1, 0x0", body[1], body[2]])
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 1", code: result))
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 2", code: body))
        var wrong = body; wrong[1] = "iput p1, v0, " + settings + "->l:I"
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 1", code: wrong))
        let input = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public " + rule.signature +
            "\n    .locals 1\n" + body.joined(separator: "\n") + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(input, selected: [.maxTrackerLocation], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("const/4 p1, 0x0"))
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.maxTrackerLocation], hits: hits, candidates: [], profile: .maxMessenger)[0].ready)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.maxTrackerConfig], file: "fixture", structuralOnly: true).0, input)
        XCTAssertFalse(ApplicationProfile.maxMessenger.recommended.contains(.maxTrackerLocation))
    }

    func testStorageTracerDoesNotTouchCommonStartupOrPush() throws {
        let rules = FeatureManifest.rules.filter { $0.patch == .maxTracerStorage }
        XCTAssertEqual(rules.count, 2)
        let metadata = try rules.map { rule in
            let value = try XCTUnwrap(rule.exactValue)
            return "<meta-data android:name=\"\(rule.component)\" android:value=\"\(value)\"/>"
        }.joined()
        let preserved = "<provider android:name=\"ru.ok.tracer.startup.InitializationProvider\"/><meta-data android:name=\"common\" android:value=\"ru.ok.tracer.TracerInitializer\"/><service android:name=\"com.google.firebase.messaging.FirebaseMessagingService\"/><service android:name=\"ru.ok.android.onelog.UploadService\"/>"
        let xml = "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"ru.oneme.app\"><application>" + metadata + preserved + "</application></manifest>"
        let result = ManifestPrivacy.plan(try XMLDocument(xmlString: xml), selected: [.maxTracerStorage])
        let updated = try XCTUnwrap(result.updated)
        XCTAssertEqual(result.hits.count, 2)
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.maxTracerStorage], hits: result.hits, candidates: [], profile: .maxMessenger)[0].ready)
        for rule in rules { XCTAssertFalse(updated.contains(rule.component)) }
        for name in ["ru.ok.tracer.startup.InitializationProvider", "ru.ok.tracer.TracerInitializer",
                     "com.google.firebase.messaging.FirebaseMessagingService", "ru.ok.android.onelog.UploadService"] {
            XCTAssertTrue(updated.contains(name))
        }
        let wrong = xml.replacingOccurrences(of: try XCTUnwrap(rules[0].exactValue), with: "unexpected")
        XCTAssertNil(ManifestPrivacy.plan(try XMLDocument(xmlString: wrong), selected: [.maxTracerStorage]).updated)
        XCTAssertFalse(ApplicationProfile.maxMessenger.recommended.contains(.maxTracerStorage))
    }

    func testTrackerDefaultsAndFiveSetters() throws {
        let owner = MAX6936Profile.settingsOwner
        let config = MAX6936Profile.configOwner
        let original = ["invoke-direct {p0}, Ljava/lang/Object;-><init>()V"] + MAX6936Profile.defaultsWindow + ["return-void"]
        let rule = try XCTUnwrap(MAX6936Profile.configRules.first)
        let updated = try XCTUnwrap(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 3", code: original))
        XCTAssertEqual(updated.map { $0.trimmingCharacters(in: .whitespaces) },
            ["invoke-direct {p0}, Ljava/lang/Object;-><init>()V", "const/4 v1, 0x0"] + Array(MAX6936Profile.defaultsWindow.dropFirst()) + ["return-void"])
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 3", code: updated))
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 4", code: original))
        var wrong = original; wrong[4] = "iput v1, p0, Lssk;->f:I"
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 3", code: wrong))
        var hits: [Hit] = []
        func transform(_ cls: String, _ signature: String, _ locals: Int, _ body: [String]) -> [Hit] {
            let code = ".class public " + cls + "\n.super Ljava/lang/Object;\n.method public " + signature +
                "\n    .locals " + String(locals) + "\n" + body.joined(separator: "\n") + "\n.end method\n"
            return Engine.transformSmali(code, selected: [.maxTrackerConfig], file: "fixture", structuralOnly: true).1
        }
        hits += transform(owner, "<init>()V", 3, original)
        for (name, field) in MAX6936Profile.autoFields {
            let signature = name + "(Z)" + config
            let code = ["iget-object v0, p0, " + config + "->a:" + owner,
                        "iput-boolean p1, v0, " + owner + "->" + field + ":Z", "return-object p0"]
            let setter = try XCTUnwrap(MAX6936Profile.configRules.first { $0.signature == signature })
            XCTAssertEqual(MAX6936Profile.privacyBody(rule: setter, registers: ".registers 3", code: code),
                [code[0], "    const/4 p1, 0x0", code[1], code[2]])
            XCTAssertNil(MAX6936Profile.privacyBody(rule: setter, registers: ".locals 1", code: [code[0], code[2]]))
            hits += transform(config, signature, 1, code)
        }
        XCTAssertEqual(hits.count, 6)
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.maxTrackerConfig], hits: hits, candidates: [], profile: .maxMessenger)[0].ready)
        XCTAssertFalse(CompatibilityCatalog.assess(selected: [.maxTrackerConfig], hits: Array(hits.dropLast()), candidates: [], profile: .maxMessenger)[0].ready)
    }

    func testDailyPermissionEventKeepsWorkerReturn() throws {
        let rule = try XCTUnwrap(MAX6936Profile.dailyRules.first)
        let body = ["const-string v6, \"permissions\""] + MAX6936Profile.dailyWindow + ["new-instance v0, Lska;", "invoke-direct {v0}, Lska;-><init>()V", "return-object v0"]
        let output = try XCTUnwrap(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 12", code: body))
        var expected = body; expected[4] = "    nop"
        XCTAssertEqual(output, expected)
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 12", code: output))
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 12", code: body + [MAX6936Profile.dailyCall]))
        var wrong = body; wrong[3] = "const-string v7, \"other\""
        XCTAssertNil(MAX6936Profile.privacyBody(rule: rule, registers: ".locals 12", code: wrong))
        XCTAssertFalse(ApplicationProfile.maxMessenger.recommended.contains(.maxDailyAnalytics))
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
