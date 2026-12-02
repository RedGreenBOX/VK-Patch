import Foundation

/// Preview data derived from the selected APK, independently of its version.
public struct APKPresentation: Sendable {
    public let icons: [Data]
    public let canRemoveARM32: Bool
    public let hasSupportedNativeLibrary: Bool

    public static func preparePackageSet(_ input: URL, tools: Tools, runtime: PatchRuntime = .desktop) throws -> (APKIdentity, APKPresentation?) {
        let cacheKey = APKIconCache.key(input)
        return try APKPackageSet.withExtracted(input, workspaceBase: runtime.workspaceBase, workspaces: runtime.workspaces) { package in
            let identity = package.presentationIdentity
            if let cached = APKIconCache.load(cacheKey) { return (identity,APKPresentation(packagedIcons:cached)) }
            let sources = ([package.base] + package.configurations).map {
                APKIconLookup.Source(url: $0.url, archive: $0.inventory)
            }
            let native = APKIconLookup.icons(sources: sources)
            let preview = native.isEmpty ? (try? APKPresentation(input:package.base.url,identity:identity,tools:tools,runtime:runtime)) : nil
            var icons: [Data] = []
            for item in native + (preview?.icons ?? []) where APKIconLookup.validRaster(item) && !icons.contains(item) {
                icons.append(item)
                if icons.count == 8 { break }
            }
            if icons.isEmpty {
                // A density split may contain the launcher bitmap but no usable
                // resource table of its own. Only conventional launcher names.
                for source in sources {
                    for path in launcherPaths(source.archive).prefix(16) {
                        guard let size = source.archive.entries[path]?.size, (1...UInt64(4*1024*1024)).contains(size),
                              let bytes = try? APKInspector.readEntry(source.url,name:path,maxBytes:Int(size)),
                              UInt64(bytes.count) == size, APKIconLookup.validRaster(bytes) else { continue }
                        icons.append(bytes); break
                    }
                    if !icons.isEmpty { break }
                }
            }
            APKIconCache.store(icons,key:cacheKey)
            return (identity, APKPresentation(packagedIcons: icons))
        }
    }

    private init(packagedIcons: [Data]) {
        icons = packagedIcons
        canRemoveARM32 = false
        hasSupportedNativeLibrary = false
    }

    public init(input: URL, identity: APKIdentity, tools: Tools, runtime: PatchRuntime = .desktop) throws {
        if input.pathExtension.lowercased() == "apks" {
            let (_, preview) = try Self.preparePackageSet(input, tools: tools, runtime: runtime)
            icons = preview?.icons ?? []
            canRemoveARM32 = false
            hasSupportedNativeLibrary = false
            return
        }
        let archive = try APKArchive.read(input, requireCaseInsensitivePaths: false)
        let knownLibrary = GISNativePlan.matchesOriginal(archive)
        canRemoveARM32 = identity.profile == .gis &&
            (try? archive.arm64Removal()) != nil
        hasSupportedNativeLibrary = canRemoveARM32 && knownLibrary

        let cacheKey = APKIconCache.key(input)
        if let cached = APKIconCache.load(cacheKey) { icons = cached; return }
        let rasterExtensions: Set<String> = ["png", "webp", "jpg", "jpeg"]
        func isRaster(_ path: String) -> Bool {
            rasterExtensions.contains(URL(fileURLWithPath: path).pathExtension.lowercased())
        }
        let native = APKIconLookup.icons(sources: [.init(url: input, archive: archive)])
        if !native.isEmpty {
            icons = native
            APKIconCache.store(native,key:cacheKey)
            return
        }
        var candidates: [String] = []
        if let aapt2 = Self.aapt2(tools), let workspace = try? runtime.workspaces.create(base: runtime.workspaceBase) {
            defer { _ = workspace.cleanup() }
            func dump(_ arguments: [String], log: String) -> String? {
                try? runtime.runner.execute(aapt2, ["dump"] + arguments,
                    log: workspace.root.appendingPathComponent(log), temporaryDirectory: nil, captureOutput: true, onOutput: { _ in })
            }
            if let output = dump(["badging", input.path], log: "badging.log") {
                candidates = Self.iconPaths(from: output)
            }
            if !candidates.contains(where: isRaster),
               let manifest = dump(["xmltree", input.path, "--file", "AndroidManifest.xml"], log: "manifest.log") {
                let ids = Self.iconResourceIDs(from: manifest)
                if !ids.isEmpty, let resources = dump(["resources", input.path], log: "resources.log") {
                    let paths = Self.resourcePaths(from: resources, ids: ids)
                    candidates += ids.flatMap { (paths[$0] ?? []).reversed() }
                }
            }
        }
        candidates += Self.launcherPaths(archive)

        let limit = 4 * 1024 * 1024
        var seen = Set<String>()
        var images: [Data] = []
        for path in candidates where seen.insert(path).inserted {
            // unzip interprets glob metacharacters in entry names.
            guard path.hasPrefix("res/"), path.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[]")) == nil,
                  isRaster(path), let entry = archive.entries[path], (1...UInt64(limit)).contains(entry.size),
                  let data = try? APKInspector.readEntry(input, name: path, maxBytes: limit),
                  UInt64(data.count) == entry.size, APKIconLookup.validRaster(data) else { continue }
            images.append(data)
            if images.count == 4 { break }
        }
        icons = images
        APKIconCache.store(images,key:cacheKey)
    }

    private static func launcherPaths(_ archive: APKArchive) -> [String] {
        let names: Set<String> = ["ic_launcher","ic_launcher_round","launcher_icon","app_icon"]
        let raster: Set<String> = ["png","webp","jpg","jpeg"]
        return archive.entries.keys.filter { path in
            let url = URL(fileURLWithPath:path), parent = url.deletingLastPathComponent().lastPathComponent
            return path.hasPrefix("res/") && (parent.hasPrefix("mipmap") || parent.hasPrefix("drawable")) &&
                path.rangeOfCharacter(from:CharacterSet(charactersIn:"*?[]")) == nil &&
                raster.contains(url.pathExtension.lowercased()) && names.contains(url.deletingPathExtension().lastPathComponent)
        }.sorted { (archive.entries[$0]?.size ?? 0,$0) > (archive.entries[$1]?.size ?? 0,$1) }
    }

    static func iconPaths(from badging: String) -> [String] {
        var densities: [(Int, String)] = []
        var defaults: [String] = []
        for line in badging.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("application-icon-"),
               let colon = line.firstIndex(of: ":"),
               let density = Int(line[line.index(line.startIndex, offsetBy: "application-icon-".count)..<colon]) {
                let value = line[line.index(after: colon)...]
                if value.first == "'", value.last == "'", value.count > 2 {
                    densities.append((density, String(value.dropFirst().dropLast())))
                }
            } else if line.hasPrefix("application:") || line.hasPrefix("launchable-activity:"),
                      let start = line.range(of: " icon='"),
                      let end = line[start.upperBound...].firstIndex(of: "'") {
                defaults.append(String(line[start.upperBound..<end]))
            }
        }
        return densities.sorted { $0.0 > $1.0 }.map { $0.1 } + defaults
    }

    static func iconResourceIDs(from manifest: String) -> [String] {
        let lines = manifest.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard let application = lines.firstIndex(where: { $0 == "E: application" || $0.hasPrefix("E: application ") || $0.hasPrefix("E: application(") }) else { return [] }
        let attributes = lines.dropFirst(application + 1).prefix { $0.hasPrefix("A:") }
        return ["icon", "roundIcon"].compactMap { name in
            guard let line = attributes.first(where: { $0.contains("/apk/res/android:" + name + "(") }),
                  let reference = line.range(of: "=@0x") else { return nil }
            let hex = line[reference.upperBound...].prefix(while: \.isHexDigit).lowercased()
            return hex.count == 8 ? "0x" + hex : nil
        }
    }

    static func resourcePaths(from resources: String, ids: [String]) -> [String: [String]] {
        let wanted = Set(ids)
        var current: String?
        var paths: [String: [String]] = [:]
        for line in resources.split(whereSeparator: \.isNewline) {
            let item = line.drop(while: \.isWhitespace)
            if item.hasPrefix("resource ") {
                let id = String(item.dropFirst("resource ".count).prefix(while: { !$0.isWhitespace }))
                current = wanted.contains(id) ? id : nil
            } else if let current, let marker = item.range(of: "(file) ") {
                let path = item[marker.upperBound...].prefix(while: { !$0.isWhitespace })
                paths[current, default: []].append(String(path))
            }
        }
        return paths
    }

    private static func aapt2(_ tools: Tools) -> String? {
        let fm = FileManager.default
        let directories = [tools.zipalign, tools.apktool].filter { $0.hasPrefix("/") }
            .map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
            .map(String.init).filter { $0.hasPrefix("/") }
        return (directories + path).map { $0 + "/aapt2" }.first { fm.isExecutableFile(atPath: $0) }
    }
}
