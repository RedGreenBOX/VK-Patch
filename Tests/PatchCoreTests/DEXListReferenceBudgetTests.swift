import Foundation
import XCTest
@testable import PatchCore

final class DEXListReferenceBudgetTests: XCTestCase {
    func testPolicyRequiresExistingZeroArgumentConstructorAndNearFullPool() {
        typealias E = DEXListReferenceBudget.Evidence
        XCTAssertTrue(E(methodCount: 65_536, hasEmptyList: false, hasArrayListInit: true).preferExistingArrayList)
        XCTAssertFalse(E(methodCount: 65_536, hasEmptyList: true, hasArrayListInit: true).preferExistingArrayList)
        XCTAssertFalse(E(methodCount: 65_536, hasEmptyList: false, hasArrayListInit: false).preferExistingArrayList)
        XCTAssertFalse(E(methodCount: 65_000, hasEmptyList: false, hasArrayListInit: true).preferExistingArrayList)
        XCTAssertNil(DEXListReferenceBudget.inspect(Data()))
        XCTAssertNil(DEXListReferenceBudget.inspect(Data(repeating: 0, count: 112)))
    }

    func testExactGetterUsesExistingReferenceOnlyInSelectedPartition() {
        let owner = "Lcom/vk/api/generated/video/dto/VideoAdsDto;"
        let input = [
            ".class public final " + owner,
            ".super Ljava/lang/Object;",
            ".method public a()Ljava/util/List;",
            "    .locals 1",
            "    iget-object v0, p0, " + owner + "->sections:Ljava/util/List;",
            "    return-object v0",
            ".end method"
        ].joined(separator: "\n")
        let plan = Engine.ScanPlan(selected: [.video], structuralOnly: true,
                                   referenceNeutralListDirectories: ["smali"])
        let (primary,hits) = Engine.transformSmali(input, selected: [.video], file: "smali/VideoAdsDto.smali",
            availableClasses: nil, structuralOnly: true, plan: plan)
        let (other,otherHits) = Engine.transformSmali(input, selected: [.video], file: "smali_classes2/VideoAdsDto.smali",
            availableClasses: nil, structuralOnly: true, plan: plan)
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(otherHits.count, 1)
        XCTAssertEqual(hits.first?.ruleID, otherHits.first?.ruleID)
        XCTAssertTrue(primary.contains("Ljava/util/ArrayList;-><init>()V"))
        XCTAssertFalse(primary.contains("Ljava/util/Collections;->emptyList()"))
        XCTAssertTrue(other.contains("Ljava/util/Collections;->emptyList()Ljava/util/List;"))
    }
}
