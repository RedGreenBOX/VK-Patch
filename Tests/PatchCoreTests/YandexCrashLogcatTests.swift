import XCTest
@testable import PatchCore

final class YandexCrashLogcatTests: XCTestCase {
    private let fixture = """
    new-instance v0, Ljava/io/File;
    invoke-direct {v0, v7}, Ljava/io/File;-><init>(Ljava/lang/String;)V
    const-string v7, "Succeeded extracting logcat to "
    invoke-virtual {v0}, Ljava/io/File;->getName()Ljava/lang/String;
    move-result-object v1
    new-instance v2, Ljava/lang/StringBuilder;
    const-string v3, "Trying to extract logcat for minidump "
    invoke-direct {v2, v3}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v2, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, "."
    invoke-virtual {v2, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    const-string v3, "cr_LogcatExtraction"
    invoke-static {v3, v2}, Landroid/util/Log;->i(Ljava/lang/String;Ljava/lang/String;)I
    const-string v2, ""
    :try_start
    invoke-static {}, Lcom/yandex/browser/crash_upload/LogcatExtractor;->a()Ljava/util/List;
    move-result-object v4
    new-instance v5, La2f;
    const/16 v6, 0x11
    invoke-direct {v5, v6}, La2f;-><init>(B)V
    iput-object v0, v5, La2f;->b:Ljava/lang/Object;
    iput-object v4, v5, La2f;->c:Ljava/lang/Object;
    invoke-static {}, Lapr;->a()V
    invoke-virtual {v5}, La2f;->w()Ljava/lang/String;
    move-result-object v2
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0, v7}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v7
    invoke-static {v3, v7}, Landroid/util/Log;->i(Ljava/lang/String;Ljava/lang/String;)I
    :try_end
    .catch Ljava/io/IOException; {:try_start .. :try_end} :io
    .catch Ljava/lang/InterruptedException; {:try_start .. :try_end} :interrupted
    return-object v2
    :interrupted
    move-exception v7
    goto :common
    :io
    move-exception v7
    :common
    invoke-virtual {v7}, Ljava/lang/Object;->toString()Ljava/lang/String;
    return-object v2
    """

    func testOnlyLogCollectorInvocationChanges() throws {
        let p = YandexCrashLogcatProfile.self
        let body = fixture.components(separatedBy: "\n")
        let patched = try XCTUnwrap(p.transform(registers: ".registers 8", code: body))
        let changes = zip(body, patched).filter { $0.0 != $0.1 }
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(changes.first?.1.trimmingCharacters(in: .whitespaces), "invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;")
        XCTAssertNil(p.transform(registers: ".locals 7", code: patched))
        XCTAssertNil(p.transform(registers: ".locals 6", code: body))
        let alias = body.map { $0.replacingOccurrences(of: "v7", with: "p0") }
        XCTAssertNotNil(p.transform(registers: ".locals 7", code: alias))
        XCTAssertNil(p.transform(registers: ".locals 7", code: body.map { $0.replacingOccurrences(of: "goto :common", with: "goto :io") }))
        XCTAssertNil(p.transform(registers: ".locals 7", code: body.filter { !$0.hasPrefix(".catch Ljava/io/IOException;") }))
        let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public static " + p.signature + "\n    .locals 7\n" + fixture + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexCrashLogcat], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("Ljava/util/Collections;->emptyList()Ljava/util/List;"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexCrashlyticsAutoEnable], file: "fixture", structuralOnly: true).0, source)
        XCTAssertFalse(ApplicationProfile.yandexBrowser.recommended.contains(.yandexCrashLogcat))
    }
}
