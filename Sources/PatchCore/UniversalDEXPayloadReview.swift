import Foundation

/// Source table metadata for the existing local-edit diagnostic. Payload
/// bytes are compared exactly in the normalized original and signed bodies.
public struct UniversalDEXPayloadPlan: Codable, Sendable {
    public let ordinal: Int
    public let kind: String
    public let source: Int
    public let cases: [Int]
    public let targets: [Int]
    public let elementWidth: Int?
    public let elementCount: Int?
    // Ephemeral source data for comparison only; never export array bytes.
    var sourceWords: [UInt16]? = nil
    private enum CodingKeys: String, CodingKey {
        case ordinal, kind, source, cases, targets, elementWidth, elementCount
    }
}

enum UniversalDEXPayloadReview {
    static let maxTables = 16
    static let maxItems = 2048

    static func integer(_ text:String, bits:Int) -> Int? {
        guard [8,16,32,64].contains(bits) else { return nil }
        var token = text
        if let suffix = token.last, "tTsSlL".contains(suffix) { token.removeLast() }
        let negative = token.hasPrefix("-")
        if negative || token.hasPrefix("+") { token.removeFirst() }
        let hexadecimal = token.hasPrefix("0x") || token.hasPrefix("0X")
        if hexadecimal { token.removeFirst(2) }
        guard !token.isEmpty,let n = UInt64(token,radix:hexadecimal ? 16 : 10) else { return nil }
        let mask:UInt64 = bits == 64 ? UInt64.max : (UInt64(1) << bits)-1
        guard n <= mask,!negative || n <= (mask >> 1)+1 else { return nil }
        let value = negative ? (0 &- n) & mask : n
        switch bits {
        case 8: return Int(Int8(bitPattern:UInt8(value)))
        case 16: return Int(Int16(bitPattern:UInt16(value)))
        case 32: return Int(Int32(bitPattern:UInt32(value)))
        default: return Int(Int64(bitPattern:value))
        }
    }

    struct Pending {
        let ordinal:Int
        let kind:String
        var first:Int? = nil
        var cases:[Int] = []
        var targets:[String] = []
        var width:Int? = nil
        var count = 0
        private var arrayBytes:[UInt8] = []

        init?(ordinal:Int,line:String) {
            let words = line.split(whereSeparator:\.isWhitespace).map(String.init)
            guard let directive = words.first else { return nil }
            self.ordinal = ordinal
            switch directive {
            case ".packed-switch":
                guard words.count == 2,let first = UniversalDEXPayloadReview.integer(words[1],bits:32) else { return nil }
                self.kind = "packed-switch"; self.first = first
            case ".sparse-switch":
                guard words.count == 1 else { return nil }
                self.kind = "sparse-switch"
            case ".array-data":
                guard words.count == 2,let width = UniversalDEXPayloadReview.integer(words[1],bits:32),
                      [1,2,4,8].contains(width) else { return nil }
                self.kind = "array-data"; self.width = width
            default: return nil
            }
        }

        mutating func add(_ line:String) -> Bool {
            guard count < UniversalDEXPayloadReview.maxItems else { return false }
            switch kind {
            case "packed-switch":
                guard UniversalDEXLocalEditReview.label(line),let first,
                      first <= Int(Int32.max)-count else { return false }
                cases.append(first+count); targets.append(line)
            case "sparse-switch":
                let parts = line.components(separatedBy:"->").map { $0.trimmingCharacters(in:.whitespaces) }
                guard parts.count == 2,let value = UniversalDEXPayloadReview.integer(parts[0],bits:32),
                      UniversalDEXLocalEditReview.label(parts[1]),cases.last.map({ $0 < value }) ?? true else { return false }
                cases.append(value); targets.append(parts[1])
            default:
                guard let width,let value = UniversalDEXPayloadReview.integer(line,bits:width*8),
                      width <= 4096-arrayBytes.count else { return false }
                let bits = UInt64(bitPattern:Int64(value))
                for i in 0..<width { arrayBytes.append(UInt8(truncatingIfNeeded:bits >> (i*8))) }
            }
            count += 1
            return true
        }

        var sourceWords:[UInt16]? {
            guard kind == "array-data",let width else { return nil }
            var result:[UInt16] = [0x0300,UInt16(width),UInt16(truncatingIfNeeded:count),UInt16(count>>16)]
            for i in stride(from:0,to:arrayBytes.count,by:2) {
                result.append(UInt16(arrayBytes[i]) | (i+1 < arrayBytes.count ? UInt16(arrayBytes[i+1]) << 8 : 0))
            }
            return result
        }
    }

    static func cost(_ tables:[UniversalDEXPayloadPlan]) -> Int? {
        guard tables.count <= maxTables else { return nil }
        var result = 0
        for table in tables {
            guard table.cases.count == table.targets.count,table.cases.count <= maxItems,
                  (table.elementCount ?? 0) >= 0,(table.elementCount ?? 0) <= maxItems else { return nil }
            if let words = table.sourceWords,words.count > 2052 { return nil }
            result += 1+2*table.cases.count+(table.elementCount ?? 0)+(table.sourceWords?.count ?? 0)
            guard result <= UniversalDEXLocalEditReview.maxFlowEntries else { return nil }
        }
        return result
    }

    static func isTable(_ op:MAXPartialDEX.Op) -> Bool {
        op.words.first == 0x0100 || op.words.first == 0x0300
    }

    /// Reconcile source instruction ordinals with DEX ordinals. Only an
    /// extra, unreferenced single nop directly before a payload, following
    /// a terminal instruction or another payload, can be alignment padding.
    /// No arbitrary nop stripping or instruction reordering.
    static func align(_ body:MAXShortBody.Body,edit:UniversalDEXLocalEdit) -> MAXShortBody.Body? {
        let tables = (edit.tables ?? []).sorted { $0.ordinal < $1.ordinal }
        let actual = body.ops.indices.filter { isTable(body.ops[$0]) }
        guard actual.count == tables.count,cost(tables) != nil else { return nil }
        var removed = Set<Int>()
        var previous = -1
        for (index,table) in zip(actual,tables) {
            guard table.ordinal > previous,table.ordinal < edit.instructionCount else { return nil }
            previous = table.ordinal
            let difference = index-removed.count-table.ordinal
            if difference == 0 { continue }
            guard difference == 1,index >= 2 else { return nil }
            let pad = index-1, op = body.ops[pad], prior = body.ops[pad-1]
            guard op.words == [0],op.reference == nil,op.branch == nil,op.payload.isEmpty,
                  isTable(prior) || [UInt16(0x28),0x0e,0x0f,0x10,0x11,0x27].contains((prior.words.first ?? 0)&0xff),
                  removed.insert(pad).inserted else { return nil }
        }
        guard body.ops.count-removed.count == edit.instructionCount else { return nil }
        if removed.isEmpty { return body }
        var remap:[Int:Int] = [:]
        var ordinal = 0
        for index in body.ops.indices where !removed.contains(index) {
            remap[index] = ordinal; ordinal += 1
        }
        remap[body.ops.count] = ordinal
        var ops:[MAXPartialDEX.Op] = []
        for (index,var op) in body.ops.enumerated() where !removed.contains(index) {
            if let branch = op.branch {
                guard let target = remap[branch],branch < body.ops.count else { return nil }
                op.branch = target
            }
            if !op.payload.isEmpty {
                guard op.payload.count % 2 == 1,let table = remap[op.payload[0]],
                      op.payload[0] < body.ops.count else { return nil }
                op.payload[0] = table
                for pos in stride(from:2,to:op.payload.count,by:2) {
                    guard let target = remap[op.payload[pos]],op.payload[pos] < body.ops.count else { return nil }
                    op.payload[pos] = target
                }
            }
            ops.append(op)
        }
        var regions:[MAXExceptionDEX.Region] = []
        for region in body.exceptionRegions {
            guard !removed.contains(where:{ $0 >= region.start && $0 < region.end }),
                  let start = remap[region.start],let end = remap[region.end] else { return nil }
            var handlers:[MAXExceptionDEX.Handler] = []
            for handler in region.handlers {
                guard let target = remap[handler.target],handler.target < body.ops.count else { return nil }
                handlers.append(.init(type:handler.type,target:target))
            }
            regions.append(.init(start:start,end:end,handlers:handlers))
        }
        return .init(registers:body.registers,incoming:body.incoming,ops:ops,exceptionRegions:regions)
    }

    static func matchesSource(_ body:MAXShortBody.Body,tables:[UniversalDEXPayloadPlan]) -> Bool {
        guard cost(tables) != nil else { return false }
        let payloads = Set(body.ops.indices.filter { isTable(body.ops[$0]) })
        guard payloads == Set(tables.map(\.ordinal)),
              Set(tables.map(\.source)).count == tables.count,
              Set(body.ops.indices.filter { !body.ops[$0].payload.isEmpty }) == Set(tables.map(\.source)) else { return false }
        for table in tables {
            guard body.ops.indices.contains(table.ordinal),body.ops.indices.contains(table.source),
                  table.ordinal != table.source else { return false }
            let op = body.ops[table.source], data = body.ops[table.ordinal]
            var expected = [table.ordinal]
            for (key,target) in zip(table.cases,table.targets) { expected += [key,target] }
            guard op.payload == expected else { return false }
            if table.kind == "array-data" {
                guard op.words.first.map({ $0 & 255 }) == 0x26,
                      let width = table.elementWidth,let count = table.elementCount,
                      data.words.count >= 4,data.words[0] == 0x0300,
                      Int(data.words[1]) == width,
                      Int(UInt32(data.words[2]) | (UInt32(data.words[3]) << 16)) == count,
                      let expected = table.sourceWords,data.words == expected else { return false }
            } else {
                guard ["packed-switch","sparse-switch"].contains(table.kind),
                      op.words.first.map({ $0 & 255 }) == 0x2b,data.words == [0x0100] else { return false }
            }
        }
        return true
    }
}
