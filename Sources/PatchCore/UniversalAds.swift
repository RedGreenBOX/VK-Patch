import Foundation

public struct UniversalAdReport: Codable, Sendable {
    public struct Finding: Codable, Sendable, Identifiable {
        public var id: String { file + ":" + String(line) }
        public let file: String
        public let line: Int
        public let target: String
        public let sdk: String
        public let patchable: Bool
        public let modification: UniversalModification?
    }
    public let sourceSHA256: String
    public let scannedFiles: Int
    public let expectedFiles: Int
    public let sdkNames: [String]
    public let manifestComponents: [String]
    public let patchableCalls: Int
    public let reviewCalls: Int
    public let changedCalls: Int
    public let changedFiles: Int
    public let findings: [Finding]
    public let privacy: UniversalPrivacyAudit?
    public let modifications: [UniversalModificationCount]?
    public var removedTelemetrySetup: Int? = nil
    public var telemetryMethods: UniversalTelemetryMethodAudit? = nil
    public var startup: UniversalStartupAudit? = nil
    public var sdkDependencies: UniversalSDKDependencyAudit? = nil
    public var sdkResources: UniversalSDKResourceAudit? = nil
    public var markerPruning: UniversalSDKMarkerAudit? = nil
    public var sdkDEX: UniversalSDKDEXAudit? = nil
    public var sdkMembers: UniversalSDKMemberAudit? = nil
    public var sdkCleanupDecision: UniversalSDKCleanupDecision? = nil
    public var declarationDelta: UniversalDEXDeclarationDelta? = nil
    public var invokePlan: UniversalSDKInvokeDelta? = nil
    public var bodyPlan: UniversalDEXBodyPlan? = nil
    public var finalDEXStructure: UniversalDEXStructureAudit? = nil
    public var manifestChanged: Bool { (startup?.changed ?? 0) > 0 }
    public var canApply: Bool { scannedFiles == expectedFiles && expectedFiles > 0 && (patchableCalls > 0 || (startup?.available ?? 0) > 0 || (markerPruning?.available ?? 0) > 0) }
    public var lines: [String] {
        var result = ["SDK: \(sdkNames.joined(separator: ", "))",
         "Проверено классов: \(scannedFiles)/\(expectedFiles). Точных вызовов: \(patchableCalls). Для проверки: \(reviewCalls).",
         "Отключено вызовов: \(changedCalls), изменено файлов: \(changedFiles). Удалено инструкций подготовки телеметрии: \(removedTelemetrySetup ?? 0).",
         "До 300 примеров. Изменяются только выбранные точные вызовы. Неизвестные методы, rewarded, межстраничные объявления и native-код требуют проверки. Экспериментальная очистка ограничена пустыми интерфейсами и простыми изолированными классами SDK; ресурсы не удаляются.",
         "SHA-256: " + sourceSHA256]
        result += manifestComponents.map { "Манифест: " + $0 }
        result += (modifications ?? []).map { "\($0.category.title): найдено \($0.available) · выбрано \($0.selected ? "да" : "нет") · отключено \($0.changed)" }
        result += startup?.lines ?? []
        result += sdkDependencies?.lines ?? []
        result += sdkResources?.lines ?? []
        result += markerPruning?.lines ?? []
        result += sdkDEX?.lines ?? []
        result += sdkMembers?.lines ?? []
        result += sdkCleanupDecision?.lines ?? []
        result += finalDEXStructure?.lines ?? []
        result += telemetryMethods?.lines ?? []
        result += privacy?.lines ?? []
        return result
    }
}

enum UniversalAds {
    static let sdks: [(String,String)] = [
        ("Lcom/google/android/gms/ads/","Google Mobile Ads"),
        ("Lcom/applovin/","AppLovin MAX"), ("Lcom/facebook/ads/","Meta Audience Network"),
        ("Lcom/yandex/mobile/ads/","Yandex Ads"), ("Lcom/unity3d/ads/","Unity Ads"),
        ("Lcom/unity3d/services/banners/","Unity Ads"), ("Lcom/ironsource/","ironSource"),
        ("Lcom/unity3d/mediation/","LevelPlay"), ("Lcom/bytedance/sdk/openadsdk/","Pangle"),
        ("Lcom/mbridge/msdk/","Mintegral"), ("Lcom/inmobi/ads/","InMobi"),
        ("Lcom/vungle/","Vungle"), ("Lcom/my/target/","myTarget"), ("Lcom/vk/ads/","VK Ads")
    ]
    // Exact void banner requests. Do not modify callbacks, rewarded actions,
    // billing, return values, signature checks or SDK internals.
    static let bannerCalls: [String: Int] = [
        "Lcom/google/android/gms/ads/AdView;->loadAd(Lcom/google/android/gms/ads/AdRequest;)V": 2,
        "Lcom/google/android/gms/ads/BaseAdView;->loadAd(Lcom/google/android/gms/ads/AdRequest;)V": 2,
        "Lcom/google/android/gms/ads/admanager/AdManagerAdView;->loadAd(Lcom/google/android/gms/ads/admanager/AdManagerAdRequest;)V": 2,
        "Lcom/applovin/mediation/ads/MaxAdView;->loadAd()V": 1,
        "Lcom/facebook/ads/AdView;->loadAd()V": 1,
        "Lcom/facebook/ads/AdView;->loadAd(Lcom/facebook/ads/AdView$AdViewLoadConfig;)V": 2,
        "Lcom/yandex/mobile/ads/banner/BannerAdView;->loadAd(Lcom/yandex/mobile/ads/common/AdRequest;)V": 2,
        "Lcom/unity3d/services/banners/BannerView;->load()V": 1,
        "Lcom/my/target/ads/MyTargetView;->load()V": 1
    ]
    private static let invalid = PatchError("Универсальная реклама: неполный или некорректный Smali. APK не создан.")
    private static let invocation = try! NSRegularExpression(pattern: #"^(invoke-[a-z]+(?:/range)?)\s+\{([^}]*)\},\s*(L[^\s;]+;->([^\s(]+)\([^\s]*\)[^\s]+)\s*(?:#.*)?$"#)
    private static let adNames: Set<String> = ["loadad","showad","requestad","loadbanner","showbanner","loadinterstitial","showinterstitial","loadrewardedad","showrewardedad","loadnativead","shownativead","requestads","showads"]
    static func sdk(_ descriptor: String) -> String? { sdks.first { descriptor.hasPrefix($0.0) }?.1 }
    private static func register(_ text: String) -> (Character, Int)? {
        let s = text.trimmingCharacters(in: .whitespaces)
        guard let first = s.first, first == "p" || first == "v",
              !s.dropFirst().isEmpty, s.dropFirst().utf8.allSatisfy({ (48...57).contains($0) }),
              let n = Int(s.dropFirst()), n <= 65535 else { return nil }
        return (first,n)
    }
    static func validRegisters(_ text: String, opcode: String, expected: Int, baseOpcode: String = "invoke-virtual") -> Bool {
        if opcode == baseOpcode {
            let parts = text.components(separatedBy: ",")
            return parts.count == expected && parts.allSatisfy { register($0) != nil }
        }
        if opcode == baseOpcode + "/range" {
            let parts = text.components(separatedBy: "..")
            if expected == 1, parts.count == 1 { return register(parts[0]) != nil }
            guard parts.count == 2, let first = register(parts[0]), let last = register(parts[1]), first.0 == last.0 else { return false }
            return last.1 - first.1 + 1 == expected
        }
        return false
    }
    struct Inspection {
        let owner: String
        let output: String
        let sdkNames: Set<String>
        let patchable: Int
        let review: Int
        let findings: [UniversalAdReport.Finding]
        let available: [UniversalModification:Int]
        let verificationSource: String
        let removedTelemetrySetup: Int
    }
    static func inspect(_ source: String, file: String, apply: Bool, findingLimit: Int = 300,
                        categories: Set<UniversalModification> = [.banners]) throws -> Inspection {
        var ignored: UniversalPrivacy.Accumulator? = nil
        return try inspect(source, file: file, apply: apply, findingLimit: findingLimit, privacy: &ignored, categories: categories)
    }
    static func inspect(_ source: String, file: String, apply: Bool, findingLimit: Int,
                        privacy: inout UniversalPrivacy.Accumulator?, categories: Set<UniversalModification> = [.banners]) throws -> Inspection {
        var lines = source.components(separatedBy: "\n")
        var owner: String?, inMethod = false
        var sdkInternal = false
        var supportsHelpers = false
        var helpers: [String:String] = [:]
        // Never introduce a helper into a class that already uses the reserved prefix.
        let hasHelperDeclaration = lines.contains { line in
            let s = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return s.hasPrefix(".method") && s.contains(UniversalModificationRules.helperPrefix)
        }
        let networkSites = UniversalNetworkTelemetrySites.collect(source)
        var suppressedNetworkSites = Set<Int>()
        var methodEvidence = UniversalPrivacy.MethodEvidence()
        var registerFlow = UniversalRegisterFlow.Method()
        var names = Set<String>(), findings: [UniversalAdReport.Finding] = []
        var patchable = 0, review = 0
        var available: [UniversalModification:Int] = [:]
        for i in lines.indices {
            let line = lines[i].trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix(".class ") || line.hasPrefix(".class\t") {
                guard owner == nil, let cls = line.split(whereSeparator: \.isWhitespace).last,
                      cls.hasPrefix("L"), cls.hasSuffix(";") else { throw invalid }
                owner = String(cls)
                sdkInternal = UniversalModificationRules.isSDKInternal(String(cls))
                let flags = line.split(whereSeparator: \.isWhitespace)
                supportsHelpers = !flags.contains("interface") && !flags.contains("annotation") && !hasHelperDeclaration
                if let name = sdk(String(cls)) { names.insert(name) }
                if privacy != nil { privacy?.record(UniversalPrivacy.classSignals(String(cls)), file:file,line:i+1,target:String(cls)) }
            }
            if line.hasPrefix(".method ") || line.hasPrefix(".method\t") {
                guard !inMethod else { throw invalid }
                inMethod = true
                if privacy != nil { methodEvidence.begin(line, line:i+1); registerFlow.begin(line) }
            }
            if line == ".end method" {
                guard inMethod else { throw invalid }
                if privacy != nil, let signal = methodEvidence.cooccurrence {
                    privacy?.record([signal],file:file,line:methodEvidence.startLine,target:methodEvidence.method)
                }
                inMethod = false
            }
            if inMethod && privacy != nil {
                let signals = UniversalPrivacy.literalSignals(line)
                if !signals.isEmpty {
                    // Record known exact markers only, never arbitrary literals.
                    privacy?.record(signals,file:file,line:i+1,target:line)
                }
            }
            guard inMethod, line.hasPrefix("invoke-"),
                  let match = invocation.firstMatch(in: line, range: NSRange(line.startIndex..<line.endIndex, in: line)),
                  let op = Range(match.range(at: 1), in: line),
                  let regs = Range(match.range(at: 2), in: line),
                  let dest = Range(match.range(at: 3), in: line),
                  let methodRange = Range(match.range(at: 4), in: line) else {
                if inMethod && privacy != nil { registerFlow.other(line) }
                continue
            }
            let target = String(line[dest]), opcode = String(line[op]), method = String(line[methodRange]).lowercased()
            if privacy != nil {
                let vpn = target == "Landroid/net/NetworkCapabilities;->hasTransport(I)Z" && i > 0 &&
                    UniversalPrivacy.nearbyVPNConstant(previous:lines[i-1],registers:String(line[regs]),opcode:opcode)
                let notVPN = target == "Landroid/net/NetworkCapabilities;->hasCapability(I)Z" && i > 0 &&
                    UniversalVPNReview.nearbyNotVPN(previous:lines[i-1],registers:String(line[regs]),opcode:opcode)
                privacy?.record(UniversalPrivacy.callSignals(target,vpnConstant:vpn,notVPNConstant:notVPN),file:file,line:i+1,target:target)
                methodEvidence.observe(target)
                let chains = registerFlow.invoke(target:target,opcode:opcode,registers:String(line[regs]),line:i+1)
                if !chains.isEmpty { privacy?.record(chains,file:file,line:i+1,target:target) }
            }
            let knownSDK = sdk(target)
            if let knownSDK { names.insert(knownSDK) }
            guard owner != nil, !sdkInternal else { continue }
            var rule = UniversalModificationRules.rule(target)
            if let original = rule, original.forcedBoolean == nil,
               networkSites.contains(i+1), target.hasSuffix(")V"),
               [.analytics,.attribution,.crashes,.telemetry].contains(original.category) {
                rule = .init(category:.networkTelemetry,sdk:original.sdk,opcode:original.opcode,registers:original.registers)
            }
            let helper = rule.flatMap { UniversalModificationRules.helper(target, rule:$0) }
            let recognized = rule.map {
                validRegisters(String(line[regs]), opcode: opcode, expected: $0.registers, baseOpcode: $0.opcode) &&
                ($0.forcedBoolean == nil || (supportsHelpers && helper != nil))
            } ?? false
            if recognized, let rule { available[rule.category, default: 0] += 1 }
            let actionable = recognized && rule.map { categories.contains($0.category) } == true
            let diagnostic = rule != nil || adNames.contains(method) ||
                (knownSDK != nil && ["load","show","display","request","initialize"].contains(method))
            guard recognized || diagnostic else { continue }
            if actionable {
                patchable += 1
                if apply {
                    let indent = lines[i].prefix(while: { $0 == " " || $0 == "\t" })
                    let end = lines[i].hasSuffix("\r") ? "\r" : ""
                    // Keep an instruction at branch and try boundaries.
                    if let helper, let owner, rule?.forcedBoolean != nil {
                        helpers[helper.signature] = helper.body
                        let replacementOpcode = opcode.hasSuffix("/range") ? "invoke-static/range" : "invoke-static"
                        lines[i] = String(indent) + replacementOpcode + " {" + String(line[regs]) + "}, " +
                            owner + "->" + helper.signature + " # VKPatch: SDK privacy setting" + end
                    } else {
                        lines[i] = String(indent) + "nop # VKPatch: " + (rule?.category.rawValue ?? "call") + " disabled" + end
                        if rule?.category == .networkTelemetry { suppressedNetworkSites.insert(i+1) }
                    }
                }
            } else if !recognized { review += 1 }
            if findings.count < findingLimit {
                findings.append(.init(file: file, line: i+1, target: target,
                    sdk: rule?.sdk ?? knownSDK ?? "Неизвестный рекламный метод", patchable: actionable,
                    modification: recognized ? rule?.category : nil))
            }
        }
        guard let owner, !inMethod else { throw invalid }
        if privacy != nil {
            for finding in UniversalStringReview.scan(source) {
                privacy?.record([finding.signal],file:file,line:finding.line,target:finding.target)
            }
        }
        let cleanup = UniversalTelemetryCleanup.prune(original:source,rewritten:lines,suppressed:suppressedNetworkSites)
        let rewritten = apply ? cleanup.lines.joined(separator: "\n") : source
        let generated = helpers.keys.sorted().compactMap { helpers[$0] }.joined(separator: "\n\n")
        let output = generated.isEmpty ? rewritten : rewritten + "\n\n" + generated + "\n"
        return .init(owner: owner, output: output,
                     sdkNames: names, patchable: patchable, review: review, findings: findings, available: available,
                     verificationSource: rewritten,removedTelemetrySetup:cleanup.removed)
    }

    // Only the fixed DEX header is needed for independent class-count
    // verification. The ZIP stream must still reach EOF and match its CRC.
    static func classCount(header: Data, size: UInt64) throws -> Int {
        guard header.count >= 112, size >= 112, size <= 128*1024*1024,
              header.prefix(4).elementsEqual([0x64,0x65,0x78,0x0a]),
              ["035","037","038","039","040"].contains(String(decoding: header[4..<7], as: UTF8.self)), header[7] == 0 else { throw invalid }
        func word(_ p: Int) -> Int {
            Int(header[p]) | (Int(header[p+1]) << 8) | (Int(header[p+2]) << 16) | (Int(header[p+3]) << 24)
        }
        let count = word(96), offset = word(100), length = Int(size)
        guard word(32) == length, word(36) == 112, word(40) == 0x12345678,
              offset <= length, count <= 65_536, count <= (length-offset)/32,
              count == 0 || (offset >= 112 && offset % 4 == 0) else { throw invalid }
        return count
    }

    static func expected(apk: URL, archive: APKArchive,
                         retainDEX: (UInt64) -> Bool = { _ in false },
                         observeDEX: (String, Data) -> Void = { _,_ in }) throws -> [String: Int] {
        let names = archive.dex.sorted()
        guard !names.isEmpty, names.count <= 64 else { throw invalid }
        var result: [String: Int] = [:]
        result.reserveCapacity(names.count)
        let source = APKEntryStream.Reader(apk, names: names)
        for name in names {
            guard let size = archive.entries[name]?.size, size >= 112, size <= 128*1024*1024 else { throw invalid }
            // An optional diagnostic retains only partitions eligible for its
            // bounded GPU budget. Every other partition retains just 112 bytes.
            let keep = retainDEX(size)
            var retained = Data()
            if keep { retained.reserveCapacity(Int(size)) }
            let header = try source.prefix(name: name, size: size, count: 112) { block in
                if keep { retained.append(block) }
            }
            let count = try classCount(header:header,size:size)
            let folder = name == "classes.dex" ? "smali" : "smali_" + String(name.dropLast(4))
            result[folder] = count
            if keep {
                guard UInt64(retained.count) == size else { throw invalid }
                observeDEX(name,retained)
            }
        }
        guard result.values.reduce(0,+) <= 200_000 else { throw invalid }
        return result
    }

    static func run(root: URL, expected: [String: Int], identity: APKIdentity, sha: String,
                    apply: Bool, categories: Set<UniversalModification> = [.banners], archive: APKArchive? = nil, sourceAPK: URL? = nil, nativeProgress: (Int,Int) -> Void = { _,_ in },
                    progress: (Int, Int) -> Void) throws -> UniversalAdReport {
        let fm = FileManager.default
        let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
        let manifestURL = root.appendingPathComponent("AndroidManifest.xml")
        let m = try manifestURL.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard m.isRegularFile == true, m.isSymbolicLink != true,
              let size = m.fileSize, size <= APKInspector.maxManifestBytes else { throw invalid }
        let manifest = try Data(contentsOf: manifestURL)
        var names = Set<String>(), components = Set<String>()
        var privacy: UniversalPrivacy.Accumulator? = .init()
        var queriesDepth: Int?
        let actual = try APKInspector.parse(manifest) { node in
            if let depth = queriesDepth, node.depth <= depth { queriesDepth = nil }
            if node.name == "queries" { queriesDepth = node.depth }
            let manifestName = node.androidStrings["name"]
            privacy?.record(UniversalPrivacy.manifestSignals(node:node.name,name:manifestName,
                permission:node.androidStrings["permission"],inQueries:queriesDepth != nil,
                foregroundServiceType:node.androidIntegers["foregroundServiceType"]),
                file:"AndroidManifest.xml",line:node.offset,target:node.name + ": " + (manifestName ?? ""))
            guard let name = manifestName else { return }
            if let provider = sdk("L" + name.replacingOccurrences(of: ".", with: "/") + ";") {
                names.insert(provider); components.insert(node.name + ": " + name)
            }
        }
        guard actual == identity, !identity.isSplit else { throw invalid }
        let keys: [URLResourceKey] = [.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]
        let resourceKeys = Set(keys)
        let dirs = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys)
            .filter { $0.lastPathComponent == "smali" || $0.lastPathComponent.hasPrefix("smali_classes") }
        guard Set(dirs.map(\.lastPathComponent)) == Set(expected.keys) else { throw invalid }
        var scanned = 0, patchable = 0, review = 0, totalBytes = 0, plannedBytes = 0
        var removedTelemetrySetup = 0
        var findings: [UniversalAdReport.Finding] = [], owners = Set<String>()
        var available: [UniversalModification:Int] = [:]
        var changes: [(url: URL, before: String, after: String)] = []
        var forwarding = UniversalForwarding.Index()
        var dependencies = UniversalSDKDependencies.Index()
        var members = UniversalSDKMemberReview.Index()
        var markerFiles: [String:URL] = [:]
        var markerOverflow = false
        let reviewMarkers = (!apply || categories.contains(.sdkEmptyMarkers)) && UniversalSDKResourcePruning.eligibleArchive(archive)
        var flowFiles: [(url:URL,relative:String,size:Int)] = []
        let total = expected.values.reduce(0,+)
        for dir in dirs.sorted(by: { $0.path < $1.path }) {
            let prefix = rootPath + "/" + dir.lastPathComponent + "/"
            let info = try dir.resourceValues(forKeys: resourceKeys)
            guard info.isDirectory == true, info.isSymbolicLink != true,
                  Engine.scanPath(dir.resolvingSymlinksInPath().path) + "/" == prefix else { throw invalid }
            var failed = false, count = 0
            guard let entries = fm.enumerator(at: dir, includingPropertiesForKeys: keys, options: [],
                errorHandler: { _, _ in failed = true; return false }) else { throw invalid }
            for case let file as URL in entries {
                let info = try file.resourceValues(forKeys: resourceKeys)
                guard info.isSymbolicLink != true else { throw invalid }
                if info.isDirectory == true { continue }
                let path = Engine.scanPath(file.path)
                guard info.isRegularFile == true, file.pathExtension == "smali",
                      path.hasPrefix(prefix), Engine.scanPath(file.resolvingSymlinksInPath().path) == path,
                      let size = info.fileSize, size > 0, size <= 8 * 1024 * 1024,
                      totalBytes <= 2 * 1024 * 1024 * 1024 - size else { throw invalid }
                totalBytes += size
                let source = try String(contentsOf: file, encoding: .utf8)
                let relative = String(path.dropFirst(rootPath.count + 1))
                let result = try inspect(source, file: relative, apply: apply, findingLimit: max(0,300-findings.count), privacy: &privacy, categories: categories)
                guard owners.insert(result.owner).inserted else { throw invalid }
                if reviewMarkers && UniversalSDKMarkerPruning.eligible(source,owner:result.owner) {
                    if markerFiles.count >= UniversalSDKMarkerPruning.maxCandidates { markerOverflow = true }
                    else { markerFiles[result.owner] = file }
                }
                members.add(owner:result.owner,source:source)
                forwarding.collect(source,owner:result.owner)
                dependencies.add(owner:result.owner,source:apply ? result.output : source)
                privacy?.jniIndex.collect(source,owner:result.owner,file:relative)
                flowFiles.append((file,relative,size))
                names.formUnion(result.sdkNames); findings += result.findings
                patchable += result.patchable; review += result.review
                removedTelemetrySetup += result.removedTelemetrySetup
                for (category,count) in result.available { available[category,default:0] += count }
                if apply && result.patchable > 0 {
                    guard plannedBytes <= 64 * 1024 * 1024 - size, patchable <= 10_000 else { throw invalid }
                    plannedBytes += size
                    // Verify the original method bodies after rewriting. Appended helpers
                    // deliberately invoke the original API with the privacy value.
                    let verified = try inspect(result.verificationSource, file: relative, apply: false, findingLimit: 0, categories: categories)
                    guard verified.owner == result.owner, verified.patchable == 0,
                          UniversalModification.allCases.filter({ !categories.contains($0) }).allSatisfy({
                              verified.available[$0, default: 0] == result.available[$0, default: 0]
                          }) else { throw invalid }
                    changes.append((file, source, result.output))
                }
                count += 1; scanned += 1
                guard scanned <= total else { throw invalid }
                if scanned % 1024 == 0 { progress(scanned, total) }
            }
            guard !failed, count == expected[dir.lastPathComponent] else { throw invalid }
        }
        guard scanned == total else { throw invalid }
        progress(scanned, total)
        var summaries = forwarding.resolve()
        let wrapperCandidates = forwarding.candidates.count
        let wrappersTruncated = forwarding.truncated
        forwarding = .init()
        var methodPlans = changes.map { UniversalTelemetryMethods.candidates(before:$0.before,after:$0.after) }
        var methodCandidates = methodPlans.flatMap { $0 }
        var methodIndex = UniversalTelemetryMethods.Index(methodCandidates)
        var methodAudit = UniversalTelemetryMethodAudit()
        methodAudit.candidates = methodCandidates.count
        var flowScanned = 0
        var cfgAudit = UniversalControlFlowAudit()
        var storageAudit = UniversalStorageAudit()
        cfgAudit.expectedClasses = total
        if !flowFiles.isEmpty {
            flowFiles.sort { $0.relative < $1.relative }
            for item in flowFiles {
                let info = try item.url.resourceValues(forKeys: resourceKeys)
                guard info.isRegularFile == true, info.isSymbolicLink != true, info.fileSize == item.size,
                      Engine.scanPath(item.url.resolvingSymlinksInPath().path) == rootPath + "/" + item.relative else { throw invalid }
                let source = try String(contentsOf:item.url,encoding:.utf8)
                if !methodCandidates.isEmpty { methodIndex.scan(source) }
                if !summaries.isEmpty {
                    UniversalForwarding.scan(source,file:item.relative,summaries:summaries,privacy:&privacy)
                    flowScanned += 1
                }
                UniversalControlFlow.scan(source,file:item.relative,summaries:summaries,audit:&cfgAudit,privacy:&privacy)
                UniversalStorageFlow.scan(source,file:item.relative,summaries:summaries,audit:&storageAudit,privacy:&privacy)
                if cfgAudit.scannedClasses % 1024 == 0 { progress(cfgAudit.scannedClasses,total) }
            }
            progress(cfgAudit.scannedClasses,total)
        }
        privacy?.controlFlow = cfgAudit
        privacy?.storageFlow = storageAudit
        privacy?.interprocedural = .init(wrapperCandidates:wrapperCandidates,
            resolvedWrappers:summaries.count,scannedClasses:flowScanned,expectedClasses:total,truncated:wrappersTruncated)
        summaries.removeAll(keepingCapacity:false)
        if !reviewMarkers || markerFiles.isEmpty || markerOverflow {
            flowFiles.removeAll(keepingCapacity:false)
        }
        if let archive { privacy?.inspectArchive(root:root,archive:archive,progress:nativeProgress) }
        let startupPlan = try UniversalStartup.plan(manifest,owners:owners,apply:apply && categories.contains(.sdkStartupCollection))
        var definitions = dependencies.definitions
        let binaryDependencies = archive.map {
            UniversalSDKBinaryDependencies.scan(root:root,archive:$0,definitions:definitions,progress:nativeProgress)
        }
        let nativeEvidence = archive.map {
            UniversalSDKNativeDependencies.evaluate(archive:$0,elf:privacy?.nativeELF,
                binary:binaryDependencies,definitions:definitions,expectedClasses:total)
        }
        let dependencyAudit = dependencies.finish(expected:total,manifest:startupPlan.updated ?? manifest,
            package:identity.package,archive:archive,projected:apply,binary:binaryDependencies,nativeEvidence:nativeEvidence)
        definitions.removeAll(keepingCapacity:false)
        dependencies = .init()
        // The SDK class graph was built before member cleanup; it remains a
        // conservative overapproximation. Original Smali references protect
        // methods even when a caller was itself rewritten.
        if !methodCandidates.isEmpty {
            methodAudit.binaryReview = UniversalTelemetryBinaryReview.scan(root:root,archive:archive,candidates:methodCandidates)
            methodAudit.blocked = methodIndex.blocked || methodIndex.scanned != total ||
                !UniversalTelemetryMethods.eligibleArchive(archive) || !apply
            let manifestText = String(decoding:manifest,as:UTF8.self)
            let manifestWide = String(decoding:stride(from:0,to:manifest.count-1,by:2).map {
                UInt16(manifest[$0]) | UInt16(manifest[$0+1])<<8
            },as:UTF16.self)
            for i in changes.indices {
                let eligible = methodPlans[i].filter { item in
                    let referenced = !methodIndex.unique(item.name) ||
                        manifestText.contains(item.name) || manifestWide.contains(item.name)
                    if referenced { methodAudit.referenced += 1 }
                    return !referenced && !methodAudit.blocked
                }
                if !eligible.isEmpty {
                    let updated = UniversalTelemetryMethods.remove(changes[i].after,candidates:eligible)
                    if updated != changes[i].after {
                        changes[i].after = updated
                        methodAudit.removed += eligible.count
                        for item in eligible where methodAudit.examples.count < 128 {
                            methodAudit.examples.append(changes[i].url.lastPathComponent+" → "+item.signature)
                        }
                    }
                }
            }
        }
        methodIndex = .init([])
        methodPlans.removeAll(keepingCapacity:false)
        methodCandidates.removeAll(keepingCapacity:false)
        let memberAudit = members.finish(expected:total,archive:archive)
        members = .init()
        let dexSession = archive.map { inventory in
            UniversalSDKDEXReview.ScanSession(archive:inventory,expected:owners,
                batches:dependencyAudit.cleanup?.batches.map(\.members) ?? [])
        }
        let resourceAudit = archive.flatMap { inventory in
            sourceAPK.map { apk in
                UniversalSDKResources.scan(apk:apk,archive:inventory,root:root,
                    manifest:startupPlan.updated ?? manifest,observeDEX:{ name,data in
                        dexSession?.consume(name,data,shared:true)
                    },progress:nativeProgress)
            }
        }
        let dexAudit = sourceAPK.flatMap { apk in
            dexSession.map { session in
                let source = APKEntryStream.Reader(apk, names: archive?.dex.sorted() ?? [])
                return session.finish(read:{ name,limit in
                    try APKInspector.readDEX(source, name: name, maxBytes: limit, expectedSize: archive?.entries[name]?.size)
                },progress:nativeProgress)
            }
        }
        let resourcePruning = archive.flatMap { inventory in
            sourceAPK.flatMap { apk in
                reviewMarkers && !markerOverflow && !markerFiles.isEmpty &&
                !UniversalSDKMarkerPruning.eligibleArchive(inventory) ?
                    UniversalSDKResourcePruning.inspect(apk:apk,archive:inventory,owners:Set(markerFiles.keys),resourceAudit:resourceAudit) : nil
            }
        }
        let cleanupDecision = UniversalSDKCleanupCoordinator.evaluate(dependencies:dependencyAudit,dex:dexAudit,
            members:memberAudit,resources:resourceAudit,archiveEligible:UniversalSDKMarkerPruning.eligibleArchive(archive),
            markerOwners:Set(markerFiles.keys),overflow:markerOverflow,resourceEvidence:resourcePruning)
        var markerPlan = UniversalSDKMarkerPruning.Plan()
        if reviewMarkers && !cleanupDecision.allowedOwners.isEmpty {
            markerPlan = try UniversalSDKMarkerPruning.plan(root:root,manifest:manifest,files:flowFiles.map(\.url),
                markers:markerFiles.filter { cleanupDecision.allowedOwners.contains($0.key) },expected:owners.count,dexAudit:dexAudit)
        } else {
            markerPlan.audit.blocker = cleanupDecision.reasons.first ?? "Нет целых групп, допущенных к повторной проверке."
        }
        markerPlan.audit.candidates = markerFiles.count
        markerPlan.audit.protected = markerFiles.count-markerPlan.audit.available
        flowFiles.removeAll(keepingCapacity:false)
        markerFiles.removeAll(keepingCapacity:false)
        var declarationDelta = UniversalDEXDeclarationDelta()
        var invokePlanner = UniversalSDKInvokeReconciliation.Planner()
        var bodyPlanner = UniversalDEXBodyReview.Planner()
        if apply {
            for change in changes {
                invokePlanner.add(before:change.before,after:change.after)
                bodyPlanner.add(before:change.before,after:change.after)
                let delta = try UniversalDEXStructure.delta(before:change.before,after:change.after)
                declarationDelta.added += delta.added
                declarationDelta.removed += delta.removed
            }
            guard declarationDelta.removed.count == methodAudit.removed,
                  declarationDelta.added.count+declarationDelta.removed.count <= UniversalDEXStructure.maxDelta else { throw invalid }
            declarationDelta.added.sort(); declarationDelta.removed.sort()
        }
        available[.sdkEmptyMarkers] = markerPlan.audit.available
        available[.sdkStartupCollection] = startupPlan.audit.available
        if apply {
            guard !categories.isEmpty, categories.allSatisfy({ (available[$0] ?? 0) > 0 }) else {
                throw PatchError("Универсальный режим: одна или несколько выбранных категорий не имеют подтверждённых вызовов.")
            }
            if let updated = startupPlan.updated {
                guard try Data(contentsOf:manifestURL) == manifest else { throw invalid }
                try updated.write(to:manifestURL,options:.atomic)
            }
            if categories.contains(.sdkEmptyMarkers) {
                guard categories == [.sdkEmptyMarkers],changes.isEmpty,startupPlan.updated == nil else {
                    throw PatchError("Экспериментальную очистку SDK запускайте отдельно от других категорий.")
                }
                for entry in markerPlan.entries { invokePlanner.add(before:entry.original,after:nil) }
                markerPlan.audit.removed = try UniversalSDKMarkerPruning.apply(markerPlan)
                markerPlan.audit.utilityRemoved = markerPlan.entries.filter {
                    !UniversalSDKMarkerPruning.isMarker($0.original,owner:$0.owner)
                }.count
            }
            for change in changes {
                guard try String(contentsOf: change.url, encoding: .utf8) == change.before else { throw invalid }
                try change.after.write(to: change.url, atomically: true, encoding: .utf8)
            }
        }
        return .init(sourceSHA256: sha, scannedFiles: scanned, expectedFiles: total,
                     sdkNames: names.sorted(), manifestComponents: components.sorted(),
                     patchableCalls: patchable, reviewCalls: review, changedCalls: apply ? patchable : 0,
                     changedFiles: changes.count + (startupPlan.updated == nil ? 0 : 1) + markerPlan.audit.removed.count, findings: findings, privacy: privacy?.report(),
                     modifications: UniversalModification.allCases.map { category in
                         let count = available[category] ?? 0
                         return .init(category:category,available:count,selected:apply && categories.contains(category),
                                      changed:apply && categories.contains(category) ? count : 0)
                     },removedTelemetrySetup:removedTelemetrySetup,telemetryMethods:methodAudit,startup:startupPlan.audit,sdkDependencies:dependencyAudit,sdkResources:resourceAudit,markerPruning:markerPlan.audit,sdkDEX:dexAudit,sdkMembers:memberAudit,sdkCleanupDecision:cleanupDecision,declarationDelta:apply ? declarationDelta : nil,invokePlan:apply ? invokePlanner.finish() : nil,bodyPlan:apply ? bodyPlanner.finish() : nil)
    }
}
