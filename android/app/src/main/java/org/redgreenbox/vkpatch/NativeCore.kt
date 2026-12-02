package org.redgreenbox.vkpatch

import org.json.JSONObject
import java.io.File

/** All patch definitions and APK parsing live in the Swift library. */
object NativeCore {
    init { System.loadLibrary("vkpatch_jni") }
    external fun apiVersion(): Int
    private external fun read(request: ByteArray, directory: ByteArray): ByteArray?

    fun request(cache: File, operation: String, input: File? = null, selection: JSONObject? = null): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val request = JSONObject().put("version", 1).put("operation", operation)
        input?.let { request.put("input", it.absolutePath) }
        selection?.let { request.put("selection", it) }
        val bytes = read(request.toString().encodeToByteArray(), cache.absolutePath.encodeToByteArray())
            ?: error("Ядро не вернуло ответ")
        val response = JSONObject(bytes.decodeToString())
        check(response.getInt("version") == 1) { "Несовместимый ответ ядра" }
        check(response.getBoolean("ok")) { response.optString("error", "Ошибка ядра") }
        return response
    }
}
