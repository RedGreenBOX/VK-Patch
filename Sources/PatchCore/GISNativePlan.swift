import Foundation

/// Deliberately separate from the DEX catalog: native changes require the
/// exact original library and an explicitly requested ARM64-only output.
public struct GISNativeOptions: OptionSet, Codable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let adStories = Self(rawValue: 1)
    public static let saluteFlag = Self(rawValue: 2)
    public static let brandedBanners = Self(rawValue: 4)
    public static let zvukFlags = Self(rawValue: 8)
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
        let banners = [
            Edit(offset: 0x0f851454, old: 0x360015e0, new: 0x140000af),
            Edit(offset: 0x0de14978, old: 0x37000285, new: 0x14000014)
        ]
        let zvuk = [
            Edit(offset: 0x0c81ebd4, old: 0x32180100, new: 0x52802000),
            Edit(offset: 0x0dced21c, old: 0x12000101, new: 0x2a1f03e1),
            Edit(offset: 0x0dced2c0, old: 0x12000101, new: 0x2a1f03e1)
        ]
        // All 15 combinations independently calculated from original bytes.
        let expected: [UInt8: (UInt32, String)] = [
            1: (0x8b86329b, "058891b5d59952995822eaea0e3c78faabaa452d4a2a3cb4a64e5b907fac9720"),
            2: (0x118944d2, "e45119b510f2f4b00260336e889fb8e8202dffa0b0c7565b009dccf8d44214b7"),
            3: (0x96ee62ce, "f7a34ea3e5a7c534be36ffe0bbcacb6946d5e133f31765e5114caec45358e666"),
            4: (0x0ee927cc, "63361f344d4c225465968935bcfba812470224a024320550a10f5c746aba91fc"),
            5: (0x898e01d0, "9a6536ed87457ba32bd756cb87076cb9ea297cbeaf93efd5e749b443182a92b2"),
            6: (0x13817799, "577a5749fdc521ac1db870717a389d32156b033c2fec5fcf9f3eefe09e8d3fb2"),
            7: (0x94e65185, "59c82074e478ed286d1bfb5738e4e6c317a77863cd597b83ea871e6317258069"),
            8: (0x84613391, "6cdc9729f2e7a25949d18c2f5b5176f195101d4fbcad60cc60edba1d05bf717d"),
            9: (0x0306158d, "8f9e9252d783483f914ff22e36a6ab49c031c6a505ce02eca87b00b763cdd838"),
            10: (0x990963c4, "e5160248d168f8c479441dc40306549d1bfa915f5892e510dc218b24dca557be"),
            11: (0x1e6e45d8, "e87aaea9d6baa75a1a980c7af4174f53e5c22ef60b696918c823d485933169c6"),
            12: (0x866900da, "cf546c91023ca90f9549969fa9d7702a13db2a1b3f2bb42b76a980410e616dcb"),
            13: (0x010e26c6, "bed2bffec7e196f0114c95ae04af389b5922f4ecf948d88f6b06bf0488ab47ce"),
            14: (0x9b01508f, "53795a5a56b1683f9c5d43b2a33775c58182f9a9940773c85085743d2cfd3869"),
            15: (0x1c667693, "a459c183624e2380897674267516a53be47e079bd5a8eae7640079488dea8e9f")
        ]
        guard let value = expected[options.rawValue] else {
            throw PatchError("2ГИС: неизвестный набор нативных изменений.")
        }
        var chosen: [Edit] = []
        if options.contains(.adStories) { chosen.append(ad) }
        if options.contains(.saluteFlag) { chosen += salute }
        if options.contains(.brandedBanners) { chosen += banners }
        if options.contains(.zvukFlags) { chosen += zvuk }
        edits = chosen.sorted { $0.offset < $1.offset }
        crc = value.0; sha = value.1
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
