import Foundation

/// Exact Java-side IOSDK telemetry entrypoints from build 1928364978.
/// Native registration and the actual voice engine remain unchanged.
enum YandexNativeVoiceTelemetryProfile {
    static let bridge = "Lcom/yandex/io/JniTelemetry;"
    static let sender = "Lgee0;"
    static let bridgeSignature = "sendEvent(Ljava/lang/String;Ljava/lang/String;)V"
    static let senderSignature = "w(Ljava/lang/String;Ljava/lang/String;)V"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexNativeVoiceTelemetry, owner: bridge, signature: bridgeSignature, action: .yandexNativeVoiceTelemetry),
        .init(patch: .yandexNativeVoiceTelemetry, owner: sender, signature: senderSignature, action: .yandexNativeVoiceTelemetry)
    ]

    private static let bridgeBody = [
        "iget-object v0, v0, Lcom/yandex/io/JniTelemetry;->delegate:Lcom/yandex/io/Telemetry;",
        "invoke-interface {v0, v1, v2}, Lcom/yandex/io/Telemetry;->sendEvent(Ljava/lang/String;Ljava/lang/String;)V",
        "return-void"
    ]
    private static let senderBody = [
        "invoke-static {v1, v2}, Lc57;->u(Ljava/lang/String;Ljava/lang/String;)Ljava/util/HashMap;",
        "move-result-object v0",
        "const-string v1, \"main\"",
        "invoke-static {v1}, Ls8z;->b(Ljava/lang/String;)Loa;",
        "move-result-object v1",
        "const-string v2, \"alice telemetry\"",
        "invoke-virtual {v1, v2, v0}, Loa;->m(Ljava/lang/String;Ljava/util/Map;)V",
        "return-void"
    ]

    static func transform(owner: String, signature: String, registers: String, code: [String]) -> [String]? {
        let expected: [String]
        if owner == bridge && signature == bridgeSignature {
            expected = bridgeBody
        } else if owner == sender && signature == senderSignature {
            expected = senderBody
        } else { return nil }
        guard [".locals 0", ".registers 3"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        var instructions: [String] = []
        for raw in code {
            var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix(".") {
                guard [".line ", ".local ", ".end local ", ".restart local ", ".prologue", ".epilogue"].contains(where: { line.hasPrefix($0) }) else { return nil }
                continue
            }
            if line.hasPrefix("const-string/jumbo ") {
                line = "const-string " + line.dropFirst("const-string/jumbo ".count)
            }
            let boundary = [", L", ", \"", ", :"].compactMap { line.range(of: $0)?.lowerBound }.min() ?? line.endIndex
            let operands = String(line[..<boundary]).replacingOccurrences(of: #"(?<=[{ ,])p([0-2])(?=\s*[,}]|$)"#, with: "v$1", options: .regularExpression)
            instructions.append(operands + String(line[boundary...]))
        }
        guard instructions == expected else { return nil }
        return ["    return-void"]
    }
}
