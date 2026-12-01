import Foundation

/// A fail-closed gate for the existing narrow class cleanup mode.
/// The coordinator never authorizes resource/member removal, nor does
/// passing it replace the final original-Smali/manifest/DEX verification.
public struct UniversalSDKCleanupDecision: Codable, Sendable {
    public var reviewedGroups = 0
    public var blockedGroups = 0
    public var allowedGroups = 0
    public var allowedOwners:[String] = []
    public var resourceEvidence: UniversalSDKResourcePruningAudit? = nil
    public var reasons:[String] = []
    public var lines:[String] {
        ["Единый допуск очистки SDK: проверено групп \(reviewedGroups), заблокировано \(blockedGroups), допущено к повторной проверке \(allowedGroups), классов \(allowedOwners.count)."] +
        reasons.map { "  " + $0 } + (resourceEvidence?.lines ?? []) +
        ["Это предварительный допуск, не разрешение на удаление. Сохраняются повторная проверка оригинального Smali, манифеста, DEX и подписанного APK. Ресурсы и отдельные члены не удаляются этим режимом."]
    }
}

enum UniversalSDKCleanupCoordinator {
    static func evaluate(dependencies:UniversalSDKDependencyAudit,dex:UniversalSDKDEXAudit?,
                         members:UniversalSDKMemberAudit,resources:UniversalSDKResourceAudit?,
                         archiveEligible:Bool,markerOwners:Set<String>,overflow:Bool,resourceEvidence:UniversalSDKResourcePruningAudit? = nil) -> UniversalSDKCleanupDecision {
        var result = UniversalSDKCleanupDecision()
        let batches = dependencies.cleanup?.batches ?? []
        result.reviewedGroups = batches.count
        func block(_ reason:String) { result.reasons.append(reason) }
        result.resourceEvidence = resourceEvidence
        let resourceMode = resourceEvidence?.complete == true &&
            Set(resourceEvidence?.checkedOwners ?? []) == markerOwners &&
            Set(resourceEvidence?.referencedOwners ?? []).isSubset(of:markerOwners)
        if !archiveEligible && !resourceMode { block("Не подтверждён допустимый состав APK и полный анализ ресурсов; очистка недоступна.") }
        if let native = dependencies.nativeDependencies,native.expectedLibraries > 0 {
            block("Нативные библиотеки: "+(native.inventoryComplete ? "ограниченный статический инвентарь собран, но runtime JNI не доказан." : "неполное покрытие ELF/JNI."))
        }
        if overflow { block("Превышен лимит кандидатов.") }
        if dependencies.limited || dependencies.cleanup?.limited != false || dependencies.binary?.complete != true {
            block("Неполный граф классов или бинарное покрытие.")
        }
        if dependencies.dynamicRoots > 0 || dependencies.externalDynamicClasses > 0 || dependencies.nativeMethodRoots > 0 {
            block("Обнаружены динамические или нативные зависимости.")
        }
        if members.limited || members.scannedClasses != dependencies.expectedClasses || members.dynamicClasses > 0 {
            block("Неполный инвентарь членов или динамические API.")
        }
        // Resource audit is diagnostic only. An absent table is expected in
        // the eligible DEX-only archive; any actual resource inventory is
        // incompatible with this narrow mode.
        if let resources,resources.tableIDs > 0 && !resourceMode { block("Таблица ресурсов не прошла отдельный допуск.") }
        guard let dex,dex.complete,dex.scannedClasses == dependencies.expectedClasses,
              let dispatch = dex.dispatch,dispatch.complete,dispatch.dynamicInvokes == 0,
              let access = dispatch.memberAccess,access.complete,
              let watched = dispatch.watchedOwners,let referenced = dispatch.referencedWatchedOwners else {
            block("Не подтверждён полный DEX-анализ вызовов, полей и наследования.")
            result.blockedGroups = result.reviewedGroups
            return result
        }
        if access.unresolvedSuperSites > 0 || access.unresolvedSDKFields > 0 {
            block("Остались неоднозначные обращения к полям SDK или invoke-super.")
        }
        let watchSet = Set(watched),protected = Set(referenced).union(resourceEvidence?.referencedOwners ?? [])
        let expected = Set(batches.flatMap(\.members))
        if watchSet != expected || !Set(referenced).isSubset(of:watchSet) { block("Не совпадают классы, проверенные в разных графах.") }
        if !result.reasons.isEmpty {
            result.blockedGroups = result.reviewedGroups
            return result
        }
        // Match entire groups, never individual classes or truncated
        // diagnostic examples. Avoid expanding the existing allowlist.
        var byMembers:[Set<String>:UniversalSDKDEXAudit.Group] = [:]
        for group in dex.groups {
            let key = Set(group.members)
            guard key.count == group.members.count,byMembers.updateValue(group,forKey:key) == nil else {
                block("Повторная или неоднозначная группа DEX.")
                result.blockedGroups = result.reviewedGroups
                return result
            }
        }
        var allowed = Set<String>(),seen = Set<String>()
        for batch in batches {
            let set = Set(batch.members)
            guard set.count == batch.members.count,seen.isDisjoint(with:set) else {
                block("Пересекающиеся группы очистки.")
                result.allowedGroups = 0; result.blockedGroups = result.reviewedGroups
                return result
            }
            seen.formUnion(set)
            guard !set.isEmpty,set.isSubset(of:markerOwners),set.isDisjoint(with:protected),
                  let group = byMembers[set],group.definitions == set.count,
                  group.crossDEXTypes == 0,group.crossDEXMethods == 0,group.crossDEXFields == 0 else {
                result.blockedGroups += 1; continue
            }
            result.allowedGroups += 1
            allowed.formUnion(set)
        }
        result.allowedOwners = allowed.sorted()
        if result.blockedGroups > 0 { block("Группы с внешними DEX ID, найденными обращениями или неподходящими классами исключены.") }
        return result
    }
}
