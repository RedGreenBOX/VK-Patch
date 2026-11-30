import Foundation
import XCTest
@testable import PatchCore
final class GISCrashTests: XCTestCase {
    private let core = """
    .class public final Lf43;
    .super Ljava/lang/Object;
    .method public final d(Ljava/lang/Boolean;)V
        .registers 5
        iget-object v0, p0, Lf43;->b:Ldd3;
        iput-object p1, v0, Ldd3;->h:Ljava/lang/Object;
        invoke-virtual {v0, v1}, Ldd3;->h(Landroid/content/Context;)Ljava/lang/Boolean;
        invoke-virtual {p1}, Ljava/lang/Boolean;->booleanValue()Z
        const-string v1, "firebase_crashlytics_collection_enabled"
        invoke-interface {v0, v1, v2}, Landroid/content/SharedPreferences$Editor;->putBoolean(Ljava/lang/String;Z)Landroid/content/SharedPreferences$Editor;
        invoke-interface {v0, v1}, Landroid/content/SharedPreferences$Editor;->remove(Ljava/lang/String;)Landroid/content/SharedPreferences$Editor;
        invoke-interface {v0}, Landroid/content/SharedPreferences$Editor;->apply()V
        invoke-virtual {v0}, Ldd3;->i()Z
        invoke-virtual {v0, v1}, Lcom/google/android/gms/tasks/TaskCompletionSource;->trySetResult(Ljava/lang/Object;)Z
        return-void
    .end method
    """
    func testForceCollectionFalsePreservesOriginalCode() {
        let (output, hits) = Engine.transformSmali(core, selected: [.gisCrashlytics], file: "crash", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("sget-object p1, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;"))
        XCTAssertTrue(output.contains("->trySetResult"))
        XCTAssertTrue(output.contains("->putBoolean"))
        XCTAssertEqual(Engine.transformSmali(core.replacingOccurrences(of: "firebase_crashlytics_collection_enabled", with: "other"), selected: [.gisCrashlytics], file: "crash", structuralOnly: true).1.count, 0)
        XCTAssertEqual(Engine.transformSmali(core.replacingOccurrences(of: ".registers 5", with: ".registers 6"), selected: [.gisCrashlytics], file: "crash", structuralOnly: true).1.count, 0)
        XCTAssertEqual(Engine.transformSmali(core, selected: [.telemetry], file: "crash", structuralOnly: true).1.count, 0)
    }
    func testNativeSessionGuardAndIsolation() {
        let rule = GIS282010641Profile.rules.first { $0.patch == .gisNativeCrashlytics }!
        guard case let .guardedNoReport(isStatic, calls) = rule.action else { return XCTFail("wrong action") }
        XCTAssertFalse(isStatic)
        let input = ".class public " + rule.owner + "\n.super Ljava/lang/Object;\n.method public final " + rule.signature + "\n    .locals 10\n" + calls.map { "    invoke-virtual {v0}, " + $0 }.joined(separator: "\n") + "\n    return-void\n.end method\n"
        XCTAssertEqual(Engine.transformSmali(input, selected: [.gisNativeCrashlytics], file: "ndk", structuralOnly: true).1.count, 1)
        XCTAssertEqual(Engine.transformSmali(input.replacingOccurrences(of: "JniNativeApi;->b(", with: "JniNativeApi;->c("), selected: [.gisNativeCrashlytics], file: "ndk", structuralOnly: true).1.count, 0)
        XCTAssertFalse(ApplicationProfile.gis.recommended.contains(.gisNativeCrashlytics))
        XCTAssertFalse(ApplicationProfile.vk.patches.contains(.gisNativeCrashlytics))
    }
}
