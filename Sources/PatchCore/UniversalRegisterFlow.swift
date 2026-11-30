import Foundation

/// Deliberately narrow intraprocedural provenance analysis. Only exact
/// source/transform/sink APIs and supported register moves are modeled.
/// Branch targets and unknown instructions invalidate state. Never changes APKs.
enum UniversalRegisterFlow {
    enum Shape: Equatable { case object, wide, scalar }
    struct Source {
        let category: PrivacyCategory
        let opcode: String
        let words: Int
        let shape: Shape
    }
    static let sources: [String:Source] = [
        "Landroid/net/LinkProperties;->getMtu()I": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.scalar),
        "Ljava/net/NetworkInterface;->getMTU()I": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.scalar),
        "Ljava/net/NetworkInterface;->getIndex()I": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.scalar),
        "Landroid/net/ProxyInfo;->getPort()I": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.scalar),
        "Landroid/net/NetworkInfo;->getType()I": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.scalar),
        "Landroid/net/wifi/WifiInfo;->getIpAddress()I": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.scalar),
        "Landroid/net/LinkAddress;->getPrefixLength()I": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.scalar),
        "Landroid/net/Network;->getNetworkHandle()J": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.wide),
        "Landroid/telephony/TelephonyManager;->getNetworkOperator()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getSimOperator()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getNetworkOperatorName()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getSimOperatorName()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),

        "Landroid/net/LinkProperties;->getInterfaceName()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Ljava/net/NetworkInterface;->getName()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Ljava/net/NetworkInterface;->getDisplayName()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/net/ProxyInfo;->getHost()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/net/LinkProperties;->getPrivateDnsServerName()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Ljava/net/InetAddress;->getHostAddress()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/net/NetworkCapabilities;->toString()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/net/NetworkInfo;->getTypeName()Ljava/lang/String;": .init(category:.vpn,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getNetworkCountryIso()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getSimCountryIso()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/location/Location;->getLatitude()D": .init(category:.location,opcode:"invoke-virtual",words:1,shape:.wide),
        "Landroid/location/Location;->getLongitude()D": .init(category:.location,opcode:"invoke-virtual",words:1,shape:.wide),
        "Landroid/location/Location;->getAltitude()D": .init(category:.location,opcode:"invoke-virtual",words:1,shape:.wide),
        "Landroid/location/LocationManager;->getLastKnownLocation(Ljava/lang/String;)Landroid/location/Location;": .init(category:.location,opcode:"invoke-virtual",words:2,shape:.object),
        "Landroid/telephony/TelephonyManager;->getDeviceId()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getImei()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getMeid()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getSubscriberId()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/telephony/TelephonyManager;->getSimSerialNumber()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/os/Build;->getSerial()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-static",words:0,shape:.object),
        "Landroid/net/wifi/WifiInfo;->getSSID()Ljava/lang/String;": .init(category:.nearbyDevices,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/net/wifi/WifiInfo;->getBSSID()Ljava/lang/String;": .init(category:.nearbyDevices,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/net/wifi/WifiInfo;->getMacAddress()Ljava/lang/String;": .init(category:.identifiers,opcode:"invoke-virtual",words:1,shape:.object),
        "Landroid/content/pm/PackageManager;->getInstalledPackages(I)Ljava/util/List;": .init(category:.installedApps,opcode:"invoke-virtual",words:2,shape:.object),
        "Landroid/content/pm/PackageManager;->getInstalledApplications(I)Ljava/util/List;": .init(category:.installedApps,opcode:"invoke-virtual",words:2,shape:.object),
        "Landroid/content/ClipboardManager;->getText()Ljava/lang/CharSequence;": .init(category:.clipboard,opcode:"invoke-virtual",words:1,shape:.object)
    ]
    struct Sink {
        let opcode: String
        let words: Int
        let arguments: [Int]
        let description: String
    }
    static let sinks: [String:Sink] = [
        "Lcom/yandex/metrica/YandexMetrica;->reportEvent(Ljava/lang/String;)V": .init(opcode:"invoke-static",words:1,arguments:[0],description:"событие Yandex Metrica"),
        "Lcom/yandex/metrica/YandexMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V": .init(opcode:"invoke-static",words:2,arguments:[1],description:"Map события Yandex Metrica"),
        "Lcom/appsflyer/AppsFlyerLib;->logEvent(Landroid/content/Context;Ljava/lang/String;Ljava/util/Map;)V": .init(opcode:"invoke-virtual",words:4,arguments:[2,3],description:"событие AppsFlyer"),

        "Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V": .init(opcode:"invoke-virtual",words:3,arguments:[2],description:"Bundle аналитического события"),
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V": .init(opcode:"invoke-static",words:2,arguments:[1],description:"Map аналитического события"),
        "Lio/appmetrica/analytics/AppMetrica;->setLocation(Landroid/location/Location;)V": .init(opcode:"invoke-static",words:1,arguments:[0],description:"передача Location в аналитический SDK"),
        "Lcom/yandex/metrica/YandexMetrica;->setLocation(Landroid/location/Location;)V": .init(opcode:"invoke-static",words:1,arguments:[0],description:"передача Location в аналитический SDK"),
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V": .init(opcode:"invoke-virtual",words:2,arguments:[1],description:"установка идентификатора аналитики"),
        "Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserProperty(Ljava/lang/String;Ljava/lang/String;)V": .init(opcode:"invoke-virtual",words:3,arguments:[1,2],description:"передача свойства аналитики"),
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/lang/String;)V": .init(opcode:"invoke-static",words:2,arguments:[0,1],description:"аналитическое событие"),
        "Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;)V": .init(opcode:"invoke-static",words:1,arguments:[0],description:"аналитическое событие"),
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->log(Ljava/lang/String;)V": .init(opcode:"invoke-virtual",words:2,arguments:[1],description:"диагностический журнал"),
        "Lio/sentry/Sentry;->addBreadcrumb(Ljava/lang/String;)V": .init(opcode:"invoke-static",words:1,arguments:[0],description:"диагностическое событие"),
        "Landroid/webkit/WebView;->loadUrl(Ljava/lang/String;)V": .init(opcode:"invoke-virtual",words:2,arguments:[1],description:"аргумент загрузки URL"),
        "Landroid/webkit/WebView;->postUrl(Ljava/lang/String;[B)V": .init(opcode:"invoke-virtual",words:3,arguments:[1,2],description:"аргумент URL или тела POST")
    ]
    struct Transform {
        let opcode: String
        let words: Int
        let input: Shape
    }
    static let transforms: [String:Transform] = [
        "Ljava/lang/String;->valueOf(I)Ljava/lang/String;": .init(opcode:"invoke-static",words:1,input:.scalar),
        "Ljava/lang/Integer;->toString(I)Ljava/lang/String;": .init(opcode:"invoke-static",words:1,input:.scalar),
        "Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;": .init(opcode:"invoke-static",words:1,input:.scalar),
        "Ljava/lang/String;->valueOf(J)Ljava/lang/String;": .init(opcode:"invoke-static",words:2,input:.wide),
        "Ljava/lang/Long;->toString(J)Ljava/lang/String;": .init(opcode:"invoke-static",words:2,input:.wide),
        "Ljava/lang/Long;->valueOf(J)Ljava/lang/Long;": .init(opcode:"invoke-static",words:2,input:.wide),

        "Ljava/lang/String;->valueOf(D)Ljava/lang/String;": .init(opcode:"invoke-static",words:2,input:.wide),
        "Ljava/lang/Double;->toString(D)Ljava/lang/String;": .init(opcode:"invoke-static",words:2,input:.wide),
        "Ljava/lang/String;->valueOf(Ljava/lang/Object;)Ljava/lang/String;": .init(opcode:"invoke-static",words:1,input:.object),
        "Ljava/lang/String;->getBytes()[B": .init(opcode:"invoke-virtual",words:1,input:.object),
        "Ljava/lang/String;->getBytes(Ljava/lang/String;)[B": .init(opcode:"invoke-virtual",words:2,input:.object)
    ]
    struct Trace: Equatable {
        let category: PrivacyCategory
        let source: String
        let line: Int
        var shape: Shape
        var conversions = 0
        var forwarding: [String] = []
        var hops = 0
        var storage = 0
    }

    struct Method {
        private var params: Int?
        private var locals: Int?
        private var total: Int?
        private var values: [Int:Trace] = [:]
        private var pending: Trace?
        private var steps = 0
        private var disabled = false
        private var inAnnotation = false
        private var memory: UniversalStorageFlow.Memory?
        private var instanceMethod = false

        init() {}
        var cfgReady: Bool { total != nil && !disabled && !inAnnotation }
        mutating func cfgPrepareStep() { steps = 0 }
        mutating func cfgBoundary() { pending = nil }
        // Intersection retains only identical provenance across all incoming edges.
        mutating func cfgIntersect(_ other: Method) -> Bool {
            let old = values, oldPending = pending
            values = values.filter { other.values[$0.key] == $0.value }
            if pending != other.pending { pending = nil }
            return old != values || oldPending != pending
        }
        mutating func begin(_ header: String, trackStorage: Bool = false) {
            self = Method()
            if trackStorage { memory = .init() }
            let words = header.split(whereSeparator:\.isWhitespace)
            guard let sig = words.last, let open = sig.firstIndex(of:"("),
                  let close = sig[open...].firstIndex(of:")") else { disabled = true; return }
            let chars = Array(sig[sig.index(after:open)..<close])
            instanceMethod = !words.contains("static") && !sig.hasPrefix("<")
            var index = 0, count = words.contains("static") ? 0 : 1
            while index < chars.count {
                var array = false
                while index < chars.count && chars[index] == "[" { array = true; index += 1 }
                guard index < chars.count else { disabled = true; return }
                let c = chars[index]; index += 1
                if c == "L" {
                    guard let end = chars[index...].firstIndex(of:";"), end > index else { disabled = true; return }
                    index = end + 1
                } else if !"ZBSCIJFD".contains(c) { disabled = true; return }
                count += !array && (c == "J" || c == "D") ? 2 : 1
                guard count <= 65535 else { disabled = true; return }
            }
            params = count
        }

        private mutating func barrier() {
            values.removeAll(keepingCapacity:true)
            pending = nil
            memory?.clear()
        }
        private mutating func tick() -> Bool {
            guard !disabled else { return false }
            steps += 1
            if steps > 20_000 { barrier(); disabled = true; return false }
            return true
        }
        private func reg(_ token: String) -> Int? {
            let s = token.trimmingCharacters(in:.whitespacesAndNewlines)
            guard let base = locals, let count = total, let p = params, let c = s.first,
                  c == "v" || c == "p", !s.dropFirst().isEmpty,
                  s.dropFirst().utf8.allSatisfy({ (48...57).contains($0) }),
                  let n = Int(s.dropFirst()), n < 65536 else { return nil }
            if c == "p" { return n < p ? base+n : nil }
            return n < count ? n : nil
        }
        private func args(_ text: String, opcode: String, words: Int) -> [Int]? {
            if words == 0 { return text.trimmingCharacters(in:.whitespaces).isEmpty && !opcode.hasSuffix("/range") ? [] : nil }
            if opcode.hasSuffix("/range") {
                let parts = text.components(separatedBy:"..")
                if words == 1, parts.count == 1, let a = reg(parts[0]) { return [a] }
                guard parts.count == 2, let a = reg(parts[0]), let b = reg(parts[1]), b-a+1 == words else { return nil }
                return Array(a...b)
            }
            let parts = text.components(separatedBy:",")
            let result = parts.compactMap(reg)
            return parts.count == words && result.count == words && words <= 5 && result.allSatisfy({$0 < 16}) ? result : nil
        }
        private func opcodeMatches(_ opcode: String, _ expected: String) -> Bool {
            opcode == expected || opcode == expected + "/range"
        }
        private mutating func write(_ index: Int, width: Int, value: Trace?) {
            // Invalidate wide values on either word overwrite, including p/v aliases.
            if values[index-1]?.shape == .wide { values.removeValue(forKey:index-1) }
            values.removeValue(forKey:index)
            memory?.overwrite(index)
            if width == 2 { values.removeValue(forKey:index+1); memory?.overwrite(index+1) }
            if let value { values[index] = value }
        }

        mutating func other(_ line: String) {
            guard tick() else { return }
            let text = line.trimmingCharacters(in:.whitespacesAndNewlines)
            if text.isEmpty || text.hasPrefix("#") { return }
            if text.hasPrefix(".annotation") || text.hasPrefix(".subannotation") {
                inAnnotation = true; barrier(); return
            }
            if text == ".end annotation" || text == ".end subannotation" { inAnnotation = false; barrier(); return }
            if inAnnotation { barrier(); return }
            if text.hasPrefix(".method ") || text.hasPrefix(".method\t") { return }
            if text.hasPrefix(".line ") || text == ".prologue" || text == ".epilogue" { return }
            let words = text.split(separator:"#",maxSplits:1).first?.split(whereSeparator:\.isWhitespace).map(String.init) ?? []
            guard let op = words.first else { barrier(); return }
            if op == ".locals" || op == ".registers" {
                barrier()
                guard total == nil, let p = params, words.count == 2, let n = Int(words[1]), n >= 0, n <= 65535 else { disabled = true; return }
                let count = op == ".locals" ? n+p : n
                guard count <= 65535, count >= p else { disabled = true; return }
                total = count; locals = count-p
                if instanceMethod { memory?.aliases[count-p] = 0; memory?.objects[0] = .init(type:"this",length:nil,ready:true) }
                return
            }
            let result = pending; pending = nil
            let operands = text.dropFirst(op.count).split(separator:"#",maxSplits:1).first.map(String.init) ?? ""
            let parts = operands.components(separatedBy:",")
            if memory != nil {
                if op == "new-instance" || op == "new-array" {
                    let array = op == "new-array"
                    guard parts.count == (array ? 3 : 2), let dst = reg(parts[0]), let last = parts.last else { barrier(); return }
                    let type = last.trimmingCharacters(in:.whitespaces)
                    let length = array ? reg(parts[1]).flatMap { memory?.ints[$0] } : nil
                    guard array ? (length != nil && (type.hasPrefix("[L") || type.hasPrefix("[["))) : UniversalStorageFlow.types.contains(type) else { barrier(); return }
                    write(dst,width:1,value:nil)
                    guard memory?.allocate(dst,type:type,length:length) == true else { barrier(); return }
                    return
                }
                if ["iput-object","iget-object","iput-wide","iget-wide","aput-object","aget-object"].contains(op) {
                    let put = op.hasPrefix("iput") || op.hasPrefix("aput"), array = op.hasPrefix("aput") || op.hasPrefix("aget")
                    let wide = op.hasSuffix("-wide")
                    guard parts.count == 3, let first = reg(parts[0]), let base = reg(parts[1]),
                          !wide || first+1 < (total ?? 0), let id = memory?.aliases[base] else { barrier(); return }
                    let slot: String
                    if array {
                        guard let idx = reg(parts[2]).flatMap({memory?.ints[$0]}), let length = memory?.objects[id]?.length, idx < length else { barrier(); return }
                        slot = "i:" + String(idx)
                    } else {
                        let field = parts[2].trimmingCharacters(in:.whitespaces)
                        guard id == 0, field.hasPrefix("L"), field.contains(";->"), let type = field.split(separator:":").last,
                              wide ? (type == "J" || type == "D") : (type.hasPrefix("L") || type.hasPrefix("[")) else { barrier(); return }
                        slot = "f:" + field
                    }
                    if put {
                        guard memory?.aliases[first] == nil else { barrier(); return }
                        let trace = values[first]
                        guard memory?.store(id,slot,trace?.shape == (wide ? .wide : .object) ? trace : nil) == true else { barrier(); return }
                    } else {
                        let trace = memory?.objects[id]?.slots[slot]
                        write(first,width:wide ? 2 : 1,value:trace?.shape == (wide ? .wide : .object) ? trace : nil)
                    }
                    return
                }
            }
            if ["move-result-object","move-result-wide","move-result"].contains(op) {
                guard parts.count == 1, let dst = reg(parts[0]) else { barrier(); return }
                let wide = op == "move-result-wide"
                guard !wide || dst+1 < (total ?? 0) else { barrier(); return }
                let expected: Shape = op == "move-result-object" ? .object : wide ? .wide : .scalar
                write(dst,width:wide ? 2 : 1,value:result?.shape == expected ? result : nil)
                return
            }
            let objectMoves = ["move-object","move-object/from16","move-object/16"]
            let wideMoves = ["move-wide","move-wide/from16","move-wide/16"]
            if objectMoves.contains(op) || wideMoves.contains(op) || ["move","move/from16","move/16"].contains(op) {
                guard parts.count == 2, let dst = reg(parts[0]), let src = reg(parts[1]) else { barrier(); return }
                let wide = wideMoves.contains(op)
                guard !wide || (dst+1 < (total ?? 0) && src+1 < (total ?? 0)) else { barrier(); return }
                let shape: Shape = wide ? .wide : objectMoves.contains(op) ? .object : .scalar
                let value = values[src]
                let alias = memory?.aliases[src], key = memory?.keys[src], integer = memory?.ints[src]
                write(dst,width:wide ? 2 : 1,value:value?.shape == shape ? value : nil)
                if objectMoves.contains(op) { memory?.aliases[dst] = alias; memory?.keys[dst] = key }
                else if !wide { memory?.ints[dst] = integer }
                return
            }
            if ["const","const/4","const/16","const/high16","const-wide","const-wide/16","const-wide/32","const-wide/high16","const-string","const-string/jumbo","const-class"].contains(op) {
                guard parts.count >= 2, let dst = reg(parts[0]) else { barrier(); return }
                let wide = op.hasPrefix("const-wide")
                guard !wide || dst+1 < (total ?? 0) else { barrier(); return }
                write(dst,width:wide ? 2 : 1,value:nil)
                if memory != nil, parts.count == 2 {
                    let token = parts[1].trimmingCharacters(in:.whitespaces)
                    if op == "const-string" || op == "const-string/jumbo" { memory?.keys[dst] = UniversalStorageFlow.key(token) }
                    else if ["const","const/4","const/16"].contains(op) { memory?.ints[dst] = UniversalStorageFlow.integer(token) }
                }
                return
            }
            if op == "nop" { return }
            // Includes labels, branches, returns, handlers, field/array writes,
            // unmodeled instructions and malformed invokes.
            barrier()
        }

        mutating func invoke(target: String, opcode: String, registers: String, line: Int,
                             forwardedBy: String? = nil, forwardedDepth: Int = 0) -> [UniversalPrivacy.Signal] {
            guard tick(), !inAnnotation else { barrier(); return [] }
            pending = nil
            guard total != nil else { barrier(); return [] }
            if memory != nil, let operation = UniversalStorageFlow.operations[target],
               opcodeMatches(opcode,operation.opcode), let regs = args(registers,opcode:opcode,words:operation.words),
               let receiver = regs.first, let id = memory?.aliases[receiver], id != 0,
               memory?.objects[id]?.type == operation.type {
                if operation.action == .initObject {
                    guard memory?.objects[id]?.ready == false else { barrier(); return [] }
                    memory?.objects[id]?.ready = true
                    return []
                }
                guard memory?.objects[id]?.ready == true else { barrier(); return [] }
                if operation.action == .serialize {
                    let traces = memory?.objects[id]?.slots.values.map { $0 } ?? []
                    if let first = traces.first, traces.allSatisfy({ $0 == first }) {
                        var trace = first; trace.shape = .object; pending = trace
                    }
                    return []
                }
                if operation.action == .clear { memory?.objects[id]?.slots.removeAll(); return [] }
                guard let key = memory?.keys[regs[1]] else { barrier(); return [] }
                let slot = "k:" + key
                if operation.action == .put {
                    let valueReg = regs[2]
                    guard memory?.aliases[valueReg] == nil, operation.shape != .wide || regs[3] == valueReg+1 else { barrier(); return [] }
                    let trace = values[valueReg]
                    guard memory?.store(id,slot,trace?.shape == operation.shape ? trace : nil) == true else { barrier(); return [] }
                } else if operation.action == .remove {
                    _ = memory?.store(id,slot,nil)
                } else {
                    let trace = memory?.objects[id]?.slots[slot]
                    pending = trace?.shape == operation.shape ? trace : nil
                }
                return []
            }
            if let sink = UniversalRegisterFlow.sinks[target], opcodeMatches(opcode,sink.opcode),
               let arguments = args(registers,opcode:opcode,words:sink.words) {
                var signals: [UniversalPrivacy.Signal] = []
                for i in sink.arguments {
                    guard i < arguments.count else { continue }
                    let argument = arguments[i]
                    var traces: [Trace] = []
                    if let trace = values[argument], trace.shape == .object { traces.append(trace) }
                    if let kind = UniversalStorageFlow.containerSinks[target], UniversalStorageFlow.containerArguments[target] == i,
                       let id = memory?.aliases[argument],
                       let object = memory?.objects[id], object.ready, object.type == kind {
                        for key in object.slots.keys.sorted() {
                            if let value = object.slots[key], !traces.contains(value) { traces.append(value) }
                        }
                    }
                    for var trace in traces {
                    if let forwardedBy { trace.forwarding.append(forwardedBy); trace.hops += forwardedDepth }
                    guard trace.hops <= 16 else { continue }
                    let category: PrivacyCategory = trace.category == .location ? .locationTransfer : trace.category
                    let explanation = "Источник " + trace.source + " (строка " + String(trace.line) +
                        ") → аргумент " + String(i) + ": " + sink.description +
                        "; преобразований " + String(trace.conversions) +
                        ". Локальная цепочка регистров, выполнение и фактическая отправка не установлены."
                    let chain = trace.forwarding.isEmpty ? "" : " Статические обёртки: " + trace.forwarding.joined(separator:" → ") + "; переходов: " + String(trace.hops) + "."
                    let kind: PrivacyEvidenceKind = trace.storage > 0 ? .storageFlow : trace.forwarding.isEmpty ? .registerFlow : .interproceduralFlow
                    let stored = trace.storage > 0 ? " Локальные операции хранения: " + String(trace.storage) + "." : ""
                    let network = UniversalNetworkFlowAudit.classify(source:trace.source,sourceLine:trace.line,
                        sink:target,argument:i,forwarded:!trace.forwarding.isEmpty)
                    signals.append(.init(category:category,kind:kind,explanation:explanation+chain+stored,networkFlow:network))
                    }
                }
                barrier()
                return signals
            }
            if let source = UniversalRegisterFlow.sources[target], opcodeMatches(opcode,source.opcode),
               args(registers,opcode:opcode,words:source.words) != nil {
                if memory == nil { barrier() } else { values.removeAll(); memory?.objects[0]?.slots.removeAll() }
                pending = .init(category:source.category,source:target,line:line,shape:source.shape,
                                forwarding:forwardedBy.map { [$0] } ?? [],hops:forwardedDepth)
                return []
            }
            if let transform = UniversalRegisterFlow.transforms[target], opcodeMatches(opcode,transform.opcode),
               let arguments = args(registers,opcode:opcode,words:transform.words), let first = arguments.first,
               var value = values[first], value.shape == transform.input,
               transform.input != .wide || arguments[1] == first+1 {
                if memory == nil { barrier() } else { values.removeAll(); memory?.objects[0]?.slots.removeAll() }
                value.shape = .object; value.conversions += 1
                if let forwardedBy { value.forwarding.append(forwardedBy); value.hops += forwardedDepth }
                if value.conversions <= 8 && value.hops <= 16 { pending = value }
                return []
            }
            barrier()
            return []
        }
    }
}
