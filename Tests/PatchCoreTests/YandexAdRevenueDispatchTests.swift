import XCTest
@testable import PatchCore

final class YandexAdRevenueDispatchTests: XCTestCase {
    func testExactDispatchersAndCategoryIsolation() throws {
        let p = YandexAdRevenueDispatchProfile.self
        XCTAssertEqual(p.rules.count, 5)
        for t in p.targets {
            let body = t.expected
            let registers = ".registers \(t.locals + t.parameters)"
            func apply(_ code: [String], _ reg: String) -> [String]? {
                p.transform(owner: t.owner, signature: t.signature, registers: reg, code: code)
            }
            var expected = body
            expected[expected.count - 2] = "    nop"
            XCTAssertEqual(apply(body, registers), expected)
            XCTAssertNil(apply(expected, registers))
            XCTAssertNil(apply(body, ".registers \(t.locals + t.parameters + 1)"))
            XCTAssertNil(apply(body + ["nop"], registers))
            XCTAssertNil(apply([":unexpected"] + body, registers))
            XCTAssertNil(apply([".catchall {:a .. :b} :c"] + body, registers))
            let alias = body.map { line -> String in
                var line = line
                for i in 0..<t.parameters {
                    line = line.replacingOccurrences(of: #"(?<=[{ ,])v"# + String(t.locals + i) + #"(?=\s*[,}]|$)"#, with: "p" + String(i), options: .regularExpression)
                }
                return line
            }
            XCTAssertNotNil(apply(alias, ".locals \(t.locals)"))
            XCTAssertNotNil(apply([".line 1"] + body, registers))
            let changed = body.map { $0.replacingOccurrences(of: "->reportAdRevenue(", with: "->other(") }
            XCTAssertNil(apply(changed, registers))
            let source = ".class public " + t.owner + "\n.super Ljava/lang/Object;\n.method public " + t.signature + "\n    " + registers + "\n" + body.joined(separator: "\n") + "\n.end method\n"
            let (output, hits) = Engine.transformSmali(source, selected: [.yandexMetrica], file: "fixture", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertFalse(output.contains("->reportAdRevenue("))
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexPushAnalytics], file: "fixture", structuralOnly: true).0, source)
        }
    }
}
