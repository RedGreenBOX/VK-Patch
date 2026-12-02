import XCTest
@testable import PatchCore

final class YandexSDKCollectionTests: XCTestCase {
    // Exact early return from original 361-code-unit GAID method.
    private let gaidPrefix = """
    move-object/from16 v0, p0
    iget-object v1, v0, Lcom/appsflyer/internal/AFe1dSDK;->w:Lcom/appsflyer/internal/AFc1gSDK;
    iget-boolean v1, v1, Lcom/appsflyer/internal/AFc1gSDK;->setUserEmail:Z
    if-eqz v1, :collect
    sget-object v2, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
    sget-object v3, Lcom/appsflyer/sdk_base/logger/LogTag;->ADVERTISING_ID:Lcom/appsflyer/sdk_base/logger/LogTag;
    const/4 v6, 0x4
    const/4 v7, 0x0
    const-string v4, "QUEUE: Advertising ID collection is disabled. Skipping fetching... "
    const/4 v5, 0x0
    invoke-static/range {v2 .. v7}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->v$default(Lcom/appsflyer/sdk_base/logger/AFLoggerBase;Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;ZILjava/lang/Object;)V
    sget-object v0, Lcom/appsflyer/internal/AFe1zSDK;->AFLogger:Lcom/appsflyer/internal/AFe1zSDK;
    return-object v0
    :collect
    invoke-static {}, Ljava/lang/System;->currentTimeMillis()J
    """

    func testGAIDSkipBranchContract() {
        let lines = gaidPrefix.components(separatedBy: "\n")
        XCTAssertEqual(YandexSDKCollectionProfile.gaidSkipIndex(lines), 3)
        var wrong = lines
        wrong[3] = "if-nez v1, :collect"
        XCTAssertNil(YandexSDKCollectionProfile.gaidSkipIndex(wrong))
        wrong = lines
        wrong[11] = wrong[11].replacingOccurrences(of: "->AFLogger:", with: "->AFKeystoreWrapper:")
        XCTAssertNil(YandexSDKCollectionProfile.gaidSkipIndex(wrong))
        // Prefix alone is never sufficient for an actual transformation.
        XCTAssertNil(YandexSDKCollectionProfile.transform(owner: YandexSDKCollectionProfile.gaidOwner,
            signature: YandexSDKCollectionProfile.gaidSignature, registers: ".locals 23", code: lines))
    }

    // Original network collector, verified against classes3.dex (54 instructions,
    // FNV-1a 0x447b0d24e276f431). The early branches go to the last return,
    // not to the arithmetic tail at :done.
    private let network = """
    iget-object v0, p0, Lcom/appsflyer/internal/AFg1kSDK;->w:Lcom/appsflyer/internal/AFi1oSDK;
    iget-object v0, v0, Lcom/appsflyer/internal/AFi1oSDK;->AFLogger:Lcom/appsflyer/internal/AFi1nSDK;
    const/4 v1, 0x0
    if-eqz v0, :null
    sget v2, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    add-int/lit8 v2, v2, 0x31
    rem-int/lit16 v2, v2, 0x80
    sput v2, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    invoke-virtual {v0}, Lcom/appsflyer/internal/AFi1nSDK;->d()Lcom/appsflyer/internal/AFi1mSDK;
    move-result-object v0
    goto :data
    :null
    move-object v0, v1
    :data
    if-eqz v0, :return
    const-string v2, "network"
    iget-object v3, v0, Lcom/appsflyer/internal/AFi1mSDK;->unregisterClient:Ljava/lang/String;
    invoke-interface {p1, v2, v3}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    iget-boolean v2, v0, Lcom/appsflyer/internal/AFi1mSDK;->AFLogger:Z
    invoke-static {v2}, Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;
    move-result-object v2
    const-string v3, "ivc"
    invoke-interface {p1, v3, v2}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    iget-object p0, p0, Lcom/appsflyer/internal/AFg1kSDK;->afInfoLog:Lcom/appsflyer/internal/AFc1gSDK;
    iget-boolean p0, p0, Lcom/appsflyer/internal/AFc1gSDK;->afWarnLog:Z
    if-nez p0, :return
    sget p0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    add-int/lit8 p0, p0, 0xd
    rem-int/lit16 p0, p0, 0x80
    sput p0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    iget-object v2, v0, Lcom/appsflyer/internal/AFi1mSDK;->registerClient:Ljava/lang/String;
    if-eqz v2, :carrier
    add-int/lit8 p0, p0, 0x1b
    rem-int/lit16 v3, p0, 0x80
    sput v3, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    rem-int/lit8 p0, p0, 0x2
    const-string v3, "operator"
    if-eqz p0, :other
    invoke-interface {p1, v3, v2}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    goto :carrier
    :other
    invoke-interface {p1, v3, v2}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    throw v1
    :carrier
    iget-object p0, v0, Lcom/appsflyer/internal/AFi1mSDK;->AFKeystoreWrapper:Ljava/lang/String;
    if-eqz p0, :done
    sget v0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    add-int/lit8 v0, v0, 0x19
    rem-int/lit16 v0, v0, 0x80
    sput v0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    const-string v0, "carrier"
    invoke-interface {p1, v0, p0}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
    :done
    sget p0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    add-int/lit8 p0, p0, 0x9
    rem-int/lit16 p0, p0, 0x80
    sput p0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    :return
    return-void
    """

    func testNetworkCollectorOnly() {
        let p = YandexSDKCollectionProfile.self
        let code = network.components(separatedBy: "\n")
        XCTAssertEqual(p.transform(owner: p.networkOwner, signature: p.networkSignature, registers: ".locals 4", code: code), ["    return-void"])
        XCTAssertNil(p.transform(owner: p.networkOwner, signature: p.networkSignature, registers: ".locals 5", code: code))
        XCTAssertTrue(YandexCollectionStructure.matches(code, method: .network))
        let physical = network.replacingOccurrences(of: #"\bp0\b"#, with: "v4", options: .regularExpression)
            .replacingOccurrences(of: #"\bp1\b"#, with: "v5", options: .regularExpression)
        XCTAssertEqual(p.transform(owner: p.networkOwner, signature: p.networkSignature, registers: ".registers 6", code: physical.components(separatedBy: "\n")), ["    return-void"])
        for (from, to) in [
            ("if-eqz v0, :null", "if-eqz v0, :done"),
            ("if-eqz v0, :return", "if-eqz v0, :done"),
            ("if-nez p0, :return", "if-nez p0, :done"),
            ("const/4 v1, 0x0", "const/4 v1, 0x1"),
            ("iget-object v0, p0,", "iget-object v0, p1,"),
            ("const-string v2, \"network\"", "const-string p2, \"network\"")
        ] {
            let wrong = network.replacingOccurrences(of: from, with: to)
            XCTAssertNil(p.transform(owner: p.networkOwner, signature: p.networkSignature, registers: ".locals 4", code: wrong.components(separatedBy: "\n")), from)
        }
        let changed = network.replacingOccurrences(of: "\"ivc\"", with: "\"other\"")
        XCTAssertNil(p.transform(owner: p.networkOwner, signature: p.networkSignature, registers: ".locals 4", code: changed.components(separatedBy: "\n")))
        let source = ".class public " + p.networkOwner + "\n.super Ljava/lang/Object;\n.method public " + p.networkSignature + "\n    .locals 4\n" + network + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("Ljava/util/Map;->put"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexExplicitIdentifiers], file: "fixture", structuralOnly: true).0, source)
    }
}
