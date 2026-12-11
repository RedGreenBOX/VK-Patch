import Foundation

public struct APKIdentity: Sendable, Equatable, Codable {
    public let package: String
    public let versionName: String?
    public let versionCode: String?
    public let isSplit: Bool
    public var profile: ApplicationProfile? { isSplit ? nil : ApplicationProfile(rawValue: package) }
    public var knownBuild: Bool {
        (profile == .vk && versionCode == "62209") || (profile == .video && versionCode == "57043") || (profile == .gis && versionCode == "282010641") || (profile == .maxMessenger && versionCode == "6936") || (profile == .yandexBrowser && versionCode == YandexBrowser1928364978Profile.versionCode)
    }
}

public enum APKInspector {
    static let maxManifestBytes = 8 * 1024 * 1024
    public static func acceptsInput(_ input: URL) -> Bool {
        ["apk", "apks"].contains(input.pathExtension.lowercased()) || APKZipInput.matches(input)
    }

    public static func identify(_ input: URL, runtime: PatchRuntime = .desktop) throws -> APKIdentity {
        if APKZipInput.matches(input) {
            return try APKZipInput.withExtracted(input, runtime: runtime) { try parse(readManifest($0)) }
        }
        if input.pathExtension.lowercased() == "apks" {
            return try APKPackageSet.withExtracted(input, workspaceBase: runtime.workspaceBase,
                                                   workspaces: runtime.workspaces) { $0.presentationIdentity }
        }
        guard acceptsInput(input) else { throw PatchError("Выберите APK, APKS или .apk.zip.") }
        return try parse(readManifest(input))
    }

    struct ManifestDetails {
        let identity: APKIdentity
        let splitName: String?
        let isFeatureSplit: Bool
        let dependsOnSplit: Bool
        let versionCodeMajor: UInt32
    }
    static func readManifest(_ input: URL) throws -> Data {
        try readEntry(input, name: "AndroidManifest.xml", maxBytes: maxManifestBytes)
    }

    static func readEntry(_ input: URL, name: String, maxBytes: Int) throws -> Data {
        try readEntry(APKEntryStream.Reader(input, names: [name]), name: name, maxBytes: maxBytes)
    }

    static func readEntry(_ source: APKEntryStream.Reader, name: String, maxBytes: Int) throws -> Data {
        let input = source.archive
        guard input.isFileURL, input.pathExtension.lowercased() == "apk" else { throw PatchError("Выберите файл APK.") }
        let values = try input.resourceValues(forKeys: [.isRegularFileKey])
        guard values.isRegularFile == true else { throw PatchError("APK должен быть обычным файлом.") }
        guard maxBytes >= 0 else { throw PatchError("Некорректный лимит записи APK.") }
        var data = Data()
        try source.extract(name: name, limit: UInt64(maxBytes)) { block in
            data.append(block)
        }
        return data
    }

    /// Use the validated central-directory size to choose the storage.
    /// Both paths enforce the exact decompressed length before parsing.
    static func readDEX(_ input:URL,name:String,maxBytes:Int,expectedSize:UInt64?) throws -> Data {
        try readDEX(APKEntryStream.Reader(input, names: [name]), name: name, maxBytes: maxBytes, expectedSize: expectedSize)
    }

    static func readDEX(_ source: APKEntryStream.Reader, name: String, maxBytes: Int, expectedSize: UInt64?) throws -> Data {
        let input = source.archive
        guard APKArchive.isDex(name),maxBytes > 0,let size = expectedSize,
              size > 0,size <= UInt64(maxBytes),
              input.isFileURL,input.pathExtension.lowercased() == "apk",
              try input.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else {
            throw PatchError("Некорректный размер или путь записи DEX.")
        }
        if !APKEntryMapping.usesFileBacking(size:size) {
            var data = Data()
            data.reserveCapacity(Int(size))
            try source.extract(name: name, limit: size, exactSize: size) { data.append($0) }
            return data
        }
        return try APKEntryMapping.materialize(size:Int(size),limit:maxBytes) { writer in
            try source.extract(name: name, limit: size, exactSize: size) {
                try writer.write(contentsOf:$0)
            }
        }
    }

    struct ManifestNode {
        let name: String
        let depth: Int
        let parentName: String?
        let offset: Int
        let size: Int
        let namespaceIndex: Int
        let nameIndex: Int
        let attributeCount: Int
        let androidStrings: [String: String]
        var androidIntegers: [String: UInt32] = [:]
        var androidReferences: [String: UInt32] = [:]
        var exported: (value: Bool, attributeOffset: Int)?
        var required: Bool?
    }

    static func parse(_ data: Data, visit: ((ManifestNode) throws -> Void)? = nil) throws -> APKIdentity {
        try details(data, visit: visit).identity
    }

    static func details(_ data: Data, visit: ((ManifestNode) throws -> Void)? = nil) throws -> ManifestDetails {
        let invalid = PatchError("Повреждённый или неподдерживаемый AndroidManifest.xml.")
        guard data.count >= 8, data.count <= maxManifestBytes else { throw invalid }
        let bytes = [UInt8](data)
        func u16(_ i: Int) -> Int { Int(bytes[i]) | (Int(bytes[i+1]) << 8) }
        func u32(_ i: Int) -> Int { u16(i) | (u16(i+2) << 16) }
        guard u16(0) == 3, u16(2) == 8, u32(4) == bytes.count else { throw invalid }
        var pool: [String]? = nil
        var package: String?, versionName: String?, versionCode: String?
        var split = false, stack: [String] = [], closedRoot = false
        var splitName: String?, feature = false, depends = false, versionCodeMajor: UInt32 = 0
        let android = "http://schemas.android.com/apk/res/android"
        var pos = 8
        while pos < bytes.count {
            guard bytes.count - pos >= 8 else { throw invalid }
            let kind = u16(pos), header = u16(pos+2), size = u32(pos+4)
            guard header >= 8, size >= header, size <= bytes.count - pos else { throw invalid }
            let end = pos + size
            if kind == 1 {
                guard pool == nil, header >= 28 else { throw invalid }
                let count = u32(pos+8), styles = u32(pos+12), flags = u32(pos+16)
                let start = u32(pos+20), styleStart = u32(pos+24)
                guard count <= 100_000, styles <= 100_000, (count + styles) * 4 <= size - header,
                      start >= header + (count + styles) * 4, start <= size,
                      styleStart == 0 || (styleStart >= start && styleStart <= size) else { throw invalid }
                let limit = styleStart == 0 ? end : pos + styleStart
                var strings: [String] = []; strings.reserveCapacity(count)
                var decodedBytes = 0
                func length8(_ at: inout Int) throws -> Int {
                    guard at < limit else { throw invalid }; let first = Int(bytes[at]); at += 1
                    if first & 0x80 == 0 { return first }
                    guard at < limit else { throw invalid }; let result = ((first & 0x7f) << 8) | Int(bytes[at]); at += 1; return result
                }
                func length16(_ at: inout Int) throws -> Int {
                    guard limit - at >= 2 else { throw invalid }; let first = u16(at); at += 2
                    if first & 0x8000 == 0 { return first }
                    guard limit - at >= 2 else { throw invalid }; let result = ((first & 0x7fff) << 16) | u16(at); at += 2; return result
                }
                for index in 0..<count {
                    let offset = u32(pos+header+index*4)
                    guard offset < limit - pos - start else { throw invalid }
                    var at = pos + start + offset
                    if flags & 0x100 != 0 {
                        _ = try length8(&at); let n = try length8(&at)
                        guard n < limit-at, decodedBytes + n <= maxManifestBytes * 2,
                              bytes[at+n] == 0, let value = String(bytes: bytes[at..<(at+n)], encoding: .utf8) else { throw invalid }
                        decodedBytes += n
                        strings.append(value)
                    } else {
                        let n = try length16(&at)
                        guard limit-at >= 2, n <= (limit-at-2)/2, decodedBytes + n*2 <= maxManifestBytes * 2,
                              u16(at+n*2) == 0,
                              let value = String(bytes: bytes[at..<(at+n*2)], encoding: .utf16LittleEndian) else { throw invalid }
                        decodedBytes += n*2
                        strings.append(value)
                    }
                }
                pool = strings
            } else if kind == 0x102 || kind == 0x103 {
                guard let pool, header == 16, size >= header + 8 else { throw invalid }
                func string(_ i: Int) throws -> String {
                    guard i < pool.count else { throw invalid }; return pool[i]
                }
                let ext = pos + header
                let name = try string(u32(ext+4))
                if kind == 0x103 {
                    guard stack.last == name else { throw invalid }
                    stack.removeLast(); if stack.isEmpty { closedRoot = true }
                } else {
                    guard !closedRoot, size >= header+20 else { throw invalid }
                    let attrStart = u16(ext+8), attrSize = u16(ext+10), count = u16(ext+12)
                    guard attrStart >= 20, attrSize >= 20, attrStart <= size-header,
                          count <= (size-header-attrStart)/attrSize else { throw invalid }
                    if stack.isEmpty { guard name == "manifest", package == nil else { throw invalid } }
                    let isRoot = stack.isEmpty
                    if stack.count == 1 && name == "uses-split" { split = true; depends = true }
                    if isRoot || (stack.count == 1 && name == "application") || visit != nil {
                        var seen = Set<String>()
                        var androidStrings: [String: String] = [:]
                        var androidIntegers: [String: UInt32] = [:]
                        var androidReferences: [String: UInt32] = [:]
                        var exported: (value: Bool, attributeOffset: Int)?
                        var required: Bool?
                        for i in 0..<count {
                            let a = ext + attrStart + i*attrSize
                            let nsIndex = u32(a), key = try string(u32(a+4)), raw = u32(a+8)
                            let ns = nsIndex == 0xffffffff ? "" : try string(nsIndex)
                            guard u16(a+12) == 8, seen.insert(ns + "\u{0}" + key).inserted else { throw invalid }
                            let type = bytes[a+15], value = u32(a+16)
                            let text: String?
                            if raw != 0xffffffff { text = try string(raw) }
                            else if type == 3 { text = try string(value) }
                            else if type == 0x10 || type == 0x11 { text = String(value) }
                            else if type == 0x12 { text = value == 0 ? "false" : "true" }
                            else { text = nil }
                            if visit != nil && ns == android && type == 3 {
                                let typed = try string(value)
                                guard raw == 0xffffffff || text == typed else { throw invalid }
                                androidStrings[key] = typed
                            }
                            if visit != nil && ns == android && (type == 0x10 || type == 0x11) {
                                androidIntegers[key] = UInt32(value)
                            }
                            if visit != nil && ns == android && (type == 1 || type == 7) && value != 0 {
                                androidReferences[key] = UInt32(value)
                            }
                            if visit != nil && ns == android && type == 0x12 {
                                if key == "exported" { exported = (value != 0, a) }
                                if key == "required" { required = value != 0 }
                            }
                            if isRoot && ns.isEmpty && key == "package" { package = text }
                            if isRoot && ns.isEmpty && key == "split" {
                                guard let text, !text.isEmpty else { throw invalid }
                                splitName = text; split = true
                            }
                            if isRoot && ns == android && key == "isFeatureSplit" { feature = text == "true" || text == "1" }
                            if isRoot && key == "configForSplit" && text?.isEmpty == false { depends = true }
                            if isRoot && ns == android && key == "versionCodeMajor" {
                                guard type == 0x10 || type == 0x11 else { throw invalid }
                                versionCodeMajor = UInt32(value)
                            }
                            if isRoot && ns == android && key == "versionName" { versionName = text }
                            if isRoot && ns == android && key == "versionCode" { versionCode = (type == 0x10 || type == 0x11) ? String(value) : text }
                            if stack.count == 1 && name == "application" && ns == android && key == "isSplitRequired" && (text == "true" || text == "1" || (type == 0x12 && value != 0)) { split = true }
                        }
                        if let visit {
                            try visit(ManifestNode(name: name, depth: stack.count, parentName: stack.last, offset: pos, size: size,
                                namespaceIndex: u32(ext), nameIndex: u32(ext+4), attributeCount: count,
                                androidStrings: androidStrings, androidIntegers: androidIntegers,
                                androidReferences: androidReferences, exported: exported, required: required))
                        }
                    }
                    guard stack.count < 256 else { throw invalid }
                    stack.append(name)
                }
            }
            pos = end
        }
        guard closedRoot, stack.isEmpty, let package, !package.isEmpty else { throw invalid }
        return ManifestDetails(identity: APKIdentity(package: package, versionName: versionName,
            versionCode: versionCode, isSplit: split), splitName: splitName,
            isFeatureSplit: feature, dependsOnSplit: depends, versionCodeMajor: versionCodeMajor)
    }
}
