import XCTest
@testable import PatchCore

final class YandexTouchPrivacyTests: XCTestCase {
    private let fixture = """
    if-nez p3, :copy
    const/4 p3, 0x0
    goto :context
    :copy
    new-instance v0, Ljava/util/HashMap;
    invoke-direct {v0, p3}, Ljava/util/HashMap;-><init>(Ljava/util/Map;)V
    move-object p3, v0
    :context
    iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    new-instance v0, Lcom/appsflyer/internal/AFi1zSDK;
    invoke-direct {v0}, Lcom/appsflyer/internal/AFi1zSDK;-><init>()V
    iput-object p2, v0, Lcom/appsflyer/internal/AFh1eSDK;->force:Ljava/lang/String;
    iput-object p4, v0, Lcom/appsflyer/internal/AFh1eSDK;->d:Lcom/appsflyer/share/attribution/AppsFlyerRequestListener;
    if-eqz p3, :store
    const-string p4, "af_touch_obj"
    invoke-interface {p3, p4}, Ljava/util/Map;->containsKey(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :store
    new-instance v1, Ljava/util/HashMap;
    invoke-direct {v1}, Ljava/util/HashMap;-><init>()V
    invoke-interface {p3, p4}, Ljava/util/Map;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v2
    check-cast v2, Landroid/view/MotionEvent;
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getX()F
    move-result v4
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getY()F
    move-result v4
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getPressure()F
    move-result v3
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getTouchMajor()F
    move-result v2
    const-string v2, "tch_data"
    invoke-static {v2, v1}, Ljava/util/Collections;->singletonMap(Ljava/lang/Object;Ljava/lang/Object;)Ljava/util/Map;
    move-result-object v1
    invoke-interface {p3, p4}, Ljava/util/Map;->remove(Ljava/lang/Object;)Ljava/lang/Object;
    invoke-virtual {v0, v1}, Lcom/appsflyer/internal/AFh1eSDK;->AFKeystoreWrapper(Ljava/util/Map;)Lcom/appsflyer/internal/AFh1eSDK;
    :store
    iput-object p3, v0, Lcom/appsflyer/internal/AFh1eSDK;->unregisterClient:Ljava/util/Map;
    invoke-interface {p0, v0}, Lcom/appsflyer/internal/AFg1wSDK;->d(Lcom/appsflyer/internal/AFh1eSDK;)V
    return-void
    """
    func testCopiesAndRemovesTouchKeysBeforeOriginalContainsKey() throws {
        let body = fixture.components(separatedBy: "\n")
        let updated = try XCTUnwrap(YandexTouchPrivacyProfile.transform(registers: ".locals 6", code: body))
        let remove = "    invoke-interface {p3, p4}, Ljava/util/Map;->remove(Ljava/lang/Object;)Ljava/lang/Object;"
        let anchor = try XCTUnwrap(body.firstIndex(of: "const-string p4, \"af_touch_obj\""))
        var expected = body
        expected.insert(contentsOf: ["    const-string p4, \"tch_data\"", remove], at: anchor)
        expected.insert(remove, at: anchor + 3)
        XCTAssertEqual(updated, expected)
        XCTAssertNil(YandexTouchPrivacyProfile.transform(registers: ".locals 6", code: updated))
        XCTAssertNil(YandexTouchPrivacyProfile.transform(registers: ".locals 5", code: body))
        let wrong = fixture.replacingOccurrences(of: "move-object p3, v0", with: "move-object v0, p3")
        XCTAssertNil(YandexTouchPrivacyProfile.transform(registers: ".locals 6", code: wrong.components(separatedBy: "\n")))
        let source = ".class public " + YandexTouchPrivacyProfile.owner + "\n.super Ljava/lang/Object;\n.method public " + YandexTouchPrivacyProfile.signature + "\n    .locals 6\n" + fixture + "\n.end method\n"
        let (patched, hits) = Engine.transformSmali(source, selected: [.yandexTouchPrivacy], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(patched.contains("const-string p4, \"tch_data\""))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAppsFlyerEvents], file: "fixture", structuralOnly: true).0, source)
    }
}
