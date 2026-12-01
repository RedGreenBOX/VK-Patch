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

    func testCompleteEmailBodyAndNullBranch() throws {
        let p = YandexExplicitIdentifiersProfile.self
        let sig = "setUserEmail(Ljava/lang/String;)V"
        let body = """
        if-nez p1, :body
        sget-object p0, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
        sget-object p1, Lcom/appsflyer/sdk_base/logger/LogTag;->GENERAL:Lcom/appsflyer/sdk_base/logger/LogTag;
        const-string v0, "setUserEmail called with null email"
        invoke-virtual {p0, p1, v0}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->d(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V
        return-void
        :body
        iget-object v0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
        invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;
        move-result-object v0
        const/4 v1, 0x0
        new-array v1, v1, [Ljava/lang/String;
        const-string v2, "setUserEmail"
        invoke-interface {v0, v2, v1}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V
        sget-object v0, Lcom/appsflyer/AFLogger;->INSTANCE:Lcom/appsflyer/AFLogger;
        sget-object v1, Lcom/appsflyer/sdk_base/logger/LogTag;->GENERAL:Lcom/appsflyer/sdk_base/logger/LogTag;
        invoke-virtual {v0, v1, v2}, Lcom/appsflyer/sdk_base/logger/AFLoggerBase;->i(Lcom/appsflyer/sdk_base/logger/LogTag;Ljava/lang/String;)V
        iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
        invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()Lcom/appsflyer/internal/AFc1gSDK;
        move-result-object p0
        invoke-static {p1}, Lcom/appsflyer/internal/AFk1wSDK;->AFKeystoreWrapper(Ljava/lang/String;)Ljava/lang/String;
        move-result-object v0
        invoke-static {v0}, Lcom/appsflyer/internal/AFj1cSDK;->unregisterClient(Ljava/lang/String;)Ljava/lang/String;
        move-result-object v0
        iput-object v0, p0, Lcom/appsflyer/internal/AFc1gSDK;->unregisterClient:Ljava/lang/String;
        invoke-static {p1}, Lcom/appsflyer/internal/AFk1wSDK;->AFKeystoreWrapper(Ljava/lang/String;)Ljava/lang/String;
        move-result-object p1
        invoke-static {p1}, Lcom/appsflyer/internal/AFk1wSDK;->registerClient(Ljava/lang/String;)Ljava/lang/String;
        move-result-object p1
        invoke-static {p1}, Lcom/appsflyer/internal/AFj1cSDK;->unregisterClient(Ljava/lang/String;)Ljava/lang/String;
        move-result-object p1
        iput-object p1, p0, Lcom/appsflyer/internal/AFc1gSDK;->registerClient:Ljava/lang/String;
        return-void
        """
        let code = body.components(separatedBy: "\n")
        let patched = try XCTUnwrap(p.transform(signature: sig, registers: ".locals 3", code: code))
        XCTAssertEqual(patched.filter { $0.contains("iput-object v1, v0,") }.count, 2)
        XCTAssertNil(p.transform(signature: sig, registers: ".locals 3", code: patched))
        let wrongBranch = body.replacingOccurrences(of: "if-nez p1, :body", with: "if-nez p1, :other")
        XCTAssertNil(p.transform(signature: sig, registers: ".locals 3", code: wrongBranch.components(separatedBy: "\n")))
        let wrongSize = body.replacingOccurrences(of: "const/4 v1, 0x0", with: "const/4 v1, 0x1")
        XCTAssertNil(p.transform(signature: sig, registers: ".locals 3", code: wrongSize.components(separatedBy: "\n")))
    }

    func testPhysicalRegistersAndIncorrectDataFlow() {
        let p = YandexExplicitIdentifiersProfile.self
        let sig = "setAndroidIdData(Ljava/lang/String;)V"
        let physical = fixture.replacingOccurrences(of: #"\bp0\b"#, with: "v3", options: .regularExpression)
            .replacingOccurrences(of: #"\bp1\b"#, with: "v4", options: .regularExpression)
            .components(separatedBy: "\n")
        XCTAssertNotNil(p.transform(signature: sig, registers: ".registers 5", code: physical))
        var wrong = physical
        wrong[10] = wrong[10].replacingOccurrences(of: "v4, v3", with: "v0, v3")
        XCTAssertNil(p.transform(signature: sig, registers: ".registers 5", code: wrong))
        wrong = physical
        wrong[0] = wrong[0].replacingOccurrences(of: "v0, v3", with: "v0, v5")
        XCTAssertNil(p.transform(signature: sig, registers: ".registers 5", code: wrong))
        XCTAssertEqual(p.registerVector("const-string p1, \"v0, p0\"", locals: 3), "4")
        XCTAssertEqual(p.registerVector("iget-object v0, p0, Ltest/v2;->v1:Ljava/lang/String;", locals: 3), "0,3")
    }

    func testIMEIAndOAIDHaveSeparateFields() throws {
        let p = YandexExplicitIdentifiersProfile.self
        let imei = fixture.replacingOccurrences(of: "\"setAndroidIdData\"", with: "\"setImeiData\"").replacingOccurrences(of: "afDebugLog:", with: "afErrorLog:")
        let out = try XCTUnwrap(p.transform(signature: "setImeiData(Ljava/lang/String;)V", registers: ".locals 3", code: imei.components(separatedBy: "\n")))
        XCTAssertTrue(out.contains("    iput-object v1, v0, Lcom/appsflyer/internal/AFc1gSDK;->afErrorLog:Ljava/lang/String;"))
        let oaid = [
            "iget-object p0, p0, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;",
            "invoke-interface {p0}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;",
            "move-result-object p0", "const-string v0, \"setOaidData\"",
            "filled-new-array {p1}, [Ljava/lang/String;", "move-result-object v1",
            "invoke-interface {p0, v0, v1}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V",
            "sput-object p1, " + p.staticField, "return-void"
        ]
        XCTAssertEqual(p.transform(signature: "setOaidData(Ljava/lang/String;)V", registers: ".locals 2", code: oaid),
                       ["    const/4 v0, 0x0", "    sput-object v0, " + p.staticField, "    return-void"])
        var wrong = oaid
        wrong[7] = "sput-object v0, " + p.staticField
        XCTAssertNil(p.transform(signature: "setOaidData(Ljava/lang/String;)V", registers: ".locals 2", code: wrong))
        XCTAssertEqual(p.rules.count, 5)
    }
}
