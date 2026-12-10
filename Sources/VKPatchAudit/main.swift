import Foundation
import PatchCore
#if os(Linux)
import Glibc
#else
import Darwin
#endif

private struct AuditOutput: Encodable {
    let compatible: Bool
    let report: Report
}

private func writeJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    var data = try encoder.encode(value)
    data.append(0x0a)
    FileHandle.standardOutput.write(data)
}
private func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

do {
    try RuleCatalog.validate()
    let args = Array(CommandLine.arguments.dropFirst())
    if args.count == 2, args[0] == "dex" {
        let audit = try BinaryDEXAudit.inspect(URL(fileURLWithPath: args[1]))
        try writeJSON(audit)
        exit(audit.complete ? 0 : 2)
    }
    if args.count == 2, args[0] == "identify" {
        let identity = try APKInspector.identify(URL(fileURLWithPath: args[1]))
        try writeJSON(identity)
        exit(identity.profile == nil ? 2 : 0)
    }
    if args.count == 4, args[0] == "max-rebuild" || args[0] == "max-verify" {
        let source = URL(fileURLWithPath: args[1])
        let target = URL(fileURLWithPath: args[2])
        let selected = try MAXRebuildCheck.selection(args[3])
        if args[0] == "max-rebuild" {
            let report = try MAXRebuildCheck.rebuild(input: source, output: target,
                selected: selected, tools: Tools.discover()) { event in
                FileHandle.standardError.write(Data(("[\(event.step)/\(event.total)] \(event.message)\n").utf8))
            }
            let complete = report.canPublish && Set(report.appliedPatches ?? []) == selected &&
                FileManager.default.fileExists(atPath: target.path)
            try writeJSON(AuditOutput(compatible: complete, report: report))
            exit(complete ? 0 : 2)
        } else {
            try writeJSON(MAXRebuildCheck.verify(input: source, candidate: target,
                selected: selected, tools: Tools.discover()))
            exit(0)
        }
    }
    if args.count == 2, args[0] == "max-methods" {
        try writeJSON(MAXMethodAudit.inspect(URL(fileURLWithPath: args[1])))
        exit(0)
    }
    if args.count == 3, args[0] == "compare-signatures" {
        let comparison = try APKSignatureComparison.compare(URL(fileURLWithPath: args[1]),
            URL(fileURLWithPath: args[2]), tools: Tools.discover())
        try writeJSON(comparison)
        exit(comparison.sourceSigning.verified && comparison.candidateSigning.verified ? 0 : 2)
    }
    if args.count == 2, args[0] == "ads" {
        let report = try Pipeline.run(input: URL(fileURLWithPath: args[1]), output: nil, selected: [], tools: Tools.discover(), universalAds: true) { event in
            FileHandle.standardError.write(Data(("[\(event.step)/\(event.total)] \(event.message)\n").utf8))
        }
        try writeJSON(AuditOutput(compatible: report.canApply, report: report))
        exit(report.canApply ? 0 : 2)
    }
    if args == ["catalog"] {
        try writeJSON(RuleCatalog.entries)
        exit(0)
    }
    guard (2...3).contains(args.count), ["decoded", "apk"].contains(args[0]) else {
        fail("Usage: VKPatchAudit dex <apk> | identify <apk|apks> | catalog | max-rebuild <source.apk> <new.apk> <patch,patch> | max-verify <source.apk> <candidate.apk> <patch,patch> | max-methods <apk> | compare-signatures <source.apk> <candidate.apk> | ads <apk> | decoded <directory> [patch,patch] | apk <file> [patch,patch]")
    }
    let patches: Set<Patch>
    if args.count == 3 {
        let names = args[2].split(separator: ",", omittingEmptySubsequences: false)
        let resolved = names.compactMap { Patch(rawValue: String($0)) }
        guard !resolved.isEmpty, resolved.count == names.count else {
            fail("Unknown or empty patch selection.")
        }
        patches = Set(resolved)
    } else {
        patches = Set(Patch.allCases)
    }
    let source = URL(fileURLWithPath: args[1])
    let report: Report
    if args[0] == "decoded" {
        report = try Engine.inspect(root: source, selected: patches, analysisOnly: true, autoSelect: args.count == 2)
    } else {
        report = try Pipeline.run(input: source, output: nil, selected: patches, tools: Tools.discover(), autoSelect: args.count == 2) { event in
            FileHandle.standardError.write(Data(("[\(event.step)/\(event.total)] \(event.message)\n").utf8))
        }
    }
    try writeJSON(AuditOutput(compatible: report.canApply, report: report))
    exit(report.canApply ? 0 : 2)
} catch {
    fail(error.localizedDescription)
}
