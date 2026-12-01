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

    func testSDKSetterKeepsOriginalLogicAndRequiresMarkers() throws {
        let cls = YandexSDKPrivacyProfile.appsOwner
        let body = [
            "const-string v0, \"setDisableNetworkData: \"",
            "invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;",
            "move-result-object v1",
            "iput-boolean p1, v1, Lcom/appsflyer/internal/AFc1gSDK;->afWarnLog:Z",
            "return-void"
        ]
        let output = try XCTUnwrap(YandexSDKPrivacyProfile.transform(owner: cls, signature: "setDisableNetworkData(Z)V", isStatic: false, registers: ".locals 4", code: body))
        XCTAssertEqual(output, ["    const/4 p1, 0x1"] + body)
        XCTAssertNil(YandexSDKPrivacyProfile.transform(owner: cls, signature: "setDisableNetworkData(Z)V", isStatic: false, registers: ".locals 4", code: output))
        var wrong = body
        wrong[3] = wrong[3].replacingOccurrences(of: "afWarnLog", with: "other")
        XCTAssertNil(YandexSDKPrivacyProfile.transform(owner: cls, signature: "setDisableNetworkData(Z)V", isStatic: false, registers: ".locals 4", code: wrong))
        XCTAssertNil(YandexSDKPrivacyProfile.transform(owner: cls, signature: "setDisableNetworkData(Z)V", isStatic: false, registers: ".locals 4", code: [":try_start_0"] + body))
        let source = ".class public " + cls + "\n.super Ljava/lang/Object;\n.method public setDisableNetworkData(Z)V\n    .locals 4\n" + body.joined(separator: "\n") + "\n.end method\n"
        let (patched, hits) = Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(patched.contains("const/4 p1, 0x1"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAdsConsent], file: "fixture", structuralOnly: true).0, source)
    }
}
