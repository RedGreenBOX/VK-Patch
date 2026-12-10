import Foundation
import XCTest
@testable import PatchCore

final class GPUDEXInventoryTests: XCTestCase {
    func testEveryMarkerHasExactFourByteFragment() {
        for marker in GPUDEXInventory.markers {
            XCTAssertEqual(marker.fragment.utf8.count,4)
            XCTAssertTrue(marker.literal.contains(marker.fragment))
        }
        XCTAssertLessThanOrEqual(GPUDEXInventory.markers.count,32)
    }

    func testPrefixFalsePositivesAreNotReportedAndCPUFallbackMatches() {
        let marker = GPUDEXInventory.markers[0]
        let real = Data(("prefix " + marker.literal + "AdView; tail").utf8)
        XCTAssertEqual(GPUDEXInventory.confirmed(real, mask:1),[marker.literal])
        XCTAssertEqual(GPUDEXInventory.confirmed(real, mask:nil),[marker.literal])
        XCTAssertTrue(GPUDEXInventory.confirmed(Data(marker.fragment.utf8),mask:1).isEmpty)
        XCTAssertTrue(GPUDEXInventory.confirmed(real,mask:0).isEmpty)
    }

    func testSmallOrOversizedDEXNeverInvokesGPU() {
        let inventory = GPUDEXInventory(expected:2,log:{ _ in })
        XCTAssertFalse(inventory.eligible(1))
        XCTAssertFalse(inventory.eligible(UInt64(GPUDEXInventory.maxPartition)+1))
        XCTAssertEqual(inventory.result.expected,2)
        XCTAssertTrue(inventory.result.partitions.isEmpty)
        XCTAssertNotNil(inventory.result.reason)
    }

    func testDiagnosticDoesNotChangePublicationAndRoundTrips() throws {
        var report = Report(package:"unknown.test",analysisOnly:true,selected:[],hits:[],
            scannedFiles:0,skippedFiles:0,versionName:nil,versionCode:nil,candidates:[],compatibility:[],strict:true)
        let before = report.canApply
        report.gpuDEXAudit = .init(expected:1,partitions:[.init(name:"classes.dex",bytes:100,backend:"GPU",markers:["Lcom/example/"])],reason:nil)
        XCTAssertEqual(report.canApply,before)
        XCTAssertFalse(report.canPublish)
        let decoded = try JSONDecoder().decode(Report.self,from:JSONEncoder().encode(report))
        XCTAssertEqual(decoded.gpuDEXAudit?.partitions.first?.backend,"GPU")
        XCTAssertTrue(decoded.diagnosticLines.contains { $0.contains("GPU-инвентаризация") })
    }
}
