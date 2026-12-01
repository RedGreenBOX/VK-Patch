import XCTest
@testable import PatchCore

final class YandexVoiceAnalyticsTests: XCTestCase {
    private let fixture = """
    const-string v0, "is_ready"
    sget-object v1, Ljava/lang/Boolean;->TRUE:Ljava/lang/Boolean;
    invoke-static {v0, v1}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v0
    invoke-static {v0}, Lkotlin/collections/MapsKt;->mapOf(Lkotlin/Pair;)Ljava/util/Map;
    move-result-object v0
    const-string v1, "voice_interaction_service"
    invoke-static {v1, v0}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V
    return-void
    """

    func testReadinessEventsOnly() {
        let p = YandexVoiceAnalyticsProfile.self
        for (signature, flag) in [("a()V", "TRUE"), ("b()V", "FALSE")] {
            let code = fixture.replacingOccurrences(of: "->TRUE:", with: "->" + flag + ":").components(separatedBy: "\n")
            XCTAssertEqual(p.transform(signature: signature, registers: ".locals 2", code: code), ["    return-void"])
            XCTAssertEqual(p.transform(signature: signature, registers: ".registers 2", code: code), ["    return-void"])
            XCTAssertNil(p.transform(signature: signature, registers: ".locals 3", code: code))
            XCTAssertNil(p.transform(signature: signature, registers: ".locals 2", code: ["    return-void"]))
            XCTAssertNil(p.transform(signature: signature, registers: ".locals 2", code: code + [":unexpected"]))
            let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public static " + signature + "\n    .locals 2\n" + code.joined(separator: "\n") + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(source, selected: [.yandexMetrica], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertFalse(output.contains("->reportEvent("))
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAliceWakeup], file: "fixture", structuralOnly: true).0, source)
        }
        XCTAssertNil(p.transform(signature: "b()V", registers: ".locals 2", code: fixture.components(separatedBy: "\n")))
        XCTAssertNil(p.transform(signature: "a()V", registers: ".locals 2", code: fixture.replacingOccurrences(of: "voice_interaction_service", with: "other").components(separatedBy: "\n")))
    }
}
