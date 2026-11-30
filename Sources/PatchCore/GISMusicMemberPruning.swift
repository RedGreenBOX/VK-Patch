import Foundation

public struct GISMusicMemberRemoval: Codable, Sendable {
    public let fields: [String]
    public let methods: [String]
    public let changedClasses: Int
    public let smaliBytesSaved: UInt64

    public var lines: [String] {
        ["Звук: удалено \(fields.count) приватных полей, \(methods.count) приватных методов; изменено \(changedClasses) классов.",
         "Экономия исходного Smali: \(smaliBytesSaved) байт. Не размер готового APK."]
    }
}

enum GISMusicMemberPruning {
    static let maxMembers = 64
    private static let invalid = PatchError("2ГИС: не подтверждено удаление приватных членов SDK.")
    static func owner(_ key: String) -> String? {
        guard let arrow = key.range(of: "->") else { return nil }
        return String(key[..<arrow.lowerBound])
    }

    static func eligibleFields(_ snapshot: GISMusicPruning.Snapshot) -> Set<String> {
        let names = Dictionary(grouping: snapshot.fields.keys, by: GISMusicMembers.References.name)
        return Set(snapshot.fields.compactMap { key, field in
            guard field.flags == 2, !field.isStatic,
                  names[GISMusicMembers.References.name(key)]?.count == 1 else { return nil }
            return key
        })
    }

    static func eligibleMethods(_ snapshot: GISMusicPruning.Snapshot) -> Set<String> {
        let names = Dictionary(grouping: snapshot.methods.keys, by: GISMusicMembers.References.name)
        return Set(snapshot.methods.compactMap { key, method in
            guard [2,10].contains(method.flags), method.codeUnits > 0,
                  !key.contains("-><"), names[GISMusicMembers.References.name(key)]?.count == 1 else { return nil }
            return key
        })
    }

    /// This mode is a separate alternative to deleting whole classes or
    /// replacing method bodies. Only exact simple declarations are eligible.
    /// No field initializers, annotated members, constructors, or overloads.
    static func transform(_ source: String, owner: String, fields: Set<String>, methods: Set<String>,
                          budget: Int) throws -> (String, [String], [String]) {
        guard budget >= 0, GISMusicGroupPruning.allowed(owner),
              try GISMusicGraphScanner.inspect(source).owner == owner,
              !GISMusicGroupPruning.protectedImplementation(source) else { throw invalid }
        let lines = source.components(separatedBy: "\n")
        func trim(_ line: String) -> String { line.trimmingCharacters(in: .whitespacesAndNewlines) }
        var result: [String] = [], removedFields: [String] = [], removedMethods: [String] = []
        var index = 0, seen = Set<String>()
        while index < lines.count {
            let header = trim(lines[index])
            let words = header.split(whereSeparator: \.isWhitespace).map(String.init)
            let remaining = budget - removedFields.count - removedMethods.count
            if words.first == ".field" {
                if words.count == 3, words[1] == "private" {
                    let key = owner + "->" + words[2]
                    guard seen.insert(key).inserted else { throw invalid }
                    // Annotation blocks can follow a field declaration after
                    // whitespace/comments; never leave orphaned metadata.
                    let next = lines[(index+1)...].first { line in
                        let value = trim(line)
                        return !value.isEmpty && !value.hasPrefix("#")
                    }.map(trim)
                    if remaining > 0, fields.contains(key),
                       next?.hasPrefix(".annotation") != true, next != ".end field",
                       !header.contains("="), !header.contains("#") {
                        removedFields.append(key); index += 1; continue
                    }
                }
            } else if words.first == ".method" {
                guard let end = lines[(index+1)...].firstIndex(where: { trim($0) == ".end method" }),
                      !lines[(index+1)..<end].contains(where: { trim($0).hasPrefix(".method ") }),
                      let signature = words.last else { throw invalid }
                let key = owner + "->" + signature
                guard seen.insert(key).inserted else { throw invalid }
                let modifiers = Array(words.dropFirst().dropLast())
                let body = Array(lines[(index+1)..<end])
                if remaining > 0, methods.contains(key), !signature.hasPrefix("<"),
                   modifiers == ["private"] || modifiers == ["private","static"],
                   let parsed = PrivacyProfile.parse(body),
                   !body.contains(where: { trim($0).hasPrefix(".annotation") || trim($0).hasPrefix(".subannotation") }),
                   !VK62209Profile.instructions(parsed.code).isEmpty {
                    removedMethods.append(key)
                } else {
                    result.append(contentsOf: lines[index...end])
                }
                index = end + 1; continue
            }
            result.append(lines[index]); index += 1
        }
        let deleted = removedFields + removedMethods
        var refs = GISMusicMembers.References()
        let updated = result.joined(separator: "\n")
        refs.add(updated)
        guard deleted.allSatisfy({ !refs.contains($0) }) else { throw invalid }
        return (updated, removedFields, removedMethods)
    }

    static func verify(_ removal: GISMusicMemberRemoval, original: GISMusicPruning.Snapshot,
                       actual: GISMusicPruning.Snapshot, groups: [[String]]) throws {
        let fields = Set(removal.fields), methods = Set(removal.methods)
        let selected = Set(groups.flatMap { $0 })
        guard fields.count == removal.fields.count, methods.count == removal.methods.count,
              fields.count + methods.count <= maxMembers,
              fields.isSubset(of: eligibleFields(original)), methods.isSubset(of: eligibleMethods(original)),
              (fields.union(methods)).allSatisfy({ owner($0).map(selected.contains) == true }),
              actual.classes == original.classes,
              Set(fields.map(GISMusicMembers.References.name)).isDisjoint(with: actual.fieldIDNames),
              Set(methods.map(GISMusicMembers.References.name)).isDisjoint(with: actual.methodIDNames) else { throw invalid }
        try GISMusicMembers.verify(original: original, actual: actual, removed: [],
                                   removedFields: fields, removedMethods: methods)
    }
}
