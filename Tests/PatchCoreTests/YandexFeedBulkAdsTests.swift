import XCTest
@testable import PatchCore

final class YandexFeedBulkAdsTests: XCTestCase {
    // Instruction order, references and operands transcribed from the
    // original DEX wrapper; branch labels are symbolic.
    private let code = """
    instance-of v0, p3, Lfqr;
    if-eqz v0, :new_cont
    move-object v0, p3
    check-cast v0, Lfqr;
    iget v1, v0, Lfqr;->c:I
    const/high16 v2, -0x80000000
    and-int v3, v1, v2
    if-eqz v3, :new_cont
    sub-int/2addr v1, v2
    iput v1, v0, Lfqr;->c:I
    goto :read
    :new_cont
    new-instance v0, Lfqr;
    invoke-direct {v0, p0, p3}, Lfqr;-><init>(Lgqr;Lm6a;)V
    :read
    iget-object p3, v0, Lfqr;->a:Ljava/lang/Object;
    sget-object v1, Lsea;->a:Lsea;
    iget v2, v0, Lfqr;->c:I
    const/4 v3, 0x0
    const/4 v4, 0x1
    if-eqz v2, :start
    if-ne v2, v4, :bad
    invoke-static {p3}, Lu8w;->w(Ljava/lang/Object;)V
    goto :result
    :bad
    const-string p0, "call to 'resume' before 'invoke' with coroutine"
    invoke-static {p0}, Llbd0;->h(Ljava/lang/String;)V
    return-object v3
    :start
    invoke-static {p3}, Lu8w;->w(Ljava/lang/Object;)V
    sget-object p3, Lqid;->a:Lqid;
    sget-object p3, Lukp;->a:Lmkp;
    new-instance v2, Lejc;
    invoke-direct {v2, p0, p1, p2, v3}, Lejc;-><init>(Lgqr;Ljava/lang/String;ILj6a;)V
    iput v4, v0, Lfqr;->c:I
    invoke-static {p3, v2, v0}, Lo6a;->A0(Lkotlin/coroutines/CoroutineContext;Lkotlin/jvm/functions/Function2;Lj6a;)Ljava/lang/Object;
    move-result-object p3
    if-ne p3, v1, :result
    return-object v1
    :result
    check-cast p3, Lhkz;
    iget-object p0, p3, Lhkz;->a:Ljava/lang/Object;
    return-object p0
    """

    func testOriginalShapeAndLocalEmptyList() throws {
        let lines = code.components(separatedBy: "\n")
        XCTAssertTrue(YandexCollectionStructure.matches(lines, method: .feed))
        for (from, to) in [
            ("if-eqz v2, :start", "if-eqz v2, :result"),
            ("const/4 v4, 0x1", "const/4 v4, 0x2"),
            ("iput v4, v0, Lfqr;->c:I", "iput v3, v0, Lfqr;->c:I")
        ] {
            let altered = code.replacingOccurrences(of: from, with: to)
            XCTAssertNil(YandexFeedBulkAdsProfile.replacement(registers: ".locals 5", code: altered.components(separatedBy: "\n")), from)
        }
        let output = try XCTUnwrap(YandexFeedBulkAdsProfile.replacement(registers: ".locals 5", code: lines))
        XCTAssertEqual(output, [
            "    invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;",
            "    move-result-object v0", "    return-object v0"
        ])
        XCTAssertEqual(YandexFeedBulkAdsProfile.replacement(registers: ".registers 9", code: lines), output)
        XCTAssertNil(YandexFeedBulkAdsProfile.replacement(registers: ".locals 6", code: lines))
        XCTAssertNil(YandexFeedBulkAdsProfile.replacement(registers: ".locals 5", code: output))
        XCTAssertNil(YandexFeedBulkAdsProfile.replacement(registers: ".locals 5", code: lines + [".catchall {:try_start .. :try_end} :catch"]))
        let changed = code.replacingOccurrences(of: "Lejc;-><init>", with: "Lother;-><init>")
        XCTAssertNil(YandexFeedBulkAdsProfile.replacement(registers: ".locals 5", code: changed.components(separatedBy: "\n")))
        let source = ".class public Lgqr;\n.super Ljava/lang/Object;\n.method public final " + YandexFeedBulkAdsProfile.signature + "\n    .locals 5\n" + code + "\n.end method\n"
        let (patched, hits) = Engine.transformSmali(source, selected: [.yandexFeedBulkAds], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(patched.contains("Ljava/util/Collections;->emptyList()"))
        XCTAssertFalse(patched.contains("new-instance v2, Lejc;"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAliceAds], file: "fixture", structuralOnly: true).0, source)
    }
}
