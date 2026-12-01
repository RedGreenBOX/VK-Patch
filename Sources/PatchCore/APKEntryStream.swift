import Foundation

/// Sequential bounded extraction shared by APK and APKS readers.
enum APKEntryStream {
    static let blockSize = 65_536

    static func consume(limit:UInt64,exactSize:UInt64? = nil,
                        read:()throws->Data?,write:(Data)throws->Void) throws {
        let invalid = PatchError("Размер распакованной записи не соответствует допустимому.")
        guard exactSize.map({ $0 <= limit }) ?? true else { throw invalid }
        var total:UInt64 = 0
        while let block = try read(),!block.isEmpty {
            let count = UInt64(block.count)
            guard count <= UInt64(blockSize),count <= limit-total else { throw invalid }
            try write(block)
            total += count
        }
        guard exactSize.map({ $0 == total }) ?? true else { throw invalid }
    }

    static func extract(_ archive:URL,name:String,limit:UInt64,exactSize:UInt64? = nil,
                        write:(Data)throws->Void) throws {
        let invalid = PatchError("Не удалось прочитать запись архива: \(name).")
        guard exactSize.map({ $0 <= limit }) ?? true else { throw invalid }
        let process = Process(),pipe = Pipe()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/unzip")
        process.arguments = ["-p",archive.path,name]
        var environment = ProcessInfo.processInfo.environment
        environment.removeValue(forKey:"UNZIP")
        environment.removeValue(forKey:"UNZIPOPT")
        process.environment = environment
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let reader = pipe.fileHandleForReading
        defer { try? reader.close(); try? pipe.fileHandleForWriting.close() }
        try process.run()
        try? pipe.fileHandleForWriting.close()
        do {
            try consume(limit:limit,exactSize:exactSize,read:{
                try reader.read(upToCount:blockSize)
            },write:write)
        } catch {
            // Close the read side before waiting on a blocked writer.
            try? reader.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            throw error
        }
        process.waitUntilExit()
        guard process.terminationReason == .exit,process.terminationStatus == 0 else { throw invalid }
    }
}
