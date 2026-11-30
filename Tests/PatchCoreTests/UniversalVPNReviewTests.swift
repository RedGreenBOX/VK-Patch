import XCTest
@testable import PatchCore
final class UniversalVPNReviewTests: XCTestCase {
    func testNetworkInventoryAndFalsePositives() {
        for target in [
            "Landroid/net/LinkProperties;->getDnsServers()Ljava/util/List;",
            "Ljava/net/NetworkInterface;->getMTU()I",
            "Landroid/net/ProxyInfo;->getHost()Ljava/lang/String;",
            "Landroid/net/Network;->bindSocket(Ljava/net/Socket;)V",
            "Landroid/net/DnsResolver;->rawQuery()V"
        ] {
            XCTAssertTrue(UniversalPrivacy.callSignals(target).contains { $0.category == .vpn && $0.kind == .api })
        }
        XCTAssertFalse(UniversalPrivacy.callSignals("Lexample/NetworkInterface;->getMTU()I").contains { $0.category == .vpn })
        XCTAssertTrue(UniversalPrivacy.literalSignals("const-string v0, \"/proc/self/net/route\"").contains { $0.category == .vpn })
        XCTAssertTrue(UniversalPrivacy.literalSignals("const-string v0, \"/sys/class/net/tun0/mtu\"").contains { $0.category == .vpn })
        XCTAssertTrue(UniversalPrivacy.literalSignals("const-string v0, \"http.proxyHost\"").contains { $0.category == .vpn })
        XCTAssertTrue(UniversalPrivacy.literalSignals("const-string v0, \"443\"").isEmpty)
    }
    func testNotVPNCapabilityAndRegisterMismatch() {
        XCTAssertTrue(UniversalVPNReview.nearbyNotVPN(previous:"const/16 v2, 0xf",registers:"v1, v2",opcode:"invoke-virtual"))
        XCTAssertFalse(UniversalVPNReview.nearbyNotVPN(previous:"const/16 v3, 0xf",registers:"v1, v2",opcode:"invoke-virtual"))
        XCTAssertFalse(UniversalVPNReview.nearbyNotVPN(previous:"const/4 v2, 0xf",registers:"v1, v2",opcode:"invoke-virtual"))
        let target = "Landroid/net/NetworkCapabilities;->hasCapability(I)Z"
        XCTAssertTrue(UniversalPrivacy.callSignals(target,notVPNConstant:true).contains { $0.category == .vpn && $0.kind == .literal })
        XCTAssertFalse(UniversalPrivacy.callSignals(target).contains { $0.kind == .literal })
    }
    func testNetworkDataToAnalytics() {
        var method = UniversalRegisterFlow.Method()
        method.begin(".method public f()V")
        method.other(".locals 4")
        _ = method.invoke(target:"Landroid/net/LinkProperties;->getInterfaceName()Ljava/lang/String;",opcode:"invoke-virtual",registers:"v0",line:2)
        method.other("move-result-object v1")
        let signals = method.invoke(target:"Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V",opcode:"invoke-virtual",registers:"v2, v1",line:4)
        XCTAssertTrue(signals.contains { $0.category == .vpn && $0.kind == .registerFlow })
    }
}
