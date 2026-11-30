import Foundation
import XCTest
@testable import PatchCore
final class GISAssistantTests: XCTestCase {
    func testAnalyticsGuardRequiresOriginalDisablePath() {
        let input = """
        .class public Lru/dublgis/statistic/AnalyticsTracker;
        .super Ljava/lang/Object;
        .method private static enabled(Landroid/content/Context;)Z
            .registers 3
            const-string v0, "--gadisable"
            invoke-static {p0, v0}, Lru/dublgis/qsdk/V4options;->contains(Landroid/content/Context;Ljava/lang/String;)Z
            move-result v0
            invoke-static {p0}, Lru/dublgis/qsdk/Jurisdiction;->anonymize(Landroid/content/Context;)Z
            move-result v0
            const/4 v2, 0x0
            return v2
        .end method
        """
        let (output, hits) = Engine.transformSmali(input, selected: [.gisAnalyticsMaster], file: "analytics", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("return v0"))
        XCTAssertFalse(output.contains("V4options;->contains"))
        XCTAssertEqual(Engine.transformSmali(input.replacingOccurrences(of: "--gadisable", with: "--other"), selected: [.gisAnalyticsMaster], file: "analytics", structuralOnly: true).1.count, 0)
    }
    func testAssistantLaunchRequiresExactFailurePath() {
        let input = """
        .class public Lru/dublgis/ai/agent/AgentBridge;
        .super Ljava/lang/Object;
        .method public final launchAssistant(Ljava/lang/String;Ljava/lang/String;)Z
            .locals 3
            invoke-virtual {v0}, Ljava/util/concurrent/atomic/AtomicReference;->get()Ljava/lang/Object;
            move-result-object v0
            invoke-direct {p0}, Lru/dublgis/ai/agent/AgentBridge;->getAgent()Lru/dublgis/ai/agent/api/IAgent;
            move-result-object v1
            invoke-interface {v1, p1, p2}, Lru/dublgis/ai/agent/api/IAgent;->launch(Ljava/lang/String;Ljava/lang/String;)V
            const-string v0, "Failed to launch assistant"
            const/4 v2, 0x0
            return v2
        .end method
        """
        let (output, hits) = Engine.transformSmali(input, selected: [.gisAssistant], file: "assistant", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("const/4 v0, 0x0"))
        XCTAssertFalse(output.contains("IAgent;->launch"))
        XCTAssertEqual(Engine.transformSmali(input.replacingOccurrences(of: "return v2", with: "return v1"), selected: [.gisAssistant], file: "assistant", structuralOnly: true).1.count, 0)
        XCTAssertEqual(Engine.transformSmali(input, selected: [.gisAnalyticsMaster], file: "assistant", structuralOnly: true).1.count, 0)
        XCTAssertFalse(ApplicationProfile.gis.recommended.contains(.gisAssistant))
    }
}
