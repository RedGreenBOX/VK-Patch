import XCTest
@testable import PatchCore

final class UniversalRegisterFlowTests: XCTestCase {
    let source = "Landroid/location/Location;->getLatitude()D"
    let convert = "Ljava/lang/String;->valueOf(D)Ljava/lang/String;"
    let sink = "Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V"

    func fixture() -> UniversalRegisterFlow.Method {
        var flow = UniversalRegisterFlow.Method()
        flow.begin(".method public a(Ljava/lang/Object;)V")
        flow.other(".locals 6")
        return flow
    }
    func coordinate(_ flow: inout UniversalRegisterFlow.Method) {
        _ = flow.invoke(target:source,opcode:"invoke-virtual",registers:"v0",line:4)
        flow.other("move-result-wide v1")
    }
    func stringify(_ flow: inout UniversalRegisterFlow.Method) {
        _ = flow.invoke(target:convert,opcode:"invoke-static",registers:"v1, v2",line:6)
        flow.other("move-result-object v3")
    }
    func consume(_ flow: inout UniversalRegisterFlow.Method) -> [UniversalPrivacy.Signal] {
        flow.invoke(target:sink,opcode:"invoke-virtual",registers:"v0, v3",line:9)
    }
    func testCoordinateFlowThroughConversion() {
        var flow = fixture()
        coordinate(&flow); stringify(&flow)
        let result = consume(&flow)
        XCTAssertEqual(result.first?.category,.locationTransfer)
        XCTAssertEqual(result.first?.kind,.registerFlow)
        XCTAssertTrue(result.first?.explanation.contains("строка 4") == true)
        XCTAssertTrue(consume(&flow).isEmpty)
    }
    func testBranchesOverwritesAndUnmodeledCallsStopFlow() {
        for barrier in [":branch","if-eqz v0, :branch","const/4 v2, 0x0","iget-object v0, v1, La;->x:Ljava/lang/Object;","invoke-static {}, La;->b()V"] {
            var flow = fixture()
            coordinate(&flow); flow.other(barrier); stringify(&flow)
            XCTAssertTrue(consume(&flow).isEmpty,barrier)
        }
        var flow = fixture()
        coordinate(&flow); stringify(&flow)
        flow.other("const-string v3, \"unrelated\"")
        XCTAssertTrue(consume(&flow).isEmpty)
    }
    func testAliasesAndRange() {
        var flow = fixture()
        _ = flow.invoke(target:"Landroid/telephony/TelephonyManager;->getImei()Ljava/lang/String;",opcode:"invoke-virtual",registers:"v0",line:4)
        flow.other("move-result-object p1") // absolute register v7
        flow.other("move-object v5, v7")
        let signals = flow.invoke(target:sink,opcode:"invoke-virtual/range",registers:"v4 .. v5",line:8)
        XCTAssertEqual(signals.first?.category,.identifiers)
        _ = flow.invoke(target:"Landroid/telephony/TelephonyManager;->getImei()Ljava/lang/String;",opcode:"invoke-virtual",registers:"v0",line:10)
        flow.other("move-result-object p1")
        flow.other("const/4 v7, 0x0")
        XCTAssertTrue(flow.invoke(target:sink,opcode:"invoke-virtual",registers:"v0, p1",line:12).isEmpty)
    }
    func testIntegrationWithObfuscatedMethodNames() throws {
        let code = """
        .class public La/b;
        .super Ljava/lang/Object;
        .method public x()V
            .locals 4
            invoke-virtual {v0}, Landroid/location/Location;->getLatitude()D
            move-result-wide v1
            invoke-static {v1, v2}, Ljava/lang/String;->valueOf(D)Ljava/lang/String;
            move-result-object v3
            invoke-virtual {v0, v3}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V
            return-void
        .end method
        """
        var privacy: UniversalPrivacy.Accumulator? = .init()
        let result = try UniversalAds.inspect(code,file:"a/b.smali",apply:false,findingLimit:10,privacy:&privacy)
        XCTAssertEqual(result.output,code)
        let evidence = privacy?.report().categories.first { $0.category == .locationTransfer }
        XCTAssertEqual(evidence?.counts.first { $0.kind == .registerFlow }?.count,1)
    }
}
