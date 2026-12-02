package org.redgreenbox.vkpatch

import org.json.JSONArray
import org.json.JSONObject

/** Transient presentation state only. The Swift pipeline verifies all prerequisites and source digests. */
data class GisOptions(
    val arm64: Boolean = false,
    val dynamic: Boolean = false,
    val native: Set<String> = emptySet(),
    val isolation: Boolean = false,
    val cleanup: Boolean = false,
    val blockStartup: Boolean = false,
    val pruning: Boolean = false,
    val groupPruning: Boolean = false,
    val compactOnly: Boolean = false,
    val membersOnly: Boolean = false
) {
    // Turning off a parent also clears dependent options; a hidden option
    // must not become active again without a fresh explicit selection.
    fun normalized(fixedNative: Boolean, dynamicEligible: Boolean, knownBuild: Boolean): GisOptions {
        if (!arm64) return GisOptions()
        val useDynamic = dynamic && dynamicEligible
        val chosen = if (fixedNative || useDynamic) native else emptySet()
        val music = "zvukFlags" in chosen
        val iso = music && isolation
        val clean = music && cleanup
        val block = iso && clean && knownBuild && !useDynamic && blockStartup
        val prune = block && pruning
        val group = prune && groupPruning
        return copy(dynamic = useDynamic,native = chosen,isolation = iso,cleanup = clean,
            blockStartup = block,pruning = prune,groupPruning = group,
            compactOnly = group && compactOnly && !membersOnly,membersOnly = group && membersOnly)
    }

    fun request(armAllowed: Boolean, nativeAllowed: Boolean, blockAllowed: Boolean, sha: String?): JSONObject {
        val result = JSONObject()
        if (!arm64) return result
        require(armAllowed) { "ARM64-режим недоступен для текущего файла" }
        require(native.isEmpty() || nativeAllowed) { "Выбранные нативные опции больше недоступны" }
        result.put("arm64Only",true)
        val chosen = if (nativeAllowed) native else emptySet()
        result.put("nativeOptionIDs",JSONArray(chosen.sorted()))
        if (dynamic) {
            require(sha != null && chosen.isNotEmpty()) { "Требуется подтверждённый динамический анализ" }
            result.put("dynamicNativeSHA",sha)
        }
        val music = "zvukFlags" in chosen
        val block = music && isolation && cleanup && blockAllowed && blockStartup && !dynamic
        val prune = block && pruning
        val group = prune && groupPruning
        return result.put("musicIsolation",music && isolation)
            .put("musicCleanup",music && cleanup)
            .put("musicBlockStartup",block)
            .put("musicPruning",prune)
            .put("musicGroupPruning",group)
            .put("musicMembersOnly",group && membersOnly)
            .put("musicCompactOnly",group && compactOnly && !membersOnly)
    }
}
