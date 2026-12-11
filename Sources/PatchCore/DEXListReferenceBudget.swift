import Foundation

/// Reuse an existing empty-list constructor in nearly saturated DEX pools.
enum DEXListReferenceBudget {
    struct Evidence: Equatable {
        let methodCount: Int
        let hasEmptyList: Bool
        let hasArrayListInit: Bool
        var preferExistingArrayList: Bool {
            methodCount >= 65_500 && !hasEmptyList && hasArrayListInit
        }
    }

    static func inspect(_ data: Data) -> Evidence? {
        data.withUnsafeBytes { bytes -> Evidence? in
            guard bytes.count >= 112,
                  Array(bytes.prefix(4)) == [100, 101, 120, 10],
                  bytes[7] == 0 else { return nil }
            func word(_ o: Int) -> Int {
                Int(bytes[o]) | Int(bytes[o+1]) << 8 | Int(bytes[o+2]) << 16 | Int(bytes[o+3]) << 24
            }
            func half(_ o: Int) -> Int { Int(bytes[o]) | Int(bytes[o+1]) << 8 }
            guard word(32) == bytes.count, word(36) == 112, word(40) == 0x12345678 else { return nil }
            func table(_ header: Int, _ stride: Int) -> (count: Int, offset: Int)? {
                let count = word(header), offset = word(header+4)
                guard offset <= bytes.count, count <= (bytes.count-offset)/stride,
                      count == 0 || offset >= 112 else { return nil }
                return (count, offset)
            }
            guard let strings = table(56,4), let types = table(64,4),
                  let protos = table(72,12), let methods = table(88,8),
                  types.count <= 65_536, protos.count <= 65_536, methods.count <= 65_536 else { return nil }

            // Only literal ASCII descriptors/names are queried; require the
            // MUTF-8 length and terminator to match, with bounded reads.
            func equals(_ index: Int, _ value: [UInt8]) -> Bool {
                guard index < strings.count else { return false }
                let offset = word(strings.offset + index*4)
                guard offset < bytes.count, value.count < 128,
                      Int(bytes[offset]) == value.count,
                      bytes.count-offset >= value.count+2,
                      bytes[offset+value.count+1] == 0 else { return false }
                return bytes[(offset+1)..<(offset+1+value.count)].elementsEqual(value)
            }
            let descriptors = ["Ljava/util/Collections;", "Ljava/util/ArrayList;", "Ljava/util/List;", "V"]
            let literals = descriptors.map { Array($0.utf8) }
            var found: [Int: Int] = [:]
            for i in 0..<types.count {
                let stringIndex = word(types.offset + i*4)
                guard stringIndex < strings.count else { return nil }
                for j in literals.indices where equals(stringIndex,literals[j]) {
                    guard found[j] == nil else { return nil }
                    found[j] = i
                }
            }
            var empty = false, array = false
            let emptyName = Array("emptyList".utf8), initName = Array("<init>".utf8)
            for i in 0..<methods.count {
                let offset = methods.offset+i*8
                let cls = half(offset), proto = half(offset+2), name = word(offset+4)
                guard cls < types.count, proto < protos.count, name < strings.count else { return nil }
                guard cls == found[0] || cls == found[1] else { continue }
                let p = protos.offset+proto*12
                let returns = word(p+4), params = word(p+8)
                guard returns < types.count else { return nil }
                guard params == 0 else { continue }
                if cls == found[0], returns == found[2], equals(name,emptyName) { empty = true }
                if cls == found[1], returns == found[3], equals(name,initName) { array = true }
            }
            return Evidence(methodCount: methods.count, hasEmptyList: empty, hasArrayListInit: array)
        }
    }

    static func directories(apk: URL, inventory: APKArchive,
                            cancellation: () throws -> Void = {}) throws -> Set<String> {
        var result = Set<String>()
        let names = inventory.dex.sorted()
        let source = APKEntryStream.Reader(apk, names: names)
        for name in names {
            try cancellation()
            guard let entry = inventory.entries[name],
                  entry.size <= UInt64(GISMusicDEX.maxDexBytes),
                  let directory = SelectiveDEXRebuild.directory(for: name) else { continue }
            let data = try APKInspector.readDEX(source, name: name, maxBytes: GISMusicDEX.maxDexBytes, expectedSize: entry.size)
            if inspect(data)?.preferExistingArrayList == true { result.insert(directory) }
        }
        return result
    }
}
