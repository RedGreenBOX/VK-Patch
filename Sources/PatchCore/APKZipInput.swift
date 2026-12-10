import Foundation

enum APKZipInput {
    static func matches(_ input: URL) -> Bool {
        input.lastPathComponent.lowercased().hasSuffix(".apk.zip")
    }

    static func withExtracted<T>(_ input: URL, runtime: PatchRuntime, use: (URL) throws -> T) throws -> T {
        guard input.isFileURL, try input.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw PatchError("Выберите обычный файл .apk.zip.")
        }
        let workspace = try runtime.workspaces.create(base: runtime.workspaceBase)
        defer { _ = workspace.cleanup() }
        let apk = workspace.root.appendingPathComponent("input.apk")
        guard FileManager.default.createFile(atPath: apk.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw PatchError("Не удалось подготовить извлечение APK.")
        }
        do {
            let output = try FileHandle(forWritingTo: apk)
            defer { try? output.close() }
            try APKEntryStream.extractSingleAPK(input, prepare: { size in
                guard size > 0 else { throw PatchError("APK в архиве пуст.") }
                try APKArchive.checkSpace(workspace.root, required: size)
            }) { block in
                try runtime.checkCancellation()
                try output.write(contentsOf: block)
            }
        }
        return try use(apk)
    }
}
