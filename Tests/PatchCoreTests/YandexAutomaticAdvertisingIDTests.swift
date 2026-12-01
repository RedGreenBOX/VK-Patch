import XCTest
@testable import PatchCore

final class YandexAutomaticAdvertisingIDTests: XCTestCase {
    // Original classes3.dex Amazon collector, register operands and references
    // retained; labels use readable symbolic names.
    private let amazon = """
    sget-object v0, Lcom/appsflyer/internal/AFb1jSDK;->AFKeystoreWrapper:Ljava/lang/Boolean;
    const/4 v1, 0x0
    if-eqz v0, :check
    invoke-virtual {v0}, Ljava/lang/Boolean;->booleanValue()Z
    move-result v0
    if-eqz v0, :disabled
    goto :check
    :disabled
    return-object v1
    :check
    if-nez p0, :collect
    return-object v1
    :collect
    invoke-static {}, Lcom/appsflyer/internal/AFa1tSDK;->d()Lcom/appsflyer/internal/AFa1tSDK;
    move-result-object v0
    iget-object v0, v0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->v()Lcom/appsflyer/AppsFlyerProperties;
    move-result-object v0
    const-string v2, "amazon_aid"
    invoke-virtual {v0, v2}, Lcom/appsflyer/AppsFlyerProperties;->getString(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    if-nez v0, :end
    const-string v0, "Amazon"
    sget-object v2, Landroid/os/Build;->MANUFACTURER:Ljava/lang/String;
    invoke-virtual {v0, v2}, Ljava/lang/Object;->equals(Ljava/lang/Object;)Z
    move-result v0
    if-eqz v0, :end
    const-string v0, "limit_ad_tracking"
    const/4 v2, 0x2
    invoke-static {p0, v0, v2}, Landroid/provider/Settings$Secure;->getInt(Landroid/content/ContentResolver;Ljava/lang/String;I)I
    move-result v0
    const-string v3, "advertising_id"
    if-nez v0, :limited
    invoke-static {p0, v3}, Landroid/provider/Settings$Secure;->getString(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;
    move-result-object p0
    new-instance v0, Lcom/appsflyer/internal/AFb1mSDK;
    sget-object v1, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;
    invoke-direct {v0, p0, v1}, Lcom/appsflyer/internal/AFb1mSDK;-><init>(Ljava/lang/String;Ljava/lang/Boolean;)V
    return-object v0
    :limited
    if-ne v0, v2, :try_start
    return-object v1
    :try_start
    invoke-static {p0, v3}, Landroid/provider/Settings$Secure;->getString(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;
    move-result-object p0
    :try_end
    .catchall {:try_start .. :try_end} :catch_error
    goto :build
    :catch_error
    move-exception p0
    sget-object v0, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
    sget-object v1, Lcom/appsflyer/sdk_base/logger/LogTag;->ADVERTISING_ID:Lcom/appsflyer/sdk_base/logger/LogTag;
    const-string v2, "Failed to fetch Amazon Advertising ID: ad tracking may be limited"
    invoke-virtual {v0, v1, v2, p0}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->e(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;Ljava/lang/Throwable;)V
    const-string p0, ""
    :build
    new-instance v0, Lcom/appsflyer/internal/AFb1mSDK;
    sget-object v1, Ljava/lang/Boolean;->TRUE:Ljava/lang/Boolean;
    invoke-direct {v0, p0, v1}, Lcom/appsflyer/internal/AFb1mSDK;-><init>(Ljava/lang/String;Ljava/lang/Boolean;)V
    return-object v0
    :end
    return-object v1
    """

    func testAmazonUsesUnavailableContract() throws {
        let p = YandexAutomaticAdvertisingIDProfile.self
        let code = amazon.components(separatedBy: "\n")
        let expected = ["    const/4 v0, 0x0", "    return-object v0"]
        XCTAssertEqual(p.transform(signature: p.amazon, registers: ".locals 4", code: code), expected)
        XCTAssertEqual(p.transform(signature: p.amazon, registers: ".registers 5", code: code), expected)
        XCTAssertNil(p.transform(signature: p.amazon, registers: ".locals 5", code: code))
        XCTAssertNil(p.transform(signature: p.amazon, registers: ".locals 4", code: expected))
        XCTAssertNil(p.transform(signature: p.amazon, registers: ".locals 4", code: amazon.replacingOccurrences(of: "\"amazon_aid\"", with: "\"other\"").components(separatedBy: "\n")))
        let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public static " + p.amazon + "\n    .locals 4\n" + amazon + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("Settings$Secure"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexExplicitIdentifiers], file: "fixture", structuralOnly: true).0, source)
        XCTAssertEqual(p.rules.count, 2)
    }

    // Full original OAID body, decoded from classes3.dex; exception regions
    // are retained, including the two different catch-all destinations.
    private let oaid = """
    invoke-static {}, Lcom/appsflyer/internal/AFa1tSDK;->d()Lcom/appsflyer/internal/AFa1tSDK;
    move-result-object v0
    iget-object v0, v0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
    move-result-object v0
    sget-object v1, Lcom/appsflyer/internal/AFb1jSDK;->registerClient:Ljava/lang/String;
    const/4 v2, 0x0
    const/4 v3, 0x1
    if-eqz v1, :L0012
    move v4, v3
    goto :L0013
    :L0012
    move v4, v2
    :L0013
    const/4 v5, 0x0
    if-eqz v4, :L0018
    :L0016
    move-object v6, v5
    goto :L005a
    :L0018
    sget-object v1, Lcom/appsflyer/internal/AFb1jSDK;->AFKeystoreWrapper:Ljava/lang/Boolean;
    if-eqz v1, :L0026
    invoke-virtual {v1}, Ljava/lang/Boolean;->booleanValue()Z
    move-result v1
    if-eqz v1, :L0023
    goto :L0026
    :L0023
    move-object v6, v5
    move-object v1, v6
    goto :L005a
    :L0026
    new-instance v1, Lcom/appsflyer/oaid/OaidClient;
    invoke-direct {v1, v6}, Lcom/appsflyer/oaid/OaidClient;-><init>(Landroid/content/Context;)V
    iget-object v6, v0, Lcom/appsflyer/internal/AFc1gSDK;->getInstance:Lcom/appsflyer/AFLogger$LogLevel;
    invoke-virtual {v6}, Lcom/appsflyer/AFLogger$LogLevel;->getLevel()I
    move-result v6
    sget-object v0, Lcom/appsflyer/AFLogger$LogLevel;->NONE:Lcom/appsflyer/AFLogger$LogLevel;
    invoke-virtual {v0}, Lcom/appsflyer/AFLogger$LogLevel;->getLevel()I
    move-result v0
    if-le v6, v0, :L003a
    move v2, v3
    :L003a
    invoke-virtual {v1, v2}, Lcom/appsflyer/oaid/OaidClient;->setLogging(Z)V
    invoke-virtual {v1}, Lcom/appsflyer/oaid/OaidClient;->fetch()Lcom/appsflyer/oaid/OaidClient$Info;
    move-result-object v6
    if-eqz v6, :L0023
    invoke-virtual {v6}, Lcom/appsflyer/oaid/OaidClient$Info;->getId()Ljava/lang/String;
    move-result-object v0
    :L0047
    invoke-virtual {v6}, Lcom/appsflyer/oaid/OaidClient$Info;->getLat()Ljava/lang/Boolean;
    move-result-object v6
    :L004b
    move-object v1, v0
    goto :L005a
    :L004d
    move-object v1, v0
    goto :L0050
    :L004f
    move-object v1, v5
    :L0050
    sget-object v6, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
    sget-object v0, Lcom/appsflyer/sdk_base/logger/LogTag;->ADVERTISING_ID:Lcom/appsflyer/sdk_base/logger/LogTag;
    const-string v2, "OAID library not available in application"
    invoke-virtual {v6, v0, v2}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->d(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V
    goto :L0016
    :L005a
    if-eqz v1, :L0068
    new-instance v0, Lcom/appsflyer/internal/AFb1mSDK;
    invoke-direct {v0, v1, v6}, Lcom/appsflyer/internal/AFb1mSDK;-><init>(Ljava/lang/String;Ljava/lang/Boolean;)V
    invoke-static {v4}, Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;
    move-result-object v6
    iput-object v6, v0, Lcom/appsflyer/internal/AFb1mSDK;->unregisterClient:Ljava/lang/Boolean;
    return-object v0
    :L0068
    return-object v5
    .catchall {:L0026 .. :L0047} :L004f
    .catchall {:L0047 .. :L004b} :L004d
    """

    func testOAIDAndControlFlow() {
        let p = YandexAutomaticAdvertisingIDProfile.self
        let expected = ["    const/4 v0, 0x0", "    return-object v0"]
        let code = oaid.components(separatedBy: "\n")
        XCTAssertEqual(p.transform(signature: p.oaid, registers: ".registers 7", code: code), expected)
        let aliases = oaid.replacingOccurrences(of: #"\bv6\b"#, with: "p0", options: .regularExpression)
        XCTAssertEqual(p.transform(signature: p.oaid, registers: ".locals 6", code: aliases.components(separatedBy: "\n")), expected)
        XCTAssertNil(p.transform(signature: p.oaid, registers: ".locals 5", code: code))
        XCTAssertNil(p.transform(signature: p.oaid, registers: ".locals 6", code: expected))
        for (from, to) in [
            ("if-eqz v1, :L0012", "if-eqz v1, :L0068"),
            ("const/4 v3, 0x1", "const/4 v3, 0x2"),
            ("return-object v5", "return-object v0"),
            ("move-result-object v0", "move-result-object p1"),
            (".catchall {:L0047 .. :L004b} :L004d", ".catchall {:L0047 .. :L004b} :L004f")
        ] {
            let altered = oaid.replacingOccurrences(of: from, with: to)
            XCTAssertNil(p.transform(signature: p.oaid, registers: ".locals 6", code: altered.components(separatedBy: "\n")), from)
        }
        XCTAssertNil(p.transform(signature: p.oaid, registers: ".locals 6", code: code + [":L0012"]))
        let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public static " + p.oaid + "\n    .locals 6\n" + aliases + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("OaidClient"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexExplicitIdentifiers], file: "fixture", structuralOnly: true).0, source)
    }

    func testAmazonRejectsAlteredOperandsAndExceptionRegion() {
        let p = YandexAutomaticAdvertisingIDProfile.self
        for (from, to) in [
            ("if-eqz v0, :check", "if-eqz v0, :end"),
            ("const/4 v2, 0x2", "const/4 v2, 0x1"),
            ("return-object v1", "return-object v0"),
            (".catchall {:try_start .. :try_end} :catch_error", ".catchall {:try_start .. :try_end} :build")
        ] {
            let altered = amazon.replacingOccurrences(of: from, with: to)
            XCTAssertNil(p.transform(signature: p.amazon, registers: ".locals 4", code: altered.components(separatedBy: "\n")), from)
        }
    }
}
