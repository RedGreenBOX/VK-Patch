import Foundation
import XCTest
@testable import PatchCore
final class GISProfileTests: XCTestCase {
    func testProfilesRemainIndependent() throws {
        try RuleCatalog.validate()
        XCTAssertEqual(ApplicationProfile.gis.patches.count, 16)
        XCTAssertEqual(ApplicationProfile.gis.patches.reduce(0) { $0 + CompatibilityCatalog.expected($1).count }, 40)
        XCTAssertEqual(ApplicationProfile.vk.patches.count, 33)
        XCTAssertTrue(Set([Patch.vkRecommendations, .vkSmartFeed, .vkOldDesign, .vkNewDesign]).isSubset(of: Set(ApplicationProfile.vk.patches)))
        XCTAssertEqual(ApplicationProfile.video.patches.count, 20)
        XCTAssertEqual(Set(ApplicationProfile.vk.patches).intersection(ApplicationProfile.gis.patches), [.manifestPrivacy, .deviceData, .installedApps])
        XCTAssertEqual(Set(ApplicationProfile.video.patches).intersection(ApplicationProfile.gis.patches), [.manifestPrivacy, .deviceData, .installedApps])
        XCTAssertTrue(APKIdentity(package: ApplicationProfile.gis.rawValue, versionName: "7.32.0.641.22", versionCode: "282010641", isSplit: false).knownBuild)
    }
    func testGuardedTracerAndProvider() {
        let tracer = """
        .class public Lru/dublgis/dgismobile/TracerApplicationManifest;
        .super Ljava/lang/Object;
        .method public isDisabled()Z
            .registers 1
            const/4 p0, 0x0
            return p0
        .end method
        """
        let (output, hits) = Engine.transformSmali(tracer, selected: [.gisTracer], file: "tracer", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("const/4 v0, 0x1"))
        XCTAssertEqual(Engine.transformSmali(tracer.replacingOccurrences(of: "0x0", with: "0x1"), selected: [.gisTracer], file: "tracer", structuralOnly: true).1.count, 0)
        let provider = """
        .class public Lru/dublgis/statistic/providers/ClickstreamProvider;
        .super Ljava/lang/Object;
        .method public trackTechEvent(Ljava/lang/String;Ljava/util/Map;)V
            .locals 1
            invoke-direct {v0, p1, p2, v0}, Lvg2;-><init>(Ljava/lang/String;Ljava/util/HashMap;I)V
            invoke-direct {p0, v0}, Lru/dublgis/statistic/providers/ClickstreamProvider;->enqueue(Ljava/lang/Runnable;)V
            return-void
        .end method
        """
        XCTAssertEqual(Engine.transformSmali(provider, selected: [.gisClickstream], file: "cs", structuralOnly: true).1.count, 1)
        XCTAssertEqual(Engine.transformSmali(provider.replacingOccurrences(of: "->enqueue", with: "->other"), selected: [.gisClickstream], file: "cs", structuralOnly: true).1.count, 0)
    }
    func testNullFallbackRequiresExactCallsAndOriginalNull() {
        let rule = GIS282010641Profile.rules.first { $0.signature.hasPrefix("getAppsFlyerUID(") }!
        let call = "Lcom/appsflyer/AppsFlyerLib;->getAppsFlyerUID(Landroid/content/Context;)Ljava/lang/String;"
        let input = ["invoke-virtual {v0, p0}, " + call, "const-string v0, \"No instance, won't get UID\"", "const/4 v2, 0x0", "return-object v2"]
        XCTAssertNotNil(GIS282010641Profile.replacement(rule: rule, instructions: input, calls: [call], literals: ["No instance, won't get UID"], result: "null"))
        XCTAssertNil(GIS282010641Profile.replacement(rule: rule, instructions: Array(input.dropLast()), calls: [call], literals: ["No instance, won't get UID"], result: "null"))
    }
}
