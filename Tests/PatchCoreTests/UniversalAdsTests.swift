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
    func testRejectsWrongOpcodeAndRegisterCountAndSDKInternals() throws {
        XCTAssertFalse(UniversalAds.validRegisters("v0", opcode: "invoke-virtual", expected: 2))
        XCTAssertFalse(UniversalAds.validRegisters("v0 .. p1", opcode: "invoke-virtual/range", expected: 2))
        XCTAssertFalse(UniversalAds.validRegisters("v0, v1", opcode: "invoke-static", expected: 2))
        let sdk = source.replacingOccurrences(of: "Lexample/Main;", with: "Lcom/google/android/gms/ads/Internal;")
        XCTAssertEqual(try UniversalAds.inspect(sdk, file: "Internal.smali", apply: true).output, sdk)
        XCTAssertThrowsError(try UniversalAds.inspect(source.replacingOccurrences(of: ".end method", with: ""), file: "Main.smali", apply: true))
    }
}
