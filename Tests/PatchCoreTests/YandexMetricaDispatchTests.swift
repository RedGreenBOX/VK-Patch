import XCTest
@testable import PatchCore

final class YandexMetricaDispatchTests: XCTestCase {
    private let owner = "Lio/appmetrica/analytics/impl/W0;"
    private let reporter = "Lio/appmetrica/analytics/IReporter;"
    private let config = "Lio/appmetrica/analytics/impl/Bd;"
    private let context = "Lio/appmetrica/analytics/impl/E7;->a(Ljava/lang/String;Z)V"

    func testExactCatalogDispatchers() {
        let cases: [(String, String, String, Int, Bool)] = [
            ("a", "Lio/appmetrica/analytics/AdRevenue;", "reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;)V", 2, false),
            ("a", "Lio/appmetrica/analytics/Revenue;", "reportRevenue(Lio/appmetrica/analytics/Revenue;)V", 2, false),
            ("a", "Lio/appmetrica/analytics/coreapi/event/AppMetricaEvent;", "reportEvent(Lio/appmetrica/analytics/coreapi/event/AppMetricaEvent;)V", 2, false),
            ("a", "Lio/appmetrica/analytics/ecommerce/ECommerceEvent;", "reportECommerce(Lio/appmetrica/analytics/ecommerce/ECommerceEvent;)V", 2, false),
            ("a", "Lio/appmetrica/analytics/profile/UserProfile;", "reportUserProfile(Lio/appmetrica/analytics/profile/UserProfile;)V", 2, false),
            ("a", "Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;", "reportError(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V", 4, false),
            ("a", "Ljava/lang/String;Ljava/lang/Throwable;", "reportError(Ljava/lang/String;Ljava/lang/Throwable;)V", 3, false),
            ("a", "Ljava/lang/String;Ljava/util/List;", "reportEvent(Ljava/lang/String;Ljava/util/Map;)V", 3, true),
            ("a", "Ljava/lang/Throwable;", "reportUnhandledException(Ljava/lang/Throwable;)V", 2, false),
            ("a", "Ljava/util/List;", "reportAnr(Ljava/util/Map;)V", 2, true),
            ("b", "Ljava/lang/String;", "reportEvent(Ljava/lang/String;)V", 2, false),
            ("c", "Ljava/lang/String;Ljava/lang/String;", "reportEvent(Ljava/lang/String;Ljava/lang/String;)V", 3, false),
            ("e", "", "sendEventsBuffer()V", 1, false)
        ]
        for (name, args, member, count, list) in cases {
            let target = reporter + "->" + member
            let signature = name + "(" + owner + args + ")V"
            var code = [
                "invoke-virtual {p0}, " + owner + "->i()Lio/appmetrica/analytics/impl/ad;",
                "move-result-object p0",
                "iget-object p0, p0, Lio/appmetrica/analytics/impl/ad;->a:Lio/appmetrica/analytics/impl/hb;"
            ]
            if list {
                let last = "p\(count - 1)"
                code += ["invoke-static {" + last + "}, Lio/appmetrica/analytics/coreutils/internal/collection/CollectionUtils;->getMapFromList(Ljava/util/List;)Ljava/util/Map;", "move-result-object " + last]
            }
            code += ["invoke-interface {" + (0..<count).map { "p\($0)" }.joined(separator: ", ") + "}, " + target, "return-void"]
            XCTAssertTrue(YandexMetricaDispatchStructure.matches(signature: signature, target: target, registers: ".locals 0", code: code))
            let selection: Set<Patch> = [name == "e" ? .yandexMetricaContext : .yandexMetrica]
            let source = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public static " + signature + "\n    .locals 0\n" + code.joined(separator: "\n") + "\n.end method\n"
            XCTAssertEqual(Engine.transformSmali(source, selected: selection, file: "fixture", structuralOnly: true).1.count, 1)
            var changed = code
            changed[2] = "iget-object p0, p1, Lio/appmetrica/analytics/impl/ad;->a:Lio/appmetrica/analytics/impl/hb;"
            XCTAssertFalse(YandexMetricaDispatchStructure.matches(signature: signature, target: target, registers: ".locals 0", code: changed))
            XCTAssertFalse(YandexMetricaDispatchStructure.matches(signature: signature, target: target, registers: ".locals 0", code: code + ["nop"]))
        }
    }

    func testNullableIntentRequiresExactReturnBranch() {
        let body = [
            "invoke-virtual {p0}, " + owner + "->i()Lio/appmetrica/analytics/impl/ad;",
            "move-result-object p0",
            "iget-object p0, p0, Lio/appmetrica/analytics/impl/ad;->b:Lio/appmetrica/analytics/impl/E7;",
            "invoke-virtual {p0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
            "if-eqz p1, :done",
            "invoke-virtual {p1}, Landroid/content/Intent;->getDataString()Ljava/lang/String;",
            "move-result-object p1",
            "const/4 v0, 0x0",
            "invoke-virtual {p0, p1, v0}, " + context,
            ":done", "return-void"
        ]
        for name in ["a", "b"] {
            let signature = name + "(" + owner + "Landroid/content/Intent;)V"
            XCTAssertTrue(YandexMetricaDispatchStructure.matches(signature: signature, target: context, registers: ".locals 1", code: body))
            var changed = body
            changed.remove(at: 9)
            changed.insert(":done", at: 5)
            XCTAssertFalse(YandexMetricaDispatchStructure.matches(signature: signature, target: context, registers: ".locals 1", code: changed))
            let source = ".class public " + owner + "\n.super Ljava/lang/Object;\n.method public static " + signature + "\n    .locals 1\n" + body.joined(separator: "\n") + "\n.end method\n"
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexMetricaContext], file: "fixture", structuralOnly: true).1.count, 1)
            XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexMetrica], file: "fixture", structuralOnly: true).0, source)
            XCTAssertFalse(YandexMetricaDispatchStructure.matches(signature: signature, target: context, registers: ".locals 2", code: body))
            let physical = body.map { $0.replacingOccurrences(of: #"\bp0\b"#, with: "v1", options: .regularExpression).replacingOccurrences(of: #"\bp1\b"#, with: "v2", options: .regularExpression) }
            XCTAssertTrue(YandexMetricaDispatchStructure.matches(signature: signature, target: context, registers: ".registers 3", code: physical))
        }
    }
}
