package org.redgreenbox.vkpatch

import android.app.Application
import android.net.Uri
import android.provider.OpenableColumns
import androidx.compose.runtime.*
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import org.json.JSONObject
import java.io.File
import java.util.UUID

data class Rule(val id: String, val title: String, val detail: String)
data class Profile(val id: String, val title: String, val rules: List<Rule>,
                   val recommended: Set<String>, val compatible: Set<String>)
data class Source(val name: String, val identity: JSONObject)

class StudioModel(app: Application) : AndroidViewModel(app) {
    private val cache = app.cacheDir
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
    var journal by mutableStateOf<List<String>>(emptyList())
        private set
    var error by mutableStateOf<String?>(null)
        private set
    private var imported: File? = null
    val profile: Profile? get() = source?.identity?.let { identity ->
        if (identity.optBoolean("isSplit")) null else profiles.firstOrNull { it.id == identity.optString("package") }
    }

    init { loadCatalog() }
    fun setAppearance(value: String) {
        appearance = value
        prefs.edit().putString("appearance", value).apply()
    }
    private fun log(message: String) { journal = (journal + message).takeLast(300) }
    fun clearJournal() { journal = emptyList() }
    fun loadCatalog() {
        if (busy) return
        busy = true
        error = null
        viewModelScope.launch {
            try {
                profiles = withContext(Dispatchers.IO) {
                    val list = NativeCore.request(cache, "profiles").getJSONArray("profiles")
                    List(list.length()) { index ->
                        val p = list.getJSONObject(index)
                        val rules = p.getJSONArray("patches")
                        fun ids(key: String) = p.getJSONArray(key).let { a -> List(a.length()) { a.getString(it) }.toSet() }
                        Profile(p.getString("package"), p.getString("title"), List(rules.length()) { i ->
                            val r = rules.getJSONObject(i)
                            Rule(r.getString("id"), r.getString("title"), r.getString("detail"))
                        }, ids("recommended"), ids("allCompatible"))
                    }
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

    fun open(uri: Uri) {
        if (busy || !ready) return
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
                    val extension = name.substringAfterLast('.', "").lowercase()
                    require(extension in listOf("apk", "apks")) { "Выберите APK или APKS." }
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
                    Source(name, NativeCore.request(cache, "identify", file).getJSONObject("identity"))
                }
                imported?.delete()
                imported = next
                next = null
                source = result
                selected = profile?.recommended.orEmpty()
                log("Распознано: " + result.identity.optString("package"))
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                error = e.localizedMessage ?: "Не удалось прочитать APK"
                log(error.orEmpty())
            } finally { next?.delete(); busy = false }
        }
    }
    fun recommended() { selected = profile?.recommended.orEmpty() }
    fun allCompatible() { selected = profile?.compatible.orEmpty() }
    fun toggle(rule: String) {
        if (profile?.rules?.none { it.id == rule } != false) return
        selected = if (rule in selected) selected - rule else selected + rule
    }
    override fun onCleared() {
        imported?.delete()
        super.onCleared()
    }
}
