import Foundation

/// A log formatter, not a network detector or a network policy decision.
/// Keep the underlying NetworkCapabilities and callbacks unchanged.
enum YandexNetworkDiagnosticsProfile {
    static let owner = "Lj5h0;"
    static let signature = "f(Landroid/net/NetworkCapabilities;)Ljava/lang/String;"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexNetworkDiagnostics, owner: owner, signature: signature, action: .yandexNetworkDiagnostics)
    ]

    private static let expected = [
        "const/16 v0, 0x10",
        "invoke-virtual {v7, v0}, Landroid/net/NetworkCapabilities;->hasCapability(I)Z",
        "move-result v0",
        "const/16 v1, 0xc",
        "invoke-virtual {v7, v1}, Landroid/net/NetworkCapabilities;->hasCapability(I)Z",
        "move-result v1",
        "const/4 v2, 0x1",
        "invoke-virtual {v7, v2}, Landroid/net/NetworkCapabilities;->hasTransport(I)Z",
        "move-result v2",
        "const/4 v3, 0x4",
        "invoke-virtual {v7, v3}, Landroid/net/NetworkCapabilities;->hasTransport(I)Z",
        "move-result v3",
        "const/4 v4, 0x0",
        "invoke-virtual {v7, v4}, Landroid/net/NetworkCapabilities;->hasTransport(I)Z",
        "move-result v7",
        "const-string v4, \" internet=\"",
        "const-string v5, \" wifi=\"",
        "const-string v6, \"validated=\"",
        "invoke-static {v6, v4, v5, v0, v1}, Lc1o;->x(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;ZZ)Ljava/lang/StringBuilder;",
        "move-result-object v0",
        "const-string v1, \" vpn=\"",
        "const-string v4, \" cellular=\"",
        "invoke-static {v0, v2, v1, v3, v4}, Lc57;->C(Ljava/lang/StringBuilder;ZLjava/lang/String;ZLjava/lang/String;)V",
        "invoke-virtual {v0, v7}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;",
        "invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;",
        "move-result-object v7",
        "return-object v7"
    ]

    static func transform(registers: String, code: [String]) -> [String]? {
        guard [".locals 7", ".registers 8"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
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
            let operands = String(line[..<boundary]).replacingOccurrences(of: #"(?<=[{ ,])p0(?=\s*[,}]|$)"#, with: "v7", options: .regularExpression)
            instructions.append(operands + String(line[boundary...]))
        }
        guard instructions == expected else { return nil }
        return ["    const-string v0, \"capabilities omitted\"", "    return-object v0"]
    }
}
