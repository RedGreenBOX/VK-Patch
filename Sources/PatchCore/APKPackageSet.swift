import Foundation

/// A self-contained APK, or one base with resource/ABI configuration APKs.
struct APKPackageSet {
    struct Member {
        let url: URL
        let details: APKInspector.ManifestDetails
        let inventory: APKArchive
    }

    let base: Member
    let configurations: [Member]
    let workspace: URL

    var presentationIdentity: APKIdentity {
        let source = base.details.identity
        return APKIdentity(package: source.package, versionName: source.versionName,
                           versionCode: source.versionCode, isSplit: false)
    }

    static func withExtracted<T>(_ input: URL, use: (Self) throws -> T) throws -> T {
        let archive = try APKArchive.read(input, content: .packageSet)
        let names = archive.entries.keys.filter { $0.lowercased().hasSuffix(".apk") }.sorted()
        let invalid = PatchError("APKS должен содержать один самостоятельный APK или одну базу и её конфигурационные APK без кода.")
        guard (1...64).contains(names.count) else { throw invalid }
        let basenames = names.map { String($0.split(separator: "/").last!) }
        guard Set(basenames.map { $0.lowercased() }).count == names.count,
              names.count == 1 || !archive.entries.keys.contains(where: {
                  $0.lowercased() == "toc.pb" || $0.lowercased().hasSuffix("/toc.pb")
              }), names.allSatisfy({ $0.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[]")) == nil }) else {
            throw invalid
        }
        try APKArchive.checkSpace(FileManager.default.temporaryDirectory, required: archive.expandedSize)
        let workspace = try Workspace()
        defer { _ = workspace.cleanup() }
        var members: [Member] = []
        for (name, basename) in zip(names, basenames) {
            let url = workspace.root.appendingPathComponent(basename)
            guard let entry = archive.entries[name], entry.size > 0 else { throw invalid }
            try extract(input, entry: name, size: entry.size, to: url)
            let details = try APKInspector.details(APKInspector.readManifest(url))
            let inventory = try APKArchive.read(url, requireCaseInsensitivePaths: false, content: details.splitName == nil ? .application : .resourceSplit)
            members.append(Member(url: url, details: details, inventory: inventory))
        }
        let bases = members.filter { $0.details.splitName == nil }
        guard bases.count == 1, let base = bases.first, !base.details.isFeatureSplit,
              !base.details.dependsOnSplit, base.details.identity.versionCode != nil else { throw invalid }
        let configurations = members.filter { $0.details.splitName != nil }
        guard !(configurations.isEmpty && base.details.identity.isSplit),
              Set(configurations.compactMap { $0.details.splitName }).count == configurations.count,
              configurations.allSatisfy({
                  $0.details.splitName?.hasPrefix("config.") == true &&
                  !$0.details.isFeatureSplit && !$0.details.dependsOnSplit &&
                  $0.details.identity.package == base.details.identity.package &&
                  $0.details.identity.versionCode == base.details.identity.versionCode &&
                  $0.details.versionCodeMajor == base.details.versionCodeMajor &&
                  $0.inventory.dex.isEmpty
              }) else { throw invalid }
        return try use(Self(base: base, configurations: configurations, workspace: workspace.root))
    }

    private static func extract(_ archive: URL, entry: String, size: UInt64, to file: URL) throws {
        let invalid = PatchError("Не удалось прочитать запись APKS: \(entry).")
        let pipe = Pipe(), process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", archive.path, entry]
        process.environment = ProcessInfo.processInfo.environment.filter { !["UNZIP", "UNZIPOPT"].contains($0.key) }
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw invalid
        }
        let writer = try FileHandle(forWritingTo: file)
        defer { try? writer.close() }
        try process.run()
        try? pipe.fileHandleForWriting.close()
        defer {
            try? pipe.fileHandleForReading.close()
            if process.isRunning { process.terminate(); process.waitUntilExit() }
        }
        var total: UInt64 = 0
        while let block = try pipe.fileHandleForReading.read(upToCount: 65_536), !block.isEmpty {
            total += UInt64(block.count)
            guard total <= size else { throw invalid }
            try writer.write(contentsOf: block)
        }
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0, total == size else { throw invalid }
    }
}
