import Foundation

/// Remove touch payloads from the SDK's own copied event map, never from
/// the caller's map. Retain the event, request listener and queue contract.
enum YandexTouchPrivacyProfile {
    static let owner = "Lcom/appsflyer/internal/AFa1tSDK;"
    static let signature = "logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;Lcom/appsflyer/share/attribution/AppsFlyerRequestListener;)V"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexTouchPrivacy, owner: owner, signature: signature, action: .yandexTouchPrivacy)
    ]
    private static let listener = "Lcom/appsflyer/internal/AFh1eSDK;->d:Lcom/appsflyer/share/attribution/AppsFlyerRequestListener;"
    private static let remove = "invoke-interface {v9, v10}, Ljava/util/Map;->remove(Ljava/lang/Object;)Ljava/lang/Object;"
    private static let copy = "invoke-direct {v0, v9}, Ljava/util/HashMap;-><init>(Ljava/util/Map;)V"

    static func transform(registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [".locals 6", ".registers 11"].contains(reg),
              YandexCollectionStructure.matches(code, method: .touch) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") ||
            $0.hasPrefix(".packed-switch") || $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let ix = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix(".") &&
            !lines[$0].hasPrefix("#") && !lines[$0].hasPrefix(":") }
        let ins = ix.map { index in
            var line = lines[index]
            for p in 0..<5 {
                line = line.replacingOccurrences(of: "\\bp" + String(p) + "\\b", with: "v" + String(p + 6), options: .regularExpression)
            }
            return line.replacingOccurrences(of: "const-string/jumbo ", with: "const-string ")
        }
        let touch = "const-string v10, \"af_touch_obj\""
        let contains = "invoke-interface {v9, v10}, Ljava/util/Map;->containsKey(Ljava/lang/Object;)Z"
        guard ins.count > 30, ins.last == "return-void",
              ins[0].hasPrefix("if-nez v9, "), ins[1] == "const/4 v9, 0x0",
              ins[2].hasPrefix("goto "), ins[3] == "new-instance v0, Ljava/util/HashMap;",
              ins[4] == copy, ins[5] == "move-object v9, v0",
              let i = ins.firstIndex(of: touch), i >= 8, i+3 < ins.count,
              ins.filter({ $0 == touch }).count == 1,
              ins[i-2] == "iput-object v10, v0, " + listener,
              ins[i-1].hasPrefix("if-eqz v9, "), ins[i+1] == contains,
              ins[i+2] == "move-result v1", ins[i+3].hasPrefix("if-eqz v1, "),
              ins.filter({ $0 == remove }).count == 1,
              ins.contains("const-string v2, \"tch_data\""),
              ins.contains("iput-object v9, v0, Lcom/appsflyer/internal/AFh1eSDK;->unregisterClient:Ljava/util/Map;"),
              ins.contains(where: { $0.hasSuffix("Lcom/appsflyer/internal/AFg1wSDK;->d(Lcom/appsflyer/internal/AFh1eSDK;)V") }),
              ["getX", "getY", "getPressure", "getTouchMajor"].allSatisfy({ name in
                  ins.contains("invoke-virtual {v2}, Landroid/view/MotionEvent;->" + name + "()F")
              }) else { return nil }
        // Both existing null/no-key paths must converge at the map store.
        func target(_ line: String) -> Int? {
            guard let label = line.split(separator: " ").last, label.hasPrefix(":") else { return nil }
            let positions = lines.indices.filter { lines[$0] == String(label) }
            guard positions.count == 1, let pos = positions.first else { return nil }
            return ix.firstIndex(where: { $0 > pos })
        }
        let store = "iput-object v9, v0, Lcom/appsflyer/internal/AFh1eSDK;->unregisterClient:Ljava/util/Map;"
        guard target(ins[0]) == 3, target(ins[2]) == 6,
              let dest = target(ins[i-1]), dest == target(ins[i+3]), dest > i+3,
              ins[dest] == store,
              !lines[(ix[i]+1)..<ix[i+1]].contains(where: { $0.hasPrefix(":") }),
              !lines[(ix[i-1]+1)..<ix[i]].contains(where: { $0.hasPrefix(":") }) else { return nil }
        var result = code
        // p3/p4 alias v9/v10; v10's listener has already been saved.
        result.insert(contentsOf: [
            "    const-string p4, \"tch_data\"",
            "    invoke-interface {p3, p4}, Ljava/util/Map;->remove(Ljava/lang/Object;)Ljava/lang/Object;"
        ], at: ix[i])
        // After the original key load, remove raw MotionEvent before containsKey.
        result.insert("    invoke-interface {p3, p4}, Ljava/util/Map;->remove(Ljava/lang/Object;)Ljava/lang/Object;", at: ix[i] + 3)
        return result
    }
}
