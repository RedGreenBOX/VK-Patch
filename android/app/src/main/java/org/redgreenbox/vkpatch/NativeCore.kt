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

    private fun hosted(request: JSONObject, host: AndroidToolHost): JSONObject {
        val bytes = executeHosted(request.toString().encodeToByteArray(),
            host.configuration().toString().encodeToByteArray(), host)
            ?: error("JNI: отсутствует ответ для операции " + request.optString("operation"))
        return decode(bytes)
    }

    // Exercise the same native request validation and tool callback as real processing.
    // No original APK or persistent signing key is touched.
    internal fun checkHostedBridge(cache: File, files: File): String {
        val folder = java.nio.file.Files.createTempDirectory(cache.toPath(), "host-probe-").toFile()
        try {
            val input = File(folder, "probe.apk")
            java.util.zip.ZipOutputStream(input.outputStream()).use { zip ->
                zip.putNextEntry(java.util.zip.ZipEntry("AndroidManifest.xml"))
                zip.write(byteArrayOf(3, 0, 8, 0, 8, 0, 0, 0))
                zip.closeEntry()
            }
            val host = AndroidToolHost(cache, files) {}
            // Run a real hosted tool call as well as validating the run envelope.
            val diagnostics = hosted(JSONObject().put("version",1).put("operation","diagnose"), host).getJSONArray("checks")
            check((0 until diagnostics.length()).any { i ->
                val item = diagnostics.getJSONObject(i)
                item.optString("id") == "apktool" && item.optString("state") == "passed"
            }) { "JNI: не подтверждён вызов мобильного инструмента" }
            val tools = JSONObject().put("apktool","apktool").put("zipalign","zipalign")
                .put("apksigner","apksigner").put("keytool","keytool")
            val run = JSONObject().put("input",input.canonicalPath)
                .put("output",File(folder,"result.apk").canonicalPath)
                .put("selected",org.json.JSONArray()).put("tools",tools).put("scanWorkers",1)
            val validation = JSONObject().put("version",1).put("operation","validateRun").put("run",run)
            check(hosted(validation, host).optBoolean("validated")) { "Не подтверждён запрос модификации" }
            run.put("output", File(files,"outside.apk").canonicalPath)
            val rejected = runCatching { hosted(validation,host) }.exceptionOrNull()
            check(rejected?.message?.contains("HOST_OUTPUT_PATH") == true) { "Не подтверждён отказ внешнего пути" }
            // An invalid test APK must produce a structured error, not an empty JNI response.
            val invalid = JSONObject().put("version",1).put("operation","run").put("run",
                run.put("output",File(folder,"result.apk").canonicalPath))
            val error = runCatching { hosted(invalid,host) }.exceptionOrNull()
            check(error != null && !error.message.orEmpty().contains("JNI_") &&
                !error.message.orEmpty().contains("HOST_") && !error.message.orEmpty().contains("JNI:")) { "Некорректный APK не обработан ядром" }
            check(!File(folder,"result.apk").exists())
            // Isolate both the APK and the signing directory. The regular
            // pipeline is used, including validation, decoding, patching,
            // signing, alignment and verification.
            val sandbox = File(folder, "isolated-files").apply { check(mkdir()) }
            val fixture = AndroidComponentChecks.hostedFixture(folder)
            val stages = mutableSetOf<Int>()
            val selection = setOf("installedApps")
            val analysis = run(cache, sandbox, fixture, selection, workers = 1) {}
            check(analysis.getJSONObject("summary").optBoolean("canApply")) {
                "Сквозной тест: не подтверждено правило тестового APK"
            }
            // The universal path hashes the source before decoding. Compare
            // the report digest against ART/JCA independently when applicable.
            val binary = run(cache, sandbox, fixture, emptySet(), workers = 1, binaryDEXOnly = true) {}
            val dex = binary.getJSONObject("report").getJSONObject("binaryDEXAudit").getJSONArray("partitions")
            check(dex.length() > 0 && dex.getJSONObject(0).optInt("decodedBodies") > 0 &&
                !binary.getJSONObject("summary").optBoolean("canApply")) {
                "Сквозной тест: не подтверждён бинарный анализ DEX"
            }
            val universal = run(cache, sandbox, fixture, emptySet(), workers = 1, universal = true) {}
            check(universal.getJSONObject("summary").optJSONObject("universal") != null) {
                "Сквозной тест: отсутствует отчёт универсального анализа"
            }
            val universalReport = universal.getJSONObject("report").getJSONObject("universalAds")
            val digest = java.security.MessageDigest.getInstance("SHA-256")
            fixture.inputStream().use { stream ->
                val buffer = ByteArray(65536)
                while (true) {
                    val count = stream.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            val expected = digest.digest().joinToString("") { "%02x".format(java.util.Locale.ROOT, it.toInt() and 255) }
            check(universalReport.getString("sourceSHA256") == expected) { "SHA-256 Swift/JCA не совпадает" }
            val candidate = File(folder, "verified.apk")
            val modified = run(cache, sandbox, fixture, selection, output = candidate, workers = 1) {
                if (it.optString("kind") == "stage") stages += it.optInt("step")
            }
            check(modified.getJSONObject("summary").optBoolean("canPublish") && candidate.isFile) {
                "Сквозной тест: не получен проверенный APK"
            }
            // Core progress indices are zero-based; completion is the verified response.
            check((0..7).all { it in stages }) { "Сквозной тест: отсутствуют этапы обработки: " + ((0..7).toSet() - stages).sorted() }
            AndroidComponentChecks.hostedFixtureResult(candidate, folder)
            return "JNI: проверены запросы, отказ внешнего пути и полный цикл тестового APK — анализ, DEX, подпись, CRC и результат."
        } finally { folder.deleteRecursively() }
    }

    fun verifyArchive(cache: File, files: File, input: File, onProgress: (JSONObject) -> Unit): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val host = AndroidToolHost(cache, files, onProgress)
        val request = JSONObject().put("version", 1).put("operation", "archiveCheck").put("input", input.absolutePath)
        return hosted(request, host)
    }

    fun diagnose(cache: File, files: File): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val host = AndroidToolHost(cache, files) {}
        val request = JSONObject().put("version", 1).put("operation", "diagnose")
        return hosted(request, host)
    }

    fun run(cache: File, files: File, input: File, selected: Set<String>, output: File? = null,
            workers: Int = 2, compatibleOnly: Boolean = false, universal: Boolean = false,
            categories: Set<String> = emptySet(), approvedSHA: String? = null, advanced: JSONObject? = null,
            binaryDEXOnly: Boolean = false, partialRules: Boolean = false, onProgress: (JSONObject) -> Unit): JSONObject {
        check(apiVersion() == 1) { "Несовместимая версия ядра" }
        val host = AndroidToolHost(cache, files, onProgress)
        val tools = JSONObject().put("apktool", "apktool").put("zipalign", "zipalign")
            .put("apksigner", "apksigner").put("keytool", "keytool")
        val run = JSONObject().put("input", input.canonicalPath).put("selected", org.json.JSONArray(if (universal) emptyList<String>() else selected.sorted()))
            .put("tools", tools).put("scanWorkers", workers.coerceIn(1,AndroidWorkerPolicy.MAX_WORKERS)).put("compatibleOnly", compatibleOnly)
        if (binaryDEXOnly) run.put("binaryDEXOnly", true)
        if (partialRules) run.put("partialRules", true)
        output?.let { run.put("output", it.canonicalPath) }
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
        return hosted(request, host)
    }

    private fun decode(bytes: ByteArray): JSONObject {
        val response = JSONObject(bytes.decodeToString())
        check(response.getInt("version") == 1) { "Несовместимый ответ ядра" }
        check(response.getBoolean("ok")) {
            listOf(response.optString("code").takeIf { it.isNotBlank() },
                response.optString("error", "Ошибка ядра")).filterNotNull().joinToString(": ")
        }
        return response
    }
}
