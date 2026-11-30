import XCTest
@testable import PatchCore
final class UniversalNetworkTelemetrySitesTests: XCTestCase {
    let source = """
    .class public Lexample/Main;
    .super Ljava/lang/Object;
    .method public f()V
        .locals 5
        invoke-virtual {v0}, Ljava/net/NetworkInterface;->getMTU()I
        move-result v1
        invoke-static {v1}, Ljava/lang/Integer;->toString(I)Ljava/lang/String;
        move-result-object v2
        invoke-virtual {v3, v2}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V
        const-string v2, "ordinary"
        invoke-virtual {v3, v2}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V
        invoke-virtual {v0}, Ljava/net/NetworkInterface;->getName()Ljava/lang/String;
        move-result-object v2
        invoke-virtual {v4, v2}, Landroid/webkit/WebView;->loadUrl(Ljava/lang/String;)V
        return-void
    .end method
    """
    func testPartitionAndSelectiveModification() throws {
        let categories: Set<UniversalModification> = [.networkTelemetry]
        let preview = try UniversalAds.inspect(source,file:"Main.smali",apply:false,categories:categories)
        XCTAssertEqual(preview.available[.networkTelemetry],1)
        XCTAssertEqual(preview.available[.analytics],1)
        XCTAssertEqual(preview.patchable,1)
        let result = try UniversalAds.inspect(source,file:"Main.smali",apply:true,categories:categories)
        XCTAssertEqual(result.patchable,1)
        XCTAssertTrue(result.output.contains("nop # VKPatch: networkTelemetry disabled"))
        XCTAssertTrue(result.output.contains("NetworkInterface;->getMTU()I"))
        XCTAssertTrue(result.output.contains("WebView;->loadUrl"))
        XCTAssertEqual(result.output.components(separatedBy:"FirebaseAnalytics;->setUserId").count-1,1)
        let verified = try UniversalAds.inspect(result.verificationSource,file:"Main.smali",apply:false,categories:categories)
        XCTAssertEqual(verified.patchable,0)
        XCTAssertEqual(verified.available[.analytics],1)
        let all = try UniversalAds.inspect(source,file:"Main.smali",apply:false,categories:[.analytics,.networkTelemetry])
        XCTAssertEqual(all.patchable,2)
    }
    func testBarriersAndSDKInternals() throws {
        let overwrite = source.replacingOccurrences(of:"move-result-object v2\n    invoke-virtual {v3, v2}",with:"move-result-object v2\n    const-string v2, \"unrelated\"\n    invoke-virtual {v3, v2}")
        XCTAssertTrue(UniversalNetworkTelemetrySites.collect(overwrite).isEmpty)
        let branch = source.replacingOccurrences(of:"    return-void",with:"    :join\n    return-void")
        XCTAssertTrue(UniversalNetworkTelemetrySites.collect(branch).isEmpty)
        let internalSDK = source.replacingOccurrences(of:"Lexample/Main;",with:"Lcom/google/firebase/analytics/Internal;")
        XCTAssertEqual(try UniversalAds.inspect(internalSDK,file:"Internal.smali",apply:true,categories:[.networkTelemetry]).output,internalSDK)
    }
}
