import XCTest
@testable import PatchCore
final class UniversalTelemetryMethodsTests:XCTestCase {
    let source = """
    .class public Lexample/Main;
    .super Ljava/lang/Object;
    .method private static recordMetric(Ljava/lang/String;)V
        .locals 0
        invoke-static {p0}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V
        return-void
    .end method
    """
    func testOnlyInertSelectedMethod() throws {
        let patched = try UniversalAds.inspect(source,file:"Main.smali",apply:true,categories:[.analytics])
        let candidates = UniversalTelemetryMethods.candidates(before:source,after:patched.output)
        XCTAssertEqual(candidates.map(\.name),["recordMetric"])
        var index = UniversalTelemetryMethods.Index(candidates)
        index.scan(source)
        XCTAssertTrue(index.unique("recordMetric"))
        XCTAssertFalse(UniversalTelemetryMethods.remove(patched.output,candidates:candidates).contains(".method private static"))
        XCTAssertTrue(UniversalTelemetryMethods.candidates(before:source,after:source).isEmpty)
        let retained = source.replacingOccurrences(of:"    return-void",with:"    invoke-static {}, Lexample/Other;->work()V\n    return-void")
        let result = try UniversalAds.inspect(retained,file:"Main.smali",apply:true,categories:[.analytics])
        XCTAssertTrue(UniversalTelemetryMethods.candidates(before:retained,after:result.output).isEmpty)
    }
    func testReferencesAndDynamicBlockers() throws {
        let patched = try UniversalAds.inspect(source,file:"Main.smali",apply:true,categories:[.analytics])
        let candidates = UniversalTelemetryMethods.candidates(before:source,after:patched.output)
        var referenced = UniversalTelemetryMethods.Index(candidates)
        referenced.scan(source)
        referenced.scan("invoke-static {v0}, Lexample/Main;->recordMetric(Ljava/lang/String;)V")
        XCTAssertFalse(referenced.unique("recordMetric"))
        var dynamic = UniversalTelemetryMethods.Index(candidates)
        dynamic.scan(source)
        dynamic.scan("invoke-static {v0}, Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;")
        XCTAssertTrue(dynamic.blocked)
        XCTAssertFalse(dynamic.unique("recordMetric"))
        XCTAssertFalse(UniversalTelemetryMethods.eligibleArchive(nil))
    }
}
