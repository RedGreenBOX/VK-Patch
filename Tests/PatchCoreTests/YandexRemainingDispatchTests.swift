import XCTest
@testable import PatchCore

final class YandexRemainingDispatchTests: XCTestCase {
    private let vkPushSend = """
    iget-object v0, v2, Lcom/vk/push/core/analytics/BaseAnalyticsSender;->b:Lcom/vk/push/common/analytics/AnalyticsTimingsStore;
    invoke-virtual {v3}, Ljava/lang/Object;->getClass()Ljava/lang/Class;
    move-result-object v1
    invoke-interface {v0, v1}, Lcom/vk/push/common/analytics/AnalyticsTimingsStore;->storeTiming(Ljava/lang/Class;)V
    iget-object v2, v2, Lcom/vk/push/core/analytics/BaseAnalyticsSender;->d:Lzo6;
    invoke-interface {v2, v3}, Lki10;->e(Ljava/lang/Object;)Ljava/lang/Object;
    return-void
    """
    private let afLogEvent = """
    const/4 v0, 0x0
    invoke-virtual {v1, v2, v3, v4, v0}, Lcom/appsflyer/internal/AFa1tSDK;->logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;Lcom/appsflyer/share/attribution/AppsFlyerRequestListener;)V
    return-void
    """
    private let afLogSession = """
    iget-object v0, v3, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;
    move-result-object v0
    const/4 v1, 0x0
    new-array v1, v1, [Ljava/lang/String;
    const-string v2, "logSession"
    invoke-interface {v0, v2, v1}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper(Ljava/lang/String;[Ljava/lang/String;)V
    iget-object v0, v3, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1xSDK;->AFLoggerLogLevel()Lcom/appsflyer/internal/AFd1sSDK;
    move-result-object v0
    invoke-interface {v0}, Lcom/appsflyer/internal/AFd1sSDK;->AFKeystoreWrapper()V
    sget-object v0, Lcom/appsflyer/internal/AFh1mSDK;->AFLogger:Lcom/appsflyer/internal/AFh1mSDK;
    iget-object v1, v3, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    if-eqz v4, :L0025
    iget-object v1, v1, Lcom/appsflyer/internal/AFd1ySDK;->AFKeystoreWrapper:Lcom/appsflyer/internal/AFc1aSDK;
    invoke-virtual {v4}, Landroid/content/Context;->getApplicationContext()Landroid/content/Context;
    move-result-object v4
    iput-object v4, v1, Lcom/appsflyer/internal/AFc1aSDK;->d:Landroid/content/Context;
    :L0025
    iget-object v4, v3, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v4}, Lcom/appsflyer/internal/AFd1xSDK;->e()Lcom/appsflyer/internal/AFh1lSDK;
    move-result-object v4
    invoke-virtual {v4, v0}, Lcom/appsflyer/internal/AFh1lSDK;->unregisterClient(Lcom/appsflyer/internal/AFh1mSDK;)V
    invoke-virtual {v4}, Lcom/appsflyer/internal/AFh1lSDK;->AFLogger()V
    new-instance v4, Lcom/appsflyer/internal/AFi1zSDK;
    invoke-direct {v4}, Lcom/appsflyer/internal/AFi1zSDK;-><init>()V
    const/4 v0, 0x0
    iput-object v0, v4, Lcom/appsflyer/internal/AFh1eSDK;->force:Ljava/lang/String;
    iput-object v0, v4, Lcom/appsflyer/internal/AFh1eSDK;->unregisterClient:Ljava/util/Map;
    iget-object v3, v3, Lcom/appsflyer/internal/AFa1tSDK;->d:Lcom/appsflyer/internal/AFd1ySDK;
    invoke-interface {v3}, Lcom/appsflyer/internal/AFd1xSDK;->i()Lcom/appsflyer/internal/AFg1wSDK;
    move-result-object v3
    invoke-interface {v3, v4}, Lcom/appsflyer/internal/AFg1wSDK;->d(Lcom/appsflyer/internal/AFh1eSDK;)V
    return-void
    """

    func testSDKDispatchersRequireExactOriginalBody() {
        let cases: [(String, String, Patch, String, YandexCollectionStructure.Method)] = [
            ("Lcom/vk/push/core/analytics/BaseAnalyticsSender;", "send(Lcom/vk/push/common/analytics/BaseAnalyticsEvent;)V", .yandexPushAnalytics, vkPushSend, .vkPushSend),
            ("Lcom/appsflyer/internal/AFa1tSDK;", "logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V", .yandexAppsFlyerEvents, afLogEvent, .afLogEvent),
            ("Lcom/appsflyer/internal/AFa1tSDK;", "logSession(Landroid/content/Context;)V", .yandexAppsFlyerEvents, afLogSession, .afLogSession)
        ]
        for (owner, signature, patch, fixture, method) in cases {
            let code = fixture.components(separatedBy: "\n")
            let spec = method.spec
            let reg = ".locals \(spec.locals)"
            XCTAssertEqual(YandexCollectionStructure.remainingMethod(owner: owner, signature: signature, patch: patch), method)
            XCTAssertTrue(YandexCollectionStructure.matches(code, method: method, registers: reg))
            XCTAssertTrue(YandexCollectionStructure.matches(code, method: method, registers: ".registers \(spec.locals + spec.parameters)"))
            XCTAssertFalse(YandexCollectionStructure.matches(code + ["nop"], method: method, registers: reg))
            XCTAssertFalse(YandexCollectionStructure.matches(code, method: method, registers: ".locals \(spec.locals + 1)"))
            let source = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public " + signature + "\n    " + reg + "\n" + fixture + "\n.end method\n"
            XCTAssertEqual(Engine.transformSmali(source, selected: [patch], file: "fixture", structuralOnly: true).1.count, 1)
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexAdsConsent], file: "fixture", structuralOnly: true).0, source)
        }
    }
}
