package org.redgreenbox.vkpatch

import android.os.Bundle
import android.os.SystemClock
import kotlinx.coroutines.delay
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.ViewModelProvider
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Settings
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog

private val Blue = Color(0xFF2E6EF0)
private val Violet = Color(0xFF6E47E0)
private val Cyan = Color(0xFF1FADD9)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val model = ViewModelProvider(this)[StudioModel::class.java]
        setContent { Studio(model) }
    }
}

@Composable
private fun Studio(model: StudioModel) {
    val dark = when (model.appearance) { "dark" -> true; "light" -> false; else -> isSystemInDarkTheme() }
    val colors = if (dark) darkColorScheme(primary = Color(0xFF91B7FF), secondary = Violet, surface = Color(0xFF1F202B))
                 else lightColorScheme(primary = Blue, secondary = Violet, surface = Color(0xFFF9F9FD))
    MaterialTheme(colorScheme = colors) {
        var settings by rememberSaveable { mutableStateOf(false) }
        var diagnostics by rememberSaveable { mutableStateOf(false) }
        var updates by rememberSaveable { mutableStateOf(false) }
        var rules by rememberSaveable { mutableStateOf(false) }
        var confirmModify by remember { mutableStateOf(false) }
        var strictModify by remember { mutableStateOf(false) }
        var actionsMenu by remember { mutableStateOf(false) }
        var confirmCompatible by remember { mutableStateOf(false) }
        var reportDetails by rememberSaveable { mutableStateOf(false) }
        val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri -> uri?.let(model::open) }
        val saveLog = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri -> uri?.let(model::exportJournal) }
        val saveReport = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri -> uri?.let(model::exportReport) }
        val saveOutput = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri -> uri?.let(model::exportOutput) }
        LaunchedEffect(model.savePrompt,model.locked) {
            if (model.savePrompt && !model.locked && model.hasOutput) {
                model.consumeSavePrompt()
                saveOutput.launch(model.outputName)
            }
        }
        Box(Modifier.fillMaxSize().background(if (dark) Color(0xFF141620) else Color(0xFFECF1FC))) {
            Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(Blue.copy(alpha = .23f), Color.Transparent, Violet.copy(alpha = .22f)))))
            Box(Modifier.fillMaxSize().background(Brush.radialGradient(listOf(Cyan.copy(alpha = .13f), Color.Transparent), radius = 800f)))
            Column(Modifier.fillMaxSize().safeDrawingPadding().padding(12.dp)) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Wordmark()
                        TextButton(onClick = { updates = true },enabled = !model.locked,contentPadding = PaddingValues(0.dp)) {
                            Text("Версия и обновления",style = MaterialTheme.typography.labelSmall)
                        }
                    }
                    IconButton(onClick = { diagnostics = true },enabled = !model.locked) {
                        Icon(androidx.compose.material.icons.Icons.Default.Info,contentDescription = "Диагностика Android")
                    }
                    IconButton(onClick = { settings = true }) {
                        Icon(androidx.compose.material.icons.Icons.Default.Settings,contentDescription = "Настройки")
                    }
                }
                Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).clip(RoundedCornerShape(22.dp))
                    .background(colors.surface.copy(alpha = .87f)).padding(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    val source = model.source
                    if (source == null) {
                        Column(Modifier.fillMaxWidth().padding(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            Wordmark()
                            Spacer(Modifier.height(12.dp))
                            Text("Выберите APK или APKS", fontWeight = FontWeight.SemiBold)
                            Text("ВКонтакте, VK Видео, 2ГИС, MAX и Яндекс Браузер", style = MaterialTheme.typography.bodySmall)
                            Spacer(Modifier.height(12.dp))
                            Primary("Открыть файл…", model.ready && !model.locked) { pick.launch(arrayOf("*/*")) }
                        }
                    } else {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (source.icon != null) Image(source.icon.asImageBitmap(), contentDescription = null, modifier = Modifier.size(40.dp).clip(RoundedCornerShape(9.dp))) else Glyph("APK")
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text(model.profile?.title ?: source.identity.optString("package"), fontWeight = FontWeight.SemiBold)
                                Text(listOf(source.identity.optString("versionName", ""), source.identity.optString("versionCode", ""), source.name).filter { it.isNotBlank() }.joinToString(" · "), style = MaterialTheme.typography.bodySmall)
                            }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedButton(onClick = { pick.launch(arrayOf("*/*")) }, enabled = model.ready && !model.locked, modifier = Modifier.weight(1f)) { Text("Заменить файл…") }
                            OutlinedButton(onClick = model::verifyArchive, enabled = model.ready && !model.locked, modifier = Modifier.weight(1f)) { Text("Проверить CRC") }
                        }
                    }
                    HorizontalDivider(color = colors.onSurface.copy(alpha = .09f))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (model.busy) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                        else Glyph(if (model.ready) "✓" else "!")
                        Spacer(Modifier.width(8.dp))
                        Text(if (model.status.isNotBlank() && model.source != null) model.status else if (model.busy) "Распознавание…" else if (model.ready) "Ядро подключено" else "Ядро недоступно")
                    }
                    if (model.activity.isNotBlank()) Text(model.activity,style = MaterialTheme.typography.bodySmall,maxLines = 2,
                        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    model.error?.let { Text(it, color = colors.error, style = MaterialTheme.typography.bodySmall) }
                    if (!model.ready && !model.locked) OutlinedButton(onClick = model::loadCatalog) { Text("Повторить") }
                    HorizontalDivider(color = colors.onSurface.copy(alpha = .09f))
                    if (model.universalMode) {
                        UniversalPanel(model)
                    } else {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Модификации", fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.weight(1f))
                        Text("${model.selected.size} из ${model.profile?.rules?.size ?: 0} выбрано", style = MaterialTheme.typography.bodySmall)
                    }
                    val enabled = model.profile != null && !model.locked
                    Preset("Рекомендуемые", "Подбор для этого приложения", enabled, enabled && model.selected == model.profile?.recommended, model::recommended)
                    Preset("Все патчи", "Расширенная обработка", enabled, enabled && model.selected == model.profile?.compatible, model::allCompatible)
                    Preset("Настроить", "Выбор отдельных правил", enabled, enabled && model.selected != model.profile?.recommended && model.selected != model.profile?.compatible) { rules = true }
                    if (model.isGis) GisAdvancedPanel(model)
                    if (model.canUseUniversal) OutlinedButton(onClick = { model.updateUniversalMode(true) },enabled = !model.locked) {
                        Text("Универсальный аудит приватности")
                    }
                    }
                    Text("Анализ и модификация APK — экспериментально. Результат подписывается локальным ключом.", color = colors.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                    model.report?.let { report ->
                        HorizontalDivider(color = colors.onSurface.copy(alpha = .09f))
                        Text(if (report.optBoolean("analysisOnly")) "Результат анализа" else "Результат обработки", fontWeight = FontWeight.SemiBold)
                        model.reportSummary?.let { summary ->
                            Text(summary.optString("analysisSummary"), fontWeight = FontWeight.Medium)
                            val applied = report.optJSONArray("appliedPatches")
                            if (applied != null) Text("Применено: " + applied.length() + " / " + (report.optJSONArray("selected")?.length() ?: 0) +
                                " · Исключено: " + (summary.optJSONArray("excludedPatches")?.length() ?: 0), style = MaterialTheme.typography.bodySmall)
                            val lines = summary.optJSONArray("signingLines")
                            if (lines != null && lines.length() > 0) {
                                Text("Подпись APK", fontWeight = FontWeight.SemiBold)
                                for (i in 0 until lines.length()) Text(lines.getString(i), style = MaterialTheme.typography.bodySmall)
                            }
                            OutlinedButton(onClick = { reportDetails = true }) { Text("Подробности проверки…") }
                        }
                        Text("Файлов: " + report.optInt("scannedFiles") + " · Пропущено: " + report.optInt("skippedFiles") +
                            " · Кандидатов: " + (report.optJSONArray("candidates")?.length() ?: 0), style = MaterialTheme.typography.bodySmall)
                        if (model.canModifyCompatible) OutlinedButton(onClick = { confirmCompatible = true }) { Text("Только совместимые") }
                        OutlinedButton(onClick = { saveReport.launch("VK-Patch-report.json") }) { Text("Сохранить JSON…") }
                        if (model.hasOutput) Primary("Сохранить готовый APK/APKS…", !model.locked) { saveOutput.launch(model.outputName) }
                    }
                    HorizontalDivider(color = colors.onSurface.copy(alpha = .09f))
                    Text("Журнал выполнения", fontWeight = FontWeight.SemiBold)
                    Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.SpaceBetween) {
                        TextButton(onClick = { saveLog.launch("VK-Patch.log") }, enabled = model.journal.isNotEmpty()) { Text("Сохранить") }
                        TextButton(onClick = model::copyJournal, enabled = model.journal.isNotEmpty()) { Text("Копировать") }
                        TextButton(onClick = model::clearJournal, enabled = !model.locked) { Text("Очистить") }
                    }
                    JournalMetrics(model)
                    if (model.journal.isEmpty()) Text("Журнал пуст", style = MaterialTheme.typography.bodySmall)
                    val logState = rememberLazyListState()
                    LaunchedEffect(model.journal.size, model.followJournal) {
                        if (model.followJournal && model.journal.isNotEmpty()) {
                            if (model.animateJournal) logState.animateScrollToItem(model.journal.lastIndex)
                            else logState.scrollToItem(model.journal.lastIndex)
                        }
                    }
                    LazyColumn(Modifier.fillMaxWidth().heightIn(min = 70.dp, max = 240.dp), state = logState) {
                        itemsIndexed(model.journal) { _, entry ->
                            Text((if (model.journalTimestamps) entry.timestamp + "  " else "") + entry.text,
                                fontFamily = FontFamily.Monospace, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
                Column(Modifier.fillMaxWidth().padding(top = 8.dp),verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    StageTrack(model)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = model::analyze, enabled = model.canAnalyze, modifier = Modifier.weight(1f)) { Text("Анализ APK") }
                        Box(Modifier.weight(1f)) { Primary(if (model.busy) "Обработка…" else "Модифицировать", model.canModify) { strictModify = false; confirmModify = true } }
                        Box {
                            TextButton(onClick = { actionsMenu = true },enabled = model.canModify && !model.universalMode,contentPadding = PaddingValues(0.dp),modifier = Modifier.width(48.dp)) { Text("⋯",fontSize = 22.sp) }
                            DropdownMenu(actionsMenu,{ actionsMenu = false }) {
                                DropdownMenuItem(text = { Text("Требовать совпадения всех категорий") },onClick = { actionsMenu = false; strictModify = true; confirmModify = true })
                            }
                        }
                    }
                }
            }
        }
        if (reportDetails && model.report != null) StudioReport(model,
            export = { saveReport.launch("VK-Patch-report.json") },close = { reportDetails = false })
        if (confirmCompatible) AlertDialog(onDismissRequest = { confirmCompatible = false },
            title = { Text("Только совместимые") },
            text = { Text("Ядро повторно проверит исходный APK и применит только подтверждённые категории. Результат будет подписан локальным ключом.") },
            confirmButton = { TextButton(onClick = { confirmCompatible = false; model.modifyCompatible() }, enabled = model.canModifyCompatible) { Text("Продолжить") } },
            dismissButton = { TextButton(onClick = { confirmCompatible = false }) { Text("Отмена") } })
        if (confirmModify) AlertDialog(onDismissRequest = { confirmModify = false },
            title = { Text("Модифицировать APK?") },
            text = { Text((if (!model.universalMode && model.compatibleByDefault && !strictModify) "Будут применены только подтверждённые совместимые категории. " else "Требуется полное совпадение выбранных правил. ") + "Исходный файл сохраняется. Результат будет подписан локальным ключом; обновить установленное приложение с другим сертификатом нельзя.") },
            confirmButton = { TextButton(onClick = { confirmModify = false; if (strictModify) model.modifyStrict() else model.modify() }, enabled = model.canModify) { Text("Модифицировать") } },
            dismissButton = { TextButton(onClick = { confirmModify = false }) { Text("Отмена") } })
        if (rules) Dialog(onDismissRequest = { rules = false }) {
            Surface(shape = RoundedCornerShape(22.dp)) {
                Column(Modifier.padding(16.dp)) {
                    Text("Выбор модификаций", fontWeight = FontWeight.Bold)
                    Text("${model.selected.size} / ${model.profile?.rules?.size ?: 0}",style = MaterialTheme.typography.bodySmall)
                    Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.SpaceBetween) {
                        TextButton(onClick = model::allCompatible,enabled = !model.locked) { Text("Все") }
                        TextButton(onClick = model::recommended,enabled = !model.locked) { Text("Рекомендуемые") }
                    }
                    Column(Modifier.weight(1f, fill = false).heightIn(max = 440.dp).verticalScroll(rememberScrollState())) {
                        model.profile?.rules.orEmpty().forEach { rule ->
                            Row(Modifier.fillMaxWidth().clickable(enabled = !model.locked) { model.toggle(rule.id) }.padding(vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(rule.id in model.selected, onCheckedChange = null)
                                Spacer(Modifier.width(12.dp))
                                Column { Text(rule.title, fontWeight = FontWeight.Medium); Text(rule.detail, style = MaterialTheme.typography.bodySmall) }
                            }
                        }
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        TextButton(onClick = model::clearSelection, enabled = !model.locked) { Text("Снять все") }
                        TextButton(onClick = { rules = false }) { Text("Готово") }
                    }
                }
            }
        }
        if (updates) StudioUpdates { updates = false }
        if (diagnostics) AndroidDiagnostics(model.profiles) { diagnostics = false }
        if (settings) StudioSettings(model) { settings = false }
    }
}

@Composable
private fun Wordmark() {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text("VK", style = TextStyle(brush = Brush.linearGradient(listOf(Blue, Violet)), fontWeight = FontWeight.Black, fontSize = 25.sp, letterSpacing = (-1.6).sp))
        Text("Patch", fontWeight = FontWeight.SemiBold, fontSize = 25.sp, letterSpacing = (-1.2).sp)
        Text("STUDIO", fontFamily = FontFamily.Monospace, fontSize = 10.sp, letterSpacing = 2.1.sp)
    }
}
@Composable
private fun Glyph(text: String) {
    Box(Modifier.size(40.dp).clip(RoundedCornerShape(11.dp)).background(Brush.linearGradient(listOf(Blue, Violet))), contentAlignment = Alignment.Center) {
        Text(text, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 12.sp)
    }
}
@Composable
private fun Primary(title: String, enabled: Boolean, action: () -> Unit) {
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(11.dp))
        .background(Brush.linearGradient(listOf(Blue.copy(alpha = if (enabled) 1f else .4f), Violet.copy(alpha = if (enabled) 1f else .4f))))
        .clickable(enabled = enabled, onClick = action).heightIn(min = 48.dp).padding(horizontal = 8.dp, vertical = 12.dp), contentAlignment = Alignment.Center) {
        Text(title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
    }
}
@Composable
private fun Preset(title: String, detail: String, enabled: Boolean, active: Boolean, action: () -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(11.dp))
        .background(if (active) Blue.copy(alpha = .13f) else MaterialTheme.colorScheme.onSurface.copy(alpha = .04f))
        .clickable(enabled = enabled, onClick = action).heightIn(min = 56.dp).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
        RadioButton(active, onClick = null, enabled = enabled)
        Spacer(Modifier.width(12.dp))
        Column { Text(title, fontWeight = FontWeight.SemiBold); Text(detail, style = MaterialTheme.typography.bodySmall) }
    }
}

@Composable
private fun JournalMetrics(model: StudioModel) {
    var now by remember { mutableLongStateOf(SystemClock.elapsedRealtime()) }
    LaunchedEffect(model.startedAt,model.endedAt) {
        while (model.startedAt != null && model.endedAt == null) {
            now = SystemClock.elapsedRealtime()
            delay(1000)
        }
    }
    val start = model.startedAt
    val seconds = start?.let { ((model.endedAt ?: now)-it).coerceAtLeast(0L)/1000L }
    val time = seconds?.let { "%02d:%02d".format(java.util.Locale.ROOT,it/60,it%60) } ?: "—"
    val metrics = listOf("Файлов" to (model.scanned?.toString() ?: "—"),
        "Совпадений" to (model.matches?.toString() ?: "—"),
        "Этапов" to (if (model.total > 0) "${model.step}/${model.total}" else "—"), "Время" to time)
    Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        metrics.forEach { (label,value) ->
            Column(Modifier.weight(1f)) {
                Text(value,fontWeight = FontWeight.SemiBold,maxLines = 1,fontSize = 13.sp)
                Text(label,style = MaterialTheme.typography.labelSmall,maxLines = 1)
            }
        }
    }
}
@Composable
private fun StageTrack(model: StudioModel) {
    val total = model.total
    val done = model.step.coerceIn(0,total)
    val color = when {
        model.error != null -> MaterialTheme.colorScheme.error
        total > 0 && done == total -> Color(0xFF219653)
        !model.busy && total > 0 -> Color(0xFFD98B20)
        else -> Blue
    }
    Row(Modifier.fillMaxWidth(),verticalAlignment = Alignment.CenterVertically) {
        Text(if (total > 0) "Выполнено $done из $total · Осталось ${total-done}" else "Ожидание запуска",
            Modifier.weight(1f),style = MaterialTheme.typography.bodySmall,fontWeight = FontWeight.Medium)
        Text(if (total > 0) "${done*100/total}%" else "—",color = color,fontWeight = FontWeight.SemiBold)
    }
    Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        repeat(if (total > 0) total else 8) { i ->
            Box(Modifier.weight(1f).height(7.dp).clip(RoundedCornerShape(8.dp)).background(
                when {
                    i < done -> color
                    total > 0 && model.busy && i == done -> color.copy(alpha = .4f)
                    else -> MaterialTheme.colorScheme.onSurface.copy(alpha = .12f)
                }))
        }
    }
}
