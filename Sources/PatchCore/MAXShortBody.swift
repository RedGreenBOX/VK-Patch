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
    public var lines: [String] {
        ["MAX: короткие нецелевые тела — совпало \(equal)/\(compared), отличаются \(different), нет сопоставления \(unavailable).",
         "Инвентарь исходника: \(originalCaptured)/\(originalCodeMethods) тел; только в инвентаре результата: \(candidateOnly).",
         budgetLimited ? "Достигнут лимит диагностики." : "Лимит диагностики не достигнут.",
         "Диагностика, не блокирующая сборку: различия форм инструкций возможны при ассемблировании; остальные тела и Android не проверены."] + examples
    }
}

enum MAXShortBody {
    static let maxUnits = 32
    static let maxBodies = 100_000
    static let maxOps = 750_000
    static let maxReferenceBytes = 64 * 1024 * 1024
    struct Body: Equatable {
        let registers: Int
        let incoming: Int
        let ops: [MAXPartialDEX.Op]
    }
    struct Inventory {
        private(set) var bodies: [String: Body] = [:]
        private(set) var budgetLimited = false
        private var ops = 0
        private var bytes = 0

        mutating func add(_ id: String, _ body: Body) throws {
            guard bodies[id] == nil else { throw PatchError("MAX: повторное объявление короткого метода.") }
            let cost = id.utf8.count + body.ops.reduce(0) { $0 + ($1.reference?.utf8.count ?? 0) }
            guard !budgetLimited, bodies.count < MAXShortBody.maxBodies,
                  body.ops.count <= MAXShortBody.maxOps - ops,
                  cost <= MAXShortBody.maxReferenceBytes - bytes else {
                budgetLimited = true
                return
            }
            bodies[id] = body
            ops += body.ops.count
            bytes += cost
        }
    }

    static func decode(registers: Int, incoming: Int, tries: Int, words: [UInt16],
                       resolve: (MAXPartialDEX.Ref, Int) throws -> String) throws -> Body? {
        var supported = true
        guard let decoded = try MAXPartialDEX.decode(registers: registers, incoming: incoming,
            tries: tries, words: words, shortBody: true, resolve: { kind, index in
                if case .string = kind { supported = false; return "" }
                let symbol = try resolve(kind, index)
                if symbol.isEmpty || !symbol.utf8.allSatisfy({ (0x21...0x7e).contains($0) }) {
                    supported = false
                }
                return symbol
            }), supported else { return nil }
        return .init(registers: decoded.registers, incoming: decoded.incoming, ops: decoded.ops)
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
            examples: examples)
    }
}
