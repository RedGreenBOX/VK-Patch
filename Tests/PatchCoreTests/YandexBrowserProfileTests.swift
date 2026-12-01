import XCTest
@testable import PatchCore

final class YandexBrowserProfileTests: XCTestCase {
    func testIsolationAndCatalog() throws {
        let profile = ApplicationProfile.yandexBrowser
        XCTAssertEqual(profile.rawValue, "com.yandex.browser")
        XCTAssertEqual(Set(profile.patches), [.yandexMetrica, .yandexMetricaOptOut, .yandexPushAnalytics, .yandexAliceWakeup, .yandexAliceSilentPush, .yandexAppsFlyerEvents, .yandexMetricaContext, .yandexMetricaWebView, .yandexAppsFlyerPrivacy, .yandexAdsConsent, .yandexTabletBanner, .yandexAdsLocation, .yandexTabletAdStats, .yandexAliceAds, .yandexFeedBulkAds, .yandexTouchPrivacy, .yandexExplicitIdentifiers, .yandexAliceSystemAssistant, .yandexCrashlyticsAutoEnable, .manifestPrivacy])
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
        XCTAssertEqual(YandexBrowser1928364978Profile.rules.count, 80)
        try RuleCatalog.validate()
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
            .locals 1
            invoke-static {p2}, Landroid/net/Uri;->parse(Ljava/lang/String;)Landroid/net/Uri;
            move-result-object v0
            invoke-virtual {v0, p1}, Landroid/net/Uri;->getQueryParameter(Ljava/lang/String;)Ljava/lang/String;
            move-result-object p2
            invoke-static {v0, p2}, Lf9f0;->s(Landroid/content/Context;Ljava/lang/String;)V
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
        let owner = YandexBrowser1928364978Profile.owner
        let js = "Lio/appmetrica/analytics/internal/js/AppMetricaJsInterface;"
        let initializer = "Lio/appmetrica/analytics/internal/js/AppMetricaInitializerJsInterface;"
        let input = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public a(Landroid/webkit/WebView;)V\n    .locals 3\n    invoke-virtual {v0}, Landroid/webkit/WebSettings;->getJavaScriptEnabled()Z\n    move-result v0\n    new-instance v1, " + js + "\n    invoke-direct {v1, p0}, " + js + "-><init>(" + owner + ")V\n    const-string v2, \"AppMetrica\"\n    invoke-virtual {p1, v1, v2}, Landroid/webkit/WebView;->addJavascriptInterface(Ljava/lang/Object;Ljava/lang/String;)V\n    new-instance v1, " + initializer + "\n    invoke-direct {v1, p0}, " + initializer + "-><init>(" + owner + ")V\n    const-string v2, \"AppMetricaInitializer\"\n    invoke-virtual {p1, v1, v2}, Landroid/webkit/WebView;->addJavascriptInterface(Ljava/lang/Object;Ljava/lang/String;)V\n    return-void\n.end method\n"
        let (output, hits) = Engine.transformSmali(input, selected: [.yandexMetricaWebView], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("addJavascriptInterface"))
        let changed = input.replacingOccurrences(of: initializer, with: "Lother/Initializer;")
        XCTAssertEqual(Engine.transformSmali(changed, selected: [.yandexMetricaWebView], file: "fixture", structuralOnly: true).0, changed)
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
