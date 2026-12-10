import Foundation

public enum OutputNaming {
    /// Pick a new sibling path. Pipeline still checks and publishes without overwriting.
    public static func next(to input: URL, fileManager: FileManager = .default) -> URL? {
        let folder = input.deletingLastPathComponent()
        let name = APKZipInput.matches(input) ? input.deletingPathExtension() : input
        let stem = name.deletingPathExtension().lastPathComponent
        for index in 1...10_000 {
            let suffix = index == 1 ? "-patched" : "-patched-\(index)"
            let candidate = folder.appendingPathComponent(stem + suffix + (input.pathExtension.lowercased() == "apks" ? ".apks" : ".apk"))
            if !fileManager.fileExists(atPath: candidate.path),
               (try? fileManager.destinationOfSymbolicLink(atPath: candidate.path)) == nil {
                return candidate
            }
        }
        return nil
    }
}
