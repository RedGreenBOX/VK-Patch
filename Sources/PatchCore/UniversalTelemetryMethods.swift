import Foundation

public struct UniversalTelemetryMethodAudit: Codable, Sendable {
    public var candidates = 0
    public var referenced = 0
    public var removed = 0
    public var blocked = false
    public var examples: [String] = []
    public var binaryReview: UniversalTelemetryBinaryAudit? = nil
    public var lines: [String] {
        ["Пустые приватные методы телеметрии: кандидатов \(candidates), со ссылками \(referenced), удалено \(removed).",
         blocked ? "Удаление ограничено: неполное покрытие, динамические ссылки или дополнительные файлы APK." :
            "Удаление только после отключения точного события SDK, при отсутствии одноимённых ссылок во всём исходном Smali."] +
        examples.prefix(24).map { "  " + $0 } + (binaryReview?.lines ?? [])
    }
}

/// Extremely narrow removal of already inert private static methods. The
/// original declaration must be unique by simple name across the entire
/// original Smali inventory. Any extra occurrence (even a comment/string)
/// protects the method. No actual network check or system call is removed.
enum UniversalTelemetryMethods {
    static let maxCandidates = 256
    static let maxScanBytes = 256*1024*1024
    static let markers: Set<String> = ["analytics","attribution","crashes","telemetry","networkTelemetry"]
    struct Candidate {
        let name: String
        let signature: String
        let start: Int
        let end: Int
    }
    private static let namePattern = try! NSRegularExpression(pattern:#"^[A-Za-z_$][A-Za-z0-9_$]{2,79}$"#)
    private static let forbidden = ["Ljava/lang/reflect/", "Ljava/lang/Class;->", "Ljava/lang/ClassLoader;",
        "Ldalvik/system/", "Ljava/lang/invoke/", "Ljava/lang/System;->load", "Ljava/lang/Runtime;",
        "Ljava/util/ServiceLoader;", "invoke-custom", "invoke-polymorphic", " native ", ".annotation", ".subannotation"]

    static func trim(_ line:String) -> String { line.trimmingCharacters(in:.whitespacesAndNewlines) }

    static func candidates(before:String,after:String) -> [Candidate] {
        let old = before.components(separatedBy:"\n"), new = after.components(separatedBy:"\n")
        // Appended generated helpers are allowed, but original line mapping
        // must still be identical. No deletion from appended code.
        guard new.count >= old.count else { return [] }
        var result:[Candidate] = [], start:Int?
        for i in old.indices {
            let t = trim(old[i])
            if t.hasPrefix(".method ") || t.hasPrefix(".method\t") { start = i; continue }
            guard t == ".end method",let s = start else { continue }
            start = nil
            let flags = trim(old[s]).split(whereSeparator:\.isWhitespace).map(String.init)
            guard flags.count == 4,Set(flags[1...2]) == Set(["private","static"]),
                  let signature = flags.last,signature.hasSuffix(")V"),let paren = signature.firstIndex(of:"("),
                  trim(new[s]) == trim(old[s]),trim(new[i]) == ".end method",i-s <= 256 else { continue }
            let name = String(signature[..<paren])
            guard namePattern.firstMatch(in:name,range:NSRange(name.startIndex..<name.endIndex,in:name)) != nil else { continue }
            let body = ((s+1)..<i).filter { j in
                let t = trim(new[j]); return !t.isEmpty && !t.hasPrefix("#")
            }
            guard body.count >= 3,let last = body.last,trim(new[last]) == "return-void",
                  trim(old[last]) == "return-void" else { continue }
            let decl = trim(new[body[0]]).split(whereSeparator:\.isWhitespace)
            guard decl.count == 2,decl[0] == ".locals",let n = Int(decl[1]),(0...65535).contains(n) else { continue }
            var valid = true, suppressed = 0
            for j in (s+1)..<i {
                let prior = trim(old[j]), updated = trim(new[j])
                if j == body[0] || j == last || prior.isEmpty || prior.hasPrefix("#") { continue }
                if updated == "# VKPatch: unused telemetry argument preparation" {
                    // Local cleanup only produces these markers for move/const.
                    guard prior.hasPrefix("move ") || prior.hasPrefix("move-object") || prior.hasPrefix("const") else { valid = false; break }
                    continue
                }
                let prefix = "nop # VKPatch: ", suffix = " disabled"
                guard updated.hasPrefix(prefix),updated.hasSuffix(suffix),updated != prior,
                      markers.contains(String(updated.dropFirst(prefix.count).dropLast(suffix.count))),
                      let call = UniversalForwarding.parseCall(prior),
                      let rule = UniversalModificationRules.additional[call.target],rule.forcedBoolean == nil,
                      call.target.hasSuffix(")V"),UniversalAds.validRegisters(call.registers,opcode:call.opcode,
                        expected:rule.registers,baseOpcode:rule.opcode) else { valid = false; break }
                suppressed += 1
            }
            if valid && suppressed > 0 { result.append(.init(name:name,signature:signature,start:s,end:i)) }
        }
        return result
    }

    struct Index {
        private let names:Set<String>
        private let expression:NSRegularExpression?
        private var counts:[String:Int] = [:]
        private var bytes = 0
        private(set) var scanned = 0
        private(set) var blocked = false

        init(_ candidates:[Candidate]) {
            names = Set(candidates.map(\.name))
            let pattern = names.sorted().map(NSRegularExpression.escapedPattern(for:)).joined(separator:"|")
            expression = !pattern.isEmpty && candidates.count <= maxCandidates ?
                try? NSRegularExpression(pattern:"(?=(" + pattern + "))") : nil
            blocked = candidates.count > maxCandidates
        }
        mutating func scan(_ source:String) {
            scanned += 1
            guard !blocked,!names.isEmpty else { return }
            let size = source.utf8.count
            guard size <= maxScanBytes-bytes,
                  !forbidden.contains(where:{source.contains($0)}),
                  !source.split(whereSeparator:\.isNewline).contains(where:{
                      $0.trimmingCharacters(in:.whitespaces).hasPrefix(".method ") &&
                      $0.split(whereSeparator:\.isWhitespace).dropLast().contains("native")
                  }),let expression else { blocked = true; return }
            bytes += size
            // Match overlapping substrings too: if a candidate name is a
            // prefix of another token it is conservatively protected.
            let ns = source as NSString
            // Foundation takes an escaping closure; do not capture mutating self.
            var updated = counts
            expression.enumerateMatches(in:source,range:NSRange(location:0,length:ns.length)) { match,_,_ in
                guard let match else { return }
                let token = ns.substring(with:match.range(at:1))
                updated[token] = min(2,(updated[token] ?? 0)+1)
            }
            counts = updated
        }
        func unique(_ name:String) -> Bool {
            !blocked && counts[name] == 1 && !names.contains(where:{ $0 != name && ($0.contains(name) || name.contains($0)) })
        }
    }

    static func eligibleArchive(_ archive:APKArchive?) -> Bool {
        guard let archive else { return false }
        // No assumption about callbacks in binary resources, JNI or assets.
        // This intentionally excludes most production APKs until those
        // dependency surfaces can be resolved at member granularity.
        return archive.entries.keys.allSatisfy {
            $0 == "AndroidManifest.xml" || APKArchive.isDex($0) || APKArchive.isSignature($0)
        }
    }

    static func remove(_ source:String,candidates:[Candidate]) -> String {
        var lines = source.components(separatedBy:"\n")
        for item in candidates.sorted(by:{$0.start > $1.start}) {
            guard item.start >= 0,item.end < lines.count,
                  trim(lines[item.start]).hasSuffix(item.signature),trim(lines[item.end]) == ".end method" else { return source }
            lines.removeSubrange(item.start...item.end)
        }
        return lines.joined(separator:"\n")
    }
}
