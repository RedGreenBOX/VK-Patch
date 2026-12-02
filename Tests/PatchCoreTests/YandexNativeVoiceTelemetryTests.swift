import XCTest
@testable import PatchCore

final class YandexNativeVoiceTelemetryTests: XCTestCase {
    private let bridge = [
        "iget-object v0, v0, Lcom/yandex/io/JniTelemetry;->delegate:Lcom/yandex/io/Telemetry;",
        "invoke-interface {v0, v1, v2}, Lcom/yandex/io/Telemetry;->sendEvent(Ljava/lang/String;Ljava/lang/String;)V",
        "return-void"
    ]
    private let sender = [
        "invoke-static {v1, v2}, Lc57;->u(Ljava/lang/String;Ljava/lang/String;)Ljava/util/HashMap;",
        "move-result-object v0",
        "const-string v1, \"main\"",
        "invoke-static {v1}, Ls8z;->b(Ljava/lang/String;)Loa;",
        "move-result-object v1",
        "const-string v2, \"alice telemetry\"",
        "invoke-virtual {v1, v2, v0}, Loa;->m(Ljava/lang/String;Ljava/util/Map;)V",
        "return-void"
    ]

    func testExactBodiesAndIsolation() {
        let p = YandexNativeVoiceTelemetryProfile.self
        for (owner, signature, code) in [(p.bridge, p.bridgeSignature, bridge), (p.sender, p.senderSignature, sender)] {
            func transform(_ body: [String], _ registers: String = ".registers 3") -> [String]? {
                p.transform(owner: owner, signature: signature, registers: registers, code: body)
            }
            XCTAssertEqual(transform(code), ["    return-void"])
            XCTAssertEqual(transform(code.map { $0.replacingOccurrences(of: #"\bv([0-2])\b"#, with: "p$1", options: .regularExpression) }, ".locals 0"), ["    return-void"])
            XCTAssertEqual(transform(code.map { $0.replacingOccurrences(of: "const-string ", with: "const-string/jumbo ") }), ["    return-void"])
            XCTAssertEqual(transform([".line 10"] + code), ["    return-void"])
            XCTAssertNil(transform(code, ".registers 4"))
            XCTAssertNil(transform(code + ["nop"]))
            XCTAssertNil(transform([":unexpected"] + code))
            XCTAssertNil(transform([".catchall {:a .. :b} :c"] + code))
            XCTAssertNil(transform(["return-void"]))
            XCTAssertNil(p.transform(owner: "Lother;", signature: signature, registers: ".locals 0", code: code))
            XCTAssertNil(p.transform(owner: owner, signature: "other()V", registers: ".locals 0", code: code))
            let fixture = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public " + signature + "\n    .locals 0\n" + code.joined(separator: "\n") + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(fixture, selected: [.yandexNativeVoiceTelemetry], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertFalse(output.contains("invoke-"))
            XCTAssertEqual(Engine.transformSmali(fixture, selected: [.yandexAliceWakeup], file: "fixture", structuralOnly: true).0, fixture)
        }
        XCTAssertNil(p.transform(owner: p.sender, signature: p.senderSignature, registers: ".locals 0", code: sender.map { $0.replacingOccurrences(of: "alice telemetry", with: "other") }))
        XCTAssertFalse(ApplicationProfile.yandexBrowser.recommended.contains(.yandexNativeVoiceTelemetry))
        for other in ApplicationProfile.allCases where other != .yandexBrowser {
            XCTAssertFalse(other.patches.contains(.yandexNativeVoiceTelemetry))
        }
    }
}
