import Foundation

/// A proposal for review, bound to the exact input digest. Serialized proposals
/// are never imported or trusted to authorize a write; the builder rescans.
public struct GISNativeProposal: Codable, Sendable {
    public struct Change: Codable, Sendable, Identifiable {
        public var id: UInt64 { originalOffset }
        public let originalOffset: UInt64
        public let offset: UInt64
        public let oldWord: UInt32
        public let newWord: UInt32
    }
    public struct Group: Codable, Sendable, Identifiable {
        public var id: UInt8 { option }
        public let option: UInt8
        public var title: String {
            switch option {
            case 1: return "Рекламные истории"
            case 2: return "Салют"
            case 4: return "Баннеры и самореклама"
            case 8: return "Интеграция «Звук»"
            case 16: return "Рекламные метки карты"
            case 32: return "Реклама навигации"
            default: return "Неизвестная группа"
            }
        }
        public let expected: Int
        public let changes: [Change]
        public let unresolved: [UInt64]
        public var complete: Bool { changes.count == expected && unresolved.isEmpty }
    }
    public let sourceSHA256: String
    public let diagnosticOnly: Bool
    public let groups: [Group]
    public var completeGroups: Int { groups.filter(\.complete).count }
    public var resolved: Int { groups.reduce(0) { $0 + $1.changes.count } }
    public var expected: Int { groups.reduce(0) { $0 + $1.expected } }
}

enum GISNativeProposalBuilder {
    /// Preserve the original intended control-flow change: B must point to the
    /// same destination as the candidate TBZ/TBNZ, never the old displacement.
    static func replacement(original: GISNativePlan.Edit, candidate: UInt32) -> UInt32? {
        let mask = GISNativeRelocation.wordMask(original.old, center: true)
        guard candidate & mask == original.old & mask else { return nil }
        if mask == .max { return original.new }
        guard let oldTarget = GISNativeRelocation.testBranchDestination(original.old, at: 0),
              let newTarget = GISNativeRelocation.testBranchDestination(candidate, at: 0) else { return nil }
        if original.new == 0xd503201f { return original.new }
        guard original.new & 0xfc000000 == 0x14000000 else { return nil }
        var originalImmediate = Int(original.new & 0x03ffffff)
        if originalImmediate & 0x02000000 != 0 { originalImmediate -= 0x04000000 }
        guard originalImmediate * 4 == oldTarget else { return nil }
        return 0x14000000 | (UInt32(truncatingIfNeeded: newTarget / 4) & 0x03ffffff)
    }

    static func build(_ data: Data, sha: String, matches: [GISNativeRelocationMatch]) throws -> GISNativeProposal {
        let byOriginal = Dictionary(grouping: matches, by: \.originalOffset)
        // Reject collisions across the entire catalog, including other groups.
        var byTarget: [UInt64: Int] = [:]
        for match in matches {
            for offset in Set(match.offsets) { byTarget[offset, default: 0] += 1 }
        }
        let groups = try [UInt8(1),2,4,8,16,32].map { option -> GISNativeProposal.Group in
            let plan = try GISNativePlan(GISNativeOptions(rawValue: option))
            var changes: [GISNativeProposal.Change] = [], unresolved: [UInt64] = []
            for edit in plan.edits {
                guard let entries = byOriginal[edit.offset], entries.count == 1,
                      let match = entries.first, match.unique, let offset = match.offsets.first,
                      byTarget[offset] == 1, data.count >= 4,
                      offset % 4 == 0, offset <= UInt64(data.count - 4) else {
                    unresolved.append(edit.offset); continue
                }
                let candidate = data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                    UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: Int(offset), as: UInt32.self))
                }
                guard let replacement = replacement(original: edit, candidate: candidate),
                      replacement != candidate else { unresolved.append(edit.offset); continue }
                changes.append(.init(originalOffset: edit.offset, offset: offset,
                                     oldWord: candidate, newWord: replacement))
            }
            return .init(option: option, expected: plan.edits.count, changes: changes, unresolved: unresolved)
        }
        return .init(sourceSHA256: sha, diagnosticOnly: true, groups: groups)
    }
}
