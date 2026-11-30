import Foundation

/// Deliberately separate from the DEX catalog: native changes require the
/// an explicitly requested ARM64-only output and validated source bytes.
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
    let sourceLength: UInt64
    let sourceCRC: UInt32
    let sourceSHA: String
    let dynamic: Bool

    init(_ options: GISNativeOptions) throws {
        self.sourceLength = Self.length
        self.sourceCRC = Self.originalCRC
        self.sourceSHA = Self.originalSHA
        self.dynamic = false
        self.options = options
        let ad = [
            Edit(offset: 0x0e88629c, old: 0x36000460, new: 0xd503201f),
            Edit(offset: 0x0e8868fc, old: 0x36000840, new: 0xd503201f)
        ]
        let salute = [
            Edit(offset: 0x0d37d15c, old: 0x364000c0, new: 0x14000006),
            Edit(offset: 0x0dcec5f0, old: 0x12000101, new: 0x2a1f03e1),
            // Dedicated availability returns, after original cleanup.
            Edit(offset: 0x0d38245c, old: 0x12000280, new: 0x2a1f03e0),
            Edit(offset: 0x0d382548, old: 0x0a482280, new: 0x2a1f03e0)
        ]
        let banners = [
            Edit(offset: 0x0f851454, old: 0x360015e0, new: 0x140000af),
            Edit(offset: 0x0de14978, old: 0x37000285, new: 0x14000014),
            // discounts_promo_banner/enabled: existing disabled cleanup
            Edit(offset: 0x0d233c10, old: 0x36001e60, new: 0x140000f3),
            // Self-promo enable field and ecommerce ads setting.
            Edit(offset: 0x107a9518, old: 0x0a482288, new: 0x2a1f03e8),
            Edit(offset: 0x0de97190, old: 0x0a482016, new: 0x2a1f03f6)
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
            Edit(offset: 0x0fed47c8, old: 0x0a482000, new: 0x2a1f03e0),
            // Two independent consumers of ads_marker_coloring_enabled.
            Edit(offset: 0x0ee76b6c, old: 0x0a482008, new: 0x2a1f03e8),
            Edit(offset: 0x10d3a894, old: 0x0a482008, new: 0x2a1f03e8)
        ]
        // Navigation branded banner request: existing requirements-not-met branch.
        let navigation = Edit(offset: 0x0f853bd0, old: 0x360002e0, new: 0x14000017)
        // All 63 combinations calculated from original bytes.
        let expected: [UInt8: (UInt32, String)] = [
            1: (0x231149f4, "303fec5462b88ca190f5bd173b7656f792f12ec7fccb785afe650f7228e882b6"),
            2: (0xb708221d, "9b867195eecf32db31d42cd2791b3ceba0ef68f70c671af7c8ae0b7f4758b9f4"),
            3: (0x98f87f6e, "76d87c756d54d6336fdf35992f3f4c37a2381a4d26174c864d9c2e4c42f0f7b1"),
            4: (0x35962f70, "9a2c71f28f1de50e95753c27aefcb3e11cb87dd1d4dcc7997e6683d5919cf2e6"),
            5: (0x1a667203, "d6297e02186e8df18edb840edf5c4f81ceb5cf367b8355aacf7287bc9a498f5b"),
            6: (0x8e7f19ea, "09bf8c27fe100fbc5161cfd7cbd5758cd8f6df8438b0fc7980572101beaad6d0"),
            7: (0xa18f4499, "4a74cf2437d45690ebaa4f97cffe380d735a2cec6a96e4e10689dae1c620bf0f"),
            8: (0x5444a119, "4a1659e6d4b06c675510a07ce19ad1463d71d1fce7a92438776960435fb6c81b"),
            9: (0x7bb4fc6a, "bd9df9fe1fed91fc33d654fc7855db74d894420cbc1b7b2e4e610d3ee7930eb8"),
            10: (0xefad9783, "c1b0d21de7ba098981a8ae859b4ba38ba4da376161cea1f287c1e9623159fd5c"),
            11: (0xc05dcaf0, "cbd216125f6bca4d72f618c8b7fec3bbd3bee415c1228ffdc0f909128992ddb0"),
            12: (0x6d339aee, "2490643274fc678dca26245a203fbc727cc23271a8e066fe0ac0ab8e97a16410"),
            13: (0x42c3c79d, "84c75fc896ac39bb7ad18122f0839dd7c1a6a28d2f2e572f666976ef18fc4730"),
            14: (0xd6daac74, "d0c9e1cdc3bba0446ed562d8ba1eb475092e3120051ae926cbf08b4b303bf43e"),
            15: (0xf92af107, "ea664cd5a4523ca0dbe5bd04affb8985f90af419de8980f8af91a466fd51a198"),
            16: (0x80e7ce87, "fc7b84b923b686aa7af7cef9c7371dc7f388f9811a3c1eca9a7c65bdbc16d404"),
            17: (0xaf1793f4, "78aac0dffae131ad978e4198e66de1595c1b8de9d821d5b9ae8be3559d100b82"),
            18: (0x3b0ef81d, "d271f79f7998da7376dbeeb1278f9d392c35bf665647fd477f73e926649788a6"),
            19: (0x14fea56e, "ad5e3844f0fb0df3e40993d46322a277d320384c1d388e487157fb85c2cef564"),
            20: (0xb990f570, "5077605eab6bacb1c2dd1325894275d82d156bdc91e36d96bf220708b398e384"),
            21: (0x9660a803, "6360655a1aeda12d179d401f2d53dc1fa9143d17ca3ea8e5f05cf444f36a3c95"),
            22: (0x0279c3ea, "4aa2061f68e4c1597b324515b7ecf5cd2579c1093dc1e23af2ad4fe642023809"),
            23: (0x2d899e99, "588f6fbc913099ba9dd62632b2191b8367c8ffe5b31ca83bf9d382cfd5b33281"),
            24: (0xd8427b19, "808dc545f44ea86e6ce936b87031cec39ed514288c6ff8726569cd134db85881"),
            25: (0xf7b2266a, "76b711aa27c598799b0a6bf03e503336e2f3e5e860f8e52c652d7f7a7559df12"),
            26: (0x63ab4d83, "fb6fcc9d7faa8607877ddfaf1e26eede0feb4b390d158ce287d873246dae6778"),
            27: (0x4c5b10f0, "5ba3611d7f6fe4775fc54cb9c47120e4cc201d725dbfe347d1a8a97026d86f1f"),
            28: (0xe13540ee, "d82dbfdfcb2e48c72818222fb42647d364474ed0555102a76a59ffd616697f2a"),
            29: (0xcec51d9d, "70310f57d194e28c83a6caee6cfc027d4cc0823facb365ef15c291413447817e"),
            30: (0x5adc7674, "7ee2a55b3a4b998482d87d90da7ae72880dd2155fde3e7d02572456806a8c8fb"),
            31: (0x752c2b07, "9cd53b2147ec102c5f2ce95a05d21720fd49524e83ac96e56c1bf6797dcb90ff"),
            32: (0xc03569d5, "af04a89f2d1740fca7da8ea98c2b858ed7b00ee30d8228fd611a2f5680a2cf76"),
            33: (0xefc534a6, "43b92d471f9740243aa0da022af5507e95b5d7c1c13a62eadb8e193bd37fc082"),
            34: (0x7bdc5f4f, "d0594b1c65fd8d7e06759b6cbba6c0ce0d5e186aae787be1c7a66248018056e0"),
            35: (0x542c023c, "3f3f26356a33341bf341d86f2c8775d02f2aeaf460d5bac9ba60a9b44caaf53d"),
            36: (0xf9425222, "260d83e4e60bf03a24ab4f1fdc1b5287305fada1b09e155c38adba775e3b6c4b"),
            37: (0xd6b20f51, "7c022bbb28a9d3d338c6bbdb985f5d630eff673329b4bcb53a77801bfd174361"),
            38: (0x42ab64b8, "1860541ee4e35dc68619b63f2536f49edceea0d490d2e865f5547b1eaa0c9ec7"),
            39: (0x6d5b39cb, "aa626345eb4e15786eda6a34040e88388cc4c4987c69ad8955801418797d4395"),
            40: (0x9890dc4b, "22fa30763542db097de569f61ee2caaf3178cd6c54867fe357bbbfb8eb37ef58"),
            41: (0xb7608138, "3a05e615f71a78c5aaa24677ab0c568f6e0e44bc41c1cd8ed2c23fe1d53a0ee1"),
            42: (0x2379ead1, "35671899bef17f71fd37162c11a6597dd1923b54d422ad2457c139759af773ab"),
            43: (0x0c89b7a2, "cb795de17bbfba2fb2819033e715f190e904b96e855f050f79481971db96b0c8"),
            44: (0xa1e7e7bc, "525f4f26d54fadf558faa2926fe124893d5c8d57227bb72656fa5e73933433d6"),
            45: (0x8e17bacf, "0af49606c267fd74dbd531d6b0851d70cfd87b85eb504966d6f93021d83096c8"),
            46: (0x1a0ed126, "a7015d07325dfbbba299be5a2f0ed12a297e12b28a50cba7c90b62e3bd51a701"),
            47: (0x35fe8c55, "cca1bf327905f0f130a497d9371edaa4604a0e1088a4e7d445f5e7a0d54cc4eb"),
            48: (0x4c33b3d5, "0449e52fdd19276c6d79ddaab974aa1df4a48b691f498780c979882de808ca77"),
            49: (0x63c3eea6, "54d67e7598725a5ee6b4689295989f805420ba5ab8535e7f834c1237344bd73b"),
            50: (0xf7da854f, "965cf232eb42e7a1de5060b68424f77a03a4a1230432f29b7a640d119576267e"),
            51: (0xd82ad83c, "3e466fc213a96dbf0e321d18d49f2ae300602af10e95c7bcadc2de03ca5e8d67"),
            52: (0x75448822, "e7ebb116539b09bc512f60ff86b416882919d043c640614ac1f07e5481654cd5"),
            53: (0x5ab4d551, "9c6d23f844a31030cb465b39058003bc9e197d34d6ac112074771d5f2472bc11"),
            54: (0xceadbeb8, "94daca5049682622b0a9c659c514452fbe9ed2db2e71ed8d4b07180d70dd6434"),
            55: (0xe15de3cb, "599fac186e9559f9b470a4d8fe05b6934b06069396837a1e4adb63082bfcebab"),
            56: (0x1496064b, "cb20bddef85ff411f5914d53f0bc894e413232acdc4c2126468ab15fcd2b282e"),
            57: (0x3b665b38, "43ab20c5800bc13ae927008b730fe4f1ca750a6607201fe816cd3d9efbdda625"),
            58: (0xaf7f30d1, "c614de3806771dd1fe80e3295b6868f96ce2babb7cb8725410b4b7bd26baf15a"),
            59: (0x808f6da2, "69db16950e362a58abfb13e8ed0ff06903f22399c15786decf50284565ed7beb"),
            60: (0x2de13dbc, "eecf1c66238184c25b1b39d6515ddf232647b46f31ed0cef401a22a405c2a9d2"),
            61: (0x021160cf, "d90a8bc7714dbd26897b12a2fdb24509d342519067d7ac4c5f4d63f04a06c675"),
            62: (0x96080b26, "6def12f0a6553f41f13067987161e9cf8c92bd200416bc8b10c5e4059f2ec51d"),
            63: (0xb9f85655, "f8e5d383544e0de4571e746c5c10ae7f4f7ca3ad18b7c96c778dfce18c8d6186"),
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

    // Only the internal dynamic builder can produce this independently
    // calculated result. No decoded JSON proposal is accepted by the pipeline.
    init(dynamicOptions options: GISNativeOptions, edits: [Edit], sourceLength: UInt64,
         sourceCRC: UInt32, sourceSHA: String, crc: UInt32, sha: String) {
        self.options = options
        self.edits = edits
        self.sourceLength = sourceLength
        self.sourceCRC = sourceCRC
        self.sourceSHA = sourceSHA
        self.crc = crc
        self.sha = sha
        self.dynamic = true
    }

    static func matchesOriginal(_ archive: APKArchive) -> Bool {
        guard let entry = archive.entries[path] else { return false }
        return entry.size == length && entry.crc == originalCRC
    }

    func validateOriginal(_ archive: APKArchive) throws {
        guard let entry = archive.entries[Self.path], entry.size == sourceLength,
              entry.crc == sourceCRC else {
            throw PatchError("2ГИС: нативная библиотека отличается от исследованной версии. Снимите экспериментальные нативные патчи.")
        }
    }

    func validateResult(_ archive: APKArchive) throws {
        guard let entry = archive.entries[Self.path], entry.size == sourceLength, entry.crc == crc else {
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
        guard size == Int(sourceLength), try Self.digestFile(temporary) == sha else {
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

    static func verifiedSource(root: URL, length: UInt64 = Self.length, sha: String = Self.originalSHA) throws -> URL {
        let url = root.appendingPathComponent(Self.path)
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              values.fileSize == Int(length),
              url.resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().appendingPathComponent(Self.path).path,
              try Self.digestFile(url) == sha else {
            throw PatchError("2ГИС: SHA-256 исходной библиотеки не совпадает. Нативные изменения отменены.")
        }
        return url
    }

    func apply(root: URL) throws {
        let url = try Self.verifiedSource(root: root, length: sourceLength, sha: sourceSHA)
        let file = try FileHandle(forUpdating: url)
        do { try Self.rewrite(file, edits: edits); try file.close() }
        catch { try? file.close(); throw error }
        guard try Self.digestFile(url) == sha else {
            throw PatchError("2ГИС: SHA-256 изменённой библиотеки не совпадает с планом.")
        }
    }
}
