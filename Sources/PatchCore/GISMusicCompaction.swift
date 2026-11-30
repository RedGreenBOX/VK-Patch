import Foundation

public struct GISMusicCompactionResult: Codable, Sendable {
    public let methods: [String]
    public let changedClasses: Int
    public let smaliBytesSaved: UInt64
}

enum GISMusicCompaction {
    struct Method: Equatable {
        let flags: Int
        let codeUnits: Int
        let returnVoidOnly: Bool
    }
    private static let invalid = PatchError("2ГИС: не подтверждена сохранность объявлений при сокращении кода SDK.")
    static let maxMethods = 512

    /// Only run on a whole group already eligible for experimental deletion.
    /// No default return values for object or primitive methods, no native or
    /// abstract methods, constructors, monitors, or changed declarations.
    static func transform(_ source: String, owner: String, methods: [String: Method],
                          budget: Int) throws -> (String, [String]) {
        guard GISMusicGroupPruning.allowed(owner), !GISMusicGroupPruning.protectedImplementation(source),
              try GISMusicGraphScanner.inspect(source).owner == owner, budget >= 0 else { throw invalid }
        let lines = source.components(separatedBy: "\n")
        func trim(_ line: String) -> String { line.trimmingCharacters(in: .whitespacesAndNewlines) }
        var result: [String] = [], changed: [String] = [], seen = Set<String>(), index = 0
        while index < lines.count {
            let header = trim(lines[index])
            if !header.hasPrefix(".method ") {
                result.append(lines[index]); index += 1; continue
            }
            guard let end = lines[(index+1)...].firstIndex(where: { trim($0) == ".end method" }),
                  !lines[(index+1)..<end].contains(where: { trim($0).hasPrefix(".method ") }) else { throw invalid }
            let words = header.split(whereSeparator: \.isWhitespace).map(String.init)
            guard words.count >= 2, let signature = words.last else { throw invalid }
            let key = owner + "->" + signature
            guard seen.insert(key).inserted, let original = methods[key] else { throw invalid }
            let modifiers = Set(words.dropFirst().dropLast())
            let excluded: Set<String> = ["native","abstract","constructor","synchronized","declared-synchronized","bridge"]
            if changed.count < budget, signature.hasSuffix(")V"), !signature.hasPrefix("<"),
               modifiers.isDisjoint(with: excluded), original.flags & 0x30160 == 0,
               original.codeUnits > 1, !original.returnVoidOnly,
               let parsed = PrivacyProfile.parse(Array(lines[(index+1)..<end])),
               !parsed.metadata.contains(where: { trim($0).hasPrefix(".annotation ") }),
               !VK62209Profile.instructions(parsed.code).isEmpty {
                // Preserve original register allocation and parameter metadata.
                // Keep all nonselected bodies, class/field and method headers.
                let replacement = [lines[index], parsed.registers] + parsed.metadata + ["    return-void", lines[end]]
                let old = lines[index...end].joined(separator: "\n")
                if replacement.joined(separator: "\n").utf8.count < old.utf8.count {
                    result.append(contentsOf: replacement)
                    changed.append(key)
                } else { result.append(contentsOf: lines[index...end]) }
            } else { result.append(contentsOf: lines[index...end]) }
            index = end + 1
        }
        let expected = Set(methods.keys.filter { $0.hasPrefix(owner + "->") })
        guard seen == expected else { throw invalid }
        return (result.joined(separator: "\n"), changed)
    }

    /// Check all declared methods in the restricted namespace, not method_id
    /// references (which may disappear legitimately during assembly).
    static func verify(original: [String: Method], actual: [String: Method],
                       changed: [String], groups: [[String]]) throws {
        let selected = Set(groups.flatMap { $0 })
        guard !original.isEmpty, Set(original.keys) == Set(actual.keys),
              original.allSatisfy({ actual[$0.key]?.flags == $0.value.flags }),
              changed.count <= maxMethods, Set(changed).count == changed.count else { throw invalid }
        let changedSet = Set(changed)
        guard original.allSatisfy({ changedSet.contains($0.key) || actual[$0.key]?.returnVoidOnly == $0.value.returnVoidOnly }) else { throw invalid }
        for key in changed {
            guard let arrow = key.range(of: "->"), selected.contains(String(key[..<arrow.lowerBound])),
                  key.hasSuffix(")V"), let before = original[key], before.codeUnits > 1,
                  before.flags & 0x30160 == 0,
                  let after = actual[key], after.codeUnits == 1, after.returnVoidOnly else { throw invalid }
        }
    }
}
