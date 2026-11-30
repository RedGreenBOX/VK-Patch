import Foundation

public struct GISMusicPruningResult: Codable, Sendable {
    public let considered: Int
    public let removed: [String]
    public let retained: [String]
    public let smaliBytesRemoved: UInt64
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
    }

    static func snapshot(apk: URL, archive: APKArchive) throws -> Snapshot {
        var result = Snapshot()
        let names = archive.dex.sorted()
        guard !names.isEmpty, names.count <= 32 else { throw invalid }
        for name in names {
            let data = try APKInspector.readEntry(apk, name: name, maxBytes: GISMusicDEX.maxDexBytes)
            guard UInt64(data.count) == archive.entries[name]?.size else { throw invalid }
            var duplicate = false
            _ = try GISMusicDEX.inspect(data, name: name, visitClass: {
                if !result.classes.insert($0).inserted { duplicate = true }
            }, visitType: {
                result.types.insert(String($0.drop(while: { $0 == "[" })))
            })
            guard !duplicate, result.classes.count <= 200_000 else { throw invalid }
        }
        return result
    }

    static func verify(_ actual: Snapshot, original: Snapshot, removed: Set<String>) throws {
        guard removed.isSubset(of: candidates), removed.isSubset(of: original.classes),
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
                      progress: (Int) -> Void) throws -> GISMusicPruningResult {
        guard binary.error == nil, binary.nativeScanned == binary.nativeExpected,
              binary.resourceScanned == binary.resourceExpected,
              binary.nativeEvidence.allSatisfy({ $0.jniSymbols.isEmpty }),
              candidates.isSubset(of: original.classes) else { throw invalid }
        let fm = FileManager.default
        let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
        let manifest = try Data(contentsOf: root.appendingPathComponent("AndroidManifest.xml"))
        let manifestEvidence = try GISMusicBinaryScanner.inspect(manifest, path: "AndroidManifest.xml")
        var state = Scan()
        // Protect any candidate mentioned in a native/resource/manifest token.
        for ref in binary.nativeRoots.union(binary.resourceRoots).union(manifestEvidence.sdkClasses) {
            for candidate in candidates where mentions(ref, owner: candidate) { state.protected.insert(candidate) }
        }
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
                try state.add(source: String(contentsOf: file, encoding: .utf8), url: file, expectedOwner: owner)
                if state.seen.count % 2048 == 0 { progress(state.seen.count) }
            }
            guard !failed else { throw invalid }
        }
        progress(state.seen.count)
        guard state.seen == original.classes, Set(state.files.keys) == candidates else { throw invalid }
        let removed = candidates.subtracting(state.protected).sorted()
        var removedBytes: UInt64 = 0
        // All preflight scans complete before the first deletion. Workspace is
        // private and discarded on error; nothing is published before DEX verification.
        for owner in removed {
            guard let file = state.files[owner], emptyMarker(try String(contentsOf: file, encoding: .utf8), owner: owner),
                  let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw invalid }
            try fm.removeItem(at: file)
            removedBytes += UInt64(size)
        }
        return .init(considered: candidates.count, removed: removed,
                     retained: candidates.intersection(state.protected).sorted(), smaliBytesRemoved: removedBytes)
    }
}
