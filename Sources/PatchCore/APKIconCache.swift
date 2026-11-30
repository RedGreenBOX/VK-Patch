import Foundation
#if os(macOS)
import CryptoKit
#endif

/// Positive-only icon cache. Keys are hashes of complete source bytes,
/// not package name, version, path or ZIP CRC. Cache failures never block
/// preview extraction. A renderer epoch invalidates old representations.
enum APKIconCache {
    static let epoch = "icon-v4"
    static let maxEntryBytes = 8*1024*1024
    static let maxCacheBytes = 64*1024*1024
    static let maxEntries = 128
    private static let lock = NSLock()

    static func key(_ url: URL) -> String? {
        #if os(macOS)
        guard let before = try? url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.contentModificationDateKey]),
              before.isRegularFile == true,let size = before.fileSize,size > 0,
              size <= 4*1024*1024*1024,let handle = try? FileHandle(forReadingFrom:url) else { return nil }
        defer { try? handle.close() }
        var sha = SHA256(), count = 0
        do {
            while let block = try handle.read(upToCount:1024*1024),!block.isEmpty {
                count += block.count
                guard count <= size else { return nil }
                sha.update(data:block)
            }
        } catch { return nil }
        guard count == size,let after = try? url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey]),
              after.fileSize == size,after.contentModificationDate == before.contentModificationDate else { return nil }
        return epoch+"-"+sha.finalize().map { String(format:"%02x",Int($0)) }.joined()
        #else
        return nil
        #endif
    }

    private static func folder() -> URL? {
        guard let root = FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask).first else { return nil }
        return root.appendingPathComponent("VKPatchStudio",isDirectory:true).appendingPathComponent("APKIcons",isDirectory:true)
    }
    private static func validKey(_ key: String) -> Bool {
        guard key.hasPrefix(epoch+"-"),key.count == epoch.count+65 else { return false }
        return key.dropFirst(epoch.count+1).utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    static func load(_ key: String?,directory: URL? = nil) -> [Data]? {
        guard let key,validKey(key),let dir = directory ?? folder() else { return nil }
        lock.lock(); defer { lock.unlock() }
        let url = dir.appendingPathComponent(key+".plist")
        guard let info = try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              info.isRegularFile == true,info.isSymbolicLink != true,
              let size = info.fileSize,(1...maxEntryBytes).contains(size) else { return nil }
        guard let data = try? Data(contentsOf:url),data.count == size,
              let icons = try? PropertyListDecoder().decode([Data].self,from:data),
              (1...8).contains(icons.count),icons.allSatisfy(APKIconLookup.validRaster) else {
            try? FileManager.default.removeItem(at:url); return nil
        }
        try? FileManager.default.setAttributes([.modificationDate:Date()],ofItemAtPath:url.path)
        return icons
    }
    static func store(_ icons: [Data],key: String?,directory: URL? = nil) {
        guard let key,validKey(key),let dir = directory ?? folder() else { return }
        var selected: [Data] = [], bytes = 0
        for icon in icons.prefix(8) where APKIconLookup.validRaster(icon) {
            guard bytes+icon.count <= maxEntryBytes-4096 else { break }
            selected.append(icon); bytes += icon.count
        }
        guard !selected.isEmpty,let data = try? PropertyListEncoder().encode(selected),
              data.count <= maxEntryBytes else { return }
        lock.lock(); defer { lock.unlock() }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            try data.write(to:dir.appendingPathComponent(key+".plist"),options:.atomic)
        } catch { return }
        let keys: Set<URLResourceKey> = [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]
        guard let urls = try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles]) else { return }
        let entries = urls.compactMap { url -> (URL,Int,Date)? in
            guard url.pathExtension == "plist",validKey(url.deletingPathExtension().lastPathComponent),
                  let info = try? url.resourceValues(forKeys:keys),info.isRegularFile == true,
                  info.isSymbolicLink != true,let size = info.fileSize else { return nil }
            return (url,size,info.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 > $1.2 }
        var total = 0
        for (index,entry) in entries.enumerated() {
            if index >= maxEntries || entry.1 > maxCacheBytes-total { try? fm.removeItem(at:entry.0) }
            else { total += entry.1 }
        }
    }
}
