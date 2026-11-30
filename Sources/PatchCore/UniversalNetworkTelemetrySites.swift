import Foundation

/// Select only exact, already supported telemetry calls carrying a locally
/// traced network parameter. This partitions the existing catalog: a site
/// belongs to the network category OR its original category, never both.
/// No changes to network state, detection logic or ordinary requests.
enum UniversalNetworkTelemetrySites {
    static let maxMethodLines = 8192
    static let maxClassSites = 10_000

    static func collect(_ source: String) -> Set<Int> {
        guard source.contains("invoke-"),source.contains("Landroid/net/") ||
            source.contains("Ljava/net/") || source.contains("Landroid/telephony/") else { return [] }
        var sites = Set<Int>(), pendingSites: [Int] = []
        var flow = UniversalRegisterFlow.Method()
        var active = false, rejected = false, ended = false, count = 0
        for (i,raw) in source.split(separator:"\n",omittingEmptySubsequences:false).enumerated() {
            let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.hasPrefix(".method ") || line.hasPrefix(".method\t") {
                active = true; rejected = false; ended = false; count = 0; pendingSites.removeAll(keepingCapacity:true)
                flow.begin(line)
                continue
            }
            if line == ".end method" {
                if active && !rejected {
                    sites.formUnion(pendingSites)
                    if sites.count > maxClassSites { return [] }
                }
                active = false; continue
            }
            guard active,!rejected else { continue }
            count += 1
            if count > maxMethodLines || line.hasPrefix(":") || line.hasPrefix("if-") ||
                line.hasPrefix("goto") || line.hasPrefix(".catch") || line.hasPrefix(".annotation") ||
                line.hasPrefix(".subannotation") || line.contains("switch") || line.hasPrefix(".array-data") {
                rejected = true; continue
            }
            if line.hasPrefix("return") || line.hasPrefix("throw ") {
                // Further executable code is not eligible. The method is
                // still checked for labels/handlers until .end method.
                ended = true; flow.other("vkpatch-barrier")
                continue
            }
            if ended { continue }
            // A rewritten SDK event originally invalidated flow state.
            // Treat our own no-op markers as the same barrier in verification.
            if line.hasPrefix("nop # VKPatch:") {
                flow.other("vkpatch-barrier")
                continue
            }
            guard let call = UniversalForwarding.parseCall(line) else {
                flow.other(line); continue
            }
            let signals = flow.invoke(target:call.target,opcode:call.opcode,registers:call.registers,line:i+1)
            guard call.target.hasSuffix(")V"),
                  let rule = UniversalModificationRules.additional[call.target],rule.forcedBoolean == nil,
                  [.analytics,.attribution,.crashes,.telemetry].contains(rule.category),
                  UniversalAds.validRegisters(call.registers,opcode:call.opcode,expected:rule.registers,baseOpcode:rule.opcode),
                  signals.contains(where: {
                      $0.kind == .registerFlow && $0.networkFlow?.destination == .sdkEvent &&
                      $0.networkFlow?.sink == call.target && $0.networkFlow?.catalogCategory == rule.category
                  }) else { continue }
            pendingSites.append(i+1)
        }
        return sites
    }
}
