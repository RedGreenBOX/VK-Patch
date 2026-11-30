import Foundation
import XCTest
@testable import PatchCore
final class UniversalSDKBinaryDependenciesTests: XCTestCase {
    func testASCIIWideAndJNIProtection() {
        let owners: Set<String> = ["Lio/sentry/Some_Class;","Lcom/mixpanel/android/Other;","Lio/sentry/Unused;"]
        let names = UniversalSDKBinaryDependencies.Names(owners)
        var data = Data("Lio/sentry/Some_Class;\0Java_io_sentry_Some_1Class_run\0".utf8)
        data.append(0xff)
        data.append(contentsOf:"com.mixpanel.android.Other".utf8.flatMap { [$0,0] })
        var budget = 1000,oversized = 0
        XCTAssertEqual(UniversalSDKBinaryDependencies.inspect(data,names:names,budget:&budget,oversized:&oversized),
                       ["Lio/sentry/Some_Class;","Lcom/mixpanel/android/Other;"])
        XCTAssertEqual(oversized,0)
        budget = 0
        XCTAssertNil(UniversalSDKBinaryDependencies.inspect(data,names:names,budget:&budget,oversized:&oversized))
    }
    func testOversizedTokensAndCoverage() {
        let names = UniversalSDKBinaryDependencies.Names(["Lio/sentry/X;"])
        var budget = 1000,oversized = 0
        _ = UniversalSDKBinaryDependencies.inspect(Data(("io/sentry/"+String(repeating:"x",count:5000)).utf8),
                                                  names:names,budget:&budget,oversized:&oversized)
        XCTAssertEqual(oversized,1)
        var audit = UniversalSDKBinaryAudit()
        audit.nativeExpected = 1
        XCTAssertFalse(audit.complete)
        audit.nativeScanned = 1
        XCTAssertTrue(audit.complete)
        audit.oversizedTokens = 1
        XCTAssertFalse(audit.complete)
    }
}
