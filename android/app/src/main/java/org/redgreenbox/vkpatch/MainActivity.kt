package org.redgreenbox.vkpatch

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.ViewModelProvider
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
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
        var settings by remember { mutableStateOf(false) }
        var rules by remember { mutableStateOf(false) }
        var confirmModify by remember { mutableStateOf(false) }
        var confirmCompatible by remember { mutableStateOf(false) }
        var reportDetails by remember { mutableStateOf(false) }
        val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri -> uri?.let(model::open) }
        val saveLog = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri -> uri?.let(model::exportJournal) }
        val saveReport = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri -> uri?.let(model::exportReport) }
        val saveOutput = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri -> uri?.let(model::exportOutput) }
        Box(Modifier.fillMaxSize().background(if (dark) Color(0xFF141620) else Color(0xFFECF1FC))) {
            Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(Blue.copy(alpha = .23f), Color.Transparent, Violet.copy(alpha = .22f)))))
            Box(Modifier.fillMaxSize().background(Brush.radialGradient(listOf(Cyan.copy(alpha = .13f), Color.Transparent), radius = 800f)))
            Column(Modifier.fillMaxSize().safeDrawingPadding().padding(12.dp)) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Wordmark()
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = { settings = true }) { Text("Настройки") }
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
                    if (model.total > 0) {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            repeat(model.total) { index ->
                                val tint = when {
                                    index < model.step -> Blue
                                    model.busy && index == model.step -> Blue.copy(alpha = .4f)
                                    else -> colors.onSurface.copy(alpha = .12f)
                                }
                                Box(Modifier.weight(1f).height(8.dp).clip(RoundedCornerShape(8.dp)).background(tint))
                            }
                        }
                        Text("${model.step} из ${model.total} этапов", style = MaterialTheme.typography.bodySmall)
                    }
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
                    if (model.canUseUniversal) OutlinedButton(onClick = { model.setUniversalMode(true) },enabled = !model.locked) {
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
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Журнал выполнения", fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.weight(1f))
                        TextButton(onClick = { saveLog.launch("VK-Patch.log") }, enabled = model.journal.isNotEmpty()) { Text("Сохранить") }
                        TextButton(onClick = model::clearJournal, enabled = !model.locked) { Text("Очистить") }
                    }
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
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = model::analyze, enabled = model.canAnalyze, modifier = Modifier.weight(1f)) { Text("Анализ APK") }
                    Box(Modifier.weight(1f)) { Primary("Модифицировать", model.canModify) { confirmModify = true } }
                }
            }
        }
        if (reportDetails) Dialog(onDismissRequest = { reportDetails = false }) {
            Surface(shape = RoundedCornerShape(22.dp)) {
                Column(Modifier.padding(16.dp)) {
                    Text("Подробности проверки", fontWeight = FontWeight.Bold)
                    val lines = model.reportSummary?.optJSONArray("diagnosticLines")
                    LazyColumn(Modifier.weight(1f, fill = false).heightIn(max = 440.dp)) {
                        items(lines?.length() ?: 0) { i -> Text(lines!!.getString(i), style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(vertical = 3.dp)) }
                    }
                    Text("Полный структурированный отчёт доступен в JSON.", style = MaterialTheme.typography.bodySmall)
                    TextButton(onClick = { reportDetails = false }, modifier = Modifier.align(Alignment.End)) { Text("Готово") }
                }
            }
        }
        if (confirmCompatible) AlertDialog(onDismissRequest = { confirmCompatible = false },
            title = { Text("Только совместимые") },
            text = { Text("Ядро повторно проверит исходный APK и применит только подтверждённые категории. Результат будет подписан локальным ключом.") },
            confirmButton = { TextButton(onClick = { confirmCompatible = false; model.modifyCompatible() }, enabled = model.canModifyCompatible) { Text("Продолжить") } },
            dismissButton = { TextButton(onClick = { confirmCompatible = false }) { Text("Отмена") } })
        if (confirmModify) AlertDialog(onDismissRequest = { confirmModify = false },
            title = { Text("Модифицировать APK?") },
            text = { Text("Исходный файл сохраняется. Результат будет подписан локальным ключом; обновить установленное приложение с другим сертификатом нельзя.") },
            confirmButton = { TextButton(onClick = { confirmModify = false; model.modify() }, enabled = model.canModify) { Text("Модифицировать") } },
            dismissButton = { TextButton(onClick = { confirmModify = false }) { Text("Отмена") } })
        if (rules) Dialog(onDismissRequest = { rules = false }) {
            Surface(shape = RoundedCornerShape(22.dp)) {
                Column(Modifier.padding(16.dp)) {
                    Text("Модификации", fontWeight = FontWeight.Bold)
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
