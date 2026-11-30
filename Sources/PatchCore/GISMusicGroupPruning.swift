import Foundation

/// Deliberately restricted experiment. Static reachability is not proof of
/// runtime reachability (JNI/reflection/serialized names may be constructed).
enum GISMusicGroupPruning {
    static let prefix = "Lcom/zvuk/playersdk/core/pkg/"
    static let maxGroup = 64
    static let maxTotal = 128
    private static let invalid = PatchError("2ГИС: не подтверждён замкнутый граф удаления SDK.")
    private static let slash = try! NSRegularExpression(pattern: #"com/zvuk/playersdk/core/pkg/[A-Za-z0-9_$/]+"#)
    private static let dotted = try! NSRegularExpression(pattern: #"com\.zvuk\.playersdk\.core\.pkg\.[A-Za-z0-9_$.]+"#)
    private static let dynamicMarkers = [
        "Ljava/lang/Class;->forName(", "Ljava/lang/Class;->getDeclared",
        "Ljava/lang/Class;->getMethod(", "Ljava/lang/Class;->getField(",
        "Ljava/lang/ClassLoader;", "Ldalvik/system/", "Ljava/lang/reflect/",
        "Lkotlin/reflect/", "Ljava/lang/System;->load", "Ljava/lang/Runtime;->load",
        "Ljava/io/Serializable;", "Landroid/os/Parcelable;", "Ljava/io/ObjectInputStream;",
        "Lkotlinx/serialization/", "Lcom/google/gson/", "Lcom/squareup/moshi/",
        "Landroidx/annotation/Keep;", ".annotation runtime", "Ljava/lang/invoke/"
    ]

    static func allowed(_ name: String) -> Bool {
        guard name.hasPrefix(prefix), name.hasSuffix(";") else { return false }
        let tail = name.dropFirst(prefix.count).dropLast()
        return !tail.isEmpty && tail.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) ||
            (48...57).contains($0) || $0 == 36 || $0 == 95 || $0 == 47
        } && !tail.contains("//") && !tail.hasSuffix("/")
    }

    /// Match slash-form literals as well as descriptors and dotted reflection
    /// strings. Keep suffix-truncated class names when a token has a suffix,
    /// e.g. a class followed by a dotted member name.
    static func references(_ source: String, candidates: Set<String>) -> Set<String> {
        guard source.contains("com/zvuk/playersdk/core/pkg/") ||
              source.contains("com.zvuk.playersdk.core.pkg.") else { return [] }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var refs = Set<String>()
        for regex in [slash,dotted] {
            for match in regex.matches(in: source, range: range) {
                guard let r = Range(match.range, in: source) else { continue }
                var token = String(source[r]).replacingOccurrences(of: ".", with: "/")
                if candidates.contains("L" + token + ";") { refs.insert("L" + token + ";") }
                // A qualified member or nested class string can name its
                // enclosing class. Avoid deleting the enclosing definition.
                while token.count >= prefix.count,
                      let cut = token.lastIndex(where: { $0 == "/" || $0 == "$" }),
                      token.distance(from: token.startIndex, to: cut) >= prefix.count - 1 {
                    token = String(token[..<cut])
                    if candidates.contains("L" + token + ";") { refs.insert("L" + token + ";") }
                }
            }
        }
        return refs
    }

    static func protectedImplementation(_ source: String) -> Bool {
        if dynamicMarkers.contains(where: { source.contains($0) }) { return true }
        return source.split(whereSeparator: \.isNewline).contains { line in
            let words = line.split(whereSeparator: \.isWhitespace)
            return words.first == ".method" && (words.contains("native") || words.last == "<clinit>()V")
        }
    }

    struct Planner {
        let candidates: Set<String>
        var edges: [String: Set<String>] = [:]
        var roots = Set<String>()

        init(candidates: Set<String>) { self.candidates = candidates }

        mutating func record(owner: String, refs: Set<String>, protect: Bool) {
            let targets = refs.intersection(candidates).subtracting([owner])
            if candidates.contains(owner) {
                edges[owner] = targets
                if protect { roots.insert(owner) }
            } else {
                roots.formUnion(targets)
            }
        }

        /// First mark the transitive closure of all protected roots.
        /// Then form weakly connected components of the unprotected subgraph:
        /// skipping any component cannot leave an edge to a deleted component.
        /// Bound the batch and keep oversized groups intact.
        func groups(maxGroup: Int = GISMusicGroupPruning.maxGroup,
                    maxTotal: Int = GISMusicGroupPruning.maxTotal) throws -> [[String]] {
            guard Set(edges.keys) == candidates, maxGroup > 0, maxTotal > 0,
                  roots.isSubset(of: candidates) else { throw invalid }
            var links = edges
            // Keep inner/outer classes together even when the class metadata
            // lacks an explicit reference.
            for owner in candidates {
                let name = String(owner.dropLast())
                if let split = name.lastIndex(of: "$") {
                    let outer = String(name[..<split]) + ";"
                    if candidates.contains(outer) {
                        links[owner, default: []].insert(outer)
                        links[outer, default: []].insert(owner)
                    }
                }
            }
            var reached = roots
            var queue = Array(roots), index = 0
            while index < queue.count {
                let owner = queue[index]; index += 1
                for target in links[owner] ?? [] where reached.insert(target).inserted {
                    queue.append(target)
                }
            }
            let remaining = candidates.subtracting(reached)
            var adjacent: [String: Set<String>] = [:]
            for owner in remaining {
                adjacent[owner, default: []].formUnion((links[owner] ?? []).intersection(remaining))
                for target in links[owner] ?? [] where remaining.contains(target) {
                    adjacent[target, default: []].insert(owner)
                }
            }
            var visited = Set<String>()
            var components: [[String]] = []
            for owner in remaining.sorted() where visited.insert(owner).inserted {
                var component = [owner], cursor = 0
                while cursor < component.count {
                    let next = component[cursor]; cursor += 1
                    for target in adjacent[next] ?? [] where visited.insert(target).inserted {
                        component.append(target)
                    }
                }
                if component.count <= maxGroup { components.append(component.sorted()) }
            }
            components.sort {
                $0.count == $1.count ? $0[0] < $1[0] : $0.count > $1.count
            }
            var selected: [[String]] = [], count = 0
            for component in components where component.count <= maxTotal - count {
                selected.append(component)
                count += component.count
            }
            let removed = Set(selected.flatMap { $0 })
            guard removed.isDisjoint(with: roots),
                  candidates.subtracting(removed).allSatisfy({ (links[$0] ?? []).isDisjoint(with: removed) })
            else { throw invalid }
            return selected
        }
    }

    /// Include nonstandard ZIP entries (service metadata, Kotlin modules,
    /// unknown files, etc.) from the exact original APK as additional roots.
    /// The main native/resource scan already covers lib/res/assets/arsc.
    static func additionalRoots(apk: URL, archive: APKArchive,
                                candidates: Set<String>) throws -> Set<String> {
        var roots = Set<String>(), total: UInt64 = 0
        let paths = archive.entries.keys.sorted().filter {
            !archive.dex.contains($0) && !($0.hasPrefix("lib/") && $0.hasSuffix(".so")) &&
            !$0.hasPrefix("res/") && !$0.hasPrefix("assets/") && $0 != "resources.arsc"
        }
        guard paths.count <= 10_000 else { throw invalid }
        for path in paths {
            guard let entry = archive.entries[path], entry.size <= 16 * 1024 * 1024,
                  entry.size <= 128 * 1024 * 1024 - total else { throw invalid }
            total += entry.size
            if entry.size == 0 { continue }
            let data = try APKInspector.readEntry(apk, name: path, maxBytes: Int(entry.size))
            guard UInt64(data.count) == entry.size else { throw invalid }
            let evidence = try GISMusicBinaryScanner.inspect(data, path: path)
            guard evidence.jniSymbols.isEmpty else { throw invalid }
            roots.formUnion(evidence.sdkClasses.flatMap { references($0, candidates: candidates) })
            roots.formUnion(references(path, candidates: candidates))
        }
        return roots
    }
}
