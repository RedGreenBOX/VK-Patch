package org.redgreenbox.vkpatch

import org.json.JSONObject
import java.io.File

/** All patch definitions and APK parsing live in the Swift library. */
object NativeCore {
    init { System.loadLibrary("vkpatch_jni") }
    external fun apiVersion(): Int
    private external fun read(request: ByteArray, directory: ByteArray): ByteArray?
    private external fun executeHosted(request: ByteArray, configuration: ByteArray, handler: AndroidToolHost): ByteArray?

    fun request(cache: File, operation: String, input: File? = null, selection: JSONObject? = null): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val request = JSONObject().put("version", 1).put("operation", operation)
        input?.let { request.put("input", it.absolutePath) }
        selection?.let { request.put("selection", it) }
        val bytes = read(request.toString().encodeToByteArray(), cache.absolutePath.encodeToByteArray())
            ?: error("Ядро не вернуло ответ")
        return decode(bytes)
    }

    fun parseAndroidRelease(cache: File, metadata: String): JSONObject {
        check(apiVersion() == 1)
        val request = JSONObject().put("version",1).put("operation","androidRelease").put("releaseMetadata",metadata)
        val bytes = read(request.toString().encodeToByteArray(),cache.absolutePath.encodeToByteArray())
            ?: error("Не удалось прочитать метаданные релиза")
        return decode(bytes).getJSONObject("release")
    }

    fun verifyArchive(cache: File, files: File, input: File, onProgress: (JSONObject) -> Unit): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val host = AndroidToolHost(cache, files, onProgress)
        val request = JSONObject().put("version", 1).put("operation", "archiveCheck").put("input", input.absolutePath)
        val bytes = executeHosted(request.toString().encodeToByteArray(), host.configuration().toString().encodeToByteArray(), host)
            ?: error("Ядро не вернуло ответ")
        return decode(bytes)
    }

    fun diagnose(cache: File, files: File): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val host = AndroidToolHost(cache, files) {}
        val request = JSONObject().put("version", 1).put("operation", "diagnose")
        val bytes = executeHosted(request.toString().encodeToByteArray(), host.configuration().toString().encodeToByteArray(), host)
            ?: error("Ядро не вернуло ответ")
        return decode(bytes)
    }

    fun run(cache: File, files: File, input: File, selected: Set<String>, output: File? = null,
            workers: Int = 2, compatibleOnly: Boolean = false, universal: Boolean = false,
            categories: Set<String> = emptySet(), approvedSHA: String? = null, advanced: JSONObject? = null,
            onProgress: (JSONObject) -> Unit): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val host = AndroidToolHost(cache, files, onProgress)
        val tools = JSONObject().put("apktool", "apktool").put("zipalign", "zipalign")
            .put("apksigner", "apksigner").put("keytool", "keytool")
        val run = JSONObject().put("input", input.absolutePath).put("selected", org.json.JSONArray(if (universal) emptyList<String>() else selected.sorted()))
            .put("tools", tools).put("scanWorkers", workers.coerceIn(1,AndroidWorkerPolicy.MAX_WORKERS)).put("compatibleOnly", compatibleOnly)
        output?.let { run.put("output", it.absolutePath) }
        if (universal) {
            run.put("universalAds", true).put("universalCategories", org.json.JSONArray(categories.sorted()))
            if (output != null) run.put("approvedAdSHA", requireNotNull(approvedSHA))
        }
        if (output != null && !universal && advanced != null) {
            for (key in listOf("arm64Only","nativeOptionIDs","dynamicNativeSHA","musicCleanup","musicIsolation",
                "musicBlockStartup","musicPruning","musicGroupPruning","musicCompactOnly","musicMembersOnly")) {
                if (advanced.has(key)) run.put(key,advanced.get(key))
            }
        }
        val request = JSONObject().put("version", 1).put("operation", "run").put("run", run)
        val bytes = executeHosted(request.toString().encodeToByteArray(), host.configuration().toString().encodeToByteArray(), host)
            ?: error("Ядро не вернуло ответ")
        return decode(bytes)
    }

    private fun decode(bytes: ByteArray): JSONObject {
        val response = JSONObject(bytes.decodeToString())
        check(response.getInt("version") == 1) { "Несовместимый ответ ядра" }
        check(response.getBoolean("ok")) { response.optString("error", "Ошибка ядра") }
        return response
    }
}
