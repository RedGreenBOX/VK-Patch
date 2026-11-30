import Foundation

/// Read-only inventory. A string reference is not proof of control flow or compatibility.
public struct GISNativeAudit: Codable, Sendable {
    public struct Reference: Codable, Sendable, Equatable {
        public let adrpOffset: UInt64
        public let addOffset: UInt64
    }
    public struct Feature: Codable, Sendable, Identifiable {
        public var id: String { key }
        public let key: String
        public internal(set) var anchors: [UInt64] = []
        public internal(set) var references: [Reference] = []
        public internal(set) var truncated = false
    }
    public let sha256: String?
    public let knownLibrary: Bool
    public let matchedInstructions: Int
    public let expectedInstructions: Int
    public let features: [Feature]
    public let signatures: [GISNativeSignatureMatch]?
    public let relocationSignatures: [GISNativeRelocationMatch]?
    public let proposal: GISNativeProposal?
    public let validatedExecutableSections: Bool?
    public var dynamicEligible: Bool {
        guard error == nil, !knownLibrary, validatedExecutableSections == true,
              let proposal, let matches = relocationSignatures else { return false }
        return matches.count == 22 && matches.allSatisfy(\.unique) &&
            proposal.expected == 22 && proposal.resolved == 22 && proposal.completeGroups == 6
    }
    public var uniqueRelocations: Int { (relocationSignatures ?? []).filter(\.unique).count }
    public var uniqueSignatures: Int { (signatures ?? []).filter(\.unique).count }
    public let sdkCandidates: [String]
    public let sdkInventoryTruncated: Bool
    public let error: String?
    public var found: Int { features.filter { !$0.anchors.isEmpty }.count }
    public var referenced: Int { features.filter { !$0.references.isEmpty }.count }
    public var lines: [String] {
        var result = ["2ГИС · нативная диагностика исходного APK"]
        if let sha256 { result.append("SHA-256: " + sha256) }
        if let error { result.append("Диагностика не завершена: " + error) }
        else {
            result.append("Ключи: \(found)/\(features.count) · Со ссылками: \(referenced)/\(features.count)")
            result.append(knownLibrary ? "Известная библиотека: \(matchedInstructions)/\(expectedInstructions) исходных инструкций совпали." :
                          (dynamicEligible ? "Неизвестная библиотека: доступен экспериментальный режим после согласия." : "Неизвестная библиотека: запись запрещена."))
            if let signatures {
                result.append("Сигнатуры: \(uniqueSignatures)/\(signatures.count) однозначных · \(signatures.filter { $0.offsets.count > 1 }.count) неоднозначных")
            }
            if let relocationSignatures {
                result.append("Маскированные сигнатуры: \(uniqueRelocations)/\(relocationSignatures.count) однозначных · \(relocationSignatures.filter { $0.offsets.count > 1 || $0.searchLimited }.count) неоднозначных или ограниченных")
            }
            if let proposal {
                result.append("План-кандидат: \(proposal.resolved)/\(proposal.expected) инструкций · \(proposal.completeGroups)/\(proposal.groups.count) полных групп · Только диагностика")
            }
            result += features.map { "  \($0.key): \($0.anchors.count) строк, \($0.references.count) кандидатов" + ($0.truncated ? " (лимит)" : "") }
        }
        result.append("Файлы с именами SDK: \(sdkCandidates.count)" + (sdkInventoryTruncated ? "+" : "") + " · Только инвентаризация, удаление не разрешено.")
        return result
    }
}

enum GISNativeScanner {
    static let keys = [
        "features/sber_assistant/available",
        "features/sber_assistant/available_in_nav",
        "features/self_promo/enabled",
        "features/ads_ecom/enabled",
        "features/map/markers/ads_marker_coloring_enabled",
        "features/map/ads_on_viewport_edge_enabled",
        "features/discounts_promo_banner/enabled",
        "features/sidebar_zvuk/enabled",
        "features/zvuk/enabled",
        "features/zvuk/miniPlayerPromo/enabled",
        "features/ads_stories/card_result/enabled"
    ]
    static let maxBytes = 768 * 1024 * 1024
    static let anchorLimit = 64
    static let referenceLimit = 128
    struct Segment {
        let flags: UInt32
        let offset: Int
        let va: UInt64
        let length: Int
    }
    private static let invalid = PatchError("Некорректная ELF64/AArch64-библиотека.")
    static func segments(_ data: Data) throws -> [Segment] {
        guard data.count >= 64, data.count <= maxBytes else { throw invalid }
        return try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func u16(_ i: Int) -> UInt16 { UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt16.self)) }
            func u32(_ i: Int) -> UInt32 { UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt32.self)) }
            func u64(_ i: Int) -> UInt64 { UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt64.self)) }
            guard u32(0) == 0x464c457f, bytes[4] == 2, bytes[5] == 1, bytes[6] == 1,
                  u16(18) == 183, u16(54) == 56 else { throw invalid }
            let ph = u64(32), count = Int(u16(56))
            guard count > 0, count <= 4096, ph <= UInt64(data.count),
                  UInt64(count * 56) <= UInt64(data.count) - ph else { throw invalid }
            var result: [Segment] = []
            for i in 0..<count {
                let p = Int(ph) + i * 56
                guard u32(p) == 1 else { continue }
                let flags = u32(p + 4), offset = u64(p + 8), va = u64(p + 16)
                let length = u64(p + 32), memory = u64(p + 40)
                guard length <= memory, offset <= UInt64(data.count),
                      length <= UInt64(data.count) - offset,
                      va <= UInt64(Int64.max), memory <= UInt64(Int64.max) - va else { throw invalid }
                if length > 0 { result.append(Segment(flags: flags, offset: Int(offset), va: va, length: Int(length))) }
            }
            guard result.contains(where: { $0.flags & 1 != 0 }), result.contains(where: { $0.flags & 4 != 0 }) else { throw invalid }
            let sorted = result.sorted { $0.offset < $1.offset }
            for i in 1..<sorted.count {
                guard sorted[i-1].offset + sorted[i-1].length <= sorted[i].offset else { throw invalid }
            }
            return sorted
        }
    }

    // On Android, .rodata can share an RX PT_LOAD with .text. Prefer
    // validated allocated PROGBITS sections; fall back to PT_LOADs when stripped.
    static func sectionRanges(_ data: Data, loads: [Segment]) -> (strings: [Segment], code: [Segment])? {
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func u16(_ i: Int) -> UInt16 { UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt16.self)) }
            func u32(_ i: Int) -> UInt32 { UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt32.self)) }
            func u64(_ i: Int) -> UInt64 { UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt64.self)) }
            let start = u64(40), count = Int(u16(60))
            guard start > 0, count > 0, count <= 4096, u16(58) == 64,
                  start <= UInt64(data.count), UInt64(count * 64) <= UInt64(data.count) - start else { return nil }
            var strings: [Segment] = [], code: [Segment] = []
            for i in 0..<count {
                let p = Int(start) + i * 64
                let flags = u64(p+8), va = u64(p+16), pos = u64(p+24), len = u64(p+32)
                guard u32(p+4) == 1, flags & 2 != 0, len > 0 else { continue }
                guard pos <= UInt64(data.count), len <= UInt64(data.count) - pos,
                      let load = loads.first(where: { s in
                          let off = UInt64(s.offset)
                          return pos >= off && pos - off <= UInt64(s.length) &&
                              len <= UInt64(s.length) - (pos - off) &&
                              va == s.va + (pos - off) && s.flags & 4 != 0
                      }) else { return nil }
                let s = Segment(flags: load.flags, offset: Int(pos), va: va, length: Int(len))
                if flags & 4 != 0 {
                    guard load.flags & 1 != 0 else { return nil }
                    code.append(s)
                } else { strings.append(s) }
            }
            guard !strings.isEmpty, !code.isEmpty else { return nil }
            let sorted = (strings + code).sorted { $0.offset < $1.offset }
            for i in 1..<sorted.count {
                guard sorted[i-1].offset + sorted[i-1].length <= sorted[i].offset else { return nil }
            }
            return (strings, code)
        }
    }

    static func scan(_ data: Data, keys: [String] = keys) throws -> [GISNativeAudit.Feature] {
        let segments = try segments(data)
        let sections = sectionRanges(data, loads: segments)
        let stringRanges: [Segment]
        let codeRanges: [Segment]
        if let sections {
            stringRanges = sections.strings
            codeRanges = sections.code
        } else {
            stringRanges = segments.filter { $0.flags & 4 != 0 }
            codeRanges = segments.filter { $0.flags & 1 != 0 }
        }
        var features = keys.map { GISNativeAudit.Feature(key: $0) }
        var pages: [UInt64: [UInt64: [Int]]] = [:]
        for (index, key) in keys.enumerated() {
            let needle = Data(key.utf8) + Data([0])
            for s in stringRanges {
                var cursor = s.offset
                let end = s.offset + s.length
                while cursor < end, let range = data.range(of: needle, in: cursor..<end) {
                    if features[index].anchors.count == anchorLimit {
                        features[index].truncated = true
                        break
                    }
                    cursor = range.upperBound
                    let target = s.va + UInt64(range.lowerBound - s.offset)
                    features[index].anchors.append(UInt64(range.lowerBound))
                    pages[target & ~UInt64(4095), default: [:]][target, default: []].append(index)
                }
                if features[index].truncated { break }
            }
        }
        guard !pages.isEmpty else { return features }
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func word(_ i: Int) -> UInt32 { UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt32.self)) }
            for s in codeRanges {
                let alignment = Int((4 - s.va % 4) % 4)
                guard s.length >= alignment + 8 else { continue }
                let end = s.offset + s.length
                for at in stride(from: s.offset + alignment, through: end - 8, by: 4) {
                    let insn = word(at)
                    guard insn & 0x9f000000 == 0x90000000 else { continue }
                    let reg = insn & 31
                    guard reg != 31 else { continue }
                    var imm = Int64(((insn >> 29) & 3) | (((insn >> 5) & 0x7ffff) << 2))
                    if imm & 0x100000 != 0 { imm -= 0x200000 }
                    let pc = s.va + UInt64(at - s.offset)
                    let (page, overflow) = Int64(pc & ~UInt64(4095)).addingReportingOverflow(imm << 12)
                    guard !overflow, page >= 0, let targets = pages[UInt64(page)] else { continue }
                    for step in stride(from: 4, through: min(32, end - at - 4), by: 4) {
                        let add = word(at + step)
                        guard add & 0xffc00000 == 0x91000000, (add >> 5) & 31 == reg else { continue }
                        let target = UInt64(page) + UInt64((add >> 10) & 4095)
                        for index in targets[target] ?? [] {
                            if features[index].references.count == referenceLimit {
                                features[index].truncated = true
                            } else {
                                features[index].references.append(.init(adrpOffset: UInt64(at), addOffset: UInt64(at + step)))
                            }
                        }
                    }
                }
            }
        }
        return features
    }

    static func audit(root: URL, inventory: APKArchive) -> GISNativeAudit {
        let names = inventory.entries.keys.filter { path in
            let name = path.lowercased()
            return ["zvuk", "salute", "sber_assistant", "sberassistant", "sber-salute"].contains { name.contains($0) }
        }.sorted()
        let candidates = Array(names.prefix(256))
        let truncated = names.count > candidates.count
        let all = GISNativeOptions(rawValue: 63)
        var sha: String?
        var expected = 0
        do {
            let plan = try GISNativePlan(all)
            expected = plan.edits.count
            let url = root.appendingPathComponent(GISNativePlan.path)
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard let entry = inventory.entries[GISNativePlan.path],
                  entry.size > 0, entry.size <= UInt64(maxBytes),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  values.fileSize == Int(entry.size),
                  url.resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().appendingPathComponent(GISNativePlan.path).path else {
                throw PatchError("Отсутствует безопасная ARM64-библиотека допустимого размера.")
            }
            let digest = try GISNativePlan.digestFile(url)
            sha = digest
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            guard data.count == Int(entry.size) else { throw invalid }
            let exact = GISNativePlan.matchesOriginal(inventory) && digest == GISNativePlan.originalSHA
            let matched = exact ? plan.edits.filter { edit in
                guard edit.offset <= UInt64(data.count - 4) else { return false }
                let pos = Int(edit.offset)
                return data[pos..<(pos+4)].elementsEqual(GISNativePlan.bytes(edit.old))
            }.count : 0
            let features = try scan(data)
            let signatures = try GISNativeSignatures.scan(data)
            let relocationSignatures = try GISNativeRelocation.scan(data)
            let proposal = try GISNativeProposalBuilder.build(data, sha: digest, matches: relocationSignatures)
            let validated = sectionRanges(data, loads: try segments(data)) != nil
            return GISNativeAudit(sha256: digest, knownLibrary: exact && matched == expected,
                                  matchedInstructions: matched, expectedInstructions: expected,
                                  features: features, signatures: signatures, relocationSignatures: relocationSignatures, proposal: proposal, validatedExecutableSections: validated, sdkCandidates: candidates,
                                  sdkInventoryTruncated: truncated, error: nil)
        } catch {
            return GISNativeAudit(sha256: sha, knownLibrary: false,
                                  matchedInstructions: 0, expectedInstructions: expected,
                                  features: [], signatures: nil, relocationSignatures: nil, proposal: nil, validatedExecutableSections: nil, sdkCandidates: candidates, sdkInventoryTruncated: truncated,
                                  error: error.localizedDescription)
        }
    }
}
