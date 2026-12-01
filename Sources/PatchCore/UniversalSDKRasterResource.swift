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
        var width = 0,height = 0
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
                width = Int(be(at)); height = Int(be(at+4))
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
            case "npTc":
                guard !sawData,ninePatch(Data(bytes[at..<end]),width:width,height:height) else { return false }
            // Optional Android outline/layout metadata and arbitrary
            // ancillary chunks remain excluded.
            default: return false
            }
            p = end+4
        }
        return false
    }
    // AOSP Res_png_9patch: 32-byte serialized header, LE offsets on
    // supported Android builders, BE padding/divisions/colors. Restrict
    // to nonnegative padding and strictly ordered stretch boundaries.
    static func ninePatch(_ bytes:Data,width:Int,height:Int) -> Bool {
        guard dimensions(width,height),bytes.count >= 32,bytes[0] == 0 else { return false }
        let x = Int(bytes[1]),y = Int(bytes[2]),colors = Int(bytes[3])
        guard x > 0,y > 0,x%2 == 0,y%2 == 0,colors > 0,
              bytes.count == 32+4*(x+y+colors) else { return false }
        func be(_ p:Int) -> Int {
            Int(bytes[p])<<24 | Int(bytes[p+1])<<16 | Int(bytes[p+2])<<8 | Int(bytes[p+3])
        }
        func le(_ p:Int) -> Int {
            Int(bytes[p]) | Int(bytes[p+1])<<8 | Int(bytes[p+2])<<16 | Int(bytes[p+3])<<24
        }
        guard le(4) == 32,le(8) == 32+4*x,le(28) == 32+4*(x+y),
              be(12)+be(16) <= width,be(20)+be(24) <= height else { return false }
        func spans(_ offset:Int,_ count:Int,_ bound:Int) -> Int? {
            var previous = -1
            for i in 0..<count {
                let v = be(offset+4*i)
                guard v > previous,v <= bound else { return nil }
                previous = v
            }
            return count+1-(be(offset) == 0 ? 1:0)-(previous == bound ? 1:0)
        }
        guard let columns = spans(32,x,width),let rows = spans(32+4*x,y,height) else { return false }
        return columns*rows == colors
    }
    static func webp(_ bytes:Data) -> Bool {
        guard bytes.count >= 26,bytes.count <= UniversalSDKResourcePruning.maxRaster,
              bytes.prefix(4).elementsEqual("RIFF".utf8),
              bytes[8..<12].elementsEqual("WEBP".utf8) else { return false }
        func le(_ p:Int) -> Int {
            Int(bytes[p]) | Int(bytes[p+1])<<8 | Int(bytes[p+2])<<16 | Int(bytes[p+3])<<24
        }
        func le24(_ p:Int) -> Int {
            Int(bytes[p]) | Int(bytes[p+1])<<8 | Int(bytes[p+2])<<16
        }
        guard le(4) == bytes.count-8 else { return false }
        var p = 12,count = 0,canvas:(Int,Int)?,alphaFlag = false,sawAlpha = false,sawImage = false
        while p <= bytes.count-8 {
            count += 1
            guard count <= 3,!sawImage else { return false }
            let kind = String(decoding:bytes[p..<p+4],as:UTF8.self),n = le(p+4),at = p+8
            guard n <= bytes.count-at,n+n%2 <= bytes.count-at else { return false }
            let end = at+n
            guard n%2 == 0 || bytes[end] == 0 else { return false }
            switch kind {
            case "VP8X":
                guard count == 1,n == 10,bytes[at]&0xef == 0,
                      bytes[(at+1)..<(at+4)].allSatisfy({$0 == 0}) else { return false }
                let w = le24(at+4)+1,h = le24(at+7)+1
                guard dimensions(w,h) else { return false }
                canvas = (w,h); alphaFlag = bytes[at]&0x10 != 0
            case "ALPH":
                guard count == 2,let canvas,alphaFlag,!sawAlpha,n > 1 else { return false }
                let header = bytes[at],compression = header&3,preprocessing = (header>>4)&3
                guard header&0xc0 == 0,compression <= 1,preprocessing <= 1 else { return false }
                if compression == 0 && n != 1+canvas.0*canvas.1 { return false }
                sawAlpha = true
            case "VP8L","VP8 ":
                let w:Int,h:Int
                if kind == "VP8L" {
                    guard n > 5,bytes[at] == 0x2f,!sawAlpha else { return false }
                    let header = le(at+1)
                    guard header>>29 == 0 else { return false }
                    w = (header&0x3fff)+1; h = ((header>>14)&0x3fff)+1
                    if canvas != nil && alphaFlag != (header & (1<<28) != 0) { return false }
                } else {
                    guard n > 10,bytes[at]&1 == 0,bytes[(at+3)..<(at+6)].elementsEqual([0x9d,1,0x2a]) else { return false }
                    w = Int(bytes[at+6]) | Int(bytes[at+7])<<8
                    h = Int(bytes[at+8]) | Int(bytes[at+9])<<8
                    guard w>>14 == 0,h>>14 == 0,alphaFlag == sawAlpha else { return false }
                }
                guard dimensions(w,h) else { return false }
                if let canvas {
                    guard canvas.0 == w,canvas.1 == h else { return false }
                } else if count != 1 { return false }
                sawImage = true
            default: return false
            }
            p = end+n%2
        }
        return sawImage && p == bytes.count
    }

    /// Baseline, single interleaved scan JPEG. No EXIF/ICC/COM, thumbnails,
    /// progressive scans, concatenated images or data after EOI.
    static func jpeg(_ bytes:Data) -> Bool {
        guard bytes.count >= 16,bytes.count <= UniversalSDKResourcePruning.maxRaster,
              bytes.prefix(2).elementsEqual([0xff,0xd8]) else { return false }
        func be(_ p:Int) -> Int { Int(bytes[p])<<8 | Int(bytes[p+1]) }
        var p = 2,segments = 0,components = Set<UInt8>(),quant = Set<Int>(),huffman = Set<Int>()
        var frameQuant = Set<Int>(),jfif = false,restart:Int? = nil
        while p <= bytes.count-4 {
            segments += 1
            guard segments <= maxChunks,bytes[p] == 0xff else { return false }
            let marker = bytes[p+1],n = be(p+2),at = p+4
            guard n >= 2,n-2 <= bytes.count-at else { return false }
            let end = at+n-2
            switch marker {
            case 0xe0:
                guard !jfif,segments == 1,n == 16,
                      bytes[at..<at+5].elementsEqual([74,70,73,70,0]),
                      bytes[at+5] == 1,bytes[at+7] <= 2,
                      be(at+8)>0,be(at+10)>0,bytes[at+12] == 0,bytes[at+13] == 0 else { return false }
                jfif = true
            case 0xc0:
                guard components.isEmpty,n >= 8,bytes[at] == 8,
                      dimensions(be(at+3),be(at+1)) else { return false }
                let c = Int(bytes[at+5])
                guard [1,3].contains(c),n == 8+3*c else { return false }
                for i in 0..<c {
                    let k = at+6+i*3,sampling = bytes[k+1],q = Int(bytes[k+2])
                    guard components.insert(bytes[k]).inserted,
                          (1...4).contains(sampling>>4),(1...4).contains(sampling&15),q <= 3 else { return false }
                    frameQuant.insert(q)
                }
            case 0xdb:
                guard end > at,(end-at)%65 == 0 else { return false }
                for k in stride(from:at,to:end,by:65) {
                    let q = Int(bytes[k])
                    guard q <= 3,quant.insert(q).inserted,bytes[(k+1)..<(k+65)].allSatisfy({$0 != 0}) else { return false }
                }
            case 0xc4:
                var k = at
                guard k < end else { return false }
                while k < end {
                    guard k <= end-17 else { return false }
                    let table = Int(bytes[k])
                    guard table&0xee == 0,huffman.insert(table).inserted else { return false }
                    var symbols = 0,slots = 1
                    for v in bytes[(k+1)..<(k+17)] {
                        slots = slots*2-Int(v); symbols += Int(v)
                        guard slots >= 0 else { return false }
                    }
                    guard symbols > 0,symbols <= 256,symbols <= end-k-17 else { return false }
                    k += 17+symbols
                }
            case 0xdd:
                guard restart == nil,n == 4 else { return false }
                restart = be(at)
            case 0xda:
                guard !components.isEmpty,n >= 6,frameQuant.isSubset(of:quant) else { return false }
                let c = Int(bytes[at])
                guard c == components.count,n == 6+2*c,
                      bytes[end-3] == 0,bytes[end-2] == 63,bytes[end-1] == 0 else { return false }
                var scanned = Set<UInt8>()
                for i in 0..<c {
                    let k = at+1+2*i,selector = Int(bytes[k+1])
                    guard components.contains(bytes[k]),scanned.insert(bytes[k]).inserted,
                          huffman.contains(selector>>4),huffman.contains(0x10|(selector&15)) else { return false }
                }
                var k = end,entropy = 0,nextRestart = 0
                while k < bytes.count {
                    if bytes[k] != 0xff { entropy += 1;k += 1;continue }
                    k += 1
                    guard k < bytes.count else { return false }
                    let m = bytes[k]
                    if m == 0 { entropy += 1;k += 1;continue }
                    if m == 0xd9 { return entropy > 0 && k+1 == bytes.count }
                    if (0xd0...0xd7).contains(m), (restart ?? 0)>0,Int(m)-0xd0 == nextRestart {
                        nextRestart = (nextRestart+1)%8;k += 1;continue
                    }
                    return false
                }
                return false
            default: return false
            }
            p = end
        }
        return false
    }
    static func validate(_ data:Data,path:String) -> Bool {
        let valid:Bool
        if path.hasSuffix(".png") { valid = png(data) }
        else if path.hasSuffix(".webp") { valid = webp(data) }
        else if path.hasSuffix(".jpg") || path.hasSuffix(".jpeg") { valid = jpeg(data) }
        else { valid = false }
        guard valid else { return false }
        #if os(macOS)
        return APKIconLookup.validRaster(data)
        #else
        return false
        #endif
    }
}
