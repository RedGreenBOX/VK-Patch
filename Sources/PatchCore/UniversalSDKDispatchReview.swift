import Foundation

/// Conservative class hierarchy analysis over decoded symbolic DEX invokes.
/// The result is not runtime dispatch and never authorizes removal.
public struct UniversalSDKDispatchAudit: Codable, Sendable {
    public struct Target: Codable, Sendable {
        public let symbolic: String
        public let opcode: String
        public let sites: Int
        public let possibleSDKDeclarations: Int
        public let nonAbstractSDKDeclarations: Int
        public let examples: [String]
    }
    public var expectedClasses = 0
    public var indexedClasses = 0
    public var sdkVirtualDeclarations = 0
    public var inheritanceEdges = 0
    public var externalParents = 0
    public var bodies = 0
    public var decodedBodies = 0
    public var dynamicInvokes = 0
    public var ordinaryInvokes = 0
    public var symbolicSDKDirectSites = 0
    public var virtualSites = 0
    public var interfaceSites = 0
    public var superSites = 0
    public var unresolvedOwners = 0
    public var relevantTargets = 0
    public var targetsWithCandidates = 0
    public var sdkDeclarationsReferenced = 0
    public var graphWork = 0
    public var limited = false
    public var complete = false
    public var targets: [Target] = []
    public var memberAccess: UniversalSDKMemberAccessAudit? = nil
    public var watchedOwners: [String]? = nil
    public var referencedWatchedOwners: [String]? = nil
    public var lines: [String] {
        var result = [
            "DEX · наследование: \(indexedClasses)/\(expectedClasses) классов, \(inheritanceEdges) связей, \(externalParents) внешних родительских типов.",
            "DEX · dispatch: \(decodedBodies)/\(bodies) тел; обычных invoke \(ordinaryInvokes), virtual \(virtualSites), interface \(interfaceSites), super \(superSites), динамических \(dynamicInvokes), неразрешённых владельцев \(unresolvedOwners).",
            "Прямые символические ссылки на SDK \(symbolicSDKDirectSites); виртуальных объявлений SDK \(sdkVirtualDeclarations); релевантных целей \(relevantTargets), с кандидатами \(targetsWithCandidates), затронутых объявлений \(sdkDeclarationsReferenced)."
        ]
        if !complete { result.append("Покрытие неполное; список кандидатов не исчерпывающий.") }
        if limited { result.append("Достигнут лимит индекса или обхода графа.") }
        for item in targets.prefix(16) {
            result.append("  \(item.opcode) \(item.symbolic) · \(item.sites) инструкций · возможных объявлений \(item.possibleSDKDeclarations), неабстрактных \(item.nonAbstractSDKDeclarations).")
            result += item.examples.prefix(4).map { "    "+$0 }
        }
        result.append("CHA учитывает точный дескриптор, наследование, интерфейсы и возможные унаследованные реализации. Не разрешает фактический тип объекта, выбор default-метода, внешние классы, JNI или рефлексию. Отсутствие кандидата не разрешает удаление.")
        result += memberAccess?.lines ?? []
        return result
    }
}

enum UniversalSDKDispatchReview {
    static let maxClasses = 100_000
    static let maxMethods = 100_000
    static let maxTargets = 100_000
    static let maxCalls = 2_000_000
    static let maxWork = 2_000_000
    static let maxBytes = 64*1024*1024
    static let maxEdges = 500_000
    static let maxExamples = 64
    struct Key: Hashable {
        let target: String
        let opcode: String
    }
    static func split(_ key:String) -> (owner:String,signature:String)? {
        guard let arrow = key.range(of:"->"),key[..<arrow.lowerBound].hasPrefix("L"),
              key[..<arrow.lowerBound].hasSuffix(";") else { return nil }
        let signature = String(key[arrow.upperBound...])
        guard signature.contains("("),signature.contains(")") else { return nil }
        return (String(key[..<arrow.lowerBound]),signature)
    }
    struct Index {
        private var shapes:[String:GISMusicMembers.Shape] = [:]
        private var methods:[String:Int] = [:]
        private var calls:[Key:Int] = [:]
        private var words = 0,bytes = 0
        private var audit = UniversalSDKDispatchAudit()
        private var access = UniversalSDKMemberAccess.Index()
        private var watched = Set<String>(), referencedWatched = Set<String>()
        mutating func watch(_ owners:Set<String>) {
            watched = owners
            access.watch(owners)
        }

        private mutating func account(_ n:Int) -> Bool {
            guard n >= 0,n <= maxBytes-bytes else { audit.limited = true; return false }
            bytes += n
            return true
        }
        mutating func shape(_ owner:String,_ value:GISMusicMembers.Shape) {
            guard !audit.limited else { return }
            let parents = (value.superclass.map{[$0]} ?? [])+value.interfaces
            guard shapes.count < maxClasses,shapes[owner] == nil,
                  parents.count <= maxEdges-audit.inheritanceEdges,
                  account(owner.utf8.count+parents.reduce(0,{$0+$1.utf8.count})) else { audit.limited = true; return }
            shapes[owner] = value
            access.shape(owner,value)
            audit.inheritanceEdges += parents.count
        }
        mutating func method(_ key:String,flags:Int) {
            access.method(key,flags:flags)
            guard !audit.limited,let parts = split(key),UniversalPrivacy.dependencyFamily(parts.owner) != nil else { return }
            guard flags & 0x1000a == 0,!parts.signature.hasPrefix("<") else { return }
            guard methods.count < maxMethods,methods[key] == nil,account(key.utf8.count) else { audit.limited = true; return }
            methods[key] = flags
        }
        mutating func field(_ key:String,value:GISMusicMembers.Field) {
            access.field(key,value:value)
        }
        mutating func body(_ code:[UInt16]?,methodCount:Int,caller:String? = nil,
                           fieldCount:Int? = nil,resolveField:((Int)throws->String)? = nil,
                           resolve:(Int)throws->String?) throws {
            audit.bodies += 1
            guard !audit.limited,let code else { return }
            guard code.count <= UniversalSDKInvokeReview.maxWords-words else { audit.limited = true; return }
            words += code.count
            guard let decoded = UniversalSDKInvokeReview.decode(code,methodCount:methodCount,fieldCount:fieldCount) else { return }
            guard decoded.calls.count <= maxCalls-audit.ordinaryInvokes else { audit.limited = true; return }
            audit.decodedBodies += 1
            audit.dynamicInvokes += decoded.dynamic
            if let resolveField { for item in decoded.fields { access.reference(try resolveField(item.index),write:item.write,isStatic:item.isStatic) } }
            for call in decoded.calls {
                audit.ordinaryInvokes += 1
                let opcode = call.opcode.hasSuffix("/range") ? String(call.opcode.dropLast(6)) : call.opcode
                guard let target = try resolve(call.index),let parts = split(target) else {
                    audit.unresolvedOwners += 1
                    continue
                }
                if watched.contains(parts.owner) { referencedWatched.insert(parts.owner) }
                switch opcode {
                case "invoke-virtual": audit.virtualSites += 1
                case "invoke-interface": audit.interfaceSites += 1
                case "invoke-super": audit.superSites += 1; access.superCall(caller:caller,target:target); continue
                default:
                    if UniversalPrivacy.dependencyFamily(parts.owner) != nil { audit.symbolicSDKDirectSites += 1 }
                    continue
                }
                let key = Key(target:target,opcode:opcode)
                if calls[key] == nil {
                    guard calls.count < maxTargets,account(target.utf8.count+opcode.utf8.count) else { audit.limited = true; return }
                }
                calls[key,default:0] += 1
            }
        }
        func finish(expected:Int,inventoryComplete:Bool) -> UniversalSDKDispatchAudit {
            var out = audit
            out.expectedClasses = expected
            out.indexedClasses = shapes.count
            out.sdkVirtualDeclarations = methods.count
            out.watchedOwners = watched.sorted()
            out.memberAccess = access.finish(expected:expected,complete:inventoryComplete && !out.limited && out.bodies == out.decodedBodies && out.unresolvedOwners == 0)
            guard !out.limited,inventoryComplete,shapes.count == expected,expected > 0 else { return out }
            var children:[String:Set<String>] = [:], external = Set<String>()
            for (owner,shape) in shapes {
                for parent in (shape.superclass.map{[$0]} ?? [])+shape.interfaces {
                    children[parent,default:[]].insert(owner)
                    if shapes[parent] == nil { external.insert(parent) }
                }
            }
            out.externalParents = external.count
            let signatures = Set(methods.keys.compactMap{split($0)?.signature})
            var referenced = Set<String>()
            let sorted = calls.keys.sorted { a,b in
                a.target == b.target ? a.opcode < b.opcode : a.target < b.target
            }
            func spend(_ n:Int) -> Bool {
                guard n <= maxWork-out.graphWork else { out.limited = true; return false }
                out.graphWork += n; return true
            }
            for key in sorted {
                guard let parts = split(key.target),
                      signatures.contains(parts.signature) || UniversalPrivacy.dependencyFamily(parts.owner) != nil else { continue }
                out.relevantTargets += 1
                // Receiver subtypes, then their ancestors: a superclass may
                // implement an interface method without declaring the interface.
                var seen:Set<String> = [parts.owner], queue = [parts.owner], cursor = 0
                while cursor < queue.count {
                    let owner = queue[cursor]; cursor += 1
                    let next = children[owner] ?? []
                    guard spend(1+next.count) else { break }
                    for child in next.sorted() where seen.insert(child).inserted { queue.append(child) }
                }
                if out.limited { break }
                cursor = 0
                while cursor < queue.count {
                    let owner = queue[cursor]; cursor += 1
                    let parents = shapes[owner].map{ ($0.superclass.map{[$0]} ?? [])+$0.interfaces } ?? []
                    guard spend(1+parents.count) else { break }
                    for parent in parents where seen.insert(parent).inserted { queue.append(parent) }
                }
                if out.limited { break }
                var possible:[String] = [], nonAbstract = 0
                guard spend(queue.count) else { break }
                for owner in queue {
                    let candidate = owner+"->"+parts.signature
                    if let flags = methods[candidate] {
                        possible.append(candidate)
                        if flags & 0x400 == 0 { nonAbstract += 1 }
                    }
                }
                if !possible.isEmpty {
                    out.targetsWithCandidates += 1
                    referenced.formUnion(possible)
                }
                if out.targets.count < maxExamples {
                    out.targets.append(.init(symbolic:key.target,opcode:key.opcode,sites:calls[key] ?? 0,
                        possibleSDKDeclarations:possible.count,nonAbstractSDKDeclarations:nonAbstract,
                        examples:Array(possible.sorted().prefix(16))))
                }
            }
            out.sdkDeclarationsReferenced = referenced.count
            let resolvedOwners = Set(referenced.compactMap(UniversalSDKDEXReview.owner))
            out.referencedWatchedOwners = referencedWatched.union(resolvedOwners.intersection(watched))
                .union(out.memberAccess?.referencedWatchedOwners ?? []).sorted()
            out.complete = !out.limited && out.bodies == out.decodedBodies && out.unresolvedOwners == 0
            return out
        }
    }
}
