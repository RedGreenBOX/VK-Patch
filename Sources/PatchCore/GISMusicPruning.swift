import Foundation

public struct GISMusicPruningResult: Codable, Sendable {
    public let considered: Int
    public let removed: [String]
    public let retained: [String]
    public let smaliBytesRemoved: UInt64
    public let groups: [[String]]?
    public let compaction: GISMusicCompactionResult?
    public let memberAudit: GISMusicMemberAudit?
    public let memberRemoval: GISMusicMemberRemoval?
}

enum GISMusicPruning {
    // Exact audited APK, not merely its version code or native library hash.
    static let sourceSHA = "28f62a3a2dfd55d516a6920e56c25899475f52b6539346f44882699d20261626"
    static let candidates = Set(["ai0","gs","k22","n03","nk1","q70","r90","to","xl0"].map {
        "Lcom/zvuk/playersdk/core/pkg/" + $0 + ";"
    })
    private static let invalid = PatchError("2ГИС: не подтверждена безопасная структура пробного удаления классов. APK не создан.")

    struct Snapshot {
        var classes = Set<String>()
        var types = Set<String>()
        var methods: [String: GISMusicCompaction.Method] = [:]
        var fields: [String: GISMusicMembers.Field] = [:]
        var shapes: [String: GISMusicMembers.Shape] = [:]
        var fieldIDNames = Set<String>()
        var methodIDNames = Set<String>()
    }

    static func snapshot(apk: URL, archive: APKArchive, collectMethods: Bool = false) throws -> Snapshot {
        var result = Snapshot()
        let names = archive.dex.sorted()
        guard !names.isEmpty, names.count <= 32 else { throw invalid }
        for name in names {
            let data = try APKInspector.readDEX(apk,name:name,maxBytes:GISMusicDEX.maxDexBytes,expectedSize:archive.entries[name]?.size)
            guard UInt64(data.count) == archive.entries[name]?.size else { throw invalid }
            var duplicate = false
            let visitor: ((String, GISMusicCompaction.Method) throws -> Void)? = collectMethods ? { key, method in
                guard result.methods.updateValue(method, forKey: key) == nil,
                      result.methods.count <= 100_000 else { throw invalid }
            } : nil
            let fieldVisitor: ((String, GISMusicMembers.Field) throws -> Void)? = collectMethods ? { key, field in
                guard result.fields.updateValue(field, forKey: key) == nil,
                      result.fields.count <= 100_000 else { throw invalid }
            } : nil
            let shapeVisitor: ((String, GISMusicMembers.Shape) throws -> Void)? = collectMethods ? { key, shape in
                guard result.shapes.updateValue(shape, forKey: key) == nil,
                      result.shapes.count <= 10_000 else { throw invalid }
            } : nil
            let idVisitor: ((String, Bool) throws -> Void)? = collectMethods ? { key, method in
                if method { result.methodIDNames.insert(key) }
                else { result.fieldIDNames.insert(key) }
                guard result.methodIDNames.count + result.fieldIDNames.count <= 200_000 else { throw invalid }
            } : nil
            _ = try GISMusicDEX.inspect(data, name: name, visitClass: {
                if !result.classes.insert($0).inserted { duplicate = true }
            }, visitType: {
                result.types.insert(String($0.drop(while: { $0 == "[" })))
            }, visitMethod: visitor, visitField: fieldVisitor, visitShape: shapeVisitor, visitMemberID: idVisitor)
            guard !duplicate, result.classes.count <= 200_000 else { throw invalid }
        }
        return result
    }

    static func verify(_ actual: Snapshot, original: Snapshot, removed: Set<String>, grouped: Bool = false) throws {
        let allowed = grouped ? removed.count <= GISMusicGroupPruning.maxTotal && removed.allSatisfy(GISMusicGroupPruning.allowed) : removed.isSubset(of: candidates)
        guard allowed, removed.isSubset(of: original.classes),
              actual.classes == original.classes.subtracting(removed),
              removed.isDisjoint(with: actual.types) else { throw invalid }
    }

    static func emptyMarker(_ source: String, owner: String) -> Bool {
        let lines = source.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty && !$0.hasPrefix("#") }
        guard lines.count == 2 || lines.count == 3,
              lines[0].hasPrefix(".class "),
              let last = lines[0].split(whereSeparator: \.isWhitespace).last,
              last == Substring(owner),
              Set(lines[0].split(whereSeparator: \.isWhitespace).dropFirst().dropLast()) == Set(["public","interface","abstract"].map { Substring($0) }),
              lines[1] == ".super Ljava/lang/Object;" else { return false }
        return lines.count == 2 || (lines[2].hasPrefix(".source \"") && lines[2].hasSuffix("\""))
    }

    /// Literal matching intentionally overprotects suffixes and comments.
    /// No assumption of unreachable code, and no removal of a closed group
    /// that still contains references between its own members.
    static func mentions(_ source: String, owner: String) -> Bool {
        let path = String(owner.dropFirst().dropLast())
        return source.contains(path) || source.contains(path.replacingOccurrences(of: "/", with: "."))
    }

    struct Scan {
        var seen = Set<String>()
        var files: [String: URL] = [:]
        var protected = Set<String>()

        mutating func add(source: String, url: URL, expectedOwner: String) throws {
            let cls = try GISMusicGraphScanner.inspect(source).owner
            guard cls == expectedOwner, seen.insert(cls).inserted else { throw invalid }
            if candidates.contains(cls) {
                guard emptyMarker(source, owner: cls) else { throw invalid }
                files[cls] = url
            }
            for candidate in candidates where candidate != cls && mentions(source, owner: candidate) {
                protected.insert(candidate)
            }
        }
    }

    static func apply(root: URL, original: Snapshot, binary: GISMusicBinaryAudit,
                      grouped: Bool = false, extraRoots: Set<String> = [], compactOnly: Bool = false, membersOnly: Bool = false,
                      progress: (Int) -> Void) throws -> GISMusicPruningResult {
        guard !compactOnly || (grouped && !original.methods.isEmpty && !membersOnly),
              !membersOnly || (grouped && !original.shapes.isEmpty) else { throw invalid }
        guard binary.error == nil, binary.nativeScanned == binary.nativeExpected,
              binary.resourceScanned == binary.resourceExpected,
              binary.nativeEvidence.allSatisfy({ $0.jniSymbols.isEmpty }),
              candidates.isSubset(of: original.classes) else { throw invalid }
        let fm = FileManager.default
        let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
        let manifest = try Data(contentsOf: root.appendingPathComponent("AndroidManifest.xml"))
        let manifestEvidence = try GISMusicBinaryScanner.inspect(manifest, path: "AndroidManifest.xml")
        var state = Scan()
        let scope = grouped ? Set(original.classes.filter(GISMusicGroupPruning.allowed)) : candidates
        var planner = GISMusicGroupPruning.Planner(candidates: scope)
        var groupFiles: [String: URL] = [:]
        var memberReferences = GISMusicMembers.References()
        guard !scope.isEmpty, scope.count <= 10_000 else { throw invalid }
        // Protect any candidate mentioned in a native/resource/manifest token.
        for ref in binary.nativeRoots.union(binary.resourceRoots).union(manifestEvidence.sdkClasses) {
            if grouped { planner.roots.formUnion(GISMusicGroupPruning.references(ref, candidates: scope)) }
            else { for candidate in candidates where mentions(ref, owner: candidate) { state.protected.insert(candidate) } }
        }
        if grouped { planner.roots.formUnion(extraRoots.intersection(scope)) }
        let keys: [URLResourceKey] = [.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]
        var bytes = 0
        for dir in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys) {
            let name = dir.lastPathComponent
            let suffix = name.dropFirst("smali_classes".count)
            guard name == "smali" || (name.hasPrefix("smali_classes") && Int(suffix).map { $0 >= 2 && String($0) == String(suffix) } == true) else { continue }
            let info = try dir.resourceValues(forKeys: Set(keys))
            let prefix = rootPath + "/" + name + "/"
            guard info.isDirectory == true, info.isSymbolicLink != true,
                  Engine.scanPath(dir.resolvingSymlinksInPath().path) + "/" == prefix else { throw invalid }
            var failed = false
            guard let entries = fm.enumerator(at: dir, includingPropertiesForKeys: keys, options: [],
                errorHandler: { _, _ in failed = true; return false }) else { throw invalid }
            for case let file as URL in entries {
                let info = try file.resourceValues(forKeys: Set(keys))
                guard info.isSymbolicLink != true else { throw invalid }
                if info.isDirectory == true { continue }
                let path = Engine.scanPath(file.path)
                guard file.pathExtension == "smali", info.isRegularFile == true,
                      let size = info.fileSize, size > 0, size <= 8 * 1024 * 1024,
                      bytes <= 2 * 1024 * 1024 * 1024 - size,
                      path.hasPrefix(prefix), Engine.scanPath(file.resolvingSymlinksInPath().path) == path else { throw invalid }
                bytes += size
                let owner = "L" + String(path.dropFirst(prefix.count).dropLast(".smali".count)) + ";"
                let source = try String(contentsOf: file, encoding: .utf8)
                if !original.shapes.isEmpty { memberReferences.add(source) }
                if grouped {
                    let cls = try GISMusicGraphScanner.inspect(source).owner
                    guard cls == owner, state.seen.insert(cls).inserted else { throw invalid }
                    if scope.contains(cls) { groupFiles[cls] = file }
                    planner.record(owner: cls, refs: GISMusicGroupPruning.references(source, candidates: scope),
                                   protect: scope.contains(cls) && GISMusicGroupPruning.protectedImplementation(source))
                } else {
                    try state.add(source: source, url: file, expectedOwner: owner)
                }
                if state.seen.count % 2048 == 0 { progress(state.seen.count) }
            }
            guard !failed else { throw invalid }
        }
        progress(state.seen.count)
        guard state.seen == original.classes else { throw invalid }
        let groups: [[String]]?
        let removed: [String]
        if grouped {
            guard Set(groupFiles.keys) == scope else { throw invalid }
            groups = try planner.groups()
            removed = (groups ?? []).flatMap { $0 }.sorted()
        } else {
            guard Set(state.files.keys) == candidates else { throw invalid }
            groups = nil
            removed = candidates.subtracting(state.protected).sorted()
        }
        let memberAudit = original.shapes.isEmpty ? nil : GISMusicMembers.report(original: original,
            references: memberReferences, isolated: Set(removed), scanned: state.seen.count)
        if membersOnly {
            guard let audit = memberAudit else { throw invalid }
            let fields = Set(audit.isolatedFieldCandidates).intersection(GISMusicMemberPruning.eligibleFields(original))
            let methods = Set(audit.isolatedMethodCandidates).intersection(GISMusicMemberPruning.eligibleMethods(original))
            var deletedFields: [String] = [], deletedMethods: [String] = []
            var changedClasses = 0, saved: UInt64 = 0
            for owner in removed {
                let budget = GISMusicMemberPruning.maxMembers - deletedFields.count - deletedMethods.count
                if budget == 0 { break }
                guard let file = groupFiles[owner] else { throw invalid }
                let source = try String(contentsOf: file, encoding: .utf8)
                let (updated, f, m) = try GISMusicMemberPruning.transform(source, owner: owner,
                    fields: fields, methods: methods, budget: budget)
                if !f.isEmpty || !m.isEmpty {
                    guard updated.utf8.count < source.utf8.count else { throw invalid }
                    try updated.write(to: file, atomically: true, encoding: .utf8)
                    deletedFields += f; deletedMethods += m; changedClasses += 1
                    saved += UInt64(source.utf8.count - updated.utf8.count)
                }
            }
            return .init(considered: scope.count, removed: [], retained: scope.sorted(), smaliBytesRemoved: 0,
                groups: groups, compaction: nil, memberAudit: audit,
                memberRemoval: .init(fields: deletedFields, methods: deletedMethods, changedClasses: changedClasses, smaliBytesSaved: saved))
        }
        if compactOnly {
            var changed: [String] = [], classes = 0, bytes: UInt64 = 0
            // Prepare each replacement in the private workspace. A failure
            // prevents publication; no class is deleted in this mode.
            for owner in removed {
                guard let file = groupFiles[owner] else { throw invalid }
                let source = try String(contentsOf: file, encoding: .utf8)
                let (updated, methods) = try GISMusicCompaction.transform(source, owner: owner, methods: original.methods,
                    budget: GISMusicCompaction.maxMethods - changed.count)
                if !methods.isEmpty {
                    guard updated.utf8.count < source.utf8.count else { throw invalid }
                    try updated.write(to: file, atomically: true, encoding: .utf8)
                    changed += methods; classes += 1
                    bytes += UInt64(source.utf8.count - updated.utf8.count)
                }
            }
            return .init(considered: scope.count, removed: [], retained: scope.sorted(), smaliBytesRemoved: 0,
                groups: groups, compaction: .init(methods: changed, changedClasses: classes, smaliBytesSaved: bytes), memberAudit: memberAudit, memberRemoval: nil)
        }
        var removedBytes: UInt64 = 0
        // All preflight scans complete before the first deletion. Workspace is
        // private and discarded on error; nothing is published before DEX verification.
        for owner in removed {
            guard let file = grouped ? groupFiles[owner] : state.files[owner],
                  let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw invalid }
            let source = try String(contentsOf: file, encoding: .utf8)
            if grouped {
                guard try GISMusicGraphScanner.inspect(source).owner == owner,
                      !GISMusicGroupPruning.protectedImplementation(source) else { throw invalid }
            } else { guard emptyMarker(source, owner: owner) else { throw invalid } }
            try fm.removeItem(at: file)
            removedBytes += UInt64(size)
        }
        return .init(considered: scope.count, removed: removed,
                     retained: scope.subtracting(removed).sorted(), smaliBytesRemoved: removedBytes, groups: groups, compaction: nil, memberAudit: memberAudit, memberRemoval: nil)
    }
}
