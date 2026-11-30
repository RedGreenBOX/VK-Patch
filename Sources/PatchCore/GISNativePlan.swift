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
    public static let commercialMarkers = Self(rawValue: 16)
    public static let navigationAds = Self(rawValue: 32)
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
        let ad = [
            Edit(offset: 0x0e88629c, old: 0x36000460, new: 0xd503201f),
            Edit(offset: 0x0e8868fc, old: 0x36000840, new: 0xd503201f)
        ]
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
        // Commercial marker selection: use the original AdBlocker skip/cleanup path.
        let markers = Edit(offset: 0x10c6894c, old: 0x37000c60, new: 0x14000063)
        // Navigation branded banner request: existing requirements-not-met branch.
        let navigation = Edit(offset: 0x0f853bd0, old: 0x360002e0, new: 0x14000017)
        // All 63 combinations calculated from original bytes.
        let expected: [UInt8: (UInt32, String)] = [
            1: (0x231149f4, "303fec5462b88ca190f5bd173b7656f792f12ec7fccb785afe650f7228e882b6"),
            2: (0x118944d2, "e45119b510f2f4b00260336e889fb8e8202dffa0b0c7565b009dccf8d44214b7"),
            3: (0x3e7919a1, "dc2a231e9d3731304f03ace97da10ae49c6632e86c86aea6f51f467381dac591"),
            4: (0x0ee927cc, "63361f344d4c225465968935bcfba812470224a024320550a10f5c746aba91fc"),
            5: (0x21197abf, "c746677c6939daab8583e148541c4639c7956438ca667505e7fdfe24be52ee64"),
            6: (0x13817799, "577a5749fdc521ac1db870717a389d32156b033c2fec5fcf9f3eefe09e8d3fb2"),
            7: (0x3c712aea, "0170446ef47847ba28affd215aab738cf47d2832ad9cf968ad6b08684670667c"),
            8: (0x84613391, "6cdc9729f2e7a25949d18c2f5b5176f195101d4fbcad60cc60edba1d05bf717d"),
            9: (0xab916ee2, "b9d3edf97b4124ad1fd2609b109523b86c5e95da6432c0546741323c2ae79bd1"),
            10: (0x990963c4, "e5160248d168f8c479441dc40306549d1bfa915f5892e510dc218b24dca557be"),
            11: (0xb6f93eb7, "48db3ecb1d16259ca538ad639c1958fb22171d92969306e26648bd44d29e72fc"),
            12: (0x866900da, "cf546c91023ca90f9549969fa9d7702a13db2a1b3f2bb42b76a980410e616dcb"),
            13: (0xa9995da9, "064ea168874c83fd0366bf1d6ece2b0ada2829757f2fe07357c9983b1569bdb9"),
            14: (0x9b01508f, "53795a5a56b1683f9c5d43b2a33775c58182f9a9940773c85085743d2cfd3869"),
            15: (0xb4f10dfc, "62d4f6312d14589c898aa48b04b5942731ea06c37c5bae316d692312824e662f"),
            16: (0xb03410e1, "922fb2725c23dd48ec481fec4a8d8c4e32e1b2f9bc446ec48758dbd83d91f617"),
            17: (0x9fc44d92, "53a65f45d3d2917da694f3847bf1bd1b9eb616b0b4338c2d1674d100b6a807dc"),
            18: (0xad5c40b4, "28dff525490194e31f9334fb291d1c72ce7cf72838691f88ea8cb95036a11cf9"),
            19: (0x82ac1dc7, "477e43dddb55838457b1a2530d17f0df6f741e3e654a7eb617157f02c731602a"),
            20: (0xb23c23aa, "24c59b98d53f28320373055022db20b9d645075787c0a30e74f555c71fcd7210"),
            21: (0x9dcc7ed9, "c2467c1d89a493b8990a235229ad6c14b8ca42c6480386ce8546d17699ca3d9a"),
            22: (0xaf5473ff, "d17e65796bbbd593fec6aa58d61776da4e1ec36e1ced3e564809822406f4220b"),
            23: (0x80a42e8c, "dd18375da4c031955637ac8ed00950a2a88082d87a6a751cb1f99c6577bfa06e"),
            24: (0x38b437f7, "b3e2d486635a172d77267ab274120b800325314f8182bc156450d76f263a2313"),
            25: (0x17446a84, "281ee0c2ce9017c3c8a619e6db034ee0610685a901f3f39d2bc34acff4aaa0f7"),
            26: (0x25dc67a2, "fe8938ae00807362bab846520b52e81030720683b7062cb985da46012261b7a9"),
            27: (0x0a2c3ad1, "c5caf1a9291258161f51e2609cb456a4ff466b4c44a8f059c22e683ff0e2954c"),
            28: (0x3abc04bc, "fd6cfcb81808eae9945b014feec4e148fee3f8bcabdd56a58a5eaee8f16a619a"),
            29: (0x154c59cf, "cedf65031e139ef2b33fcecfab45e364dde7e403b7934d3ecbba71fb8d7cb34f"),
            30: (0x27d454e9, "ec96080eabd074815c641031613a5de83a4cdb44e966f1d57558fd1e6ee7ee93"),
            31: (0x0824099a, "f70364cc3a380a884e3f915ea1a89a36cd0fd1bf8b4c0445eee92f9e7cf07302"),
            32: (0xc03569d5, "af04a89f2d1740fca7da8ea98c2b858ed7b00ee30d8228fd611a2f5680a2cf76"),
            33: (0xefc534a6, "43b92d471f9740243aa0da022af5507e95b5d7c1c13a62eadb8e193bd37fc082"),
            34: (0xdd5d3980, "942894679d3dfd75758af7497a536bc85a36c01cc68ff119d58bb963cb7f5fc1"),
            35: (0xf2ad64f3, "3658e3a73059863d1837c16f024c9a0acac7a7c6f9822bd1355dd5a9c8cc9dce"),
            36: (0xc23d5a9e, "71ec30e5367bc47e6e4329257092b3be5fd27c78a752bf21ea5380ff66964263"),
            37: (0xedcd07ed, "820926d5f4b668dae27fd7b95a05d753a666e285c15d060ef651b26f242852d5"),
            38: (0xdf550acb, "c80049d36647d31404bb79f2236e9feed35b13b440693a1c18ed13746143754f"),
            39: (0xf0a557b8, "2b9fa66efe9a3c606d20bb6db7555e60a1ab7435c84e41ca60e0389a8ea4a721"),
            40: (0x48b54ec3, "e3a0fabd32b28848f1c0374ed678e087b5d3fd47582d554dce074666792158a4"),
            41: (0x674513b0, "27fb3d734a1a42d938540710f14c1df7df479e65a038a56e57b6df9d2d3d468d"),
            42: (0x55dd1e96, "5ffbeec93b387583546601c9d79fe6f716b3b15f0f8a0b8d6af33cad562ef2cc"),
            43: (0x7a2d43e5, "346738b0f45b95e02b5c404ab36f707b761e7ca290975d5a1af3ada6886e9847"),
            44: (0x4abd7d88, "eece6e752de9a8f516248c1cc6b48ab3892fdb0ef7cb4721f3c638c180401168"),
            45: (0x654d20fb, "ae57ff27899b0326aa21c7ac80e53e1f1e703ad8bac6148b7739bb9c73e402b8"),
            46: (0x57d52ddd, "af0a9b141540ec74e0e1aa26a491270581b0fcfb4311c4009510eaae227e24b6"),
            47: (0x782570ae, "4fa58be8f0d9967aa02acc4a5d6cdde782b65596e551ccdfba5eaa33273981a0"),
            48: (0x7ce06db3, "6b3e64af171615007cc3f3062f8d0f267fd8d0557a0296eaa04542204e35ebf9"),
            49: (0x531030c0, "196c0cd82c1210692a31e1eef65607ed6a3744626646683311f3cddca1a03382"),
            50: (0x61883de6, "29803d9db0df0c0215daad5d95f48c558b3a0954fce0a08fe1e1ee2995b5a05f"),
            51: (0x4e786095, "07bc438db3da804e997f42d0df62a5c069d05d351c636a0aaa4218d7afbad1ff"),
            52: (0x7ee85ef8, "ecdb48d6190fc5cc3de0775b7f2e71e3ec7cf7924c59bece0300a2bc80278872"),
            53: (0x5118038b, "ad2f54c64f3221f36d73312994382cd357c86063c05f8fbd57167da962fdb68a"),
            54: (0x63800ead, "d2329e3d95d879b0c4b2a07e2729a7849cc566ab509cc58e222024091faa8259"),
            55: (0x4c7053de, "49e20e0968aa704dabb4eba9601b5b6d17847cfe1cf4b8261df5884feeac77ad"),
            56: (0xf4604aa5, "fba8960895366df5857be8ce139776a5fc382e443cebd998f828f364b5a49996"),
            57: (0xdb9017d6, "0b3484ea18caccfce0ed8fc702d92287183b8df83ed4e9599ed3d3c96b7b16cc"),
            58: (0xe9081af0, "dbb6e788db674132f20cb8ed1d61d0a0879cd452ae43ac312a573a2ecaa7829b"),
            59: (0xc6f84783, "85f6298daeb7cab52bd55844f7ddf23e4aebe1c0ace8d16feb3f7cc8526a70a6"),
            60: (0xf66879ee, "63d267885e119ff4c66547f643811f5fccbbc357e1fa88c9107b02d4c188e303"),
            61: (0xd998249d, "a587d20dbe62607cee0e9792e9949f5a4b1d460e5b9102e6eccd3fbd56bc61f1"),
            62: (0xeb0029bb, "4e50c7cd319bd5310aa03a00a5a5396244edf48925ce06e3103f38cecc9fe6bd"),
            63: (0xc4f074c8, "1de7ed183d146c4b798f4aac3e9cf56696f3b1c7b1cf8e1b8f0235c0b3fcce5f")
        ]
        guard let value = expected[options.rawValue] else {
            throw PatchError("2ГИС: неизвестный набор нативных изменений.")
        }
        var chosen: [Edit] = []
        if options.contains(.adStories) { chosen += ad }
        if options.contains(.saluteFlag) { chosen += salute }
        if options.contains(.brandedBanners) { chosen += banners }
        if options.contains(.zvukFlags) { chosen += zvuk }
        if options.contains(.commercialMarkers) { chosen.append(markers) }
        if options.contains(.navigationAds) { chosen.append(navigation) }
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
