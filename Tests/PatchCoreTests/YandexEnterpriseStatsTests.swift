import XCTest
@testable import PatchCore

final class YandexEnterpriseStatsTests: XCTestCase {
    private let prefix = [
        "invoke-virtual {v11, v7}, Landroid/app/admin/DevicePolicyManager;->isProfileOwnerApp(Ljava/lang/String;)Z",
        "invoke-virtual {v11, v7}, Landroid/app/admin/DevicePolicyManager;->isDeviceOwnerApp(Ljava/lang/String;)Z",
        "invoke-virtual {v4, v3}, Landroid/content/pm/PackageManager;->getInstalledPackages(I)Ljava/util/List;",
        "invoke-virtual {v11, v8}, Landroid/app/admin/DevicePolicyManager;->isProfileOwnerApp(Ljava/lang/String;)Z",
        "invoke-virtual {v11, v7}, Landroid/app/admin/DevicePolicyManager;->isDeviceOwnerApp(Ljava/lang/String;)Z"
    ]

    func testOnlyHistogramCallsChange() throws {
        let p = YandexEnterpriseStatsProfile.self
        let body = prefix + p.tail
        var expected = body
        expected[prefix.count + 4] = "    nop"
        expected[prefix.count + 6] = "    nop"
        XCTAssertEqual(p.transform(registers: ".registers 12", code: body), expected)
        XCTAssertNil(p.transform(registers: ".registers 12", code: expected))
        XCTAssertNil(p.transform(registers: ".locals 10", code: body))
        let alias = body.map { $0.replacingOccurrences(of: "v11", with: "p0") }
        XCTAssertNotNil(p.transform(registers: ".locals 11", code: alias))
        var changed = body
        changed[prefix.count + 5] = "const-string v11, \"OtherMetric\""
        XCTAssertNil(p.transform(registers: ".locals 11", code: changed))
        var branch = body
        branch.insert(":unexpected", at: prefix.count + 4)
        XCTAssertNil(p.transform(registers: ".locals 11", code: branch))
        XCTAssertNil(p.transform(registers: ".locals 11", code: Array(body.dropFirst())))
    }

    func testCategoryIsolation() {
        let profile = ApplicationProfile.yandexBrowser
        XCTAssertTrue(profile.patches.contains(.yandexEnterpriseStats))
        XCTAssertFalse(profile.recommended.contains(.yandexEnterpriseStats))
        for other in ApplicationProfile.allCases where other != .yandexBrowser {
            XCTAssertFalse(other.patches.contains(.yandexEnterpriseStats))
        }
        XCTAssertEqual(YandexEnterpriseStatsProfile.rules.count, 1)
    }
}
