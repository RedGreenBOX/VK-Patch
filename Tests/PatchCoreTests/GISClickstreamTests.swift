import Foundation
import XCTest
@testable import PatchCore
final class GISClickstreamTests: XCTestCase {
    func testStartRequiresOriginalRefusalAndExactSDKCalls() {
        let rule = GIS282010641Profile.rules.first { $0.patch == .gisClickstreamInit && $0.signature.hasPrefix("start(") }!
        guard case let .gisReturn(isStatic, calls, literals, result) = rule.action else { return XCTFail("wrong action") }
        XCTAssertTrue(isStatic)
        let instructions = calls.map { "invoke-static {}, " + $0 } + literals.map { "const-string v0, \"" + $0 + "\"" } + ["const/4 v2, 0x0", "return-object v2"]
        XCTAssertNotNil(GIS282010641Profile.replacement(rule: rule, instructions: instructions, calls: calls, literals: literals, result: result))
        XCTAssertNil(GIS282010641Profile.replacement(rule: rule, instructions: Array(instructions.dropLast()), calls: calls, literals: literals, result: result))
        XCTAssertNil(GIS282010641Profile.replacement(rule: rule, instructions: Array(instructions.dropFirst()), calls: calls, literals: literals, result: result))
    }
    func testDedicatedEventsAndDeviceStatsDoNotAffectOtherProfiles() {
        for rule in GIS282010641Profile.rules.filter({ [.gisClickstream, .gisClickstreamInit, .gisDeviceStats].contains($0.patch) }) {
            guard case let .guardedNoReport(isStatic, calls) = rule.action else { continue }
            let input = ".class public " + rule.owner + "\n.super Ljava/lang/Object;\n.method public " + (isStatic ? "static " : "") + rule.signature + "\n    .locals 10\n" + calls.map { "    invoke-virtual {v0}, " + $0 }.joined(separator: "\n") + "\n    return-void\n.end method\n"
            XCTAssertEqual(Engine.transformSmali(input, selected: [rule.patch], file: "fixture", structuralOnly: true).1.count, 1, rule.id)
            let wrong = input.replacingOccurrences(of: calls[0], with: "Ljava/lang/Object;->toString()Ljava/lang/String;")
            XCTAssertEqual(Engine.transformSmali(wrong, selected: [rule.patch], file: "fixture", structuralOnly: true).1.count, 0, rule.id)
            XCTAssertEqual(Engine.transformSmali(input, selected: Set(ApplicationProfile.vk.patches), file: "fixture", structuralOnly: true).1.count, 0)
        }
        XCTAssertFalse(ApplicationProfile.gis.recommended.contains(.gisClickstreamInit))
        XCTAssertEqual(CompatibilityCatalog.expected(.gisClickstream).count, 2)
    }
}
