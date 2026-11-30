import Foundation
import XCTest
@testable import PatchCore
final class UniversalSDKDependenciesTests: XCTestCase {
    func testKnownNamespacesAndStringReferences() {
        var budget = 100
        let refs = UniversalSDKDependencies.references("""
        invoke-static {v0}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V
        const-string v0, "com.mixpanel.android.mpmetrics.MixpanelAPI"
        .field test:[Lcom/google/android/gms/ads/AdView;
        const-string v1, "com/google/firebase/perf/FirebasePerformance"
        const-string v2, "notcom.mixpanel.android.Foo"
        """,budget:&budget)
        XCTAssertEqual(refs,["Lio/appmetrica/analytics/AppMetrica;","Lcom/mixpanel/android/mpmetrics/MixpanelAPI;",
                             "Lcom/google/android/gms/ads/AdView;","Lcom/google/firebase/perf/FirebasePerformance;"])
        budget = 0
        XCTAssertNil(UniversalSDKDependencies.references("Lio/sentry/Sentry;",budget:&budget))
    }
    func testReachabilityAndProtectedRoots() throws {
        // Minimal valid compiled Android XML, with a manifest class root.
        let input = manifest()
        var index = UniversalSDKDependencies.Index()
        index.add(owner:"Lexample/Main;",source:"invoke-static {}, Lcom/mixpanel/android/Root;->start()V")
        index.add(owner:"Lcom/mixpanel/android/Root;",source:"Lio/sentry/Child;")
        index.add(owner:"Lio/sentry/Child;",source:"Lcom/mixpanel/android/Root;")
        index.add(owner:"Lio/sentry/Unused;",source:".class public Lio/sentry/Unused;")
        index.add(owner:"Lio/sentry/Native;",source:".method public native f()V\n.end method")
        index.add(owner:"Lio/sentry/Dynamic;",source:"invoke-static {v0}, Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;")
        index.add(owner:"Lio/sentry/Provider;",source:".class public Lio/sentry/Provider;")
        let audit = index.finish(expected:7,manifest:input,package:"example",archive:nil,projected:true)
        XCTAssertFalse(audit.limited)
        XCTAssertEqual(audit.sdkClasses,6)
        XCTAssertEqual(audit.externalRoots,1)
        XCTAssertEqual(audit.manifestRoots,1)
        XCTAssertEqual(audit.nativeMethodRoots,1)
        XCTAssertEqual(audit.dynamicRoots,1)
        XCTAssertEqual(audit.reachable,5)
        XCTAssertEqual(audit.reviewCandidates,1)
        XCTAssertEqual(audit.candidateExamples,["Lio/sentry/Unused;"])
        XCTAssertEqual(audit.crossFamily.count,2)
        XCTAssertNil(index.finish(expected:8,manifest:input,package:"example",archive:nil,projected:false).reviewCandidates)
    }
    private func manifest() -> Data {
        let strings = ["manifest","package","example","application","provider","name",
                       "http://schemas.android.com/apk/res/android","io.sentry.Provider","android"]
        func h(_ n:Int) -> [UInt8] { [UInt8(truncatingIfNeeded:n),UInt8(truncatingIfNeeded:n>>8)] }
        func w(_ n:Int) -> [UInt8] { h(n)+h(n>>16) }
        func chunk(_ kind:Int,_ header:Int,_ body:[UInt8]) -> [UInt8] { h(kind)+h(header)+w(body.count+8)+body }
        var offsets:[UInt8] = [], pool:[UInt8] = []
        for s in strings {
            offsets += w(pool.count)
            pool += [UInt8(s.utf16.count),UInt8(s.utf8.count)]+Array(s.utf8)+[0]
        }
        while pool.count%4 != 0 { pool.append(0) }
        let none = 0xffffffff, head = w(1)+w(none)
        var stringBody = w(strings.count)+w(0)+w(0x100)+w(28+offsets.count)+w(0)
        stringBody += offsets; stringBody += pool
        func attr(_ ns:Int,_ name:Int,_ value:Int) -> [UInt8] { w(ns)+w(name)+w(value)+h(8)+[0,3]+w(value) }
        func start(_ name:Int,_ attrs:[[UInt8]]) -> [UInt8] {
            var p = head+w(none)+w(name)+h(20)+h(20)+h(attrs.count)+h(0)+h(0)+h(0)
            for a in attrs { p += a }
            return chunk(0x102,16,p)
        }
        func end(_ name:Int) -> [UInt8] { chunk(0x103,16,head+w(none)+w(name)) }
        var p = chunk(1,28,stringBody)+chunk(0x100,16,head+w(8)+w(6))
        p += start(0,[attr(none,1,2)])+start(3,[])+start(4,[attr(6,5,7)])
        p += end(4)+end(3)+end(0)+chunk(0x101,16,head+w(8)+w(6))
        return Data(chunk(3,8,p))
    }
}
