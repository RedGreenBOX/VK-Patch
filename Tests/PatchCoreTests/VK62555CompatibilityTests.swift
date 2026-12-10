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


extension VK62555CompatibilityTests {
    func testRenamedFeedRequestUsesStableEndpointAndWriterContract() throws {
        let request = "Lxsna/testRequest;"
        let writer = "invoke-static/range {p1 .. p6}, \(request)->put(\(request)Ljava/lang/String;Ljava/lang/String;III)V"
        let signature = "lookup" + VKChronology62293.newestGeneratedSignature("Feed").replacingOccurrences(of: "Lxsna/gy40;", with: request)
        let body = [".locals 6", "new-instance v0, " + request, "const-string v3, \"newsfeed.getFeed\"",
                    "invoke-direct {v0, v3, v1, v2}, \(request)-><init>(Ljava/lang/String;Ljava/lang/Object;Ljava/lang/Object;)V",
                    "move-object p1, v0", "const-string p2, \"forced_feed_type\"", "const/4 p4, 0x0",
                    "move-object/from16 p3, p14", writer, "const-string p2, \"feed_type\"", "const/4 p4, 0x0",
                    "move-object/from16 p3, p15", writer, "return-object p1"]
        let match = try XCTUnwrap(VKChronology62293.match(cls: "Lxsna/testOwner;", signature: signature, modifiers: ["public"], body: body))
        XCTAssertTrue(VKChronology62293.sites.map(VKChronology62293.id).contains(match.ruleID))
        XCTAssertEqual(match.replacement.filter { $0 == "    const-string/jumbo p3, \"recent\"" }.count, 2)
        let changedEndpoint = body.map { $0.replacingOccurrences(of: "newsfeed.getFeed", with: "newsfeed.search") }
        XCTAssertNil(VKChronology62293.match(cls: "Lxsna/testOwner;", signature: signature, modifiers: ["public"], body: changedEndpoint))
        let missing = CompatibilityCatalog.assess(selected: [.vkSmartFeed], hits: [], candidates: [], profile: .vk, versionCode: "99999")[0]
        XCTAssertEqual(missing.expected, 5)
        XCTAssertFalse(missing.ready)
    }

    func testNewestChronologyCanonicalIDsAndStrictMissing() {
        XCTAssertEqual(VKChronology62293.newestSites.count, 5)
        for (alias, canonical) in VKChronology62293.newestSites {
            XCTAssertEqual(VKChronology62293.id(alias), VKChronology62293.id(canonical))
            XCTAssertTrue(VKChronology62293.scanSites.contains(alias))
        }
        let result = CompatibilityCatalog.assess(selected: [.vkSmartFeed], hits: [], candidates: [], profile: .vk, versionCode: "62555")[0]
        XCTAssertEqual(result.expected, 5)
        XCTAssertFalse(result.ready)
    }

    func testNewestGeneratedChronology() {
        let body = [".locals 6", "const-string v3, \"newsfeed.getFeed\"",
                    "const-string p2, \"forced_feed_type\"", "const/4 p4, 0x0",
                    "move-object/from16 p3, p14",
                    "invoke-static/range {p1 .. p6}, Lxsna/gy40;->m(Lxsna/gy40;Ljava/lang/String;Ljava/lang/String;III)V",
                    "const-string p2, \"feed_type\"", "const/4 p4, 0x0",
                    "move-object/from16 p3, p15",
                    "invoke-static/range {p1 .. p6}, Lxsna/gy40;->m(Lxsna/gy40;Ljava/lang/String;Ljava/lang/String;III)V",
                    "return-object p1"]
        let sig = "f" + VKChronology62293.newestGeneratedSignature("Feed")
        let patched = VKChronology62293.transform(cls: "Lxsna/tnh0;", signature: sig, modifiers: ["public"], body: body)
        XCTAssertEqual(patched?.filter { $0.contains("const-string/jumbo p3") }.count, 2)
        let bad = body.map { $0.replacingOccurrences(of: "Lxsna/gy40;->m(", with: "Lxsna/other;->m(") }
        XCTAssertNil(VKChronology62293.transform(cls: "Lxsna/tnh0;", signature: sig, modifiers: ["public"], body: bad))
    }

    func testNewestDesignConfigAndSelector() {
        let owner = VKDesignProfile.newestConfig
        let configBody = [".locals 0"] + VKDesignProfile.constructorInstructions(owner: owner, types: VKDesignProfile.configTypes)
        for patch in [Patch.vkOldDesign, .vkNewDesign] {
            XCTAssertNotNil(VKDesignProfile.transform(cls: owner, signature: VKDesignProfile.configSignature, modifiers: ["public", "constructor"], body: configBody, patch: patch))
            XCTAssertEqual(VKDesignProfile.id(patch, owner + "->" + VKDesignProfile.configSignature), VKDesignProfile.id(patch, VKDesignProfile.config + "->" + VKDesignProfile.configSignature))
        }
        let selector = VKDesignProfile.newestSelector
        let body = [".locals 0",
                    "invoke-static {p0, p1, p2}, " + selector + "->f(Lcom/vk/toggle/b$d;IZ)Z",
                    "move-result p2", "if-nez p2, :end",
                    "invoke-static {p0, p1}, " + selector + "->m(Lcom/vk/toggle/b$d;I)" + owner,
                    "move-result-object p0", "iget-boolean p1, p0, " + owner + "->j:Z",
                    "iget-boolean p0, p0, " + owner + "->k:Z",
                    "invoke-static {}, Lcom/vk/core/apps/BuildInfo;->s()Z",
                    "invoke-static {}, Lxsna/osf1;->v()Z", "invoke-static {}, Lxsna/lt70;->b()Z",
                    "invoke-static {}, Lxsna/osf1;->u()Z", ":end", "return p2"]
        let output = VKDesignProfile.transform(cls: selector, signature: VKDesignProfile.selectionSignature, modifiers: ["public", "static"], body: body, patch: .vkNewDesign)
        XCTAssertEqual(output, ["    .locals 1", "    const/4 v0, 0x1", "    return v0"])
        XCTAssertNil(VKDesignProfile.transform(cls: selector, signature: VKDesignProfile.selectionSignature, modifiers: ["public", "static"], body: body.filter { !$0.contains("Lxsna/lt70;") }, patch: .vkNewDesign))
    }

    func testNewestSAKReadReferencesActualResultType() {
        let rule = SAKDatabaseProfile.rules[1]
        let code = SAKDatabaseProfile.readerCalls.map {
            "invoke-virtual {v0}, " + $0.replacingOccurrences(of: SAKDatabaseProfile.database, with: "Lxsna/lrp;").replacingOccurrences(of: SAKDatabaseProfile.batch, with: "Lxsna/pqz0;")
        } + SAKDatabaseProfile.readLiterals.map { "const-string v0, \"" + $0 + "\"" } + ["return-object v0"]
        let prefix = SAKDatabaseProfile.prefix(rule: rule, registers: ".locals 17", code: code, actualOwner: "Lxsna/lrp;")
        XCTAssertTrue(prefix?.contains("    new-instance v0, Lxsna/pqz0;") == true)
        XCTAssertNil(SAKDatabaseProfile.prefix(rule: rule, registers: ".locals 16", code: code, actualOwner: "Lxsna/lrp;"))
    }

    func testNewestMusicParserGuardedBranch() {
        let body = [".locals 22", "const-string v14, \"audio_background_limit\"",
                    "invoke-virtual {v9, v14}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z",
                    "invoke-virtual {v8, v10, v12}, Lorg/json/JSONObject;->optBoolean(Ljava/lang/String;Z)Z",
                    "move-result v9", "if-eqz v9, :disabled",
                    "invoke-virtual {v8, v11, v12}, Lorg/json/JSONObject;->optInt(Ljava/lang/String;I)I",
                    "move-result v8", "goto :join", ":disabled", "const/4 v8, -0x1", ":join",
                    "sget-object v9, Lxsna/lw61;->S:Lxsna/gbx;",
                    "invoke-static {v8}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;",
                    "move-result-object v8", "invoke-virtual {v0, v9, v8}, Lxsna/gqn;->f(Lxsna/zax;Ljava/lang/Object;)V"]
        let out = MusicLimitProfile.transform(cls: MusicLimitProfile.newestOwner, signature: MusicLimitProfile.signature, modifiers: ["public"], body: body)
        XCTAssertTrue(out?.contains("    goto/16 :disabled") == true)
        let bad = body.map { $0.replacingOccurrences(of: "Lxsna/gbx;", with: "Lxsna/other;") }
        XCTAssertNil(MusicLimitProfile.transform(cls: MusicLimitProfile.newestOwner, signature: MusicLimitProfile.signature, modifiers: ["public"], body: bad))
    }
}


extension VK62555CompatibilityTests {
    func testCoordinatedVKPatchesRequireStrictMode() throws {
        for patch in [Patch.vkSmartFeed, .vkOldDesign, .vkNewDesign] {
            XCTAssertTrue(CompatibilityCatalog.requiresStrictModification([.music, patch]))
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let manifest = root.appendingPathComponent("AndroidManifest.xml")
            let original = "<manifest package=\"com.vkontakte.android\"/>"
            try original.write(to: manifest, atomically: true, encoding: .utf8)
            XCTAssertThrowsError(try Engine.inspect(root: root, selected: [patch], analysisOnly: false, strict: false))
            XCTAssertEqual(try String(contentsOf: manifest, encoding: .utf8), original)
            let hit = Hit(patch: patch, file: "x", target: "partial", ruleID: "partial")
            let report = Report(package: "com.vkontakte.android", analysisOnly: true, selected: [patch],
                                hits: [hit], scannedFiles: 1, skippedFiles: 0,
                                versionName: "10.1", versionCode: "62555",
                                candidates: [], compatibility: [], strict: false)
            XCTAssertFalse(report.canApply)
        }
        XCTAssertFalse(CompatibilityCatalog.requiresStrictModification([.music, .video, .feed]))
    }

    func testNewestChronologyRejectsMixedBuildDuplicate() {
        let hits = VKChronology62293.newestSites.map { site, _ in
            Hit(patch: .vkSmartFeed, file: "new", target: site, ruleID: VKChronology62293.id(site))
        }
        XCTAssertEqual(hits.count, 5)
        XCTAssertTrue(CompatibilityCatalog.assess(selected: [.vkSmartFeed], hits: hits, candidates: [], profile: .vk, versionCode: "62555")[0].ready)
        let duplicate = Hit(patch: .vkSmartFeed, file: "old", target: VKChronology62293.preference, ruleID: VKChronology62293.id(VKChronology62293.preference))
        let result = CompatibilityCatalog.assess(selected: [.vkSmartFeed], hits: hits + [duplicate], candidates: [], profile: .vk, versionCode: "62555")[0]
        XCTAssertFalse(result.ready)
        XCTAssertEqual(result.ambiguousRules, [VKChronology62293.id(VKChronology62293.preference)])
    }
}
