import Foundation

/// Bounded decoder for the four remaining audited MAX 6936 partial rules.
/// Unknown instruction formats/payloads are rejected, not guessed.
enum MAXPartialDEX {
    enum Ref { case field, method, type, string }
    struct Op: Equatable {
        var words: [UInt16]
        var reference: String? = nil
        var branch: Int? = nil
        var payload: [Int] = []
    }
    struct Body {
        let registers: Int
        let incoming: Int
        let tries: Int
        let offsets: [Int]
        let units: Int
        let ops: [Op]
        var exceptionRegions: [MAXExceptionDEX.Region] = []
        var payloadIndices: Set<Int> = []
    }
    struct Spec {
        let registers: Int
        let tries: Int
        let units: Int
        let offset: Int
        let expected: [Op]
        let replacement: [Op]
    }
    static let specs: [String: Spec] = [
        "Lssk;-><init>()V": .init(registers:4,tries:0,units:77,offset:30,
            expected:[.init(words:[0x1112]),.init(words:[0x315c],reference:"Lssk;->e:Z")],
            replacement:[.init(words:[0x0112]),.init(words:[0x315c],reference:"Lssk;->e:Z")]),
        "Lone/me/android/DailyAnalyticsWorker;->e()Ltka;": .init(registers:13,tries:0,units:347,offset:303,
            expected:[.init(words:[0x5671,0x4751],reference:"Ldra;->i(Ldra;Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;I)V")],
            replacement:[.init(words:[0])]),
        "Lc2n;->d()V": .init(registers:6,tries:1,units:111,offset:97,
            expected:[.init(words:[0x306e,0x0320],reference:"Landroid/app/job/JobScheduler;->enqueue(Landroid/app/job/JobInfo;Landroid/app/job/JobWorkItem;)I")],
            replacement:[.init(words:[0])]),
        "Lru/ok/tracer/upload/SampleUploadWorker;->e()Ltka;": .init(registers:8,tries:2,units:149,offset:122,
            expected:[.init(words:[0x306e,0x0207],reference:MAX6936Profile.profilerOwner + "->f(Ljava/lang/Long;Ljava/lang/String;)Ljava/lang/String;"),
                      .init(words:[0x000c])],
            replacement:[.init(words:[0x0012]),.init(words:[0])])
    ]

    static func decode(registers: Int, incoming: Int, tries: Int, words: [UInt16],
                       shortBody: Bool = false,
                       shortBodyMaxUnits: Int = MAXShortBody.maxUnits,
                       resolve: (Ref, Int) throws -> String) throws -> Body? {
        if shortBody {
            guard !words.isEmpty, words.count <= min(shortBodyMaxUnits,2048),
                  (0...MAXShortBody.maxRegisters).contains(registers), (0...registers).contains(incoming), (0...8).contains(tries) else { return nil }
        } else {
            guard !words.isEmpty, words.count <= 1024, registers > 0, registers <= 32,
                  incoming == 1, (0...8).contains(tries) else { return nil }
        }
        var offsets: [Int] = [], ops: [Op] = [], i = 0
        var tables: [Int: MAXDEXPayload.Table] = [:]
        var tableRefs: [Int: Int] = [:]
        while i < words.count {
            let first = words[i], opcode = Int(first & 0xff)
            if opcode == 0 && first != 0 {
                guard shortBody, let table = MAXDEXPayload.read(words, at: i) else { return nil }
                tables[i] = table
                offsets.append(i)
                ops.append(.init(words: table.kind == 0x0300 ? table.dataWords : [0x0100]))
                i += table.width
                continue
            }
            let width: Int
            switch opcode {
            case 0x00: guard first == 0 else { return nil }; width = 1
            case 0x01,0x04,0x07,0x0a...0x12,0x1d,0x1e,0x27,0x28: width = 1
            case 0x02,0x05,0x08,0x13,0x15,0x16,0x19,0x1a,0x1c,0x1f,0x20,0x22,0x23,
                 0x29,0x2d...0x3d,0x44...0x6d,0x90...0xaf,0xd0...0xe2: width = 2
            case 0x03,0x06,0x09,0x14,0x17,0x1b,0x2a,0x6e...0x72,0x74...0x78: width = 3
            case 0x21: guard shortBody else { return nil }; width = 1
            case 0x24,0x25,0x26,0x2b,0x2c: guard shortBody else { return nil }; width = 3
            case 0x18: width = 5
            case 0x7b...0x8f,0xb0...0xcf: width = 1
            default: return nil
            }
            guard width <= words.count - i else { return nil }
            var op = Op(words:Array(words[i..<(i+width)]))
            switch opcode {
            case 0x1a,0x1b:
                let index = opcode == 0x1a ? Int(words[i+1]) : Int(words[i+1]) | (Int(words[i+2]) << 16)
                op.reference = try resolve(.string,index)
                op.words = [(first & 0xff00) | 0x1a]
            case 0x1c,0x1f,0x20,0x22,0x23:
                op.reference = try resolve(.type,Int(words[i+1]))
                op.words = [first]
            case 0x24,0x25:
                op.reference = try resolve(.type,Int(words[i+1]))
                op.words = [first,words[i+2]]
            case 0x52...0x6d:
                op.reference = try resolve(.field,Int(words[i+1]))
                op.words = [first]
            case 0x6e...0x72,0x74...0x78:
                op.reference = try resolve(.method,Int(words[i+1]))
                op.words = [first,words[i+2]]
            case 0x26,0x2b,0x2c:
                guard Int(first >> 8) < registers else { return nil }
                tableRefs[ops.count] = i + MAXDEXPayload.signed32(words[i+1], words[i+2])
                op.words = [(first & 0xff00) | (opcode == 0x26 ? 0x26 : 0x2b)]
            case 0x28,0x29,0x2a:
                let delta: Int
                if opcode == 0x28 { delta = Int(Int8(bitPattern:UInt8(first >> 8))) }
                else if opcode == 0x29 { delta = Int(Int16(bitPattern:words[i+1])) }
                else { delta = Int(Int32(bitPattern:UInt32(words[i+1]) | (UInt32(words[i+2]) << 16))) }
                op.words = [0x0028]; op.branch = i+delta
            case 0x32...0x3d:
                op.words = [first]; op.branch = i+Int(Int16(bitPattern:words[i+1]))
            default: break
            }
            offsets.append(i); ops.append(op); i += width
        }
        let indices = Dictionary(uniqueKeysWithValues:offsets.enumerated().map { ($0.element,$0.offset) })
        for i in ops.indices {
            if let target = ops[i].branch {
                guard let index = indices[target], tables[target] == nil else { return nil }
                ops[i].branch = index
            }
        }
        var used = Set<Int>(), payloadIndices = Set<Int>()
        for (index, address) in tableRefs {
            guard let table = tables[address], let payloadIndex = indices[address],
                  used.insert(address).inserted, index+1 < ops.count,
                  tables[offsets[index+1]] == nil else { return nil }
            let opcode = words[offsets[index]] & 0xff
            let expected: UInt16 = opcode == 0x26 ? 0x0300 : (opcode == 0x2b ? 0x0100 : 0x0200)
            guard table.kind == expected else { return nil }
            var values = [payloadIndex]
            for (key, delta) in zip(table.keys,table.relativeTargets) {
                let target = offsets[index] + delta
                guard let destination = indices[target], tables[target] == nil else { return nil }
                values += [key,destination]
            }
            ops[index].payload = values
            payloadIndices.insert(payloadIndex)
        }
        guard used.count == tables.count else { return nil }
        // Payload placement is retained in the comparison. Do not normalize
        // alignment NOPs or infer equivalence of arbitrary control-flow.
        return .init(registers:registers,incoming:incoming,tries:tries,offsets:offsets,units:words.count,
                     ops:ops,payloadIndices:payloadIndices)
    }

    static func expectedBody(id: String, original: Body) -> [Op]? {
        guard let spec = specs[id], original.registers == spec.registers,
              original.incoming == 1, original.tries == spec.tries, original.units == spec.units,
              let at = original.offsets.firstIndex(of:spec.offset),
              spec.expected.count <= original.ops.count-at,
              Array(original.ops[at..<(at+spec.expected.count)]) == spec.expected,
              spec.expected.count == spec.replacement.count else { return nil }
        var result = original.ops
        result.replaceSubrange(at..<(at+spec.expected.count),with:spec.replacement)
        return result
    }

    static func verify(original: [String: Body], rebuilt: [String: Body], selected: Set<String>) throws -> Int {
        let targets = selected.intersection(specs.keys)
        for id in targets.sorted() {
            guard let before = original[id], let after = rebuilt[id],
                  let expected = expectedBody(id:id,original:before),
                  after.registers == before.registers, after.incoming == before.incoming,
                  after.tries == before.tries, after.ops == expected,
                  before.exceptionRegions.count == before.tries,
                  after.exceptionRegions == before.exceptionRegions else {
                throw PatchError("MAX: частичное изменение инструкций не подтверждено: " + id)
            }
        }
        for (id,before) in original where !targets.contains(id) {
            guard let after = rebuilt[id], before.ops == after.ops,
                  before.registers == after.registers, before.incoming == after.incoming,
                  before.tries == after.tries,
                  before.exceptionRegions.count == before.tries,
                  before.exceptionRegions == after.exceptionRegions else {
                throw PatchError("MAX: непредусмотренное изменение инструкций: " + id)
            }
        }
        return targets.count
    }
}
