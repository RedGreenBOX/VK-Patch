import XCTest
@testable import PatchCore

final class YandexPushTrackerTests: XCTestCase {
    // All nine terminal report methods from original classes6.dex.
    private let owner = "Lio/appmetrica/analytics/push/AppMetricaPushTracker;"
    private let bodyAdditionalAction = """
    :L0000
    iget-object v0, v6, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    :L0002
    const/4 v3, 0x0
    const/4 v5, 0x0
    move-object v1, v7
    move-object v2, v8
    move-object v4, v9
    :L0007
    invoke-interface/range {v0 .. v5}, Lio/appmetrica/analytics/push/impl/T0;->a(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L000a
    return-void
    :L000b
    move-exception v0
    :L000c
    move-object v6, v0
    goto :L0011
    :L000e
    move-exception v0
    move-object v1, v7
    goto :L000c
    :L0011
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v7
    new-instance v8, Ljava/lang/StringBuilder;
    const-string v9, "Failed to report additional action for "
    invoke-direct {v8, v9}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v8, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v8}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v8
    invoke-virtual {v7, v8, v6}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0002} :L000e
    .catchall {:L0007 .. :L000a} :L000b
    """
    private let bodyDismiss = """
    :L0000
    iget-object v2, v2, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    const/4 v0, 0x0
    invoke-interface {v2, v3, v0, v4}, Lio/appmetrica/analytics/push/impl/T0;->onNotificationCleared(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L0006
    return-void
    :L0007
    move-exception v2
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v4
    new-instance v0, Ljava/lang/StringBuilder;
    const-string v1, "Failed to report dismiss for "
    invoke-direct {v0, v1}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v4, v3, v2}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0006} :L0007
    """
    private let bodyExpired = """
    :L0000
    iget-object v1, v1, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    const/4 v0, 0x0
    invoke-interface {v1, v2, v3, v0, v4}, Lio/appmetrica/analytics/push/impl/T0;->onNotificationExpired(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L0006
    return-void
    :L0007
    move-exception v1
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v3
    new-instance v4, Ljava/lang/StringBuilder;
    const-string v0, "Failed to report shown for "
    invoke-direct {v4, v0}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v4, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    invoke-virtual {v3, v2, v1}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0006} :L0007
    """
    private let bodyIgnored = """
    :L0000
    iget-object v0, v6, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    :L0002
    const/4 v4, 0x0
    move-object v1, v7
    move-object v2, v8
    move-object v3, v9
    move-object v5, v10
    :L0007
    invoke-interface/range {v0 .. v5}, Lio/appmetrica/analytics/push/impl/T0;->onNotificationIgnored(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L000a
    return-void
    :L000b
    move-exception v0
    :L000c
    move-object v6, v0
    goto :L0011
    :L000e
    move-exception v0
    move-object v1, v7
    goto :L000c
    :L0011
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v7
    new-instance v8, Ljava/lang/StringBuilder;
    const-string v9, "Failed to report shown for "
    invoke-direct {v8, v9}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v8, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v8}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v8
    invoke-virtual {v7, v8, v6}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0002} :L000e
    .catchall {:L0007 .. :L000a} :L000b
    """
    private let bodyOpen = """
    :L0000
    iget-object v2, v2, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    const/4 v0, 0x0
    invoke-interface {v2, v3, v0, v4, v0}, Lio/appmetrica/analytics/push/impl/T0;->a(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L0006
    return-void
    :L0007
    move-exception v2
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v4
    new-instance v0, Ljava/lang/StringBuilder;
    const-string v1, "Failed to report open for "
    invoke-direct {v0, v1}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v4, v3, v2}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0006} :L0007
    """
    private let bodyProcess = """
    :L0000
    iget-object v2, v2, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    const/4 v0, 0x0
    invoke-interface {v2, v3, v0, v4}, Lio/appmetrica/analytics/push/impl/T0;->onSilentPushProcessed(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L0006
    return-void
    :L0007
    move-exception v2
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v4
    new-instance v0, Ljava/lang/StringBuilder;
    const-string v1, "Failed to report process for "
    invoke-direct {v0, v1}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v4, v3, v2}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0006} :L0007
    """
    private let bodyReceive = """
    :L0000
    iget-object v2, v2, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    const/4 v0, 0x0
    invoke-interface {v2, v3, v0, v4}, Lio/appmetrica/analytics/push/impl/T0;->onMessageReceived(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L0006
    return-void
    :L0007
    move-exception v2
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v4
    new-instance v0, Ljava/lang/StringBuilder;
    const-string v1, "Failed to report receive for "
    invoke-direct {v0, v1}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v4, v3, v2}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0006} :L0007
    """
    private let bodyRemoved = """
    :L0000
    iget-object v0, v6, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    :L0002
    const/4 v4, 0x0
    move-object v1, v7
    move-object v2, v8
    move-object v3, v9
    move-object v5, v10
    :L0007
    invoke-interface/range {v0 .. v5}, Lio/appmetrica/analytics/push/impl/T0;->onRemovingSilentPushProcessed(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L000a
    return-void
    :L000b
    move-exception v0
    :L000c
    move-object v6, v0
    goto :L0011
    :L000e
    move-exception v0
    move-object v1, v7
    goto :L000c
    :L0011
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v7
    new-instance v8, Ljava/lang/StringBuilder;
    const-string v9, "Failed to report shown for "
    invoke-direct {v8, v9}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v8, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v8}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v8
    invoke-virtual {v7, v8, v6}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0002} :L000e
    .catchall {:L0007 .. :L000a} :L000b
    """
    private let bodyShown = """
    :L0000
    iget-object v2, v2, Lio/appmetrica/analytics/push/AppMetricaPushTracker;->a:Lio/appmetrica/analytics/push/impl/T0;
    const/4 v0, 0x0
    invoke-interface {v2, v3, v0, v4}, Lio/appmetrica/analytics/push/impl/T0;->onNotificationShown(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V
    :L0006
    return-void
    :L0007
    move-exception v2
    invoke-static {}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->getInstance()Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;
    move-result-object v4
    new-instance v0, Ljava/lang/StringBuilder;
    const-string v1, "Failed to report shown for "
    invoke-direct {v0, v1}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v4, v3, v2}, Lio/appmetrica/analytics/push/coreutils/internal/utils/TrackersHub;->reportError(Ljava/lang/String;Ljava/lang/Throwable;)V
    return-void
    .catchall {:L0000 .. :L0006} :L0007
    """

    func testAllTerminalDispatchersMatchAndKeepCategoryIsolation() {
        let cases: [(String, String, Int, Int)] = [
            ("reportAdditionalAction(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V", bodyAdditionalAction, 6, 4),
            ("reportDismiss(Ljava/lang/String;Ljava/lang/String;)V", bodyDismiss, 2, 3),
            ("reportExpired(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V", bodyExpired, 1, 4),
            ("reportIgnored(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V", bodyIgnored, 6, 5),
            ("reportOpen(Ljava/lang/String;Ljava/lang/String;)V", bodyOpen, 2, 3),
            ("reportProcess(Ljava/lang/String;Ljava/lang/String;)V", bodyProcess, 2, 3),
            ("reportReceive(Ljava/lang/String;Ljava/lang/String;)V", bodyReceive, 2, 3),
            ("reportRemoved(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V", bodyRemoved, 6, 5),
            ("reportShown(Ljava/lang/String;Ljava/lang/String;)V", bodyShown, 2, 3)
        ]
        for (signature, fixture, locals, params) in cases {
            let code = fixture.components(separatedBy: "\n")
            func matches(_ body: [String], _ registers: String) -> Bool {
                YandexCollectionStructure.matchesPushTracker(signature: signature, registers: registers, code: body)
            }
            let reg = ".locals \(locals)"
            XCTAssertTrue(matches(code, reg), signature)
            XCTAssertTrue(matches(code, ".registers \(locals + params)"))
            var aliases = fixture
            for i in 0..<params {
                aliases = aliases.replacingOccurrences(of: #"\bv"# + String(locals + i) + #"\b"#, with: "p\(i)", options: .regularExpression)
            }
            XCTAssertTrue(matches(aliases.components(separatedBy: "\n"), reg))
            let renamed = fixture.replacingOccurrences(of: #":L([0-9a-f]{4})\b"#, with: ":other_$1", options: .regularExpression)
            XCTAssertTrue(matches(renamed.components(separatedBy: "\n"), reg))
            XCTAssertTrue(matches(code.flatMap { [$0, ".line 12", "# comment"] }, reg))
            XCTAssertFalse(matches(code.filter { !$0.hasPrefix(".catchall") }, reg))
            XCTAssertFalse(matches(code + ["nop"], reg))
            XCTAssertFalse(matches(code, ".locals \(locals + 1)"))
            XCTAssertFalse(matches(fixture.replacingOccurrences(of: "0x0", with: "0x1").components(separatedBy: "\n"), reg))
            XCTAssertFalse(matches(fixture.replacingOccurrences(of: "move-exception", with: "move-result-object").components(separatedBy: "\n"), reg))
            XCTAssertFalse(matches(code + [code[0]], reg))
            XCTAssertFalse(matches(["return-void"], ".locals 0"))
            let source = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public " + signature + "\n    " + reg + "\n" + aliases + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(source, selected: [.yandexPushAnalytics], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1, signature)
            XCTAssertFalse(output.contains("TrackersHub"))
            XCTAssertFalse(output.contains(".catchall"))
            XCTAssertTrue(output.contains("    return-void"))
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexMetrica], file: "fixture", structuralOnly: true).0, source)
        }
    }
}
