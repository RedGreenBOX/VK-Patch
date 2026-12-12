package org.redgreenbox.vkpatch

import android.app.Application
import android.content.ClipData
import android.content.ClipboardManager
import android.os.SystemClock
import android.app.ActivityManager
import android.content.Context
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.core.graphics.drawable.toBitmap
import android.util.Base64
import org.json.JSONArray
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import android.provider.OpenableColumns
import androidx.compose.runtime.*
import androidx.compose.runtime.snapshots.Snapshot
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import org.json.JSONObject
import java.io.File
import java.util.UUID

data class Rule(val id: String, val title: String, val detail: String)
data class Profile(val id: String, val title: String, val rules: List<Rule>,
                   val recommended: Set<String>, val compatible: Set<String>)
data class Source(val name: String, val identity: JSONObject, val icon: Bitmap? = null,
                  val knownBuild: Boolean = false, val canRemoveARM32: Boolean = false,
                  val supportedNative: Boolean = false, val profile: Profile? = null)
data class ToolStatus(val id: String, val title: String, val state: String, val detail: String)

class StudioModel(app: Application) : AndroidViewModel(app) {
    private val cache = app.cacheDir.canonicalFile
    val installedBuild: Long = app.packageManager.getPackageInfo(app.packageName, 0).longVersionCode
    private val prefs = app.getSharedPreferences("studio", 0)
    var appearance by mutableStateOf(prefs.getString("appearance", "system") ?: "system")
        private set
    var source by mutableStateOf<Source?>(null)
        private set
    var profiles by mutableStateOf<List<Profile>>(emptyList())
        private set
    var selected by mutableStateOf<Set<String>>(emptySet())
        private set
    var busy by mutableStateOf(false)
        private set
    var ready by mutableStateOf(false)
        private set
    private val journalEntries = mutableStateListOf<JournalEntry>()
    private var nextJournalId = 0L
    private val journalClock = DateTimeFormatter.ofPattern("HH:mm:ss")
    val journal: List<JournalEntry> get() = journalEntries
    var error by mutableStateOf<String?>(null)
        private set
    var report by mutableStateOf<JSONObject?>(null)
        private set
    var reportSummary by mutableStateOf<JSONObject?>(null)
        private set
    var promptSave by mutableStateOf(prefs.getBoolean("promptSave",true))
        private set
    var compatibleByDefault by mutableStateOf(prefs.getBoolean("compatibleByDefault",false))
        private set
    var savePrompt by mutableStateOf(false)
        private set
    fun consumeSavePrompt() { savePrompt = false }
    fun setProcessingPreference(key: String,value: Boolean) {
        if (locked) return
        when (key) {
            "promptSave" -> promptSave = value
            "compatibleByDefault" -> compatibleByDefault = value
            else -> return
        }
        prefs.edit().putBoolean(key,value).apply()
    }
    val cpuCount = Runtime.getRuntime().availableProcessors().coerceAtLeast(1)
    private val memoryManager = app.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
    private fun memoryInfo() = ActivityManager.MemoryInfo().also { memoryManager.getMemoryInfo(it) }
    val memoryBytes = memoryInfo().totalMem
    val normalHeapMiB get() = memoryManager.memoryClass
    val largeHeapMiB get() = memoryManager.largeMemoryClass
    val maxWorkers = AndroidWorkerPolicy.scanLimit(cpuCount, memoryBytes)
    val heapBytes get() = Runtime.getRuntime().maxMemory()
    var workers by mutableIntStateOf(prefs.getInt("workers",0).let { if (it == 0) 0 else it.coerceIn(1, maxWorkers) })
        private set
    val effectiveWorkers get() = AndroidWorkerPolicy.requestedLimit(workers, cpuCount, memoryBytes)
    var checks by mutableStateOf<List<ToolStatus>>(emptyList())
        private set
    var checkingTools by mutableStateOf(false)
        private set
    var toolCheckError by mutableStateOf<String?>(null)
        private set
    val retryCompatibleCount get() = reportSummary?.optJSONArray("compatiblePatches")?.length() ?: 0
    val canModifyCompatible get() = !universalMode && canModify && report != null &&
        ModificationPolicy.canRetryCompatible(
            hasAppliedPatches = (report?.optJSONArray("appliedPatches")?.length() ?: 0) > 0,
            canApply = reportSummary?.optBoolean("canApply", true) != false,
            canPublish = reportSummary?.optBoolean("canPublish", true) != false,
            compatibleCount = retryCompatibleCount,
            skippedFiles = report?.optInt("skippedFiles", -1) ?: -1
        )
    var scanned by mutableStateOf<Int?>(null)
        private set
    var matches by mutableStateOf<Int?>(null)
        private set
    var activity by mutableStateOf("")
        private set
    var startedAt by mutableStateOf<Long?>(null)
        private set
    var endedAt by mutableStateOf<Long?>(null)
        private set
    private fun resetProgress() {
        step = 0; total = 0; scanned = null; matches = null
        activity = ""; startedAt = null; endedAt = null
    }
    var step by mutableIntStateOf(0)
        private set
    var total by mutableIntStateOf(0)
        private set
    var status by mutableStateOf("")
        private set
    var universalMode by mutableStateOf(false)
        private set
    var universalCategories by mutableStateOf<Set<String>>(emptySet())
        private set
    val canUseUniversal get() = source?.identity?.optBoolean("isSplit",true) == false && isSingleApk
    val universalSummary get() = reportSummary?.optJSONObject("universal")
    private val availableUniversal: Set<String> get() {
        val categories = universalSummary?.optJSONArray("categories") ?: return emptySet()
        return (0 until categories.length()).mapNotNull { i ->
            categories.getJSONObject(i).takeIf { it.optInt("available") > 0 }?.getString("id")
        }.toSet()
    }
    private val approvedUniversalSHA: String? get() =
        universalSummary?.takeIf { report?.optBoolean("analysisOnly") == true }
            ?.optString("approvedSHA","")?.takeIf { it.matches(Regex("[0-9a-fA-F]{64}")) }
    var gisOptions by mutableStateOf(GisOptions())
        private set
    val isGis get() = !universalMode && profile?.id == "ru.dublgis.dgismobile" && isSingleApk
    val gisDynamicSHA get() = reportSummary?.takeIf { report?.optBoolean("analysisOnly") == true }
        ?.optString("gisDynamicSHA","")?.takeIf { it.matches(Regex("[0-9a-fA-F]{64}")) }
    val gisFixed get() = source?.let { it.knownBuild || it.supportedNative } == true
    val gisCanUseARM64 get() = isGis && source?.canRemoveARM32 == true && (gisFixed || gisDynamicSHA != null)
    val gisCanUseNative get() = gisCanUseARM64 && gisOptions.arm64 && (source?.supportedNative == true || (gisOptions.dynamic && gisDynamicSHA != null))
    val gisCanBlockStartup get() = gisCanUseNative && source?.knownBuild == true && !gisOptions.dynamic &&
        "zvukFlags" in gisOptions.native && gisOptions.cleanup && gisOptions.isolation
    fun updateGisOptions(value: GisOptions) {
        if (locked || !isGis) return
        gisOptions = value.normalized(source?.supportedNative == true,gisDynamicSHA != null,source?.knownBuild == true)
        discardOutput()
        if (report?.optBoolean("analysisOnly") != true) {
            report = null; reportSummary = null; resetProgress(); status = ""
        }
    }
    val canAnalyzeDEX get() = ready && !locked && canUseUniversal && imported?.extension == "apk"
    val canAnalyze get() = ready && !locked && (if (universalMode) canUseUniversal else profile != null && selected.isNotEmpty())
    val canModify get() = canAnalyze && (!universalMode || (approvedUniversalSHA != null &&
        universalCategories.isNotEmpty() && availableUniversal.containsAll(universalCategories))) &&
        (!isGis || !gisOptions.arm64 || (gisCanUseARM64 &&
            (if (gisOptions.dynamic) gisDynamicSHA != null && gisOptions.native.isNotEmpty() else gisFixed)))
    fun updateUniversalMode(enabled: Boolean) {
        if (locked || (enabled && !canUseUniversal) || (!enabled && profile == null)) return
        universalMode = enabled
        gisOptions = GisOptions()
        universalCategories = emptySet()
        discardOutput()
        report = null; reportSummary = null; resetProgress(); status = ""
    }
    fun toggleUniversal(id: String) {
        if (locked || !universalMode || report?.optBoolean("analysisOnly") != true || id !in availableUniversal) return
        universalCategories = if (id in universalCategories) universalCategories - id
            else if (id == "sdkEmptyMarkers") setOf(id)
            else (universalCategories - "sdkEmptyMarkers") + id
    }
    var followJournal by mutableStateOf(prefs.getBoolean("followJournal", true))
        private set
    var animateJournal by mutableStateOf(prefs.getBoolean("animateJournal", true))
        private set
    var journalTimestamps by mutableStateOf(prefs.getBoolean("journalTimestamps", true))
        private set
    var selectionBusy by mutableStateOf(false)
        private set
    val locked get() = busy || selectionBusy
    private var imported: File? = null
    private val isSingleApk get() = imported?.let { it.extension == "apk" || it.name.endsWith(".apk.zip") } == true
    private val outputExtension get() = if (imported?.extension == "apks") "apks" else "apk"
    private var sourceUri: Uri? = null
    private var output by mutableStateOf<File?>(null)
    val hasOutput get() = output != null
    private var outputSaved by mutableStateOf(false)
    val hasUnsavedOutput get() = hasOutput && !outputSaved
    val outputName: String get() {
        val name = source?.name
        val stem = if (name?.endsWith(".apk.zip", ignoreCase = true) == true) name.dropLast(8) else name?.substringBeforeLast('.')
        val safeStem = stem?.take(100)?.replace(Regex("[^\\p{L}\\p{N}._-]"), "_")?.ifBlank { "VK-Patch" } ?: "VK-Patch"
        return "$safeStem-patched.$outputExtension"
    }
    private fun discardOutput() {
        savePrompt = false
        outputSaved = false
        output?.delete()
        output = null
    }
    val profile: Profile? get() = source?.let { apk ->
        if (apk.identity.optBoolean("isSplit")) null
        else apk.profile ?: profiles.firstOrNull { it.id == apk.identity.optString("package") }
    }

    init { loadCatalog() }
    fun updateAppearance(value: String) {
        appearance = value
        prefs.edit().putString("appearance", value).apply()
    }
    private data class TimedCoreEvent(val event: JSONObject, val timestamp: String)
    private fun log(message: String, level: JournalLevel = JournalLevel.INFO,
                    time: String = LocalTime.now().format(journalClock)) {
        journalEntries.addAll(JournalPolicy.lines(message).map {
            JournalEntry(nextJournalId++, time, it, JournalPolicy.classify(it, level))
        })
    }
    fun setJournalOption(key: String, value: Boolean) {
        when (key) {
            "followJournal" -> followJournal = value
            "animateJournal" -> animateJournal = value
            "journalTimestamps" -> journalTimestamps = value
            else -> return
        }
        prefs.edit().putBoolean(key, value).apply()
    }
    fun updateWorkers(value: Int) {
        if (locked || value !in 0..maxWorkers) return
        workers = value
        prefs.edit().putInt("workers",value).apply()
    }
    fun resetPreferences() {
        if (locked) return
        updateWorkers(0)
        setProcessingPreference("promptSave",true)
        setProcessingPreference("compatibleByDefault",false)
        updateAppearance("system")
        for (key in listOf("followJournal", "animateJournal", "journalTimestamps")) setJournalOption(key, true)
        prefs.edit().remove("journalFontSize").apply()
    }
    fun diagnoseTools() {
        if (locked || !ready) return
        busy = true
        checkingTools = true
        checks = emptyList()
        toolCheckError = null
        viewModelScope.launch {
            try {
                checks = withContext(Dispatchers.IO) {
                    fun probe(id: String, title: String, action: () -> String): ToolStatus = try {
                        ToolStatus(id, title, "passed", action())
                    } catch (e: Exception) {
                        if (e is CancellationException) throw e
                        ToolStatus(id, title, "failed", e.localizedMessage ?: e.javaClass.simpleName)
                    } catch (e: LinkageError) {
                        ToolStatus(id, title, "failed", e.message ?: "Ошибка загрузки компонента")
                    }
                    listOf(
                        probe("core", "Swift / JNI") {
                            check(NativeCore.apiVersion() == 1)
                            val count = NativeCore.request(cache, "profiles").getJSONArray("profiles").length()
                            check(count > 0)
                            "C ABI v1, каталог профилей: $count. " + NativeCore.checkHostedBridge(cache, getApplication<Application>().filesDir)
                        },
                        probe("art", "Android ART / JCA") { AndroidComponentChecks.checkJavaRuntime() },
                        probe("dex", "Smali / Baksmali / dexlib2") { AndroidComponentChecks.checkDex(cache) },
                        probe("archive", "ZIP / CRC / APKS") { AndroidComponentChecks.checkArchive(cache) },
                        probe("align", "Встроенный Zipalign") { AndroidComponentChecks.checkZipalign(cache) },
                        probe("keys", "RSA / PKCS12 / Bouncy Castle") { AndroidComponentChecks.checkKeys(cache) },
                        probe("signer", "Google apksig") { AndroidComponentChecks.checkSigner(cache) }
                    ) + run {
                        val item = NativeCore.request(cache, "gpuCheck").getJSONArray("checks").getJSONObject(0)
                        ToolStatus(item.getString("id"), item.getString("title"),
                            if (item.getString("state") == "notChecked") "notRequired" else item.getString("state"),
                            item.getString("detail"))
                    }
                }
                log("Проверка компонентов завершена.")
            } catch (e: LinkageError) {
                toolCheckError = e.message ?: "Не удалось подключить ядро"
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                toolCheckError = e.localizedMessage ?: "Ошибка проверки"
            } finally { checkingTools = false; busy = false }
        }
    }
    fun cleanWorkspaces() {
        if (locked || !ready) return
        busy = true
        viewModelScope.launch {
            try {
                val result = withContext(Dispatchers.IO) { NativeCore.request(cache, "cleanup").getJSONObject("cleanup") }
                log("Удалено: " + result.getInt("removed") + " · Ошибок: " + result.getInt("failed"))
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                log(e.localizedMessage ?: "Ошибка очистки")
            } finally { busy = false }
        }
    }
    fun exportJournal(uri: Uri) {
        val text = journal.joinToString("\n") { it.timestamp + " " + it.text } + "\n"
        viewModelScope.launch {
            try {
                withContext(Dispatchers.IO) {
                    getApplication<Application>().contentResolver.openOutputStream(uri, "wt")?.use {
                        it.write(text.encodeToByteArray())
                    } ?: error("Не удалось сохранить журнал")
                }
                log("Журнал сохранён.")
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                log(e.localizedMessage ?: "Ошибка сохранения журнала")
            }
        }
    }
    fun clearJournal() { if (!locked) journalEntries.clear() }
    fun copyJournal() {
        if (journal.isEmpty()) return
        // Binder clipboard transactions are bounded. Do not silently truncate.
        val chars = journal.sumOf { it.text.length.toLong() + it.timestamp.length + 2 }
        if (chars > 120_000L) {
            log("Журнал слишком большой для буфера обмена. Сохраните полный файл.")
            return
        }
        try {
            val text = journal.joinToString("\n") { it.timestamp + " " + it.text } + "\n"
            val clipboard = getApplication<Application>().getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            clipboard.setPrimaryClip(ClipData.newPlainText("VK Patch Studio",text))
        } catch (e: Exception) {
            log("Не удалось скопировать журнал. Используйте сохранение в файл.")
        }
    }
    private fun readProfile(value: JSONObject): Profile {
        fun ids(key: String) = value.getJSONArray(key).let { array ->
            List(array.length()) { array.getString(it) }.toSet()
        }
        val rules = value.getJSONArray("patches")
        val patches = List(rules.length()) { index ->
            val rule = rules.getJSONObject(index)
            Rule(rule.getString("id"), rule.getString("title"), rule.getString("detail"))
        }
        return Profile(value.getString("package"), value.getString("title"), patches,
            ids("recommended"), ids("allCompatible"))
    }

    fun loadCatalog() {
        if (locked) return
        busy = true
        ready = false
        error = null
        viewModelScope.launch {
            try {
                profiles = withContext(Dispatchers.IO) {
                    val list = NativeCore.request(cache, "profiles").getJSONArray("profiles")
                    List(list.length()) { index -> readProfile(list.getJSONObject(index)) }
                }
                ready = true
                log("Ядро подключено. Каталог: " + profiles.size + " профилей.")
            } catch (e: LinkageError) {
                error = "Не удалось загрузить ядро: " + e.message
                log(error.orEmpty())
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                error = e.localizedMessage ?: "Ошибка ядра"
                log(error.orEmpty())
            } finally { busy = false }
        }
    }

    // Resource rendering on Android can handle adaptive/vector icons that the
    // portable preview renderer does not support. A missing icon is not fatal.
    @Suppress("DEPRECATION")
    private fun archiveIcon(file: File): Bitmap? {
        if (file.extension != "apk") return null
        return try {
            val manager = getApplication<Application>().packageManager
            val info = manager.getPackageArchiveInfo(file.absolutePath, 0)?.applicationInfo ?: return null
            if (info.icon == 0) return null
            info.sourceDir = file.absolutePath
            info.publicSourceDir = file.absolutePath
            manager.getApplicationIcon(info).toBitmap(width = 192, height = 192)
        } catch (_: Exception) { null }
    }

    fun closeSource() {
        if (locked) return
        discardOutput()
        imported?.delete()
        imported = null
        sourceUri = null
        source = null
        selected = emptySet()
        universalMode = false
        universalCategories = emptySet()
        gisOptions = GisOptions()
        report = null
        reportSummary = null
        error = null
        status = ""
        resetProgress()
        log("Исходный файл закрыт.")
    }

    fun open(uri: Uri) {
        if (locked || !ready) return
        busy = true
        error = null
        log("Распознавание исходного файла…")
        viewModelScope.launch {
            var next: File? = null
            try {
                val result = withContext(Dispatchers.IO) {
                    val resolver = getApplication<Application>().contentResolver
                    val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                        ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "input.apk"
                    val extension = if (name.endsWith(".apk.zip", ignoreCase = true)) "apk.zip" else name.substringAfterLast('.', "").lowercase()
                    require(extension in listOf("apk", "apks", "apk.zip")) { "Выберите APK, APKS или .apk.zip." }
                    val dir = File(cache, "imported").apply { check(isDirectory || mkdirs()) }
                    val file = File(dir, UUID.randomUUID().toString() + "." + extension)
                    next = file
                    val max = 4L * 1024 * 1024 * 1024
                    var total = 0L
                    resolver.openInputStream(uri)?.use { input ->
                        file.outputStream().use { output ->
                            val buffer = ByteArray(65536)
                            while (true) {
                                ensureActive()
                                val count = input.read(buffer)
                                if (count < 0) break
                                total += count
                                require(total <= max) { "Файл превышает лимит 4 ГиБ." }
                                output.write(buffer, 0, count)
                            }
                        }
                    } ?: error("Не удалось открыть файл")
                    val result = NativeCore.request(cache, "preview", file)
                    val coreIcon = runCatching { result.optJSONObject("preview")?.optString("icon", "")?.takeIf { it.isNotBlank() }?.let {
                        val bytes = Base64.decode(it, Base64.DEFAULT)
                        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                        if (bounds.outWidth in 1..8192 && bounds.outHeight in 1..8192) {
                            var sample = 1
                            while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 256) sample *= 2
                            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
                        } else null
                    } }.getOrNull()
                    val icon = coreIcon ?: archiveIcon(file)
                    val preview = result.optJSONObject("preview")
                    Source(name, result.getJSONObject("identity"), icon, result.optBoolean("knownBuild"),
                        preview?.optBoolean("canRemoveARM32") == true, preview?.optBoolean("hasSupportedNativeLibrary") == true,
                        result.optJSONArray("profiles")?.optJSONObject(0)?.let(::readProfile))
                }
                discardOutput()
                imported?.delete()
                imported = next
                sourceUri = uri
                next = null
                source = result
                report = null; reportSummary = null; resetProgress(); status = "Исходный файл распознан."
                selected = profile?.recommended.orEmpty()
                universalCategories = emptySet()
                gisOptions = GisOptions()
                universalMode = profile == null && canUseUniversal
                log("Распознано: " + result.identity.optString("package"))
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                error = e.localizedMessage ?: "Не удалось прочитать APK"
                log(error.orEmpty())
            } finally { next?.delete(); busy = false }
        }
    }
    fun analyze() = process(false)
    fun analyzeDEX() = process(false, binaryDEXOnly = true)
    val usesPartialRuleMode get() = !universalMode && isSingleApk && source?.identity?.optString("package") in setOf("com.vkontakte.android", "com.vk.vkvideo")
    fun modify() = process(true, compatibleByDefault && !universalMode, partialRules = usesPartialRuleMode)
    fun modifyStrict() = process(true,false)
    fun modifyCompatible() { if (canModifyCompatible) process(true,true) }
    private fun process(modify: Boolean, compatibleOnly: Boolean = false, binaryDEXOnly: Boolean = false, partialRules: Boolean = false) {
        val input = imported ?: return
        if (!(if (binaryDEXOnly) canAnalyzeDEX else canAnalyze) || (modify && !canModify) || (universalMode && compatibleOnly)) return
        val universal = universalMode && !binaryDEXOnly
        val categories = universalCategories.toSet()
        val approval = if (universal && modify) approvedUniversalSHA else null
        val advanced = try {
            if (modify && isGis) gisOptions.request(gisCanUseARM64, gisCanUseNative, gisCanBlockStartup, gisDynamicSHA) else null
        } catch (e: IllegalArgumentException) {
            error = e.localizedMessage ?: "Недопустимые параметры"
            return
        }
        if (!modify && !binaryDEXOnly && isGis) gisOptions = gisOptions.copy(dynamic = false, arm64 = gisOptions.arm64 && gisFixed)
            .normalized(source?.supportedNative == true,false,source?.knownBuild == true)
        val selection = selected.toSet()
        val memory = memoryInfo()
        val workerLimit = AndroidWorkerPolicy.operationLimit(effectiveWorkers, memory.availMem, memory.lowMemory)
        busy = true
        error = null
        discardOutput()
        report = null
        reportSummary = null
        resetProgress()
        journalEntries.clear()
        startedAt = SystemClock.elapsedRealtime()
        status = if (modify) "Подготовка модификации…" else if (binaryDEXOnly) "Подготовка бинарного анализа DEX…" else "Подготовка анализа…"
        log(status, JournalLevel.STAGE)
        log("CPU: $cpuCount · предел потоков: $workerLimit из $effectiveWorkers · Java heap: ${heapBytes / 1048576} МиБ (обычный класс: $normalHeapMiB, расширенный: $largeHeapMiB).")
        log("ОЗУ доступно системе: ${memory.availMem / 1048576} МиБ · низкая память: ${memory.lowMemory}." + if (binaryDEXOnly) " DEX читается по одному разделу без Smali." else " Smali адаптирует потоки по фактической памяти.")
        log("Android JNI: подготовка приватного запроса ядра…")
        viewModelScope.launch {
            var target: File? = null
            val events = Channel<TimedCoreEvent>(128)
            val consumer = launch {
                for (first in events) {
                    // Drain bounded bursts in one Compose snapshot. Preserve
                    // all log lines and stage ordering, but publish UI once.
                    val batch = ArrayList<TimedCoreEvent>(64)
                    batch += first
                    while (batch.size < 64) {
                        batch += events.tryReceive().getOrNull() ?: break
                    }
                    Snapshot.withMutableSnapshot {
                    for (timed in batch) {
                    val event = timed.event
                    val message = event.optString("message")
                    when (event.optString("kind")) {
                        "stage" -> {
                            total = event.optInt("total").coerceAtLeast(0)
                            step = maxOf(step, event.optInt("step")).coerceAtMost(total)
                            status = message
                            activity = ""
                        }
                        "activity" -> {
                            activity = message
                            if (event.has("scanned") && !event.isNull("scanned")) scanned = event.optInt("scanned")
                            if (event.has("matches") && !event.isNull("matches")) matches = event.optInt("matches")
                        }
                        "output" -> activity = message.lineSequence().lastOrNull { it.isNotBlank() }.orEmpty()
                    }
                    if (message.isNotBlank()) log(message, if (event.optString("kind") == "stage") JournalLevel.STAGE else JournalLevel.INFO, timed.timestamp)
                    }
                    }
                    // Let the UI render and handle gestures between bursts.
                    kotlinx.coroutines.yield()
                }
            }
            consumer.invokeOnCompletion { events.cancel() }
            try {
                val result = withContext(Dispatchers.IO) {
                    if (modify) {
                        val folder = File(cache,"verified-results")
                        check(folder.isDirectory || folder.mkdirs())
                        target = File(folder, UUID.randomUUID().toString() + "." + outputExtension)
                        check(!target!!.exists())
                    }
                    NativeCore.run(cache, getApplication<Application>().filesDir, input, selection, target, workerLimit, compatibleOnly, universal, categories, approval, advanced, binaryDEXOnly = binaryDEXOnly, partialRules = partialRules) { event ->
                        // Timestamp at emission, before any channel backpressure.
                        val timed = TimedCoreEvent(event,LocalTime.now().format(journalClock))
                        if (!events.trySend(timed).isSuccess) runBlocking { events.send(timed) }
                    }
                }
                events.close()
                consumer.join()
                report = result.getJSONObject("report")
                reportSummary = result.getJSONObject("summary")
                if (modify) {
                    val completed = target
                    // Rejection by the strict catalog is a valid report, not a
                    // native failure. Preserve it and offer an explicit retry.
                    if (reportSummary?.optBoolean("canPublish") == false &&
                        reportSummary?.optBoolean("canApply") == false &&
                        (report?.optJSONArray("appliedPatches")?.length() ?: 0) == 0 &&
                        completed?.exists() == false && !universal) {
                        val count = retryCompatibleCount
                        status = "Совместимость не подтверждена. APK не создан."
                        error = if (count > 0)
                            "Подтверждено категорий: $count из ${selection.size}. Выберите «Только совместимые» в отчёте."
                        else "Подтверждённых категорий для безопасной записи нет. Изучите отчёт."
                        log(error.orEmpty(), JournalLevel.WARNING)
                        return@launch
                    }
                    check(reportSummary?.optBoolean("canPublish") == true && completed != null && completed.isFile && completed.length() > 0) {
                        "Ядро не опубликовало проверенный APK/APKS. Изучите отчёт."
                    }
                    output = completed
                    outputSaved = false
                    savePrompt = promptSave
                    target = null
                    status = "Готово: проверенный файл можно сохранить."
                } else {
                    if (universal) {
                        val found = availableUniversal
                        universalCategories = categories.intersect(found)
                        if (categories.isEmpty() && "banners" in found) universalCategories = setOf("banners")
                    }
                    status = "Анализ завершён."
                }
                step = total
                log(status, JournalLevel.SUCCESS)
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                events.close()
                consumer.join()
                val lastStage = status
                val lastActivity = activity
                error = e.localizedMessage ?: if (modify) "Ошибка модификации" else "Ошибка анализа"
                status = "Ошибка обработки"
                log("Последний этап: " + lastStage, JournalLevel.INFO)
                if (lastActivity.isNotBlank()) log("Последняя операция: " + lastActivity, JournalLevel.INFO)
                log(error.orEmpty(), JournalLevel.ERROR)
            } catch (e: LinkageError) {
                events.close()
                consumer.join()
                log("Последний этап: " + status, JournalLevel.INFO)
                error = "Ошибка JNI/ABI: " + (e.message ?: e.javaClass.simpleName)
                status = error.orEmpty()
                log(status, JournalLevel.ERROR)
            } finally { target?.delete(); events.cancel(); consumer.cancel(); endedAt = SystemClock.elapsedRealtime(); activity = ""; busy = false }
        }
    }

    fun exportOutput(uri: Uri) {
        val file = output ?: return
        if (locked) return
        if (uri == sourceUri) {
            error = "Нельзя перезаписывать исходный APK."
            return
        }
        busy = true
        viewModelScope.launch {
            try {
                withContext(Dispatchers.IO) {
                    val resolver = getApplication<Application>().contentResolver
                    val expected = file.length()
                    require(expected > 0)
                    resolver.openOutputStream(uri,"wt")?.use { out ->
                        file.inputStream().use { input ->
                            val buffer = ByteArray(65536)
                            var copied = 0L
                            while (true) {
                                ensureActive()
                                val count = input.read(buffer)
                                if (count < 0) break
                                out.write(buffer,0,count)
                                copied += count
                            }
                            check(copied == expected) { "Не удалось полностью сохранить файл" }
                        }
                    } ?: error("Не удалось открыть выбранный документ")
                }
                outputSaved = true
                log("Проверенный APK/APKS сохранён.")
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                error = e.localizedMessage ?: "Ошибка сохранения APK"
                log(error.orEmpty())
            } finally { busy = false }
        }
    }

    fun exportReport(uri: Uri) {
        val text = report?.toString(2) ?: return
        viewModelScope.launch {
            try {
                withContext(Dispatchers.IO) {
                    getApplication<Application>().contentResolver.openOutputStream(uri, "wt")?.use {
                        it.write(text.encodeToByteArray())
                    } ?: error("Не удалось сохранить отчёт")
                }
                log("Отчёт сохранён.")
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                log(e.localizedMessage ?: "Ошибка сохранения отчёта")
            }
        }
    }

    fun verifyArchive() {
        val input = imported ?: return
        if (locked || !ready) return
        busy = true
        error = null
        log("Проверка CRC архива…")
        viewModelScope.launch {
            try {
                // Buffer progress on the worker; only update Compose on Main.
                val messages = java.util.Collections.synchronizedList(mutableListOf<String>())
                withContext(Dispatchers.IO) {
                    NativeCore.verifyArchive(cache, getApplication<Application>().filesDir, input) { event ->
                        messages.add(event.optString("message"))
                    }
                }
                messages.forEach(::log)
                log("Целостность ZIP подтверждена.")
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                error = e.localizedMessage ?: "Ошибка проверки архива"
                log(error.orEmpty())
            } finally { busy = false }
        }
    }
    fun recommended() = changeSelection("recommended")
    fun allCompatible() = changeSelection("all")
    fun clearSelection() = changeSelection("clear")
    fun toggle(rule: String) = changeSelection("set", rule)
    private fun changeSelection(action: String, rule: String? = null) {
        val current = profile ?: return
        if (locked || universalMode) return
        selectionBusy = true
        val request = JSONObject().put("package", current.id).put("action", action)
            .put("selected", JSONArray(selected.toList()))
        if (isSingleApk) request.put("versionCode", source?.identity?.optString("versionCode"))
        rule?.let { request.put("patch", it).put("enabled", it !in selected) }
        viewModelScope.launch {
            try {
                val result = withContext(Dispatchers.IO) {
                    val array = NativeCore.request(cache, "selection", selection = request).getJSONArray("selected")
                    List(array.length()) { array.getString(it) }.toSet()
                }
                if (selected != result) {
                    discardOutput(); report = null; reportSummary = null; resetProgress(); status = ""
                    gisOptions = gisOptions.copy(arm64 = gisOptions.arm64 && gisFixed,dynamic = false)
                        .normalized(source?.supportedNative == true,false,source?.knownBuild == true)
                }
                selected = result
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                log(e.localizedMessage ?: "Ошибка выбора патча")
            } finally { selectionBusy = false }
        }
    }
    override fun onCleared() {
        // An in-flight synchronous JNI call may still read the file after cancellation.
        if (!busy) { imported?.delete(); discardOutput() }
        super.onCleared()
    }
}
