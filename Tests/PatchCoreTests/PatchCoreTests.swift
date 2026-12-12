import XCTest
@testable import PatchCore

final class PatchCoreTests: XCTestCase {
    func smali(_ cls: String = "Lcom/vk/example/Flags;", _ method: String = "isAudioAdsEnabled()Z", body: String = "    .locals 1\n    const/4 v0, 0x1\n    return v0") -> String { ".class public \(cls)\n.super Ljava/lang/Object;\n.method public \(method)\n\(body)\n.end method\n" }
    func testMusicFlag() {
        let (out, hits) = Engine.transformSmali(smali(), selected: [.music], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("const/4 v0, 0x0"))
    }
    func testVideoAndFeed() {
        for (patch, method) in [(Patch.video, "isVideoAdsEnabled()Z"), (.feed, "isFeedAdsEnabled()Z")] { XCTAssertEqual(Engine.transformSmali(smali("Lcom/vkontakte/test;", method), selected: [patch], file: "x").1.count, 1) }
    }
    func testWrongSelection() { let input = smali(); XCTAssertEqual(Engine.transformSmali(input, selected: [.video], file: "x").0, input) }
    func testWrongNamespace() { let input = smali("Lcom/other/Test;"); XCTAssertEqual(Engine.transformSmali(input, selected: [.music], file: "x").0, input) }
    func testOverloadUntouched() { let input = smali("Lcom/vk/Test;", "isAudioAdsEnabled(I)Z"); XCTAssertEqual(Engine.transformSmali(input, selected: [.music], file: "x").0, input) }
    func testNonAdUntouched() { let input = smali("Lcom/vk/Test;", "isPremiumEnabled()Z"); XCTAssertEqual(Engine.transformSmali(input, selected: Set(Patch.allCases), file: "x").0, input) }
    func testSDK() { let input = smali("Lcom/google/android/gms/ads/BaseAdView;", "loadAd(Lcom/google/android/gms/ads/AdRequest;)V", body: "    .locals 0\n    nop\n    return-void"); let (out, hits) = Engine.transformSmali(input, selected: [.banners], file: "x"); XCTAssertEqual(hits.count, 1); XCTAssertFalse(out.contains("nop")) }
    func testAnnotationSkipped() { let input = smali(body: "    .locals 1\n    .annotation runtime Ltest;\n    .end annotation\n    const/4 v0, 0x1\n    return v0"); XCTAssertEqual(Engine.transformSmali(input, selected: [.music], file: "x").0, input) }
    func testIdempotence() { let (out, _) = Engine.transformSmali(smali(), selected: [.music], file: "x"); XCTAssertEqual(Engine.transformSmali(out, selected: [.music], file: "x").1.count, 0) }
    func testXML() {
        let input = "<LinearLayout xmlns:android=\"http://schemas.android.com/apk/res/android\"><View android:id=\"@+id/ad_banner\"/><View android:id=\"@+id/content\" android:visibility=\"visible\"/></LinearLayout>"
        let (out, hits) = Engine.transformLayout(input, selected: [.banners], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("android:visibility=\"gone\""), out); XCTAssertTrue(out.contains("android:visibility=\"visible\"")); XCTAssertEqual(Engine.transformLayout(out, selected: [.banners], file: "x").1.count, 0)
    }
    func testAnalysisAndWrite() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("smali_classes2"); try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try "<manifest package=\"com.vkontakte.android\"/>".write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let file = directory.appendingPathComponent("Flag.smali"); let source = smali(); try source.write(to: file, atomically: true, encoding: .utf8)
        let report = try Engine.inspect(root: root, selected: [.music, .video], analysisOnly: true, strict: false)
        XCTAssertEqual(report.hits.count, 1); XCTAssertEqual(report.missing, [.video]); XCTAssertEqual(try String(contentsOf: file), source)
        _ = try Engine.inspect(root: root, selected: [.music], analysisOnly: false, strict: false); XCTAssertNotEqual(try String(contentsOf: file), source)
    }
    func testWrongPackage() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try "<manifest package=\"other\"/>".write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Engine.inspect(root: root, selected: [.music], analysisOnly: true))
    }
}

extension PatchCoreTests {
    func testProfileAudioGetter() {
        let cls = "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;"
        let input = smali(cls, "g()Ljava/util/List;", body: "    .locals 1\n    iget-object v0, p0, \(cls)->typesAllowed:Ljava/util/List;\n    return-object v0")
        let (out, hits) = Engine.transformSmali(input, selected: [.music], file: "sample")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("Collections;->emptyList()"))
        XCTAssertEqual(Engine.transformSmali(out, selected: [.music], file: "sample").1.count, 0)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.video], file: "sample").0, input)
    }
    func testProfileObfuscatedVideoGetter() {
        let cls = "Lcom/vk/api/generated/video/dto/VideoVideoAdsInstreamSectionsDto;"
        for field in ["preroll", "midroll", "postroll"] {
            let input = smali(cls, "zz()Ljava/util/List;", body: "    .registers 2\n    .line 1\n    iget-object v0, p0, \(cls)->\(field):Ljava/util/List;\n    return-object v0")
            XCTAssertEqual(Engine.transformSmali(input, selected: [.video], file: "sample").1.count, 1)
        }
    }
    func testProfileRefusesUnexpectedFieldOrCode() {
        let cls = "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;"
        for body in ["iget-object v0, p0, \(cls)->other:Ljava/util/List;\nreturn-object v0", "iget-object v0, p0, \(cls)->sections:Ljava/util/List;\nnop\nreturn-object v0", "iget-object v0, p0, \(cls)->sections:Ljava/util/List;\nreturn-object p0"] {
            let input = smali(cls, "d()Ljava/util/List;", body: "    .locals 1\n" + body)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.music], file: "sample").0, input)
        }
    }
    func testMyTargetBanner() {
        let cls = "Lcom/my/target/ads/MyTargetView;"
        for method in ["load()V", "loadFromBid(Ljava/lang/String;)V"] {
            let input = smali(cls, method, body: "    .locals 0\n    nop\n    return-void")
            XCTAssertEqual(Engine.transformSmali(input, selected: [.banners], file: "sample").1.count, 1)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.music], file: "sample").0, input)
        }
    }
}

extension PatchCoreTests {
    private func filterInput(_ rule: ListFilterProfile.Rule, field: String = "items", annotation: Bool = false) -> String {
        let meta = annotation ? "    .annotation system Ldalvik/annotation/Signature;\n        value = {\"()Ljava/util/List;\"}\n    .end annotation\n" : ""
        return smali(rule.owner, "z()Ljava/util/List;", body: "    .locals 1\n" + meta + "    iget-object v0, p0, \(rule.owner)->\(field):Ljava/util/List;\n    return-object v0")
    }
    func testNewsFilterPreservesListAndAnnotation() {
        let rule = ListFilterProfile.rules[0], input = filterInput(rule, annotation: true)
        let (out, hits) = Engine.transformSmali(input, selected: [.feed], file: "x", availableClasses: Set(rule.excluded))
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(out.contains("instance-of v3, v4, " + rule.excluded[0]))
        XCTAssertTrue(out.contains("ArrayList;->add(Ljava/lang/Object;)Z"))
        XCTAssertTrue(out.contains(".annotation system Ldalvik/annotation/Signature;"))
        XCTAssertTrue(out.contains("if-eqz v0, :vkpatch_null"))
        XCTAssertEqual(Engine.transformSmali(out, selected: [.feed], file: "x").0, out)
    }
    func testClipsFilterAllEightTypes() {
        let rule = ListFilterProfile.rules[1], input = filterInput(rule)
        let (out, hits) = Engine.transformSmali(input, selected: [.clips], file: "x", availableClasses: Set(rule.excluded))
        XCTAssertEqual(hits.count, 1); XCTAssertEqual(rule.excluded.count, 8)
        for cls in rule.excluded { XCTAssertTrue(out.contains("instance-of v3, v4, " + cls)) }
        XCTAssertEqual(Engine.transformSmali(input, selected: [.feed], file: "x").0, input)
    }
    func testFiltersOnlyReferenceAvailableAdTypes() {
        let rule = ListFilterProfile.rules[1], input = filterInput(rule)
        let available = Set(rule.excluded.dropLast())
        let (output, hits) = Engine.transformSmali(input, selected: [.clips], file: "x", availableClasses: available)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(available.allSatisfy { output.contains("instance-of v3, v4, " + $0) })
        XCTAssertFalse(output.contains(rule.excluded.last!))
        XCTAssertEqual(Engine.transformSmali(input, selected: [.clips], file: "x", availableClasses: []).0, input)
    }
    func testMarusiaRulesPreserveConstructorAndRejectAnotherField() {
        for rule in VKFeatureRules.marusiaLists {
            let input = smali(rule.owner, rule.constructor, body: """
                .locals 0
                invoke-direct {p0}, Ljava/lang/Object;-><init>()V
                \(rule.assignment)
                return-void
            """)
            let (patched, hits) = Engine.transformSmali(input, selected: [.vkMarusia], file: "x", structuralOnly: true)
            XCTAssertEqual(hits.map(\.ruleID), [rule.id])
            XCTAssertTrue(patched.contains("move-result-object " + rule.register))
            XCTAssertTrue(patched.contains(rule.assignment))
            XCTAssertEqual(Engine.transformSmali(patched, selected: [.vkMarusia], file: "x", structuralOnly: true).1, [])
            let otherField = input.replacingOccurrences(of: rule.id, with: rule.owner + "->other")
            XCTAssertEqual(Engine.transformSmali(otherField, selected: [.vkMarusia], file: "x", structuralOnly: true).0, otherField)
        }
    }

    func testPromoBranchUsesExistingDisabledPathInRenamedMethod() {
        let rule = VKFeatureRules.rules[0]
        let videoFeatures = "Lcom/vk/toggle/features/VideoFeatures;"
        let input = smali("Lxsna/renamed;", "getPromo(Ljava/lang/Object;)Ljava/lang/Object;", body: """
            .locals 3
            sget-object v1, \(videoFeatures)->\(rule.flag):\(videoFeatures)
            invoke-virtual {v0, v1}, Lcom/vk/toggle/internal/ToggleManager;->b(Lcom/vk/toggle/b$a;)Z
            move-result v0
            if-eqz v0, :disabled
            const-string v2, "\(rule.preference)"
            return-object v2
            :disabled
            const/4 v2, 0x0
            return-object v2
        """)
        let (patched, hits) = Engine.transformSmali(input, selected: [.vkPopups], file: "x", structuralOnly: true)
        XCTAssertEqual(hits.map(\.ruleID), [rule.id])
        XCTAssertTrue(patched.contains("goto/32 :disabled"))
        let unrelated = input.replacingOccurrences(of: "\(rule.preference)\"", with: "\(rule.preference)_other\"")
        XCTAssertEqual(Engine.transformSmali(unrelated, selected: [.vkPopups], file: "x", structuralOnly: true).0, unrelated)
    }

    func testFiltersRejectWrongFieldAndStaticMethod() {
        for rule in ListFilterProfile.rules {
            let input = filterInput(rule, field: "profiles")
            XCTAssertEqual(Engine.transformSmali(input, selected: [rule.patch], file: "x").0, input)
            let staticInput = filterInput(rule).replacingOccurrences(of: ".method public ", with: ".method public static ")
            XCTAssertEqual(Engine.transformSmali(staticInput, selected: [rule.patch], file: "x").0, staticInput)
        }
    }
    func testOriginalProfilePreservesGenericAnnotation() {
        let cls = "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;"
        let input = smali(cls, "g()Ljava/util/List;", body: "    .locals 1\n    .annotation system Ldalvik/annotation/Signature;\n        value = {\"()Ljava/util/List;\"}\n    .end annotation\n    iget-object v0, p0, \(cls)->sections:Ljava/util/List;\n    return-object v0")
        let (out, hits) = Engine.transformSmali(input, selected: [.music], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains(".annotation system Ldalvik/annotation/Signature;"))
    }
    func testInspectRequiresPublicClassFile() throws {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let dir = root.appendingPathComponent("smali_classes19")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try "<manifest package=\"com.vkontakte.android\"/>".write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let rule = ListFilterProfile.rules[0]
        try filterInput(rule).write(to: dir.appendingPathComponent("Response.smali"), atomically: true, encoding: .utf8)
        XCTAssertEqual(try Engine.inspect(root: root, selected: [.feed], analysisOnly: true).hits.count, 0)
        let cls = rule.excluded[0], file = dir.appendingPathComponent(String(cls.dropFirst().dropLast()) + ".smali")
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try ".class public final \(cls)\n.super Ljava/lang/Object;\n".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertEqual(try Engine.inspect(root: root, selected: [.feed], analysisOnly: true).hits.count, 1)
    }
}

extension PatchCoreTests {
    func testScanPathNormalizesOnlySystemAliases() {
        #if os(macOS)
        XCTAssertEqual(Engine.scanPath("/var/folders/test"), "/private/var/folders/test")
        XCTAssertEqual(Engine.scanPath("/private/var/folders/test"), "/private/var/folders/test")
        XCTAssertEqual(Engine.scanPath("/tmp/test"), "/private/tmp/test")
        XCTAssertEqual(Engine.scanPath("/various/test"), "/various/test")
        #else
        XCTAssertEqual(Engine.scanPath("/var/folders/test"), "/var/folders/test")
        #endif
        XCTAssertEqual(Engine.scanPath("/work/smali/link"), "/work/smali/link")
    }

    func testInspectThroughSymlink() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: base) }
        let real = base.appendingPathComponent("real"), link = base.appendingPathComponent("alias")
        let smaliDir = real.appendingPathComponent("smali_classes2")
        try fm.createDirectory(at: smaliDir, withIntermediateDirectories: true)
        try "<manifest package=\"com.vkontakte.android\"/>".write(to: real.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        try smali().write(to: smaliDir.appendingPathComponent("Flags.smali"), atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: link, withDestinationURL: real)
        let report = try Engine.inspect(root: link, selected: [.music], analysisOnly: true, strict: false)
        XCTAssertEqual(report.hits.map(\.file), ["smali_classes2/Flags.smali"])
    }
    func testDiscoverCompleteBundledToolchain() throws {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let bin = root.appendingPathComponent("Toolchain/bin")
        try fm.createDirectory(at: bin, withIntermediateDirectories: true)
        for name in ["apktool", "zipalign", "apksigner", "keytool"] {
            let url = bin.appendingPathComponent(name)
            try "#!/bin/sh\nexit 0\n".write(to: url, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        let tools = Tools.discover(resourceURL: root)
        XCTAssertEqual(tools.apktool, bin.appendingPathComponent("apktool").path)
        XCTAssertEqual(tools.keytool, bin.appendingPathComponent("keytool").path)
        XCTAssertEqual(tools.zipalign, bin.appendingPathComponent("zipalign").path)
        XCTAssertEqual(tools.apksigner, bin.appendingPathComponent("apksigner").path)
    }
}

extension PatchCoreTests {
    private func audioFixture(_ root: URL, fields: [String]) throws -> URL {
        let fm = FileManager.default, dir = root.appendingPathComponent("smali_classes2")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"com.vkontakte.android\" android:versionName=\"10.1\" android:versionCode=\"70000\"/>".write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let cls = "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;"
        let source = ".class public \(cls)\n.super Ljava/lang/Object;\n" + fields.enumerated().map { index, field in
            ".method public obfuscated\(index)()Ljava/util/List;\n    .locals 1\n    iget-object v0, p0, \(cls)->\(field):Ljava/util/List;\n    return-object v0\n.end method\n"
        }.joined()
        let url = dir.appendingPathComponent("Audio.smali")
        try source.write(to: url, atomically: true, encoding: .utf8)
        try smali().write(to: dir.appendingPathComponent("Generic.smali"), atomically: true, encoding: .utf8)
        return url
    }
    func testStructuralCompatibilityAcrossVersion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try audioFixture(root, fields: ["sections", "typesAllowed"])
        let before = try String(contentsOf: file)
        let report = try Engine.inspect(root: root, selected: [.music], analysisOnly: true)
        XCTAssertTrue(report.canApply); XCTAssertEqual(report.versionCode, "70000")
        XCTAssertEqual(report.compatibility.first?.matched, 2); XCTAssertEqual(report.candidates.count, 1)
        XCTAssertEqual(try String(contentsOf: file), before)
        let applied = try Engine.inspect(root: root, selected: [.music], analysisOnly: false)
        XCTAssertTrue(applied.canApply)
        XCTAssertTrue(try String(contentsOf: file).contains("Collections;->emptyList()"))
        let generic = file.deletingLastPathComponent().appendingPathComponent("Generic.smali")
        XCTAssertEqual(try String(contentsOf: generic), smali())
    }
    func testPartialCoverageBlocksAllWrites() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try audioFixture(root, fields: ["sections"])
        let before = try String(contentsOf: file)
        let report = try Engine.inspect(root: root, selected: [.music], analysisOnly: false)
        XCTAssertFalse(report.canApply); XCTAssertEqual(report.compatibility.first?.missingRules.count, 1)
        XCTAssertEqual(try String(contentsOf: file), before)
    }
    func testDuplicateCoverageBlocksAllWrites() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try audioFixture(root, fields: ["sections", "typesAllowed", "sections"])
        let before = try String(contentsOf: file)
        let report = try Engine.inspect(root: root, selected: [.music], analysisOnly: false)
        XCTAssertFalse(report.canApply); XCTAssertEqual(report.compatibility.first?.ambiguousRules.count, 1)
        XCTAssertEqual(try String(contentsOf: file), before)
    }
    func testCandidatesNeverAppliedByStrictMode() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try audioFixture(root, fields: [])
        let report = try Engine.inspect(root: root, selected: [.music], analysisOnly: false)
        XCTAssertFalse(report.canApply); XCTAssertEqual(report.hits.count, 0); XCTAssertEqual(report.candidates.count, 1)
    }
    func testMissingOtherCategoryBlocksAllWrites() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try audioFixture(root, fields: ["sections", "typesAllowed"])
        let before = try String(contentsOf: file)
        let report = try Engine.inspect(root: root, selected: [.music, .video], analysisOnly: false)
        XCTAssertFalse(report.canApply); XCTAssertEqual(try String(contentsOf: file), before)
    }
}

extension PatchCoreTests {
    func testTelemetryExactStaticReportPreservesAnnotations() {
        let cls = PrivacyProfile.metrica
        let input = smali(cls, "reportEvent(Ljava/lang/String;Ljava/util/Map;)V", body: "    .locals 0\n    .annotation system Ldalvik/annotation/Signature;\n        value = {\"test\"}\n    .end annotation\n    nop\n    return-void").replacingOccurrences(of: ".method public ", with: ".method public static ")
        let (out, hits) = Engine.transformSmali(input, selected: [.telemetry], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains(".annotation system")); XCTAssertFalse(out.contains("nop"))
        XCTAssertEqual(Engine.transformSmali(out, selected: [.telemetry], file: "x").1.count, 0)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.tracking], file: "x").0, input)
    }
    func testForceTrackingFalse() {
        let input = smali(PrivacyProfile.metrica, "setDataSendingEnabled(Z)V", body: "    .locals 0\n    invoke-static {p0}, Ltest/Example;->set(Z)V\n    return-void").replacingOccurrences(of: ".method public ", with: ".method public static ")
        let (out, hits) = Engine.transformSmali(input, selected: [.tracking], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("const/4 p0, 0x0")); XCTAssertTrue(out.contains("invoke-static {p0}"))
        XCTAssertEqual(Engine.transformSmali(out, selected: [.tracking], file: "x").1.count, 0)
    }
    func testBuilderPreservesOriginalCreation() {
        let cls = PrivacyProfile.builder
        let input = smali(cls, "build()Lio/appmetrica/analytics/AppMetricaConfig;", body: "    .locals 2\n    new-instance v0, Lio/appmetrica/analytics/AppMetricaConfig;\n    const/4 v1, 0x0\n    invoke-direct {v0, p0, v1}, Lio/appmetrica/analytics/AppMetricaConfig;-><init>(\(cls)I)V\n    return-object v0")
        let (out, hits) = Engine.transformSmali(input, selected: [.tracking], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("withDataSendingEnabled(Z)")); XCTAssertTrue(out.contains("new-instance v0"))
        XCTAssertEqual(Engine.transformSmali(out, selected: [.tracking], file: "x").1.count, 0)
    }
    func testVPNStatFieldOnly() {
        let cls = "Lcom/vk/stat/scheme/CommonAudioStat$TypeAudioInputLagItem;"
        let input = smali(cls, "v()Z", body: "    .locals 1\n    iget-boolean v0, p0, \(cls)->isVpn:Z\n    return v0")
        let (out, hits) = Engine.transformSmali(input, selected: [.vpnPrivacy], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("const/4 v0, 0x0"))
        XCTAssertEqual(Engine.transformSmali(input.replacingOccurrences(of: "isVpn:Z", with: "other:Z"), selected: [.vpnPrivacy], file: "x").1.count, 0)
    }
    func testMusicPopupDoesNotChangeLimit() {
        let cls = PrivacyProfile.music
        let input = smali(cls, "<init>(Ljava/lang/Boolean;Ljava/lang/Integer;)V", body: "    .locals 0\n    invoke-direct {p0}, Ljava/lang/Object;-><init>()V\n    iput-object p1, p0, \(cls)->showSubscriptionWindow:Ljava/lang/Boolean;\n    iput-object p2, p0, \(cls)->audioBackgroundLimit:Ljava/lang/Integer;\n    return-void")
        let (out, hits) = Engine.transformSmali(input, selected: [.musicPopup], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("sget-object p1")); XCTAssertTrue(out.contains("iput-object p2, p0, \(cls)->audioBackgroundLimit"))
    }
    func testPrivacyCatalogCounts() {
        XCTAssertEqual(CompatibilityCatalog.expected(.telemetry).count, 18)
        XCTAssertEqual(CompatibilityCatalog.expected(.tracking).count, 12)
        XCTAssertEqual(CompatibilityCatalog.expected(.vpnPrivacy).count, 5)
        XCTAssertEqual(CompatibilityCatalog.expected(.musicPopup).count, 1)
    }
}

extension PatchCoreTests {
    func testManifestPrivacyKeepsUnrelatedPermissionsAndPush() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("AndroidManifest.xml")
        let source = "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"com.vkontakte.android\"><uses-permission android:name=\"com.google.android.gms.permission.AD_ID\"/><uses-permission android:name=\"android.permission.QUERY_ALL_PACKAGES\"/><uses-permission-sdk-23 android:name=\"android.permission.ACCESS_ADSERVICES_AD_ID\"/><uses-permission android:name=\"android.permission.INTERNET\"/><queries><package android:name=\"com.example.integration\"/></queries><application><meta-data android:name=\"firebase_analytics_collection_deactivated\" android:value=\"false\"/><meta-data android:name=\"firebase_messaging_auto_init_enabled\" android:value=\"true\"/></application></manifest>"
        try source.write(to: file, atomically: true, encoding: .utf8)
        let analysis = try Engine.inspect(root: root, selected: [.manifestPrivacy], analysisOnly: true)
        XCTAssertTrue(analysis.canApply); XCTAssertEqual(analysis.hits.count, 6)
        XCTAssertEqual(try String(contentsOf: file), source)
        XCTAssertTrue(try Engine.inspect(root: root, selected: [.manifestPrivacy], analysisOnly: false).canApply)
        let patched = try String(contentsOf: file)
        XCTAssertFalse(patched.contains("permission.AD_ID"))
        XCTAssertFalse(patched.contains("QUERY_ALL_PACKAGES"))
        XCTAssertFalse(patched.contains("ACCESS_ADSERVICES_AD_ID"))
        XCTAssertTrue(patched.contains("com.example.integration"))
        XCTAssertTrue(patched.contains("android.permission.INTERNET"))
        XCTAssertTrue(patched.contains("firebase_messaging_auto_init_enabled"))
        XCTAssertTrue(patched.contains("firebase_crashlytics_collection_enabled"))
        _ = try Engine.inspect(root: root, selected: [.manifestPrivacy], analysisOnly: false)
        XCTAssertEqual(try String(contentsOf: file), patched)
    }
    func testManifestPrivacyFailsClosedWithDuplicateMetadata() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("AndroidManifest.xml")
        let source = "<manifest xmlns:a=\"http://schemas.android.com/apk/res/android\" package=\"com.vkontakte.android\"><application><meta-data a:name=\"firebase_crashlytics_collection_enabled\" a:value=\"true\"/><meta-data a:name=\"firebase_crashlytics_collection_enabled\" a:value=\"false\"/></application></manifest>"
        try source.write(to: file, atomically: true, encoding: .utf8)
        XCTAssertFalse(try Engine.inspect(root: root, selected: [.manifestPrivacy], analysisOnly: false).canApply)
        XCTAssertEqual(try String(contentsOf: file), source)
    }
    func testVKInternalReportRequiresBothMarkers() {
        let cls = "Lcom/vk/stat/AppStartReporter;"
        let body = "    .locals 1\n    invoke-virtual {v0}, Lcom/vk/stat/model/DevNullEventKey;->h()Ljava/lang/String;\n    invoke-direct {v0}, Lcom/vk/stat/scheme/SchemeStat$TypeDevNullItem;-><init>()V\n    return-void"
        let input = smali(cls, "e(Lxsna/zx3;)V", body: body).replacingOccurrences(of: ".method public ", with: ".method public static ")
        XCTAssertEqual(Engine.transformSmali(input, selected: [.vkStats], file: "x").1.count, 1)
        XCTAssertEqual(Engine.transformSmali(input.replacingOccurrences(of: "DevNullEventKey", with: "OtherKey"), selected: [.vkStats], file: "x").1.count, 0)
    }
    func testVPNPayloadPreservesOtherFieldsAndRefusesLaterRegisterUse() {
        let rule = PrivacyProfile.rules.first { $0.patch == .vpnPayload && $0.signature.hasPrefix("<init>(JJJ") }!
        let body = "    .locals 0\n    invoke-direct {p0}, Ljava/lang/Object;-><init>()V\n    iput-object p8, p0, \(rule.owner)->isVpn:Ljava/lang/Boolean;\n    iput-object p9, p0, \(rule.owner)->other:Ljava/lang/String;\n    return-void"
        let input = smali(rule.owner, rule.signature, body: body)
        let (out, hits) = Engine.transformSmali(input, selected: [.vpnPayload], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(out.contains("sget-object p8, Ljava/lang/Boolean;->FALSE"))
        XCTAssertTrue(out.contains("iput-object p9, p0, \(rule.owner)->other"))
        XCTAssertEqual(Engine.transformSmali(out, selected: [.vpnPayload], file: "x").1.count, 0)
        XCTAssertEqual(Engine.transformSmali(input.replacingOccurrences(of: "iput-object p9", with: "iput-object p8"), selected: [.vpnPayload], file: "x").1.count, 0)
    }
    func testNewPrivacyCatalogCounts() {
        XCTAssertEqual(CompatibilityCatalog.expected(.extendedTelemetry).count, 15)
        XCTAssertEqual(CompatibilityCatalog.expected(.vkStats).count, 3)
        XCTAssertEqual(CompatibilityCatalog.expected(.vpnPayload).count, 4)
        XCTAssertEqual(CompatibilityCatalog.expected(.manifestPrivacy).count, 6)
    }
}

extension PatchCoreTests {
    private func musicLimitFixture() -> String {
        smali(MusicLimitProfile.owner, MusicLimitProfile.signature, body: """
            .locals 22
            const-string v14, "audio_background_limit"
            invoke-virtual {v9, v14}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
            move-result v9
            if-nez v9, :audio_limit
            goto/16 :other
            :audio_limit
            invoke-virtual {v8, v10, v12}, Lorg/json/JSONObject;->optBoolean(Ljava/lang/String;Z)Z
            move-result v9
            if-eqz v9, :disabled
            invoke-virtual {v8, v11, v12}, Lorg/json/JSONObject;->optInt(Ljava/lang/String;I)I
            move-result v8
            goto :store
            :disabled
            const/4 v8, -0x1
            :store
            sget-object v9, Lxsna/dq61;->S:Lxsna/nax;
            invoke-static {v8}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
            move-result-object v8
            invoke-virtual {v0, v9, v8}, Lxsna/ton;->f(Lxsna/gax;Ljava/lang/Object;)V
            :other
            return-void
        """)
    }
    func testMusicLimitUsesExistingDisabledBranch() {
        let input = musicLimitFixture()
        let (output, hits) = Engine.transformSmali(input, selected: [.localMusicLimit], file: "x")
        XCTAssertEqual(hits.map(\.ruleID), [MusicLimitProfile.ruleID])
        XCTAssertEqual(output.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }, input.replacingOccurrences(of: "if-eqz v9, :disabled", with: "goto/16 :disabled").components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) })
        XCTAssertEqual(Engine.transformSmali(output, selected: [.localMusicLimit], file: "x").1.count, 0)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.music], file: "x").0, input)
    }
    func testMusicLimitRefusesDifferentSettingOrBranch() {
        for input in [
            musicLimitFixture().replacingOccurrences(of: "audio_background_limit", with: "another_limit"),
            musicLimitFixture().replacingOccurrences(of: "const/4 v8, -0x1", with: "const/4 v8, 0x0"),
            musicLimitFixture().replacingOccurrences(of: "if-eqz v9, :disabled", with: "if-eqz v9, :other"),
            musicLimitFixture().replacingOccurrences(of: "->S:Lxsna/nax;", with: "->T:Lxsna/nax;")
        ] {
            XCTAssertEqual(Engine.transformSmali(input, selected: [.localMusicLimit], file: "x").0, input)
        }
    }
    func testAudioLagStatPrimitiveField() {
        let rule = PrivacyProfile.rules.first { $0.patch == .vpnPayload && $0.owner.contains("TypeAudioInputLagItem;") }!
        let body = "    .locals 0\n    invoke-direct {p0}, Ljava/lang/Object;-><init>()V\n    iput-boolean p9, p0, \(rule.owner)->isVpn:Z\n    return-void"
        let input = smali(rule.owner, rule.signature, body: body)
        let (output, hits) = Engine.transformSmali(input, selected: [.vpnPayload], file: "x")
        XCTAssertEqual(hits.count, 1); XCTAssertTrue(output.contains("const/4 p9, 0x0"))
        XCTAssertEqual(Engine.transformSmali(output, selected: [.vpnPayload], file: "x").1.count, 0)
        let unsafe = input.replacingOccurrences(of: "return-void", with: "move v1, v9\n    return-void")
        XCTAssertEqual(Engine.transformSmali(unsafe, selected: [.vpnPayload], file: "x").0, unsafe)
    }
    func testMusicLimitCatalog() {
        XCTAssertEqual(CompatibilityCatalog.expected(.localMusicLimit), [MusicLimitProfile.ruleID])
    }
}

extension PatchCoreTests {
    func testInternalTelemetryCatalog() {
        XCTAssertEqual(CompatibilityCatalog.expected(.reporterTelemetry).count, 27)
        XCTAssertEqual(CompatibilityCatalog.expected(.contactStats).count, 3)
        XCTAssertEqual(Set(InternalTelemetryProfile.rules.map(\.id)).count, 30)
    }
    func testInternalReportRequiresExactDispatch() {
        let owner = InternalTelemetryProfile.u2
        let signature = "reportEvent(Ljava/lang/String;)V"
        let marker = InternalTelemetryProfile.giEvent
        let body = "    .locals 0\n    invoke-virtual {p0}, \(marker)\n    return-void"
        let input = smali(owner, signature, body: body)
        let (out, hits) = Engine.transformSmali(input, selected: [.reporterTelemetry], file: "x")
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(out.contains("invoke-virtual"))
        XCTAssertTrue(out.contains("return-void"))
        XCTAssertEqual(Engine.transformSmali(input, selected: [.telemetry], file: "x").0, input)
        XCTAssertEqual(Engine.transformSmali(out, selected: [.reporterTelemetry], file: "x").1.count, 0)
        let changed = input.replacingOccurrences(of: marker, with: marker + "Extra")
        XCTAssertEqual(Engine.transformSmali(changed, selected: [.reporterTelemetry], file: "x").0, changed)
    }
    func testAllInternalRulesCheckEveryMarker() {
        for rule in InternalTelemetryProfile.rules {
            guard case let .guardedNoReport(isStatic, markers) = rule.action else { XCTFail("Unexpected action"); continue }
            let body = (["    .locals 0"] + markers.map { "    invoke-virtual {p0}, " + $0 } + ["    return-void"]).joined(separator: "\n")
            var input = smali(rule.owner, rule.signature, body: body)
            if isStatic { input = input.replacingOccurrences(of: ".method public ", with: ".method public static ") }
            XCTAssertEqual(Engine.transformSmali(input, selected: [rule.patch], file: "fixture").1.map(\.ruleID), [rule.id], rule.id)
            for marker in markers {
                let changed = input.replacingOccurrences(of: marker, with: "Lexample/Other;->a()V")
                XCTAssertEqual(Engine.transformSmali(changed, selected: [rule.patch], file: "fixture").0, changed, rule.id)
            }
        }
    }
    func testContactRuleDoesNotMatchActualSyncMethod() {
        let input = smali(InternalTelemetryProfile.contacts, "syncContacts()V", body: "    .locals 0\n    invoke-static {}, Lxsna/fs7;->n()Lxsna/oqy0;\n    return-void")
        XCTAssertEqual(Engine.transformSmali(input, selected: [.contactStats], file: "x").0, input)
    }
}

extension PatchCoreTests {
    func testNativeTelemetryCatalog() {
        XCTAssertEqual(CompatibilityCatalog.expected(.nativeDiagnostics).count, 2)
        XCTAssertEqual(CompatibilityCatalog.expected(.measurementTelemetry).count, 3)
        XCTAssertEqual(CompatibilityCatalog.expected(.vkEventTracking).count, 1)
    }
    func testNativeTelemetryExactWrappers() {
        for rule in NativeTelemetryProfile.rules {
            guard case let .guardedNoReport(isStatic, markers) = rule.action else { XCTFail("unexpected rule"); continue }
            let body = (["    .locals 0"] + markers.map { "    invoke-\(isStatic ? "static" : "virtual") {}, " + $0 } + ["    return-void"]).joined(separator: "\n")
            var input = smali(rule.owner, rule.signature, body: body)
            if isStatic { input = input.replacingOccurrences(of: ".method public ", with: ".method public static ") }
            let (out, hits) = Engine.transformSmali(input, selected: [rule.patch], file: "fixture")
            XCTAssertEqual(hits.map(\.ruleID), [rule.id], rule.id)
            XCTAssertEqual(Engine.transformSmali(out, selected: [rule.patch], file: "fixture").1.count, 0)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.music], file: "fixture").0, input)
            for marker in markers {
                let changed = input.replacingOccurrences(of: marker, with: "Lexample/Other;->a()V")
                XCTAssertEqual(Engine.transformSmali(changed, selected: [rule.patch], file: "fixture").0, changed)
            }
        }
    }
    func testNativeStatsAndSharedDispatchAreUntouched() {
        let entries = [(NativeTelemetryProfile.metrics, "nativeEnable()V"), (NativeTelemetryProfile.metrics, "getAndReset()Lorg/webrtc/Metrics;"), (NativeTelemetryProfile.tracker, "m(Lxsna/egz;)V"), (NativeTelemetryProfile.tracker, "u()V")]
        for (owner, signature) in entries {
            let input = smali(owner, signature)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.nativeDiagnostics, .measurementTelemetry, .vkEventTracking], file: "x").0, input)
        }
    }
}

extension PatchCoreTests {
    private func sequenceFixture(_ index: Int) -> String {
        let rule = SequenceTelemetryProfile.rules[index]
        let calls = index == 0 ? SequenceTelemetryProfile.queueCalls : SequenceTelemetryProfile.senderCalls
        let literals = index == 0
            ? ["    const-string v0, \"INSERT INTO events(\\n    sequence_id) VALUES (?)\"",
               "    const-string v0, \"UPDATE sequence SET sequence_number = ? WHERE sequence_id = ?\"",
               "    const-string v0, \"Sequence analytics\""]
            : ["    const-string v0, \"POST\"", "    sget-object v0, \(SequenceTelemetryProfile.emptyResult)->a:\(SequenceTelemetryProfile.emptyResult)"]
        let body = (["    .locals 1"] + literals + calls.map { "    invoke-virtual {p0}, " + $0 } + [index == 0 ? "    return-void" : "    return-object v0"]).joined(separator: "\n")
        return smali(rule.owner, rule.signature, body: body)
    }
    func testSequenceTelemetryCatalog() {
        XCTAssertEqual(CompatibilityCatalog.expected(.sequenceTelemetry), Set(SequenceTelemetryProfile.rules.map(\.id)))
        XCTAssertEqual(CompatibilityCatalog.expected(.sequenceTelemetry).count, 2)
    }
    func testSequenceQueueStopsRecording() {
        let input = sequenceFixture(0)
        let (output, hits) = Engine.transformSmali(input, selected: [.sequenceTelemetry], file: "db")
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("executeInsert"))
        XCTAssertTrue(output.contains("return-void"))
        XCTAssertEqual(Engine.transformSmali(output, selected: [.sequenceTelemetry], file: "db").1.count, 0)
        let unrelated = input.replacingOccurrences(of: "INSERT INTO events(", with: "INSERT INTO messages(")
        XCTAssertEqual(Engine.transformSmali(unrelated, selected: [.sequenceTelemetry], file: "db").0, unrelated)
    }
    func testSequenceSenderDiscardsWithoutHTTP() {
        let input = sequenceFixture(1)
        let (output, hits) = Engine.transformSmali(input, selected: [.sequenceTelemetry], file: "sender")
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("Lokhttp3/"))
        XCTAssertTrue(output.contains("new-instance v0, " + SequenceTelemetryProfile.consumedResult))
        XCTAssertTrue(output.contains("sget-object v0, " + SequenceTelemetryProfile.emptyResult))
        XCTAssertEqual(Engine.transformSmali(output, selected: [.sequenceTelemetry], file: "sender").1.count, 0)
    }
    func testSequenceRefusesUnverifiedCallAndWrongSelection() {
        for index in 0...1 {
            let input = sequenceFixture(index)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.telemetry], file: "x").0, input)
            for call in (index == 0 ? SequenceTelemetryProfile.queueCalls : SequenceTelemetryProfile.senderCalls) {
                let unknown = input.replacingOccurrences(of: call, with: "Lexample/Other;->a()V")
                XCTAssertEqual(Engine.transformSmali(unknown, selected: [.sequenceTelemetry], file: "x").0, unknown)
            }
        }
    }
    func testSequenceWorkerCleanupRemains() {
        let input = smali("Lcom/vk/stat/background/StatSendPeriodicWorkWithStatInit;", "b()V", body: "    .locals 1\n    invoke-virtual {v0}, Lxsna/cry0;->e(Lxsna/a4k0;)V\n    return-void")
        XCTAssertEqual(Engine.transformSmali(input, selected: [.sequenceTelemetry], file: "worker").0, input)
    }
}

extension PatchCoreTests {
    func testAnalyticsDispatchCatalog() {
        XCTAssertEqual(CompatibilityCatalog.expected(.measurementDispatch).count, 3)
        XCTAssertEqual(CompatibilityCatalog.expected(.vkTrackerDispatch).count, 1)
    }
    func testAnalyticsDispatchRequiresEveryCall() {
        for rule in AnalyticsDispatchProfile.rules {
            guard case let .guardedNoReport(isStatic, markers) = rule.action else { XCTFail("unexpected rule"); continue }
            XCTAssertFalse(isStatic)
            let body = (["    .locals 0"] + markers.map { "    invoke-interface/range {p0 .. p0}, " + $0 } + ["    return-void"]).joined(separator: "\n")
            let input = smali(rule.owner, rule.signature, body: body)
            let (out, hits) = Engine.transformSmali(input, selected: [rule.patch], file: "fixture")
            XCTAssertEqual(hits.map(\.ruleID), [rule.id], rule.id)
            XCTAssertFalse(out.contains("invoke-interface"))
            XCTAssertEqual(Engine.transformSmali(out, selected: [rule.patch], file: "fixture").1.count, 0)
            for marker in markers {
                let changed = input.replacingOccurrences(of: marker, with: "Lexample/Other;->a()V")
                XCTAssertEqual(Engine.transformSmali(changed, selected: [rule.patch], file: "fixture").0, changed)
            }
            XCTAssertEqual(Engine.transformSmali(input, selected: [.sequenceTelemetry], file: "fixture").0, input)
        }
    }
    func testAnalyticsPreservesCleanupAndSharedExecutors() {
        for (owner, signature) in [
            (AnalyticsDispatchProfile.google + "zzco;", "zza()V"),
            (AnalyticsDispatchProfile.google + "zzef;", "zzV(" + AnalyticsDispatchProfile.google + "zzdu;)V"),
            (AnalyticsDispatchProfile.tracker, "m(Lxsna/egz;)V"),
            ("Lxsna/cry0;", "d(Lxsna/fqy0$a;ZZLxsna/yim0;Z)V")
        ] {
            let input = smali(owner, signature)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.measurementDispatch, .vkTrackerDispatch], file: "fixture").0, input)
        }
    }
}

extension PatchCoreTests {
    private func sakFixture(_ index: Int, registerOverride: String? = nil) -> String {
        let rule = SAKDatabaseProfile.rules[index]
        let calls = index == 0 ? SAKDatabaseProfile.writerCalls : SAKDatabaseProfile.readerCalls
        let literals = index == 0 ? SAKDatabaseProfile.writeLiterals : SAKDatabaseProfile.readLiterals
        let defaultRegisters: String = index == 0 ? "    .locals 5" : "    .locals 17"
        var lines: [String] = [registerOverride ?? defaultRegisters]
        for literal in literals {
            lines.append("    const-string v0, \"" + literal + "\"")
        }
        for call in calls {
            lines.append("    invoke-virtual {p0}, " + call)
        }
        lines.append(index == 0 ? "    return v0" : "    return-object v0")
        let body = lines.joined(separator: "\n")
        return smali(rule.owner, rule.signature, body: body)
    }
    func testSAKCatalog() {
        XCTAssertEqual(CompatibilityCatalog.expected(.sakDatabasePrivacy), Set(SAKDatabaseProfile.rules.map(\.id)))
        XCTAssertEqual(SAKDatabaseProfile.tables.count, 6)
    }
    func testSAKBlocksOnlyKnownTablesAndPreservesFallback() {
        for index in 0...1 {
            let input = sakFixture(index)
            let (output, hits) = Engine.transformSmali(input, selected: [.sakDatabasePrivacy], file: "fixture")
            XCTAssertEqual(hits.map(\.ruleID), [SAKDatabaseProfile.rules[index].id])
            for table in SAKDatabaseProfile.tables {
                XCTAssertTrue(output.contains("const-string v0, \"" + table + "\""))
            }
            let originalBody = input.components(separatedBy: "\n").dropFirst(4).dropLast(2).joined(separator: "\n")
            XCTAssertTrue(output.contains("    :vkpatch_sak_privacy_continue\n" + originalBody))
            XCTAssertTrue(output.contains("move-object/from16 v1, p1"))
            XCTAssertEqual(Engine.transformSmali(output, selected: [.sakDatabasePrivacy], file: "fixture").0, output)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.sequenceTelemetry], file: "fixture").0, input)
            if index == 0 { XCTAssertTrue(output.contains("const/4 v0, 0x0\n    return v0")) }
            else { XCTAssertTrue(output.contains("invoke-direct {v0, v1, v2, v2}, " + SAKDatabaseProfile.emptyConstructor)) }
        }
    }
    func testSAKRefusesDifferentSchemaOrRegisters() {
        for index in 0...1 {
            let input = sakFixture(index)
            let calls = index == 0 ? SAKDatabaseProfile.writerCalls : SAKDatabaseProfile.readerCalls
            let literals = index == 0 ? SAKDatabaseProfile.writeLiterals : SAKDatabaseProfile.readLiterals
            for call in calls {
                let changed = input.replacingOccurrences(of: call, with: "Lexample/Other;->x()V")
                XCTAssertEqual(Engine.transformSmali(changed, selected: [.sakDatabasePrivacy], file: "fixture").0, changed)
            }
            for literal in literals {
                let changed = input.replacingOccurrences(of: "\"" + literal + "\"", with: "\"unrelated\"")
                XCTAssertEqual(Engine.transformSmali(changed, selected: [.sakDatabasePrivacy], file: "fixture").0, changed)
            }
            let changed = sakFixture(index, registerOverride: "    .locals 2")
            XCTAssertEqual(Engine.transformSmali(changed, selected: [.sakDatabasePrivacy], file: "fixture").0, changed)
        }
    }
    func testSAKDoesNotPatchSharedSenderOrCleanup() {
        for (owner, signature) in [
            ("Lxsna/cry0;", "d(Lxsna/fqy0$a;ZZLxsna/yim0;Z)V"),
            (SAKDatabaseProfile.database, "d(Ljava/lang/String;)V"),
            (SAKDatabaseProfile.database, "g(ZZ)Ljava/lang/String;"),
            ("Lcom/vk/superapp/api/analytics/RegistrationStatParamsFactory;", "a()Ljava/util/ArrayList;")
        ] {
            let input = smali(owner, signature)
            XCTAssertEqual(Engine.transformSmali(input, selected: [.sakDatabasePrivacy], file: "fixture").0, input)
        }
    }
}

extension PatchCoreTests {
    func testWholeCatalogHasDistinctRulesAcrossAllCategories() throws {
        try RuleCatalog.validate()
        XCTAssertEqual(Set(RuleCatalog.entries.map(\.ruleID)).count, RuleCatalog.entries.count)
        XCTAssertEqual(Set(RuleCatalog.entries.map(\.patch)), Set(Patch.allCases))
        XCTAssertTrue(CompatibilityCatalog.expected(.vkRecommendations).contains(VKNewsfeedProfile.recommendationID))
        XCTAssertTrue(CompatibilityCatalog.expected(.vkSmartFeed).contains(VKNewsfeedProfile.smartID))
        XCTAssertEqual(PrivacyProfile.byID.count, PrivacyProfile.rules.count)
    }
    func testCatalogRejectsCrossCategoryCollisionAndMissingCategory() {
        let first = RuleCatalog.entries[0]
        let other = Patch.allCases.first { $0 != first.patch }!
        XCTAssertThrowsError(try RuleCatalog.validate(RuleCatalog.entries + [CatalogEntry(patch: other, ruleID: first.ruleID)]))
        XCTAssertThrowsError(try RuleCatalog.validate(RuleCatalog.entries.filter { $0.patch != first.patch }))
    }
    func testPreflightRejectsUnexpectedRuleEvenWhenExpectedRuleExists() {
        let expected = CompatibilityCatalog.expected(.localMusicLimit).first!
        let hits = [
            Hit(patch: .localMusicLimit, file: "a.smali", target: "targetA", ruleID: expected),
            Hit(patch: .localMusicLimit, file: "a.smali", target: "targetB", ruleID: "unknown")
        ]
        let result = CompatibilityCatalog.assess(selected: [.localMusicLimit], hits: hits, candidates: [])
        XCTAssertEqual(result.first?.matched, 1)
        XCTAssertEqual(result.first?.unexpectedRules, ["unknown"])
        XCTAssertEqual(result.first?.ready, false)
    }
    func testPreflightRejectsTwoRulesOnSameMethod() {
        let ids = CompatibilityCatalog.expected(.music).sorted()
        let hits = ids.map { Hit(patch: .music, file: "a.smali", target: "sameMethod", ruleID: $0) }
        let compatibility = CompatibilityCatalog.assess(selected: [.music], hits: hits, candidates: [])
        let report = Report(package: "com.vkontakte.android", analysisOnly: true, selected: [.music], hits: hits, scannedFiles: 1, skippedFiles: 0, versionName: nil, versionCode: nil, candidates: [], compatibility: compatibility, strict: true)
        XCTAssertTrue(compatibility.allSatisfy { $0.ready })
        XCTAssertFalse(report.canApply)
    }
}

extension PatchCoreTests {
    func testScanPlanIncludesAllExactPrivacyTargets() {
        for rule in PrivacyProfile.rules {
            let plan = Engine.ScanPlan(selected: [rule.patch], structuralOnly: true)
            XCTAssertTrue(plan.includesClass(rule.owner), rule.id)
            XCTAssertTrue(plan.includesMethod(cls: rule.owner, signature: rule.signature), rule.id)
        }
        for (owner, spec) in VK62209Profile.fields {
            let plan = Engine.ScanPlan(selected: [spec.0], structuralOnly: true)
            XCTAssertTrue(plan.includesMethod(cls: owner, signature: "x()Ljava/util/List;"))
        }
        for rule in ListFilterProfile.rules {
            let plan = Engine.ScanPlan(selected: [rule.patch], structuralOnly: true)
            XCTAssertTrue(plan.includesMethod(cls: rule.owner, signature: "x()Ljava/util/List;"))
        }
        let plan = Engine.ScanPlan(selected: [.localMusicLimit], structuralOnly: true)
        XCTAssertTrue(plan.includesMethod(cls: MusicLimitProfile.owner, signature: MusicLimitProfile.signature))
    }
    func testScanPlanPreservesCandidatesOnlyWhenRequested() {
        let owner = "Lcom/vk/Test;"
        let plan = Engine.ScanPlan(selected: [.music], structuralOnly: false)
        let strict = Engine.ScanPlan(selected: [.music], structuralOnly: true)
        XCTAssertTrue(plan.includesMethod(cls: owner, signature: "isAudioAdsEnabled()Z"))
        XCTAssertFalse(plan.includesMethod(cls: owner, signature: "isVideoAdsEnabled()Z"))
        XCTAssertFalse(strict.includesClass(owner))
        XCTAssertFalse(plan.includesClass("Lcom/unrelated/Test;"))
        XCTAssertFalse(plan.includesMethod(cls: owner, signature: "isAudioAdsEnabled(I)Z"))
    }
    func testFastScanPreservesUntouchedTextAndNonLeadingClass() {
        let input = "# comment\n\n" + smali("Lcom/other/Test;")
        XCTAssertEqual(Engine.transformSmali(input, selected: Set(Patch.allCases), file: "x").0, input)
        let candidate = "# comment\n\n" + smali()
        XCTAssertEqual(Engine.transformSmali(candidate, selected: [.music], file: "x").1.count, 1)
        XCTAssertEqual(Engine.transformSmali(candidate, selected: [.music], file: "x", structuralOnly: true).0, candidate)
    }
    func testFastScanKeepsUnrelatedMethodsInMatchedClass() {
        let input = smali() + "\n.method public untouched()V\n    .locals 0\n    return-void\n.end method\n"
        let (output, hits) = Engine.transformSmali(input, selected: [.music], file: "x")
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains(".method public untouched()V\n    .locals 0\n    return-void\n.end method\n"))
    }
}

extension PatchCoreTests {
    func testWorkspaceCleanupAndStaleSweepProtectLiveAndForeignFiles() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let live = try Workspace(base: base)
        let stale = base.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let foreign = base.appendingPathComponent("keep.apk")
        try Data("keep".utf8).write(to: foreign)
        let old = Date(timeIntervalSinceNow: -7200)
        for dir in [live.root, stale] { try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: dir.path) }
        let result = Workspace.sweep(base: base, olderThan: 3600)
        XCTAssertEqual(result.removed, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: live.root.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: foreign.path))
        XCTAssertTrue(live.cleanup())
        XCTAssertFalse(FileManager.default.fileExists(atPath: live.root.path))
    }
}

extension PatchCoreTests {
    func testLiveOutputPreservesSplitUTF8AndFinalLine() {
        var buffer = LiveOutputBuffer()
        let bytes = Array("Привет\n".utf8)
        XCTAssertNil(buffer.receive(Data(bytes.prefix(1))))
        XCTAssertEqual(buffer.receive(Data(bytes.dropFirst(1))), "Привет\n")
        XCTAssertNil(buffer.receive(Data("progress\r".utf8)))
        XCTAssertEqual(buffer.receive(Data("last".utf8)), "progress\n")
        XCTAssertEqual(buffer.receive(Data(), final: true), "last")
    }
    func testCommandCapturesFastExitAndFailureOutput() throws {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: log) }
        var received = ""
        let result = try Pipeline.command("/bin/sh", ["-c", "printf 'ok'"], log: log) { received += $0 }
        XCTAssertEqual(result, "ok")
        XCTAssertEqual(received, result)
        received = ""
        XCTAssertThrowsError(try Pipeline.command("/bin/sh", ["-c", "printf 'error' >&2; exit 7"], log: log) { received += $0 })
        XCTAssertEqual(received, "error")
    }

    func testCommandStreamingOnlyPreservesLogAndFailureHint() throws {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: log) }
        var received = ""
        let result = try Pipeline.command("/bin/sh", ["-c", "printf 'first\\nlast'"], log: log, captureOutput: false) { received += $0 }
        XCTAssertEqual(result, "")
        XCTAssertEqual(received, "first\nlast")
        XCTAssertEqual(try String(contentsOf: log, encoding: .utf8), received)
        received = ""
        XCTAssertThrowsError(try Pipeline.command("/bin/sh", ["-c", "printf 'No space left on device' >&2; exit 7"], log: log, captureOutput: false) { received += $0 }) { error in
            XCTAssertTrue(error.localizedDescription.contains("Не хватает места"))
        }
        XCTAssertEqual(received, "No space left on device")
    }

    func testCommandStreamsAndReturnsFinalOutput() throws {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: log) }
        var received = ""
        let result = try Pipeline.command("/bin/sh", ["-c", "printf 'first\\n'; sleep 0.3; printf 'last'"], log: log) { received += $0 }
        XCTAssertEqual(result, "first\nlast")
        XCTAssertEqual(received, result)
    }
}

extension PatchCoreTests {
    func testApplicationProfilesKeepVKAndVideoIndependent() {
        XCTAssertEqual(ApplicationProfile.vk.patches.count, 33)
        XCTAssertTrue(Set([Patch.vkRecommendations, .vkSmartFeed, .vkOldDesign, .vkNewDesign]).isSubset(of: Set(ApplicationProfile.vk.patches)))
        XCTAssertEqual(ApplicationProfile.video.patches.count, 20)
        XCTAssertTrue(ApplicationProfile.video.patches.contains(.videoBannerRequests))
        XCTAssertTrue(Set([Patch.videoDownload, .videoIndependentInstall]).isSubset(of: Set(ApplicationProfile.video.patches)))
        XCTAssertTrue(ApplicationProfile.video.allCompatibleSelection.isDisjoint(with: [.videoDownload, .videoIndependentInstall]))
        XCTAssertFalse(ApplicationProfile.vk.patches.contains(.videoBannerRequests))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.reporterTelemetry))
        XCTAssertEqual(ApplicationProfile.video.patches.reduce(0) { $0 + CompatibilityCatalog.expected($1).count }, 81)
    }

    func testVideoDownloadMatchesRenamedHookAndRenumberedResources() throws {
        let resources = VKVideoDownload.Resources(container: 0x7f0b1234, relatedFrame: 0x7f0b1235, blurContent: 0x7f0b1236)
        let body = [
            "    .locals 6",
            "    invoke-virtual {p0}, Landroidx/fragment/app/Fragment;->getParentFragmentManager()Landroidx/fragment/app/FragmentManager;",
            "    move-result-object v0",
            "    const v1, 0x7f0b1234",
            "    return-object p1"
        ]
        let method = [".method", "public", "final", "zG" + VKVideoDownload.prototype]
        let patched = try XCTUnwrap(VKVideoDownload.replacement(body, modifiers: method, resources: resources))
        XCTAssertTrue(patched.contains { $0.contains("VideoDownload;->attach(") })
        XCTAssertTrue(resources.payload.contains("const v0, 0x7f0b1235"))
        XCTAssertTrue(resources.payload.contains("const v1, 0x7f0b1236"))
        XCTAssertNil(VKVideoDownload.replacement(body.filter { !$0.contains("0x7f0b1234") }, modifiers: method, resources: resources))
    }
    func testVideoTrackerTargetsRequireExactInvocation() {
        for rule in VKVideo57043Profile.rules {
            guard case let .guardedNoReport(isStatic, markers) = rule.action else { continue }
            let lines = ["    .locals 0"] + markers.map { "    invoke-virtual {p0}, " + $0 } + ["    return-void"]
            var input = smali(rule.owner, rule.signature, body: lines.joined(separator: "\n"))
            if isStatic { input = input.replacingOccurrences(of: ".method public ", with: ".method public static ") }
            let (output, hits) = Engine.transformSmali(input, selected: [rule.patch], file: "x", structuralOnly: true)
            XCTAssertEqual(hits.map(\.ruleID), [rule.id], rule.id)
            XCTAssertFalse(output.contains("invoke-virtual"))
            let wrong = input.replacingOccurrences(of: markers[0], with: "Lx/Other;->a()V")
            XCTAssertEqual(Engine.transformSmali(wrong, selected: [rule.patch], file: "x").0, wrong)
        }
    }
    func testVideoMyTrackerConfigChecksExactField() {
        for rule in VKVideo57043Profile.rules where rule.patch == .videoMyTrackerConfig {
            guard case let .vpnGetter(field, false) = rule.action else { XCTFail("unexpected action"); continue }
            let body = "    .locals 1\n    iget-boolean v0, p0, \(rule.owner)->\(field):Z\n    return v0"
            let input = smali(rule.owner, rule.signature, body: body)
            let (output, hits) = Engine.transformSmali(input, selected: [.videoMyTrackerConfig], file: "x", structuralOnly: true)
            XCTAssertEqual(hits.map(\.ruleID), [rule.id])
            XCTAssertTrue(output.contains("const/4 v0, 0x0"))
            let wrong = input.replacingOccurrences(of: "->\(field):Z", with: "->other:Z")
            XCTAssertEqual(Engine.transformSmali(wrong, selected: [.videoMyTrackerConfig], file: "x").0, wrong)
        }
    }
    func testVideoBannerClearsStateWithoutNetworkRequest() {
        let rule = VKVideo57043Profile.rules.first { $0.patch == .videoBannerRequests }!
        var lines = ["    .locals 1"]
        for literal in ["request_id", "video_id", "device_id", "user_id"] { lines.append("    const-string v0, \"\(literal)\"") }
        for call in VKVideo57043Profile.bannerCalls { lines.append("    invoke-virtual {p0}, " + call) }
        lines.append("    return-void")
        let input = smali(rule.owner, rule.signature, body: lines.joined(separator: "\n"))
        let (output, hits) = Engine.transformSmali(input, selected: [.videoBannerRequests], file: "x")
        XCTAssertEqual(hits.map(\.ruleID), [rule.id])
        XCTAssertTrue(output.contains("invoke-virtual {p0}, \(rule.owner)->a()V"))
        XCTAssertFalse(output.contains("Lnp/b;"))
        let wrong = input.replacingOccurrences(of: "device_id", with: "other")
        XCTAssertEqual(Engine.transformSmali(wrong, selected: [.videoBannerRequests], file: "x").0, wrong)
    }
    func testVideoMeasurementAlternateDelegateAndSportAds() {
        for rule in NativeTelemetryProfile.rules where rule.patch == .measurementTelemetry {
            guard case let .guardedNoReport(_, markers) = rule.action,
                  let marker = VKVideo57043Profile.measurementAlternatives[markers[0]] else { XCTFail("missing marker"); continue }
            let input = smali(rule.owner, rule.signature, body: "    .locals 0\n    invoke-virtual {p0}, \(marker)\n    return-void")
            XCTAssertEqual(Engine.transformSmali(input, selected: [.measurementTelemetry], file: "x").1.map(\.ruleID), [rule.id])
        }
        let cls = "Lcom/vk/api/generated/video/dto/VideoVideoAdsSportSectionsDto;"
        let input = smali(cls, "b()Ljava/util/List;", body: "    .locals 1\n    iget-object v0, p0, \(cls)->overlay:Ljava/util/List;\n    return-object v0")
        XCTAssertEqual(Engine.transformSmali(input, selected: [.videoSportAds], file: "x").1.count, 1)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.video], file: "x").0, input)
    }
    func testVideoManifestSelectsCorrectProfile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"com.vk.vkvideo\"><application/></manifest>"
        try manifest.write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Engine.inspect(root: root, selected: [.music], analysisOnly: true))
        let report = try Engine.inspect(root: root, selected: Set(Patch.allCases), analysisOnly: true, autoSelect: true)
        XCTAssertEqual(report.package, ApplicationProfile.video.rawValue)
        XCTAssertEqual(Set(report.selected), ApplicationProfile.video.allCompatibleSelection)
    }
}

extension PatchCoreTests {
    func testVideoNetworkEmptyResponsesRequireExactMarkers() {
        for rule in VKVideoNetworkProfile.rules.prefix(2) {
            let fetch = rule.patch == .videoNetworkAds
            let calls = fetch ? VKVideoNetworkProfile.fetchCalls : VKVideoNetworkProfile.trackingCalls
            let strings = fetch ? VKVideoNetworkProfile.fetchStrings : VKVideoNetworkProfile.trackingStrings
            var lines = ["    .locals 2"]
            for value in strings { lines.append("    const-string v0, \"\(value)\"") }
            for call in calls { lines.append("    invoke-virtual {v0}, " + call) }
            if !fetch { lines.append("    sget-object v0, " + VKVideoNetworkProfile.emptyCompletable) }
            lines.append("    return-object v0")
            var input = smali(rule.owner, rule.signature, body: lines.joined(separator: "\n"))
            if !fetch { input = input.replacingOccurrences(of: ".method public ", with: ".method public static ") }
            let (output, hits) = Engine.transformSmali(input, selected: [rule.patch], file: "x", structuralOnly: true)
            XCTAssertEqual(hits.map(\.ruleID), [rule.id])
            XCTAssertTrue(output.contains(fetch ? VKVideoNetworkProfile.optionalFactory : VKVideoNetworkProfile.emptyCompletable))
            XCTAssertFalse(output.contains(calls[0]))
            for value in strings {
                let wrong = input.replacingOccurrences(of: "\"" + value + "\"", with: "\"other\"")
                XCTAssertEqual(Engine.transformSmali(wrong, selected: [rule.patch], file: "x").0, wrong)
            }
            XCTAssertEqual(Engine.transformSmali(output, selected: [rule.patch], file: "x").1.count, 0)
        }
    }
    func testVideoUsageAndBannerAnalyticsAreGuarded() {
        for rule in VKVideoNetworkProfile.rules.dropFirst(2) {
            guard case let .guardedNoReport(isStatic, markers) = rule.action else { XCTFail("unexpected action"); continue }
            var lines = ["    .locals 0"]
            for marker in markers { lines.append("    invoke-virtual {p0}, " + marker) }
            lines.append("    return-void")
            var input = smali(rule.owner, rule.signature, body: lines.joined(separator: "\n"))
            if isStatic { input = input.replacingOccurrences(of: ".method public ", with: ".method public static ") }
            let (out, hits) = Engine.transformSmali(input, selected: [rule.patch], file: "x")
            XCTAssertEqual(hits.map(\.ruleID), [rule.id])
            XCTAssertFalse(out.contains("invoke-virtual"))
            let wrong = input.replacingOccurrences(of: markers[0], with: "Lx/Other;->a()V")
            XCTAssertEqual(Engine.transformSmali(wrong, selected: [rule.patch], file: "x").0, wrong)
        }
    }
}

extension PatchCoreTests {
    func testSDKParameterAnnotationsFromVKReport() {
        let cases: [(String, String, Bool, Patch, [String])] = [
            (PrivacyProfile.metrica, "reportEvent(Ljava/lang/String;)V", true, .telemetry, ["p0"]),
            (PrivacyProfile.metrica, "reportEvent(Ljava/lang/String;Ljava/util/Map;)V", true, .telemetry, ["p0", "p1"]),
            (PrivacyProfile.metrica, "reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;)V", true, .tracking, ["p0"]),
            (PrivacyProfile.crash, "recordException(Ljava/lang/Throwable;Lxsna/hep;)V", false, .telemetry, ["p1", "p2"])
        ]
        for (owner, signature, isStatic, patch, registers) in cases {
            let metadata = registers.map { reg in
                "    .param \(reg)    # argument\n        .annotation build Landroidx/annotation/NonNull;\n        .end annotation\n    .end param"
            }.joined(separator: "\n")
            let body = "    .locals 1\n" + metadata + "\n    nop\n    return-void"
            var input = smali(owner, signature, body: body)
            if isStatic { input = input.replacingOccurrences(of: ".method public ", with: ".method public static ") }
            let (output, hits) = Engine.transformSmali(input, selected: [patch], file: "sdk", structuralOnly: true)
            XCTAssertEqual(hits.map(\.ruleID), [owner + "->" + signature])
            XCTAssertTrue(output.contains(metadata))
            XCTAssertTrue(output.contains(".locals 0"))
            XCTAssertFalse(output.contains("nop"))
        }
    }

    func testAnnotatedCrashlyticsBooleanArgumentPreserved() {
        let body = "    .locals 1\n    .param p1\n        .annotation build Landroidx/annotation/Nullable;\n        .end annotation\n    .end param\n    invoke-virtual {p0, p1}, Lexample/Delegate;->set(Ljava/lang/Boolean;)V\n    return-void"
        let input = smali(PrivacyProfile.crash, "setCrashlyticsCollectionEnabled(Ljava/lang/Boolean;)V", body: body)
        let (output, hits) = Engine.transformSmali(input, selected: [.telemetry], file: "sdk")
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains(".end param\n    sget-object p1, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;"))
        XCTAssertTrue(output.contains("invoke-virtual {p0, p1}"))
    }

    func testParameterMetadataRejectsMalformedAndUnstableRegisters() {
        let parts = [
            ".param p0\n.annotation build Landroidx/annotation/NonNull;\n.end annotation",
            ".end param",
            ".param v0\n.end param",
            ".param p0\n.end param\n.param p0\n.end param"
        ]
        for metadata in parts {
            let input = smali(PrivacyProfile.metrica, "reportEvent(Ljava/lang/String;)V", body: "    .locals 1\n" + metadata + "\n    nop\n    return-void")
                .replacingOccurrences(of: ".method public ", with: ".method public static ")
            XCTAssertEqual(Engine.transformSmali(input, selected: [.telemetry], file: "sdk").0, input)
        }
    }

    func testPlainParameterNamesAndMethodAnnotationsPreserved() {
        let metadata = "    .annotation system Ldalvik/annotation/Signature;\n        value = {\"test\"}\n    .end annotation\n    .param p0, \"event\"    # Ljava/lang/String;"
        let input = smali(PrivacyProfile.metrica, "reportEvent(Ljava/lang/String;)V", body: "    .locals 1\n" + metadata + "\n    nop\n    return-void")
            .replacingOccurrences(of: ".method public ", with: ".method public static ")
        let (output, hits) = Engine.transformSmali(input, selected: [.telemetry], file: "sdk")
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains(metadata))
        XCTAssertFalse(output.contains("nop"))
    }
}

extension PatchCoreTests {
    private func binaryManifest(package: String, split: Bool = false, utf8: Bool = true) -> Data {
        let strings = ["manifest", "package", package, "http://schemas.android.com/apk/res/android",
                       "versionName", "2.0", "versionCode", "split", "config.arm64_v8a"]
        func half(_ n: Int) -> [UInt8] { [UInt8(truncatingIfNeeded: n), UInt8(truncatingIfNeeded: n >> 8)] }
        func word(_ n: Int) -> [UInt8] { half(n) + half(n >> 16) }
        func chunk(_ kind: Int, _ header: Int, _ payload: [UInt8]) -> [UInt8] {
            half(kind) + half(header) + word(payload.count + 8) + payload
        }
        var offsets: [UInt8] = [], data: [UInt8] = []
        for string in strings {
            offsets += word(data.count)
            if utf8 {
                data += [UInt8(string.utf16.count), UInt8(string.utf8.count)]
                data += Array(string.utf8); data.append(0)
            } else {
                data += half(string.utf16.count)
                for unit in string.utf16 { data += half(Int(unit)) }
                data += [0, 0]
            }
        }
        while data.count % 4 != 0 { data.append(0) }
        var pool = word(strings.count) + word(0)
        pool += word(utf8 ? 0x100 : 0)
        pool += word(28 + offsets.count) + word(0) + offsets + data
        let none = 0xffffffff
        func attr(_ ns: Int, _ name: Int, _ raw: Int, _ type: Int, _ value: Int) -> [UInt8] {
            var bytes = word(ns) + word(name) + word(raw)
            bytes += half(8) + [0, UInt8(type)] + word(value)
            return bytes
        }
        var start = word(1) + word(none) + word(none) + word(0)
        start += half(20) + half(20) + half(split ? 4 : 3)
        start += half(0) + half(0) + half(0)
        start += attr(none, 1, 2, 3, 2)
        start += attr(3, 4, 5, 3, 5)
        start += attr(3, 6, none, 0x10, 57043)
        if split { start += attr(none, 7, 8, 3, 8) }
        let end = word(1) + word(none) + word(none) + word(0)
        var xml = chunk(1, 28, pool)
        xml += chunk(0x102, 16, start)
        xml += chunk(0x103, 16, end)
        return Data(chunk(3, 8, xml))
    }

    func testAPKPackageSetIdentifiesBaseAndRejectsMismatchedMembers() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = root.appendingPathComponent("AndroidManifest.xml")
        let dex = root.appendingPathComponent("classes.dex")
        try Data([1]).write(to: dex)
        let log = root.appendingPathComponent("command.log")
        func zip(_ name: String, _ files: [URL]) throws -> URL {
            let target = root.appendingPathComponent(name)
            _ = try Pipeline.command("/usr/bin/zip", ["-q", "-j", target.path] + files.map(\.path), log: log)
            return target
        }
        let package = ApplicationProfile.video.rawValue
        try binaryManifest(package: package).write(to: manifest)
        let base = try zip("base.apk", [manifest, dex])
        let wrapped = try zip("local.APK.ZIP", [base])
        // Simulate older ZIP programs using a non-UTF-8 filename in both headers.
        var archiveBytes = try Data(contentsOf: wrapped)
        let name = Data("base.apk".utf8)
        let localName = try XCTUnwrap(archiveBytes.range(of: name))
        let directoryName = try XCTUnwrap(archiveBytes.range(of: name, in: localName.upperBound..<archiveBytes.count))
        archiveBytes[localName.lowerBound] = 0xff
        archiveBytes[directoryName.lowerBound] = 0xff
        try archiveBytes.write(to: wrapped)
        XCTAssertEqual(try APKInspector.identify(wrapped), try APKInspector.identify(base))
        XCTAssertEqual(OutputNaming.next(to: wrapped)?.lastPathComponent, "local-patched.apk")
        let wrappedWithExtraFile = try zip("multiple.apk.zip", [base, manifest])
        XCTAssertThrowsError(try APKInspector.identify(wrappedWithExtraFile))
        archiveBytes[localName.lowerBound] = 0xfe
        try archiveBytes.write(to: wrapped)
        XCTAssertThrowsError(try APKInspector.identify(wrapped))
        try binaryManifest(package: package, split: true).write(to: manifest)
        let configuration = try zip("config.arm64_v8a.apk", [manifest])
        let archive = try zip("bundle.apks", [base, configuration])

        XCTAssertEqual(try APKInspector.identify(archive).profile, .video)
        try APKPackageSet.withExtracted(archive) { extracted in
            XCTAssertEqual(extracted.base.url.lastPathComponent, "base.apk")
            XCTAssertEqual(extracted.configurations.map { $0.details.splitName }, ["config.arm64_v8a"])
        }
        XCTAssertEqual(OutputNaming.next(to: archive)?.lastPathComponent, "bundle-patched.apks")
        let standalone = try zip("standalone.apks", [base])
        XCTAssertEqual(try APKInspector.identify(standalone).profile, .video)
        let onlySplit = try zip("incomplete.apks", [configuration])
        XCTAssertThrowsError(try APKInspector.identify(onlySplit))

        let codeSplit = try zip("code-split.apk", [manifest, dex])
        let mixedCode = try zip("feature.apks", [base, codeSplit])
        XCTAssertThrowsError(try APKInspector.identify(mixedCode))
        try binaryManifest(package: ApplicationProfile.vk.rawValue, split: true).write(to: manifest)
        let wrongSplit = try zip("other.apk", [manifest])
        let wrongArchive = try zip("other.apks", [base, wrongSplit])
        XCTAssertThrowsError(try APKInspector.identify(wrongArchive))
    }

    func testAPKIdentityRecognizesBothPackagesAndUnknown() throws {
        for utf8 in [true, false] {
            let video = try APKInspector.parse(binaryManifest(package: ApplicationProfile.video.rawValue, utf8: utf8))
            XCTAssertEqual(video.profile, .video)
            XCTAssertEqual(video.versionName, "2.0")
            XCTAssertEqual(video.versionCode, "57043")
            XCTAssertTrue(video.knownBuild)
            let vk = try APKInspector.parse(binaryManifest(package: ApplicationProfile.vk.rawValue, utf8: utf8))
            XCTAssertEqual(vk.profile, .vk)
            XCTAssertFalse(vk.knownBuild)
            let unknown = try APKInspector.parse(binaryManifest(package: "com.example.other", utf8: utf8))
            XCTAssertNil(unknown.profile)
        }
    }

    func testAPKIdentityRejectsSplitAndMalformedManifest() throws {
        let split = try APKInspector.parse(binaryManifest(package: ApplicationProfile.video.rawValue, split: true))
        XCTAssertTrue(split.isSplit)
        XCTAssertNil(split.profile)
        let valid = binaryManifest(package: ApplicationProfile.video.rawValue)
        XCTAssertThrowsError(try APKInspector.parse(Data(valid.dropLast())))
        XCTAssertThrowsError(try APKInspector.parse(Data()))
        XCTAssertThrowsError(try APKInspector.parse(valid + valid))
        for size in 0..<valid.count {
            XCTAssertThrowsError(try APKInspector.parse(Data(valid.prefix(size))))
        }
    }

    func testAPKIdentifyReadsOnlyManifestFromZIP() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        try binaryManifest(package: ApplicationProfile.video.rawValue).write(to: root.appendingPathComponent("AndroidManifest.xml"))
        let archive = root.appendingPathComponent("not a recognizable name.apk")
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.currentDirectoryURL = root
        zip.arguments = ["-q", archive.path, "AndroidManifest.xml"]
        try zip.run(); zip.waitUntilExit()
        XCTAssertEqual(zip.terminationStatus, 0)
        XCTAssertEqual(try APKInspector.identify(archive).profile, .video)
    }

    func testBinaryNegativeCatalogPathDoesNotRequireApktool() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        try binaryManifest(package: ApplicationProfile.vk.rawValue).write(to: root.appendingPathComponent("AndroidManifest.xml"))
        // Minimal class_def with no class_data_item: a real declaration
        // unrelated to the selected catalog, not a byte-string search.
        let name = "Lexample/Other;"
        var dex = Data(repeating: 0, count: 152)
        func put(_ value: UInt32, _ offset: Int) {
            var word = value.littleEndian
            withUnsafeBytes(of: &word) { dex.replaceSubrange(offset..<(offset+4), with: $0) }
        }
        dex.replaceSubrange(0..<8,with:[0x64,0x65,0x78,0x0a,0x30,0x33,0x35,0])
        put(112,36); put(0x12345678,40)
        put(1,56); put(112,60); put(1,64); put(116,68)
        put(1,96); put(120,100)
        put(UInt32(dex.count),112); put(0,116); put(0,120); put(.max,128)
        dex.append(UInt8(name.utf16.count)); dex.append(contentsOf:name.utf8); dex.append(0)
        put(UInt32(dex.count),32)
        try dex.write(to:root.appendingPathComponent("classes.dex"))
        let apk = root.appendingPathComponent("input.apk")
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath:"/usr/bin/zip")
        zip.currentDirectoryURL = root
        zip.arguments = ["-q",apk.path,"AndroidManifest.xml","classes.dex"]
        try zip.run(); zip.waitUntilExit()
        XCTAssertEqual(zip.terminationStatus,0)
        let tools = Tools(apktool:"",zipalign:"",apksigner:"",keytool:"")
        let report = try Pipeline.run(input:apk,output:nil,selected:[.telemetry],tools:tools) { _ in }
        XCTAssertEqual(report.binaryRuleAudit?.complete,true)
        XCTAssertEqual(report.binaryRuleAudit?.sites.count,0)
        XCTAssertEqual(report.binaryRuleAudit?.missing.count,CompatibilityCatalog.expected(.telemetry).count)
        XCTAssertFalse(report.canApply)
        XCTAssertEqual(report.scannedFiles,0)
    }

    func testBinaryPositiveCatalogPathMatchesSmaliWithoutApktool() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        try binaryManifest(package: ApplicationProfile.vk.rawValue).write(to: root.appendingPathComponent("AndroidManifest.xml"))
        let owner = PrivacyProfile.metrica
        let strings = [owner,"V","reportAnr","Ljava/util/Map;","VL"]
        var dex = Data(repeating:0,count:232)
        func put(_ value: UInt32,_ offset:Int) {
            var word = value.littleEndian
            withUnsafeBytes(of:&word) { dex.replaceSubrange(offset..<(offset+4),with:$0) }
        }
        dex.replaceSubrange(0..<8,with:[0x64,0x65,0x78,0x0a,0x30,0x33,0x35,0])
        put(112,36); put(0x12345678,40)
        put(5,56); put(112,60); put(3,64); put(132,68)
        put(1,72); put(144,76); put(1,88); put(156,92); put(1,96); put(164,100)
        put(0,132); put(1,136); put(3,140)
        put(4,144); put(1,148); put(196,152)
        put(0,156); put(2,160)
        put(0,164); put(1,168); put(.max,172); put(224,188)
        put(1,196); put(2,200)
        put(0x00010002,204); put(2,216); put(0x000e0012,220)
        dex.replaceSubrange(224..<232,with:[0,0,1,0,0,9,0xcc,1])
        for (i,s) in strings.enumerated() {
            put(UInt32(dex.count),112+i*4)
            dex.append(UInt8(s.utf16.count)); dex.append(contentsOf:s.utf8); dex.append(0)
        }
        put(UInt32(dex.count),32)
        try dex.write(to:root.appendingPathComponent("classes.dex"))
        let apk = root.appendingPathComponent("input.apk")
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath:"/usr/bin/zip")
        zip.currentDirectoryURL = root
        zip.arguments = ["-q",apk.path,"AndroidManifest.xml","classes.dex"]
        try zip.run(); zip.waitUntilExit()
        XCTAssertEqual(zip.terminationStatus,0)
        let selected:Set<Patch> = [.extendedTelemetry]
        let tools = Tools(apktool:"",zipalign:"",apksigner:"",keytool:"")
        let report = try Pipeline.run(input:apk,output:nil,selected:selected,tools:tools) { _ in }
        let smali = ".class public \(owner)\n.super Ljava/lang/Object;\n.method public static reportAnr(Ljava/util/Map;)V\n    .locals 1\n    const/4 v0, 0x0\n    return-void\n.end method\n"
        let old = Engine.transformSmali(smali,selected:selected,file:"fixture").1
        XCTAssertEqual(old.count,1)
        XCTAssertEqual(report.hits.map(\.ruleID),old.map(\.ruleID))
        XCTAssertEqual(report.binaryRuleAudit?.sites.first?.state,"confirmed")
        XCTAssertEqual(report.binaryRuleAudit?.complete,true)
        XCTAssertFalse(report.canApply) // other rules are absent
        XCTAssertEqual(report.scannedFiles,0)
    }

    func testAPKIdentityMismatchFailsBeforeScan() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        try "<manifest package=\"com.vkontakte.android\"><application/></manifest>".write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let info = try APKInspector.parse(binaryManifest(package: ApplicationProfile.video.rawValue))
        XCTAssertThrowsError(try Engine.inspect(root: root, selected: [.video], analysisOnly: true, identity: info))
    }
}

extension PatchCoreTests {
    func testPipelineCountsCleanupAsFinalStage() {
        XCTAssertEqual(Pipeline.totalStages(analysis: true), 3)
        XCTAssertEqual(Pipeline.totalStages(analysis: false), 8)
    }
}

extension PatchCoreTests {
    func testAutomaticOutputNamingNeverReusesExistingAPKOrDanglingLink() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let input = root.appendingPathComponent("VK Видео.apk")
        try Data().write(to: input)
        XCTAssertEqual(OutputNaming.next(to: input)?.lastPathComponent, "VK Видео-patched.apk")
        try Data().write(to: root.appendingPathComponent("VK Видео-patched.apk"))
        try fm.createSymbolicLink(atPath: root.appendingPathComponent("VK Видео-patched-2.apk").path,
                                  withDestinationPath: root.appendingPathComponent("missing").path)
        XCTAssertEqual(OutputNaming.next(to: input)?.lastPathComponent, "VK Видео-patched-3.apk")
        XCTAssertTrue(fm.fileExists(atPath: input.path))
    }
}

extension PatchCoreTests {
    func testPartialRuleModeWritesIndependentMatchedRules() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = root.appendingPathComponent("smali")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"com.vkontakte.android\"><application/></manifest>"
            .write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let owner = "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;"
        let input = smali(owner, "a()Ljava/util/List;", body: "    .locals 1\n    iget-object v0, p0, \(owner)->sections:Ljava/util/List;\n    return-object v0")
        let path = dir.appendingPathComponent("Audio.smali")
        try input.write(to: path, atomically: true, encoding: .utf8)
        let report = try Engine.inspect(root: root, selected: [.music,.manifestPrivacy], analysisOnly: false, partialRules: true)
        XCTAssertFalse(report.canApply)
        XCTAssertTrue(report.canPublish)
        XCTAssertEqual(Set(report.appliedPatches ?? []), [.music,.manifestPrivacy])
        XCTAssertNotEqual(try String(contentsOf:path,encoding:.utf8),input)
        XCTAssertTrue(report.diagnosticLines.contains(where:{ $0.contains("Частично применено:") }))
    }
    func testPartialRuleModeRejectsAmbiguousAndCoordinatedPartialCategories() {
        let hit = Hit(patch:.music,file:"smali/A.smali",target:"A",ruleID:"one")
        let group = Compatibility(patch:.music,expected:2,matched:1,missingRules:["two"],ambiguousRules:[],unexpectedRules:[],candidateCount:0)
        var report = Report(package:ApplicationProfile.vk.rawValue,analysisOnly:false,selected:[.music],hits:[hit],
            scannedFiles:1,skippedFiles:0,versionName:nil,versionCode:nil,candidates:[],compatibility:[group],strict:true)
        report.partialRuleMode = true
        XCTAssertEqual(report.applicablePatches,[.music])
        report.appliedPatches = [.music]
        XCTAssertTrue(report.canPublish)
        let coordinated = Compatibility(patch:.vkSmartFeed,expected:2,matched:1,missingRules:["two"],ambiguousRules:[],unexpectedRules:[],candidateCount:0)
        var blocked = Report(package:ApplicationProfile.vk.rawValue,analysisOnly:false,selected:[.vkSmartFeed],
            hits:[.init(patch:.vkSmartFeed,file:"smali/A.smali",target:"A",ruleID:"one")],scannedFiles:1,skippedFiles:0,
            versionName:nil,versionCode:nil,candidates:[],compatibility:[coordinated],strict:true)
        blocked.partialRuleMode = true
        XCTAssertTrue(blocked.applicablePatches.isEmpty)
    }

    func testCompatibleOnlyDoesNotWriteIncompleteCategory() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = root.appendingPathComponent("smali")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"com.vkontakte.android\"><application/></manifest>"
            .write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let owner = "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;"
        let input = smali(owner, "a()Ljava/util/List;", body: "    .locals 1\n    iget-object v0, p0, \(owner)->sections:Ljava/util/List;\n    return-object v0")
        let path = dir.appendingPathComponent("Audio.smali")
        try input.write(to: path, atomically: true, encoding: .utf8)
        let report = try Engine.inspect(root: root, selected: [.music, .manifestPrivacy], analysisOnly: false, compatibleOnly: true)
        XCTAssertFalse(report.canApply)
        XCTAssertTrue(report.canPublish)
        XCTAssertEqual(report.appliedPatches, [.manifestPrivacy])
        XCTAssertEqual(report.excludedPatches, [.music])
        XCTAssertEqual(try String(contentsOf: path, encoding: .utf8), input)
        XCTAssertTrue(try String(contentsOf: root.appendingPathComponent("AndroidManifest.xml"), encoding: .utf8).contains("firebase_analytics_collection_deactivated"))
        XCTAssertTrue(report.diagnosticLines.joined(separator: "\n").contains("->typesAllowed"))
    }

    func testCompatibleOnlyPreservesStrictDefaultAndRejectsUnreadableFile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = root.appendingPathComponent("smali")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"com.vkontakte.android\"><application/></manifest>"
        let url = root.appendingPathComponent("AndroidManifest.xml")
        try manifest.write(to: url, atomically: true, encoding: .utf8)
        let selection: Set<Patch> = [.music, .manifestPrivacy]
        let strict = try Engine.inspect(root: root, selected: selection, analysisOnly: false)
        XCTAssertFalse(strict.canPublish)
        XCTAssertEqual(strict.compatiblePatches, [.manifestPrivacy])
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), manifest)
        try Data([0xff, 0xff]).write(to: dir.appendingPathComponent("broken.smali"))
        let rejected = try Engine.inspect(root: root, selected: selection, analysisOnly: false, compatibleOnly: true)
        XCTAssertEqual(rejected.skippedFiles, 1)
        XCTAssertTrue(rejected.compatiblePatches.isEmpty)
        XCTAssertFalse(rejected.canPublish)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), manifest)
    }

    func testCompatibleOnlyAnalysisNeverPublishes() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = root.appendingPathComponent("smali")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "<manifest package=\"com.vkontakte.android\"><application/></manifest>"
            .write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let selection: Set<Patch> = [.music, .manifestPrivacy]
        let analysis = try Engine.inspect(root: root, selected: selection, analysisOnly: true, compatibleOnly: true)
        XCTAssertFalse(analysis.canPublish)
        XCTAssertNil(analysis.appliedPatches)
    }
}

extension PatchCoreTests {
    func testJournalKeepsCompleteOutputAndClassifiesErrors() {
        var journal = OperationJournal()
        let long = String(repeating: "тест", count: 20_000)
        journal.append("start\n" + long + "\n\nW: warning\nE: error\n")
        journal.append("finished", level: .success)
        XCTAssertEqual(journal.lines.count, 6)
        XCTAssertEqual(journal.lines[1].text, long)
        XCTAssertEqual(journal.lines[3].level, .warning)
        XCTAssertEqual(journal.lines[4].level, .error)
        XCTAssertEqual(journal.text, "start\n" + long + "\n\nW: warning\nE: error\nfinished\n")
    }
    func testLiveOutputPreservesLongUTF8AndSplitCRLF() {
        var buffer = LiveOutputBuffer()
        let first = Data(String(repeating: "x", count: 70_000).utf8) + Data([0xd0])
        XCTAssertNil(buffer.receive(first))
        XCTAssertNil(buffer.receive(Data([0xb0, 13])))
        XCTAssertEqual(buffer.receive(Data([10])), String(repeating: "x", count: 70_000) + "а\n")
    }
}

extension PatchCoreTests {
    func testScanConcurrencyBoundsAndOrdering() {
        let gib: UInt64 = 1_073_741_824
        XCTAssertEqual(ScanConcurrency.workers(processors: 16, memory: 8 * gib), 4)
        XCTAssertEqual(ScanConcurrency.workers(processors: 6, memory: 16 * gib), 6)
        XCTAssertEqual(ScanConcurrency.workers(requested: 1, processors: 16, memory: 32 * gib), 1)
        XCTAssertEqual(ScanConcurrency.workers(requested: 100, processors: 16, memory: 32 * gib), 12)
        let values = Array(0..<1031)
        XCTAssertEqual(ScanConcurrency.batches(values, workers: 8) { $0.map { $0 * 2 } }.flatMap { $0 }, values.map { $0 * 2 })
    }

    func testAdaptiveConcurrencyAndWeightedOrdering() {
        let mib: UInt64 = 1_048_576
        XCTAssertEqual(ScanConcurrency.adaptiveWorkers(limit: 8, largestBytes: mib, available: 8 * 1024 * mib), 8)
        XCTAssertEqual(ScanConcurrency.adaptiveWorkers(limit: 8, largestBytes: 64 * mib, available: 1024 * mib), 1)
        XCTAssertEqual(ScanConcurrency.adaptiveWorkers(limit: 8, largestBytes: 64 * mib, available: 8 * 1024 * mib), 2)
        XCTAssertEqual(ScanConcurrency.adaptiveWorkers(limit: 1, largestBytes: 1, available: UInt64.max), 1)
        XCTAssertEqual(ScanConcurrency.adaptiveWorkers(limit: 4, largestBytes: UInt64.max, available: nil), 4)
        let weights: [UInt64] = [1000, 1, 1, 1, 1000, 1, 1, 1]
        let ranges = ScanConcurrency.ranges(count: weights.count, workers: 3, weights: weights)
        XCTAssertEqual(ranges.count, 3)
        XCTAssertTrue(ranges.allSatisfy { !$0.isEmpty })
        XCTAssertEqual(ranges.flatMap { Array($0) }, Array(weights.indices))
        let items = Array(weights.indices)
        let output = ScanConcurrency.batches(items, workers: 3, weights: weights) { Array($0) }
        XCTAssertEqual(output.flatMap { $0 }, items)
        XCTAssertEqual(ScanConcurrency.ranges(count: 0, workers: 4), [])
        XCTAssertEqual(ScanConcurrency.ranges(count: 2, workers: 12, weights: [0, UInt64.max]), [0..<1, 1..<2])
    }

    func testParallelScanMatchesSerialReportAndWrites() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = root.appendingPathComponent("serial")
        let second = root.appendingPathComponent("parallel")
        let dir = first.appendingPathComponent("smali")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try "<manifest package=\"com.vkontakte.android\"><application/></manifest>"
            .write(to: first.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
        let owner = "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;"
        let content = """
        .class public \(owner)
        .super Ljava/lang/Object;
        .method public a()Ljava/util/List;
            .locals 1
            iget-object v0, p0, \(owner)->sections:Ljava/util/List;
            return-object v0
        .end method
        .method public b()Ljava/util/List;
            .locals 1
            iget-object v0, p0, \(owner)->typesAllowed:Ljava/util/List;
            return-object v0
        .end method
        """
        try content.write(to: dir.appendingPathComponent("audio.smali"), atomically: true, encoding: .utf8)
        for i in 0..<540 {
            try ".class public Ltest/C\(i);\n.super Ljava/lang/Object;\n".write(to: dir.appendingPathComponent("C\(i).smali"), atomically: true, encoding: .utf8)
        }
        try fm.copyItem(at: first, to: second)
        let serial = try Engine.inspect(root: first, selected: [.music], analysisOnly: false, scanWorkers: 1)
        let parallel = try Engine.inspect(root: second, selected: [.music], analysisOnly: false, scanWorkers: 4)
        XCTAssertTrue(serial.canPublish)
        XCTAssertTrue(parallel.canPublish)
        XCTAssertEqual(serial.hits, parallel.hits)
        XCTAssertEqual(serial.candidates, parallel.candidates)
        XCTAssertEqual(serial.scannedFiles, parallel.scannedFiles)
        XCTAssertEqual(serial.skippedFiles, parallel.skippedFiles)
        XCTAssertEqual(try Data(contentsOf: first.appendingPathComponent("smali/audio.smali")),
                       try Data(contentsOf: second.appendingPathComponent("smali/audio.smali")))
    }
}

extension PatchCoreTests {
    func testJavaPreflightOnlyUsesOwnBundledToolchain() {
        let resources = URL(fileURLWithPath: "/tmp/VK Patch Studio.app/Contents/Resources", isDirectory: true)
        let bin = resources.appendingPathComponent("Toolchain/bin", isDirectory: true)
        let bundled = Tools(apktool: bin.appendingPathComponent("apktool").path, zipalign: "", apksigner: "", keytool: "")
        XCTAssertEqual(bundled.bundledJavaCheck(resourceURL: resources), bin.appendingPathComponent("java-check").path)
        var external = bundled
        external.apktool = "/opt/homebrew/bin/apktool"
        XCTAssertNil(external.bundledJavaCheck(resourceURL: resources))
        XCTAssertNil(bundled.bundledJavaCheck(resourceURL: nil))
    }
}

extension PatchCoreTests {
    func testSAKReaderAcceptsBaksmaliEscapedApostrophe() {
        let input = sakFixture(1).replacingOccurrences(of: " WHERE platform = '", with: " WHERE platform = \\'")
        let (output, hits) = Engine.transformSmali(input, selected: [.sakDatabasePrivacy], file: "reader", structuralOnly: true)
        XCTAssertEqual(hits.map(\.ruleID), [SAKDatabaseProfile.rules[1].id])
        XCTAssertTrue(output.contains("vkpatch_sak_privacy_continue"))
        let wrong = input.replacingOccurrences(of: " WHERE platform", with: " WHERE unrelated")
        XCTAssertEqual(Engine.transformSmali(wrong, selected: [.sakDatabasePrivacy], file: "reader").0, wrong)
    }
    func testRawResourcesSkipBinaryLayoutsAndCheckManifestIdentity() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let layout = root.appendingPathComponent("res/layout")
        try fm.createDirectory(at: layout, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let data = binaryManifest(package: ApplicationProfile.video.rawValue)
        let identity = try APKInspector.parse(data)
        try data.write(to: root.appendingPathComponent("AndroidManifest.xml"))
        try Data([0xff, 0xff]).write(to: layout.appendingPathComponent("binary.xml"))
        let report = try Engine.inspect(root: root, selected: [.video], analysisOnly: true, identity: identity, preserveResources: true)
        XCTAssertEqual(report.package, ApplicationProfile.video.rawValue)
        XCTAssertEqual(report.skippedFiles, 0)
        XCTAssertThrowsError(try Engine.inspect(root: root, selected: [.manifestPrivacy], analysisOnly: false, identity: identity, preserveResources: true))
        XCTAssertThrowsError(try Engine.inspect(root: root, selected: [.video], analysisOnly: true, preserveResources: true))
    }
}
