package org.redgreenbox.vkpatch

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.time.Instant
import java.util.Locale

internal data class InstalledSnapshot(val packageName: String,val version: String,val build: Long,
    val certificateDigests: List<String>,val capturedAt: String) {
    fun json() = JSONObject().put("package",packageName).put("versionName",version)
        .put("versionCode",build).put("certificatesSHA256",JSONArray(certificateDigests))
        .put("capturedAt",capturedAt)
}
internal object InstalledDiagnostics {
    @Suppress("DEPRECATION")
    fun read(context: Context, packageName: String): InstalledSnapshot {
        val info = context.packageManager.getPackageInfo(packageName,PackageManager.GET_SIGNING_CERTIFICATES)
        val signatures = requireNotNull(info.signingInfo?.apkContentsSigners) { "Сертификаты недоступны" }
        val digests = signatures.map { signature ->
            MessageDigest.getInstance("SHA-256").digest(signature.toByteArray()).joinToString("") {
                "%02x".format(Locale.ROOT,it.toInt() and 255)
            }
        }.distinct().sorted()
        require(digests.isNotEmpty())
        return InstalledSnapshot(packageName,info.versionName.orEmpty(),info.longVersionCode,digests,Instant.now().toString())
    }

    fun launch(context: Context, packageName: String) {
        val intent = context.packageManager.getLaunchIntentForPackage(packageName)
            ?: error("Нет доступного экрана запуска приложения")
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}

private data class Observation(val snapshot: InstalledSnapshot,val label: String,val cases: Map<String,String>) {
    fun json() = snapshot.json().put("label",label).put("manualCases",JSONObject(cases))
}
private val cases = listOf("Открытие приложения","Основной экран","Основные функции","Сворачивание и возврат")
private val limits = listOf("Чтение logcat и чужих процессов недоступно без ADB.",
    "CPU, PSS, трафик и автоматическое обнаружение ANR не измеряются.",
    "Отметки ручной проверки не подтверждают отсутствие ошибок.")

@Composable
internal fun AndroidDiagnostics(profiles: List<Profile>,close: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var profile by remember { mutableStateOf(profiles.firstOrNull()?.id.orEmpty()) }
    var menu by remember { mutableStateOf(false) }
    var label by remember { mutableStateOf("candidate") }
    var current by remember { mutableStateOf<InstalledSnapshot?>(null) }
    var original by remember { mutableStateOf<Observation?>(null) }
    var candidate by remember { mutableStateOf<Observation?>(null) }
    var answers by remember { mutableStateOf<Map<String,String>>(emptyMap()) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf("") }

    fun refresh() {
        if (busy || profile.isBlank()) return
        val target = profile
        busy = true
        current = null
        answers = emptyMap()
        message = ""
        scope.launch {
            try {
                current = withContext(Dispatchers.IO) { InstalledDiagnostics.read(context,target) }
            } catch (e: PackageManager.NameNotFoundException) {
                message = "Приложение не установлено или недоступно для проверки."
            } catch (e: Exception) {
                message = e.localizedMessage ?: "Не удалось получить сведения"
            } finally { busy = false }
        }
    }

    fun comparisonJSON(): JSONObject {
        val result = JSONObject().put("schema","mobile-manual-v1").put("androidSDK",Build.VERSION.SDK_INT)
            .put("device",Build.MANUFACTURER+" "+Build.MODEL)
            .put("limitations",JSONArray(limits))
        original?.let { result.put("original",it.json()) }
        candidate?.let { result.put("candidate",it.json()) }
        val a = original
        val b = candidate
        if (a != null && b != null) {
            result.put("samePackage",a.snapshot.packageName == b.snapshot.packageName)
                .put("sameVersionCode",a.snapshot.build == b.snapshot.build)
                .put("sameCertificates",a.snapshot.certificateDigests == b.snapshot.certificateDigests)
        }
        return result
    }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null && !busy) {
            val text = comparisonJSON().toString(2)
            busy = true
            scope.launch {
                try {
                    withContext(Dispatchers.IO) {
                        context.contentResolver.openOutputStream(uri,"wt")?.use { it.write(text.encodeToByteArray()) }
                            ?: error("Не удалось открыть документ")
                    }
                    message = "Отчёт сохранён."
                } catch (e: Exception) { message = e.localizedMessage ?: "Ошибка сохранения" }
                finally { busy = false }
            }
        }
    }

    Dialog(onDismissRequest = { if (!busy) close() },properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize().safeDrawingPadding().padding(10.dp),shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.padding(14.dp),verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Диагностика Android",style = MaterialTheme.typography.titleLarge,fontWeight = FontWeight.Bold)
                        Text("Проверка установленных приложений",style = MaterialTheme.typography.bodySmall)
                    }
                    TextButton(onClick = close,enabled = !busy) { Text("Закрыть") }
                }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()),verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("Подключение",fontWeight = FontWeight.SemiBold)
                    Text(Build.MANUFACTURER+" "+Build.MODEL+" · Android API "+Build.VERSION.SDK_INT)
                    Box {
                        OutlinedButton(onClick = { menu = true },enabled = !busy && profiles.isNotEmpty()) {
                            Text(profiles.firstOrNull { it.id == profile }?.title ?: "Выберите приложение")
                        }
                        DropdownMenu(menu,{ menu = false }) {
                            profiles.forEach { p -> DropdownMenuItem(text = { Text(p.title) },onClick = {
                                menu = false
                                if (profile != p.id) { profile = p.id; current = null; original = null; candidate = null; answers = emptyMap(); message = "" }
                            }) }
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = ::refresh,enabled = !busy && profile.isNotBlank()) { Text("Обновить") }
                        OutlinedButton(onClick = {
                            try { InstalledDiagnostics.launch(context,profile); message = "Запрос запуска отправлен. Отметьте результат после возврата." }
                            catch (e: Exception) { message = e.localizedMessage ?: "Запуск недоступен" }
                        },enabled = !busy && current != null) { Text("Открыть приложение") }
                    }
                    if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                    current?.let { snapshot ->
                        SnapshotCard(snapshot)
                        Text("Установленная версия",fontWeight = FontWeight.SemiBold)
                        listOf("original" to "Оригинальная","candidate" to "Модифицированная").forEach { (id,title) ->
                            Row(Modifier.fillMaxWidth().clickable(enabled = !busy) { if (label != id) { label = id; answers = emptyMap() } },
                                verticalAlignment = Alignment.CenterVertically) {
                                RadioButton(label == id,onClick = null,enabled = !busy); Text(title)
                            }
                        }
                        Text("Тип версии — отметка пользователя, а не доказательство происхождения.",style = MaterialTheme.typography.bodySmall)
                        HorizontalDivider()
                        Text("Ручные сценарии: "+answers.size+"/"+cases.size+" · Осталось "+(cases.size-answers.size),fontWeight = FontWeight.Medium)
                        cases.forEach { name ->
                            Text(name)
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                listOf("passed" to "Пройдено","failed" to "Ошибка").forEach { (id,title) ->
                                    FilterChip(answers[name] == id,onClick = {
                                        answers = if (answers[name] == id) answers - name else answers + (name to id)
                                    },label = { Text(title) },enabled = !busy)
                                }
                            }
                        }
                        Button(onClick = {
                            busy = true
                            scope.launch {
                                try {
                                    val fresh = withContext(Dispatchers.IO) { InstalledDiagnostics.read(context,snapshot.packageName) }
                                    check(fresh.build == snapshot.build && fresh.certificateDigests == snapshot.certificateDigests) {
                                        "Версия или подпись изменилась. Обновите сведения."
                                    }
                                    val observation = Observation(fresh,label,answers.toMap())
                                    if (label == "original") original = observation else candidate = observation
                                    message = "Ручной результат зафиксирован."
                                } catch (e: Exception) { message = e.localizedMessage ?: "Ошибка проверки" }
                                finally { busy = false }
                            }
                        },enabled = !busy && answers.isNotEmpty()) { Text("Зафиксировать результат") }
                    }
                    val a = original
                    val b = candidate
                    if (a != null || b != null) {
                        HorizontalDivider()
                        Text("Сравнение запусков",fontWeight = FontWeight.SemiBold)
                        a?.let { Text("Оригинал: "+it.snapshot.version+" · "+it.cases.size+"/"+cases.size) }
                        b?.let { Text("Кандидат: "+it.snapshot.version+" · "+it.cases.size+"/"+cases.size) }
                        if (a != null && b != null) {
                            Text("Номер сборки: "+if (a.snapshot.build == b.snapshot.build) "совпадает" else "различается")
                            Text("Сертификаты: "+if (a.snapshot.certificateDigests == b.snapshot.certificateDigests) "совпадают" else "различаются")
                            cases.forEach { name ->
                                fun state(value: String?) = when(value) { "passed" -> "пройдено"; "failed" -> "ошибка"; else -> "нет данных" }
                                Text(name+": "+state(a.cases[name])+" → "+state(b.cases[name]),style = MaterialTheme.typography.bodySmall)
                            }
                        }
                    }
                    HorizontalDivider()
                    Text("Ограничения",fontWeight = FontWeight.Medium)
                    limits.forEach { Text(it,style = MaterialTheme.typography.bodySmall) }
                    if (message.isNotBlank()) Text(message,style = MaterialTheme.typography.bodySmall)
                }
                OutlinedButton(onClick = { export.launch("VK-Patch-Android-diagnostics.json") },
                    enabled = !busy && (original != null || candidate != null),modifier = Modifier.fillMaxWidth()) { Text("Сохранить JSON") }
            }
        }
    }
}

@Composable
private fun SnapshotCard(snapshot: InstalledSnapshot) {
    Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.onSurface.copy(alpha = .045f),RoundedCornerShape(12.dp)).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(snapshot.version+" · сборка "+snapshot.build,fontWeight = FontWeight.SemiBold)
        Text(snapshot.packageName,style = MaterialTheme.typography.bodySmall)
        Text("SHA-256 сертификатов",fontWeight = FontWeight.Medium)
        SelectionContainer { Column {
            snapshot.certificateDigests.forEach { Text(it,style = MaterialTheme.typography.bodySmall) }
        } }
    }
}
