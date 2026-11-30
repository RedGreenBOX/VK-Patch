import Foundation

public struct GISNativeVerification: Codable, Sendable {
    public let dynamic: Bool
    public let sourceSHA256: String
    public let resultSHA256: String
    public let instructionCount: Int
}

enum GISDynamicNative {
    private static let refused = PatchError("2ГИС: динамический план не прошёл проверку; APK не создан.")

    // ZIP CRC-32 (IEEE), independent of the rebuilt archive metadata.
    struct CRC32 {
        private static let table: [UInt32] = (0..<256).map { value in
            var c = UInt32(value)
            for _ in 0..<8 { c = (c >> 1) ^ (c & 1 == 1 ? 0xedb88320 : 0) }
            return c
        }
        private var state: UInt32 = .max
        mutating func update(_ data: Data) {
            state = data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                var c = state
                for b in bytes { c = Self.table[Int((c ^ UInt32(b)) & 255)] ^ (c >> 8) }
                return c
            }
        }
        var value: UInt32 { state ^ .max }
    }

    static func approvedEdits(data: Data, options: GISNativeOptions, sha: String,
                              matches: [GISNativeRelocationMatch]) throws -> [GISNativePlan.Edit] {
        let catalog = try GISNativePlan(GISNativeOptions(rawValue: 63))
        guard !options.isEmpty, options.rawValue & 0xc0 == 0,
              matches.count == catalog.edits.count,
              Set(matches.map(\.originalOffset)) == Set(catalog.edits.map(\.offset)),
              matches.allSatisfy(\.unique) else { throw refused }
        let proposal = try GISNativeProposalBuilder.build(data, sha: sha, matches: matches)
        guard proposal.completeGroups == 6, proposal.resolved == catalog.edits.count else { throw refused }
        let chosen = proposal.groups.filter { options.rawValue & $0.option != 0 }
        let edits = chosen.flatMap { $0.changes.map {
            GISNativePlan.Edit(offset: $0.offset, old: $0.oldWord, new: $0.newWord)
        } }.sorted { $0.offset < $1.offset }
        let expected = try GISNativePlan(options).edits.count
        guard edits.count == expected, Set(edits.map(\.offset)).count == expected,
              edits.allSatisfy({ $0.offset % 4 == 0 && $0.old != $0.new }) else { throw refused }
        return edits
    }

    // Independently construct the expected result by streaming the original
    // through an overlay. This is separate from the actual in-place rewrite.
    // 1 MiB blocks and aligned four-byte edits keep words within each block.
    static func expectedFile(source: URL, target: URL, length: UInt64,
                             originalCRC: UInt32, edits: [GISNativePlan.Edit]) throws -> UInt32 {
        guard length >= 4, length <= UInt64(GISNativeScanner.maxBytes),
              !edits.isEmpty, Set(edits.map(\.offset)).count == edits.count,
              edits.allSatisfy({ $0.offset % 4 == 0 && $0.offset <= length - 4 && $0.old != $0.new }) else { throw refused }
        let fm = FileManager.default
        guard !fm.fileExists(atPath: target.path),
              fm.createFile(atPath: target.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw refused }
        var keep = false
        defer { if !keep { try? fm.removeItem(at: target) } }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: target)
        defer { try? output.close() }
        let sorted = edits.sorted { $0.offset < $1.offset }
        var index = 0, position: UInt64 = 0
        var before = CRC32(), after = CRC32()
        while position < length {
            let count = Int(min(1_048_576, length - position))
            guard var chunk = try input.read(upToCount: count), chunk.count == count else { throw refused }
            before.update(chunk)
            while index < sorted.count && sorted[index].offset < position + UInt64(count) {
                let edit = sorted[index]
                guard edit.offset >= position else { throw refused }
                let local = Int(edit.offset - position)
                guard local + 4 <= count,
                      chunk[local..<(local+4)].elementsEqual(GISNativePlan.bytes(edit.old)) else { throw refused }
                chunk.replaceSubrange(local..<(local+4), with: GISNativePlan.bytes(edit.new))
                index += 1
            }
            after.update(chunk)
            try output.write(contentsOf: chunk)
            position += UInt64(count)
        }
        guard index == sorted.count, before.value == originalCRC,
              (try input.read(upToCount: 1) ?? Data()).isEmpty else { throw refused }
        try output.synchronize()
        try output.close()
        keep = true
        return after.value
    }

    static func prepare(root: URL, inventory: APKArchive, options: GISNativeOptions,
                        approvedSHA: String, temporary: URL) throws -> GISNativePlan {
        guard approvedSHA.count == 64, approvedSHA.allSatisfy({ "0123456789abcdef".contains($0) }),
              let entry = inventory.entries[GISNativePlan.path],
              entry.size >= 64, entry.size <= UInt64(GISNativeScanner.maxBytes) else { throw refused }
        let source = try GISNativePlan.verifiedSource(root: root, length: entry.size, sha: approvedSHA)
        // Do not write to the source while it is memory mapped.
        let edits: [GISNativePlan.Edit] = try {
            let data = try Data(contentsOf: source, options: .mappedIfSafe)
            guard UInt64(data.count) == entry.size else { throw refused }
            let loads = try GISNativeScanner.segments(data)
            // Unlike diagnostics, the dynamic writer requires validated sections.
            guard let sections = GISNativeScanner.sectionRanges(data, loads: loads) else { throw refused }
            let matches = GISNativeRelocation.locate(data, ranges: sections.code, loads: loads)
            return try approvedEdits(data: data, options: options, sha: approvedSHA, matches: matches)
        }()
        let crc = try expectedFile(source: source, target: temporary, length: entry.size,
                                   originalCRC: entry.crc, edits: edits)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let sha = try GISNativePlan.digestFile(temporary)
        guard try GISNativePlan.digestFile(source) == approvedSHA else { throw refused }
        let plan = GISNativePlan(dynamicOptions: options, edits: edits, sourceLength: entry.size,
                                 sourceCRC: entry.crc, sourceSHA: approvedSHA, crc: crc, sha: sha)
        try plan.validateOriginal(inventory)
        return plan
    }
}
