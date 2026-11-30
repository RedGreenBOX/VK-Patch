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
    func testLocationDetailsAndNetworkCooccurrence() {
        let bg = UniversalPrivacy.manifestSignals(node:"uses-permission",name:"android.permission.ACCESS_BACKGROUND_LOCATION",permission:nil,inQueries:false)
        XCTAssertEqual(bg.first?.category,.backgroundLocation)
        let service = UniversalPrivacy.manifestSignals(node:"service",name:"example.Service",permission:nil,inQueries:false,foregroundServiceType:0x88)
        XCTAssertTrue(service.contains { $0.category == .backgroundLocation && $0.kind == .manifest })
        XCTAssertTrue(service.contains { $0.category == .microphone })
        XCTAssertTrue(UniversalPrivacy.callSignals("Landroid/location/LocationManager;->requestLocationUpdates(Ljava/lang/String;JFLandroid/location/LocationListener;)V").contains { $0.category == .location })
        XCTAssertTrue(UniversalPrivacy.callSignals("Lcom/google/android/gms/location/GeofencingClient;->addGeofences()V").contains { $0.category == .geofencing })
        XCTAssertTrue(UniversalPrivacy.callSignals("Landroid/telephony/TelephonyManager;->getAllCellInfo()Ljava/util/List;").contains { $0.category == .nearbyDevices })
        XCTAssertTrue(UniversalPrivacy.callSignals("Landroid/location/Location;->getSpeed()F").contains { $0.category == .movement })
        XCTAssertTrue(UniversalPrivacy.callSignals("Landroid/accounts/AccountManager;->getAccounts()[Landroid/accounts/Account;").contains { $0.category == .accounts })
        XCTAssertTrue(UniversalPrivacy.callSignals("Lokhttp3/Call;->execute()Lokhttp3/Response;").contains { $0.category == .networkTransfer })
        var method = UniversalPrivacy.MethodEvidence()
        method.begin("sample()V",line:1)
        method.observe("Landroid/location/Location;->getLatitude()D")
        XCTAssertNil(method.cooccurrence)
        method.observe("Lokhttp3/Call;->execute()Lokhttp3/Response;")
        XCTAssertEqual(method.cooccurrence?.category,.locationTransfer)
        XCTAssertEqual(method.cooccurrence?.kind,.heuristic)
        method.begin("next()V",line:8)
        XCTAssertNil(method.cooccurrence)
        method.observe("Lexample/Location;->getLatitude()D")
        method.observe("Lokhttp3/Call;->execute()Lokhttp3/Response;")
        XCTAssertNil(method.cooccurrence)
    }
    func testLiteralAndQueryEvidence() {
        XCTAssertEqual(UniversalPrivacy.literalSignals("const-string v0, \"android_id\"").first?.category,.identifiers)
        XCTAssertTrue(UniversalPrivacy.literalSignals("const-string v0, \"ordinary text\"").isEmpty)
        XCTAssertEqual(UniversalPrivacy.manifestSignals(node:"package",name:"some.app",permission:nil,inQueries:true).first?.category,.installedApps)
    }
}
