import XCTest
@testable import PatchCore

final class YandexDeviceCollectionTests: XCTestCase {
    // Original classes3.dex method; physical registers and symbolic labels.
    private let identifiers = """
    iget-object v0, v7, Lcom/appsflyer/internal/AFg1kSDK;->afInfoLog:Lcom/appsflyer/internal/AFc1gSDK;
    iget-boolean v1, v0, Lcom/appsflyer/internal/AFc1gSDK;->values:Z
    if-eqz v1, :L000e
    const-string v7, "deviceTrackingDisabled"
    const-string v9, "true"
    invoke-interface {v8, v7, v9}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
    :L000e
    iget-object v0, v0, Lcom/appsflyer/internal/AFc1gSDK;->afErrorLog:Ljava/lang/String;
    if-eqz v0, :L002f
    sget v1, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    add-int/lit8 v1, v1, 0x27
    rem-int/lit16 v1, v1, 0x80
    sput v1, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    invoke-interface {v0}, Ljava/lang/CharSequence;->length()I
    move-result v1
    if-nez v1, :L0021
    goto :L002f
    :L0021
    sget v1, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    add-int/lit8 v1, v1, 0x33
    rem-int/lit16 v1, v1, 0x80
    sput v1, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    const-string v1, "imei"
    invoke-interface {v8, v1, v0}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    goto :L0037
    :L002f
    sget v0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    add-int/lit8 v0, v0, 0x61
    rem-int/lit16 v0, v0, 0x80
    sput v0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    :L0037
    invoke-direct {v7, v9}, Lcom/appsflyer/internal/AFg1kSDK;->AFLogger(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v9
    if-eqz v9, :L004a
    iget-object v0, v7, Lcom/appsflyer/internal/AFg1kSDK;->force:Lcom/appsflyer/internal/AFc1oSDK;
    const-string v1, "androidIdCached"
    invoke-interface {v0, v1, v9}, Lcom/appsflyer/internal/AFc1oSDK;->d(Ljava/lang/String;Ljava/lang/String;)V
    const-string v0, "android_id"
    invoke-interface {v8, v0, v9}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    goto :L0056
    :L004a
    sget-object v1, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
    sget-object v2, Lcom/appsflyer/sdk_base/logger/LogTag;->ADVERTISING_ID:Lcom/appsflyer/sdk_base/logger/LogTag;
    const/4 v5, 0x4
    const/4 v6, 0x0
    const-string v3, "Android ID collection skipped: not available or not permitted"
    const/4 v4, 0x0
    invoke-static/range {v1 .. v6}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->i$default(Lcom/appsflyer/sdk_base/logger/AFLoggerBase;Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;ZILjava/lang/Object;)V
    :L0056
    iget-object v7, v7, Lcom/appsflyer/internal/AFg1kSDK;->d:Landroid/content/Context;
    invoke-static {v7}, Lcom/appsflyer/internal/AFb1jSDK;->registerClient(Landroid/content/Context;)Lcom/appsflyer/internal/AFb1mSDK;
    move-result-object v7
    if-eqz v7, :L007f
    new-instance v9, Ljava/util/LinkedHashMap;
    invoke-direct {v9}, Ljava/util/LinkedHashMap;-><init>()V
    const-string v0, "isManual"
    iget-object v1, v7, Lcom/appsflyer/internal/AFb1mSDK;->unregisterClient:Ljava/lang/Boolean;
    invoke-interface {v9, v0, v1}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    const-string v0, "val"
    iget-object v1, v7, Lcom/appsflyer/internal/AFb1mSDK;->d:Ljava/lang/String;
    invoke-interface {v9, v0, v1}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    iget-object v7, v7, Lcom/appsflyer/internal/AFb1mSDK;->AFKeystoreWrapper:Ljava/lang/Boolean;
    if-eqz v7, :L007a
    const-string v0, "isLat"
    invoke-interface {v9, v0, v7}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    :L007a
    const-string v7, "oaid"
    invoke-interface {v8, v7, v9}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    :L007f
    return-void
    """
    private let device = """
    sget v0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    add-int/lit8 v1, v0, 0x3b
    rem-int/lit16 v1, v1, 0x80
    sput v1, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    iget-object v1, v5, Lcom/appsflyer/internal/AFh1eSDK;->AFKeystoreWrapper:Ljava/util/Map;
    iget-object v2, v5, Lcom/appsflyer/internal/AFh1eSDK;->force:Ljava/lang/String;
    if-nez v2, :L0014
    iget-object v5, v5, Lcom/appsflyer/internal/AFh1eSDK;->v:Ljava/lang/String;
    if-nez v5, :L0014
    const/4 v5, 0x1
    goto :L001b
    :L0014
    add-int/lit8 v0, v0, 0x17
    rem-int/lit16 v0, v0, 0x80
    sput v0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    const/4 v5, 0x0
    :L001b
    invoke-static {v5}, Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;
    move-result-object v5
    filled-new-array {v4, v1, v5}, [Ljava/lang/Object;
    move-result-object v5
    invoke-static {v4}, Ljava/lang/System;->identityHashCode(Ljava/lang/Object;)I
    move-result v0
    const v2, 0x72cd27c3
    const v3, -0x72cd27c1
    invoke-static {v5, v2, v3, v0}, Lcom/appsflyer/internal/AFg1kSDK;->AFLogger([Ljava/lang/Object;III)Ljava/lang/Object;
    invoke-static {v1}, Lcom/appsflyer/internal/AFg1kSDK;->afWarnLog(Ljava/util/Map;)V
    invoke-static {v1}, Lcom/appsflyer/internal/AFg1kSDK;->enableTCFDataCollection(Ljava/util/Map;)V
    invoke-virtual {v4, v1}, Lcom/appsflyer/internal/AFg1kSDK;->unregisterClient(Ljava/util/Map;)V
    iget-object v5, v4, Lcom/appsflyer/internal/AFg1kSDK;->afInfoLog:Lcom/appsflyer/internal/AFc1gSDK;
    iget-object v5, v5, Lcom/appsflyer/internal/AFc1gSDK;->afDebugLog:Ljava/lang/String;
    invoke-direct {v4, v1, v5}, Lcom/appsflyer/internal/AFg1kSDK;->registerClient(Ljava/util/Map;Ljava/lang/String;)V
    invoke-direct {v4, v1}, Lcom/appsflyer/internal/AFg1kSDK;->getSdkVersion(Ljava/util/Map;)V
    iget-object v5, v4, Lcom/appsflyer/internal/AFg1kSDK;->d:Landroid/content/Context;
    invoke-virtual {v5}, Landroid/content/Context;->getResources()Landroid/content/res/Resources;
    move-result-object v5
    invoke-virtual {v5}, Landroid/content/res/Resources;->getConfiguration()Landroid/content/res/Configuration;
    move-result-object v5
    iget v5, v5, Landroid/content/res/Configuration;->mcc:I
    invoke-static {v5}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v5
    const-string v0, "mcc"
    invoke-static {v0, v5}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v5
    iget-object v0, v4, Lcom/appsflyer/internal/AFg1kSDK;->d:Landroid/content/Context;
    invoke-virtual {v0}, Landroid/content/Context;->getResources()Landroid/content/res/Resources;
    move-result-object v0
    invoke-virtual {v0}, Landroid/content/res/Resources;->getConfiguration()Landroid/content/res/Configuration;
    move-result-object v0
    iget v0, v0, Landroid/content/res/Configuration;->mnc:I
    invoke-static {v0}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v0
    const-string v2, "mnc"
    invoke-static {v2, v0}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v0
    filled-new-array {v5, v0}, [Lkotlin/Pair;
    move-result-object v5
    invoke-static {v5}, Lkotlin/collections/a;->d([Lkotlin/Pair;)Ljava/util/Map;
    move-result-object v5
    const-string v0, "cell"
    invoke-interface {v1, v0, v5}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    filled-new-array {v4}, [Ljava/lang/Object;
    move-result-object v5
    invoke-static {v4}, Ljava/lang/System;->identityHashCode(Ljava/lang/Object;)I
    move-result v4
    const v0, 0x438d61b0
    const v2, -0x438d61af
    invoke-static {v5, v0, v2, v4}, Lcom/appsflyer/internal/AFg1kSDK;->AFLogger([Ljava/lang/Object;III)Ljava/lang/Object;
    move-result-object v4
    check-cast v4, Ljava/lang/String;
    const-string v5, "sig"
    invoke-interface {v1, v5, v4}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    invoke-static {}, Lcom/appsflyer/internal/AFg1kSDK;->d()J
    move-result-wide v4
    invoke-static {v4, v5}, Ljava/lang/Long;->valueOf(J)Ljava/lang/Long;
    move-result-object v4
    const-string v5, "last_boot_time"
    invoke-interface {v1, v5, v4}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    const-string v4, "disk"
    invoke-static {}, Lcom/appsflyer/internal/AFg1kSDK;->w()Ljava/lang/String;
    move-result-object v5
    invoke-interface {v1, v4, v5}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
    """

    func testIdentifiersUseExistingOptOut() throws {
        let p = YandexDeviceCollectionProfile.self
        let code = identifiers.components(separatedBy: "\n")
        var expected = code
        expected[2] = "    nop"
        XCTAssertEqual(p.transform(signature: p.identifiers, registers: ".locals 7", code: code), expected)
        XCTAssertNil(p.transform(signature: p.identifiers, registers: ".locals 8", code: code))
        XCTAssertNil(p.transform(signature: p.identifiers, registers: ".locals 7", code: expected))
        var changed = code
        changed[2] = "if-eqz v1, :L007f"
        XCTAssertNil(p.transform(signature: p.identifiers, registers: ".locals 7", code: changed))
    }

    func testDeviceDataRemovedSignaturePreserved() throws {
        let p = YandexDeviceCollectionProfile.self
        let code = device.components(separatedBy: "\n")
        let patched = try XCTUnwrap(p.transform(signature: p.device, registers: ".registers 6", code: code))
        XCTAssertEqual(patched.filter { $0 == "    nop" }.count, 38)
        XCTAssertFalse(patched.contains(where: { $0.contains("->mcc:I") || $0.contains("->mnc:I") || $0.contains("\"last_boot_time\"") || $0.contains("\"disk\"") }))
        XCTAssertTrue(patched.contains("const-string v5, \"sig\""))
        XCTAssertTrue(patched.contains("invoke-static {v5, v0, v2, v4}, Lcom/appsflyer/internal/AFg1kSDK;->AFLogger([Ljava/lang/Object;III)Ljava/lang/Object;"))
        XCTAssertNil(p.transform(signature: p.device, registers: ".locals 4", code: patched))
        let changed = device.replacingOccurrences(of: "\"disk\"", with: "\"other\"")
        XCTAssertNil(p.transform(signature: p.device, registers: ".locals 4", code: changed.components(separatedBy: "\n")))
        let labelled = device.replacingOccurrences(of: "const-string v0, \"mcc\"", with: ":unexpected\nconst-string v0, \"mcc\"")
        XCTAssertNil(p.transform(signature: p.device, registers: ".locals 4", code: labelled.components(separatedBy: "\n")))
        let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public " + p.device + "\n    .locals 4\n" + device + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("\"sig\""))
        XCTAssertFalse(output.contains("\"last_boot_time\""))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexTouchPrivacy], file: "fixture", structuralOnly: true).0, source)
    }
}
