import XCTest
@testable import PatchCore
final class UniversalForwardingTests: XCTestCase {
    let source = """
    .class public La/a;
    .super Ljava/lang/Object;
    .method public static x(Landroid/telephony/TelephonyManager;)Ljava/lang/String;
        .locals 1
        invoke-virtual {p0}, Landroid/telephony/TelephonyManager;->getImei()Ljava/lang/String;
        move-result-object v0
        return-object v0
    .end method
    """
    let wrapper = """
    .class public Lb/b;
    .super Ljava/lang/Object;
    .method public static y(Landroid/telephony/TelephonyManager;)Ljava/lang/String;
        .locals 1
        invoke-static {p0}, La/a;->x(Landroid/telephony/TelephonyManager;)Ljava/lang/String;
        move-result-object v0
        return-object v0
    .end method
    .method public static z(Lcom/google/firebase/analytics/FirebaseAnalytics;Ljava/lang/String;)V
        .locals 0
        invoke-virtual {p0, p1}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V
        return-void
    .end method
    """
    func testAcrossClassesAndNestedWrappers() {
        var index = UniversalForwarding.Index()
        index.collect(wrapper,owner:"Lb/b;")
        index.collect(source,owner:"La/a;")
        let summaries = index.resolve()
        XCTAssertEqual(summaries.count,3)
        XCTAssertEqual(summaries["Lb/b;->y(Landroid/telephony/TelephonyManager;)Ljava/lang/String;"]?.depth,2)
        let caller = """
        .method public f()V
            .locals 3
            invoke-static {v0}, Lb/b;->y(Landroid/telephony/TelephonyManager;)Ljava/lang/String;
            move-result-object v1
            invoke-static {v2, v1}, Lb/b;->z(Lcom/google/firebase/analytics/FirebaseAnalytics;Ljava/lang/String;)V
            return-void
        .end method
        """
        var privacy: UniversalPrivacy.Accumulator? = .init()
        UniversalForwarding.scan(caller,file:"c.smali",summaries:summaries,privacy:&privacy)
        let evidence = privacy?.report().categories.first { $0.category == .identifiers }
        XCTAssertEqual(evidence?.counts.first { $0.kind == .interproceduralFlow }?.count,1)
        XCTAssertTrue(evidence?.examples.first?.explanation.contains("Lb/b;->y") == true)
        XCTAssertTrue(evidence?.examples.first?.explanation.contains("Lb/b;->z") == true)
    }
    func testRejectsAlteredArgumentsBranchesAndCycles() {
        var index = UniversalForwarding.Index()
        index.collect(source.replacingOccurrences(of:"{p0}",with:"{v0}"),owner:"La/a;")
        index.collect(wrapper,owner:"Lb/b;")
        XCTAssertEqual(index.resolve().count,1)
        var branched = UniversalForwarding.Index()
        branched.collect(source.replacingOccurrences(of:"move-result-object v0",with:"move-result-object v0\n    :label"),owner:"La/a;")
        XCTAssertTrue(branched.resolve().isEmpty)
        var cycle = UniversalForwarding.Index()
        cycle.collect(wrapper.replacingOccurrences(of:"La/a;->x(",with:"Lb/b;->y("),owner:"Lb/b;")
        XCTAssertEqual(cycle.resolve().count,1)
    }
}
