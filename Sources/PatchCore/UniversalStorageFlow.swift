import Foundation

public struct UniversalStorageAudit: Codable, Sendable {
    public var scannedClasses = 0
    public var candidates = 0
    public var analyzed = 0
    public var skipped = 0
    public var findings = 0
    public var instructions = 0
    public var lines: [String] {
        ["Хранилища: классов \(scannedClasses), методов \(analyzed)/\(candidates), пропущено \(skipped), цепочек \(findings).",
         "Локальные поля this, объектные массивы, Bundle/HashMap/JSONObject. Без анализа общей памяти между методами или ветвями."]
    }
}

// Separate straight-line pass: heap identities are never merged into CFG.
enum UniversalStorageFlow {
    typealias Trace = UniversalRegisterFlow.Trace
    typealias Shape = UniversalRegisterFlow.Shape
    static let types: Set<String> = ["Landroid/os/Bundle;","Ljava/util/HashMap;","Lorg/json/JSONObject;"]
    struct Object {
        let type: String
        let length: Int?
        var ready: Bool
        var slots: [String:Trace] = [:]
    }
    struct Memory {
        var aliases: [Int:Int] = [:]
        var keys: [Int:String] = [:]
        var ints: [Int:Int] = [:]
        var objects: [Int:Object] = [:]
        private var next = 1
        mutating func clear() {
            aliases.removeAll(); keys.removeAll(); ints.removeAll(); objects.removeAll()
        }
        mutating func overwrite(_ reg: Int) {
            aliases.removeValue(forKey:reg); keys.removeValue(forKey:reg); ints.removeValue(forKey:reg)
        }
        mutating func allocate(_ reg: Int,type: String,length: Int?) -> Bool {
            guard next <= 64, length.map({ (0...4096).contains($0) }) ?? true else { return false }
            aliases[reg] = next
            objects[next] = .init(type:type,length:length,ready:length != nil)
            next += 1
            return true
        }
        mutating func store(_ id: Int,_ slot: String,_ value: Trace?) -> Bool {
            guard let object = objects[id], object.ready else { return false }
            guard let value else { objects[id]?.slots.removeValue(forKey:slot); return true }
            guard value.storage < 8, object.slots.count < 64 || object.slots[slot] != nil else { return false }
            var trace = value; trace.storage += 1
            objects[id]?.slots[slot] = trace
            return true
        }
    }
    enum Action { case initObject, put, get, remove, clear, serialize }
    struct Operation {
        let type: String
        let opcode: String
        let words: Int
        let action: Action
        let shape: Shape
    }
    static let operations: [String:Operation] = {
        var result: [String:Operation] = [:]
        func add(_ owner: String,_ signature: String,_ action: Action,_ words: Int,_ shape: Shape = .object,_ opcode: String = "invoke-virtual",type: String? = nil) {
            result[owner+"->"+signature] = .init(type:type ?? owner,opcode:opcode,words:words,action:action,shape:shape)
        }
        for owner in types { add(owner,"<init>()V",.initObject,1,.object,"invoke-direct") }
        let bundle = "Landroid/os/Bundle;"
        add(bundle,"putString(Ljava/lang/String;Ljava/lang/String;)V",.put,3)
        add(bundle,"getString(Ljava/lang/String;)Ljava/lang/String;",.get,2)
        add(bundle,"putInt(Ljava/lang/String;I)V",.put,3,.scalar)
        add(bundle,"getInt(Ljava/lang/String;)I",.get,2,.scalar)
        add(bundle,"putLong(Ljava/lang/String;J)V",.put,4,.wide)
        add(bundle,"getLong(Ljava/lang/String;)J",.get,2,.wide)
        add(bundle,"putDouble(Ljava/lang/String;D)V",.put,4,.wide)
        add(bundle,"getDouble(Ljava/lang/String;)D",.get,2,.wide)
        add(bundle,"remove(Ljava/lang/String;)V",.remove,2)
        add(bundle,"clear()V",.clear,1)
        for owner in ["Ljava/util/HashMap;","Ljava/util/Map;"] {
            let opcode = owner == "Ljava/util/Map;" ? "invoke-interface" : "invoke-virtual"
            let type = "Ljava/util/HashMap;"
            add(owner,"put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;",.put,3,.object,opcode,type:type)
            add(owner,"get(Ljava/lang/Object;)Ljava/lang/Object;",.get,2,.object,opcode,type:type)
            add(owner,"remove(Ljava/lang/Object;)Ljava/lang/Object;",.remove,2,.object,opcode,type:type)
            add(owner,"clear()V",.clear,1,.object,opcode,type:type)
        }
        let json = "Lorg/json/JSONObject;"
        add(json,"put(Ljava/lang/String;Ljava/lang/Object;)Lorg/json/JSONObject;",.put,3)
        add(json,"put(Ljava/lang/String;I)Lorg/json/JSONObject;",.put,3,.scalar)
        add(json,"getInt(Ljava/lang/String;)I",.get,2,.scalar)
        add(json,"put(Ljava/lang/String;J)Lorg/json/JSONObject;",.put,4,.wide)
        add(json,"getLong(Ljava/lang/String;)J",.get,2,.wide)
        add(json,"put(Ljava/lang/String;D)Lorg/json/JSONObject;",.put,4,.wide)
        add(json,"getString(Ljava/lang/String;)Ljava/lang/String;",.get,2)
        add(json,"getDouble(Ljava/lang/String;)D",.get,2,.wide)
        add(json,"remove(Ljava/lang/String;)Ljava/lang/Object;",.remove,2)
        add(json,"toString()Ljava/lang/String;",.serialize,1)
        return result
    }()
    static let containerSinks = [
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V":"Landroid/os/Bundle;",
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V":"Ljava/util/HashMap;",
        "Lcom/yandex/metrica/YandexMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V":"Ljava/util/HashMap;",
        "Lcom/appsflyer/AppsFlyerLib;->logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V":"Ljava/util/HashMap;"
    ]
    static let containerArguments = [
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V":2,
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V":1,
        "Lcom/yandex/metrica/YandexMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V":1,
        "Lcom/appsflyer/AppsFlyerLib;->logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V":3
    ]
    static func key(_ token: String) -> String? {
        guard token.count >= 2, token.count <= 130, token.first == "\"", token.last == "\"" else { return nil }
        let body = token.dropFirst().dropLast()
        guard body.utf8.allSatisfy({ (32...126).contains($0) && $0 != 34 && $0 != 92 }) else { return nil }
        return String(body)
    }
    static func integer(_ token: String) -> Int? {
        let n = token.hasPrefix("0x") ? Int(token.dropFirst(2),radix:16) : Int(token)
        guard let n, (0...4096).contains(n) else { return nil }
        return n
    }
    private static let call = try! NSRegularExpression(pattern: #"^(invoke-(?:static|virtual|direct|interface)(?:/range)?)\s+\{([^}]*)\},\s*(L[^\s;]+;->[^\s(]+\([^\s]*\)[^\s]+)\s*(?:#.*)?$"#)
    static func scan(_ source: String,file: String,summaries: [String:UniversalForwarding.Summary],
                     audit: inout UniversalStorageAudit,privacy: inout UniversalPrivacy.Accumulator?) {
        audit.scannedClasses += 1
        guard source.contains("invoke-"), ["iput-","aput-","Landroid/os/Bundle;","Ljava/util/HashMap;","Lorg/json/JSONObject;"].contains(where:{source.contains($0)}) else { return }
        var header: String?, body: [(Int,String)] = [], candidate = false, rejected = false
        for (i,raw) in source.split(separator:"\n",omittingEmptySubsequences:false).enumerated() {
            let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.hasPrefix(".method ") || line.hasPrefix(".method\t") {
                header = line; body.removeAll(keepingCapacity:true); candidate = false; rejected = false
            } else if line == ".end method" {
                if let header, candidate {
                    audit.candidates += 1
                    if rejected || audit.instructions+body.count > 2_000_000 {
                        audit.skipped += 1
                    } else {
                        audit.analyzed += 1; audit.instructions += body.count
                        var flow = UniversalRegisterFlow.Method()
                        flow.begin(header,trackStorage:true)
                        for (number,text) in body {
                            if text.hasPrefix("return") || text.hasPrefix("throw ") { break }
                            guard text.hasPrefix("invoke-"), let m = call.firstMatch(in:text,range:NSRange(text.startIndex..<text.endIndex,in:text)),
                                  let op = Range(m.range(at:1),in:text), let regs = Range(m.range(at:2),in:text),
                                  let dest = Range(m.range(at:3),in:text) else { flow.other(text); continue }
                            let opcode = String(text[op]), target = String(text[dest])
                            let summary = opcode == "invoke-static" || opcode == "invoke-static/range" ? summaries[target] : nil
                            let signals = flow.invoke(target:summary?.target ?? target,
                                opcode:summary.map { $0.opcode + (opcode.hasSuffix("/range") ? "/range" : "") } ?? opcode,
                                registers:String(text[regs]),line:number,forwardedBy:summary == nil ? nil : target,
                                forwardedDepth:summary?.depth ?? 0).filter { $0.kind == .storageFlow }
                            audit.findings += signals.count
                            if !signals.isEmpty { privacy?.record(signals,file:file,line:number,target:target) }
                        }
                    }
                }
                header = nil
            } else if header != nil {
                if ["iput-","aput-","->putString(","->putDouble(","->putInt(","->putLong(","->put("].contains(where:{line.contains($0)}) { candidate = true }
                if line.hasPrefix(":") || line.hasPrefix("if-") || line.hasPrefix("goto") || line.contains("switch") ||
                    line.hasPrefix(".catch") || line.hasPrefix(".annotation") || line.hasPrefix(".subannotation") ||
                    line.hasPrefix(".array-data") || line.hasPrefix("fill-array-data") { rejected = true }
                if body.count < 8192 { body.append((i+1,line)) } else { rejected = true }
            }
        }
    }
}
