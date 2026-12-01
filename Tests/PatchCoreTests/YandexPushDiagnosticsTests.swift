import XCTest
@testable import PatchCore

final class YandexPushDiagnosticsTests: XCTestCase {
    private let fixture = """
    new-instance v0, Lu1;
    const/16 v5, 0xa
    const/4 v4, 0x0
    move-object v2, p0
    move-object v3, p1
    move-object v1, p2
    invoke-direct/range {v0 .. v5}, Lu1;-><init>(Ljava/lang/Object;Ljava/lang/Object;Ljava/io/Serializable;Lj6a;B)V
    const/4 p0, 0x3
    iget-object p1, v2, Lcom/vk/push/core/data/repository/CrashSenderImpl;->c:Lrea;
    invoke-static {p1, v4, v4, v0, p0}, Lo6a;->o0(Lrea;Lkotlin/coroutines/CoroutineContext;Luea;Lkotlin/jvm/functions/Function2;I)Ly540;
    return-void
    """

    func testExactLauncherOnly() throws {
        let p = YandexPushDiagnosticsProfile.self
        let code = fixture.components(separatedBy: "\n")
        XCTAssertEqual(p.transform(registers: ".locals 6", code: code), ["    return-void"])
        XCTAssertEqual(p.transform(registers: ".registers 9", code: code), ["    return-void"])
        XCTAssertNil(p.transform(registers: ".locals 7", code: code))
        XCTAssertNil(p.transform(registers: ".locals 6", code: ["    return-void"]))
        XCTAssertNil(p.transform(registers: ".locals 6", code: fixture.replacingOccurrences(of: "0xa", with: "0xb").components(separatedBy: "\n")))
        XCTAssertNil(p.transform(registers: ".locals 6", code: code + [":unexpected"]))
        let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public " + p.signature + "\n    .locals 6\n" + fixture + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexPushAnalytics], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("Lu1;-><init>"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexMetrica], file: "fixture", structuralOnly: true).0, source)
    }
}
