import Foundation

/// Instruction-boundary audit of known optional SDK calls. The referenced
/// method is a symbolic DEX target, not proof of dispatch or execution.
public struct UniversalSDKInvokeAudit: Codable, Sendable {
    public struct Edge: Codable, Sendable {
        public let caller: String
        public let target: String
        public let opcode: String
        public let count: Int
    }
    public var bodies = 0
    public var scannedBodies = 0
    public var skippedBodies = 0
    public var scannedWords = 0
    public var sdkCalls = 0
    public var dynamicInvokes = 0
    public var byCategory: [String:Int] = [:]
    public var examples: [Edge] = []
    public var complete: Bool { bodies == scannedBodies && skippedBodies == 0 }
    public var lines: [String] {
        ["Инструкции DEX: \(scannedBodies)/\(bodies) тел, пропущено \(skippedBodies), кодовых слов \(scannedWords).",
         "Известные вызовы необязательных SDK: \(sdkCalls); динамических invoke \(dynamicInvokes). Покрытие " + (complete ? "полное в пределах декодера" : "неполное") + "."] +
        byCategory.keys.sorted().map { "  " + $0 + ": \(byCategory[$0] ?? 0)" } +
        examples.prefix(16).map { "  " + $0.caller + " → " + $0.target + " · " + $0.opcode + " · \($0.count)" } +
        ["Статические инструкции не доказывают выполнение или точный виртуальный dispatch. Рефлексия и native не разрешаются. Отсутствие ребра не разрешает удаление."]
    }
}

enum UniversalSDKInvokeReview {
    static let maxBodyWords = 65_536
    static let maxWords = 50_000_000
    static let maxExamples = 64
    static let maxEdgesPerBody = 4096
    struct Call {
        let index: Int
        let opcode: String
    }
    struct FieldAccess {
        let index: Int
        let opcode: String
        let isStatic: Bool
        let write: Bool
    }
    struct Body {
        var fields: [FieldAccess] = []
        var calls: [Call] = []
        var dynamic = 0
        var instructionCount = 0
        var payloadCount = 0
        var opcodeCounts: [UInt8:Int] = [:]
        var instructionOffsets: [Int] = []
    }
    private static let names = ["invoke-virtual","invoke-super","invoke-direct","invoke-static","invoke-interface"]

    /// DEX 035–040 standard opcodes. Do not scan raw words for opcode
    /// patterns: operands and payload data can contain identical bytes.
    static func decode(_ words:[UInt16],methodCount:Int,fieldCount:Int? = nil, countOpcodes:Bool = false, captureOffsets:Bool = false) -> Body? {
        guard !words.isEmpty,words.count <= maxBodyWords else { return nil }
        var result = Body(), i = 0
        while i < words.count {
            let word = Int(words[i]),op = word & 255
            var width = 0
            switch op {
            case 0:
                switch word {
                case 0: width = 1
                case 0x0100,0x0200:
                    guard i % 2 == 0,i+1 < words.count else { return nil }
                    let n = Int(words[i+1])
                    width = word == 0x0100 ? 4+2*n : 2+4*n
                case 0x0300:
                    guard i % 2 == 0,i+3 < words.count else { return nil }
                    let size = Int(words[i+1])
                    guard [1,2,4,8].contains(size) else { return nil }
                    let n = UInt64(words[i+2]) | (UInt64(words[i+3]) << 16)
                    let length = 4+(n*UInt64(size)+1)/2
                    guard length <= UInt64(words.count-i) else { return nil }
                    width = Int(length)
                default: return nil
                }
            case 0x01,0x04,0x07,0x0a...0x12,0x1d...0x1e,0x21,0x27,0x28,0x7b...0x8f,0xb0...0xcf:
                width = 1
            case 0x02,0x05,0x08,0x13,0x15,0x16,0x19,0x1a,0x1c,0x1f,0x20,0x22,0x23,0x29,0x2d...0x3d,0x44...0x51,0x90...0xaf,0xd0...0xe2,0xfe,0xff:
                width = 2
            case 0x03,0x06,0x09,0x14,0x17,0x1b,0x24...0x26,0x2a...0x2c:
                width = 3
            case 0x18: width = 5
            case 0x52...0x6d:
                width = 2
                guard i+width <= words.count else { return nil }
                if let fieldCount {
                    let index = Int(words[i+1]), group = (op-0x52)/7
                    guard index < fieldCount,result.fields.count+result.calls.count < maxEdgesPerBody else { return nil }
                    let prefix = ["iget","iput","sget","sput"][group]
                    let suffix = ["","-wide","-object","-boolean","-byte","-char","-short"][(op-0x52)%7]
                    result.fields.append(.init(index:index,opcode:prefix+suffix,isStatic:group >= 2,write:group%2 == 1))
                }
            case 0x6e...0x72,0x74...0x78:
                width = 3
                guard i+width <= words.count,result.calls.count+result.fields.count < maxEdgesPerBody else { return nil }
                let index = Int(words[i+1])
                guard index < methodCount else { return nil }
                let range = op >= 0x74
                result.calls.append(.init(index:index,opcode:names[op-(range ? 0x74 : 0x6e)]+(range ? "/range" : "")))
            case 0xfa,0xfb: width = 4; result.dynamic += 1
            case 0xfc,0xfd: width = 3; result.dynamic += 1
            default: return nil
            }
            guard width > 0,width <= words.count-i else { return nil }
            if captureOffsets { result.instructionOffsets.append(i) }
            if countOpcodes {
                if op == 0 && word != 0 { result.payloadCount += 1 }
                else {
                    result.instructionCount += 1
                    result.opcodeCounts[UInt8(op),default:0] += 1
                }
            }
            i += width
        }
        return result
    }

    struct Index {
        var audit = UniversalSDKInvokeAudit()
        private var attemptedWords = 0
        var inventory = UniversalSDKInvokeReconciliation.Inventory()
        mutating func add(caller:String,words:[UInt16]?,methodCount:Int,resolve:(Int)throws->String?) throws {
            audit.bodies += 1
            guard let words,words.count <= maxWords-attemptedWords else { audit.skippedBodies += 1; return }
            attemptedWords += words.count
            guard let body = decode(words,methodCount:methodCount) else { audit.skippedBodies += 1; return }
            var counts:[String:Int] = [:], examples:[String:UniversalSDKInvokeAudit.Edge] = [:]
            var total = 0
            for call in body.calls {
                guard let target = try resolve(call.index),let rule = UniversalModificationRules.rule(target) else { continue }
                total += 1; counts[rule.category.rawValue,default:0] += 1
                if let k = UniversalSDKInvokeReconciliation.key(caller:caller,target:target,opcode:call.opcode) { inventory.add(k) }
                // Only retain a bounded set of sample edges; count all hits.
                let key = target+"|"+call.opcode
                if let existing = examples[key] {
                    examples[key] = .init(caller:caller,target:target,opcode:call.opcode,count:existing.count+1)
                } else if examples.count < maxExamples && audit.examples.count < maxExamples {
                    examples[key] = .init(caller:caller,target:target,opcode:call.opcode,count:1)
                }
            }
            audit.scannedBodies += 1; audit.scannedWords += words.count
            audit.dynamicInvokes += body.dynamic; audit.sdkCalls += total
            for (key,n) in counts { audit.byCategory[key,default:0] += n }
            audit.examples += examples.keys.sorted().prefix(max(0,maxExamples-audit.examples.count)).compactMap { examples[$0] }
        }
    }
}
