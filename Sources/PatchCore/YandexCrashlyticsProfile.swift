import Foundation

/// Browser-owned re-enable calls, not Firebase initialization or shared
/// diagnostics APIs. Exact call sites in classes.dex, build 1928364978.
enum YandexCrashlyticsProfile {
    static let owner = "Lcom/yandex/browser/crashlytics/FirebaseCrashlyticsRegistrar;"
    static let complete = "completeInitialization(Lm9j;)V"
    static let callback = "lambda$configureComponents$0(Lt09;Lt9j;)V"
    static let enable = owner + "->enableCollectionInDefaultApp(Lm9j;Lt9j;)V"
    static let rules: [PrivacyProfile.Rule] = [complete, callback].map {
        .init(patch: .yandexCrashlyticsAutoEnable, owner: owner, signature: $0, action: .yandexCrashlyticsAutoEnable)
    }

    static func transform(signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let isComplete = signature == complete
        guard isComplete || signature == callback,
              (isComplete ? [".locals 2", ".registers 3"] : [".locals 1", ".registers 3"]).contains(reg) else { return nil }
        guard YandexCollectionStructure.matches(code, method: isComplete ? .crashComplete : .crashCallback) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") || $0.hasPrefix(".packed-switch") ||
            $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let ix = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix(".") &&
            !lines[$0].hasPrefix(":") && !lines[$0].hasPrefix("#") }
        let ins = ix.map { index -> String in
            var line = lines[index]
            for p in 0..<(isComplete ? 1 : 2) {
                line = line.replacingOccurrences(of: "\\bp" + String(p) + "\\b",
                    with: "v" + String(p + (isComplete ? 2 : 1)), options: .regularExpression)
            }
            return line
        }
        let callIndex: Int
        if isComplete {
            guard ins.count == 10, Array(ins.prefix(5)) == [
                "const-class v0, Lt9j;",
                "invoke-virtual {v2, v0}, Lm9j;->b(Ljava/lang/Class;)Ljava/lang/Object;",
                "move-result-object v0", "check-cast v0, Lt9j;",
                "sget-boolean v1, " + owner + "->EAGER_CRASHLYTICS_SUPPORTED:Z"
            ], ins[5].hasPrefix("if-nez v1, :"),
            Array(ins[6...9]) == [
                "invoke-static {v2, v0}, " + enable,
                "const-class v0, Lqaj;",
                "invoke-virtual {v2, v0}, Lm9j;->b(Ljava/lang/Class;)Ljava/lang/Object;",
                "return-void"
            ] else { return nil }
            let target = String(ins[5].dropFirst("if-nez v1, ".count))
            let labels = lines.indices.filter { lines[$0].hasPrefix(":") }
            guard labels.count == 1, let pos = labels.first, lines[pos] == target,
                  pos > ix[6], pos < ix[7] else { return nil }
            callIndex = ix[6]
        } else {
            guard ins == [
                "const-class v0, Lm9j;",
                "invoke-interface {v1, v0}, Lt09;->a(Ljava/lang/Class;)Ljava/lang/Object;",
                "move-result-object v1", "check-cast v1, Lm9j;",
                "invoke-static {v1, v2}, " + enable, "return-void"
            ], !lines.contains(where: { $0.hasPrefix(":") }) else { return nil }
            callIndex = ix[4]
        }
        var result = code
        result[callIndex] = "    nop"
        return result
    }
}
