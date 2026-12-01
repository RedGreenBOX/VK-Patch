import Foundation

/// Remove only the new logcat attachment. The empty-list path is handled
/// by the original La2f.w() method; no crash handler or upload API changes.
enum YandexCrashLogcatProfile {
    static let owner = "Lcom/yandex/browser/crash_upload/LogcatExtractor;"
    static let signature = "tryConcatLogsToFile(Ljava/lang/String;)Ljava/lang/String;"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexCrashLogcat, owner: owner, signature: signature, action: .yandexCrashLogcat)
    ]
    private static let expected = [
        "new-instance v0, Ljava/io/File;",
        "invoke-direct {v0, v7}, Ljava/io/File;-><init>(Ljava/lang/String;)V",
        "const-string v7, \"Succeeded extracting logcat to \"",
        "invoke-virtual {v0}, Ljava/io/File;->getName()Ljava/lang/String;",
        "move-result-object v1",
        "new-instance v2, Ljava/lang/StringBuilder;",
        "const-string v3, \"Trying to extract logcat for minidump \"",
        "invoke-direct {v2, v3}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V",
        "invoke-virtual {v2, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;",
        "const-string v1, \".\"",
        "invoke-virtual {v2, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;",
        "invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;",
        "move-result-object v2",
        "const-string v3, \"cr_LogcatExtraction\"",
        "invoke-static {v3, v2}, Landroid/util/Log;->i(Ljava/lang/String;Ljava/lang/String;)I",
        "const-string v2, \"\"",
        "invoke-static {}, Lcom/yandex/browser/crash_upload/LogcatExtractor;->a()Ljava/util/List;",
        "move-result-object v4",
        "new-instance v5, La2f;",
        "const/16 v6, 0x11",
        "invoke-direct {v5, v6}, La2f;-><init>(B)V",
        "iput-object v0, v5, La2f;->b:Ljava/lang/Object;",
        "iput-object v4, v5, La2f;->c:Ljava/lang/Object;",
        "invoke-static {}, Lapr;->a()V",
        "invoke-virtual {v5}, La2f;->w()Ljava/lang/String;",
        "move-result-object v2",
        "new-instance v0, Ljava/lang/StringBuilder;",
        "invoke-direct {v0, v7}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V",
        "invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;",
        "invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;",
        "invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;",
        "move-result-object v7",
        "invoke-static {v3, v7}, Landroid/util/Log;->i(Ljava/lang/String;Ljava/lang/String;)I",
        "return-object v2",
        "move-exception v7",
        "goto @37",
        "move-exception v7",
        "invoke-virtual {v7}, Ljava/lang/Object;->toString()Ljava/lang/String;",
        "return-object v2"
    ]

    static func transform(registers: String, code: [String]) -> [String]? {
        guard [".locals 7", ".registers 8"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        var indices: [Int] = [], labels: [String: Int] = [:], catches: [String] = []
        for (i, line) in lines.enumerated() {
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix(":") {
                guard !line.contains(where: \.isWhitespace), labels.updateValue(indices.count, forKey: line) == nil else { return nil }
            } else if line.hasPrefix(".catch ") {
                catches.append(line)
            } else if line.hasPrefix(".") {
                guard [".line ", ".local ", ".end local ", ".restart local ", ".prologue", ".epilogue"].contains(where: { line.hasPrefix($0) }) else { return nil }
            } else { indices.append(i) }
        }
        guard indices.count == expected.count else { return nil }
        var regions: [String] = []
        for entry in catches {
            let f = entry.replacingOccurrences(of: "{", with: " ").replacingOccurrences(of: "}", with: " ")
                .split(whereSeparator: \.isWhitespace).map(String.init)
            guard f.count == 6, f[0] == ".catch", f[3] == "..",
                  let start = labels[f[2]], let end = labels[f[4]], let handler = labels[f[5]] else { return nil }
            regions.append("\(f[1]):\(start):\(end):\(handler)")
        }
        guard regions.sorted() == ["Ljava/io/IOException;:16:33:36", "Ljava/lang/InterruptedException;:16:33:34"].sorted() else { return nil }
        for (i, index) in indices.enumerated() {
            var line = lines[index]
            // Only normalize register operands; quoted log text and references
            // are part of the fingerprint.
            let boundary = [", L", ", \"", ", :"].compactMap { line.range(of: $0)?.lowerBound }.min() ?? line.endIndex
            let operands = String(line[..<boundary]).replacingOccurrences(of: #"(?<=[{ ,])p0(?=\s*[,}]|$)"#, with: "v7", options: .regularExpression)
            line = operands + String(line[boundary...])
            if line.hasPrefix("const-string/jumbo ") { line = "const-string " + line.dropFirst("const-string/jumbo ".count) }
            for op in ["goto/16 ", "goto/32 "] where line.hasPrefix(op) { line = "goto " + line.dropFirst(op.count) }
            if line.hasPrefix("goto ") {
                guard let destination = labels[String(line.dropFirst(5))] else { return nil }
                line = "goto @" + String(destination)
            }
            guard line == expected[i] else { return nil }
        }
        var result = code
        result[indices[16]] = "    invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;"
        return result
    }
}
