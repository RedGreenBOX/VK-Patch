import Foundation
import XCTest
@testable import PatchCore
final class UniversalAdsTests: XCTestCase {
    let source = """
    .class public Lexample/Main;
    .super Ljava/lang/Object;
    .method public f()V
        .locals 3
        invoke-virtual {v0, v1}, Lcom/google/android/gms/ads/AdView;->loadAd(Lcom/google/android/gms/ads/AdRequest;)V
        invoke-virtual/range {v0 .. v0}, Lcom/applovin/mediation/ads/MaxAdView;->loadAd()V
        invoke-virtual {v0, v1}, Lcom/google/android/gms/ads/interstitial/InterstitialAd;->show(Landroid/app/Activity;)V
        invoke-virtual {v0, v1}, Lexample/Unknown;->loadAd(Ljava/lang/String;)V
        invoke-static {v0}, Lexample/Other;->loadAd()Ljava/lang/Object;
        move-result-object v1
        const-string v2, "invoke-virtual {v0}, Lcom/applovin/mediation/ads/MaxAdView;->loadAd()V"
        return-void
    .end method
    """
    func testAnalysisAndExactBannerCalls() throws {
        let preview = try UniversalAds.inspect(source, file: "Main.smali", apply: false)
        XCTAssertEqual(preview.output, source)
        XCTAssertEqual(preview.patchable, 2)
        XCTAssertEqual(preview.review, 3)
        XCTAssertEqual(preview.sdkNames, ["Google Mobile Ads","AppLovin MAX"])
        let applied = try UniversalAds.inspect(source, file: "Main.smali", apply: true)
        XCTAssertEqual(applied.output.components(separatedBy: "nop # VKPatch:").count - 1, 2)
        XCTAssertTrue(applied.output.contains("InterstitialAd;->show"))
        XCTAssertTrue(applied.output.contains("move-result-object v1"))
        XCTAssertTrue(applied.output.contains("const-string v2"))
        XCTAssertEqual(try UniversalAds.inspect(applied.output, file: "Main.smali", apply: false).patchable, 0)
    }
    func testCategorySelectionAndLocationPreservation() throws {
        let fixture = """
        .class public Lexample/Main;
        .super Ljava/lang/Object;
        .method public f()V
            .locals 4
            invoke-virtual {v0, v1, v2}, Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V
            invoke-static {v0}, Lio/appmetrica/analytics/AppMetrica;->setLocation(Landroid/location/Location;)V
            invoke-virtual {v0}, Landroid/location/Location;->getLatitude()D
            move-result-wide v1
            invoke-static {v0}, Lcom/adjust/sdk/Adjust;->trackEvent(Lcom/adjust/sdk/AdjustEvent;)V
            invoke-static {v0}, Lexample/Other;->setLocation(Landroid/location/Location;)V
            invoke-virtual {v0}, Lio/appmetrica/analytics/AppMetrica;->setLocation(Landroid/location/Location;)V
            return-void
        .end method
        """
        let preview = try UniversalAds.inspect(fixture,file:"Main.smali",apply:false,categories:Set(UniversalModification.allCases))
        XCTAssertEqual(preview.patchable,3)
        XCTAssertEqual(preview.available[.locationSharing],1)
        let result = try UniversalAds.inspect(fixture,file:"Main.smali",apply:true,categories:[.locationSharing])
        XCTAssertEqual(result.patchable,1)
        XCTAssertTrue(result.output.contains("nop # VKPatch: locationSharing disabled"))
        XCTAssertTrue(result.output.contains("FirebaseAnalytics;->logEvent"))
        XCTAssertTrue(result.output.contains("Location;->getLatitude()D"))
        XCTAssertTrue(result.output.contains("move-result-wide v1"))
        XCTAssertTrue(result.output.contains("Lexample/Other;->setLocation"))
        XCTAssertTrue(result.output.contains("invoke-virtual {v0}, Lio/appmetrica"))
        XCTAssertEqual(try UniversalAds.inspect(result.output,file:"Main.smali",apply:false,categories:[.locationSharing]).patchable,0)
        let sdk = fixture.replacingOccurrences(of:"Lexample/Main;",with:"Lio/appmetrica/analytics/Internal;")
        XCTAssertEqual(try UniversalAds.inspect(sdk,file:"Internal.smali",apply:true,categories:Set(UniversalModification.allCases)).output,sdk)
    }
    func testSDKPrivacySettersKeepCallerRegistersAndUseCorrectBoolean() throws {
        let fixture = """
        .class public Lexample/Main;
        .super Ljava/lang/Object;
        .method public f()V
            .locals 4
            const/4 v1, 0x1
            invoke-static {v1}, Lio/appmetrica/analytics/AppMetrica;->setLocationTracking(Z)V
            invoke-virtual/range {v0 .. v1}, Lcom/appsflyer/AppsFlyerLib;->setDisableAdvertisingIdentifiers(Z)V
            invoke-virtual {v0, v1}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setAnalyticsCollectionEnabled(Z)V
            invoke-static {v1}, Lexample/Other;->setLocationTracking(Z)V
            invoke-static {v1}, Lio/appmetrica/analytics/AppMetrica;->setLocationTracking(Z)V
            return-void
        .end method
        """
        let preview = try UniversalAds.inspect(fixture,file:"Main.smali",apply:false,categories:Set(UniversalModification.allCases))
        XCTAssertEqual(preview.patchable,4)
        XCTAssertEqual(preview.available[.sdkLocation],2)
        let result = try UniversalAds.inspect(fixture,file:"Main.smali",apply:true,categories:[.sdkLocation,.sdkIdentifiers])
        XCTAssertEqual(result.patchable,3)
        XCTAssertEqual(result.output.components(separatedBy: ".method private static vkpatch$privacy$").count-1,2)
        XCTAssertTrue(result.output.contains("const/4 v1, 0x1"))
        XCTAssertTrue(result.output.contains("invoke-static/range {v0 .. v1}, Lexample/Main;->vkpatch$privacy$"))
        XCTAssertTrue(result.output.contains("const/4 v0, 0x0\n    invoke-static {v0}, Lio/appmetrica/analytics/AppMetrica;->setLocationTracking(Z)V"))
        XCTAssertTrue(result.output.contains("const/4 v0, 0x1\n    invoke-virtual {p0, v0}, Lcom/appsflyer/AppsFlyerLib;->setDisableAdvertisingIdentifiers(Z)V"))
        XCTAssertTrue(result.output.contains("FirebaseAnalytics;->setAnalyticsCollectionEnabled(Z)V"))
        XCTAssertTrue(result.output.contains("Lexample/Other;->setLocationTracking(Z)V"))
        XCTAssertEqual(try UniversalAds.inspect(result.verificationSource,file:"Main.smali",apply:false,categories:[.sdkLocation,.sdkIdentifiers]).patchable,0)
        XCTAssertEqual(try UniversalAds.inspect(result.output,file:"Main.smali",apply:true,categories:[.sdkLocation,.sdkIdentifiers]).output,result.output)
        let iface = fixture.replacingOccurrences(of:".class public ",with:".class public interface abstract ")
        XCTAssertEqual(try UniversalAds.inspect(iface,file:"Main.smali",apply:true,categories:[.sdkLocation,.sdkIdentifiers]).output,iface)
    }
    func testExtendedAnalyticsAndDiagnosticCatalog() throws {
        let fixture = """
        .class public Lexample/Main;
        .super Ljava/lang/Object;
        .method public f()V
            .locals 5
            invoke-virtual {v0, v1, v2}, Lcom/mixpanel/android/mpmetrics/MixpanelAPI;->track(Ljava/lang/String;Lorg/json/JSONObject;)V
            invoke-static/range {v0 .. v2}, Lio/appmetrica/analytics/AppMetrica;->reportError(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V
            invoke-virtual {v0, v1}, Lcom/google/firebase/perf/FirebasePerformance;->setPerformanceCollectionEnabled(Z)V
            invoke-virtual {v0, v1, v2}, Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKey(Ljava/lang/String;I)V
            invoke-static {v0, v1}, Lio/sentry/Sentry;->setExtra(Ljava/lang/String;Ljava/lang/String;)V
            invoke-virtual {v0, v1}, Lcom/mixpanel/android/mpmetrics/MixpanelAPI;->identify(Ljava/lang/String;)V
            invoke-virtual {v0, v1}, Lexample/Login;->setUserId(Ljava/lang/String;)V
            invoke-virtual {v0, v1}, Lcom/mixpanel/android/mpmetrics/MixpanelAPI;->track(Ljava/lang/String;)Ljava/lang/Object;
            move-result-object v2
            invoke-static {v0, v1}, Lcom/mixpanel/android/mpmetrics/MixpanelAPI;->track(Ljava/lang/String;)V
            return-void
        .end method
        """
        let all = Set(UniversalModification.allCases)
        let preview = try UniversalAds.inspect(fixture,file:"Main.smali",apply:false,categories:all)
        XCTAssertEqual(preview.patchable,5)
        XCTAssertEqual(preview.available[.analytics],1)
        XCTAssertEqual(preview.available[.crashes],1)
        XCTAssertEqual(preview.available[.telemetry],2)
        XCTAssertEqual(preview.available[.sdkCollection],1)
        let selected = try UniversalAds.inspect(fixture,file:"Main.smali",apply:true,categories:[.telemetry,.sdkCollection])
        XCTAssertEqual(selected.patchable,3)
        XCTAssertEqual(selected.output.components(separatedBy:"nop # VKPatch: telemetry disabled").count-1,2)
        XCTAssertTrue(selected.output.contains("const/4 v0, 0x0\n    invoke-virtual {p0, v0}, Lcom/google/firebase/perf/FirebasePerformance;->setPerformanceCollectionEnabled(Z)V"))
        XCTAssertTrue(selected.output.contains("MixpanelAPI;->track(Ljava/lang/String;Lorg/json/JSONObject;)V"))
        XCTAssertTrue(selected.output.contains("AppMetrica;->reportError"))
        XCTAssertTrue(selected.output.contains("Lexample/Login;->setUserId"))
        XCTAssertTrue(selected.output.contains("MixpanelAPI;->identify"))
        XCTAssertTrue(selected.output.contains("move-result-object v2"))
        XCTAssertEqual(try UniversalAds.inspect(selected.verificationSource,file:"Main.smali",apply:false,categories:[.telemetry,.sdkCollection]).patchable,0)
        let sdk = fixture.replacingOccurrences(of:"Lexample/Main;",with:"Lcom/mixpanel/android/mpmetrics/Internal;")
        XCTAssertEqual(try UniversalAds.inspect(sdk,file:"Internal.smali",apply:true,categories:all).output,sdk)
    }
    func testRejectsWrongOpcodeAndRegisterCountAndSDKInternals() throws {
        XCTAssertFalse(UniversalAds.validRegisters("v0", opcode: "invoke-virtual", expected: 2))
        XCTAssertFalse(UniversalAds.validRegisters("v0 .. p1", opcode: "invoke-virtual/range", expected: 2))
        XCTAssertFalse(UniversalAds.validRegisters("v0, v1", opcode: "invoke-static", expected: 2))
        let sdk = source.replacingOccurrences(of: "Lexample/Main;", with: "Lcom/google/android/gms/ads/Internal;")
        XCTAssertEqual(try UniversalAds.inspect(sdk, file: "Internal.smali", apply: true).output, sdk)
        XCTAssertThrowsError(try UniversalAds.inspect(source.replacingOccurrences(of: ".end method", with: ""), file: "Main.smali", apply: true))
    }
    func testClassCountUsesFixedHeaderAndValidatesBounds() throws {
        let size = 20*1024*1024
        var header = Data(repeating:0,count:112)
        header.replaceSubrange(0..<8,with:[100,101,120,10,48,51,53,0])
        func set(_ offset:Int,_ value:Int) {
            for i in 0..<4 { header[offset+i] = UInt8(truncatingIfNeeded:value>>(8*i)) }
        }
        set(32,size); set(36,112); set(40,0x12345678)
        set(96,60_000); set(100,112)
        XCTAssertEqual(try UniversalAds.classCount(header:header,size:UInt64(size)),60_000)
        XCTAssertThrowsError(try UniversalAds.classCount(header:header,size:UInt64(size)-1))
        set(100,size-16)
        XCTAssertThrowsError(try UniversalAds.classCount(header:header,size:UInt64(size)))
        set(100,113)
        XCTAssertThrowsError(try UniversalAds.classCount(header:header,size:UInt64(size)))
        set(100,112); set(96,65_537)
        XCTAssertThrowsError(try UniversalAds.classCount(header:header,size:UInt64(size)))
    }

}
