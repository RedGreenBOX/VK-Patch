import Foundation

public struct UniversalNativeLinks: Codable, Sendable {
    public struct Registration: Codable, Sendable {
        public let tableVA: UInt64
        public let name: String
        public let signature: String
        public let functionVA: UInt64
    }
    public struct Edge: Codable, Sendable {
        public let callerOffset: UInt64
        public let callerVA: UInt64
        public let targetVA: UInt64
    }
    public let relativeSlots: Int
    public let registrationCandidates: Int
    public let registrations: [Registration]
    public let registrationLimited: Bool
    public let directCalls: Int
    public let edges: [Edge]
    public let registerNativesCandidates: Int
    public let registerNativesOffsets: [UInt64]
    public let codeScanned: Bool
    public let sectionsValidated: Bool
    public var lines: [String] {
        var result = ["  JNI-таблицы: \(registrationCandidates) кандидатов, RELATIVE \(relativeSlots)" + (registrationLimited ? " (лимит; список неполный)" : ""),
                      "  BL к JNI: \(directCalls), кандидаты RegisterNatives: \(registerNativesCandidates)" + (codeScanned ? "" : " (код не проверен)")]
        if !sectionsValidated { result.append("  JNI: нет проверенных секций кода/данных.") }
        for item in registrations.prefix(16) {
            result.append("  \(item.name)\(item.signature) → VA 0x" + String(item.functionVA,radix:16) + " (таблица-кандидат)")
        }
        return result
    }
}

/// A candidate table needs three consecutive, explicitly relocated pointers
/// into validated data/data/code sections. We do not infer a Java owner
/// or claim that RegisterNatives is actually executed.
enum UniversalNativeJNI {
    static let maxRelativeSlots = 200_000
    static let maxTargets = 4096
    static let maxExamples = 128

    struct RelativeIndex {
        private(set) var slots: [UInt64:UInt64] = [:]
        private var ambiguous = Set<UInt64>()
        private(set) var limited = false
        mutating func insert(_ slot: UInt64, target: UInt64) {
            guard !limited else { return }
            if slots[slot] != nil {
                slots.removeValue(forKey:slot)
                ambiguous.insert(slot)
            } else if !ambiguous.contains(slot) {
                slots[slot] = target
            }
            if slots.count+ambiguous.count > UniversalNativeJNI.maxRelativeSlots {
                slots.removeAll()
                ambiguous.removeAll()
                limited = true
            }
        }
        // Non-relative relocations at the same slot must invalidate a
        // putative pointer even when their record precedes RELATIVE.
        mutating func invalidate(_ slot: UInt64) {
            guard !limited else { return }
            slots.removeValue(forKey:slot)
            ambiguous.insert(slot)
            if slots.count+ambiguous.count > UniversalNativeJNI.maxRelativeSlots {
                slots.removeAll(); ambiguous.removeAll(); limited = true
            }
        }
    }

    private struct Ranges {
        let sections: [GISNativeScanner.Segment]
        init?(_ input: [GISNativeScanner.Segment]) {
            sections = input.sorted { $0.va < $1.va }
            for (a,b) in zip(sections,sections.dropFirst()) {
                guard a.va+UInt64(a.length) <= b.va else { return nil }
            }
        }
        func locate(_ address: UInt64, size: Int) -> (offset:Int,remaining:Int)? {
            var low = 0, high = sections.count
            while low < high {
                let mid = low+(high-low)/2
                if sections[mid].va <= address { low = mid+1 } else { high = mid }
            }
            guard low > 0 else { return nil }
            let section = sections[low-1], delta = address-section.va
            guard delta <= UInt64(section.length), size <= section.length-Int(delta) else { return nil }
            return (section.offset+Int(delta),section.length-Int(delta))
        }
    }

    static func methodName(_ name: String) -> Bool {
        let bytes = name.utf8
        func letter(_ c: UInt8) -> Bool { (65...90).contains(c) || (97...122).contains(c) || c == 95 || c == 36 }
        guard let first = bytes.first, bytes.count <= 128, letter(first) else { return false }
        return bytes.dropFirst().allSatisfy { letter($0) || (48...57).contains($0) }
    }
    static func methodSignature(_ signature: String) -> Bool {
        let bytes = Array(signature.utf8)
        guard bytes.count >= 3, bytes.count <= 512, bytes[0] == 40 else { return false }
        var i = 1
        func type(allowVoid: Bool) -> Bool {
            var dimensions = 0
            while i < bytes.count && bytes[i] == 91 { dimensions += 1; i += 1 }
            guard i < bytes.count, dimensions <= 255 else { return false }
            let c = bytes[i]; i += 1
            if c == 86 { return allowVoid && dimensions == 0 }
            if [UInt8(90),66,83,67,73,74,70,68].contains(c) { return true }
            guard c == 76 else { return false }
            var part = 0
            while i < bytes.count && bytes[i] != 59 {
                let ch = bytes[i]; i += 1
                if ch == 47 {
                    guard part > 0 else { return false }
                    part = 0
                } else {
                    guard (65...90).contains(ch) || (97...122).contains(ch) || (48...57).contains(ch) || ch == 95 || ch == 36 else { return false }
                    part += 1
                }
            }
            guard i < bytes.count, part > 0 else { return false }
            i += 1
            return true
        }
        while i < bytes.count && bytes[i] != 41 {
            guard type(allowVoid:false) else { return false }
        }
        guard i < bytes.count, bytes[i] == 41 else { return false }
        i += 1
        return type(allowVoid:true) && i == bytes.count
    }

    static func inspect(_ data: Data, loads: [GISNativeScanner.Segment],
                        relative: RelativeIndex, exports: Set<UInt64>, scanCode: Bool) -> UniversalNativeLinks {
        guard let sections = GISNativeScanner.sectionRanges(data,loads:loads),
              let dataRanges = Ranges(sections.strings), let codeRanges = Ranges(sections.code) else {
            return .init(relativeSlots:relative.slots.count,registrationCandidates:0,registrations:[],
                         registrationLimited:relative.limited,directCalls:0,edges:[],
                         registerNativesCandidates:0,registerNativesOffsets:[],codeScanned:false,sectionsValidated:false)
        }
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func cstring(_ address: UInt64, limit: Int) -> String? {
                guard let location = dataRanges.locate(address,size:1) else { return nil }
                let length = min(location.remaining,limit+1)
                var n = 0
                while n < length && bytes[location.offset+n] != 0 { n += 1 }
                guard n > 0, n < length, n <= limit else { return nil }
                return String(bytes:bytes[location.offset..<(location.offset+n)],encoding:.utf8)
            }
            var registrations: [UniversalNativeLinks.Registration] = []
            var registrationCount = 0, limited = relative.limited
            var targets = Set(exports.sorted().prefix(maxTargets))
            if exports.count > maxTargets { limited = true }
            if !relative.limited {
                for slot in relative.slots.keys.sorted() {
                    guard slot % 8 == 0, slot <= UInt64.max-24,
                          dataRanges.locate(slot,size:24) != nil,
                          let nameVA = relative.slots[slot],
                          let sigVA = relative.slots[slot+8],
                          let functionVA = relative.slots[slot+16],
                          functionVA % 4 == 0, codeRanges.locate(functionVA,size:4) != nil,
                          let name = cstring(nameVA,limit:128), methodName(name),
                          let sig = cstring(sigVA,limit:512), methodSignature(sig) else { continue }
                    registrationCount += 1
                    if registrations.count < maxExamples {
                        registrations.append(.init(tableVA:slot,name:name,signature:sig,functionVA:functionVA))
                    }
                    if targets.count < maxTargets { targets.insert(functionVA) }
                    else if !targets.contains(functionVA) { limited = true }
                }
            }
            if registrationCount > maxExamples { limited = true }
            var edges: [UniversalNativeLinks.Edge] = [], calls = 0, registrationOffsets: [UInt64] = [], registerCalls = 0
            if scanCode {
                for section in sections.code {
                    let align = Int((4-section.va%4)%4), end = section.offset+section.length
                    guard section.length >= align+4 else { continue }
                    for at in stride(from:section.offset+align,through:end-4,by:4) {
                        let word = UInt32(littleEndian:bytes.loadUnaligned(fromByteOffset:at,as:UInt32.self))
                        let pc = section.va+UInt64(at-section.offset)
                        if word & 0xfc000000 == 0x94000000 {
                            var imm = Int64(word & 0x03ffffff)
                            if imm & 0x02000000 != 0 { imm -= 0x04000000 }
                            let (target,overflow) = Int64(pc).addingReportingOverflow(imm*4)
                            if !overflow, target >= 0, targets.contains(UInt64(target)) {
                                calls += 1
                                if edges.count < maxExamples {
                                    edges.append(.init(callerOffset:UInt64(at),callerVA:pc,targetVA:UInt64(target)))
                                }
                            }
                        }
                        // JNIEnv function table index 215, ARM64 pointer size 8.
                        // Adjacent LDR/BLR is merely a shape candidate; the
                        // base register's JNIEnv provenance is not established.
                        if at <= end-8, word & 0xffc00000 == 0xf9400000,
                           (word>>10)&0xfff == 215, word&31 != 31, (word>>5)&31 != 31 {
                            let next = UInt32(littleEndian:bytes.loadUnaligned(fromByteOffset:at+4,as:UInt32.self))
                            if next & 0xfffffc1f == 0xd63f0000 && (next>>5)&31 == word&31 {
                                registerCalls += 1
                                if registrationOffsets.count < maxExamples { registrationOffsets.append(UInt64(at+4)) }
                            }
                        }
                    }
                }
            }
            return .init(relativeSlots:relative.slots.count,registrationCandidates:registrationCount,registrations:registrations,
                         registrationLimited:limited,directCalls:calls,edges:edges,
                         registerNativesCandidates:registerCalls,registerNativesOffsets:registrationOffsets,
                         codeScanned:scanCode,sectionsValidated:true)
        }
    }
}
