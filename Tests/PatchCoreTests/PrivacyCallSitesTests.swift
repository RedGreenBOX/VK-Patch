import Foundation
import XCTest
@testable import PatchCore

final class PrivacyCallSitesTests: XCTestCase {
    let source = """
    .class public Lcom/my/tracker/Example;
    .super Ljava/lang/Object;
    .method public collect(Landroid/content/pm/PackageManager;Landroid/content/ContentResolver;)V
        .locals 3
        const/4 v0, 0x0
        invoke-virtual {p1, v0}, Landroid/content/pm/PackageManager;->getInstalledApplications(I)Ljava/util/List;
        .line 2
        move-result-object v1
        const-string v0, "android_id"
        invoke-static {p2, v0}, Landroid/provider/Settings$Secure;->getString(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;
        move-result-object v2
        const-string v0, "accessibility_enabled"
        invoke-static {p2, v0}, Landroid/provider/Settings$Secure;->getString(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;
        move-result-object v2
        sget-object v0, Landroid/os/Build;->MODEL:Ljava/lang/String;
        invoke-virtual {p1, v2, v0}, Landroid/content/pm/PackageManager;->getPackageInfo(Ljava/lang/String;I)Landroid/content/pm/PackageInfo;
        move-result-object v1
        return-void
    .end method
    """

    func testBulkInventoryAndDeviceDataKeepTargetedQueries() {
        let selection: Set<Patch> = [.installedApps, .deviceData]
        let (patched, hits) = Engine.transformSmali(source, selected: selection, file: "x.smali")
        XCTAssertEqual(hits.filter { $0.ruleID != nil }.count, 3)
        XCTAssertEqual(hits.filter { $0.ruleID == nil }.count, 1)
        XCTAssertTrue(patched.contains("invoke-direct/range {v1 .. v1}, Ljava/util/ArrayList;-><init>()V"))
        XCTAssertTrue(patched.contains("const-string/jumbo v2, \"\""))
        XCTAssertTrue(patched.contains("getPackageInfo("))
        XCTAssertTrue(patched.contains("\"accessibility_enabled\""))
        XCTAssertFalse(patched.contains("getInstalledApplications("))
        XCTAssertEqual(Engine.transformSmali(patched, selected: selection, file: "x.smali").0, patched)
        for patch in selection {
            let only = Engine.transformSmali(source, selected: [patch], file: "x.smali", structuralOnly: true).1
            XCTAssertEqual(only, hits.filter { $0.patch == patch && $0.ruleID != nil })
        }
    }

    func testUnclassifiedDeviceReadsAreCandidates() {
        let source = source.replacingOccurrences(of: "com/my/tracker", with: "com/example")
        let (patched, hits) = Engine.transformSmali(source, selected: [.deviceData], file: "x.smali")
        XCTAssertEqual(patched, source)
        XCTAssertEqual(hits.count, 2)
        XCTAssertTrue(hits.allSatisfy { $0.ruleID == nil })
    }

    func testMultipleInventorySitesAreIndependentRules() throws {
        for profile in ApplicationProfile.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let smali = root.appendingPathComponent("smali")
            try FileManager.default.createDirectory(at: smali, withIntermediateDirectories: true)
            let manifest = "<manifest package=\"\(profile.rawValue)\"><application/></manifest>"
            try manifest.write(to: root.appendingPathComponent("AndroidManifest.xml"), atomically: true, encoding: .utf8)
            let code = source.replacingOccurrences(of: "    .line 2", with: """
                move-result-object v1
                invoke-virtual {p1, v0}, Landroid/content/pm/PackageManager;->getInstalledPackages(I)Ljava/util/List;
            """)
            let file = smali.appendingPathComponent("Example.smali")
            try code.write(to: file, atomically: true, encoding: .utf8)
            let selected: Set<Patch> = [.installedApps, .deviceData]
            let unsupported: Set<ApplicationProfile> = [.maxMessenger, .yandexBrowser]
            XCTAssertEqual(selected.isSubset(of: Set(profile.patches)), !unsupported.contains(profile))
            if unsupported.contains(profile) {
                XCTAssertThrowsError(try Engine.inspect(root: root, selected: selected, analysisOnly: true))
                XCTAssertThrowsError(try Engine.inspect(root: root, selected: selected, analysisOnly: false))
                XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), code)
                continue
            }
            let preview = try Engine.inspect(root: root, selected: selected, analysisOnly: true)
            XCTAssertTrue(preview.canApply)
            XCTAssertEqual(preview.compatibility.first(where: { $0.patch == .installedApps })?.matched, 2)
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), code)
            let report = try Engine.inspect(root: root, selected: selected, analysisOnly: false)
            XCTAssertTrue(report.canPublish)
            let output = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(output.contains("->getInstalled"))
            XCTAssertTrue(output.contains("->getPackageInfo"))
        }
    }
}
