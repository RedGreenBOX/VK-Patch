import XCTest
@testable import PatchCore

final class YandexHardwareAnalyticsTests: XCTestCase {
    // Exact original battery collector, with symbolic branch labels.
    private let battery = """
    sget v0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    add-int/lit8 v0, v0, 0x37
    rem-int/lit16 v1, v0, 0x80
    sput v1, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    rem-int/lit8 v0, v0, 0x2
    iget-object v1, p0, Lcom/appsflyer/internal/AFg1kSDK;->unregisterClient:Lcom/appsflyer/internal/AFg1rSDK;
    iget-object p0, p0, Lcom/appsflyer/internal/AFg1kSDK;->d:Landroid/content/Context;
    const-string v2, "batteryLevel"
    if-nez v0, :other
    invoke-interface {v1, p0}, Lcom/appsflyer/internal/AFg1rSDK;->AFKeystoreWrapper(Landroid/content/Context;)Lcom/appsflyer/internal/AFg1rSDK$AFa1ySDK;
    move-result-object p0
    iget p0, p0, Lcom/appsflyer/internal/AFg1rSDK$AFa1ySDK;->AFLogger:F
    invoke-static {p0}, Ljava/lang/String;->valueOf(F)Ljava/lang/String;
    move-result-object p0
    invoke-interface {p1, v2, p0}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    sget p0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
    add-int/lit8 p0, p0, 0x25
    rem-int/lit16 p1, p0, 0x80
    sput p1, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
    rem-int/lit8 p0, p0, 0x2
    if-nez p0, :done
    const/16 p0, 0x33
    div-int/lit8 p0, p0, 0x0
    :done
    return-void
    :other
    invoke-interface {v1, p0}, Lcom/appsflyer/internal/AFg1rSDK;->AFKeystoreWrapper(Landroid/content/Context;)Lcom/appsflyer/internal/AFg1rSDK$AFa1ySDK;
    move-result-object p0
    iget p0, p0, Lcom/appsflyer/internal/AFg1rSDK$AFa1ySDK;->AFLogger:F
    invoke-static {p0}, Ljava/lang/String;->valueOf(F)Ljava/lang/String;
    move-result-object p0
    invoke-interface {p1, v2, p0}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    const/4 p0, 0x0
    throw p0
    """

    func testBatteryPreservesBothBranchesAndCounters() throws {
        let p = YandexHardwareAnalyticsProfile.self
        let code = battery.components(separatedBy: "\n")
        XCTAssertTrue(YandexCollectionStructure.matches(code, method: .battery))
        let wrongCounter = battery.replacingOccurrences(of: "0x37", with: "0x36")
        XCTAssertNil(p.transform(signature: p.battery, isStatic: false, registers: ".locals 3", code: wrongCounter.components(separatedBy: "\n")))
        let wrongReceiver = battery.replacingOccurrences(of: "iget-object v1, p0,", with: "iget-object v1, p1,")
        XCTAssertNil(p.transform(signature: p.battery, isStatic: false, registers: ".locals 3", code: wrongReceiver.components(separatedBy: "\n")))
        let patched = try XCTUnwrap(p.transform(signature: p.battery, isStatic: false, registers: ".locals 3", code: code))
        XCTAssertEqual(patched.filter { $0 == "    nop" }.count, 12)
        XCTAssertFalse(patched.contains(where: { $0.contains("->put(") || $0.contains("->AFLogger:F") }))
        XCTAssertTrue(patched.contains("if-nez v0, :other"))
        XCTAssertTrue(patched.contains("sput p1, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I"))
        XCTAssertNil(p.transform(signature: p.battery, isStatic: false, registers: ".locals 3", code: patched))
        XCTAssertNil(p.transform(signature: p.battery, isStatic: true, registers: ".locals 3", code: code))
        let changed = battery.replacingOccurrences(of: "if-nez v0, :other", with: "if-nez v0, :done")
        XCTAssertNil(p.transform(signature: p.battery, isStatic: false, registers: ".locals 3", code: changed.components(separatedBy: "\n")))
        let source = ".class public " + p.owner + "\n.super Ljava/lang/Object;\n.method private final " + p.battery + "\n    .locals 3\n" + battery + "\n.end method\n"
        let (output, hits) = Engine.transformSmali(source, selected: [.yandexAppsFlyerPrivacy], file: "fixture", structuralOnly: true)
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(output.contains("    nop"))
        XCTAssertEqual(Engine.transformSmali(source, selected: [.yandexExplicitIdentifiers], file: "fixture", structuralOnly: true).0, source)
    }

    func testBuildPreservesSDKVersion() throws {
        let p = YandexHardwareAnalyticsProfile.self
        // Prefix transcribed from the DEX, with only the obfuscated string
        // represented by a placeholder; the rule does not inspect its value.
        let prefix = """
        sget v0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I
        add-int/lit8 v0, v0, 0x39
        rem-int/lit16 v0, v0, 0x80
        sput v0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I
        const/16 v0, 0xb5
        const/4 v1, 0x4
        const/16 v2, 0xf
        const/4 v3, 0x5
        filled-new-array {v2, v3, v0, v1}, [I
        move-result-object v0
        const/4 v1, 0x1
        new-array v2, v1, [Ljava/lang/Object;
        const-string v3, "obfuscated"
        invoke-static {v1, v3, v0, v2}, Lcom/appsflyer/internal/AFg1kSDK;->a(ZLjava/lang/String;[I[Ljava/lang/Object;)V
        const/4 v0, 0x0
        aget-object v0, v2, v0
        check-cast v0, Ljava/lang/String;
        invoke-virtual {v0}, Ljava/lang/String;->intern()Ljava/lang/String;
        move-result-object v0
        """.components(separatedBy: "\n")
        let put = "invoke-interface {p0, v0, v1}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
        func block(_ key: String, _ field: String) -> [String] {
            ["const-string v0, \"" + key + "\"", "sget-object v1, Landroid/os/Build;->" + field + ":Ljava/lang/String;", put]
        }
        let sdk = [
            "sget v0, Landroid/os/Build$VERSION;->SDK_INT:I",
            "invoke-static {v0}, Ljava/lang/String;->valueOf(I)Ljava/lang/String;",
            "move-result-object v0", "const-string v1, \"sdk\"",
            "invoke-interface {p0, v1, v0}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
        ]
        var code: [String] = prefix
        code.append(contentsOf: ["sget-object v1, Landroid/os/Build;->BRAND:Ljava/lang/String;", put])
        code.append(contentsOf: block("device", "DEVICE"))
        code.append(contentsOf: block("product", "PRODUCT"))
        code.append(contentsOf: sdk)
        code.append(contentsOf: block("model", "MODEL"))
        code.append(contentsOf: block("deviceType", "TYPE"))
        code.append(contentsOf: [
                "sget p0, Lcom/appsflyer/internal/AFg1kSDK;->getLevel:I",
                "add-int/lit8 p0, p0, 0x1f", "rem-int/lit16 p0, p0, 0x80",
                "sput p0, Lcom/appsflyer/internal/AFg1kSDK;->AppsFlyerLib:I", "return-void"
            ])
        XCTAssertTrue(YandexCollectionStructure.matches(code, method: .build))
        var wrong = code
        wrong[4] = "const/16 v0, 0xb6"
        XCTAssertNil(p.transform(signature: p.build, isStatic: true, registers: ".registers 5", code: wrong))
        wrong = code
        wrong[13] = wrong[13].replacingOccurrences(of: "{v1, v3, v0, v2}", with: "{v1, v2, v0, v3}")
        XCTAssertNil(p.transform(signature: p.build, isStatic: true, registers: ".registers 5", code: wrong))
        let patched = try XCTUnwrap(p.transform(signature: p.build, isStatic: true, registers: ".registers 5", code: code))
        XCTAssertEqual(patched.filter { $0 == "    nop" }.count, 14)
        XCTAssertEqual(patched.filter { $0.contains("->put(") }.count, 1)
        XCTAssertTrue(patched.contains(sdk[0]))
        XCTAssertTrue(patched.contains(sdk[4]))
        XCTAssertNil(p.transform(signature: p.build, isStatic: true, registers: ".registers 5", code: patched))
        var changed = code
        let index = try XCTUnwrap(changed.firstIndex(of: "const-string v0, \"model\""))
        changed[index] = "const-string v0, \"different\""
        XCTAssertNil(p.transform(signature: p.build, isStatic: true, registers: ".registers 5", code: changed))
    }
}
