import Foundation
#if os(macOS)
import Darwin
#endif

/// Keep disk image and workspace lock on the host filesystem. All APK
/// extraction, temporary tool files and rebuilds use a verified case-sensitive
/// filesystem. No resource renaming, system disk formatting or sudo.
enum CaseSensitiveWorkspace {
    private static let imageName = "case-sensitive.sparseimage"
    private static let mountName = "case-volume"
    private static let error = PatchError("Не удалось подготовить чувствительную к регистру рабочую область. Проверьте свободное место и доступность hdiutil; APK не распакован.")

    static func probe(_ root: URL) throws -> Bool {
        let fm = FileManager.default
        let dir = root.appendingPathComponent(".case-probe-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: dir) }
        let lower = dir.appendingPathComponent("resource-a")
        let upper = dir.appendingPathComponent("resource-A")
        try Data([0x61]).write(to: lower, options: .withoutOverwriting)
        if fm.fileExists(atPath: upper.path) { return false }
        try Data([0x41]).write(to: upper, options: .withoutOverwriting)
        return try Data(contentsOf: lower) == Data([0x61]) && Data(contentsOf: upper) == Data([0x41])
    }

    static func mount(in root: URL, requiredBytes: UInt64) throws -> URL {
        #if os(macOS)
        let fm = FileManager.default
        let image = root.appendingPathComponent(imageName)
        let mount = root.appendingPathComponent(mountName, isDirectory: true)
        guard !fm.fileExists(atPath: image.path), !fm.fileExists(atPath: mount.path),
              requiredBytes <= UInt64.max - 1_073_741_824 else { throw error }
        // Sparse image grows on demand. Leave headroom for filesystem metadata.
        let mib = max(UInt64(1024), (requiredBytes + 1_073_741_824) / 1_048_576)
        try fm.createDirectory(at: mount, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let tool = "/usr/bin/hdiutil"
        _ = try Pipeline.command(tool, ["create", "-type", "SPARSE", "-fs", "Case-sensitive APFS",
            "-size", "\(mib)m", "-volname", "VKPatch-" + root.lastPathComponent, image.path],
            log: root.appendingPathComponent("case-create.log"))
        _ = try Pipeline.command(tool, ["attach", "-nobrowse", "-noautoopen", "-owners", "off",
            "-mountpoint", mount.path, image.path], log: root.appendingPathComponent("case-attach.log"))
        // Do not trust a successful command alone: confirm the separate volume
        // and actual case-sensitive behavior before running any extractor.
        guard let hostDevice = device(root), let mountedDevice = device(mount),
              hostDevice != mountedDevice, try probe(mount) else { throw error }
        try APKArchive.checkSpace(mount, required: requiredBytes)
        let work = mount.appendingPathComponent("work", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        return work
        #else
        throw error
        #endif
    }

    #if os(macOS)
    private static func device(_ url: URL) -> Int32? {
        var info = stat()
        guard lstat(url.path, &info) == 0,
              (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) else { return nil }
        return info.st_dev
    }

    private static func attachedImages() -> [[String: Any]]? {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        p.arguments = ["info", "-plist"]
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do {
            try p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0,
                  let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                  let images = plist["images"] as? [[String: Any]] else { return nil }
            return images
        } catch { return nil }
    }

    private static func entries(for image: URL) -> [[String: Any]]? {
        guard let images = attachedImages() else { return nil }
        let wanted = image.resolvingSymlinksInPath().standardizedFileURL.path
        return images.filter { item in
            guard let path = item["image-path"] as? String else { return false }
            return URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path == wanted
        }
    }
    #endif

    /// Called while holding the outer workspace lock, including stale cleanup.
    /// Never recursively delete a mounted volume. Never force detach, and
    /// only detach a device that belongs to our exact backing image.
    static func detachIfNeeded(in root: URL) -> Bool {
        let fm = FileManager.default
        let image = root.appendingPathComponent(imageName)
        let mount = root.appendingPathComponent(mountName, isDirectory: true)
        guard fm.fileExists(atPath: image.path) || fm.fileExists(atPath: mount.path) else { return true }
        #if os(macOS)
        guard let attached = entries(for: image), attached.count <= 1 else { return false }
        if let item = attached.first {
            guard let entities = item["system-entities"] as? [[String: Any]],
                  let dev = entities.compactMap({ $0["dev-entry"] as? String }).first,
                  dev.hasPrefix("/dev/disk"),
                  !dev.dropFirst("/dev/disk".count).isEmpty,
                  dev.dropFirst("/dev/disk".count).allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
            do {
                _ = try Pipeline.command("/usr/bin/hdiutil", ["detach", dev],
                    log: root.appendingPathComponent("case-detach-" + UUID().uuidString + ".log"))
            } catch { return false }
        }
        guard let remaining = entries(for: image), remaining.isEmpty else { return false }
        if fm.fileExists(atPath: mount.path) {
            guard let host = device(root), let child = device(mount), host == child else { return false }
        }
        return true
        #else
        // This platform never creates disk images; do not remove an
        // unexpected mount/image that may have been left by another system.
        return false
        #endif
    }
}
