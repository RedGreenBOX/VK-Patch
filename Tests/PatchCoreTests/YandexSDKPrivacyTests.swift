import XCTest
@testable import PatchCore

final class YandexSDKPrivacyTests: XCTestCase {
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
