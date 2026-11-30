import Foundation

/// Narrow verification for six exact 6936 SDK setters. Decode only the
/// complete known straight-line instruction forms; never scan arbitrary
/// code words for opcodes. Resolve field IDs because rebuilding renumbers them.
enum MAXSetterDEX {
    enum State: String, Codable, Equatable, Sendable {
        case original, zeroed, unsupported
    }
    struct Spec {
        let field: String
        let write: UInt16
    }
    static let config = MAX6936Profile.configOwner
    static let settings = MAX6936Profile.settingsOwner
    static let sourceField = config + "->a:" + settings
    static let specs: [String: Spec] = {
        var result: [String: Spec] = [:]
        for (name, field) in MAX6936Profile.autoFields {
            result[config + "->" + name + "(Z)" + config] = .init(
                field: settings + "->" + field + ":Z", write: 0x025c)
        }
        result[config + "->setLocationTrackingMode(I)" + config] = .init(
            field: settings + "->f:I", write: 0x0259)
        return result
    }()

    static func classify(id: String, registers: Int, incoming: Int, outgoing: Int,
                         tries: Int, words: [UInt16],
                         field: (Int) throws -> String) throws -> State {
        guard let spec = specs[id], registers == 3, incoming == 2,
              outgoing == 0, tries == 0, [5,6].contains(words.count),
              words[0] == 0x1054, words.last == 0x0111 else { return .unsupported }
        // iget-object v0,v1,config.a; optional const/4 v2,0;
        // iput[-boolean] v2,v0,settings.field; return-object v1.
        let writeIndex = words.count == 6 ? 3 : 2
        if words.count == 6 && words[2] != 0x0212 { return .unsupported }
        guard words[writeIndex] == spec.write,
              try field(Int(words[1])) == sourceField,
              try field(Int(words[writeIndex + 1])) == spec.field else { return .unsupported }
        return words.count == 6 ? .zeroed : .original
    }

    static func verify(original: [String: State], rebuilt: [String: State],
                       selected: Set<String>) throws -> Int {
        let targets = selected.intersection(specs.keys)
        for id in targets.sorted() {
            guard original[id] == .original, rebuilt[id] == .zeroed else {
                throw PatchError("MAX: изменение инструкций сеттера не подтверждено: " + id)
            }
        }
        // Preserve the known forms of unselected setters. Do not equate
        // unsupported forms with unchanged code or claim semantic equality.
        for (id, state) in original where !targets.contains(id) && state != .unsupported {
            guard rebuilt[id] == state else {
                throw PatchError("MAX: непредусмотренное изменение сеттера: " + id)
            }
        }
        return targets.count
    }
}
