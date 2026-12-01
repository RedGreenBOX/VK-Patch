import Foundation

/// Symbolic field references and conservative class-super resolution.
/// These are diagnostic evidence, not removal authorization.
public struct UniversalSDKMemberAccessAudit: Codable, Sendable {
    public struct Edge: Codable, Sendable {
        public let symbolic: String
        public let resolved: String
        public let kind: String
        public let sites: Int
    }
    public var fieldReads = 0
    public var fieldWrites = 0
    public var staticSites = 0
    public var instanceSites = 0
    public var sdkFieldSites = 0
    public var unresolvedSDKFields = 0
    public var inheritedSDKFieldSites = 0
    public var superSites = 0
    public var resolvedSuperSites = 0
    public var sdkSuperSites = 0
    public var unresolvedSuperSites = 0
    public var protectedFields = 0
    public var protectedMethods = 0
    public var referencedWatchedOwners: [String]? = nil
    public var limited = false
    public var complete = false
    public var examples:[Edge] = []
    public var lines:[String] {
        ["DEX · поля: чтение \(fieldReads), запись \(fieldWrites), static \(staticSites), instance \(instanceSites); обращений к SDK \(sdkFieldSites), унаследованных \(inheritedSDKFieldSites), неоднозначных SDK \(unresolvedSDKFields).",
         "DEX · invoke-super: \(resolvedSuperSites)/\(superSites) подтверждённых цепочек, SDK \(sdkSuperSites), неразрешённых \(unresolvedSuperSites).",
         "Дополнительные ссылки на \(protectedFields) полей и \(protectedMethods) методов SDK. Покрытие " + (complete ? "полное в пределах индекса" : "неполное") + ".",
         "Символические обращения, не доказательство исполнения. Default-методы, внешние родители, доступность и неоднозначное разрешение полей требуют проверки; удаление не разрешается."] +
        examples.prefix(16).map { "  " + $0.kind + " " + $0.symbolic + " → " + $0.resolved + " · \($0.sites)" }
    }
}

enum UniversalSDKMemberAccess {
    static let maxMembers = 500_000
    static let maxKeys = 200_000
    static let maxBytes = 64*1024*1024
    static let maxSites = 4_000_000
    static let maxWork = 2_000_000
    struct FieldKey:Hashable { let target:String; let isStatic:Bool; let write:Bool }
    struct SuperKey:Hashable { let caller:String; let target:String }
    struct Index {
        private var shapes:[String:GISMusicMembers.Shape] = [:]
        private var methods:[String:Int] = [:]
        private var fields:[String:GISMusicMembers.Field] = [:]
        private var references:[FieldKey:Int] = [:]
        private var supers:[SuperKey:Int] = [:]
        private var bytes = 0
        private var audit = UniversalSDKMemberAccessAudit()
        private var watched = Set<String>(), referencedWatched = Set<String>()
        mutating func watch(_ owners:Set<String>) { watched = owners }
        private mutating func account(_ n:Int) -> Bool {
            guard n <= maxBytes-bytes else { audit.limited = true; return false }
            bytes += n; return true
        }
        mutating func shape(_ owner:String,_ value:GISMusicMembers.Shape) {
            guard !audit.limited else { return }
            let parents = (value.superclass.map{[$0]} ?? [])+value.interfaces
            guard shapes.count < UniversalSDKDispatchReview.maxClasses,shapes[owner] == nil,
                  account(owner.utf8.count+parents.reduce(0,{$0+$1.utf8.count})) else { audit.limited = true; return }
            shapes[owner] = value
        }
        mutating func method(_ key:String,flags:Int) {
            guard !audit.limited else { return }
            guard methods.count+fields.count < maxMembers,methods[key] == nil,account(key.utf8.count) else { audit.limited = true; return }
            methods[key] = flags
        }
        mutating func field(_ key:String,value:GISMusicMembers.Field) {
            guard !audit.limited else { return }
            guard methods.count+fields.count < maxMembers,fields[key] == nil,account(key.utf8.count) else { audit.limited = true; return }
            fields[key] = value
        }
        mutating func reference(_ target:String,write:Bool,isStatic:Bool) {
            guard !audit.limited else { return }
            guard audit.fieldReads+audit.fieldWrites < maxSites else { audit.limited = true; return }
            if write { audit.fieldWrites += 1 } else { audit.fieldReads += 1 }
            if isStatic { audit.staticSites += 1 } else { audit.instanceSites += 1 }
            if let owner = UniversalSDKDEXReview.owner(target),watched.contains(owner) { referencedWatched.insert(owner) }
            let k = FieldKey(target:target,isStatic:isStatic,write:write)
            if references[k] == nil {
                guard references.count+supers.count < maxKeys,account(target.utf8.count) else { audit.limited = true; return }
            }
            references[k,default:0] += 1
        }
        mutating func superCall(caller:String?,target:String) {
            guard !audit.limited else { return }
            audit.superSites += 1
            guard let caller,let owner = UniversalSDKDEXReview.owner(caller) else { audit.unresolvedSuperSites += 1; return }
            let k = SuperKey(caller:owner,target:target)
            if supers[k] == nil {
                guard references.count+supers.count < maxKeys,account(owner.utf8.count+target.utf8.count) else { audit.limited = true; return }
            }
            supers[k,default:0] += 1
        }
        func finish(expected:Int,complete:Bool) -> UniversalSDKMemberAccessAudit {
            var out = audit
            guard !out.limited,shapes.count == expected,expected > 0 else { return out }
            var protectedFields = Set<String>(),protectedMethods = Set<String>(),work = 0
            func spend() -> Bool {
                guard work < maxWork else { out.limited = true; return false }
                work += 1; return true
            }
            func sdk(_ owner:String) -> Bool { UniversalPrivacy.dependencyFamily(owner) != nil }
            func example(_ from:String,_ to:String,_ kind:String,_ sites:Int) {
                if out.examples.count < 64 { out.examples.append(.init(symbolic:from,resolved:to,kind:kind,sites:sites)) }
            }
            for key in references.keys.sorted(by:{ ($0.target,$0.isStatic ? 1:0,$0.write ? 1:0) < ($1.target,$1.isStatic ? 1:0,$1.write ? 1:0) }) {
                guard let owner = UniversalSDKDEXReview.owner(key.target),let arrow = key.target.range(of:"->") else { continue }
                let suffix = String(key.target[arrow.upperBound...]),n = references[key] ?? 0
                var seen = Set<String>(),queue = [owner],cursor = 0,found = Set<String>(),unknown = false
                while cursor < queue.count {
                    let cls = queue[cursor]; cursor += 1
                    guard seen.insert(cls).inserted else { continue }
                    guard spend() else { break }
                    let candidate = cls+"->"+suffix
                    if let field = fields[candidate] {
                        if field.isStatic == key.isStatic { found.insert(candidate) } else { unknown = true }
                        continue
                    }
                    guard let shape = shapes[cls] else { unknown = true; continue }
                    let parents = (shape.superclass.map{[$0]} ?? [])+shape.interfaces
                    for parent in parents {
                        guard spend() else { break }
                        queue.append(parent)
                    }
                    if out.limited { break }
                }
                if out.limited { break }
                let sdkFound = found.filter { UniversalSDKDEXReview.owner($0).map(sdk) == true }
                if !sdkFound.isEmpty {
                    out.sdkFieldSites += n
                    if !sdkFound.contains(key.target) { out.inheritedSDKFieldSites += n }
                    protectedFields.formUnion(sdkFound)
                    for target in sdkFound.sorted() { example(key.target,target,key.write ? "write":"read",n) }
                }
                if (sdk(owner) || !sdkFound.isEmpty) && (unknown || found.count != 1) { out.unresolvedSDKFields += n }
            }
            if !out.limited {
                for key in supers.keys.sorted(by:{ ($0.caller,$0.target) < ($1.caller,$1.target) }) {
                    let n = supers[key] ?? 0
                    guard let parts = UniversalSDKDispatchReview.split(key.target),
                          let symbolic = shapes[parts.owner],symbolic.flags & 0x200 == 0,
                          let caller = shapes[key.caller],caller.flags & 0x200 == 0 else {
                        out.unresolvedSuperSites += n; continue
                    }
                    var seen = Set<String>(),cursor = caller.superclass,nearest:String?,valid = true,containsSymbolic = false
                    var symbolicDeclaration = false
                    while let cls = cursor {
                        guard spend(),seen.insert(cls).inserted,let shape = shapes[cls],shape.flags & 0x200 == 0 else { valid = false; break }
                        if cls == parts.owner { containsSymbolic = true }
                        let candidate = cls+"->"+parts.signature
                        if let flags = methods[candidate] {
                            guard flags & 0x1000a == 0,flags & 5 != 0 else { valid = false; break }
                            if nearest == nil {
                                guard flags & 0x400 == 0 else { valid = false; break }
                                nearest = candidate
                            }
                            if containsSymbolic { symbolicDeclaration = true; break }
                        }
                        // Unknown interface defaults must not be resolved as class-only.
                        if !shape.interfaces.isEmpty { valid = false; break }
                        cursor = shape.superclass
                    }
                    guard valid,containsSymbolic,symbolicDeclaration,let nearest else { out.unresolvedSuperSites += n; continue }
                    out.resolvedSuperSites += n
                    if UniversalSDKDEXReview.owner(nearest).map(sdk) == true {
                        out.sdkSuperSites += n; protectedMethods.insert(nearest)
                        example(key.target,nearest,"invoke-super",n)
                    }
                }
            }
            out.protectedFields = protectedFields.count; out.protectedMethods = protectedMethods.count
            out.referencedWatchedOwners = referencedWatched.union(Set(protectedFields.union(protectedMethods).compactMap(UniversalSDKDEXReview.owner)).intersection(watched)).sorted()
            out.complete = complete && !out.limited
            return out
        }
    }
}
