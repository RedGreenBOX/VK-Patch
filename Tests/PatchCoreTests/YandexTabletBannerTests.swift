import XCTest
@testable import PatchCore

final class YandexTabletBannerTests: XCTestCase {
    func testScheduleUsesLocalHideAndRejectsChangedTarget() throws {
        let cls = YandexTabletBannerProfile.owner
        let body = [
            "const-string v0, \"ad_unit_id\"",
            "const-string v1, \"ad_request_configuration_parameters\"",
            "const-string v2, \"NtpTabletAdBanner\"",
            "const-string v3, \"session: scheduleNativeAdLoad adUnitId=\"",
            "invoke-direct {v3, v0}, Lcom/yandex/mobile/ads/common/AdRequest$Builder;-><init>(Ljava/lang/String;)V",
            "invoke-virtual {v3, v0}, Lcom/yandex/mobile/ads/common/AdRequest$Builder;->setParameters(Ljava/util/Map;)Lcom/yandex/mobile/ads/common/AdRequest$Builder;",
            "invoke-virtual {v3}, Lcom/yandex/mobile/ads/common/AdRequest$Builder;->build()Lcom/yandex/mobile/ads/common/AdRequest;",
            "invoke-direct/range {v4 .. v9}, Lcm60;-><init>(Ldm60;IZLcom/yandex/mobile/ads/common/AdRequest;Lj6a;)V",
            "invoke-static {v0, v1, v2, v3, v4}, " + YandexTabletBannerProfile.launch,
            "return-void"
        ]
        let fixture = ".class public " + cls + "\n.super Ljava/lang/Object;\n.method public h(IZ)V\n    .locals 10\n" + body.joined(separator: "\n") + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(fixture, selected: [.yandexTabletBanner], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("invoke-virtual {p0}, " + YandexTabletBannerProfile.hide))
        XCTAssertFalse(output.contains(YandexTabletBannerProfile.launch))
        XCTAssertEqual(Engine.transformSmali(fixture, selected: [.yandexAdsConsent], file: "fixture", structuralOnly: true).0, fixture)
        let changed = fixture.replacingOccurrences(of: "ad_unit_id", with: "unrelated")
        XCTAssertEqual(Engine.transformSmali(changed, selected: [.yandexTabletBanner], file: "fixture", structuralOnly: true).0, changed)
        XCTAssertNil(YandexTabletBannerProfile.replacement(signature: "h(IZ)V", registers: ".locals 9", code: body))
        XCTAssertNil(YandexTabletBannerProfile.replacement(signature: "h(IZ)V", registers: ".locals 10", code: body + [".catchall {:try_start .. :try_end} :catch"]))
    }

    func testAdStatsPreserveCleanup() throws {
        let cls = YandexTabletBannerProfile.owner
        let dispatch = "invoke-static {v2, v4, v0, v1, v3}, " + YandexTabletBannerProfile.eventDispatch
        let body = [
            "invoke-virtual {v0, v1}, Lron;->d(Ljava/util/concurrent/CancellationException;)V",
            "invoke-static {}, Ljava/lang/System;->currentTimeMillis()J",
            "move-result-wide v4",
            "invoke-virtual {v0, v2}, Lqx50;->k(Landroid/view/View;)I",
            "move-result v0", "const-string v3, \"duration\"",
            "const-string v4, \"visibility_percentage\"",
            "const-string v4, \"a_morda_exists_on_ntp\"", dispatch,
            "iput-object v1, p0, " + cls + "->o:Ljava/lang/Long;",
            "iput-object v1, p0, " + cls + "->p:Ljava/lang/Integer;",
            "return-void"
        ]
        let patched = try XCTUnwrap(YandexTabletBannerProfile.statsBody(owner: cls, signature: "a()V", registers: ".locals 6", code: body))
        var expected = body
        expected[8] = "    nop"
        XCTAssertEqual(patched, expected)
        XCTAssertNil(YandexTabletBannerProfile.statsBody(owner: cls, signature: "a()V", registers: ".locals 6", code: expected))
        var changed = body
        changed[7] = "const-string v4, \"other_event\""
        XCTAssertNil(YandexTabletBannerProfile.statsBody(owner: cls, signature: "a()V", registers: ".locals 6", code: changed))
    }

    func testLocationRuleIsSeparateFromConsent() throws {
        let rule = try XCTUnwrap(YandexSDKPrivacyProfile.rules.first { $0.signature == "setLocationTracking(Z)V" })
        XCTAssertEqual(rule.patch, .yandexAdsLocation)
        XCTAssertEqual(rule.owner, YandexSDKPrivacyProfile.adsOwner)
        XCTAssertFalse(ApplicationProfile.yandexBrowser.recommended.contains(rule.patch))
    }
}
