import XCTest
@testable import PatchCore
final class UniversalControlFlowTests: XCTestCase {
    let source = "invoke-virtual {v0}, Landroid/telephony/TelephonyManager;->getImei()Ljava/lang/String;"
    let sink = "invoke-virtual {v2, v1}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V"
    func run(_ instructions: [String], budget: Int = 8192) -> UniversalControlFlow.Result {
        UniversalControlFlow.analyze(header:".method public a()V",
            body:([".locals 3"]+instructions).enumerated().map { ($0.offset+1,$0.element) },budget:budget)
    }
    func testDiamondPreservesOnlyCommonOrigin() {
        let prefix = [source,"move-result-object v1","if-eqz v0, :right","nop","goto :join",":right"]
        let suffix = [":join",sink,"return-void"]
        let good = run(prefix+["nop"]+suffix)
        XCTAssertEqual(good.findings.count,1)
        XCTAssertEqual(good.findings.first?.signal.kind,.controlFlow)
        XCTAssertTrue(run(prefix+["const-string v1, \"other\""]+suffix).findings.isEmpty)
    }
    func testLoopAndUnreachableCode() {
        let stable = run([source,"move-result-object v1",":loop","if-eqz v0, :end","nop","goto :loop",":end",sink,"return-void"])
        XCTAssertEqual(stable.findings.count,1)
        let changed = run([source,"move-result-object v1",":loop","if-eqz v0, :end","const/4 v1, 0x0","goto :loop",":end",sink,"return-void"])
        XCTAssertTrue(changed.findings.isEmpty)
        let unreachable = run(["goto :end",source,"move-result-object v1",sink,":end","return-void"])
        XCTAssertTrue(unreachable.findings.isEmpty)
    }
    func testMalformedTargetsHandlersAndBudget() {
        for instructions in [
            [source,"move-result-object v1","goto :missing",sink,"return-void"],
            [source,"goto :result",":result","move-result-object v1",sink,"return-void"],
            [source,"move-result-object v1","if-eqz v0, :end",".catchall {:start .. :end} :end",":end",sink,"return-void"],
            [source,"move-result-object v1","packed-switch v0, :end",":end",sink,"return-void"]
        ] {
            let result = run(instructions)
            if case .unsupported = result.status {} else { XCTFail("Expected unsupported") }
            XCTAssertTrue(result.findings.isEmpty)
        }
        let limited = run([source,"move-result-object v1","goto :end",":end",sink,"return-void"],budget:2)
        if case .limited = limited.status {} else { XCTFail("Expected limited") }
        XCTAssertTrue(limited.findings.isEmpty)
    }
}
