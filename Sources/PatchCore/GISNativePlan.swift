import Foundation

/// Deliberately separate from the DEX catalog: native changes require the
/// exact original library and an explicitly requested ARM64-only output.
public struct GISNativeOptions: OptionSet, Codable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let adStories = Self(rawValue: 1)
    public static let saluteFlag = Self(rawValue: 2)
}

struct GISNativePlan {
    static let path = "lib/arm64-v8a/libv4android.so"
    static let length: UInt64 = 348_534_384
    static let originalCRC: UInt32 = 0x0ce11487
    static let originalSHA = "c32fefab307a19d449915cb621f63107a8fe615a3bfac2fed59d2566874320a0"
    struct Edit {
        let offset: UInt64
        let old: UInt32
        let new: UInt32
    }
    let options: GISNativeOptions
    let edits: [Edit]
    let crc: UInt32
    let sha: String

    init(_ options: GISNativeOptions) throws {
        self.options = options
        let ad = Edit(offset: 0x0e88629c, old: 0x36000460, new: 0xd503201f)
        let salute = [
            Edit(offset: 0x0d37d15c, old: 0x364000c0, new: 0x14000006),
            Edit(offset: 0x0dcec5f0, old: 0x12000101, new: 0x2a1f03e1)
        ]
        switch options.rawValue {
        case 1:
            edits = [ad]; crc = 0x8b86329b
            sha = "058891b5d59952995822eaea0e3c78faabaa452d4a2a3cb4a64e5b907fac9720"
        case 2:
            edits = salute; crc = 0x118944d2
            sha = "e45119b510f2f4b00260336e889fb8e8202dffa0b0c7565b009dccf8d44214b7"
        case 3:
            edits = [ad] + salute; crc = 0x96ee62ce
            sha = "f7a34ea3e5a7c534be36ffe0bbcacb6946d5e133f31765e5114caec45358e666"
        default: throw PatchError("2ГИС: неизвестный набор нативных изменений.")
        }
    }

    func validateOriginal(_ archive: APKArchive) throws {
        guard let entry = archive.entries[Self.path], entry.size == Self.length,
              entry.crc == Self.originalCRC else {
            throw PatchError("2ГИС: нативная библиотека отличается от исследованной версии. Снимите экспериментальные нативные патчи.")
        }
    }

    func validateResult(_ archive: APKArchive) throws {
        guard let entry = archive.entries[Self.path], entry.size == Self.length, entry.crc == crc else {
            throw PatchError("2ГИС: контрольная сумма нативной библиотеки после сборки не совпадает с планом.")
        }
    }

    // Hash only one file/stream; do not buffer the 333 MiB library in RAM.
    private static func digest(_ input: Any) throws -> String {
        let p = Process(), output = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shasum")
        p.arguments = ["-a", "256"]
        p.standardInput = input
        p.standardOutput = output
        p.standardError = FileHandle.nullDevice
        try p.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationReason == .exit, p.terminationStatus == 0,
              let value = String(data: data, encoding: .utf8)?.split(whereSeparator: \.isWhitespace).first,
              value.count == 64, value.allSatisfy({ "0123456789abcdef".contains($0) }) else {
            throw PatchError("2ГИС: не удалось вычислить SHA-256.")
        }
        return String(value)
    }

    static func digestFile(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try digest(handle)
    }

    /// The archive has already passed CRC and bounded entry inventory checks.
    /// Extract only the one known entry into a private workspace file.
    func verifyAPK(_ apk: URL, temporary: URL) throws {
        let fm = FileManager.default
        guard fm.createFile(atPath: temporary.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw PatchError("2ГИС: не удалось создать временный файл проверки.")
        }
        defer { try? fm.removeItem(at: temporary) }
        let output = try FileHandle(forWritingTo: temporary)
        do {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            process.arguments = ["-p", apk.path, Self.path]
            var env = ProcessInfo.processInfo.environment
            env.removeValue(forKey: "UNZIP"); env.removeValue(forKey: "UNZIPOPT")
            process.environment = env
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            try output.close()
            guard process.terminationReason == .exit, process.terminationStatus == 0 else {
                throw PatchError("2ГИС: не удалось извлечь библиотеку для итоговой проверки.")
            }
        } catch { try? output.close(); throw error }
        let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard size == Int(Self.length), try Self.digestFile(temporary) == sha else {
            throw PatchError("2ГИС: SHA-256 итоговой библиотеки не совпадает с ожидаемым.")
        }
    }

    static func bytes(_ word: UInt32) -> Data {
        Data((0..<4).map { UInt8(truncatingIfNeeded: word >> (8 * $0)) })
    }

    /// Validate every original word before writing any changes. Only called in
    /// the private decoded workspace; the source APK is never modified.
    static func rewrite(_ file: FileHandle, edits: [Edit]) throws {
        for edit in edits {
            try file.seek(toOffset: edit.offset)
            guard try file.read(upToCount: 4) == bytes(edit.old) else {
                throw PatchError("2ГИС: исходная ARM64-инструкция не совпадает с планом.")
            }
        }
        for edit in edits {
            try file.seek(toOffset: edit.offset)
            try file.write(contentsOf: bytes(edit.new))
        }
        try file.synchronize()
    }

    func apply(root: URL) throws {
        let url = root.appendingPathComponent(Self.path)
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              values.fileSize == Int(Self.length),
              url.resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().appendingPathComponent(Self.path).path,
              try Self.digestFile(url) == Self.originalSHA else {
            throw PatchError("2ГИС: SHA-256 исходной библиотеки не совпадает. Нативные изменения отменены.")
        }
        let file = try FileHandle(forUpdating: url)
        do { try Self.rewrite(file, edits: edits); try file.close() }
        catch { try? file.close(); throw error }
        guard try Self.digestFile(url) == sha else {
            throw PatchError("2ГИС: SHA-256 изменённой библиотеки не совпадает с планом.")
        }
    }
}
