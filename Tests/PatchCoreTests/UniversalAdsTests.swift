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
    func testRejectsWrongOpcodeAndRegisterCountAndSDKInternals() throws {
        XCTAssertFalse(UniversalAds.validRegisters("v0", opcode: "invoke-virtual", expected: 2))
        XCTAssertFalse(UniversalAds.validRegisters("v0 .. p1", opcode: "invoke-virtual/range", expected: 2))
        XCTAssertFalse(UniversalAds.validRegisters("v0, v1", opcode: "invoke-static", expected: 2))
        let sdk = source.replacingOccurrences(of: "Lexample/Main;", with: "Lcom/google/android/gms/ads/Internal;")
        XCTAssertEqual(try UniversalAds.inspect(sdk, file: "Internal.smali", apply: true).output, sdk)
        XCTAssertThrowsError(try UniversalAds.inspect(source.replacingOccurrences(of: ".end method", with: ""), file: "Main.smali", apply: true))
    }
}
