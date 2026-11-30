import Foundation
import XCTest
@testable import PatchCore

final class MAXSourceReferenceTests: XCTestCase {
    func testReferenceCoversAllCatalogMethodTargets() {
        XCTAssertEqual(MAXSourceReference.expected.count,17)
        XCTAssertEqual(Set(MAXSourceReference.expected.keys),MAXDEXVerification.targetIDs)
        XCTAssertEqual(MAXManifestVerification.tracerRules.count,4)
        var snapshot = MAXDEXVerification.Snapshot()
        for (key, value) in MAXSourceReference.expected {
            snapshot.methods[key] = .init(flags:value.flags,codeUnits:value.units,returnVoidOnly:false)
        }
        let metadata = MAXManifestVerification.tracerRules.map { rule in
            entry("meta-data",rule.component,rule.exactValue,1)
        }
        let reference = MAXSourceReference.assess(snapshot:snapshot,entries:metadata,sha:MAXSourceReference.sourceSHA)
        XCTAssertTrue(reference.exactSourceSHA256)
        XCTAssertEqual(reference.matchingMethods,17)
        XCTAssertEqual(reference.matchingTracerEntries,4)
        let target = MAXSourceReference.expected.keys.sorted()[0]
        snapshot.methods.removeValue(forKey:target)
        let incomplete = MAXSourceReference.assess(snapshot:snapshot,entries:Array(metadata.dropLast()),sha:"different")
        XCTAssertFalse(incomplete.exactSourceSHA256)
        XCTAssertEqual(incomplete.matchingMethods,16)
        XCTAssertEqual(incomplete.methodMismatches,[target])
        XCTAssertEqual(incomplete.matchingTracerEntries,3)
    }

    func entry(_ tag:String,_ name:String,_ value:String? = nil,_ marker:UInt8 = 0,
               parents:[String] = ["manifest","application"]) -> MAXManifestVerification.Entry {
        .init(parents:parents,tag:tag,name:name,value:value,raw:Data([marker]))
    }

    func testSelectedTracerRemovalPreservesOtherElementsAndBytes() throws {
        let selected = MAXManifestVerification.tracerRules.filter { $0.patch == .maxTracer }
        let removed = selected.map { entry("meta-data",$0.component,$0.exactValue,1) }
        let protected = [entry("provider","ru.ok.tracer.startup.InitializationProvider"),
                         entry("service","com.google.firebase.messaging.FirebaseMessagingService"),
                         entry("meta-data","common","ru.ok.tracer.TracerInitializer"),
                         entry("uses-permission","android.permission.RECORD_AUDIO",nil,3,parents:["manifest"])]
        let result = try MAXManifestVerification.compare(original:removed+protected,rebuilt:protected,selected:[.maxTracer])
        XCTAssertEqual(result.removedTracerEntries,2)
        XCTAssertEqual(result.preservedStartElements,4)
        XCTAssertThrowsError(try MAXManifestVerification.compare(original:removed+protected,rebuilt:removed+protected,selected:[.maxTracer]))
        XCTAssertThrowsError(try MAXManifestVerification.compare(original:removed+protected,rebuilt:Array(protected.dropLast()),selected:[.maxTracer]))
        var changed = protected
        changed[1] = entry("service","com.google.firebase.messaging.FirebaseMessagingService",nil,9)
        XCTAssertThrowsError(try MAXManifestVerification.compare(original:removed+protected,rebuilt:changed,selected:[.maxTracer]))
        XCTAssertThrowsError(try MAXManifestVerification.compare(original:removed+protected,rebuilt:protected,selected:[]))
    }

    func testPrivacyOnlyChangesExactEntries() throws {
        let ad = entry("uses-permission","com.google.android.gms.permission.AD_ID",nil,1,parents:["manifest"])
        let camera = entry("uses-permission","android.permission.CAMERA",nil,2,parents:["manifest"])
        let old = entry("meta-data","firebase_analytics_collection_deactivated",nil,3)
        let new = entry("meta-data","firebase_analytics_collection_deactivated",nil,4)
        let result = try MAXManifestVerification.compare(original:[ad,camera,old],rebuilt:[camera,new],selected:[.manifestPrivacy])
        XCTAssertTrue(result.manifestPrivacyChecked)
        XCTAssertEqual(result.preservedStartElements,1)
        XCTAssertThrowsError(try MAXManifestVerification.compare(original:[ad,camera,old],rebuilt:[ad,camera,new],selected:[.manifestPrivacy]))
        XCTAssertThrowsError(try MAXManifestVerification.compare(original:[ad,camera,old],rebuilt:[new],selected:[.manifestPrivacy]))
    }
}
