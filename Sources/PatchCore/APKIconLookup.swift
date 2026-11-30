import Foundation
#if os(macOS)
import CoreGraphics
import ImageIO
#endif

/// Resolves only manifest-selected resources, never arbitrary images from APK.
enum APKIconLookup {
    enum Value: Equatable {
        case file(String), reference(UInt32), color(UInt32)
    }
    struct Variant: Equatable {
        let density: Int
        let value: Value
    }
    struct Source {
        let url: URL
        let archive: APKArchive
    }
    private struct Located {
        let variant: Variant
        let source: Int
    }
    static func manifestIDs(_ data: Data) throws -> [UInt32] {
        var application: [UInt32] = [], activity: [UInt32] = []
        _ = try APKInspector.parse(data) { node in
            if node.name == "application" && node.depth == 1 {
                application += ["icon","roundIcon"].compactMap { node.androidReferences[$0] }
            } else if node.depth == 2 && ["activity","activity-alias"].contains(node.name) {
                activity += ["icon","roundIcon"].compactMap { node.androidReferences[$0] }
            }
        }
        var seen = Set<UInt32>()
        return Array((application + activity).filter { seen.insert($0).inserted }.prefix(16))
    }

    // Do not stop fallback discovery on corrupt or unsupported image bytes.
    static func validRaster(_ data: Data) -> Bool {
        guard !data.isEmpty, data.count <= 4*1024*1024 else { return false }
        #if os(macOS)
        guard let source = CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
              (1...8192).contains(width.intValue), (1...8192).contains(height.intValue) else { return false }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceThumbnailMaxPixelSize:256,
                                       kCGImageSourceShouldCacheImmediately:true]
        return CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) != nil
        #else
        return true
        #endif
    }

    static func icons(sources: [Source]) -> [Data] {
        guard let base = sources.first, sources.count <= 65,
              let manifest = try? APKInspector.readManifest(base.url),
              let ids = try? manifestIDs(manifest), !ids.isEmpty else { return [] }
        var table: [UInt32: [Located]] = [:]
        var tableBytes: UInt64 = 0
        for (index,source) in sources.enumerated() {
            guard let size = source.archive.entries["resources.arsc"]?.size,
                  size <= 32*1024*1024, size <= 128*1024*1024-tableBytes else { continue }
            tableBytes += size
            guard let bytes = try? APKInspector.readEntry(source.url, name: "resources.arsc", maxBytes: Int(size)),
                  let values = try? GISResourceTable.iconValues(bytes) else { continue }
            for (id,variants) in values {
                table[id,default: []] += variants.map { Located(variant: $0, source: index) }
            }
        }
        var reads = 0
        var cached: [String:Data] = [:]
        var cacheBytes = 0
        func read(_ path: String, from preferred: Int) -> Data? {
            guard path.hasPrefix("res/"),
                  path.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[]")) == nil else { return nil }
            let order = [preferred] + sources.indices.filter { $0 != preferred }
            for index in order {
                let source = sources[index]
                let key = String(index) + ":" + path
                if let data = cached[key] { return data }
                guard reads < 128 else { return nil }
                guard let size = source.archive.entries[path]?.size, (1...UInt64(4*1024*1024)).contains(size) else { continue }
                reads += 1
                if let data = try? APKInspector.readEntry(source.url, name: path, maxBytes: Int(size)),
                   UInt64(data.count) == size {
                    if cacheBytes <= 16*1024*1024-data.count { cached[key] = data; cacheBytes += data.count }
                    return data
                }
                if reads >= 128 { break }
            }
            return nil
        }
        var work = 0
        func resolve(_ id: UInt32, seen: Set<UInt32>) -> [Data] {
            guard seen.count < 12, !seen.contains(id), work < 512 else { return [] }
            var next = seen; next.insert(id)
            var result: [Data] = []
            let ordered = (table[id] ?? []).sorted { a,b in
                a.variant.density == b.variant.density ? a.source < b.source : a.variant.density > b.variant.density
            }
            for location in ordered.prefix(32) {
                let images = render(location.variant.value, source: location.source, seen: next)
                for image in images where !result.contains(image) {
                    result.append(image)
                    if result.count >= 8 { return result }
                }
            }
            return result
        }
        func paint(_ v: Value, source: Int, visited: Set<UInt32>) -> APKComplexColor.Paint? {
            guard work < 512 else { return nil }; work += 1
            switch v {
            case .color(let rgba): return .solid(rgba)
            case .reference(let id):
                guard visited.count < 12, !visited.contains(id) else { return nil }
                var next = visited; next.insert(id)
                for variant in (table[id] ?? []).prefix(16) {
                    if let found = paint(variant.variant.value,source:variant.source,visited:next) { return found }
                }
                return nil
            case .file(let path):
                guard URL(fileURLWithPath:path).pathExtension.lowercased() == "xml",
                      let bytes = read(path,from:source),
                      let nodes = try? GISResourceTable.drawableNodes(bytes) else { return nil }
                return APKComplexColor.parse(nodes,resolve:{ id in
                    paint(.reference(id),source:source,visited:visited)
                })
            }
        }
        func render(_ value: Value, source: Int, seen: Set<UInt32>) -> [Data] {
            guard work < 512 else { return [] }; work += 1
            switch value {
            case .reference(let id): return resolve(id, seen: seen)
            case .color: return []
            case .file(let path):
                guard let bytes = read(path, from: source) else { return [] }
                let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
                if ["png","webp","jpg","jpeg"].contains(ext) { return validRaster(bytes) ? [bytes] : [] }
                guard ext == "xml" else { return [] }
                #if os(macOS)
                if let nodes = try? GISResourceTable.drawableNodes(bytes), nodes.first?.name == "vector" {
                    if let rendered = APKVectorDrawable.render(nodes,resolvePaint:{ id in
                        paint(.reference(id),source:source,visited:seen)
                    }) { return [rendered] }
                    return []
                }
                #endif
                guard let layers = try? GISResourceTable.iconXML(bytes) else { return [] }
                if let bitmap = layers["bitmap"] { return render(bitmap, source: source, seen: seen) }
                guard let foreground = layers["foreground"], let background = layers["background"] else { return [] }
                let fg = render(foreground, source: source, seen: seen)
                guard !fg.isEmpty else { return [] }
                let bg = render(background, source: source, seen: seen)
                #if os(macOS)
                if let front = fg.first, let rendered = composite(front: front, back: bg.first, color: paint(background,source:source,visited:seen)?.solid) {
                    return [rendered]
                }
                #endif
                // A missing background or vector layer is not a complete icon.
                return []
            }
        }
        var result: [Data] = []
        for id in ids {
            for data in resolve(id, seen: []) where !result.contains(data) {
                result.append(data)
                if result.count == 8 { return result }
            }
        }
        return result
    }

    #if os(macOS)
    private static func composite(front: Data, back: Data?, color: UInt32?) -> Data? {
        func image(_ data: Data) -> CGImage? {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceThumbnailMaxPixelSize: 512]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        guard let fg = image(front),
              let context = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8,
                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let bounds = CGRect(x: 0,y: 0,width: 256,height: 256)
        context.interpolationQuality = .high
        // Adaptive icons use 108dp layers with a centered 72dp viewport.
        let layer = CGRect(x: -64,y: -64,width: 384,height: 384)
        if let back, let bg = image(back) { context.draw(bg, in: layer) }
        else if let c = color {
            context.setFillColor(red: CGFloat((c>>16)&255)/255, green: CGFloat((c>>8)&255)/255,
                                 blue: CGFloat(c&255)/255, alpha: CGFloat((c>>24)&255)/255)
            context.fill(bounds)
        } else { return nil }
        context.draw(fg, in: layer)
        guard let rendered = context.makeImage() else { return nil }
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(buffer as CFMutableData, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, rendered, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return buffer as Data
    }
    #endif
}
