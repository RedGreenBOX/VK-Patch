import Foundation

/// A relocation candidate is diagnostic only. Even a unique result does not
/// establish equivalence of the surrounding function or its dependencies.
public struct GISNativeRelocationMatch: Codable, Sendable, Identifiable {
    public var id: UInt64 { originalOffset }
    public let originalOffset: UInt64
    public let offsets: [UInt64]
    public let searchLimited: Bool
    public var unique: Bool { offsets.count == 1 && !searchLimited }
}

enum GISNativeRelocation {
    // Five instructions at each original TBZ/TBNZ destination, extracted
    // from the exact audited ELF. Other sites must retain their center word.
    static let destinations: [UInt64: [UInt32]] = [
        0x0e88629c: [0xf9400280, 0x52800061, 0xf9400008, 0xf9401908, 0xd63f0100],
        0x0e8868fc: [0xf94006e8, 0x3dc002e0, 0x3d801be0, 0xb4000088, 0x91002101],
        0x0d37d15c: [0xd503201f, 0x10000708, 0x3c808260, 0xf9000268, 0xf94016c8],
        0x0f851454: [0x910143e8, 0x52800020, 0x94ec4bdd, 0xf9402be8, 0xb4000228],
        0x0de14978: [0x910203e8, 0x52800020, 0x95553f2f, 0xf94043e8, 0xb4000228],
        0x0d233c10: [0xf94053f3, 0xb4000173, 0x91002261, 0x92800000, 0x95c620f9],
        0x0c8167b8: [0xf9400ff3, 0xb4000173, 0x91002261, 0x92800000, 0x95ee9614],
        0x0c81ed38: [0x120002a8, 0x14000029, 0x910023e8, 0x52800060, 0x95ad1646],
        0x10c6894c: [0xf9402ff5, 0xf9403ff3, 0x340001ac, 0x394743e8, 0x3707f4a8],
        0x0f853bd0: [0x9101c3e8, 0x52800020, 0x94ec4296, 0xf9403be8, 0xb4003528]
    ]
    // Identical optional-Boolean constructors differ only by their input key.
    static let featureKeys: [UInt64: String] = [
        0x0dcec5f0: "SALUTE_ENABLED",
        0x0dced21c: "ZVUK_ENABLED",
        0x0dced2c0: "ZVUK_PRIME_ENABLED"
    ]
    private static let limit = 50_000

    /// Validate the audited prefix and decode its actual ADRP x1 / ADD x1,x1
    /// address using the segment VA mapping, not the original file offset.
    static func matchesFeatureKey(_ data: Data, center: Int, code: GISNativeScanner.Segment,
                                  loads: [GISNativeScanner.Segment], key: String) -> Bool {
        guard code.offset >= 0, code.offset <= data.count, code.length >= 44,
              code.length <= data.count - code.offset,
              center >= code.offset + 44, center <= code.offset + code.length - 4 else { return false }
        let at = center - 44
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func word(_ i: Int) -> UInt32 {
                UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt32.self))
            }
            let adrp = word(at), add = word(at + 4)
            guard adrp & 0x9f00001f == 0x90000001,
                  add & 0xffc003ff == 0x91000021,
                  word(at + 8) == 0xf9401688,
                  word(at + 12) == 0xf81f83a8,
                  word(at + 16) & 0xfc000000 == 0x94000000,
                  word(at + 20) == 0x52800049,
                  word(at + 24) == 0xa9007e7f else { return false }
            var immediate = Int64(((adrp >> 29) & 3) | (((adrp >> 5) & 0x7ffff) << 2))
            if immediate & 0x100000 != 0 { immediate -= 0x200000 }
            let (pc, pcOverflow) = code.va.addingReportingOverflow(UInt64(at - code.offset))
            guard !pcOverflow, pc <= UInt64(Int64.max) else { return false }
            let (page, pageOverflow) = Int64(pc & ~UInt64(4095)).addingReportingOverflow(immediate << 12)
            guard !pageOverflow, page >= 0 else { return false }
            let target = UInt64(page) + UInt64((add >> 10) & 4095)
            let needle = Data(key.utf8) + Data([0])
            // Require one file-backed, readable, non-writable mapping.
            let mapped = loads.filter { s in
                s.flags & 6 == 4 && s.offset >= 0 && s.offset <= data.count &&
                    s.length >= needle.count && s.length <= data.count - s.offset &&
                    target >= s.va && target - s.va <= UInt64(s.length - needle.count)
            }
            guard mapped.count == 1, let s = mapped.first else { return false }
            let pos = s.offset + Int(target - s.va)
            return data[pos..<(pos + needle.count)].elementsEqual(needle)
        }
    }

    static func wordMask(_ word: UInt32, center: Bool = false) -> UInt32 {
        if center {
            // Preserve opcode, tested register and bit index; ignore imm14.
            return word & 0x7e000000 == 0x36000000 ? 0xfff8001f : .max
        }
        // Only direct BL and ADR/ADRP relocation fields are relaxed.
        // Conditional branches, loads and register operands otherwise stay exact.
        if word & 0xfc000000 == 0x94000000 { return 0xfc000000 }
        if word & 0x1f000000 == 0x10000000 { return 0x9f00001f }
        return .max
    }

    static func testBranchDestination(_ word: UInt32, at: Int) -> Int? {
        guard word & 0x7e000000 == 0x36000000 else { return nil }
        var immediate = Int((word >> 5) & 0x3fff)
        if immediate & 0x2000 != 0 { immediate -= 0x4000 }
        let (target, overflow) = at.addingReportingOverflow(immediate * 4)
        return overflow ? nil : target
    }

    static func locate(_ data: Data, ranges: [GISNativeScanner.Segment],
                       patterns: [GISNativeSignatures.Pattern] = GISNativeSignatures.patterns,
                       loads: [GISNativeScanner.Segment]? = nil) -> [GISNativeRelocationMatch] {
        let mappings = loads ?? ranges
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func word(_ i: Int) -> UInt32 {
                UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: UInt32.self))
            }
            return patterns.map { pattern in
                var matches: [UInt64] = []
                var attempts = 0
                var limited = false
                func result() -> GISNativeRelocationMatch {
                    .init(originalOffset: pattern.offset, offsets: matches, searchLimited: limited)
                }
                guard pattern.bytes.count == 36 else { return result() }
                let reference: [UInt32] = pattern.bytes.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
                    (0..<9).map { UInt32(littleEndian: p.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self)) }
                }
                let masks = reference.enumerated().map { wordMask($0.element, center: $0.offset == 4) }
                let targetWords = destinations[pattern.offset]
                guard masks[4] == .max || targetWords?.count == 5 else { return result() }
                // Search for the longest fully invariant run first, then verify
                // the entire window. Avoid a 22 x full-instruction linear scan.
                var bestStart = 0, bestCount = 0, start = 0, count = 0
                for i in 0..<9 {
                    if masks[i] == .max {
                        if count == 0 { start = i }
                        count += 1
                        if count > bestCount { bestStart = start; bestCount = count }
                    } else { count = 0 }
                }
                guard bestCount >= 2 else { return result() }
                let needle = Data(pattern.bytes[(bestStart * 4)..<((bestStart + bestCount) * 4)])
                for s in ranges where s.flags & 1 != 0 {
                    guard s.offset >= 0, s.offset <= data.count, s.length >= 36,
                          s.length <= data.count - s.offset else { continue }
                    let end = s.offset + s.length
                    var cursor = s.offset
                    while cursor < end, let found = data.range(of: needle, in: cursor..<end) {
                        cursor = found.lowerBound + 1
                        attempts += 1
                        if attempts > limit { limited = true; return result() }
                        let window = found.lowerBound - bestStart * 4
                        guard window >= s.offset, window <= end - 36 else { continue }
                        let alignment = (s.va & 3) + (UInt64(window - s.offset) & 3)
                        guard alignment % 4 == 0 else { continue }
                        guard (0..<9).allSatisfy({ (word(window + $0 * 4) & masks[$0]) == (reference[$0] & masks[$0]) }) else { continue }
                        let center = window + 16
                        if masks[4] != .max {
                            guard let targetWords,
                                  let target = testBranchDestination(word(center), at: center),
                                  target >= s.offset, target <= end - 20,
                                  targetWords.enumerated().allSatisfy({ pair in
                                      let mask = wordMask(pair.element)
                                      return word(target + pair.offset * 4) & mask == pair.element & mask
                                  }) else { continue }
                        }
                        if let key = featureKeys[pattern.offset],
                           !matchesFeatureKey(data, center: center, code: s, loads: mappings, key: key) { continue }
                        let offset = UInt64(center)
                        if !matches.contains(offset) { matches.append(offset) }
                        if matches.count == 2 { return result() }
                    }
                }
                return result()
            }
        }
    }

    static func scan(_ data: Data) throws -> [GISNativeRelocationMatch] {
        let loads = try GISNativeScanner.segments(data)
        let code: [GISNativeScanner.Segment]
        if let sections = GISNativeScanner.sectionRanges(data, loads: loads) {
            code = sections.code
        } else {
            code = loads.filter { $0.flags & 1 != 0 }
        }
        return locate(data, ranges: code, loads: loads)
    }
}
