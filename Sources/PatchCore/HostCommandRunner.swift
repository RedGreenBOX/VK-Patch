import Foundation

/// A host executes a fixed tool ID, without shell parsing. It must synchronously
/// write UTF-8 output to the supplied log and return a nonzero status on failure.
/// Tool output is delivered after each host call, not streamed while it runs.
public struct HostCommandRunner: PatchCommandRunner {
    public struct Command: Codable, Sendable {
        public let tool: String
        public let arguments: [String]
        public let log: String
        public let temporaryDirectory: String?
    }
    public let available: Set<String>
    private let invoke: @Sendable (Data) -> Int32

    public init(available: Set<String>, invoke: @escaping @Sendable (Data) -> Int32) {
        self.available = available; self.invoke = invoke
    }

    public func execute(_ path: String, _ args: [String], log: URL, temporaryDirectory: URL?,
                        captureOutput: Bool, onOutput: (String) -> Void) throws -> String {
        guard available.contains(path), !path.isEmpty else { throw PatchError("Host tool unavailable: " + path) }
        let command = Command(tool: path, arguments: args, log: log.path,
                              temporaryDirectory: temporaryDirectory?.path)
        try Data().write(to: log, options: .atomic)
        let status = invoke(try JSONEncoder().encode(command))
        let reader = try FileHandle(forReadingFrom: log)
        defer { try? reader.close() }
        var buffer = LiveOutputBuffer()
        var captured = Data()
        let maxCapture = 16 * 1024 * 1024
        while let block = try reader.read(upToCount: 65_536), !block.isEmpty {
            if let text = buffer.receive(block), !text.isEmpty { onOutput(text) }
            if captureOutput {
                guard block.count <= maxCapture - captured.count else { throw PatchError("Host tool response exceeds capture limit") }
                captured.append(block)
            }
        }
        if let text = buffer.receive(Data(), final: true), !text.isEmpty { onOutput(text) }
        guard status == 0 else { throw PatchError("Host tool " + path + " failed (code " + String(status) + ")") }
        return captureOutput ? String(decoding: captured, as: UTF8.self) : ""
    }
}
