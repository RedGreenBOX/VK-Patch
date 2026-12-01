import XCTest
@testable import PatchCore

final class YandexExplicitIdentifiersTests: XCTestCase {
    // Actual classes3.dex setAndroidIdData instruction order.
    private let fixture = """
    iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;
    move-result-object v0
    const-string v1, "setAndroidIdData"
    filled-new-array {p1}, [Ljava/lang/String;
    move-result-object v2
    invoke-interface {v0, v1, v2}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V
    iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
    move-result-object p0
    iput-object p1, p0, Lcom/appsflyer/internal/AFc1gSDK;->afDebugLog:Ljava/lang/String;
    return-void
    """

    func testAndroidIDClearedWithoutLogging() throws {
        let profile = YandexExplicitIdentifiersProfile.self
        let sig = "setAndroidIdData(Ljava/lang/String;)V"
        let body = fixture.components(separatedBy: "\n")
        let patched = try XCTUnwrap(profile.transform(signature: sig, registers: ".locals 3", code: body))
        XCTAssertEqual(patched, [
            "    iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;",
            "    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;",
            "    move-result-object v0", "    const/4 v1, 0x0",
            "    iput-object v1, v0, Lcom/appsflyer/internal/AFc1gSDK;->afDebugLog:Ljava/lang/String;",
            "    return-void"
        ])
        XCTAssertEqual(profile.transform(signature: sig, registers: ".registers 5", code: body), patched)
        XCTAssertNil(profile.transform(signature: sig, registers: ".locals 3", code: patched))
        XCTAssertNil(profile.transform(signature: sig, registers: ".locals 4", code: body))
        XCTAssertNil(profile.transform(signature: sig, registers: ".locals 3", code: body + [".catchall {:try_start .. :try_end} :catch"]))
        let changed = fixture.replacingOccurrences(of: "afDebugLog:", with: "afErrorLog:")
        XCTAssertNil(profile.transform(signature: sig, registers: ".locals 3", code: changed.components(separatedBy: "\n")))
        let source = ".class public " + profile.owner + "\n.super Ljava/lang/Object;\n.method public final " + sig + "\n    .locals 3\n" + fixture + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexExplicitIdentifiers], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("AFLoggerLogLevel"))
        XCTAssertTrue(output.contains("const/4 v1, 0x0"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexTouchPrivacy], file: "fixture", structuralOnly: true).0, source)
    }

    func testIMEIAndOAIDHaveSeparateFields() throws {
        let p = YandexExplicitIdentifiersProfile.self
        let imei = fixture.replacingOccurrences(of: "\"setAndroidIdData\"", with: "\"setImeiData\"").replacingOccurrences(of: "afDebugLog:", with: "afErrorLog:")
        let out = try XCTUnwrap(p.transform(signature: "setImeiData(Ljava/lang/String;)V", registers: ".locals 3", code: imei.components(separatedBy: "\n")))
        XCTAssertTrue(out.contains("    iput-object v1, v0, Lcom/appsflyer/internal/AFc1gSDK;->afErrorLog:Ljava/lang/String;"))
        let prefix = fixture.components(separatedBy: "\n").prefix(7).map { $0.replacingOccurrences(of: "\"setAndroidIdData\"", with: "\"setOaidData\"") }
        let oaid = prefix + ["sput-object p1, " + p.staticField, "return-void"]
        XCTAssertEqual(p.transform(signature: "setOaidData(Ljava/lang/String;)V", registers: ".locals 2", code: oaid),
                       ["    const/4 v0, 0x0", "    sput-object v0, " + p.staticField, "    return-void"])
        XCTAssertEqual(p.rules.count, 5)
    }
}
