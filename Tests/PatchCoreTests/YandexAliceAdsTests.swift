import XCTest
@testable import PatchCore

final class YandexAliceAdsTests: XCTestCase {
    // Complete original controllers, including the null and existing-ad paths.
    private let pinned = """
    iget-object v0, p0, Lmyv;->h:Lu9o;
    iget-object v1, p0, Lmyv;->i:Lcmr;
    iget-boolean v2, p0, Lmyv;->l:Z
    if-eqz v2, :L000d
    iget-boolean v2, p0, Lmyv;->m:Z
    if-nez v2, :L000d
    goto :L0044
    :L000d
    iget-boolean v2, p0, Lmyv;->m:Z
    if-eqz v2, :L0025
    invoke-interface {v0}, Lu9o;->getValue()Ljava/lang/Object;
    move-result-object p1
    check-cast p1, Lz30;
    iget-object p1, p1, Lz30;->c:Landroid/view/View;
    const/4 v0, 0x0
    invoke-virtual {p1, v0}, Landroid/view/View;->setVisibility(I)V
    sget-object p1, Ljava/lang/Boolean;->TRUE:Ljava/lang/Boolean;
    invoke-virtual {v1, p1}, Lcxo;->n(Ljava/lang/Object;)V
    iput-boolean v0, p0, Lmyv;->m:Z
    return-void
    :L0025
    invoke-static {p1}, Lkotlin/text/StringsKt;->X(Ljava/lang/CharSequence;)Z
    move-result v2
    const/4 v3, 0x1
    if-eqz v2, :L0045
    iget-boolean p1, p0, Lmyv;->l:Z
    if-eqz p1, :L0044
    invoke-interface {v0}, Lu9o;->getValue()Ljava/lang/Object;
    move-result-object p1
    check-cast p1, Lz30;
    iget-object p1, p1, Lz30;->c:Landroid/view/View;
    const/16 v0, 0x8
    invoke-virtual {p1, v0}, Landroid/view/View;->setVisibility(I)V
    sget-object p1, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;
    invoke-virtual {v1, p1}, Lcxo;->n(Ljava/lang/Object;)V
    iput-boolean v3, p0, Lmyv;->m:Z
    :L0044
    return-void
    :L0045
    iput-boolean v3, p0, Lmyv;->l:Z
    new-instance v1, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;
    iget-object v2, p0, Lmyv;->a:Landroid/view/ViewGroup;
    invoke-virtual {v2}, Landroid/view/View;->getContext()Landroid/content/Context;
    move-result-object v2
    invoke-direct {v1, v2}, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;-><init>(Landroid/content/Context;)V
    iget-object v2, p0, Lmyv;->d:Li30;
    invoke-virtual {v2, p1}, Li30;->a(Ljava/lang/String;)Lcom/yandex/mobile/ads/common/AdRequest;
    move-result-object p1
    new-instance v2, Llyv;
    invoke-direct {v2}, Ljava/lang/Object;-><init>()V
    invoke-static {p0}, Loag0;->l(Ljava/lang/Object;)Lez70;
    move-result-object v3
    iput-object v3, v2, Llyv;->a:Lez70;
    invoke-static {}, Lapr;->a()V
    invoke-virtual {v1, p1, v2}, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;->loadAd(Lcom/yandex/mobile/ads/common/AdRequest;Lcom/yandex/mobile/ads/nativeads/NativeAdLoadListener;)V
    iput-object v1, p0, Lmyv;->k:Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;
    invoke-interface {v0}, Lu9o;->getValue()Ljava/lang/Object;
    move-result-object p0
    check-cast p0, Lz30;
    invoke-virtual {p0}, Lz30;->k()V
    return-void
    """
    private let dialog = """
    iget-object v0, p0, Lz7d;->y:Lz30;
    iget-object p1, p1, Lx7d;->c:Ltg7;
    iget-object p1, p1, Ltg7;->h:Ljava/lang/String;
    if-eqz p1, :L003c
    invoke-static {p1}, Lkotlin/text/StringsKt;->X(Ljava/lang/CharSequence;)Z
    move-result v1
    if-eqz v1, :L000f
    goto :L003c
    :L000f
    iget-object v1, v0, Lz30;->r:Lcom/yandex/mobile/ads/nativeads/NativeAd;
    if-eqz v1, :L0014
    return-void
    :L0014
    new-instance v1, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;
    iget-object v2, p0, Lz7d;->u:Landroid/view/View;
    invoke-virtual {v2}, Landroid/view/View;->getContext()Landroid/content/Context;
    move-result-object v2
    invoke-direct {v1, v2}, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;-><init>(Landroid/content/Context;)V
    iget-object v2, p0, Lz7d;->x:Li30;
    invoke-virtual {v2, p1}, Li30;->a(Ljava/lang/String;)Lcom/yandex/mobile/ads/common/AdRequest;
    move-result-object p1
    new-instance v2, Ly7d;
    invoke-direct {v2}, Ljava/lang/Object;-><init>()V
    invoke-static {p0}, Loag0;->l(Ljava/lang/Object;)Lez70;
    move-result-object v3
    iput-object v3, v2, Ly7d;->a:Lez70;
    invoke-static {}, Lapr;->a()V
    invoke-virtual {v1, p1, v2}, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;->loadAd(Lcom/yandex/mobile/ads/common/AdRequest;Lcom/yandex/mobile/ads/nativeads/NativeAdLoadListener;)V
    iput-object v1, p0, Lz7d;->z:Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;
    invoke-virtual {v0}, Lz30;->k()V
    return-void
    :L003c
    invoke-virtual {v0}, Lz30;->k()V
    return-void
    """

    func testBothControllersUseExistingNoAdPath() throws {
        let p = YandexAliceAdsProfile.self
        for (owner, signature, fixture, branch, method) in [
            (p.pinned, "a(Ljava/lang/String;)V", pinned, "if-eqz v2, :L0045", YandexCollectionStructure.Method.pinned),
            (p.dialog, "E(Lx7d;)V", dialog, "if-eqz v1, :L000f", YandexCollectionStructure.Method.dialog)
        ] {
            let body = fixture.components(separatedBy: "\n")
            XCTAssertTrue(YandexCollectionStructure.matches(body, method: method))
            let index = try XCTUnwrap(body.firstIndex(of: branch))
            var expected = body
            expected[index] = "    nop"
            XCTAssertEqual(p.transform(owner: owner, signature: signature, registers: ".locals 4", code: body), expected)
            XCTAssertNil(p.transform(owner: owner, signature: signature, registers: ".locals 4", code: expected))
            XCTAssertNil(p.transform(owner: owner, signature: signature, registers: ".locals 5", code: body))
            var changed = body
            changed[index] = "if-eqz v0, :L0044"
            XCTAssertNil(p.transform(owner: owner, signature: signature, registers: ".locals 4", code: changed))
            let physical = fixture.replacingOccurrences(of: #"\bp0\b"#, with: "v4", options: .regularExpression)
                .replacingOccurrences(of: #"\bp1\b"#, with: "v5", options: .regularExpression)
            XCTAssertNotNil(p.transform(owner: owner, signature: signature, registers: ".registers 6", code: physical.components(separatedBy: "\n")))
            let source = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public " + signature + "\n    .locals 4\n" + fixture + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(source, selected: [.yandexAliceAds], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertTrue(output.contains("    nop"))
            XCTAssertTrue(output.contains(p.load))
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexTabletBanner], file: "fixture", structuralOnly: true).0, source)
        }
    }
}
