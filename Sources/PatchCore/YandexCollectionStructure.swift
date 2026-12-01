import Foundation

/// Structural fingerprints of four methods decoded from the original classes3.dex.
/// FNV-1a is a compatibility check, not a cryptographic integrity guarantee.
/// Each caller additionally checks the method identity and its own patch anchors.
enum YandexCollectionStructure {
    enum Method {
        case gaid, network, battery, build
        var spec: (locals: Int, parameters: Int, count: Int, digest: UInt64) {
            switch self {
            case .gaid: return (23, 1, 190, 0x0415fdde7d4f9381)
            case .network: return (4, 2, 54, 0x447b0d24e276f431)
            case .battery: return (3, 2, 32, 0xbb420dd0467f19d6)
            case .build: return (4, 1, 43, 0xb17ac425d8c70637)
            }
        }
    }
    private static let registers = try! NSRegularExpression(pattern: #"(?<=[ {,])([pv])([0-9]+)(?=[ ,}]|$)"#)

    static func matches(_ code: [String], method: Method) -> Bool {
        let spec = method.spec
        var labels: [String: Int] = [:], instructions: [String] = []
        for raw in code {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix(":") {
                guard !line.contains(where: \.isWhitespace), labels.updateValue(instructions.count, forKey: line) == nil else { return false }
            } else if line.hasPrefix(".") {
                guard [".line ", ".local ", ".end local ", ".restart local ", ".prologue", ".epilogue"].contains(where: { line.hasPrefix($0) }) else { return false }
            } else {
                instructions.append(line)
            }
        }
        guard instructions.count == spec.count else { return false }
        var hash: UInt64 = 14695981039346656037
        for (index, original) in instructions.enumerated() {
            var line = original
            if line.hasPrefix("const-string/jumbo ") { line = "const-string " + line.dropFirst("const-string/jumbo ".count) }
            for op in ["goto/16 ", "goto/32 "] where line.hasPrefix(op) { line = "goto " + line.dropFirst(op.count) }
            // Normalize only register operands, not descriptors, labels or strings.
            let end = [", L", ", [", ", \"", ", :"].compactMap { line.range(of: $0)?.lowerBound }.min() ?? line.endIndex
            var prefix = String(line[..<end])
            let ns = prefix as NSString
            let matches = registers.matches(in: prefix, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                guard let n = Int(ns.substring(with: match.range(at: 2))), let range = Range(match.range, in: prefix) else { return false }
                let parameter = ns.substring(with: match.range(at: 1)) == "p"
                guard n >= 0, parameter ? n < spec.parameters : n < spec.locals + spec.parameters else { return false }
                prefix.replaceSubrange(range, with: "v" + String(parameter ? spec.locals + n : n))
            }
            line = prefix + String(line[end...])
            // The one obfuscated BRAND-key string is intentionally opaque:
            // the patch neither modifies nor interprets its contents.
            if method == .build && index == 12 {
                guard line.hasPrefix("const-string v3, \""), line.hasSuffix("\"") else { return false }
                line = "const-string v3, \"<opaque>\""
            }
            if line.hasPrefix("if-") || line.hasPrefix("goto ") {
                guard let target = line.split(whereSeparator: \.isWhitespace).last,
                      let destination = labels[String(target)], destination < instructions.count else { return false }
                line = String(line.dropLast(target.count)) + "@" + String(destination)
            }
            if index != 0 { hash = (hash ^ 10) &* 1099511628211 }
            for byte in line.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        }
        return hash == spec.digest
    }
}
