import XCTest
@testable import PatchCore

final class YandexTabletBannerTests: XCTestCase {
    // Full decoded methods, including all original branch targets.
    private let bind = """
    sget-object v0, Lcom/yandex/android/common/logger/Log;->a:Lcom/yandex/android/common/logger/AndroidLog;
    invoke-virtual {v0}, Lcom/yandex/android/common/logger/AndroidLog;->a()Z
    move-result v1
    const-string v2, "NtpTabletAdBanner"
    if-eqz v1, :L000f
    const-string v1, "session: bindAndStart"
    invoke-static {v2, v1}, Lcom/yandex/android/common/logger/Log;->a(Ljava/lang/String;Ljava/lang/String;)V
    :L000f
    iget-boolean v1, v14, Ldm60;->q:Z
    const/4 v7, 0x0
    sget-object v3, Lj0t;->a:Lzb;
    const/4 v4, 0x0
    if-nez v1, :L0019
    goto :L00d3
    :L0019
    iget-object v1, v14, Ldm60;->i:Ljb4;
    iget-object v5, v1, Ljb4;->d:Ljava/lang/Object;
    check-cast v5, Ly540;
    if-nez v5, :L0027
    iget-object v5, v1, Ljb4;->e:Ljava/lang/Object;
    check-cast v5, Lfga;
    if-eqz v5, :L0072
    :L0027
    sget-object v5, Ln0t;->a:Lzb;
    invoke-virtual {v5}, Lzb;->n()Z
    move-result v6
    if-eqz v6, :L006f
    const-string v6, "force_on_ntp_return"
    invoke-static {v5, v6, v4}, Lbj70;->F(Lbki;Ljava/lang/String;Z)Z
    move-result v5
    if-nez v5, :L0038
    goto :L006f
    :L0038
    iget v5, v14, Ldm60;->k:I
    iget-object v6, v1, Ljb4;->d:Ljava/lang/Object;
    check-cast v6, Ly540;
    if-nez v6, :L0046
    iget-object v6, v1, Ljb4;->e:Ljava/lang/Object;
    check-cast v6, Lfga;
    if-eqz v6, :L00d3
    :L0046
    invoke-virtual {v0}, Lcom/yandex/android/common/logger/AndroidLog;->a()Z
    move-result v6
    if-eqz v6, :L0051
    const-string v6, "prefetchDefer: consumePending forceRun=true"
    invoke-static {v2, v6}, Lcom/yandex/android/common/logger/Log;->a(Ljava/lang/String;Ljava/lang/String;)V
    :L0051
    iget-object v6, v1, Ljb4;->d:Ljava/lang/Object;
    check-cast v6, Ly540;
    if-eqz v6, :L005a
    invoke-virtual {v6, v7}, Lron;->d(Ljava/util/concurrent/CancellationException;)V
    :L005a
    iput-object v7, v1, Ljb4;->d:Ljava/lang/Object;
    iget-object v6, v1, Ljb4;->e:Ljava/lang/Object;
    check-cast v6, Lfga;
    if-eqz v6, :L0069
    iget-object v8, v1, Ljb4;->c:Ljava/lang/Object;
    check-cast v8, Lfln;
    invoke-virtual {v8, v6}, Lfln;->Z(Ld4m;)V
    :L0069
    iput-object v7, v1, Ljb4;->e:Ljava/lang/Object;
    invoke-virtual {v14, v5, v4}, Ldm60;->h(IZ)V
    goto :L00d3
    :L006f
    invoke-virtual {v1}, Ljb4;->x()V
    :L0072
    invoke-virtual {v14}, Ldm60;->d()Z
    move-result v1
    if-nez v1, :L0084
    invoke-virtual {v0}, Lcom/yandex/android/common/logger/AndroidLog;->a()Z
    move-result v1
    if-eqz v1, :L00d3
    const-string v1, "session: skip open load — sentry not active"
    invoke-static {v2, v1}, Lcom/yandex/android/common/logger/Log;->a(Ljava/lang/String;Ljava/lang/String;)V
    goto :L00d3
    :L0084
    const-string v1, "request_on_open_interval_minutes"
    invoke-static {v3, v1, v4}, Lbj70;->H(Lbki;Ljava/lang/String;I)I
    move-result v1
    int-to-long v5, v1
    const-wide/16 v8, 0x0
    cmp-long v1, v5, v8
    if-gez v1, :L0092
    move-wide v5, v8
    :L0092
    sget-object v1, Ljava/util/concurrent/TimeUnit;->MINUTES:Ljava/util/concurrent/TimeUnit;
    invoke-virtual {v1, v5, v6}, Ljava/util/concurrent/TimeUnit;->toMillis(J)J
    move-result-wide v5
    invoke-static {}, Ljava/lang/System;->currentTimeMillis()J
    move-result-wide v10
    iget-wide v12, v14, Ldm60;->l:J
    cmp-long v1, v12, v8
    if-gez v1, :L00a4
    const/4 v1, 0x1
    goto :L00a5
    :L00a4
    move v1, v4
    :L00a5
    if-eqz v1, :L00ad
    const-wide v8, 0x7fffffffffffffffL
    goto :L00af
    :L00ad
    sub-long v8, v10, v12
    :L00af
    if-nez v1, :L00ce
    cmp-long v1, v8, v5
    if-gez v1, :L00ce
    invoke-virtual {v0}, Lcom/yandex/android/common/logger/AndroidLog;->a()Z
    move-result v1
    if-eqz v1, :L00d3
    const-string v1, "session: skip open load — open min interval elapsedSinceLast="
    const-string v10, " minIntervalMs="
    invoke-static {v8, v9, v1, v10}, Lmr10;->u(JLjava/lang/String;Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v1
    invoke-virtual {v1, v5, v6}, Ljava/lang/StringBuilder;->append(J)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-static {v2, v1}, Lcom/yandex/android/common/logger/Log;->a(Ljava/lang/String;Ljava/lang/String;)V
    goto :L00d3
    :L00ce
    iget v1, v14, Ldm60;->k:I
    invoke-virtual {v14, v1, v4}, Ldm60;->h(IZ)V
    :L00d3
    iget-object v1, v14, Ldm60;->m:Ly540;
    if-eqz v1, :L00da
    invoke-virtual {v1, v7}, Lron;->d(Ljava/util/concurrent/CancellationException;)V
    :L00da
    iput-object v7, v14, Ldm60;->m:Ly540;
    iget-boolean v1, v14, Ldm60;->q:Z
    if-nez v1, :L00e1
    goto :L0105
    :L00e1
    const-string v1, "refresh_interval_sec"
    invoke-static {v3, v1, v4}, Lbj70;->H(Lbki;Ljava/lang/String;I)I
    move-result v1
    invoke-virtual {v0}, Lcom/yandex/android/common/logger/AndroidLog;->a()Z
    move-result v0
    if-eqz v0, :L0103
    new-instance v0, Ljava/lang/StringBuilder;
    const-string v3, "session: in-session refresh config refresh_interval_sec="
    invoke-direct {v0, v3}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v3, " (<=0 disables periodic reload while NTP open)"
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    invoke-static {v2, v0}, Lcom/yandex/android/common/logger/Log;->a(Ljava/lang/String;Ljava/lang/String;)V
    :L0103
    if-gtz v1, :L0107
    :L0105
    move-object v6, v14
    goto :L0122
    :L0107
    sget-object v0, Ljava/util/concurrent/TimeUnit;->SECONDS:Ljava/util/concurrent/TimeUnit;
    int-to-long v1, v1
    invoke-virtual {v0, v1, v2}, Ljava/util/concurrent/TimeUnit;->toMillis(J)J
    move-result-wide v4
    iget-object v0, v14, Ldm60;->a:Lcom/yandex/browser/YandexBrowserMainActivity;
    invoke-static {v0}, Ljnt;->K(Llko;)Lyjo;
    move-result-object v0
    new-instance v3, Lkuc;
    const/4 v8, 0x2
    move-object v6, v14
    invoke-direct/range {v3 .. v8}, Lkuc;-><init>(JLjava/lang/Object;Lj6a;B)V
    const/4 v14, 0x3
    invoke-static {v0, v7, v7, v3, v14}, Lo6a;->o0(Lrea;Lkotlin/coroutines/CoroutineContext;Luea;Lkotlin/jvm/functions/Function2;I)Ly540;
    move-result-object v14
    iput-object v14, v6, Ldm60;->m:Ly540;
    :L0122
    iget-boolean v14, v6, Ldm60;->j:Z
    if-eqz v14, :L0129
    invoke-virtual {v6}, Ldm60;->i()V
    :L0129
    invoke-virtual {v6}, Ldm60;->f()V
    return-void
    """
    private let schedule = """
    sget-object v0, Lg0t;->a:Lbki;
    const-string v1, "ad_unit_id"
    const-string v2, ""
    invoke-static {v0, v1, v2}, Lbj70;->D(Lbki;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    sget-object v1, Lcom/yandex/android/common/logger/Log;->a:Lcom/yandex/android/common/logger/AndroidLog;
    invoke-virtual {v1}, Lcom/yandex/android/common/logger/AndroidLog;->a()Z
    move-result v1
    if-eqz v1, :L0028
    const-string v1, " sessionEpoch="
    const-string v3, " allowWhenInactive="
    const-string v4, "session: scheduleNativeAdLoad adUnitId="
    invoke-static {v4, v0, v1, v3, v11}, Lb56;->t(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;I)Ljava/lang/StringBuilder;
    move-result-object v1
    invoke-virtual {v1, v12}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    const-string v3, "NtpTabletAdBanner"
    invoke-static {v3, v1}, Lcom/yandex/android/common/logger/Log;->a(Ljava/lang/String;Ljava/lang/String;)V
    :L0028
    iget-object v1, v10, Ldm60;->f:Lam60;
    new-instance v3, Lcom/yandex/mobile/ads/common/AdRequest$Builder;
    invoke-direct {v3, v0}, Lcom/yandex/mobile/ads/common/AdRequest$Builder;-><init>(Ljava/lang/String;)V
    iget-object v0, v1, Lam60;->e:Lwyt;
    iget-object v0, v0, Lwyt;->a:Ljava/lang/Object;
    check-cast v0, Lj040;
    const/4 v1, 0x0
    if-eqz v0, :L003d
    invoke-static {}, Lj040;->a()Ljava/lang/String;
    move-result-object v0
    goto :L003e
    :L003d
    move-object v0, v1
    :L003e
    sget-object v4, Larq;->a:Lbki;
    const-string v5, "ad_request_configuration_parameters"
    invoke-static {v4, v5, v2}, Lbj70;->D(Lbki;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    move-result-object v2
    invoke-static {v2, v0}, Lq3h0;->d(Ljava/lang/String;Ljava/lang/String;)Lnpp;
    move-result-object v0
    invoke-virtual {v0}, Lnpp;->isEmpty()Z
    move-result v2
    if-nez v2, :L0053
    invoke-virtual {v3, v0}, Lcom/yandex/mobile/ads/common/AdRequest$Builder;->setParameters(Ljava/util/Map;)Lcom/yandex/mobile/ads/common/AdRequest$Builder;
    :L0053
    invoke-virtual {v3}, Lcom/yandex/mobile/ads/common/AdRequest$Builder;->build()Lcom/yandex/mobile/ads/common/AdRequest;
    move-result-object v8
    iget-object v0, v10, Ldm60;->a:Lcom/yandex/browser/YandexBrowserMainActivity;
    invoke-static {v0}, Ljnt;->K(Llko;)Lyjo;
    move-result-object v0
    new-instance v4, Lcm60;
    const/4 v9, 0x0
    move-object v5, v10
    move v6, v11
    move v7, v12
    invoke-direct/range {v4 .. v9}, Lcm60;-><init>(Ldm60;IZLcom/yandex/mobile/ads/common/AdRequest;Lj6a;)V
    const/4 v10, 0x3
    invoke-static {v0, v1, v1, v4, v10}, Lo6a;->o0(Lrea;Lkotlin/coroutines/CoroutineContext;Luea;Lkotlin/jvm/functions/Function2;I)Ly540;
    return-void
    """
    private let stats = """
    iget-object v0, v6, Ldm60;->n:Ly540;
    const/4 v1, 0x0
    if-eqz v0, :L0008
    invoke-virtual {v0, v1}, Lron;->d(Ljava/util/concurrent/CancellationException;)V
    :L0008
    iput-object v1, v6, Ldm60;->n:Ly540;
    iget-object v0, v6, Ldm60;->o:Ljava/lang/Long;
    if-eqz v0, :L005d
    invoke-virtual {v0}, Ljava/lang/Long;->longValue()J
    move-result-wide v2
    invoke-static {}, Ljava/lang/System;->currentTimeMillis()J
    move-result-wide v4
    sub-long/2addr v4, v2
    const-wide/16 v2, 0x0
    cmp-long v0, v4, v2
    if-gez v0, :L001e
    move-wide v4, v2
    :L001e
    iget-object v0, v6, Ldm60;->p:Ljava/lang/Integer;
    if-eqz v0, :L0027
    invoke-virtual {v0}, Ljava/lang/Integer;->intValue()I
    move-result v0
    goto :L0035
    :L0027
    iget-object v0, v6, Ldm60;->h:Lqx50;
    iget-object v2, v6, Ldm60;->e:Llm60;
    invoke-virtual {v2}, Llm60;->L()Lo06;
    move-result-object v2
    iget-object v2, v2, Lo06;->c:Landroid/widget/FrameLayout;
    invoke-virtual {v0, v2}, Lqx50;->k(Landroid/view/View;)I
    move-result v0
    :L0035
    iget-object v2, v6, Ldm60;->g:Lqlr;
    const-string v3, "duration"
    invoke-static {v4, v5}, Ljava/lang/String;->valueOf(J)Ljava/lang/String;
    move-result-object v4
    invoke-static {v3, v4}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v3
    const-string v4, "visibility_percentage"
    invoke-static {v0}, Ljava/lang/String;->valueOf(I)Ljava/lang/String;
    move-result-object v0
    invoke-static {v4, v0}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v0
    filled-new-array {v3, v0}, [Lkotlin/Pair;
    move-result-object v0
    invoke-static {v0}, Lkotlin/collections/a;->d([Lkotlin/Pair;)Ljava/util/Map;
    move-result-object v0
    const/4 v3, 0x4
    const-string v4, "a_morda_exists_on_ntp"
    invoke-static {v2, v4, v0, v1, v3}, Lqlr;->y(Lqlr;Ljava/lang/String;Ljava/util/Map;Ljava/util/Map;I)V
    iput-object v1, v6, Ldm60;->o:Ljava/lang/Long;
    iput-object v1, v6, Ldm60;->p:Ljava/lang/Integer;
    :L005d
    return-void
    """
    private let impression = """
    iget-object v4, v4, Lej30;->b:Ljava/lang/Object;
    check-cast v4, Ldm60;
    iget-object v0, v4, Ldm60;->e:Llm60;
    sget-object v1, Lcom/yandex/android/common/logger/Log;->a:Lcom/yandex/android/common/logger/AndroidLog;
    invoke-virtual {v1}, Lcom/yandex/android/common/logger/AndroidLog;->a()Z
    move-result v1
    if-eqz v1, :L001a
    if-eqz v5, :L0012
    const/4 v5, 0x1
    goto :L0013
    :L0012
    const/4 v5, 0x0
    :L0013
    const-string v1, "session: onNativeAdImpression dataPresent="
    const-string v2, "NtpTabletAdBanner"
    invoke-static {v1, v2, v5}, Lc1o;->D(Ljava/lang/String;Ljava/lang/String;Z)V
    :L001a
    invoke-virtual {v0}, Llm60;->L()Lo06;
    move-result-object v5
    iget-object v5, v5, Lo06;->c:Landroid/widget/FrameLayout;
    invoke-virtual {v4}, Ldm60;->d()Z
    move-result v1
    if-eqz v1, :L007a
    invoke-virtual {v5}, Landroid/view/View;->getVisibility()I
    move-result v1
    if-eqz v1, :L002d
    goto :L007a
    :L002d
    iget-boolean v0, v0, Llm60;->n:Z
    if-eqz v0, :L0032
    goto :L007a
    :L0032
    iget-object v0, v4, Ldm60;->h:Lqx50;
    invoke-virtual {v0, v5}, Lqx50;->k(Landroid/view/View;)I
    move-result v5
    iget-object v0, v4, Ldm60;->g:Lqlr;
    const-string v1, "visibility_percentage"
    invoke-static {v5}, Ljava/lang/String;->valueOf(I)Ljava/lang/String;
    move-result-object v5
    invoke-static {v1, v5}, Lkotlin/TuplesKt;->to(Ljava/lang/Object;Ljava/lang/Object;)Lkotlin/Pair;
    move-result-object v5
    invoke-static {v5}, Lkotlin/collections/MapsKt;->mapOf(Lkotlin/Pair;)Ljava/util/Map;
    move-result-object v5
    const/4 v1, 0x4
    const-string v2, "a_morda"
    const/4 v3, 0x0
    invoke-static {v0, v2, v5, v3, v1}, Lqlr;->y(Lqlr;Ljava/lang/String;Ljava/util/Map;Ljava/util/Map;I)V
    iget-object v5, v4, Ldm60;->n:Ly540;
    if-eqz v5, :L0056
    invoke-virtual {v5, v3}, Lron;->d(Ljava/util/concurrent/CancellationException;)V
    :L0056
    iget-object v5, v4, Ldm60;->a:Lcom/yandex/browser/YandexBrowserMainActivity;
    invoke-static {v5}, Ljnt;->K(Llko;)Lyjo;
    move-result-object v5
    new-instance v0, Lqmz;
    const/16 v1, 0x19
    invoke-direct {v0, v4, v3, v1}, Lqmz;-><init>(Ljava/lang/Object;Lj6a;B)V
    const/4 v1, 0x3
    invoke-static {v5, v3, v3, v0, v1}, Lo6a;->o0(Lrea;Lkotlin/coroutines/CoroutineContext;Luea;Lkotlin/jvm/functions/Function2;I)Ly540;
    move-result-object v5
    iput-object v5, v4, Ldm60;->n:Ly540;
    iget-object v5, v4, Ldm60;->o:Ljava/lang/Long;
    if-nez v5, :L007a
    invoke-static {}, Ljava/lang/System;->currentTimeMillis()J
    move-result-wide v0
    invoke-static {v0, v1}, Ljava/lang/Long;->valueOf(J)Ljava/lang/Long;
    move-result-object v5
    iput-object v5, v4, Ldm60;->o:Ljava/lang/Long;
    iput-object v3, v4, Ldm60;->p:Ljava/lang/Integer;
    :L007a
    return-void
    """

    func testBannerEntryPointsUseLocalHide() throws {
        let p = YandexTabletBannerProfile.self
        for (signature, fixture, locals, registers, method) in [
            ("g()V", bind, ".locals 14", ".registers 15", YandexCollectionStructure.Method.tabletBind),
            ("h(IZ)V", schedule, ".locals 10", ".registers 13", YandexCollectionStructure.Method.tabletSchedule)
        ] {
            let body = fixture.components(separatedBy: "\n")
            let expected = ["    invoke-virtual {p0}, " + p.hide, "    return-void"]
            XCTAssertTrue(YandexCollectionStructure.matches(body, method: method))
            XCTAssertEqual(p.replacement(signature: signature, registers: locals, code: body), expected)
            XCTAssertEqual(p.replacement(signature: signature, registers: registers, code: body), expected)
            XCTAssertNil(p.replacement(signature: signature, registers: ".locals 9", code: body))
            XCTAssertNil(p.replacement(signature: signature, registers: locals, code: expected))
            XCTAssertNil(p.replacement(signature: signature, registers: locals, code: body + ["nop"]))
            let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method public " + signature + "\n    " + locals + "\n" + fixture + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(source, selected: [.yandexTabletBanner], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertTrue(output.contains(p.hide))
            XCTAssertFalse(output.contains(p.launch))
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAdsConsent], file: "fixture", structuralOnly: true).0, source)
        }
        let escaped = bind.replacingOccurrences(of: "—", with: #"\u2014"#)
        XCTAssertNotNil(p.replacement(signature: "g()V", registers: ".locals 14", code: escaped.components(separatedBy: "\n")))
        let wrong = schedule.replacingOccurrences(of: "if-nez v2, :L0053", with: "if-nez v2, :L0028")
        XCTAssertNil(p.replacement(signature: "h(IZ)V", registers: ".locals 10", code: wrong.components(separatedBy: "\n")))
    }

    func testBothStatsSendersPreserveEveryOtherInstruction() throws {
        let p = YandexTabletBannerProfile.self
        for (owner, signature, fixture, locals, method) in [
            (p.owner, "a()V", stats, ".locals 6", YandexCollectionStructure.Method.tabletStats),
            ("Lej30;", "n(Lcom/yandex/mobile/ads/common/ImpressionData;)V", impression, ".locals 4", YandexCollectionStructure.Method.tabletImpression)
        ] {
            // Debug directives must not change compatibility or the edit index.
            let body = fixture.components(separatedBy: "\n").flatMap { [$0, ".line 42"] }
            XCTAssertTrue(YandexCollectionStructure.matches(body, method: method))
            let index = try XCTUnwrap(body.firstIndex(where: { $0.hasSuffix(p.eventDispatch) }))
            var expected = body
            expected[index] = "    nop"
            XCTAssertEqual(p.statsBody(owner: owner, signature: signature, registers: locals, code: body), expected)
            XCTAssertNil(p.statsBody(owner: owner, signature: signature, registers: locals, code: expected))
            let wrong = fixture.replacingOccurrences(of: "visibility_percentage", with: "unrelated")
            XCTAssertNil(p.statsBody(owner: owner, signature: signature, registers: locals, code: wrong.components(separatedBy: "\n")))
        }
    }

    func testLocationRuleIsSeparateFromConsent() throws {
        let rule = try XCTUnwrap(YandexSDKPrivacyProfile.rules.first { $0.signature == "setLocationTracking(Z)V" })
        XCTAssertEqual(rule.patch, .yandexAdsLocation)
        XCTAssertEqual(rule.owner, YandexSDKPrivacyProfile.adsOwner)
        XCTAssertFalse(ApplicationProfile.yandexBrowser.recommended.contains(rule.patch))
    }
}
