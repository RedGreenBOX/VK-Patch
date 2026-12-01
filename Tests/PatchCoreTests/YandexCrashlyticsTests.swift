import XCTest
@testable import PatchCore

final class YandexCrashlyticsTests: XCTestCase {
    private let complete = """
    const-class v0, Lt9j;
    invoke-virtual {p0, v0}, Lm9j;->b(Ljava/lang/Class;)Ljava/lang/Object;
    move-result-object v0
    check-cast v0, Lt9j;
    sget-boolean v1, Lcom/yandex/browser/crashlytics/FirebaseCrashlyticsRegistrar;->EAGER_CRASHLYTICS_SUPPORTED:Z
    if-nez v1, :skip
    invoke-static {p0, v0}, Lcom/yandex/browser/crashlytics/FirebaseCrashlyticsRegistrar;->enableCollectionInDefaultApp(Lm9j;Lt9j;)V
    :skip
    const-class v0, Lqaj;
    invoke-virtual {p0, v0}, Lm9j;->b(Ljava/lang/Class;)Ljava/lang/Object;
    return-void
    """
    private let callback = """
    const-class v0, Lm9j;
    invoke-interface {p0, v0}, Lt09;->a(Ljava/lang/Class;)Ljava/lang/Object;
    move-result-object p0
    check-cast p0, Lm9j;
    invoke-static {p0, p1}, Lcom/yandex/browser/crashlytics/FirebaseCrashlyticsRegistrar;->enableCollectionInDefaultApp(Lm9j;Lt9j;)V
    return-void
    """

    func testExactCallSitesOnly() throws {
        let p = YandexCrashlyticsProfile.self
        for (signature, fixture, locals, index) in [(p.complete, complete, ".locals 2", 6), (p.callback, callback, ".locals 1", 4)] {
            let code = fixture.components(separatedBy: "\n")
            var expected = code
            expected[index] = "    nop"
            XCTAssertEqual(p.transform(signature: signature, registers: locals, code: code), expected)
            XCTAssertEqual(p.transform(signature: signature, registers: ".registers 3", code: code), expected)
            XCTAssertNil(p.transform(signature: signature, registers: ".registers 4", code: code))
            XCTAssertNil(p.transform(signature: signature, registers: locals, code: expected))
            let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public static " + signature + "\n    " + locals + "\n" + fixture + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(source, selected: [.yandexCrashlyticsAutoEnable], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertFalse(output.contains(p.enable))
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexMetricaOptOut], file: "fixture", structuralOnly: true).0, source)
        }
        XCTAssertNil(p.transform(signature: p.complete, registers: ".locals 2",
            code: complete.replacingOccurrences(of: "if-nez", with: "if-eqz").components(separatedBy: "\n")))
        XCTAssertNil(p.transform(signature: p.callback, registers: ".locals 1",
            code: callback.replacingOccurrences(of: "Lt09;->a(", with: "Lt09;->b(").components(separatedBy: "\n")))
    }
}
