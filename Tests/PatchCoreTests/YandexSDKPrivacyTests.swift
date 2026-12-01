import XCTest
@testable import PatchCore

final class YandexSDKPrivacyTests: XCTestCase {
    private let consent = """
    invoke-static {}, Lf0x;->d()Lscd0;
    move-result-object v0
    sget-object v1, Lscd0;->i:Ljava/lang/Object;
    monitor-enter v1
    :L0007
    invoke-static {v2}, Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;
    move-result-object v2
    iput-object v2, v0, Lscd0;->a:Ljava/lang/Boolean;
    :L000d
    monitor-exit v1
    return-void
    :L000f
    move-exception v2
    monitor-exit v1
    throw v2
    .catchall {:L0007 .. :L000d} :L000f
    """
    private let location = """
    sget-object v0, Lscd0;->j:Lscd0;
    if-nez v0, :L001a
    sget-object v0, Lscd0;->i:Ljava/lang/Object;
    monitor-enter v0
    :L0007
    sget-object v1, Lscd0;->j:Lscd0;
    if-nez v1, :L0015
    new-instance v1, Lscd0;
    invoke-direct {v1}, Lscd0;-><init>()V
    sput-object v1, Lscd0;->j:Lscd0;
    :L0012
    goto :L0015
    :L0013
    move-exception v2
    goto :L0018
    :L0015
    monitor-exit v0
    move-object v0, v1
    goto :L001a
    :L0018
    monitor-exit v0
    throw v2
    :L001a
    sget-object v1, Lscd0;->i:Ljava/lang/Object;
    monitor-enter v1
    :L001d
    iput-boolean v2, v0, Lscd0;->c:Z
    :L001f
    monitor-exit v1
    return-void
    :L0021
    move-exception v2
    monitor-exit v1
    throw v2
    .catchall {:L0007 .. :L0012} :L0013
    .catchall {:L001d .. :L001f} :L0021
    """

    func testAdsSwitchesPreserveMonitorsAndExceptionRegions() throws {
        let p = YandexSDKPrivacyProfile.self
        for (signature, fixture, method) in [
            ("setUserConsent(Z)V", consent, YandexCollectionStructure.Method.adsConsent),
            ("setLocationTracking(Z)V", location, YandexCollectionStructure.Method.adsLocation)
        ] {
            let body = fixture.components(separatedBy: "\n")
            XCTAssertTrue(YandexCollectionStructure.matches(body, method: method))
            let expected = ["    const/4 p0, 0x0"] + body
            XCTAssertEqual(p.transform(owner: p.adsOwner, signature: signature, isStatic: true, registers: ".registers 3", code: body), expected)
            let aliases = fixture.replacingOccurrences(of: #"\bv2\b"#, with: "p0", options: .regularExpression)
                .components(separatedBy: "\n")
            XCTAssertEqual(p.transform(owner: p.adsOwner, signature: signature, isStatic: true, registers: ".locals 2", code: aliases),
                           ["    const/4 p0, 0x0"] + aliases)
            XCTAssertNil(p.transform(owner: p.adsOwner, signature: signature, isStatic: true, registers: ".locals 2", code: expected))
            let withoutCatch = body.filter { !$0.hasPrefix(".catchall") }
            XCTAssertNil(p.transform(owner: p.adsOwner, signature: signature, isStatic: true, registers: ".locals 2", code: withoutCatch))
            let wrong = fixture.replacingOccurrences(of: "monitor-exit v1", with: "monitor-exit v0")
            XCTAssertNil(p.transform(owner: p.adsOwner, signature: signature, isStatic: true, registers: ".locals 2", code: wrong.components(separatedBy: "\n")))
        }
    }

    func testAdsConstructorPreservesDefaults() throws {
        let cls = YandexSDKPrivacyProfile.adsConfig
        let body = [
            "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
            "const/4 v0, 0x1", "iput-boolean v0, p0, " + cls + "->f:Z",
            "iput-boolean v0, p0, " + cls + "->g:Z", "return-void"
        ]
        let output = try XCTUnwrap(YandexSDKPrivacyProfile.transform(owner: cls, signature: "<init>()V", isStatic: false, registers: ".locals 1", code: body))
        XCTAssertEqual(Array(output.prefix(4)), Array(body.prefix(4)))
        XCTAssertEqual(output[4], "    sget-object v0, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;")
        XCTAssertEqual(output[5], "    iput-object v0, p0, " + cls + "->a:Ljava/lang/Boolean;")
        XCTAssertEqual(output.last, "return-void")
        XCTAssertNil(YandexSDKPrivacyProfile.transform(owner: cls, signature: "<init>()V", isStatic: false, registers: ".locals 1", code: output))
        XCTAssertNil(YandexSDKPrivacyProfile.transform(owner: cls, signature: "<init>()V", isStatic: false, registers: ".locals 2", code: body))
    }

    private let anonymize = """
    iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;
    move-result-object v0
    invoke-static {p1}, Ljava/lang/String;->valueOf(Z)Ljava/lang/String;
    move-result-object v1
    filled-new-array {v1}, [Ljava/lang/String;
    move-result-object v1
    const-string v2, "anonymizeUser"
    invoke-interface {v0, v2, v1}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V
    iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
    move-result-object p0
    iput-boolean p1, p0, Lcom/appsflyer/internal/AFc1gSDK;->values:Z
    return-void
    """
    private let androidID = """
    iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;
    move-result-object v0
    invoke-static {p1}, Ljava/lang/String;->valueOf(Z)Ljava/lang/String;
    move-result-object v1
    filled-new-array {v1}, [Ljava/lang/String;
    move-result-object v1
    const-string v2, "setCollectAndroidID"
    invoke-interface {v0, v2, v1}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V
    iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
    move-result-object p0
    iput-boolean p1, p0, Lcom/appsflyer/internal/AFc1gSDK;->afInfoLog:Z
    return-void
    """
    private let network = """
    sget-object v0, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
    sget-object v1, Lcom/appsflyer/sdk_base/logger/LogTag;->SDK_SETTERS:Lcom/appsflyer/sdk_base/logger/LogTag;
    const-string v2, "setDisableNetworkData: "
    invoke-static {p1}, Ljava/lang/String;->valueOf(Z)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2, v3}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v2
    invoke-virtual {v0, v1, v2}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->d(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V
    iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
    move-result-object p0
    iput-boolean p1, p0, Lcom/appsflyer/internal/AFc1gSDK;->afWarnLog:Z
    return-void
    """
    private let advertising = """
    sget-object v0, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
    sget-object v1, Lcom/appsflyer/sdk_base/logger/LogTag;->SDK_SETTERS:Lcom/appsflyer/sdk_base/logger/LogTag;
    const-string v2, "setDisableAdvertisingIdentifiers: "
    invoke-static {p1}, Ljava/lang/String;->valueOf(Z)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2, v3}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v2
    invoke-virtual {v0, v1, v2}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->d(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V
    xor-int/lit8 v0, p1, 0x1
    invoke-static {v0}, Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;
    move-result-object v0
    sput-object v0, Lcom/appsflyer/internal/AFb1jSDK;->AFKeystoreWrapper:Ljava/lang/Boolean;
    iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
    move-result-object v1
    iput-boolean p1, v1, Lcom/appsflyer/internal/AFc1gSDK;->setUserEmail:Z
    if-eqz p1, :collect
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
    move-result-object p0
    const/4 p1, 0x0
    iput-object p1, p0, Lcom/appsflyer/internal/AFc1gSDK;->updateServerUninstallToken:Lcom/appsflyer/internal/AFh1hSDK;
    return-void
    :collect
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->afErrorLog()Lcom/appsflyer/internal/AFe1uSDK;
    move-result-object p1
    new-instance v0, Lcom/appsflyer/internal/AFe1dSDK;
    iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-direct {v0, p0}, Lcom/appsflyer/internal/AFe1dSDK;-><init>(Lcom/appsflyer/internal/AFd1xSDK;)V
    invoke-virtual {p1, v0}, Lcom/appsflyer/internal/AFe1uSDK;->registerClient(Lcom/appsflyer/internal/AFe1sSDK;)V
    return-void
    """

    func testAllAppsFlyerSettersPreserveOriginalLogic() {
        let p = YandexSDKPrivacyProfile.self
        for (name, fixture, locals, value) in [
            ("anonymizeUser", anonymize, 3, 1),
            ("setCollectAndroidID", androidID, 3, 0),
            ("setDisableNetworkData", network, 4, 1),
            ("setDisableAdvertisingIdentifiers", advertising, 4, 1)
        ] {
            let signature = name + "(Z)V"
            let body = fixture.components(separatedBy: "\n")
            let expected = ["    const/4 p1, 0x\(value)"] + body
            let reg = ".locals \(locals)"
            XCTAssertEqual(p.transform(owner: p.appsOwner, signature: signature, isStatic: false, registers: reg, code: body), expected, name)
            XCTAssertNil(p.transform(owner: p.appsOwner, signature: signature, isStatic: false, registers: reg, code: expected))
            XCTAssertNil(p.transform(owner: p.appsOwner, signature: signature, isStatic: false, registers: reg, code: body + ["nop"]))
            let physical = fixture.replacingOccurrences(of: #"\bp0\b"#, with: "v\(locals)", options: .regularExpression)
                .replacingOccurrences(of: #"\bp1\b"#, with: "v\(locals + 1)", options: .regularExpression)
                .components(separatedBy: "\n")
            XCTAssertEqual(p.transform(owner: p.appsOwner, signature: signature, isStatic: false, registers: ".registers \(locals + 2)", code: physical),
                           ["    const/4 p1, 0x\(value)"] + physical)
            let source = ".class public " + p.appsOwner + "\n.super Ljava/lang/Object;\n.method public " + signature + "\n    " + reg + "\n" + fixture + "\n.end method\n"
            let (patched, hits) = Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertTrue(patched.contains(expected[0]))
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAdsConsent], file: "fixture", structuralOnly: true).0, source)
        }
        let wrongBranch = advertising.replacingOccurrences(of: "if-eqz p1, :collect", with: "if-nez p1, :collect")
        XCTAssertNil(p.transform(owner: p.appsOwner, signature: "setDisableAdvertisingIdentifiers(Z)V", isStatic: false,
                                 registers: ".locals 4", code: wrongBranch.components(separatedBy: "\n")))
    }
}
