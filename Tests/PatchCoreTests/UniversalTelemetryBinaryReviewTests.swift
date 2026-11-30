import Foundation
import XCTest
@testable import PatchCore
final class UniversalTelemetryBinaryReviewTests:XCTestCase {
    func testNamesAndEncodings() {
        let names = UniversalTelemetryBinaryReview.Names(["recordMetric","send_metric"])
        var data = Data("recordMetric\0Java_example_Main_send_1metric__I\0notrecordMetric\0".utf8)
        data.append(contentsOf:[0])
        for unit in "recordMetric".utf16 {
            data.append(UInt8(unit&255)); data.append(UInt8(unit>>8))
        }
        var budget = 100
        let hits = UniversalTelemetryBinaryReview.inspect(data,names:names,budget:&budget) ?? []
        XCTAssertTrue(hits.contains{ $0.method == "recordMetric" && $0.encoding == "ASCII" })
        XCTAssertTrue(hits.contains{ $0.method == "recordMetric" && $0.encoding == "UTF-16LE" })
        XCTAssertTrue(hits.contains{ $0.method == "send_metric" && $0.kind == "кандидат JNI-имени" })
        XCTAssertEqual(Set(hits.map(\.method)),["recordMetric","send_metric"])
    }
    func testBudgetAndNoSubstring() {
        let names = UniversalTelemetryBinaryReview.Names(["recordMetric"])
        var budget = 100
        XCTAssertEqual(UniversalTelemetryBinaryReview.inspect(Data("notrecordMetric".utf8),names:names,budget:&budget)?.count,0)
        budget = 0
        XCTAssertNil(UniversalTelemetryBinaryReview.inspect(Data("recordMetric".utf8),names:names,budget:&budget))
    }
}
