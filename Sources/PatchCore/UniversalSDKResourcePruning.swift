import Foundation

/// Strict resource-bearing extension of the existing isolated-class mode.
/// No resource bytes are modified. Unknown payload types fail closed.
public struct UniversalSDKResourcePruningAudit: Codable, Sendable {
    public var expectedFiles = 0
    public var scannedFiles = 0
    public var scannedBytes: UInt64 = 0
    public var checkedOwners:[String] = []
    public var referencedOwners:[String] = []
    public var error:String? = nil
    public var rasterFiles:Int? = nil
    public var complete:Bool {
        error == nil && expectedFiles > 0 && expectedFiles == scannedFiles && !checkedOwners.isEmpty
    }
    public var lines:[String] {
        var result = ["Допуск ресурсов: \(scannedFiles)/\(expectedFiles) файлов, \(scannedBytes) байт; защищено совпадениями \(referencedOwners.count) классов."]
        if let rasterFiles { result.append("  Проверено растровых ресурсов: \(rasterFiles).") }
        if let error { result.append("  " + error) }
        return result
    }
}
enum UniversalSDKResourcePruning {
    static let maxFiles = 256
    static let maxTotal:UInt64 = 64*1024*1024
    static let maxTable = 32*1024*1024
    static let maxXML = 1024*1024
    static let maxRaster = 4*1024*1024
    private static let invalid = PatchError("SDK: ресурсы не прошли строгий допуск или изменились после сборки.")
    static func payloads(_ archive:APKArchive) -> [String] {
        archive.entries.keys.filter {
            $0 != "AndroidManifest.xml" && !APKArchive.isDex($0) && !APKArchive.isSignature($0)
        }.sorted()
    }
    static func acceptedPath(_ path:String) -> Bool {
        if path == "resources.arsc" { return true }
        let parts = path.split(separator:"/",omittingEmptySubsequences:false)
        guard parts.count == 3,parts[0] == "res",
              path.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) ||
                 (48...57).contains($0) || [UInt8(45),46,47,95].contains($0) }) else { return false }
        let kind = parts[1].split(separator:"-").first
        if isRaster(path) { return kind == "drawable" || kind == "mipmap" }
        guard parts[2].hasSuffix(".xml") else { return false }
        // raw and arbitrary asset files can contain code or nested archives.
        return ["anim","animator","color","drawable","font","interpolator","layout","menu","mipmap","navigation","transition","xml"].contains(kind.map(String.init) ?? "")
    }
    static func isRaster(_ path:String) -> Bool { path.hasSuffix(".png") || path.hasSuffix(".webp") || path.hasSuffix(".jpg") || path.hasSuffix(".jpeg") }
    static func limit(_ path:String) -> Int {
        path == "resources.arsc" ? maxTable : (isRaster(path) ? maxRaster : maxXML)
    }
    static func eligibleArchive(_ archive:APKArchive?) -> Bool {
        guard let archive,!archive.dex.isEmpty else { return false }
        if UniversalSDKMarkerPruning.eligibleArchive(archive) { return true }
        let paths = payloads(archive)
        guard archive.entries["resources.arsc"] != nil,!paths.isEmpty,paths.count <= maxFiles else { return false }
        var total:UInt64 = 0
        for path in paths {
            guard acceptedPath(path),let size = archive.entries[path]?.size,size > 0,
                  size <= UInt64(limit(path)),size <= maxTotal-total else { return false }
            total += size
        }
        return true
    }
    static func matches(_ data:Data,path:String,owner:String) -> Bool {
        guard let name = owner.dropLast().split(separator:"/").last else { return true }
        let simple = String(name)
        let ascii = Data(simple.utf8),wide = simple.data(using:.utf16LittleEndian) ?? Data()
        return path.lowercased().contains(simple.lowercased()) || data.range(of:ascii) != nil ||
            (!wide.isEmpty && data.range(of:wide) != nil)
    }
    static func inspect(apk:URL,archive:APKArchive,owners:Set<String>,
                        resourceAudit:UniversalSDKResourceAudit?) -> UniversalSDKResourcePruningAudit {
        var result = UniversalSDKResourcePruningAudit()
        let paths = payloads(archive)
        result.expectedFiles = paths.count
        result.checkedOwners = owners.sorted()
        guard eligibleArchive(archive),!paths.isEmpty,!owners.isEmpty,
              owners.count <= UniversalSDKMarkerPruning.maxCandidates,
              owners.allSatisfy(UniversalSDKMarkerPruning.allowedOwner),
              let resourceAudit,resourceAudit.error == nil,resourceAudit.tableIDs > 0,
              resourceAudit.namedIDs == 0 || (resourceAudit.dexScanned == resourceAudit.dexExpected &&
                  resourceAudit.payloadScanned == resourceAudit.payloadExpected && resourceAudit.reviewFiles != nil) else {
            result.error = "Неподдерживаемые файлы или неполный анализ resources.arsc."; return result
        }
        var referenced = Set<String>()
        result.rasterFiles = 0
        do {
            for path in paths {
                let bytes = try APKInspector.readEntry(apk,name:path,maxBytes:limit(path))
                guard UInt64(bytes.count) == archive.entries[path]?.size else { throw invalid }
                if path == "resources.arsc" {
                    // The resource inventory already validated table layout.
                    guard bytes.prefix(4).elementsEqual([2,0,12,0]) else { throw invalid }
                } else if isRaster(path) {
                    guard UniversalSDKRasterResource.validate(bytes,path:path) else { throw invalid }
                    result.rasterFiles = (result.rasterFiles ?? 0)+1
                } else {
                    _ = try GISResourceReferences.binaryXML(bytes,candidates:[])
                }
                for owner in owners where !referenced.contains(owner) {
                    if matches(bytes,path:path,owner:owner) { referenced.insert(owner) }
                }
                result.scannedFiles += 1
                result.scannedBytes += UInt64(bytes.count)
            }
        } catch { result.error = error.localizedDescription }
        result.referencedOwners = referenced.sorted()
        return result
    }
    /// CRC/size checks remain in APKArchive.verifyRebuilt. In this narrow
    /// extension also compare exact uncompressed bytes and reject new payloads.
    static func verifyPreserved(original:URL,rebuilt:URL,archive:APKArchive) throws {
        guard eligibleArchive(archive) else { throw invalid }
        let paths = payloads(archive)
        let actual = try APKArchive.read(rebuilt,requireCaseInsensitivePaths:false)
        guard paths == payloads(actual) else { throw invalid }
        for path in paths {
            guard archive.entries[path]?.size == actual.entries[path]?.size else { throw invalid }
            let before = try APKInspector.readEntry(original,name:path,maxBytes:limit(path))
            let after = try APKInspector.readEntry(rebuilt,name:path,maxBytes:limit(path))
            guard UInt64(before.count) == archive.entries[path]?.size,before == after else { throw invalid }
        }
    }
}
