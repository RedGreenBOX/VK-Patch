import Foundation

/// Verify only the exact generated helpers for documented SDK privacy
/// settings. No changes to application methods or security checks.
enum UniversalSDKHelperDEX {
    struct Spec {
        let target: String
        let value: Bool
        let virtual: Bool
    }
    static let specs: [String:Spec] = {
        var result:[String:Spec] = [:]
        for (target,rule) in UniversalModificationRules.additional {
            guard let value = rule.forcedBoolean,
                  let helper = UniversalModificationRules.helper(target,rule:rule) else { continue }
            result[helper.signature] = .init(target:target,value:value,virtual:rule.opcode == "invoke-virtual")
        }
        return result
    }()

    static func signature(_ key:String) -> String? {
        guard let arrow = key.range(of:"->") else { return nil }
        return String(key[arrow.upperBound...])
    }

    /// The generated helper has exactly one local (v0). For virtual
    /// setters p0 is v1, the receiver. The original boolean is unused.
    /// The static setter uses only v0. No other instruction is allowed.
    static func verify(key:String,flags:Int,registers:Int,incoming:Int,outgoing:Int,
                       tries:Int,words:[UInt16],resolve:(Int)throws->String) rethrows -> Bool {
        guard let signature = signature(key),let spec = specs[signature],
              flags == 10,tries == 0,words.count == 5,
              registers == (spec.virtual ? 3 : 2),
              incoming == (spec.virtual ? 2 : 1),
              outgoing == (spec.virtual ? 2 : 1),
              words[0] == (spec.value ? 0x1012 : 0x0012),
              words[1] == (spec.virtual ? 0x206e : 0x1071),
              words[3] == (spec.virtual ? 0x0001 : 0x0000),
              words[4] == 0x000e else { return false }
        return try resolve(Int(words[2])) == spec.target
    }
}
