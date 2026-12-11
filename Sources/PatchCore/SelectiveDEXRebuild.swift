import Foundation

/// Preserve original bytecode in DEX partitions that contain no applied edits.
/// The strict VK engine is the sole writer before this plan is staged.
enum SelectiveDEXRebuild {
    static func directory(for dex: String) -> String? {
        guard APKArchive.isDex(dex) else { return nil }
        return dex == "classes.dex" ? "smali" : "smali_" + String(dex.dropLast(4))
    }

    /// Unknown paths fail closed; never guess that a partition is unmodified.
    static func unchanged(dex: Set<String>, hits: [Hit], applied: Set<Patch>) throws -> Set<String> {
        let invalid = PatchError("Не удалось однозначно определить изменённые DEX.")
        guard !dex.isEmpty, !applied.isEmpty else { throw invalid }
        var directories: [String: String] = [:]
        for name in dex {
            guard let dir = directory(for: name) else { throw invalid }
            directories[dir] = name
        }
        let relevant = hits.filter { applied.contains($0.patch) }
        guard Set(relevant.map(\.patch)) == applied else { throw invalid }
        var changed = Set<String>()
        for hit in relevant {
            guard hit.ruleID != nil, hit.rejectedRuleID == nil else { throw invalid }
            if hit.file == "AndroidManifest.xml" { continue }
            let parts = hit.file.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count >= 2,
                  parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
                  !hit.file.contains("\\"),
                  hit.file.hasSuffix(".smali"),
                  let name = directories[String(parts[0])] else { throw invalid }
            changed.insert(name)
        }
        return dex.subtracting(changed)
    }

    static func stage(_ names: Set<String>, original: URL, inventory: APKArchive,
                      decoded: URL, cancellation: () throws -> Void = {}) throws {
        let fm = FileManager.default
        let ordered = names.sorted()
        let source = APKEntryStream.Reader(original, names: ordered)
        for name in ordered {
            try cancellation()
            guard let directory = directory(for: name), let entry = inventory.entries[name], entry.size > 0 else {
                throw PatchError("DEX отсутствует в исходном APK: \(name)")
            }
            let smali = decoded.appendingPathComponent(directory, isDirectory: true)
            let raw = decoded.appendingPathComponent(name)
            // Mobile decoder can stage an untouched partition at decode time.
            // Verify it against the original before allowing the rebuild.
            if fm.fileExists(atPath:raw.path) {
                let info = try raw.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true,
                      !fm.fileExists(atPath:smali.path),
                      (try? fm.destinationOfSymbolicLink(atPath:smali.path)) == nil else {
                    throw PatchError("Неоднозначный оригинальный DEX: " + name)
                }
                let reader = try FileHandle(forReadingFrom:raw)
                defer { try? reader.close() }
                try source.extract(name: name, limit: entry.size, exactSize: entry.size) { data in
                    try cancellation()
                    guard try reader.read(upToCount:data.count) == data else {
                        throw PatchError("Исходный DEX не совпадает: " + name)
                    }
                }
                guard (try reader.read(upToCount:1) ?? Data()).isEmpty else {
                    throw PatchError("Неверный размер оригинального DEX: " + name)
                }
                continue
            }
            let info = try smali.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink != true,
                  !fm.fileExists(atPath: raw.path),
                  (try? fm.destinationOfSymbolicLink(atPath: raw.path)) == nil,
                  fm.createFile(atPath: raw.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                throw PatchError("Небезопасный путь оригинального DEX: \(name)")
            }
            let out = try FileHandle(forWritingTo: raw)
            defer { try? out.close() }
            try source.extract(name: name, limit: entry.size, exactSize: entry.size) { data in
                try cancellation()
                try out.write(contentsOf: data)
            }
            // Apktool 3.0.3 prefers raw classesN.dex over the matching
            // smali directory. Remove the redundant directory as well so
            // an incompatible tool cannot accidentally reassemble it.
            try fm.removeItem(at: smali)
        }
    }

    /// For direct edits the staged bytes, not the original CRC, are the
    /// expected result. The host already verified every original source hash.
    static func verifyStaged(_ names: Set<String>, apk: URL, rebuilt: APKArchive,
                             decoded: URL, cancellation: () throws -> Void = {}) throws {
        let ordered = names.sorted()
        let source = APKEntryStream.Reader(apk, names: ordered)
        for name in ordered {
            try cancellation()
            guard APKArchive.isDex(name), let entry = rebuilt.entries[name], entry.size > 0 else {
                throw PatchError("Отсутствует изменённый DEX: " + name)
            }
            let raw = decoded.appendingPathComponent(name)
            let info = try raw.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true,
                  let size = info.fileSize, size > 0, UInt64(size) == entry.size else {
                throw PatchError("Неверный размер изменённого DEX: " + name)
            }
            let reader = try FileHandle(forReadingFrom:raw)
            defer { try? reader.close() }
            try source.extract(name: name, limit: entry.size, exactSize: entry.size) { data in
                try cancellation()
                guard try reader.read(upToCount:data.count) == data else {
                    throw PatchError("Изменённый DEX не соответствует записанному: " + name)
                }
            }
            guard (try reader.read(upToCount:1) ?? Data()).isEmpty else {
                throw PatchError("Неверный конец изменённого DEX: " + name)
            }
        }
    }

    /// Compare decompressed output with the staged source, byte for byte,
    /// not just ZIP CRC. The original staging is kept until final signing.
    static func verify(_ names: Set<String>, apk: URL, original: APKArchive,
                       rebuilt: APKArchive, decoded: URL,
                       cancellation: () throws -> Void = {}) throws {
        let ordered = names.sorted()
        let source = APKEntryStream.Reader(apk, names: ordered)
        for name in ordered {
            try cancellation()
            guard let expected = original.entries[name], let actual = rebuilt.entries[name],
                  expected.size == actual.size, expected.crc == actual.crc else {
                throw PatchError("Изменился исходный DEX: \(name)")
            }
            let reader = try FileHandle(forReadingFrom: decoded.appendingPathComponent(name))
            defer { try? reader.close() }
            try source.extract(name: name, limit: expected.size, exactSize: expected.size) { data in
                try cancellation()
                guard try reader.read(upToCount: data.count) == data else {
                    throw PatchError("Побайтовая проверка исходного DEX не пройдена: \(name)")
                }
            }
            guard (try reader.read(upToCount: 1) ?? Data()).isEmpty else {
                throw PatchError("Изменился размер исходного DEX: \(name)")
            }
        }
    }
}
