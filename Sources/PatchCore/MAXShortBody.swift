import Foundation

public struct MAXShortBodyAudit: Codable, Sendable {
    public let originalCodeMethods: Int
    public let originalCaptured: Int
    public let compared: Int
    public let equal: Int
    public let different: Int
    public let unavailable: Int
    public let candidateOnly: Int
    public let budgetLimited: Bool
    public let examples: [String]
    public var originalEncodedBytes: Int? = nil
    public var candidateEncodedBytes: Int? = nil
    public var lines: [String] {
        ["MAX: короткие нецелевые тела — совпало \(equal)/\(compared), отличаются \(different), нет сопоставления \(unavailable).",
         "Инвентарь исходника: \(originalCaptured)/\(originalCodeMethods) тел; только в инвентаре результата: \(candidateOnly).",
         budgetLimited ? "Достигнут лимит диагностики." : "Лимит диагностики не достигнут.",
         "Диагностика, не блокирующая сборку: различия форм инструкций возможны при ассемблировании; остальные тела и Android не проверены."] + (originalEncodedBytes.map { ["MAX: объём компактных записей исходника \($0) байт; результата \(candidateEncodedBytes ?? 0) байт."] } ?? []) + examples
    }
}

enum MAXShortBody {
    static let maxUnits = 512
    static let maxRegisters = 256
    static let maxBodies = 120_000
    static let maxOps = 2_500_000
    static let maxEncodedBytes = 160 * 1024 * 1024
    static let maxPayloadItems = 1_000_000
    static let maxReferenceBytes = 64 * 1024 * 1024
    struct Body: Equatable {
        let registers: Int
        let incoming: Int
        let ops: [MAXPartialDEX.Op]
        let exceptionRegions: [MAXExceptionDEX.Region]
    }
    // Exact, self-delimiting binary representation of normalized bodies.
    // No digest collisions; no persistence or export of instruction/string data.
    static func encode(_ body: Body) -> Data {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(16 + body.ops.count * 12)
        func integer(_ value: Int) {
            var n = UInt64(bitPattern: Int64(value)).littleEndian
            withUnsafeBytes(of: &n) { bytes.append(contentsOf: $0) }
        }
        func word(_ value: UInt16) {
            bytes.append(UInt8(truncatingIfNeeded: value))
            bytes.append(UInt8(truncatingIfNeeded: value >> 8))
        }
        func optionalString(_ value: String?) {
            guard let value else { integer(-1); return }
            integer(value.utf8.count)
            bytes.append(contentsOf: value.utf8)
        }
        integer(body.registers)
        integer(body.incoming)
        integer(body.ops.count)
        for op in body.ops {
            integer(op.words.count)
            for w in op.words { word(w) }
            optionalString(op.reference)
            integer(op.branch ?? -1)
            integer(op.payload.count)
            for item in op.payload { integer(item) }
        }
        integer(body.exceptionRegions.count)
        for region in body.exceptionRegions {
            integer(region.start)
            integer(region.end)
            integer(region.handlers.count)
            for handler in region.handlers {
                optionalString(handler.type)
                integer(handler.target)
            }
        }
        return Data(bytes)
    }

    struct Inventory {
        private(set) var bodies: [String: Data] = [:]
        private(set) var budgetLimited = false
        private var ops = 0
        private var bytes = 0
        private var payloadItems = 0
        private(set) var encodedBytes = 0
        private var retainedBytes = 0

        mutating func add(_ id: String, _ body: Body) throws {
            guard bodies[id] == nil else { throw PatchError("MAX: повторное объявление короткого метода.") }
            let referenceCost: Int = body.ops.reduce(0) { total, op in
                total + (op.reference?.utf8.count ?? 0)
            }
            var exceptionCost = 0
            for region in body.exceptionRegions {
                for handler in region.handlers { exceptionCost += handler.type?.utf8.count ?? 0 }
            }
            let cost = id.utf8.count + referenceCost + exceptionCost
            let extra = body.ops.reduce(0) { sum, op in
                sum + op.payload.count + (op.words.first == 0x0300 ? op.words.count : 0)
            } + body.exceptionRegions.reduce(0) { $0 + 2 + 2 * $1.handlers.count }
            guard !budgetLimited, bodies.count < MAXShortBody.maxBodies,
                  body.ops.count <= MAXShortBody.maxOps - ops,
                  cost <= MAXShortBody.maxReferenceBytes - bytes,
                  extra <= MAXShortBody.maxPayloadItems - payloadItems else {
                budgetLimited = true
                return
            }
            let encoded = MAXShortBody.encode(body)
            let storageCost = encoded.count + id.utf8.count
            guard storageCost <= MAXShortBody.maxEncodedBytes - retainedBytes else {
                budgetLimited = true
                return
            }
            bodies[id] = encoded
            encodedBytes += encoded.count
            retainedBytes += storageCost
            ops += body.ops.count
            bytes += cost
            payloadItems += extra
        }
    }

    static func decode(registers: Int, incoming: Int, tries: Int, words: [UInt16],
                       readExceptions: ((MAXPartialDEX.Body) throws -> [MAXExceptionDEX.Region])? = nil,
                       maxUnits: Int = MAXShortBody.maxUnits,
                       resolve: (MAXPartialDEX.Ref, Int) throws -> String) throws -> Body? {
        var supported = true
        guard let decoded = try MAXPartialDEX.decode(registers: registers, incoming: incoming,
            tries: tries, words: words, shortBody: true, shortBodyMaxUnits:maxUnits, resolve: { kind, index in
                let symbol = try resolve(kind, index)
                if case .string = kind {
                    // The DEX reader supplies a lossless ASCII token of the
                    // exact UTF-16 units. Values never appear in reports.
                    if symbol.utf8.count > MAXDEXString.maxTokenBytes || !symbol.utf8.allSatisfy({ (1...127).contains($0) }) {
                        supported = false
                    }
                } else if symbol.isEmpty || !symbol.utf8.allSatisfy({ (0x21...0x7e).contains($0) }) {
                    supported = false
                }
                return symbol
            }), supported else { return nil }
        var ops: [MAXPartialDEX.Op] = []
        ops.reserveCapacity(decoded.ops.count)
        for op in decoded.ops {
            guard let normalized = normalize(op, registers: registers) else { return nil }
            ops.append(normalized)
        }
        var regions: [MAXExceptionDEX.Region] = []
        if tries > 0 {
            guard let readExceptions, let parsed = try? readExceptions(decoded), parsed.count == tries,
                  parsed.allSatisfy({ region in
                      region.start >= 0 && region.start < region.end && region.end <= ops.count &&
                      !decoded.payloadIndices.contains(where: { $0 >= region.start && $0 < region.end }) &&
                      region.handlers.allSatisfy { handler in
                          handler.target >= 0 && handler.target < ops.count &&
                          !decoded.payloadIndices.contains(handler.target) &&
                          (handler.type?.utf8.allSatisfy { (0x21...0x7e).contains($0) } ?? true)
                      }
                  }) else { return nil }
            regions = parsed
        }
        return .init(registers: decoded.registers, incoming: decoded.incoming, ops: ops, exceptionRegions: regions)
    }

    // Normalize only equivalent encoding forms in diagnostic bodies.
    // The exact target-rule verifier retains the original instruction words.
    static func normalize(_ op: MAXPartialDEX.Op, registers: Int) -> MAXPartialDEX.Op? {
        let w = op.words
        guard let first = w.first else { return nil }
        let opcode = Int(first & 0xff)
        var result = op
        func valid(_ register: UInt16, wide: Bool = false) -> Bool {
            Int(register) + (wide ? 1 : 0) < registers
        }
        switch opcode {
        case 0x01...0x09:
            let base = ((opcode - 1) / 3) * 3 + 1
            let form = opcode - base
            let destination: UInt16
            let source: UInt16
            switch form {
            case 0:
                guard w.count == 1 else { return nil }
                destination = (first >> 8) & 15; source = first >> 12
            case 1:
                guard w.count == 2 else { return nil }
                destination = first >> 8; source = w[1]
            default:
                guard w.count == 3, first >> 8 == 0 else { return nil }
                destination = w[1]; source = w[2]
            }
            guard valid(destination, wide: base == 4), valid(source, wide: base == 4) else { return nil }
            result.words = [UInt16(base), destination, source]
        case 0x12...0x19:
            let wide = opcode >= 0x16
            let destination = opcode == 0x12 ? (first >> 8) & 15 : first >> 8
            guard valid(destination, wide: wide) else { return nil }
            let value: UInt64
            switch opcode {
            case 0x12:
                guard w.count == 1 else { return nil }
                let nibble = Int64(first >> 12)
                value = UInt64(bitPattern: nibble >= 8 ? nibble - 16 : nibble)
            case 0x13, 0x16:
                guard w.count == 2 else { return nil }
                value = UInt64(bitPattern: Int64(Int16(bitPattern: w[1])))
            case 0x14, 0x17:
                guard w.count == 3 else { return nil }
                let bits = UInt32(w[1]) | (UInt32(w[2]) << 16)
                value = UInt64(bitPattern: Int64(Int32(bitPattern: bits)))
            case 0x15:
                guard w.count == 2 else { return nil }
                value = UInt64(w[1]) << 16
            case 0x18:
                guard w.count == 5 else { return nil }
                value = UInt64(w[1]) | (UInt64(w[2]) << 16) | (UInt64(w[3]) << 32) | (UInt64(w[4]) << 48)
            case 0x19:
                guard w.count == 2 else { return nil }
                value = UInt64(w[1]) << 48
            default: return nil
            }
            result.words = [wide ? 0x18 : 0x14, destination, UInt16(truncatingIfNeeded: value),
                            UInt16(truncatingIfNeeded: value >> 16)]
            if wide {
                result.words += [UInt16(truncatingIfNeeded: value >> 32), UInt16(truncatingIfNeeded: value >> 48)]
            }
        case 0x90...0xaf, 0xb0...0xcf:
            // Three-register and /2addr forms encode the same ordered
            // operation. Preserve operand order (not all ops commute).
            let two = opcode >= 0xb0
            let canonical = two ? opcode - 0x20 : opcode
            guard w.count == (two ? 1 : 2) else { return nil }
            let destination = two ? (first >> 8) & 15 : first >> 8
            let left = two ? destination : w[1] & 255
            let right = two ? first >> 12 : w[1] >> 8
            let wide = (0x9b...0xa5).contains(canonical) || (0xab...0xaf).contains(canonical)
            let shift = (0xa3...0xa5).contains(canonical)
            guard valid(destination, wide: wide), valid(left, wide: wide),
                  valid(right, wide: wide && !shift) else { return nil }
            result.words = [UInt16(canonical), destination, left, right]
        case 0x21:
            guard w.count == 1, valid((first >> 8) & 15), valid(first >> 12) else { return nil }
        case 0x24, 0x25, 0x6e...0x72, 0x74...0x78:
            // Decoder has already replaced the DEX method index with a
            // symbolic reference; words now contain opcode and register word.
            guard w.count == 2, op.reference != nil else { return nil }
            let array = opcode == 0x24 || opcode == 0x25
            if array { guard op.reference?.hasPrefix("[") == true else { return nil } }
            let range = opcode == 0x25 || opcode >= 0x74
            let count = range ? Int(first >> 8) : Int(first >> 12)
            let arguments: [UInt16]
            if range {
                guard count <= registers, count == 0 || Int(w[1]) <= registers - count else { return nil }
                arguments = (0..<count).map { w[1] + UInt16($0) }
            } else {
                guard count <= 5 else { return nil }
                let packed = w[1]
                arguments = Array([packed & 15, (packed >> 4) & 15, (packed >> 8) & 15,
                                   packed >> 12, (first >> 8) & 15].prefix(count))
            }
            guard arguments.allSatisfy({ valid($0) }) else { return nil }
            let canonicalOpcode = array ? 0x24 : (range ? opcode - 6 : opcode)
            result.words = [UInt16(canonicalOpcode), UInt16(count)] + arguments
        default: break
        }
        return result
    }

    static func compare(original: Inventory, rebuilt: Inventory, originalCodeMethods: Int) -> MAXShortBodyAudit {
        var equal = 0, different = 0, unavailable = 0
        var examples: [String] = []
        for id in original.bodies.keys.sorted() {
            guard let before = original.bodies[id] else { continue }
            if let after = rebuilt.bodies[id] {
                if before == after { equal += 1 }
                else {
                    different += 1
                    if examples.count < 24 { examples.append("Отличается: " + id) }
                }
            } else {
                unavailable += 1
                if examples.count < 24 { examples.append("Нет сопоставимого тела: " + id) }
            }
        }
        let candidateOnly = rebuilt.bodies.keys.reduce(0) { $0 + (original.bodies[$1] == nil ? 1 : 0) }
        return .init(originalCodeMethods: originalCodeMethods, originalCaptured: original.bodies.count,
            compared: equal + different, equal: equal, different: different, unavailable: unavailable,
            candidateOnly: candidateOnly, budgetLimited: original.budgetLimited || rebuilt.budgetLimited,
            examples: examples, originalEncodedBytes: original.encodedBytes,
            candidateEncodedBytes: rebuilt.encodedBytes)
    }
}
