import Foundation

/// Coverage of the available *static* native indexes, never proof that
/// native code cannot access Java classes. Keep unsupported ABI and partial
/// ELF inventories explicit. Full JNI owner sets, not presentation samples,
/// supply conservative roots to the existing SDK graph.
public struct UniversalSDKNativeDependencyAudit: Codable, Sendable {
    public var expectedLibraries = 0
    public var arm64Libraries = 0
    public var otherLibraries = 0
    public var parsedARM64 = 0
    public var indexedARM64 = 0
    public var stringScanned = 0
    public var jniDeclarationCount = 0
    public var exportRoots:[String] = []
    public var registrationRoots:[String] = []
    public var literalRoots = 0
    public var missingLibraries:[String] = []
    public var reasons:[String] = []
    public var inventoryComplete = false
    public var lines:[String] {
        var result = [
            "Нативные зависимости SDK: ELF ARM64 \(parsedARM64)/\(arm64Libraries), индекс JNI \(indexedARM64)/\(arm64Libraries), других ABI \(otherLibraries), строки \(stringScanned)/\(expectedLibraries).",
            "JNI: объявлений \(jniDeclarationCount), корней SDK export \(exportRoots.count), table-кандидатов \(registrationRoots.count), строковых корней \(literalRoots).",
            "Покрытие доступного статического индекса: " + (inventoryComplete ? "подтверждено" : "неполное") + "."
        ]
        result += reasons
        result += missingLibraries.prefix(16).map { "  Неполный ELF/JNI: "+$0 }
        if expectedLibraries > 0 {
            result.append("Динамический JNI, скрытые вызовы, вычисляемые имена и загрузка библиотек не доказаны; физическое удаление в APK с native заблокировано.")
        }
        return result
    }
}
enum UniversalSDKNativeDependencies {
    static func evaluate(archive:APKArchive,elf:UniversalNativeAudit?,binary:UniversalSDKBinaryScan?,
                         definitions:Set<String>,expectedClasses:Int) -> UniversalSDKNativeDependencyAudit {
        var out = UniversalSDKNativeDependencyAudit()
        let paths = Set(archive.entries.keys.filter { $0.hasPrefix("lib/") && $0.hasSuffix(".so") })
        let arm = Set(paths.filter { $0.hasPrefix("lib/arm64-v8a/") })
        out.expectedLibraries = paths.count
        out.arm64Libraries = arm.count; out.otherLibraries = paths.count-arm.count
        out.stringScanned = binary?.audit.nativeScanned ?? 0
        out.literalRoots = (binary?.nativeRoots ?? []).intersection(definitions).count
        if paths.isEmpty {
            out.inventoryComplete = true
            return out
        }
        if out.otherLibraries > 0 { out.reasons.append("ELF-анализ других ABI отсутствует.") }
        guard let elf else {
            out.reasons.append("ELF-отчёт отсутствует.")
            out.missingLibraries = Array(paths.sorted().prefix(128))
            return out
        }
        var parsed = Set<String>(),indexed = Set<String>(),seen = Set<String>(),duplicates = false
        for library in elf.libraries {
            guard arm.contains(library.path),seen.insert(library.path).inserted else { duplicates = true; continue }
            guard library.error == nil else { continue }
            parsed.insert(library.path)
            guard let symbols = library.exportSymbols,library.exportSymbolsLimited == false,
                  symbols.count == library.jniExports,
                  let links = library.links,links.sectionsValidated,links.codeScanned,
                  !links.registrationLimited,links.registrationCandidates == links.registrations.count else { continue }
            indexed.insert(library.path)
        }
        out.parsedARM64 = parsed.count; out.indexedARM64 = indexed.count
        out.missingLibraries = Array(paths.subtracting(indexed).sorted().prefix(128))
        if duplicates || elf.expectedARM64 != arm.count || !elf.skipped.isEmpty || indexed != arm {
            out.reasons.append("Не совпадают ELF-инвентарь, экспортные символы или покрытие таблиц регистрации.")
        }
        if binary?.audit.nativeExpected != paths.count || out.stringScanned != paths.count || binary?.audit.complete != true {
            out.reasons.append("Неполное строковое покрытие бинарных файлов.")
        }
        guard let bridge = elf.bridge else {
            out.reasons.append("Отсутствует индекс JNI ↔ Smali.")
            return out
        }
        out.jniDeclarationCount = bridge.declarations
        out.exportRoots = Set(bridge.exportOwners ?? []).intersection(definitions).sorted()
        out.registrationRoots = Set(bridge.registrationOwners ?? []).intersection(definitions).sorted()
        let bridgeComplete = bridge.scannedClasses == expectedClasses && !bridge.declarationLimited &&
            bridge.skippedDeclarations == 0 && bridge.indexedDeclarations == bridge.declarations &&
            bridge.librariesIndexed == arm.count && bridge.incompleteLibraries == 0 &&
            bridge.exportOwners != nil && bridge.registrationOwners != nil
        if !bridgeComplete { out.reasons.append("Неполное сопоставление объявлений JNI.") }
        if bridge.unmatchedNativeEntries > 0 { out.reasons.append("Нативных записей без совпадения: \(bridge.unmatchedNativeEntries).") }
        out.inventoryComplete = out.reasons.isEmpty
        return out
    }
}
