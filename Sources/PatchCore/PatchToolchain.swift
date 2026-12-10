import Foundation

/// Tool identifiers may be absolute native paths or application-defined IDs.
/// Non-desktop providers must supply a matching runner and availability check.
public protocol PatchToolchain: Sendable {
    func discover() -> Tools
    func javaCheck(for tools: Tools) -> String?
    func aapt2(for tools: Tools) -> String?
    func rebuildCommand(for tools: Tools) -> String
    func selectiveAnalysisTool(for tools: Tools) -> String?
}

public extension PatchToolchain {
    func javaCheck(for tools: Tools) -> String? { nil }
    func aapt2(for tools: Tools) -> String? { nil }
    func rebuildCommand(for tools: Tools) -> String { "b" }
    func selectiveAnalysisTool(for tools: Tools) -> String? { nil }
}

/// An explicit toolset for embedded hosts; never searches PATH or trusts a
/// user-supplied path as a bundled Java preflight.
public struct ConfiguredToolchain: PatchToolchain {
    public let tools: Tools
    public let aapt2ID: String?
    public init(tools: Tools, aapt2ID: String? = nil) {
        self.tools = tools; self.aapt2ID = aapt2ID
    }
    public func discover() -> Tools { tools }
    public func aapt2(for tools: Tools) -> String? { tools == self.tools ? aapt2ID : nil }
}

/// Desktop discovery only. No shell is invoked; Windows requires real .exe
/// launchers, not .bat/.cmd scripts. Embedded Android hosts use ConfiguredToolchain.
public struct DesktopToolchain: PatchToolchain {
    public let resourceURL: URL?
    private let environment: [String: String]
    private let home: String

    public init(resourceURL: URL? = Bundle.main.resourceURL,
                environment: [String: String] = ProcessInfo.processInfo.environment,
                home: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.resourceURL = resourceURL; self.environment = environment; self.home = home
    }

    static func absolute(_ path: String) -> Bool {
        #if os(Windows)
        let bytes = Array(path.utf8)
        return path.hasPrefix("\\\\") || path.hasPrefix("//") ||
            (bytes.count >= 3 && ((65...90).contains(bytes[0]) || (97...122).contains(bytes[0])) &&
             bytes[1] == 58 && (bytes[2] == 47 || bytes[2] == 92))
        #else
        return path.hasPrefix("/")
        #endif
    }

    public static func isExecutable(_ path: String) -> Bool {
        guard absolute(path), !path.contains("\0") else { return false }
        #if os(Windows)
        guard path.lowercased().hasSuffix(".exe") else { return false }
        #endif
        return FileManager.default.isExecutableFile(atPath: path)
    }

    private func executableName(_ name: String) -> String {
        #if os(Windows)
        return name + ".exe"
        #else
        return name
        #endif
    }
    private func child(_ directory: String, _ name: String) -> String {
        URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(name).path
    }
    private var searchPath: [String] {
        #if os(Windows)
        let separator: Character = ";"
        let defaults: [String] = []
        #else
        let separator: Character = ":"
        let defaults = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        #endif
        return (environment["PATH"] ?? "").split(separator: separator).map(String.init) + defaults
    }
    public func locate(_ name: String, extra: [String] = []) -> String {
        (extra + searchPath).filter(Self.absolute).map { child($0, executableName(name)) }
            .first(where: Self.isExecutable) ?? ""
    }

    public func discover() -> Tools {
        let fm = FileManager.default
        #if os(Windows)
        let defaultRoots = [environment["LOCALAPPDATA"].map { child($0, "Android/Sdk") }].compactMap { $0 }
        #elseif os(macOS)
        let defaultRoots = [child(home, "Library/Android/sdk")]
        #else
        let defaultRoots = [child(home, "Android/Sdk"), child(home, "Library/Android/sdk")]
        #endif
        let roots = ([environment["ANDROID_SDK_ROOT"], environment["ANDROID_HOME"]].compactMap { $0 } + defaultRoots)
            .filter(Self.absolute)
        let buildTools = roots.flatMap { root -> [String] in
            let folder = child(root, "build-tools")
            return ((try? fm.contentsOfDirectory(atPath: folder)) ?? [])
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .map { child(folder, $0) }
        }
        let names = ["apktool", "zipalign", "apksigner", "keytool"]
        if let bin = resourceURL?.appendingPathComponent("Toolchain/bin", isDirectory: true).path {
            let paths = names.map { child(bin, executableName($0)) }
            if paths.allSatisfy(Self.isExecutable) {
                return Tools(apktool: paths[0], zipalign: paths[1], apksigner: paths[2], keytool: paths[3])
            }
        }
        let java = environment["JAVA_HOME"].map { [child($0, "bin")] } ?? []
        return Tools(apktool: locate("apktool"), zipalign: locate("zipalign", extra: buildTools),
                     apksigner: locate("apksigner", extra: buildTools), keytool: locate("keytool", extra: java))
    }

    public func javaCheck(for tools: Tools) -> String? {
        #if os(macOS) || os(Linux)
        guard let bin = resourceURL?.appendingPathComponent("Toolchain/bin", isDirectory: true),
              !tools.apktool.isEmpty,
              URL(fileURLWithPath: tools.apktool).standardizedFileURL == bin.appendingPathComponent("apktool").standardizedFileURL else { return nil }
        return bin.appendingPathComponent("java-check").path
        #else
        return nil
        #endif
    }

    public func aapt2(for tools: Tools) -> String? {
        let directories = [tools.zipalign, tools.apktool].filter(Self.absolute)
            .map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
        // Preserve the original preview lookup order and avoid current-directory lookup.
        #if os(Windows)
        let separator: Character = ";"
        #else
        let separator: Character = ":"
        #endif
        let path = (environment["PATH"] ?? "").split(separator: separator).map(String.init).filter(Self.absolute)
        return (directories + path).map { child($0, executableName("aapt2")) }.first(where: Self.isExecutable)
    }

    public func rebuildCommand(for tools: Tools) -> String {
        javaCheck(for: tools) == nil ? "b" : "--raw-build"
    }

    public func selectiveAnalysisTool(for tools: Tools) -> String? {
        #if os(macOS)
        guard javaCheck(for: tools) != nil,
              let bin = resourceURL?.appendingPathComponent("Toolchain/bin", isDirectory: true) else { return nil }
        let path = bin.appendingPathComponent("selective-analysis").path
        return Self.isExecutable(path) ? path : nil
        #else
        return nil
        #endif
    }
}
