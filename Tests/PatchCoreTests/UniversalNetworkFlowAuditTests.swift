import XCTest
@testable import PatchCore
final class UniversalNetworkFlowAuditTests: XCTestCase {
    let source = "Ljava/net/NetworkInterface;->getMTU()I"
    let convert = "Ljava/lang/Integer;->toString(I)Ljava/lang/String;"
    let sdk = "Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V"
    let request = "Landroid/webkit/WebView;->loadUrl(Ljava/lang/String;)V"
    func run(_ sink: String,overwrite: Bool = false) -> [UniversalPrivacy.Signal] {
        var method = UniversalRegisterFlow.Method()
        method.begin(".method public f()V")
        method.other(".locals 6")
        _ = method.invoke(target:source,opcode:"invoke-virtual",registers:"v0",line:2)
        method.other("move-result v1")
        method.other("move v2, v1")
        if overwrite { method.other("const/16 v2, 0x5dc") }
        _ = method.invoke(target:convert,opcode:"invoke-static",registers:"v2",line:5)
        method.other("move-result-object v3")
        return method.invoke(target:sink,opcode:"invoke-virtual",registers:"v4, v3",line:7)
    }
    func testScalarAndDistinctDestinations() {
        let signal = run(sdk).first
        XCTAssertEqual(signal?.networkFlow?.destination,.sdkEvent)
        XCTAssertEqual(signal?.networkFlow?.catalogCategory,.analytics)
        XCTAssertEqual(signal?.networkFlow?.source,source)
        XCTAssertEqual(run(request).first?.networkFlow?.destination,.networkRequest)
        XCTAssertNil(run(request).first?.networkFlow?.catalogCategory)
        XCTAssertTrue(run(sdk,overwrite:true).isEmpty)
    }
    func testBundleScalarAndReport() {
        let smali = """
        .method public f()V
            .locals 8
            new-instance v3, Landroid/os/Bundle;
            invoke-direct {v3}, Landroid/os/Bundle;-><init>()V
            invoke-virtual {v0}, Ljava/net/NetworkInterface;->getMTU()I
            move-result v1
            const-string v2, "mtu"
            invoke-virtual {v3, v2, v1}, Landroid/os/Bundle;->putInt(Ljava/lang/String;I)V
            invoke-virtual {v4, v5, v3}, Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V
            return-void
        .end method
        """
        var storage = UniversalStorageAudit()
        var privacy: UniversalPrivacy.Accumulator? = .init()
        UniversalStorageFlow.scan(smali,file:"a.smali",summaries:[:],audit:&storage,privacy:&privacy)
        XCTAssertEqual(storage.findings,1)
        XCTAssertEqual(privacy?.report().networkFlow?.sdkObservations,1)
        XCTAssertEqual(privacy?.report().networkFlow?.examples.first?.kind,.storageFlow)
    }
    func testReportQuotaAndNoUnrelatedIdentifiers() {
        var a = UniversalPrivacy.Accumulator()
        for i in 1...40 { a.record(run(sdk),file:"a",line:i,target:sdk) }
        a.record(run(request),file:"a",line:41,target:request)
        XCTAssertEqual(a.report().networkFlow?.sdkObservations,40)
        XCTAssertEqual(a.report().networkFlow?.requestObservations,1)
        XCTAssertEqual(a.report().networkFlow?.examples.count,25)
        XCTAssertNil(UniversalNetworkFlowAudit.classify(source:"Landroid/telephony/TelephonyManager;->getImei()Ljava/lang/String;",sourceLine:1,sink:sdk,argument:1,forwarded:false))
    }
}
