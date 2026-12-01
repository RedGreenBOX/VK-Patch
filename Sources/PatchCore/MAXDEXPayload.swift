import Foundation

/// Standard DEX payloads. Only used by non-target diagnostics; the strict
/// target-body decoder continues to reject all three payload formats.
enum MAXDEXPayload {
    struct Table {
        let kind: UInt16
        let width: Int
        let keys: [Int]
        let relativeTargets: [Int]
        let dataWords: [UInt16]
    }

    static func signed32(_ low: UInt16, _ high: UInt16) -> Int {
        Int(Int32(bitPattern: UInt32(low) | (UInt32(high) << 16)))
    }

    static func read(_ words: [UInt16], at i: Int) -> Table? {
        guard i >= 0, i % 2 == 0, i <= words.count - 2 else { return nil }
        let kind = words[i], count = Int(words[i+1]), remaining = words.count - i
        func value(_ p: Int) -> Int { signed32(words[p], words[p+1]) }
        switch kind {
        case 0x0100:
            guard count > 0, remaining >= 4, count <= (remaining-4)/2 else { return nil }
            let first = value(i+2)
            guard first <= Int(Int32.max) - (count-1) else { return nil }
            return .init(kind:kind,width:4+2*count,keys:(0..<count).map { first+$0 },
                relativeTargets:(0..<count).map { value(i+4+2*$0) },dataWords:[])
        case 0x0200:
            guard count > 0, count <= (remaining-2)/4 else { return nil }
            let keys = (0..<count).map { value(i+2+2*$0) }
            guard zip(keys, keys.dropFirst()).allSatisfy({ $0.0 < $0.1 }) else { return nil }
            return .init(kind:kind,width:2+4*count,keys:keys,
                relativeTargets:(0..<count).map { value(i+2+2*count+2*$0) },dataWords:[])
        case 0x0300:
            guard [1,2,4,8].contains(count), remaining >= 4 else { return nil }
            let elements = Int(UInt32(words[i+2]) | (UInt32(words[i+3]) << 16))
            guard elements <= (remaining-4)*2/count else { return nil }
            let byteCount = count * elements
            let width = 4+(byteCount+1)/2
            guard width <= remaining else { return nil }
            var data = Array(words[i..<(i+width)])
            // Padding is not an array element; require the specified zero pad.
            if byteCount % 2 != 0, let last = data.last, last >> 8 != 0 { return nil }
            data[0] = 0x0300
            return .init(kind:kind,width:width,keys:[],relativeTargets:[],dataWords:data)
        default: return nil
        }
    }
}
