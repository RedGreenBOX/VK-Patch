import XCTest
@testable import PatchCore
final class UniversalTelemetryCleanupTests:XCTestCase {
    let source = """
    .class public Lexample/Main;
    .super Ljava/lang/Object;
    .method public f()V
        .locals 6
        invoke-virtual {v0}, Ljava/net/NetworkInterface;->getName()Ljava/lang/String;
        move-result-object v1
        move-object v2, v1
        move-object v3, v2
        invoke-virtual {v4, v3}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V
        return-void
    .end method
    """
    func testCleanupAfterSelection() throws {
        let preview = try UniversalAds.inspect(source,file:"Main.smali",apply:false,categories:[.networkTelemetry])
        XCTAssertEqual(preview.output,source)
        XCTAssertEqual(preview.removedTelemetrySetup,0)
        let result = try UniversalAds.inspect(source,file:"Main.smali",apply:true,categories:[.networkTelemetry])
        XCTAssertEqual(result.patchable,1)
        XCTAssertEqual(result.removedTelemetrySetup,2)
        XCTAssertTrue(result.output.contains("NetworkInterface;->getName()"))
        XCTAssertTrue(result.output.contains("move-result-object v1"))
        XCTAssertFalse(result.output.contains("move-object v2, v1"))
        XCTAssertEqual(try UniversalAds.inspect(result.verificationSource,file:"Main.smali",apply:false,categories:[.networkTelemetry]).patchable,0)
    }
    func testLiveArgumentPreserved() throws {
        let live = source.replacingOccurrences(of:"    return-void",with:"    invoke-virtual {v5, v3}, Landroid/webkit/WebView;->loadUrl(Ljava/lang/String;)V\n    return-void")
        let result = try UniversalAds.inspect(live,file:"Main.smali",apply:true,categories:[.networkTelemetry])
        XCTAssertEqual(result.removedTelemetrySetup,0)
        XCTAssertTrue(result.output.contains("move-object v3, v2"))
        XCTAssertTrue(result.output.contains("WebView;->loadUrl"))
        XCTAssertEqual(try UniversalAds.inspect(source,file:"Main.smali",apply:true,categories:[.analytics]).output,source)
    }
    func testRejectsAlternateFlow() throws {
        let branch = source.replacingOccurrences(of:"    move-object v2, v1",with:"    :join\n    move-object v2, v1")
        XCTAssertEqual(try UniversalAds.inspect(branch,file:"Main.smali",apply:true,categories:[.networkTelemetry]).removedTelemetrySetup,0)
    }
}
