import XCTest
@testable import PatchCore

final class YandexBrowserProfileTests: XCTestCase {
    func testIsolationAndCatalog() throws {
        let profile = ApplicationProfile.yandexBrowser
        XCTAssertEqual(profile.rawValue, "com.yandex.browser")
        XCTAssertEqual(Set(profile.patches), [.yandexMetrica, .yandexMetricaOptOut, .yandexPushAnalytics, .yandexAliceWakeup, .yandexAliceSilentPush, .yandexAppsFlyerEvents, .yandexMetricaContext, .yandexMetricaWebView, .yandexAppsFlyerPrivacy, .yandexAdsConsent, .yandexTabletBanner, .yandexAdsLocation, .yandexTabletAdStats, .yandexAliceAds, .yandexFeedBulkAds, .yandexTouchPrivacy, .yandexExplicitIdentifiers, .yandexAliceSystemAssistant, .yandexCrashlyticsAutoEnable, .yandexEnterpriseStats, .yandexCrashLogcat, .yandexNativeVoiceTelemetry, .yandexNetworkDiagnostics, .manifestPrivacy])
        XCTAssertFalse(profile.recommended.contains(.yandexAliceWakeup))
        for other in ApplicationProfile.allCases where other != profile {
            XCTAssertFalse(other.patches.contains(.yandexMetrica))
            XCTAssertFalse(other.patches.contains(.yandexAliceWakeup))
        }
        XCTAssertFalse(profile.recommended.contains(.yandexAliceSilentPush))
        XCTAssertFalse(profile.recommended.contains(.yandexAppsFlyerEvents))
        XCTAssertFalse(profile.recommended.contains(.yandexMetricaWebView))
        XCTAssertTrue(profile.recommended.contains(.yandexMetricaContext))
        XCTAssertFalse(profile.recommended.contains(.yandexAppsFlyerPrivacy))
        XCTAssertFalse(profile.recommended.contains(.yandexAdsConsent))
        XCTAssertFalse(profile.recommended.contains(.yandexTabletBanner))
        XCTAssertFalse(profile.recommended.contains(.yandexAdsLocation))
        XCTAssertFalse(profile.recommended.contains(.yandexTabletAdStats))
        XCTAssertFalse(profile.recommended.contains(.yandexAliceAds))
        XCTAssertFalse(profile.recommended.contains(.yandexFeedBulkAds))
        XCTAssertFalse(profile.recommended.contains(.yandexTouchPrivacy))
        XCTAssertFalse(profile.recommended.contains(.yandexExplicitIdentifiers))
        XCTAssertFalse(profile.recommended.contains(.yandexAliceSystemAssistant))
        XCTAssertFalse(profile.allCompatibleSelection.contains(.yandexAliceSystemAssistant))
        for other in ApplicationProfile.allCases where other != profile {
            XCTAssertFalse(other.patches.contains(.yandexAliceSystemAssistant))
        }
        XCTAssertEqual(FeatureManifest.rules.filter { $0.patch == .yandexAliceSystemAssistant }.count, 3)
        XCTAssertTrue(profile.recommended.contains(.yandexCrashlyticsAutoEnable))
        XCTAssertEqual(YandexBrowser1928364978Profile.rules.count, 91)
        XCTAssertEqual(YandexBrowser1928364978Profile.ruleIDs.count, 91)
        XCTAssertEqual(YandexBrowser1928364978Profile.ruleIDs, Set(YandexBrowser1928364978Profile.rules.map(\.id)))
        try RuleCatalog.validate()
    }

    func testAutomaticSelectionIsConservativeOnlyWhenModifyingYandex() {
        let p = ApplicationProfile.yandexBrowser
        let requested: Set<Patch> = [.yandexAliceSystemAssistant, .yandexNetworkDiagnostics]
        XCTAssertEqual(p.selectionForOperation(requested: [], autoSelect: true, analysisOnly: false), p.recommended)
        XCTAssertEqual(p.selectionForOperation(requested: [], autoSelect: true, analysisOnly: true), Set(p.patches))
        XCTAssertEqual(p.selectionForOperation(requested: requested, autoSelect: false, analysisOnly: false), requested)
        XCTAssertEqual(p.selectionForOperation(requested: requested, autoSelect: false, analysisOnly: true), requested)
        for other in ApplicationProfile.allCases where other != p {
            XCTAssertEqual(other.selectionForOperation(requested: [], autoSelect: true, analysisOnly: true), other.allCompatibleSelection)
            XCTAssertEqual(other.selectionForOperation(requested: [], autoSelect: true, analysisOnly: false), other.allCompatibleSelection)
        }
    }

    func testModificationBuildGuard() throws {
        let p = YandexBrowser1928364978Profile.self
        XCTAssertNoThrow(try p.validateModificationBuild(versionCode: p.versionCode, strict: true))
        XCTAssertNoThrow(try p.validateModificationBuild(versionCode: p.versionCode, decodedVersionCode: p.versionCode, strict: true))
        XCTAssertThrowsError(try p.validateModificationBuild(versionCode: p.versionCode, decodedVersionCode: "1", strict: true))
        XCTAssertThrowsError(try p.validateModificationBuild(versionCode: p.versionCode, strict: false))
        XCTAssertThrowsError(try p.validateModificationBuild(versionCode: nil, strict: true))
        XCTAssertNoThrow(try p.validateModificationBuild(versionCode: "1", strict: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"com.yandex.browser\" android:versionCode=\"1\"><application/></manifest>"
        let url = root.appendingPathComponent("AndroidManifest.xml")
        try manifest.write(to: url, atomically: true, encoding: .utf8)
        let identity = APKIdentity(package: "com.yandex.browser", versionName: nil, versionCode: p.versionCode, isSplit: false)
        let report = try Engine.inspect(root: root, selected: [.yandexMetrica], analysisOnly: false)
        XCTAssertFalse(report.canPublish)
        XCTAssertThrowsError(try Engine.inspect(root: root, selected: [.yandexMetrica], analysisOnly: false, identity: identity))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), manifest)
        let analysis = try Engine.inspect(root: root, selected: [], analysisOnly: true, autoSelect: true)
        XCTAssertEqual(Set(analysis.selected), Set(ApplicationProfile.yandexBrowser.patches))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), manifest)
        let compatible = try Engine.inspect(root: root, selected: [.manifestPrivacy, .yandexMetrica], analysisOnly: false, compatibleOnly: true)
        XCTAssertTrue(compatible.canPublish)
        XCTAssertEqual(compatible.appliedPatches, [.manifestPrivacy])
    }

    func testSpotterGuardAndUnselectedBehavior() throws {
        let source = """
        .class public Lcom/yandex/io/JniSpotterCapability;
        .super Ljava/lang/Object;
        .method public enable()V
            .locals 0
            invoke-direct {p0}, Lcom/yandex/io/JniSpotterCapability;->nativeEnable()V
            return-void
        .end method
        .method public disable()V
            .locals 0
            invoke-direct {p0}, Lcom/yandex/io/JniSpotterCapability;->nativeDisable()V
            return-void
        .end method
        """
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexAliceWakeup], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("->nativeEnable()V"))
        XCTAssertTrue(output.contains("->nativeDisable()V"))
        let changed = source.replacingOccurrences(of: "nativeEnable()", with: "nativeOther()")
        XCTAssertEqual(Engine.transformSmali(changed, selected: [.yandexAliceWakeup], file: "fixture", structuralOnly: true).0, changed)
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexMetrica], file: "fixture", structuralOnly: true).0, source)
    }

    func testSilentPushObserverRequiresSchedulingMarker() throws {
        let source = """
        .class public Ljb1;
        .super Ljava/lang/Object;
        .method public a(Ljava/lang/String;Ljava/lang/String;)V
            .locals 2
            iget-object v2, v2, Ljb1;->a:Landroid/app/Application;
            const-string v3, "received silent push with data="
            const-string v0, "AliceRemindersRefresher"
            invoke-static {v3, v4, v0}, Lb56;->z(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
            if-nez v4, :L000c
            goto :L0025
            :L000c
            invoke-static {v4}, Landroid/net/Uri;->parse(Ljava/lang/String;)Landroid/net/Uri;
            move-result-object v3
            invoke-virtual {v3}, Landroid/net/Uri;->getScheme()Ljava/lang/String;
            move-result-object v4
            const-string v1, "dialog"
            invoke-static {v4, v1}, Lkotlin/jvm/internal/Intrinsics;->e(Ljava/lang/Object;Ljava/lang/Object;)Z
            move-result v4
            if-nez v4, :L001d
            goto :L0025
            :L001d
            const-string v4, "directives"
            invoke-virtual {v3, v4}, Landroid/net/Uri;->getQueryParameter(Ljava/lang/String;)Ljava/lang/String;
            move-result-object v3
            if-nez v3, :L0026
            :L0025
            return-void
            :L0026
            const-string v4, "Starting scheduling alice reminders synchronization"
            invoke-static {v0, v4}, Lcom/yandex/android/common/logger/Log;->a(Ljava/lang/String;Ljava/lang/String;)V
            sget-object v4, Lf9f0;->f:Lf9f0;
            invoke-virtual {v4, v2, v3}, Lf9f0;->s(Landroid/content/Context;Ljava/lang/String;)V
            return-void
        .end method
        """
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexAliceSilentPush], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("Lf9f0;->s("))
        let different = source.replacingOccurrences(of: "Lf9f0;->s(", with: "Lf9f0;->other(")
        XCTAssertEqual(Engine.transformSmali(different, selected: [.yandexAliceSilentPush], file: "fixture", structuralOnly: true).0, different)
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexPushAnalytics], file: "fixture", structuralOnly: true).0, source)
    }

    func testReporterCopyDefaultsKeepOtherFields() throws {
        let cls = YandexBrowser1928364978Profile.reporterConfigOwner
        let fields = [
            "apiKey:Ljava/lang/String;", "sessionTimeout:Ljava/lang/Integer;",
            "logs:Ljava/lang/Boolean;", "dataSendingEnabled:Ljava/lang/Boolean;",
            "maxReportsInDatabaseCount:Ljava/lang/Integer;", "userProfileID:Ljava/lang/String;",
            "dispatchPeriodSeconds:Ljava/lang/Integer;", "maxReportsCount:Ljava/lang/Integer;",
            "appEnvironment:Ljava/util/Map;", "errorEnvironment:Ljava/util/Map;",
            "additionalConfig:Ljava/util/Map;"
        ]
        var body = ["invoke-direct {p0}, Ljava/lang/Object;-><init>()V"]
        for field in fields {
            let register = field.hasPrefix("additionalConfig:") ? "p1" : "v0"
            body += ["iget-object " + register + ", p1, " + cls + "->" + field,
                     "iput-object " + register + ", p0, " + cls + "->" + field]
        }
        body.append("return-void")
        let patched = try XCTUnwrap(YandexBrowser1928364978Profile.configDefaultsBody(owner: cls, copy: true, registers: ".locals 1", code: body))
        var expected = body
        expected.insert("    sget-object v0, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;", at: 8)
        XCTAssertEqual(patched, expected)
        XCTAssertNil(YandexBrowser1928364978Profile.configDefaultsBody(owner: cls, copy: true, registers: ".locals 1", code: patched))
        var wrong = body
        wrong[7] = "iget-object v0, p1, " + cls + "->logs:Ljava/lang/Boolean;"
        XCTAssertNil(YandexBrowser1928364978Profile.configDefaultsBody(owner: cls, copy: true, registers: ".locals 1", code: wrong))
        XCTAssertNil(YandexBrowser1928364978Profile.configDefaultsBody(owner: cls, copy: false, registers: ".locals 1", code: body))
    }

    func testPhysicalRegisterAliasesInReporterCopy() throws {
        let p = YandexBrowser1928364978Profile.self
        let cls = p.reporterConfigOwner
        let fields = [
            "apiKey:Ljava/lang/String;", "sessionTimeout:Ljava/lang/Integer;",
            "logs:Ljava/lang/Boolean;", "dataSendingEnabled:Ljava/lang/Boolean;",
            "maxReportsInDatabaseCount:Ljava/lang/Integer;", "userProfileID:Ljava/lang/String;",
            "dispatchPeriodSeconds:Ljava/lang/Integer;", "maxReportsCount:Ljava/lang/Integer;",
            "appEnvironment:Ljava/util/Map;", "errorEnvironment:Ljava/util/Map;",
            "additionalConfig:Ljava/util/Map;"
        ]
        var body = ["invoke-direct {v1}, Ljava/lang/Object;-><init>()V"]
        for field in fields {
            let register = field.hasPrefix("additionalConfig:") ? "v2" : "v0"
            body += ["iget-object " + register + ", v2, " + cls + "->" + field,
                     "iput-object " + register + ", v1, " + cls + "->" + field]
        }
        body.append("return-void")
        var expected = body
        expected.insert("    sget-object v0, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;", at: 8)
        XCTAssertEqual(p.configDefaultsBody(owner: cls, copy: true, registers: ".registers 3", code: body), expected)
        XCTAssertEqual(p.configDefaultsBody(owner: cls, copy: true, registers: ".locals 1", code: body), expected)
        XCTAssertNil(p.configDefaultsBody(owner: cls, copy: true, registers: ".registers 3", code: expected))
    }

    func testAllThreeOptOutDispatchersWithPhysicalRegisters() throws {
        let p = YandexBrowser1928364978Profile.self
        for (locals, name, args) in [(0, "setDataSendingEnabled", "Z"), (0, "a", "Z"), (1, "a", "ZZ")] {
            let receiver = "v\(locals)"
            let flag = "v\(locals + 1)"
            let physical = locals == 0 ? "{\(receiver), \(flag)}" : "{\(receiver), \(flag), v0}"
            let canonical = locals == 0 ? "{p0, p1}" : "{p0, p1, v0}"
            let reference = "Lio/appmetrica/analytics/impl/Bd;->\(name)(\(args))V"
            let target = "invoke-interface " + canonical + ", " + reference
            var body = [
                "iget-object \(receiver), \(receiver), Lio/appmetrica/analytics/impl/D2;->a:Lio/appmetrica/analytics/impl/G0;",
                "invoke-virtual {\(receiver)}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
                "invoke-static {}, Lio/appmetrica/analytics/impl/F0;->c()Lio/appmetrica/analytics/impl/Bd;",
                "move-result-object \(receiver)"
            ]
            if locals == 1 { body.append("const/4 v0, 0x1") }
            body += ["invoke-interface " + physical + ", " + reference, "return-void"]
            var expected = body
            expected.insert("    const/4 p1, 0x0", at: body.count - 2)
            XCTAssertEqual(p.optOutBody(registers: ".registers \(locals + 2)", code: body, locals: locals, target: target), expected)
            XCTAssertNil(p.optOutBody(registers: ".registers \(locals + 2)", code: expected, locals: locals, target: target))
            var changed = body
            changed[0] = changed[0].replacingOccurrences(of: "D2;->a:", with: "D2;->b:")
            XCTAssertNil(p.optOutBody(registers: ".registers \(locals + 2)", code: changed, locals: locals, target: target))
            if locals == 1 {
                changed = body
                changed[4] = "const/4 v0, 0x0"
                XCTAssertNil(p.optOutBody(registers: ".registers 3", code: changed, locals: locals, target: target))
            }
        }
        XCTAssertEqual(p.canonicalMetricaRegisters("iget-object v0, v1, Ltest/v1;->v2:Ljava/lang/String;", locals: 1),
                       "iget-object v0, p0, Ltest/v1;->v2:Ljava/lang/String;")
    }

    func testQuarkSpotterKeepsBothCleanupPaths() throws {
        let owner = YandexBrowser1928364978Profile.quarkSpotterOwner
        let native = YandexBrowser1928364978Profile.quarkNativeOwner
        let scope = "Lcom/yandex/quark/utils/jni/NativePointerScopes;"
        let instance = "sget-object v0, " + scope + "->INSTANCE:" + scope
        let cleanup = "invoke-virtual {v0, p1, v1, v1}, " + scope + "->exit(Ljava/lang/Object;Ljava/lang/Object;Lcom/yandex/quark/utils/jni/RetainedPointers;)V"
        for name in ["nativeEnable", "nativeStart"] {
            let body = [
                instance,
                "invoke-virtual {v0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
                "const/4 v1, 0x0", ":try_start_0",
                "iget-wide v2, p1, Lcom/yandex/quark/utils/jni/NativeSharedPtr;->address:J",
                "iget-object p0, p0, " + owner + "->nativeMethods:" + native,
                "invoke-virtual {p0, v2, v3}, " + native + "->" + name + "(J)V",
                ":try_end_0", ".catchall {:try_start_0 .. :try_end_0} :catchall_0",
                cleanup, "return-void", ":catchall_0", "move-exception p0", instance, cleanup, "throw p0"
            ]
            var expected = body
            expected[6] = "    nop"
            XCTAssertEqual(YandexBrowser1928364978Profile.quarkSpotterBody(name: name, registers: ".locals 4", code: body), expected)
            XCTAssertNil(YandexBrowser1928364978Profile.quarkSpotterBody(name: name, registers: ".locals 4", code: expected))
            XCTAssertNil(YandexBrowser1928364978Profile.quarkSpotterBody(name: name, registers: ".locals 3", code: body))
            var wrongCatch = body
            wrongCatch[8] = ".catchall {:try_start_0 .. :catchall_0} :catchall_0"
            XCTAssertNil(YandexBrowser1928364978Profile.quarkSpotterBody(name: name, registers: ".locals 4", code: wrongCatch))
            var changed = body
            changed[9] = "nop"
            XCTAssertNil(YandexBrowser1928364978Profile.quarkSpotterBody(name: name, registers: ".locals 4", code: changed))
            let fixture = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public " + name + "(Lcom/yandex/quark/utils/jni/NativeSharedPtr;)V\n    .locals 4\n" + body.joined(separator: "\n") + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(fixture, selected: [.yandexAliceWakeup], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertFalse(output.contains(native + "->" + name))
            XCTAssertEqual(output.components(separatedBy: scope + "->exit").count, 3)
            XCTAssertEqual(Engine.transformSmali(fixture, selected: [.yandexPushAnalytics], file: "fixture", structuralOnly: true).0, fixture)
        }
    }

    func testMetricaContextRequiresExactDelegate() throws {
        let owner = YandexBrowser1928364978Profile.owner
        let config = "Lio/appmetrica/analytics/impl/F0;->c()Lio/appmetrica/analytics/impl/Bd;"
        let delegate = "Lio/appmetrica/analytics/impl/Bd;->setUserProfileID(Ljava/lang/String;)V"
        let input = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public static d(" + owner + "Ljava/lang/String;)V\n    .locals 0\n    iget-object p0, p0, Lio/appmetrica/analytics/impl/D2;->a:Lio/appmetrica/analytics/impl/G0;\n    invoke-virtual {p0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;\n    invoke-static {}, " + config + "\n    move-result-object p0\n    invoke-interface {p0, p1}, " + delegate + "\n    return-void\n.end method\n"
        let (output, hits) = Engine.transformSmali(input, selected: [.yandexMetricaContext], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains(delegate))
        let changed = input.replacingOccurrences(of: "setUserProfileID", with: "setOtherID")
        XCTAssertEqual(Engine.transformSmali(changed, selected: [.yandexMetricaContext], file: "fixture", structuralOnly: true).0, changed)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.yandexMetrica], file: "fixture", structuralOnly: true).0, input)
    }

    func testWebViewRuleRequiresBothAnalyticsBridges() {
        let input = """
        .class public Lio/appmetrica/analytics/impl/W0;
        .super Ljava/lang/Object;
        .method public a(Landroid/webkit/WebView;)V
            .locals 3
            iget-object v0, v3, Lio/appmetrica/analytics/impl/W0;->f:Lio/appmetrica/analytics/impl/B2;
            iget-object v1, v0, Lio/appmetrica/analytics/impl/B2;->a:Lio/appmetrica/analytics/impl/i;
            const/4 v2, 0x0
            invoke-virtual {v1, v2}, Lio/appmetrica/analytics/impl/nq;->validate(Ljava/lang/Object;)Lio/appmetrica/analytics/coreutils/internal/validation/ValidationResult;
            iget-object v0, v0, Lio/appmetrica/analytics/impl/B2;->l:Lio/appmetrica/analytics/impl/nq;
            invoke-virtual {v0, v4}, Lio/appmetrica/analytics/impl/nq;->validate(Ljava/lang/Object;)Lio/appmetrica/analytics/coreutils/internal/validation/ValidationResult;
            iget-object v0, v3, Lio/appmetrica/analytics/impl/W0;->h:Lio/appmetrica/analytics/impl/Mp;
            iget-object v0, v0, Lio/appmetrica/analytics/impl/Mp;->b:Lio/appmetrica/analytics/impl/vr;
            invoke-virtual {v0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;
            :L0014
            invoke-virtual {v4}, Landroid/webkit/WebView;->getSettings()Landroid/webkit/WebSettings;
            move-result-object v1
            invoke-virtual {v1}, Landroid/webkit/WebSettings;->getJavaScriptEnabled()Z
            move-result v1
            if-eqz v1, :L004d
            new-instance v1, Lio/appmetrica/analytics/internal/js/AppMetricaJsInterface;
            invoke-direct {v1, v3}, Lio/appmetrica/analytics/internal/js/AppMetricaJsInterface;-><init>(Lio/appmetrica/analytics/impl/W0;)V
            const-string v2, "AppMetrica"
            invoke-virtual {v4, v1, v2}, Landroid/webkit/WebView;->addJavascriptInterface(Ljava/lang/Object;Ljava/lang/String;)V
            new-instance v1, Lio/appmetrica/analytics/internal/js/AppMetricaInitializerJsInterface;
            invoke-direct {v1, v3}, Lio/appmetrica/analytics/internal/js/AppMetricaInitializerJsInterface;-><init>(Lio/appmetrica/analytics/impl/W0;)V
            const-string v2, "AppMetricaInitializer"
            invoke-virtual {v4, v1, v2}, Landroid/webkit/WebView;->addJavascriptInterface(Ljava/lang/Object;Ljava/lang/String;)V
            new-instance v4, Lio/appmetrica/analytics/impl/sr;
            invoke-direct {v4}, Lio/appmetrica/analytics/impl/sr;-><init>()V
            monitor-enter v0
            :L0038
            iget-object v1, v0, Lio/appmetrica/analytics/impl/vr;->b:Lio/appmetrica/analytics/logger/appmetrica/internal/PublicLogger;
            if-nez v1, :L0044
            iget-object v1, v0, Lio/appmetrica/analytics/impl/vr;->a:Ljava/util/ArrayList;
            invoke-virtual {v1, v4}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z
            goto :L0047
            :L0042
            move-exception v4
            goto :L004b
            :L0044
            invoke-virtual {v4, v1}, Lio/appmetrica/analytics/impl/sr;->consume(Ljava/lang/Object;)V
            :L0047
            monitor-exit v0
            goto :L005e
            :L0049
            move-exception v4
            goto :L0056
            :L004b
            monitor-exit v0
            throw v4
            :L004d
            new-instance v4, Lio/appmetrica/analytics/impl/tr;
            invoke-direct {v4}, Lio/appmetrica/analytics/impl/tr;-><init>()V
            invoke-virtual {v0, v4}, Lio/appmetrica/analytics/impl/vr;->a(Lio/appmetrica/analytics/coreapi/internal/backport/Consumer;)V
            :L0055
            goto :L005e
            :L0056
            new-instance v1, Lio/appmetrica/analytics/impl/ur;
            invoke-direct {v1, v4}, Lio/appmetrica/analytics/impl/ur;-><init>(Ljava/lang/Throwable;)V
            invoke-virtual {v0, v1}, Lio/appmetrica/analytics/impl/vr;->a(Lio/appmetrica/analytics/coreapi/internal/backport/Consumer;)V
            :L005e
            new-instance v4, Lkda0;
            const/4 v0, 0x1
            invoke-direct {v4, v3, v0}, Lkda0;-><init>(Lio/appmetrica/analytics/impl/W0;B)V
            iget-object v3, v3, Lio/appmetrica/analytics/impl/D2;->e:Lio/appmetrica/analytics/coreapi/internal/executors/IHandlerExecutor;
            invoke-static {v4, v3}, Lio/appmetrica/analytics/impl/M0;->a(Ljava/lang/Runnable;Lio/appmetrica/analytics/coreapi/internal/executors/IHandlerExecutor;)V
            return-void
            .catchall {:L0014 .. :L0038} :L0049
            .catchall {:L0038 .. :L0047} :L0042
            .catchall {:L0047 .. :L0055} :L0049
        .end method
        """
        let (output, hits) = Engine.transformSmali(input, selected: [.yandexMetricaWebView], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("addJavascriptInterface"))
        let changed = input.replacingOccurrences(of: "Lio/appmetrica/analytics/internal/js/AppMetricaInitializerJsInterface;", with: "Lother/Initializer;")
        XCTAssertEqual(Engine.transformSmali(changed, selected: [.yandexMetricaWebView], file: "fixture", structuralOnly: true).0, changed)
        let wrongCatch = input.replacingOccurrences(of: ".catchall {:L0038 .. :L0047} :L0042", with: ".catchall {:L0038 .. :L0047} :L0049")
        XCTAssertEqual(Engine.transformSmali(wrongCatch, selected: [.yandexMetricaWebView], file: "fixture", structuralOnly: true).0, wrongCatch)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.yandexMetricaContext], file: "fixture", structuralOnly: true).0, input)
    }

    func testMetricaOptOutPreservesDispatch() throws {
        let target = "invoke-interface {p0, p1}, Lio/appmetrica/analytics/impl/Bd;->setDataSendingEnabled(Z)V"
        let body = [
            "iget-object p0, p0, Lio/appmetrica/analytics/impl/D2;->a:Lio/appmetrica/analytics/impl/G0;",
            "invoke-virtual {p0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
            "invoke-static {}, Lio/appmetrica/analytics/impl/F0;->c()Lio/appmetrica/analytics/impl/Bd;",
            "move-result-object p0",
            target, "return-void"
        ]
        let patched = try XCTUnwrap(YandexBrowser1928364978Profile.optOutBody(registers: ".locals 0", code: body, locals: 0, target: target))
        var expected = body
        expected.insert("    const/4 p1, 0x0", at: 4)
        XCTAssertEqual(patched, expected)
        XCTAssertNil(YandexBrowser1928364978Profile.optOutBody(registers: ".locals 1", code: body, locals: 0, target: target))
        XCTAssertNil(YandexBrowser1928364978Profile.optOutBody(registers: ".locals 0", code: patched, locals: 0, target: target))
        var different = body
        different[0] = different[0].replacingOccurrences(of: "D2;->a:", with: "D2;->b:")
        XCTAssertNil(YandexBrowser1928364978Profile.optOutBody(registers: ".locals 0", code: different, locals: 0, target: target))
    }
}
