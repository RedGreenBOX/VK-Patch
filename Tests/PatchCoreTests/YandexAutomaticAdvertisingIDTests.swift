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
    .catch Ljava/lang/Throwable; {:try_start .. :try_end} :catch_error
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
}
