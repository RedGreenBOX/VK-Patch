import Foundation

/// Launch a trusted, explicitly configured JAR through a native Java executable.
/// No shell, command-line string parsing, or implicit search for JAR files.
/// The host must supply the actual JARs and Java distribution.
public struct JavaToolRunner: PatchCommandRunner {
    public struct Tool: Sendable, Equatable {
        public let jar: URL
        public let javaOptions: [String]
        public init(jar: URL, javaOptions: [String] = []) {
            self.jar = jar; self.javaOptions = javaOptions
        }
    }

    private let native: any PatchCommandRunner
    private let nativeAvailable: @Sendable (String) -> Bool
    public let java: String
    public let jars: [String: Tool]

    public init(java: String, jars: [String: Tool],
                native: any PatchCommandRunner = DesktopCommandRunner(),
                nativeAvailable: @escaping @Sendable (String) -> Bool = { DesktopToolchain.isExecutable($0) }) {
        self.java = java; self.jars = jars
        self.native = native; self.nativeAvailable = nativeAvailable
    }

    public func isAvailable(_ id: String) -> Bool {
        guard let tool = jars[id] else { return nativeAvailable(id) }
        guard !id.isEmpty, nativeAvailable(java), tool.jar.isFileURL,
              tool.jar.pathExtension.lowercased() == "jar",
              (try? FileManager.default.attributesOfItem(atPath: tool.jar.path)[.type] as? FileAttributeType) == .typeRegular else { return false }
        return true
    }

    public func execute(_ path: String, _ args: [String], log: URL, temporaryDirectory: URL?,
                        captureOutput: Bool, onOutput: (String) -> Void) throws -> String {
        guard isAvailable(path) else { throw PatchError("Tool unavailable: " + path) }
        guard let tool = jars[path] else {
            return try native.execute(path, args, log: log, temporaryDirectory: temporaryDirectory,
                                      captureOutput: captureOutput, onOutput: onOutput)
        }
        let arguments = tool.javaOptions + ["-jar", tool.jar.path] + args
        return try native.execute(java, arguments, log: log, temporaryDirectory: temporaryDirectory,
                                  captureOutput: captureOutput, onOutput: onOutput)
    }
}
