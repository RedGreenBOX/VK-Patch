import Foundation

/// Exact straight-line (or nullable Intent) W0 analytics dispatchers.
/// The catalog supplies the approved target; this guard additionally verifies
/// every operand and the absence of unrelated work before dropping the body.
enum YandexMetricaDispatchStructure {
    private static let owner = "Lio/appmetrica/analytics/impl/W0;"
    private static let reporter = "Lio/appmetrica/analytics/IReporter;"
    private static let config = "Lio/appmetrica/analytics/impl/Bd;"
    private static let open = "Lio/appmetrica/analytics/impl/E7;->a(Ljava/lang/String;Z)V"
    private static let active = owner + "->i()Lio/appmetrica/analytics/impl/ad;"

    static func matches(signature: String, target: String, registers: String, code: [String]) -> Bool {
        guard let start = signature.firstIndex(of: "("), signature.hasSuffix(")V") else { return false }
        let args = signature[signature.index(after: start)..<signature.index(signature.endIndex, offsetBy: -2)]
        let types = args.split(separator: ";").map { String($0) + ";" }
        guard types.first == owner, (1...4).contains(types.count), types.allSatisfy({ $0.hasPrefix("L") }) else { return false }
        let locals = target == open ? 1 : 0
        let count = locals + types.count
        guard [".locals \(locals)", ".registers \(count)"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        let receiver = "v\(locals)"
        let argumentList = "{" + (locals..<count).map { "v\($0)" }.joined(separator: ", ") + "}"
        var expected: [String]
        if target.hasPrefix(config + "->") {
            expected = [
                "iget-object v0, v0, Lio/appmetrica/analytics/impl/D2;->a:Lio/appmetrica/analytics/impl/G0;",
                "invoke-virtual {v0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
                "invoke-static {}, Lio/appmetrica/analytics/impl/F0;->c()Lio/appmetrica/analytics/impl/Bd;",
                "move-result-object v0", "invoke-interface " + argumentList + ", " + target, "return-void"
            ]
        } else {
            expected = ["invoke-virtual {" + receiver + "}, " + active, "move-result-object " + receiver]
            if target == open {
                guard types.count == 2, types[1] == "Ljava/lang/String;" || types[1] == "Landroid/content/Intent;" else { return false }
                expected.append("iget-object v1, v1, Lio/appmetrica/analytics/impl/ad;->b:Lio/appmetrica/analytics/impl/E7;")
                if types[1] == "Landroid/content/Intent;" {
                    expected += ["invoke-virtual {v1}, Ljava/lang/Object;->getClass()Ljava/lang/Class;", "if-eqz v2, :return", "invoke-virtual {v2}, Landroid/content/Intent;->getDataString()Ljava/lang/String;", "move-result-object v2"]
                }
                expected += ["const/4 v0, 0x0", "invoke-virtual {v1, v2, v0}, " + target]
                if types[1] == "Landroid/content/Intent;" { expected.append(":return") }
            } else {
                guard target.hasPrefix(reporter + "->") || target == "Lio/appmetrica/analytics/impl/hb;->a(Lio/appmetrica/analytics/ExternalAttribution;)V" else { return false }
                expected.append("iget-object v0, v0, Lio/appmetrica/analytics/impl/ad;->a:Lio/appmetrica/analytics/impl/hb;")
                if types.last == "Ljava/util/List;" {
                    let list = "v\(count - 1)"
                    expected += ["invoke-static {" + list + "}, Lio/appmetrica/analytics/coreutils/internal/collection/CollectionUtils;->getMapFromList(Ljava/util/List;)Ljava/util/Map;", "move-result-object " + list]
                }
                expected.append("invoke-interface " + argumentList + ", " + target)
            }
            expected.append("return-void")
        }
        var lines: [String] = []
        for raw in code {
            var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if [".line ", ".local ", ".end local ", ".restart local ", ".prologue", ".epilogue"].contains(where: { line.hasPrefix($0) }) { continue }
            // Parameter aliases appear only in register operands, not descriptors.
            for p in 0..<types.count {
                line = line.replacingOccurrences(of: #"(?<=[{ ,])p"# + String(p) + #"(?=[ ,}]|$)"#, with: "v\(locals + p)", options: .regularExpression)
            }
            lines.append(line)
        }
        if expected.contains(":return") {
            let labels = lines.filter { $0.hasPrefix(":") }
            guard labels.count == 1, let label = labels.first,
                  !label.contains(where: \.isWhitespace), lines.contains("if-eqz v2, " + label) else { return false }
            lines = lines.map { $0 == label ? ":return" : ($0 == "if-eqz v2, " + label ? "if-eqz v2, :return" : $0) }
        }
        return lines == expected
    }
}
