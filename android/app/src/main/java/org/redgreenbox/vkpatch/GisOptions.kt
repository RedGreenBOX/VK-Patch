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
    fun request(armAllowed: Boolean, nativeAllowed: Boolean, blockAllowed: Boolean, sha: String?): JSONObject {
        val result = JSONObject()
        if (!arm64 || !armAllowed) return result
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
