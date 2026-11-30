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
            Edit(offset: 0x0de14978, old: 0x37000285, new: 0x14000014),
            // discounts_promo_banner/enabled: existing disabled cleanup
            Edit(offset: 0x0d233c10, old: 0x36001e60, new: 0x140000f3)
        ]
        let zvuk = [
            Edit(offset: 0x0c81ebd4, old: 0x32180100, new: 0x52802000),
            Edit(offset: 0x0dced21c, old: 0x12000101, new: 0x2a1f03e1),
            Edit(offset: 0x0dced2c0, old: 0x12000101, new: 0x2a1f03e1),
            // Sidebar visibility, mini-player promo and secondary music enable gate.
            Edit(offset: 0x0c80a864, old: 0x0a482008, new: 0x2a1f03e8),
            Edit(offset: 0x0c8167b8, old: 0x36001dc0, new: 0x140000ee),
            Edit(offset: 0x0c81ed38, old: 0x36000160, new: 0x1400000b)
        ]
        // Commercial marker selection: use the original AdBlocker skip/cleanup path.
        let markers = [
            Edit(offset: 0x10c6894c, old: 0x37000c60, new: 0x14000063),
            // Dedicated ads_on_viewport_edge_enabled Boolean getter.
            Edit(offset: 0x0fed47c8, old: 0x0a482000, new: 0x2a1f03e0)
        ]
        // Navigation branded banner request: existing requirements-not-met branch.
        let navigation = Edit(offset: 0x0f853bd0, old: 0x360002e0, new: 0x14000017)
        // All 63 combinations calculated from original bytes.
        let expected: [UInt8: (UInt32, String)] = [
            1: (0x231149f4, "303fec5462b88ca190f5bd173b7656f792f12ec7fccb785afe650f7228e882b6"),
            2: (0x118944d2, "e45119b510f2f4b00260336e889fb8e8202dffa0b0c7565b009dccf8d44214b7"),
            3: (0x3e7919a1, "dc2a231e9d3731304f03ace97da10ae49c6632e86c86aea6f51f467381dac591"),
            4: (0x3149a41b, "c6115fef4e0c3f026035f382cda3fa7b72ca539f63a0c695efa5a124c408b978"),
            5: (0x1eb9f968, "4951884862c54db48ce32571b84c0ae025f4670e74543ef85409c4649bb3724d"),
            6: (0x2c21f44e, "419bc059714fc26c90aa3e259d68d2f93c60726ea91c150248835e735ffda623"),
            7: (0x03d1a93d, "5089925b704bc905def15b08bba1570dcfaf49f010a64470eaf8f5d114445064"),
            8: (0x5444a119, "4a1659e6d4b06c675510a07ce19ad1463d71d1fce7a92438776960435fb6c81b"),
            9: (0x7bb4fc6a, "bd9df9fe1fed91fc33d654fc7855db74d894420cbc1b7b2e4e610d3ee7930eb8"),
            10: (0x492cf14c, "23a765c6b839d6ad15dd0daea0ba851c4cdec77d375d365f3263b5fd5060f604"),
            11: (0x66dcac3f, "35b8b665749d6b5dcba2fd409428867d64d6864b833b1e3092448c86aca10c5b"),
            12: (0x69ec1185, "dbdb158a70568498fcff64af230b6cfe5883e9326b1305237cdd8a73d398f606"),
            13: (0x461c4cf6, "775838780fc3e36571e57f8236598c2c138e422a101c6355b9f72456f059fa20"),
            14: (0x748441d0, "8d3151c8922fea01472108014d87baa350ae22510eb759b41e4932bafca14dea"),
            15: (0x5b741ca3, "3c05850496f7ca727004184049955e036fa833deb04482f69bec702a76185b26"),
            16: (0x3b31839b, "e79c81e2feb236c8b34029cc014d7888e0e958ec0d1fa31f0891bd10b0da042b"),
            17: (0x14c1dee8, "3f8e64e0b9e34ea819d0f4152be3c3e68e6cd1ff74d4f7816d4f141bbbc965f3"),
            18: (0x2659d3ce, "6221f035b38f3fd7e38a5214997c970022529bab0990cc60b38d6b99e665d3f4"),
            19: (0x09a98ebd, "a6fd77e7346fc594fa255771e572d35735634e0d4a08e3aee7f588a8b2f8e125"),
            20: (0x06993307, "69d8e3f2ae10e098e250b47498a5e3f359fa82ea06acf3f10af7922eaa48980b"),
            21: (0x29696e74, "17dbd92396fd5a406ea9d3efa2f51d770d393449a47f7d85c8f004b0fbb56686"),
            22: (0x1bf16352, "60cbb1d0224f5ecf02d35e86320f5a37fe4982dd2de7b2c59eb61b63be2ca651"),
            23: (0x34013e21, "d0adf28d2dc693e0cf7b9a7b83f1f8a9854a2bde7809dbf16474366924b80d28"),
            24: (0x63943605, "50259ac94d955bb388d4d2317c49bca933e7704f20bba4c5bcc9f8bfbfad00c7"),
            25: (0x4c646b76, "4bc53ec92474db619d6052f4ba949dd08f3d174b0bcaff7424ea71a0ee4ca5b5"),
            26: (0x7efc6650, "ad91b87b906053910288f97aa88251cf50e03f01a115b89be4f4251633e3844e"),
            27: (0x510c3b23, "4e50e9df68680b3c2f048da6b4e8eb185015293a230fc0fc54488f6abfbf88d2"),
            28: (0x5e3c8699, "669f264c2a95740785df873aa339b49a4e8035073f200989480114cd10876da0"),
            29: (0x71ccdbea, "eec5a897a4d3acda7f80bfbfa9e50c0e3a6d969cb8a001407e3db8dd29d8f340"),
            30: (0x4354d6cc, "33cb721adc082c5c3868d6a4845bb767a08d1df38b067ee391bbe4452614f9da"),
            31: (0x6ca48bbf, "f81363aa6031dde549bde5d15f2078613e3406e1fa4135debaf079c7ebe85a6f"),
            32: (0xc03569d5, "af04a89f2d1740fca7da8ea98c2b858ed7b00ee30d8228fd611a2f5680a2cf76"),
            33: (0xefc534a6, "43b92d471f9740243aa0da022af5507e95b5d7c1c13a62eadb8e193bd37fc082"),
            34: (0xdd5d3980, "942894679d3dfd75758af7497a536bc85a36c01cc68ff119d58bb963cb7f5fc1"),
            35: (0xf2ad64f3, "3658e3a73059863d1837c16f024c9a0acac7a7c6f9822bd1355dd5a9c8cc9dce"),
            36: (0xfd9dd949, "6a4d5e3781b19b08dcac42a195991b31438a6f32c316badcd9b43391a3ef88f2"),
            37: (0xd26d843a, "61f24f6e3166aaa7c8f5a58bad67cb358bae7b74daaf1edfb385843710eb8755"),
            38: (0xe0f5891c, "38db2faab13b31d45711792dbd3bd0e84b6f078bf1d43d3056be4aa5bc74a519"),
            39: (0xcf05d46f, "5663b12ed0db87509142b2c066accf6e6114530449d79ed896e9ae87878d9c00"),
            40: (0x9890dc4b, "22fa30763542db097de569f61ee2caaf3178cd6c54867fe357bbbfb8eb37ef58"),
            41: (0xb7608138, "3a05e615f71a78c5aaa24677ab0c568f6e0e44bc41c1cd8ed2c23fe1d53a0ee1"),
            42: (0x85f88c1e, "32ed390736d23739a97895f1e5cb8cacd34b67541a336f165917af7c78fde88e"),
            43: (0xaa08d16d, "211944a4d4d3574f5664b96b380ba16eb840045b24ceec1e9cdc9a0216c6e4bb"),
            44: (0xa5386cd7, "d3a7cd61302adcd013586dd60fb04e0cf82ace2dc68006f8b9c913c0f0aaf116"),
            45: (0x8ac831a4, "a0a51940d4dc4a67841ec06700d77e850ad4515e8226475277a94cf6d2cf0af1"),
            46: (0xb8503c82, "e06a4791ea83cd91e8509208353efc336ea22887a17af7ffda2d1f483804020a"),
            47: (0x97a061f1, "4780f911d2df372085d6d212e6d53c7616c23fc21a2e2ccb80eff069babe5c8e"),
            48: (0xf7e5fec9, "1c06d30254d6ba969cf17aa66e0aecf9bf902d607542d7acee0d18354cb62795"),
            49: (0xd815a3ba, "ad295174f4b2d30f33144b0a48853f1411a27195fed3df0668117cf05a4425e2"),
            50: (0xea8dae9c, "74771c40732b4c4e8d3bd6c4942fd877995d0d83810f33d29199170317456fbb"),
            51: (0xc57df3ef, "8da6834ba32a8d0a4b863df072f6aab075684fc3ef99e6211a266c4ab74849f2"),
            52: (0xca4d4e55, "3ab274b3f59e868480f816cc845a49bb5cd799f56e51021c91c2b7ff7ea1a7e8"),
            53: (0xe5bd1326, "458303f400c32c0c3e122cb2146228dc277d9e6ff5d05cdf714c187384edddbb"),
            54: (0xd7251e00, "fded8d1746429ac99828dd0ddaed59b58a65b3b76a7c3afaaa7050c837d0b1af"),
            55: (0xf8d54373, "a5d62b257b50e02e94a758e2350605fcadd40120839ca82a0c6f13b292d322de"),
            56: (0xaf404b57, "324e66bd7859c1ab82fc89b9ecd5d2abc4b29ea21a381fb3d0fd3fb64f777327"),
            57: (0x80b01624, "65ca8aa7b39895cc9669fb20771e5ec57b3e50cb164f662f13b59cd26949b35d"),
            58: (0xb2281b02, "fbf76e53cf0c5b839b387c047b23294f1d47941cb34e380f079f23e8e87443e8"),
            59: (0x9dd84671, "4f07002c9adffd36b4165d0b991b7d8c0493954ffeab2b7438731699bb7a6f67"),
            60: (0x92e8fbcb, "96b7fcc32da07d1d117a1692f328246d02c2005b2e1fde46a729c59cbdeb1dff"),
            61: (0xbd18a6b8, "acfb9ffce2d222557b117e804ee52d5fbae358b64b9c4a896c574974c413feb0"),
            62: (0x8f80ab9e, "2f4057c727f4182359f6920112c95f7ff47fe80d206dcb840f12dc69c0acf1c3"),
            63: (0xa070f6ed, "6cb35a8b10a9007982d7ccf72956f6750d1f5683dc72df4143b6f7481346090c")
        ]
        guard let value = expected[options.rawValue] else {
            throw PatchError("2ГИС: неизвестный набор нативных изменений.")
        }
        var chosen: [Edit] = []
        if options.contains(.adStories) { chosen += ad }
        if options.contains(.saluteFlag) { chosen += salute }
        if options.contains(.brandedBanners) { chosen += banners }
        if options.contains(.zvukFlags) { chosen += zvuk }
        if options.contains(.commercialMarkers) { chosen += markers }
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
