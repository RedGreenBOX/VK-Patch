import XCTest
@testable import PatchCore
final class UniversalPrivacyTests: XCTestCase {
    func testSignalsDistinguishPermissionsCallsAndNames() {
        let permission = UniversalPrivacy.manifestSignals(node:"uses-permission",name:"android.permission.RECORD_AUDIO",permission:nil,inQueries:false)
        XCTAssertEqual(permission.first?.category,.microphone)
        XCTAssertEqual(permission.first?.kind,.permission)
        XCTAssertTrue(UniversalPrivacy.callSignals("Landroid/media/AudioRecord;->startRecording()V").contains { $0.category == .microphone && $0.kind == .api })
        XCTAssertTrue(UniversalPrivacy.callSignals("Landroid/speech/SpeechRecognizer;->startListening(Landroid/content/Intent;)V").contains { $0.category == .assistant })
        XCTAssertTrue(UniversalPrivacy.callSignals("Landroid/content/pm/PackageManager;->getInstalledApplications(I)Ljava/util/List;").contains { $0.category == .installedApps })
        XCTAssertTrue(UniversalPrivacy.callSignals("Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V").contains { $0.category == .analytics })
        XCTAssertFalse(UniversalPrivacy.callSignals("Lexample/Recording;->startRecording()V").contains { $0.category == .microphone })
        XCTAssertTrue(UniversalPrivacy.nameSignals("Lexample/HotwordService;").allSatisfy { $0.kind == .heuristic })
    }
    func testVPNConstantAndGenericNetworkAPIAreDistinct() {
        let target = "Landroid/net/NetworkCapabilities;->hasTransport(I)Z"
        XCTAssertTrue(UniversalPrivacy.nearbyVPNConstant(previous:"const/4 v2, 0x4",registers:"v1, v2",opcode:"invoke-virtual"))
        XCTAssertFalse(UniversalPrivacy.nearbyVPNConstant(previous:"const/4 v3, 0x4",registers:"v1, v2",opcode:"invoke-virtual"))
        XCTAssertFalse(UniversalPrivacy.nearbyVPNConstant(previous:":label",registers:"v1, v2",opcode:"invoke-virtual"))
        XCTAssertEqual(UniversalPrivacy.callSignals(target).first?.kind,.api)
        XCTAssertEqual(UniversalPrivacy.callSignals(target,vpnConstant:true).first?.kind,.literal)
    }
    func testBoundedExamplesDoNotTruncateCounts() {
        var a = UniversalPrivacy.Accumulator()
        for i in 1...40 {
            a.record(UniversalPrivacy.callSignals("Landroid/media/AudioRecord;->read([BII)I"),file:"test.smali",line:i,target:"read")
        }
        let microphone = a.report().categories.first { $0.category == .microphone }
        XCTAssertEqual(microphone?.total,40)
        XCTAssertEqual(microphone?.examples.count,12)
        XCTAssertEqual(a.report().categories.count,PrivacyCategory.allCases.count)
    }
    func testLiteralAndQueryEvidence() {
        XCTAssertEqual(UniversalPrivacy.literalSignals("const-string v0, \"android_id\"").first?.category,.identifiers)
        XCTAssertTrue(UniversalPrivacy.literalSignals("const-string v0, \"ordinary text\"").isEmpty)
        XCTAssertEqual(UniversalPrivacy.manifestSignals(node:"package",name:"some.app",permission:nil,inQueries:true).first?.category,.installedApps)
    }
}
