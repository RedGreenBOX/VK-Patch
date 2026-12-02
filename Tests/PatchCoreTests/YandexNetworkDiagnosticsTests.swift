import XCTest
@testable import PatchCore

final class YandexNetworkDiagnosticsTests: XCTestCase {
    private let fixture = """
    const/16 v0, 0x10
    invoke-virtual {v7, v0}, Landroid/net/NetworkCapabilities;->hasCapability(I)Z
    move-result v0
    const/16 v1, 0xc
    invoke-virtual {v7, v1}, Landroid/net/NetworkCapabilities;->hasCapability(I)Z
    move-result v1
    const/4 v2, 0x1
    invoke-virtual {v7, v2}, Landroid/net/NetworkCapabilities;->hasTransport(I)Z
    move-result v2
    const/4 v3, 0x4
    invoke-virtual {v7, v3}, Landroid/net/NetworkCapabilities;->hasTransport(I)Z
    move-result v3
    const/4 v4, 0x0
    invoke-virtual {v7, v4}, Landroid/net/NetworkCapabilities;->hasTransport(I)Z
    move-result v7
    const-string v4, " internet="
    const-string v5, " wifi="
    const-string v6, "validated="
    invoke-static {v6, v4, v5, v0, v1}, Lc1o;->x(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;ZZ)Ljava/lang/StringBuilder;
    move-result-object v0
    const-string v1, " vpn="
    const-string v4, " cellular="
    invoke-static {v0, v2, v1, v3, v4}, Lc57;->C(Ljava/lang/StringBuilder;ZLjava/lang/String;ZLjava/lang/String;)V
    invoke-virtual {v0, v7}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v7
    return-object v7
    """

    func testExactLogFormatter() {
        let p = YandexNetworkDiagnosticsProfile.self
        let body = fixture.components(separatedBy: "\n")
        let expected = ["    const-string v0, \"capabilities omitted\"", "    return-object v0"]
        XCTAssertEqual(p.transform(registers: ".registers 8", code: body), expected)
        XCTAssertEqual(p.transform(registers: ".locals 7", code: body.map { $0.replacingOccurrences(of: #"\bv7\b"#, with: "p0", options: .regularExpression) }), expected)
        XCTAssertEqual(p.transform(registers: ".locals 7", code: [".line 12"] + body.map { $0.replacingOccurrences(of: "const-string ", with: "const-string/jumbo ") }), expected)
        XCTAssertNil(p.transform(registers: ".locals 6", code: body))
        XCTAssertNil(p.transform(registers: ".locals 7", code: expected))
        XCTAssertNil(p.transform(registers: ".locals 7", code: body + ["nop"]))
        XCTAssertNil(p.transform(registers: ".locals 7", code: [":label"] + body))
        XCTAssertNil(p.transform(registers: ".locals 7", code: [".catchall {:a .. :b} :c"] + body))
        XCTAssertNil(p.transform(registers: ".locals 7", code: body.map { $0.replacingOccurrences(of: "v3, 0x4", with: "v3, 0x3") }))
        let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public static " + p.signature + "\n    .locals 7\n" + fixture + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexNetworkDiagnostics], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("capabilities omitted"))
        XCTAssertFalse(output.contains("->hasTransport("))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true).0, source)
        let profile = ApplicationProfile.yandexBrowser
        XCTAssertTrue(profile.patches.contains(.yandexNetworkDiagnostics))
        XCTAssertFalse(profile.recommended.contains(.yandexNetworkDiagnostics))
        XCTAssertFalse(profile.allCompatibleSelection.contains(.yandexNetworkDiagnostics))
        for other in ApplicationProfile.allCases where other != .yandexBrowser {
            XCTAssertFalse(other.patches.contains(.yandexNetworkDiagnostics))
        }
    }
}
