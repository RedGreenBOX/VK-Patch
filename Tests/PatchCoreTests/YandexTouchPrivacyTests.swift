import XCTest
@testable import PatchCore

final class YandexTouchPrivacyTests: XCTestCase {
    private let fixture = """
    if-nez p3, :L0004
    const/4 p3, 0x0
    goto :L000a
    :L0004
    new-instance v0, Ljava/util/HashMap;
    invoke-direct {v0, p3}, Ljava/util/HashMap;-><init>(Ljava/util/Map;)V
    move-object p3, v0
    :L000a
    iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    if-eqz p1, :L0016
    iget-object v0, v0, Lcom/appsflyer/internal/AFd1ySDK;->AFKeystoreWrapper:Lcom/appsflyer/internal/AFc1aSDK;
    invoke-virtual {p1}, Landroid/content/Context;->getApplicationContext()Landroid/content/Context;
    move-result-object v1
    iput-object v1, v0, Lcom/appsflyer/internal/AFc1aSDK;->d:Landroid/content/Context;
    :L0016
    new-instance v0, Lcom/appsflyer/internal/AFi1zSDK;
    invoke-direct {v0}, Lcom/appsflyer/internal/AFi1zSDK;-><init>()V
    iput-object p2, v0, Lcom/appsflyer/internal/AFh1eSDK;->force:Ljava/lang/String;
    iput-object p4, v0, Lcom/appsflyer/internal/AFh1eSDK;->d:Lcom/appsflyer/share/attribution/AppsFlyerRequestListener;
    if-eqz p3, :L0094
    const-string p4, "af_touch_obj"
    invoke-interface {p3, p4}, Ljava/util/Map;->containsKey(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :L0094
    new-instance v1, Ljava/util/HashMap;
    invoke-direct {v1}, Ljava/util/HashMap;-><init>()V
    invoke-interface {p3, p4}, Ljava/util/Map;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v2
    instance-of v3, v2, Landroid/view/MotionEvent;
    if-eqz v3, :L007a
    check-cast v2, Landroid/view/MotionEvent;
    new-instance v3, Ljava/util/HashMap;
    invoke-direct {v3}, Ljava/util/HashMap;-><init>()V
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getX()F
    move-result v4
    invoke-static {v4}, Ljava/lang/Float;->valueOf(F)Ljava/lang/Float;
    move-result-object v4
    const-string v5, "x"
    invoke-virtual {v3, v5, v4}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getY()F
    move-result v4
    invoke-static {v4}, Ljava/lang/Float;->valueOf(F)Ljava/lang/Float;
    move-result-object v4
    const-string v5, "y"
    invoke-virtual {v3, v5, v4}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    const-string v4, "loc"
    invoke-virtual {v1, v4, v3}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getPressure()F
    move-result v3
    invoke-static {v3}, Ljava/lang/Float;->valueOf(F)Ljava/lang/Float;
    move-result-object v3
    const-string v4, "pf"
    invoke-virtual {v1, v4, v3}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    invoke-virtual {v2}, Landroid/view/MotionEvent;->getTouchMajor()F
    move-result v2
    const/high16 v3, 0x40000000
    div-float/2addr v2, v3
    invoke-static {v2}, Ljava/lang/Float;->valueOf(F)Ljava/lang/Float;
    move-result-object v2
    const-string v3, "rad"
    invoke-virtual {v1, v3, v2}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    goto :L0088
    :L007a
    const-string v2, "error"
    const-string v3, "Parsing failed due to invalid input in 'af_touch_obj'."
    invoke-virtual {v1, v2, v3}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    sget-object v2, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
    sget-object v4, Lcom/appsflyer/sdk_base/logger/LogTag;->PREDICT:Lcom/appsflyer/sdk_base/logger/LogTag;
    invoke-virtual {v2, v4, v3}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->w(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V
    :L0088
    const-string v2, "tch_data"
    invoke-static {v2, v1}, Ljava/util/Collections;->singletonMap(Ljava/lang/Object;Ljava/lang/Object;)Ljava/util/Map;
    move-result-object v1
    invoke-interface {p3, p4}, Ljava/util/Map;->remove(Ljava/lang/Object;)Ljava/lang/Object;
    invoke-virtual {v0, v1}, Lcom/appsflyer/internal/AFh1eSDK;->AFKeystoreWrapper(Ljava/util/Map;)Lcom/appsflyer/internal/AFh1eSDK;
    :L0094
    iput-object p3, v0, Lcom/appsflyer/internal/AFh1eSDK;->unregisterClient:Ljava/util/Map;
    iget-object p3, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {p3}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;
    move-result-object p3
    new-instance p4, Lorg/json/JSONObject;
    iget-object v1, v0, Lcom/appsflyer/internal/AFh1eSDK;->unregisterClient:Ljava/util/Map;
    if-nez v1, :L00a7
    new-instance v1, Ljava/util/HashMap;
    invoke-direct {v1}, Ljava/util/HashMap;-><init>()V
    :L00a7
    invoke-direct {p4, v1}, Lorg/json/JSONObject;-><init>(Ljava/util/Map;)V
    invoke-virtual {p4}, Lorg/json/JSONObject;->toString()Ljava/lang/String;
    move-result-object p4
    filled-new-array {p2, p4}, [Ljava/lang/String;
    move-result-object p4
    const-string v1, "logEvent"
    invoke-interface {p3, v1, p4}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V
    if-nez p2, :L00d3
    sget-object p2, Lcom/appsflyer/internal/AFh1mSDK;->AFKeystoreWrapper:Lcom/appsflyer/internal/AFh1mSDK;
    iget-object p3, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    if-eqz p1, :L00c7
    iget-object p3, p3, Lcom/appsflyer/internal/AFd1ySDK;->AFKeystoreWrapper:Lcom/appsflyer/internal/AFc1aSDK;
    invoke-virtual {p1}, Landroid/content/Context;->getApplicationContext()Landroid/content/Context;
    move-result-object p1
    iput-object p1, p3, Lcom/appsflyer/internal/AFc1aSDK;->d:Landroid/content/Context;
    :L00c7
    iget-object p1, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {p1}, Lcom/appsflyer/internal/AFd1xSDK;->e()Lcom/appsflyer/internal/AFh1lSDK;
    move-result-object p1
    invoke-virtual {p1, p2}, Lcom/appsflyer/internal/AFh1lSDK;->unregisterClient(Lcom/appsflyer/internal/AFh1mSDK;)V
    invoke-virtual {p1}, Lcom/appsflyer/internal/AFh1lSDK;->AFLogger()V
    :L00d3
    iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->i()Lcom/appsflyer/internal/AFg1wSDK;
    move-result-object p0
    invoke-interface {p0, v0}, Lcom/appsflyer/internal/AFg1wSDK;->d(Lcom/appsflyer/internal/AFh1eSDK;)V
    return-void
    """
    func testCopiesAndRemovesTouchKeysBeforeOriginalContainsKey() throws {
        let body = fixture.components(separatedBy: "\n")
        XCTAssertTrue(YandexCollectionStructure.matches(body, method: .touch))
        let physical = fixture.replacingOccurrences(of: #"\bp3\b"#, with: "v9", options: .regularExpression)
            .replacingOccurrences(of: #"\bp4\b"#, with: "v10", options: .regularExpression)
        XCTAssertNotNil(YandexTouchPrivacyProfile.transform(registers: ".registers 11", code: physical.components(separatedBy: "\n")))
        let annotated = fixture.replacingOccurrences(of: "const/high16 v3, 0x40000000", with: "const/high16 v3, 0x40000000 # 2.0f")
        XCTAssertNotNil(YandexTouchPrivacyProfile.transform(registers: ".locals 6", code: annotated.components(separatedBy: "\n")))
        for (from, to) in [
            ("if-eqz v3, :L007a", "if-eqz v3, :L0094"),
            ("const/high16 v3, 0x40000000", "const/high16 v3, 0x40400000"),
            ("iget-object v0, p0,", "iget-object v0, p1,")
        ] {
            let altered = fixture.replacingOccurrences(of: from, with: to)
            XCTAssertNil(YandexTouchPrivacyProfile.transform(registers: ".locals 6", code: altered.components(separatedBy: "\n")), from)
        }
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
