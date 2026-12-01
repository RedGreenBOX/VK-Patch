import Foundation

/// Bounded ZIP central directory preflight. Android's ordinary APK ZIP format
/// is supported; multi-disk, ZIP64, encrypted and ambiguous entries are refused.
struct APKArchive {
    struct Entry: Equatable {
        let size: UInt64
        let crc: UInt32
        let method: UInt16
    }
    let entries: [String: Entry]
    let archiveSize: UInt64
    var requiresCaseSensitiveWorkspace = false
    var expandedSize: UInt64 { entries.values.reduce(0) { $0 + $1.size } }
    static func isDex(_ name: String) -> Bool {
        if name == "classes.dex" { return true }
        guard name.hasPrefix("classes"), name.hasSuffix(".dex"), !name.contains("/") else { return false }
        let number = name.dropFirst(7).dropLast(4)
        return Int(number).map { $0 >= 2 && String($0) == number } ?? false
    }
    var dex: Set<String> { Set(entries.keys.filter(Self.isDex)) }
    static func isSignature(_ name: String) -> Bool {
        let upper = name.uppercased()
        guard upper.hasPrefix("META-INF/") else { return false }
        let tail = String(upper.dropFirst(9))
        guard !tail.contains("/") else { return false }
        return tail == "MANIFEST.MF" || tail.hasPrefix("SIG-") ||
            [".SF", ".RSA", ".DSA", ".EC"].contains { tail.hasSuffix($0) }
    }
    enum Content { case application, resourceSplit, packageSet }

    static func read(_ url: URL, requireCaseInsensitivePaths: Bool = true, content: Content = .application, detectCaseConflicts: Bool = false) throws -> APKArchive {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let length = try handle.seekToEnd()
        let invalid = PatchError("Повреждённая или неподдерживаемая структура ZIP APK.")
        guard length >= 22 else { throw invalid }
        let tailSize = Int(min(length, 65_557))
        try handle.seek(toOffset: length - UInt64(tailSize))
        let tail = try handle.read(upToCount: tailSize) ?? Data()
        guard tail.count == tailSize else { throw invalid }
        func u16(_ d: Data, _ i: Int) -> UInt16 {
            UInt16(d[i]) | (UInt16(d[i + 1]) << 8)
        }
        func u32(_ d: Data, _ i: Int) -> UInt32 {
            UInt32(u16(d, i)) | (UInt32(u16(d, i + 2)) << 16)
        }
        guard let eocd = stride(from: tail.count - 22, through: 0, by: -1).first(where: {
            u32(tail, $0) == 0x06054b50 && $0 + 22 + Int(u16(tail, $0 + 20)) == tail.count
        }) else { throw invalid }
        let count = Int(u16(tail, eocd + 10))
        let size = UInt64(u32(tail, eocd + 12)), offset = UInt64(u32(tail, eocd + 16))
        guard u16(tail, eocd + 4) == 0, u16(tail, eocd + 6) == 0,
              Int(u16(tail, eocd + 8)) == count, count > 0, count < 65_535,
              size <= 64 * 1024 * 1024, offset + size <= length - UInt64(tailSize) + UInt64(eocd) else {
            throw PatchError("ZIP64, многотомные или слишком большие ZIP-таблицы не поддерживаются.")
        }
        try handle.seek(toOffset: offset)
        let data = try handle.read(upToCount: Int(size)) ?? Data()
        guard data.count == Int(size) else { throw invalid }
        var entries: [String: Entry] = [:]
        var paths: [String: String] = [:], files = Set<String>(), directories = Set<String>()
        var seen = Set<String>()
        var caseConflict = false
        entries.reserveCapacity(count)
        seen.reserveCapacity(count)
        var total: UInt64 = 0, pos = 0
        for _ in 0..<count {
            guard pos + 46 <= data.count, u32(data, pos) == 0x02014b50 else { throw invalid }
            let flags = u16(data, pos + 8), method = u16(data, pos + 10)
            let crc = u32(data, pos + 16), compressed = u32(data, pos + 20), size = u32(data, pos + 24)
            let n = Int(u16(data, pos + 28)), extra = Int(u16(data, pos + 30)), comment = Int(u16(data, pos + 32))
            let external = u32(data, pos + 38), local = UInt64(u32(data, pos + 42))
            let end = pos + 46 + n + extra + comment
            guard n > 0, end <= data.count, local + 30 <= offset, u16(data, pos + 34) == 0,
                  compressed != UInt32.max, size != UInt32.max,
                  let name = String(data: data[(pos + 46)..<(pos + 46 + n)], encoding: .utf8) else { throw invalid }
            guard flags & 0x2041 == 0, method == 0 || method == 8 else {
                throw PatchError("Зашифрованная или неподдерживаемая запись ZIP: \(name)")
            }
            guard ((external >> 16) & 0xf000) != 0xa000 else { throw PatchError("Символьная ссылка внутри APK: \(name)") }
            let directory = name.hasSuffix("/")
            let path = directory ? String(name.dropLast()) : name
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard !path.isEmpty, !path.contains("\\"), !(parts.first.map { $0.count == 2 && $0.last == ":" } ?? false), !path.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }),
                  parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
                  seen.insert(name).inserted else { throw PatchError("Небезопасный или дублирующийся путь в APK: \(name)") }
            var prefix = ""
            for (index, part) in parts.enumerated() {
                prefix += (index == 0 ? "" : "/") + part
                var folded = prefix
                if requireCaseInsensitivePaths || (detectCaseConflicts && !caseConflict) {
                    let canonical = prefix.precomposedStringWithCanonicalMapping.lowercased()
                    if let previous = paths[canonical], previous != prefix {
                        if requireCaseInsensitivePaths {
                            throw PatchError("Конфликт имён файлов на macOS: \(previous) / \(prefix). Нужен APK без неоднозначных имён.")
                        }
                        caseConflict = true
                        // Exact paths still undergo all structural checks below.
                        paths.removeAll()
                    } else {
                        paths[canonical] = prefix
                    }
                    if requireCaseInsensitivePaths { folded = canonical }
                }
                if index == parts.count - 1 && !directory {
                    guard !directories.contains(folded) else { throw invalid }
                    files.insert(folded)
                } else {
                    guard !files.contains(folded) else { throw invalid }
                    directories.insert(folded)
                }
            }
            if !directory {
                total += UInt64(size)
                guard total <= 8 * 1024 * 1024 * 1024 else { throw PatchError("Распакованный APK превышает защитный предел 8 ГиБ.") }
                entries[name] = Entry(size: UInt64(size), crc: crc, method: method)
            }
            pos = end
        }
        guard pos == data.count else { throw invalid }
        if content != .packageSet {
            guard let manifest = entries["AndroidManifest.xml"], manifest.size > 0,
                  content == .resourceSplit || entries["classes.dex"].map({ $0.size > 0 }) == true else {
                throw PatchError("В APK отсутствует манифест или обязательный classes.dex.")
            }
        }
        return APKArchive(entries: entries, archiveSize: length, requiresCaseSensitiveWorkspace: caseConflict)
    }
    /// Only the two known ARM ABIs, with identical sets of library names.
    /// No generic removal of libraries or assets by name.
    func arm64Removal() throws -> Set<String> {
        let libraries = entries.keys.filter { $0.hasPrefix("lib/") }
        let arm = "lib/armeabi-v7a/", arm64 = "lib/arm64-v8a/"
        let remove = Set(libraries.filter { $0.hasPrefix(arm) })
        let keep = Set(libraries.filter { $0.hasPrefix(arm64) })
        guard !remove.isEmpty, libraries.count == remove.count + keep.count,
              remove.allSatisfy({ $0.hasSuffix(".so") && !$0.dropFirst(arm.count).contains("/") }),
              keep.allSatisfy({ $0.hasSuffix(".so") && !$0.dropFirst(arm64.count).contains("/") }),
              Set(remove.map { String($0.dropFirst(arm.count)) }) == Set(keep.map { String($0.dropFirst(arm64.count)) }) else {
            throw PatchError("ARM64: наборы библиотек ABI отличаются или содержат неизвестные файлы. Уменьшение APK отменено.")
        }
        return remove
    }

    func verifyRebuilt(_ rebuilt: APKArchive, preserveResources: Bool, allowManifestChange: Bool = false, removedARM32: Set<String> = [], nativePlan: GISNativePlan? = nil) throws {
        if !removedARM32.isEmpty {
            guard removedARM32 == (try arm64Removal()), removedARM32.isDisjoint(with: rebuilt.entries.keys) else {
                throw PatchError("ARM64: итоговый набор ABI не соответствует плану.")
            }
        }
        if let nativePlan {
            guard !removedARM32.isEmpty else { throw PatchError("Нативные изменения требуют ARM64-only APK.") }
            try nativePlan.validateOriginal(self)
            try nativePlan.validateResult(rebuilt)
        }
        guard dex == rebuilt.dex, dex.allSatisfy({ rebuilt.entries[$0].map { $0.size > 0 } == true }) else {
            throw PatchError("После пересборки изменился набор DEX-файлов.")
        }
        for (name, entry) in entries where !Self.isDex(name) && !Self.isSignature(name) {
            if removedARM32.contains(name) { continue }
            if nativePlan != nil && name == GISNativePlan.path {
                // Keep the original compression requirement as well as exact CRC and size.
                guard entry.method != 0 || rebuilt.entries[name]?.method == 0 else {
                    throw PatchError("Изменённая нативная библиотека стала сжатой.")
                }
                continue
            }
            if allowManifestChange && name == "AndroidManifest.xml" { continue }
            if !preserveResources && (name == "AndroidManifest.xml" || name == "resources.arsc" || name.hasPrefix("res/")) { continue }
            guard let actual = rebuilt.entries[name], actual.size == entry.size, actual.crc == entry.crc else {
                throw PatchError("Пересборка потеряла или изменила исходный файл: \(name)")
            }
            if name.hasPrefix("lib/") && name.hasSuffix(".so") && entry.method == 0 && actual.method != 0 {
                throw PatchError("Несжатая нативная библиотека стала сжатой: \(name)")
            }
        }
        if entries["resources.arsc"] != nil && rebuilt.entries["resources.arsc"] == nil {
            throw PatchError("Пересборка потеряла таблицу ресурсов.")
        }
    }
    var estimatedWorkspaceBytes: UInt64 {
        // Conservative estimate, not an exact prediction of Smali expansion.
        let dexSize = dex.reduce(UInt64(0)) { $0 + (entries[$1]?.size ?? 0) }
        return expandedSize * 2 + dexSize * 5 + archiveSize * 4 + 512 * 1024 * 1024
    }
    static func checkSpace(_ directory: URL, required: UInt64) throws {
        let fm = FileManager.default
        let info = try fm.attributesOfFileSystem(forPath: directory.path)
        if let free = (info[.systemFreeSize] as? NSNumber)?.uint64Value, free < required {
            throw PatchError("Недостаточно места в \(directory.path). Свободно \(free / 1_048_576) МиБ, ориентировочно нужно \(required / 1_048_576) МиБ.")
        }
    }
}
