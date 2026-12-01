import Foundation

/// Strict, deliberately small subset of raster containers. Reject unknown
/// chunks, metadata payloads, animation and trailing bytes. ImageIO validation
/// is required on macOS; other platforms fail closed for raster admission.
/// No claim of absence of encoded data within image pixels.
enum UniversalSDKRasterResource {
    static let maxDimension = 4096
    static let maxPixels = 16_777_216
    static let maxChunks = 4096
    private static let crcTable:[UInt32] = (0..<256).map { value in
        var c = UInt32(value)
        for _ in 0..<8 { c = (c & 1 == 0) ? c >> 1 : (c >> 1) ^ 0xedb88320 }
        return c
    }
    static func dimensions(_ w:Int,_ h:Int) -> Bool {
        (1...maxDimension).contains(w) && (1...maxDimension).contains(h) && w*h <= maxPixels
    }
    static func crc(_ bytes:Data,_ range:Range<Int>) -> UInt32 {
        var c:UInt32 = 0xffffffff
        for b in bytes[range] { c = crcTable[Int((c ^ UInt32(b)) & 255)] ^ (c >> 8) }
        return c ^ 0xffffffff
    }
    static func png(_ bytes:Data) -> Bool {
        guard bytes.count >= 45,bytes.count <= UniversalSDKResourcePruning.maxRaster,
              bytes.prefix(8).elementsEqual([137,80,78,71,13,10,26,10]) else { return false }
        func be(_ p:Int) -> UInt32 {
            UInt32(bytes[p])<<24 | UInt32(bytes[p+1])<<16 | UInt32(bytes[p+2])<<8 | UInt32(bytes[p+3])
        }
        var p = 8,chunks = 0,depth = 0,color = -1,palette = 0,idatBytes = 0
        var sawData = false,closedData = false
        var singleton = Set<String>()
        while p <= bytes.count-12 {
            chunks += 1
            guard chunks <= maxChunks else { return false }
            let n = Int(be(p))
            guard n <= bytes.count-p-12 else { return false }
            let at = p+8,end = at+n
            let kind = String(decoding:bytes[(p+4)..<at],as:UTF8.self)
            guard be(end) == crc(bytes,(p+4)..<end),
                  chunks != 1 || kind == "IHDR" else { return false }
            if sawData && kind != "IDAT" { closedData = true }
            if kind != "IDAT" && !singleton.insert(kind).inserted { return false }
            switch kind {
            case "IHDR":
                guard chunks == 1,n == 13,dimensions(Int(be(at)),Int(be(at+4))),
                      bytes[at+10] == 0,bytes[at+11] == 0,bytes[at+12] <= 1 else { return false }
                depth = Int(bytes[at+8]); color = Int(bytes[at+9])
                let allowed:[Int:[Int]] = [0:[1,2,4,8,16],2:[8,16],3:[1,2,4,8],4:[8,16],6:[8,16]]
                guard allowed[color]?.contains(depth) == true else { return false }
            case "PLTE":
                guard !sawData,color != 0,color != 4,n > 0,n <= 768,n%3 == 0 else { return false }
                palette = n/3
                if color == 3 && palette > (1<<depth) { return false }
            case "IDAT":
                guard !closedData,color != 3 || palette > 0 else { return false }
                sawData = true; idatBytes += n
            case "IEND":
                return n == 0 && sawData && idatBytes > 0 && end+4 == bytes.count
            case "tRNS":
                guard !sawData else { return false }
                switch color {
                case 0: guard n == 2 else { return false }
                case 2: guard n == 6 else { return false }
                case 3: guard n > 0,n <= palette else { return false }
                default: return false
                }
            case "gAMA": guard !sawData,n == 4,be(at) > 0 else { return false }
            case "sRGB": guard !sawData,n == 1,bytes[at] <= 3 else { return false }
            case "cHRM": guard !sawData,n == 32 else { return false }
            case "pHYs": guard !sawData,n == 9,bytes[at+8] <= 1 else { return false }
            // Android nine-patch and arbitrary ancillary metadata are
            // deliberately not admitted until their formats are validated.
            default: return false
            }
            p = end+4
        }
        return false
    }
    static func webp(_ bytes:Data) -> Bool {
        guard bytes.count >= 26,bytes.count <= UniversalSDKResourcePruning.maxRaster,
              bytes.prefix(4).elementsEqual("RIFF".utf8),
              bytes[8..<12].elementsEqual("WEBP".utf8) else { return false }
        func le(_ p:Int) -> UInt32 {
            UInt32(bytes[p]) | UInt32(bytes[p+1])<<8 | UInt32(bytes[p+2])<<16 | UInt32(bytes[p+3])<<24
        }
        guard Int(le(4)) == bytes.count-8 else { return false }
        let n = Int(le(16))
        guard n <= bytes.count-20,20+n+(n%2) == bytes.count,
              n%2 == 0 || bytes.last == 0 else { return false }
        if bytes[12..<16].elementsEqual("VP8L".utf8) {
            guard n > 5,bytes[20] == 0x2f else { return false }
            let header = le(21)
            guard header>>29 == 0 else { return false }
            return dimensions(Int(header&0x3fff)+1,Int((header>>14)&0x3fff)+1)
        }
        if bytes[12..<16].elementsEqual("VP8 ".utf8) {
            guard n > 10,bytes[20]&1 == 0,bytes[23..<26].elementsEqual([0x9d,1,0x2a]) else { return false }
            let w = Int(bytes[26]) | Int(bytes[27])<<8
            let h = Int(bytes[28]) | Int(bytes[29])<<8
            return w>>14 == 0 && h>>14 == 0 && dimensions(w,h)
        }
        // Extended RIFF (VP8X), animation, EXIF, ICC and XMP are excluded.
        return false
    }
    static func validate(_ data:Data,path:String) -> Bool {
        guard path.hasSuffix(".png") ? png(data) : (path.hasSuffix(".webp") && webp(data)) else { return false }
        #if os(macOS)
        return APKIconLookup.validRaster(data)
        #else
        return false
        #endif
    }
}
