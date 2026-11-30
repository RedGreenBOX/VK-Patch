import Foundation

public struct GISMusicMemberAudit: Codable, Sendable {
    public let declaredFields: Int
    public let declaredMethods: Int
    public let constructors: Int
    public let staticInitializers: Int
    public let privateFields: Int
    public let privateMethods: Int
    public let scannedClasses: Int
    public let privateFieldsWithoutMemberReference: Int
    public let privateMethodsWithoutMemberReference: Int
    public let isolatedFieldCandidates: [String]
    public let isolatedMethodCandidates: [String]

    public var lines: [String] {
        [
            "Звук · объявлено \(declaredFields) полей, \(declaredMethods) методов, из них \(constructors) конструкторов и \(staticInitializers) статических инициализаторов",
            "Приватные поля \(privateFields), обычные приватные методы \(privateMethods); проверено \(scannedClasses) классов",
            "Без прямой ссылки по имени: \(privateFieldsWithoutMemberReference) полей, \(privateMethodsWithoutMemberReference) методов",
            "В выбранных изолированных группах: \(isolatedFieldCandidates.count) полей и \(isolatedMethodCandidates.count) методов для проверки. Кандидаты требуют отдельной проверки."
        ]
    }
}

enum GISMusicMembers {
    private static let invalid = PatchError("2ГИС: изменился состав или структура оставшихся объявлений SDK.")
    struct Field: Equatable {
        let flags: Int
        let isStatic: Bool
    }
    struct Shape: Equatable {
        let flags: Int
        let superclass: String?
        let interfaces: [String]
    }

    /// Match owner and member name, ignoring overloads deliberately. Keep
    /// comments, encoded member references and string literals as evidence.
    /// This is not a proof of absence of runtime access.
    struct References {
        private static let expression = try! NSRegularExpression(
            pattern: #"Lcom/zvuk/playersdk/core/pkg/[A-Za-z0-9_$/]+;->[^\s:("',{};]+"#)
        private(set) var keys = Set<String>()

        mutating func add(_ source: String) {
            guard source.contains("Lcom/zvuk/playersdk/core/pkg/"), source.contains(";->") else { return }
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in Self.expression.matches(in: source, range: range) {
                if let r = Range(match.range, in: source) { keys.insert(String(source[r])) }
            }
        }
        static func name(_ member: String) -> String {
            guard let arrow = member.range(of: "->"),
                  let end = member[arrow.upperBound...].firstIndex(where: { $0 == "(" || $0 == ":" }) else { return member }
            return String(member[..<end])
        }
        func contains(_ member: String) -> Bool { keys.contains(Self.name(member)) }
    }

    static func report(original: GISMusicPruning.Snapshot, references: References,
                       isolated: Set<String>, scanned: Int) -> GISMusicMemberAudit {
        let fields = original.fields.filter { $0.value.flags & 2 != 0 }
        let methods = original.methods.filter { $0.value.flags & 2 != 0 && !$0.key.contains("-><") }
        let fieldReview = fields.keys.filter { !references.contains($0) }
        let methodReview = methods.keys.filter { !references.contains($0) }
        func isIsolated(_ member: String) -> Bool {
            guard let arrow = member.range(of: "->") else { return false }
            return isolated.contains(String(member[..<arrow.lowerBound]))
        }
        return .init(declaredFields: original.fields.count, declaredMethods: original.methods.count,
            constructors: original.methods.keys.filter { $0.contains("-><init>(") }.count,
            staticInitializers: original.methods.keys.filter { $0.contains("-><clinit>(") }.count,
            privateFields: fields.count, privateMethods: methods.count, scannedClasses: scanned,
            privateFieldsWithoutMemberReference: fieldReview.count,
            privateMethodsWithoutMemberReference: methodReview.count,
            isolatedFieldCandidates: fieldReview.filter(isIsolated).sorted(),
            isolatedMethodCandidates: methodReview.filter(isIsolated).sorted())
    }

    /// Ensure every retained declaration matches the original. Code offsets,
    /// indexes and instruction widths may legitimately change on assembly.
    static func verify(original: GISMusicPruning.Snapshot, actual: GISMusicPruning.Snapshot,
                       removed: Set<String>, changed: Set<String> = [],
                       removedFields: Set<String> = [], removedMethods: Set<String> = []) throws {
        func retained(_ key: String) -> Bool {
            guard let arrow = key.range(of: "->") else { return !removed.contains(key) }
            return !removed.contains(String(key[..<arrow.lowerBound]))
        }
        let fields = original.fields.filter { retained($0.key) && !removedFields.contains($0.key) }
        let shapes = original.shapes.filter { retained($0.key) }
        let methods = original.methods.filter { retained($0.key) && !removedMethods.contains($0.key) }
        guard !original.shapes.isEmpty,
              removedFields.isSubset(of: Set(original.fields.keys)), removedMethods.isSubset(of: Set(original.methods.keys)),
              actual.fields == fields, actual.shapes == shapes,
              Set(actual.methods.keys) == Set(methods.keys),
              changed.isSubset(of: Set(methods.keys)) else { throw invalid }
        for (key,before) in methods {
            guard let after = actual.methods[key], before.flags == after.flags,
                  (before.codeUnits == 0) == (after.codeUnits == 0) else { throw invalid }
            if !changed.contains(key) {
                // In particular, never accept an unexpected void stub in a
                // constructor, initializer or nonselected method.
                guard before.returnVoidOnly == after.returnVoidOnly else { throw invalid }
            }
        }
    }
}
