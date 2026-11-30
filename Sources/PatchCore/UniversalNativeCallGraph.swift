import Foundation

public struct UniversalNativeGraphAudit: Codable, Sendable {
    public struct Edge: Codable, Sendable {
        public let caller: UInt64
        public let instruction: UInt64
        public let target: UInt64
        public let importedName: String?
        public var resolution: String? = nil
        public var pointerSlot: UInt64? = nil
    }
    public struct Route: Codable, Sendable {
        public let root: UInt64
        public let functions: [UInt64]
        public let importedName: String
        public let category: PrivacyCategory
        public let instruction: UInt64
        public let stubVA: UInt64
        public var resolution: String? = nil
        public var pointerSlot: UInt64? = nil
    }
    public let scanned: Bool
    public let functionCount: Int
    public let overlappingFunctions: Int
    public let stubCount: Int
    public let directEdges: Int
    public let importEdges: Int
    public let unresolvedCalls: Int
    public let rootsIndexed: Int
    public let rootsExpected: Int
    public let routeCount: Int
    public let limited: Bool
    public let edges: [Edge]
    public let routes: [Route]
    public var indirectCalls: Int? = nil
    public var indirectInternal: Int? = nil
    public var indirectImports: Int? = nil
    public var indirectUnresolved: Int? = nil
    public var fixedTableCandidates: Int? = nil
    public var registrationShapeCandidates: Int? = nil
    public var bufferFlow: UniversalNativeBufferAudit? = nil
    public var lines: [String] {
        var result = ["  Граф ARM64: " + (scanned ? "проверен" : "не проверен") + "; функций \(functionCount), пересекающихся \(overlappingFunctions), PLT/GOT-кандидатов \(stubCount).",
                      "  BL: внутренних \(directEdges), к импортам \(importEdges), не разрешено \(unresolvedCalls); JNI-корней \(rootsIndexed)/\(rootsExpected), маршрутов \(routeCount)."]
        if let count = indirectCalls {
            result.append("  BLR: \(count), внутренние \(indirectInternal ?? 0), импорты \(indirectImports ?? 0), не разрешено \(indirectUnresolved ?? 0); фиксированные таблицы \(fixedTableCandidates ?? 0).")
            result.append("  JNI: кандидаты LDR из x0 → слот 215 → BLR: \(registrationShapeCandidates ?? 0).")
        }
        result.append(contentsOf:bufferFlow?.lines ?? [])
        if limited { result.append("  Граф ограничен бюджетом; покрытие неполное.") }
        result.append("  Маршрут по статическим BL/BLR и шаблонам PLT/GOT не подтверждает достижимость внутри функции, исполнение или передачу данных.")
        for route in routes.prefix(24) {
            let path = route.functions.map { "0x" + String($0,radix:16) }.joined(separator:" → ")
            result.append("  " + path + " → " + route.importedName + " (" + route.category.title + ")")
        }
        return result
    }
}

/// Bounded symbolic call graph. Only STT_FUNC ranges of nonzero size,
/// exact BL targets and canonical AArch64 GOT stubs are modeled.
/// This is not a disassembler or a native dataflow proof.
enum UniversalNativeCallGraph {
    static let maxFunctions = 50_000
    static let maxSymbols = 500_000
    static let maxEdges = 100_000
    static let maxRoots = 1024
    static let maxVisits = 100_000
    static let maxDepth = 8
    static let maxExamples = 256

    struct Function: Hashable {
        let start: UInt64
        let size: UInt64
        let offset: Int
        var end: UInt64 { start+size }
    }
    struct Slot: Equatable {
        let name: String
        let category: PrivacyCategory
    }

    private static func empty(roots: Int, limited: Bool = false) -> UniversalNativeGraphAudit {
        .init(scanned:false,functionCount:0,overlappingFunctions:0,stubCount:0,directEdges:0,importEdges:0,
              unresolvedCalls:0,rootsIndexed:0,rootsExpected:roots,routeCount:0,limited:limited,edges:[],routes:[])
    }

    static func nonoverlapping(_ input: Set<Function>) -> (functions:[Function],excluded:Int) {
        let sorted = input.sorted { a,b in a.start == b.start ? a.size < b.size : a.start < b.start }
        var result: [Function] = [], excluded = 0, i = 0
        while i < sorted.count {
            var j = i+1, end = sorted[i].end
            while j < sorted.count, sorted[j].start < end {
                end = max(end,sorted[j].end); j += 1
            }
            if j == i+1 { result.append(sorted[i]) }
            else { excluded += j-i }
            i = j
        }
        return (result,excluded)
    }

    private static func branchTarget(_ word: UInt32, pc: UInt64) -> UInt64? {
        guard word & 0xfc000000 == 0x94000000, pc <= UInt64(Int64.max) else { return nil }
        var immediate = Int64(word & 0x03ffffff)
        if immediate & 0x02000000 != 0 { immediate -= 0x04000000 }
        let (target,overflow) = Int64(pc).addingReportingOverflow(immediate*4)
        return !overflow && target >= 0 ? UInt64(target) : nil
    }
    /// Canonical four-instruction AArch64 veneer:
    /// ADRP x16; LDR x17,[x16,#imm]; ADD x16,x16,#imm; BR x17.
    /// Both immediates must resolve to the same aligned GOT slot.
    static func stubSlot(_ a: UInt32,_ b: UInt32,_ c: UInt32,_ d: UInt32,pc: UInt64) -> UInt64? {
        guard pc <= UInt64(Int64.max), a & 0x9f00001f == 0x90000010,
              b & 0xffc003ff == 0xf9400211,
              c & 0xffc003ff == 0x91000210, d == 0xd61f0220 else { return nil }
        let load = UInt64((b>>10)&0xfff)*8, add = UInt64((c>>10)&0xfff)
        guard load == add else { return nil }
        var imm = Int64(((a>>29)&3) | (((a>>5)&0x7ffff)<<2))
        if imm & 0x100000 != 0 { imm -= 0x200000 }
        let (page,overflow) = Int64(pc & ~UInt64(4095)).addingReportingOverflow(imm<<12)
        guard !overflow, page >= 0, UInt64(page) <= UInt64(Int64.max)-load else { return nil }
        return UInt64(page)+load
    }

    static func inspect(_ data: Data, loads: [GISNativeScanner.Segment],
                        imports: [UniversalNativeAudit.Import], roots: Set<UInt64>, scan: Bool,
                        relative: UniversalNativeJNI.RelativeIndex = .init()) -> UniversalNativeGraphAudit {
        guard scan, data.count >= 64, data.count <= UniversalNativeELF.maxXrefBytes,
              let sections = GISNativeScanner.sectionRanges(data,loads:loads) else { return empty(roots:roots.count) }
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func u16(_ i: Int) -> UInt16 { UInt16(littleEndian:bytes.loadUnaligned(fromByteOffset:i,as:UInt16.self)) }
            func u32(_ i: Int) -> UInt32 { UInt32(littleEndian:bytes.loadUnaligned(fromByteOffset:i,as:UInt32.self)) }
            func u64(_ i: Int) -> UInt64 { UInt64(littleEndian:bytes.loadUnaligned(fromByteOffset:i,as:UInt64.self)) }
            let start = u64(40), count = Int(u16(60))
            guard count > 0, count <= 4096, u16(58) == 64, start <= UInt64(data.count),
                  UInt64(count*64) <= UInt64(data.count)-start else { return empty(roots:roots.count) }
            var candidates = Set<Function>(), symbolBudget = maxSymbols, limited = false
            // Use both .dynsym and .symtab, including local STT_FUNC entries.
            // File bounds are checked before reading any symbol.
            for index in 0..<count {
                let p = Int(start)+index*64, kind = u32(p+4)
                guard kind == 2 || kind == 11 else { continue }
                let offset = u64(p+24), size = u64(p+32), link = Int(u32(p+40))
                guard u64(p+56) == 24, size%24 == 0, offset <= UInt64(data.count),
                      size <= UInt64(data.count)-offset, link < count,
                      u32(Int(start)+link*64+4) == 3 else { limited = true; continue }
                guard size/24 <= UInt64(symbolBudget) else { return empty(roots:roots.count,limited:true) }
                symbolBudget -= Int(size/24)
                for i in 0..<Int(size/24) {
                    let at = Int(offset)+i*24
                    guard bytes[at+4]&15 == 2 else { continue }
                    let sh = Int(u16(at+6)), va = u64(at+8), length = u64(at+16)
                    guard sh > 0, sh < count, length > 0, length%4 == 0, va%4 == 0,
                          va <= UInt64(Int64.max), length <= UInt64(Int64.max)-va else { continue }
                    let section = Int(start)+sh*64
                    guard u32(section+4) == 1, u64(section+8)&6 == 6 else { continue }
                    let base = u64(section+16), pos = u64(section+24), extent = u64(section+32)
                    guard va >= base, va-base <= extent, length <= extent-(va-base),
                          pos <= UInt64(data.count), extent <= UInt64(data.count)-pos else { continue }
                    let file = pos+(va-base)
                    // Match exact allocated executable section mapping.
                    guard sections.code.contains(where: {
                        $0.va == base && UInt64($0.offset) == pos && UInt64($0.length) == extent
                    }) else { continue }
                    candidates.insert(.init(start:va,size:length,offset:Int(file)))
                    if candidates.count > maxFunctions { return empty(roots:roots.count,limited:true) }
                }
            }
            let accepted = nonoverlapping(candidates), functions = accepted.functions
            let starts = Set(functions.map(\.start))
            var slots: [UInt64:Slot] = [:], ambiguous = Set<UInt64>()
            for item in imports where item.name != "SL_IID_RECORD" {
                // Stored relocation examples may be truncated.
                if item.relocationCount > item.relocationSlots.count { limited = true }
                for address in item.relocationSlots {
                    if ambiguous.contains(address) { continue }
                    let value = Slot(name:item.name,category:item.category)
                    if let prior = slots[address], prior != value {
                        slots.removeValue(forKey:address); ambiguous.insert(address)
                    } else { slots[address] = value }
                }
            }
            var stubs: [UInt64:Slot] = [:]
            if !slots.isEmpty {
                for section in sections.code {
                    let alignment = Int((4-section.va%4)%4), end = section.offset+section.length
                    guard section.length >= alignment+16 else { continue }
                    for at in stride(from:section.offset+alignment,through:end-16,by:4) {
                        let a = u32(at)
                        guard a&0x9f00001f == 0x90000010 else { continue }
                        let pc = section.va+UInt64(at-section.offset)
                        if let slot = stubSlot(a,u32(at+4),u32(at+8),u32(at+12),pc:pc), let item = slots[slot] {
                            stubs[pc] = item
                            if stubs.count > maxFunctions { return empty(roots:roots.count,limited:true) }
                        }
                    }
                }
            }
            // Use only relocated slots located in non-executable allocated
            // data sections. Reject overlapping section addresses.
            let dataSections = sections.strings.sorted { $0.va < $1.va }
            let disjoint = zip(dataSections,dataSections.dropFirst()).allSatisfy {
                $0.0.va+UInt64($0.0.length) <= $0.1.va
            }
            func validDataSlot(_ address: UInt64) -> Bool {
                guard disjoint, address%8 == 0 else { return false }
                var low = 0, high = dataSections.count
                while low < high {
                    let mid = low+(high-low)/2
                    if dataSections[mid].va <= address { low = mid+1 } else { high = mid }
                }
                guard low > 0 else { return false }
                let s = dataSections[low-1], delta = address-s.va
                return delta <= UInt64(s.length) && UInt64(s.length)-delta >= 8
            }
            if relative.limited { limited = true }
            var adjacency: [UInt64:[UniversalNativeGraphAudit.Edge]] = [:], examples: [UniversalNativeGraphAudit.Edge] = []
            var indirect = 0, indirectInternal = 0, indirectImports = 0, indirectUnresolved = 0
            var fixedTables = 0, registrationShapes = 0
            var direct = 0, imported = 0, unresolved = 0
            var bufferAudit = UniversalNativeBufferAudit()
            for function in functions {
                for delta in stride(from:0,to:Int(function.size),by:4) {
                    let pc = function.start+UInt64(delta)
                    let word = u32(function.offset+delta)
                    let edge: UniversalNativeGraphAudit.Edge
                    if let target = branchTarget(word,pc:pc) {
                        if let slot = stubs[target] {
                            imported += 1
                            edge = .init(caller:function.start,instruction:pc,target:target,importedName:slot.name)
                        } else if starts.contains(target) {
                            direct += 1
                            edge = .init(caller:function.start,instruction:pc,target:target,importedName:nil)
                        } else { unresolved += 1; continue }
                    } else if UniversalNativeIndirect.isBLR(word) {
                        indirect += 1
                        let previous = (max(0,delta-12)..<delta).filter { $0%4 == 0 }.map { u32(function.offset+$0) }
                        if UniversalNativeIndirect.registrationShape(previous,call:word) { registrationShapes += 1 }
                        guard let candidate = UniversalNativeIndirect.pointer(previous,call:word,pc:pc),
                              validDataSlot(candidate.slot), !ambiguous.contains(candidate.slot) else {
                            indirectUnresolved += 1; continue
                        }
                        if let slot = slots[candidate.slot], relative.slots[candidate.slot] == nil {
                            indirectImports += 1
                            edge = .init(caller:function.start,instruction:pc,target:candidate.slot,importedName:slot.name,
                                         resolution:"relocated import pointer",pointerSlot:candidate.slot)
                        } else if !relative.limited, let target = relative.slots[candidate.slot],
                                  slots[candidate.slot] == nil, starts.contains(target) {
                            indirectInternal += 1
                            edge = .init(caller:function.start,instruction:pc,target:target,importedName:nil,
                                         resolution:"RELATIVE function pointer",pointerSlot:candidate.slot)
                        } else { indirectUnresolved += 1; continue }
                        if candidate.fixedTable { fixedTables += 1 }
                    } else { continue }
                    if direct+imported+indirectInternal+indirectImports > maxEdges { return empty(roots:roots.count,limited:true) }
                    adjacency[function.start,default:[]].append(edge)
                    if examples.count < maxExamples { examples.append(edge) }
                }
            }
            // Scan only local, adjacent buffer reuse across known imported
            // calls. No interprocedural register/memory effects are inferred.
            for function in functions {
                let calls = adjacency[function.start] ?? []
                guard calls.contains(where:{ $0.importedName.map { UniversalNativeBufferFlow.sources[$0] != nil } ?? false }) else { continue }
                UniversalNativeBufferFlow.inspect(function:function,calls:calls,word:u32,audit:&bufferAudit)
            }
            // BFS from known JNI entries only; each root has a bounded search,
            // cycles are visited once. No intra-function reachability assumed.
            let eligible = roots.filter { starts.contains($0) }.sorted()
            var visits = 0, routeCount = 0, routes: [UniversalNativeGraphAudit.Route] = []
            if eligible.count > maxRoots { limited = true }
            var rootsIndexed = 0
            for root in eligible.prefix(maxRoots) {
                if visits >= maxVisits { limited = true; break }
                rootsIndexed += 1
                var queue: [(UInt64,[UInt64])] = [(root,[root])]
                var seen: Set<UInt64> = [root], cursor = 0
                var found = Set<String>()
                while cursor < queue.count {
                    if visits >= maxVisits { limited = true; break }
                    let (current,path) = queue[cursor]; cursor += 1; visits += 1
                    for edge in adjacency[current] ?? [] {
                        if visits >= maxVisits { limited = true; break }
                        visits += 1
                        if let name = edge.importedName,
                           let slot = edge.pointerSlot.flatMap({ slots[$0] }) ?? stubs[edge.target] {
                            if found.insert(name).inserted {
                                routeCount += 1
                                if routes.count < maxExamples {
                                    routes.append(.init(root:root,functions:path,importedName:name,category:slot.category,
                                                        instruction:edge.instruction,stubVA:edge.target,
                                                        resolution:edge.resolution,pointerSlot:edge.pointerSlot))
                                }
                            }
                        } else if path.count < maxDepth {
                            if seen.insert(edge.target).inserted {
                                queue.append((edge.target,path+[edge.target]))
                            }
                        } else if !seen.contains(edge.target) { limited = true }
                    }
                }
            }
            if routes.count < routeCount || examples.count < direct+imported+indirectInternal+indirectImports { limited = true }
            return .init(scanned:true,functionCount:functions.count,overlappingFunctions:accepted.excluded,
                         stubCount:stubs.count,directEdges:direct,importEdges:imported,unresolvedCalls:unresolved,
                         rootsIndexed:rootsIndexed,rootsExpected:roots.count,routeCount:routeCount,
                         limited:limited,edges:examples,routes:routes,
                         indirectCalls:indirect,indirectInternal:indirectInternal,indirectImports:indirectImports,
                         indirectUnresolved:indirectUnresolved,fixedTableCandidates:fixedTables,
                         registrationShapeCandidates:registrationShapes,bufferFlow:bufferAudit)
        }
    }
}
