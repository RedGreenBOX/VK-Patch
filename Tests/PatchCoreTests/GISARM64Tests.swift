import Foundation
import XCTest
@testable import PatchCore
final class GISARM64Tests: XCTestCase {
    private func archive(_ paths: [String]) -> APKArchive {
        APKArchive(entries: Dictionary(uniqueKeysWithValues: paths.map { ($0, APKArchive.Entry(size: 100, crc: 7, method: 0)) }), archiveSize: 400)
    }
    func testExactABIPlanAndVerification() throws {
        let common = ["AndroidManifest.xml", "classes.dex", "resources.arsc", "lib/arm64-v8a/libx.so"]
        let arm32 = "lib/armeabi-v7a/libx.so"
        let original = archive(common + [arm32]), rebuilt = archive(common)
        let removal = try original.arm64Removal()
        XCTAssertEqual(removal, [arm32])
        XCTAssertNoThrow(try original.verifyRebuilt(rebuilt, preserveResources: true, removedARM32: removal))
        XCTAssertThrowsError(try original.verifyRebuilt(rebuilt, preserveResources: true))
        XCTAssertThrowsError(try original.verifyRebuilt(original, preserveResources: true, removedARM32: removal))
        XCTAssertThrowsError(try original.verifyRebuilt(archive(Array(common.dropLast())), preserveResources: true, removedARM32: removal))
        XCTAssertThrowsError(try archive(common + ["lib/armeabi-v7a/liby.so"]).arm64Removal())
        XCTAssertThrowsError(try archive(common + [arm32, "lib/x86/libx.so"]).arm64Removal())
    }
    func testHuaweiExactDelegateGuard() {
        let input = """
        .class public Lcom/huawei/hms/hatool/HmsHiAnalyticsUtils;
        .super Ljava/lang/Object;
        .method public static onReport()V
            .registers 0
            invoke-static {}, Lcom/huawei/hms/hatool/a;->c()V
            return-void
        .end method
        """
        let (output, hits) = Engine.transformSmali(input, selected: [.gisHuaweiAnalytics], file: "huawei", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertFalse(output.contains("invoke-static"))
        XCTAssertEqual(Engine.transformSmali(input.replacingOccurrences(of: "->c()", with: "->d()"), selected: [.gisHuaweiAnalytics], file: "huawei", structuralOnly: true).1.count, 0)
    }
}
