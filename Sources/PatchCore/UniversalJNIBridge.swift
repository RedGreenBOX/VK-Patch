import Foundation

public struct UniversalJNIBridgeAudit: Codable, Sendable {
    public struct Declaration: Codable, Sendable, Hashable {
        public let owner: String
        public let name: String
        public let descriptor: String
        public let file: String
        public let line: Int
        public var target: String { owner + "->" + name + descriptor }
    }
    public struct Match: Codable, Sendable {
        public let library: String
        public let functionVA: UInt64
        public let basis: String
        public let symbol: String
        public let declarationCount: Int
        public let declarations: [Declaration]
    }
    public let scannedClasses: Int
    public let declarations: Int
    public let indexedDeclarations: Int
    public let skippedDeclarations: Int
    public let declarationLimited: Bool
    public let librariesIndexed: Int
    public let incompleteLibraries: Int
    public let exportMatches: Int
    public let tableMatches: Int
    public let ambiguousMatches: Int
    public let unmatchedNativeEntries: Int
    public let competingDeclarations: Int
    public let matchedDeclarations: Int
    public let matches: [Match]
    public var exportOwners: [String]? = nil
    public var registrationOwners: [String]? = nil
    public var lines: [String] {
        var result = ["JNI ↔ Smali: \(indexedDeclarations)/\(declarations) объявлений в \(scannedClasses) классах; пропущено \(skippedDeclarations).",
                      "Совпадения экспортов: \(exportMatches), таблиц: \(tableMatches), неоднозначных записей: \(ambiguousMatches), без совпадения: \(unmatchedNativeEntries).",
                      "Библиотеки с индексом: \(librariesIndexed), с неполным покрытием: \(incompleteLibraries); примеров \(matches.count)."]
        result.append("  Объявлений с совпадениями: \(matchedDeclarations); с несколькими нативными записями: \(competingDeclarations).")
        if declarationLimited { result.append("  Лимит объявлений: сопоставление отключено, чтобы не скрывать неоднозначность.") }
        result.append("  Экспорт JNI — совпадение имени по соглашению JNI, не факт загрузки библиотеки. Таблица — только имя и дескриптор; класс регистрации не установлен.")
        for match in matches.prefix(32) {
            let names = match.declarations.prefix(3).map(\.target).joined(separator:"; ")
            result.append("  " + match.library + " VA 0x" + String(match.functionVA,radix:16) + " " + match.basis + " → " + names + " (\(match.declarationCount) объявлений)")
        }
        return result
    }
}

/// Correlates original decoded DEX declarations with ELF symbol names.
/// Dynamic registration candidates lack the jclass argument and are never
/// promoted to owner-resolved bindings. No native or Smali code is modified.
enum UniversalJNIBridge {
    static let maxDeclarations = 30_000
    static let maxMatches = 512
    static let maxExamplesPerMatch = 8

    // JNI escaping is defined on UTF-16 code units, not Swift Characters.
    // Avoid constructing aliases for unsupported/non-ASCII DEX descriptors;
    // the skipped count makes that limitation explicit.
    static func mangle(_ text: String) -> String {
        var result = ""
        for unit in text.utf16 {
            switch unit {
            case 65...90, 97...122, 48...57: result.append(Character(UnicodeScalar(unit)!))
            case 47: result += "_"
            case 95: result += "_1"
            case 59: result += "_2"
            case 91: result += "_3"
            default:
                let hex = String(unit,radix:16)
                result += "_0" + String(repeating:"0",count:4-hex.count) + hex
            }
        }
        return result
    }
    static func names(_ declaration: UniversalJNIBridgeAudit.Declaration) -> (short:String,long:String)? {
        let owner = declaration.owner
        guard owner.hasPrefix("L"), owner.hasSuffix(";"), owner.count >= 3,
              owner.utf8.count <= 512,
              UniversalNativeJNI.methodSignature("(" + owner + ")V"),
              UniversalNativeJNI.methodName(declaration.name),
              UniversalNativeJNI.methodSignature(declaration.descriptor),
              let close = declaration.descriptor.firstIndex(of:")") else { return nil }
        let params = String(declaration.descriptor[declaration.descriptor.index(after:declaration.descriptor.startIndex)..<close])
        let short = "Java_" + mangle(String(owner.dropFirst().dropLast())) + "_" + mangle(declaration.name)
        return (short,short + "__" + mangle(params))
    }

    struct Index {
        private var entries: [UniversalJNIBridgeAudit.Declaration] = []
        private(set) var scannedClasses = 0
        private(set) var declarations = 0
        private(set) var skipped = 0
        private(set) var limited = false

        mutating func collect(_ source: String, owner: String, file: String) {
            scannedClasses += 1
            guard source.contains("native") else { return }
            for (i,raw) in source.split(separator:"\n",omittingEmptySubsequences:false).enumerated() {
                let text = raw.trimmingCharacters(in:.whitespacesAndNewlines)
                guard text.hasPrefix(".method ") || text.hasPrefix(".method\t") else { continue }
                let words = text.split(whereSeparator:\.isWhitespace)
                guard words.dropLast().contains("native") else { continue }
                declarations += 1
                guard !limited, let token = words.last, let paren = token.firstIndex(of:"(") else {
                    skipped += 1; continue
                }
                let name = String(token[..<paren]), signature = String(token[paren...])
                let item = UniversalJNIBridgeAudit.Declaration(owner:owner,name:name,descriptor:signature,file:file,line:i+1)
                guard UniversalJNIBridge.names(item) != nil else { skipped += 1; continue }
                if entries.count >= UniversalJNIBridge.maxDeclarations {
                    limited = true
                    skipped += entries.count+1
                    entries.removeAll()
                    continue
                }
                entries.append(item)
            }
        }

        func correlate(_ audit: UniversalNativeAudit) -> UniversalJNIBridgeAudit {
            typealias Declaration = UniversalJNIBridgeAudit.Declaration
            var exports: [String:[Int]] = [:], tables: [String:[Int]] = [:]
            if !limited {
                for (i,item) in entries.enumerated() {
                    guard let names = UniversalJNIBridge.names(item) else { continue }
                    exports[names.short,default:[]].append(i)
                    exports[names.long,default:[]].append(i)
                    tables[item.name+item.descriptor,default:[]].append(i)
                }
            }
            // Every match is a relation, not a chosen binding. Counts are per
            // native entry; duplicate symbols or candidate tables across .so
            // files remain distinct. A singleton table still has unknown owner.
            var matches: [UniversalJNIBridgeAudit.Match] = []
            var exportCount = 0, tableCount = 0, ambiguous = 0, unmatched = 0
            var indexed = 0, incomplete = audit.skipped.count
            var exportHits: [String:Int] = [:], tableHits: [String:Int] = [:]
            func emit(_ library: String,_ va: UInt64,_ basis: String,_ symbol: String,_ ids: [Int]) {
                guard !ids.isEmpty else { unmatched += 1; return }
                if basis == "JNI export" { exportCount += 1 } else { tableCount += 1 }
                if ids.count > 1 { ambiguous += 1 }
                // Aggregate matching relations by key, not by Cartesian product
                // of every matching native entry and declaration.
                if basis == "JNI export" { exportHits[symbol,default:0] += 1 }
                else { tableHits[symbol,default:0] += 1 }
                if matches.count < UniversalJNIBridge.maxMatches {
                    let samples: [Declaration] = ids.prefix(UniversalJNIBridge.maxExamplesPerMatch).map { entries[$0] }
                    matches.append(.init(library:library,functionVA:va,basis:basis,symbol:symbol,
                                         declarationCount:ids.count,declarations:samples))
                }
            }
            for library in audit.libraries.sorted(by:{ $0.path < $1.path }) {
                guard library.error == nil, let native = library.exportSymbols else { incomplete += 1; continue }
                indexed += 1
                if library.exportSymbolsLimited == true || library.links?.sectionsValidated != true ||
                    library.links?.registrationLimited == true { incomplete += 1 }
                guard !limited else { continue }
                for symbol in native where symbol.name.hasPrefix("Java_") {
                    emit(library.path,symbol.functionVA,"JNI export",symbol.name,exports[symbol.name] ?? [])
                }
                for table in library.links?.registrations ?? [] {
                    let key = table.name+table.signature
                    emit(library.path,table.functionVA,"JNI table (owner unknown)",key,tables[key] ?? [])
                }
            }
            var matched = 0, competing = 0
            var exportOwners = Set<String>(), registrationOwners = Set<String>()
            for item in entries {
                guard let names = UniversalJNIBridge.names(item) else { continue }
                let exportCount = (exportHits[names.short] ?? 0)+(exportHits[names.long] ?? 0)
                let tableCount = tableHits[item.name+item.descriptor] ?? 0
                if exportCount > 0 { exportOwners.insert(item.owner) }
                if tableCount > 0 { registrationOwners.insert(item.owner) }
                let count = exportCount+tableCount
                if count > 0 { matched += 1 }
                if count > 1 { competing += 1 }
            }
            // Report ambiguity due to competing native entries separately
            // from ambiguity due to overload/class matches (different units).
            return .init(scannedClasses:scannedClasses,declarations:declarations,indexedDeclarations:entries.count,
                         skippedDeclarations:skipped,declarationLimited:limited,librariesIndexed:indexed,
                         incompleteLibraries:incomplete,exportMatches:exportCount,tableMatches:tableCount,
                         ambiguousMatches:ambiguous,unmatchedNativeEntries:unmatched,
                         competingDeclarations:competing,matchedDeclarations:matched,matches:matches,
                         exportOwners:limited ? nil : exportOwners.sorted(),registrationOwners:limited ? nil : registrationOwners.sorted())
        }
    }
}
