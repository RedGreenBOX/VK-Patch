import XCTest
@testable import PatchCore

final class YandexAliceAdsTests: XCTestCase {
    func testDialogUsesExistingNoAdPath() throws {
        let p = YandexAliceAdsProfile.self
        let body = [
            "iget-object v0, p0, Lz7d;->y:Lz30;",
            "invoke-static {p1}, " + p.blank, "move-result v1",
            "if-eqz v1, :cond_load", "goto :goto_empty",
            ":cond_load", "iget-object v1, v0, Lz30;->r:Lcom/yandex/mobile/ads/nativeads/NativeAd;",
            "new-instance v1, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;",
            "invoke-virtual {v2}, Landroid/view/View;->getContext()Landroid/content/Context;",
            "invoke-direct {v1, v2}, " + p.loaderInit,
            "invoke-virtual {v2, p1}, " + p.request,
            "invoke-direct {v2}, Ljava/lang/Object;-><init>()V",
            "invoke-static {p0}, Loag0;->l(Ljava/lang/Object;)Lez70;",
            "invoke-static {}, Lapr;->a()V",
            "invoke-virtual {v1, p1, v2}, " + p.load,
            "invoke-virtual {v0}, " + p.reset, "return-void",
            ":goto_empty", "invoke-virtual {v0}, " + p.reset, "return-void"
        ]
        let patched = try XCTUnwrap(p.transform(owner: p.dialog, signature: "E(Lx7d;)V", registers: ".locals 4", code: body))
        var expected = body
        expected[3] = "    nop"
        XCTAssertEqual(patched, expected)
        XCTAssertNil(p.transform(owner: p.dialog, signature: "E(Lx7d;)V", registers: ".locals 4", code: expected))
        var changed = body
        changed[4] = "goto :cond_load"
        XCTAssertNil(p.transform(owner: p.dialog, signature: "E(Lx7d;)V", registers: ".locals 4", code: changed))
        XCTAssertNil(p.transform(owner: p.dialog, signature: "E(Lx7d;)V", registers: ".locals 5", code: body))
        let fixture = ".class public " + p.dialog + "\n.super Ljava/lang/Object;\n.method public E(Lx7d;)V\n    .locals 4\n" + body.joined(separator: "\n") + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(fixture, selected: [.yandexAliceAds], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("    nop"))
        XCTAssertTrue(output.contains(p.load))
        XCTAssertEqual(Engine.transformSmali(fixture, selected: [.yandexTabletBanner], file: "fixture", structuralOnly: true).0, fixture)
    }
}
