package org.redgreenbox.vkpatch

import android.os.Bundle
import android.os.SystemClock
import kotlinx.coroutines.delay
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.core.view.WindowCompat
import android.view.Window
import androidx.compose.ui.res.painterResource
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.ViewModelProvider
import androidx.compose.foundation.*
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.draw.scale
import androidx.compose.foundation.text.BasicText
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
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val model = ViewModelProvider(this)[StudioModel::class.java]
        enableEdgeToEdge()
        setContent { Studio(model, window) }
    }
}

@Composable
private fun Studio(model: StudioModel, window: Window) {
    val dark = when (model.appearance) { "dark" -> true; "light" -> false; else -> isSystemInDarkTheme() }
    SideEffect {
        WindowCompat.getInsetsController(window, window.decorView).apply {
            isAppearanceLightStatusBars = !dark
            isAppearanceLightNavigationBars = !dark
        }
    }
    val colors = if (dark) darkColorScheme(
        primary = Color(0xFFACC8FF), onPrimary = Color(0xFF122C62),
        secondary = Color(0xFFC9BAFF), onSecondary = Color(0xFF32206A),
        background = Color(0xFF101A35), onBackground = Color(0xFFF4F6FF),
        surface = Color(0xFF192544), onSurface = Color(0xFFF4F6FF),
        surfaceVariant = Color(0xFF2C395D), onSurfaceVariant = Color(0xFFCFD8F1),
        surfaceContainer = Color(0xFF233151), surfaceContainerHigh = Color(0xFF2A395B),
        primaryContainer = Color(0xFF2B4073), onPrimaryContainer = Color(0xFFF2F5FF),
        outline = Color(0xFF9BAACB), outlineVariant = Color(0xFF53658C),
        error = Color(0xFFFFB4AB)
    ) else lightColorScheme(
        primary = Color(0xFF2157C3), onPrimary = Color.White,
        secondary = Color(0xFF5935B9), onSecondary = Color.White,
        background = Color(0xFFEAF0FC), onBackground = Color(0xFF17233C),
        surface = Color(0xFFFBFCFF), onSurface = Color(0xFF17233C),
        surfaceVariant = Color(0xFFE6ECF9), onSurfaceVariant = Color(0xFF46536E),
        surfaceContainer = Color(0xFFF0F3FB), surfaceContainerHigh = Color(0xFFE6ECF8),
        primaryContainer = Color(0xFFDCE7FF), onPrimaryContainer = Color(0xFF15336A),
        outline = Color(0xFF667591), outlineVariant = Color(0xFFBCC9E2),
        error = Color(0xFFB3261E)
    )
    val defaults = Typography()
    val typography = defaults.copy(
        bodySmall = defaults.bodySmall.copy(fontSize = 14.sp, lineHeight = 20.sp),
        labelSmall = defaults.labelSmall.copy(fontSize = 12.sp, lineHeight = 16.sp)
    )
    MaterialTheme(colorScheme = colors, typography = typography) {
        // MaterialTheme does not set LocalContentColor for a bare Box.
        // Set the foreground explicitly for every custom surface and its children.
        CompositionLocalProvider(LocalContentColor provides colors.onSurface) {
        var settings by rememberSaveable { mutableStateOf(false) }
        var journalOpen by rememberSaveable { mutableStateOf(false) }
        var journalExpanded by rememberSaveable { mutableStateOf(false) }
        var compactJournalLayout by remember { mutableStateOf(false) }
        var autoClosedAt by rememberSaveable { mutableStateOf<Long?>(null) }
        var displayedSource by remember { mutableStateOf(model.source) }
        val workspaceScroll = rememberScrollState()
        val journalViewport = rememberJournalViewport(model)
        val journalPreview = model.source != null && JournalPolicy.shouldAutoShow(
            model.startedAt, model.endedAt, autoClosedAt, SystemClock.elapsedRealtime())
        LaunchedEffect(model.source) {
            if (displayedSource != model.source) {
                displayedSource = model.source
                workspaceScroll.scrollTo(0)
                journalExpanded = false
                journalOpen = false
            }
        }
        LaunchedEffect(model.startedAt, model.endedAt, autoClosedAt) {
            val started = model.startedAt ?: return@LaunchedEffect
            if (autoClosedAt == started) return@LaunchedEffect
            val remaining = JournalPolicy.autoCloseRemaining(model.endedAt, SystemClock.elapsedRealtime())
                ?: return@LaunchedEffect
            // StartedAt/endedAt key changes cancel the old countdown.
            // A manual opening is persistent; only the automatic preview expires.
            delay(remaining)
            autoClosedAt = started
        }
        LaunchedEffect(model.busy) {
            if (model.busy) workspaceScroll.scrollTo(0)
        }
        LaunchedEffect(journalViewport.paused, journalViewport.searching) {
            if (journalPreview && (journalViewport.paused || journalViewport.searching)) {
                if (compactJournalLayout) journalOpen = true else journalExpanded = true
                autoClosedAt = model.startedAt
            }
        }
        var diagnostics by rememberSaveable { mutableStateOf(false) }
        var updates by rememberSaveable { mutableStateOf(false) }
        var rules by rememberSaveable { mutableStateOf(false) }
        var confirmModify by remember { mutableStateOf(false) }
        var strictModify by remember { mutableStateOf(false) }
        var actionsMenu by remember { mutableStateOf(false) }
        var confirmCompatible by remember { mutableStateOf(false) }
        var reportDetails by rememberSaveable { mutableStateOf(false) }
        var pendingSourceAction by rememberSaveable { mutableStateOf<String?>(null) }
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
        Box(Modifier.fillMaxSize().background(studioPageBrush())) {
            Column(Modifier.fillMaxSize().safeDrawingPadding().padding(12.dp)) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            StudioBrandIcon(30.dp)
                            Wordmark(compact = true)
                        }
                        AnimatedVisibility(!model.busy, enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                            exit = fadeOut(tween(180)) + shrinkVertically(tween(320))) {
                            TextButton(onClick = { updates = true },enabled = !model.locked,contentPadding = PaddingValues(0.dp)) {
                                Text("Сборка ${model.installedBuild} · Обновления", color = colors.primary, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.Medium)
                            }
                        }
                    }
                    AnimatedVisibility(!model.busy, enter = fadeIn(tween(320)) + expandHorizontally(tween(320)),
                        exit = fadeOut(tween(180)) + shrinkHorizontally(tween(320))) {
                    Row {
                    IconButton(onClick = { diagnostics = true },enabled = !model.locked,
                        colors = IconButtonDefaults.iconButtonColors(contentColor = colors.onBackground, disabledContentColor = colors.onSurfaceVariant)) {
                        Icon(androidx.compose.material.icons.Icons.Default.Info,contentDescription = "Диагностика Android")
                    }
                    IconButton(onClick = { settings = true },
                        colors = IconButtonDefaults.iconButtonColors(contentColor = colors.onBackground)) {
                        Icon(androidx.compose.material.icons.Icons.Default.Settings,contentDescription = "Настройки")
                    }
                    }
                    }
                }
                AnimatedContent(
                    targetState = model.source,
                    contentKey = { it != null },
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                    transitionSpec = {
                        (fadeIn(tween(320, easing = FastOutSlowInEasing)) +
                            slideInVertically(tween(320)) { it / 35 })
                            .togetherWith(fadeOut(tween(220)) + slideOutVertically(tween(220)) { -it / 45 })
                            .using(SizeTransform(clip = true))
                    },
                    label = "welcome-workspace"
                ) { source ->
                    if (source == null) {
                        WelcomeScreen(model) { pick.launch(arrayOf("*/*")) }
                    } else {
                        run {
                            BoxWithConstraints(Modifier.fillMaxSize()) {
                                // Reserve space for the entire journal panel, including tabs and tools.
                                // Never enforce a minimum height larger than the available workspace.
                                val journalHeight = ((maxHeight * 0.43f).coerceAtMost(348.dp) - 48.dp).coerceAtLeast(0.dp)
                                val compactJournal = journalHeight < 150.dp
                                SideEffect { compactJournalLayout = compactJournal }
                                Column(Modifier.fillMaxSize().studioPanel(RoundedCornerShape(22.dp))) {
                                    Column(Modifier.weight(1f).fillMaxWidth()
                                        .verticalScroll(workspaceScroll).padding(14.dp),
                                        verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (source.icon != null) Image(source.icon.asImageBitmap(), contentDescription = "Иконка исходного приложения", modifier = Modifier.size(48.dp).clip(RoundedCornerShape(10.dp))) else Glyph("APK")
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text(model.profile?.title ?: source.identity.optString("package"), fontWeight = FontWeight.SemiBold)
                                Text(listOf(source.identity.optString("versionName", ""), source.identity.optString("versionCode", ""), source.name).filter { it.isNotBlank() }.joinToString(" · "), style = MaterialTheme.typography.bodySmall)
                            }
                        }
                        AnimatedVisibility(!model.busy, enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                            exit = fadeOut(tween(180)) + shrinkVertically(tween(320))) {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedButton(onClick = {
                                if (model.hasUnsavedOutput) pendingSourceAction = "replace"
                                else pick.launch(arrayOf("*/*"))
                            }, enabled = model.ready && !model.locked, modifier = Modifier.weight(1f)) { Text("Заменить файл…") }
                            OutlinedButton(onClick = model::verifyArchive, enabled = model.ready && !model.locked, modifier = Modifier.weight(1f)) { Text("Проверить CRC") }
                        }
                        TextButton(onClick = {
                            if (model.hasUnsavedOutput) pendingSourceAction = "close"
                            else model.closeSource()
                        }, enabled = !model.locked) { Text("Закрыть исходный файл") }
                        }
                        }
                    HorizontalDivider(color = colors.outlineVariant)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (model.busy) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                        else if (model.error != null) Text("!", color = colors.error, fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(horizontal = 8.dp))
                        else Glyph(if (model.ready) "✓" else "!")
                        Spacer(Modifier.width(8.dp))
                        Text(if (model.error != null) "Ошибка обработки" else if (model.status.isNotBlank()) model.status
                            else if (model.busy) "Распознавание…" else if (model.ready) "Ядро подключено" else "Ядро недоступно",
                            color = if (model.error != null) colors.error else colors.onSurface,
                            fontWeight = FontWeight.SemiBold)
                    }
                    if (model.activity.isNotBlank()) Text(model.activity,style = MaterialTheme.typography.bodySmall,maxLines = 2,
                        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    model.error?.let { Text(it, color = colors.error, style = MaterialTheme.typography.bodySmall) }
                    if (!model.ready && !model.locked) OutlinedButton(onClick = model::loadCatalog) { Text("Повторить") }
                    AnimatedVisibility(!model.busy, enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                        exit = fadeOut(tween(180)) + shrinkVertically(tween(320))) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    HorizontalDivider(color = colors.outlineVariant)
                    AnimatedContent(
                        targetState = if (model.universalMode) 2 else if (model.profile != null) 1 else 0,
                        transitionSpec = { fadeIn(tween(320)) togetherWith fadeOut(tween(180)) },
                        label = "patch-panel"
                    ) { panel ->
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (panel == 2) {
                            UniversalPanel(model)
                        } else if (panel == 1) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Модификации", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.weight(1f))
                        Text("${model.selected.size} из ${model.profile?.rules?.size ?: 0} выбрано", color = colors.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                    }
                    val enabled = model.profile != null && !model.locked
                    Preset("Рекомендуемые", "Подбор для этого приложения", enabled, enabled && model.selected == model.profile?.recommended, model::recommended)
                    Preset("Все патчи", "Расширенная обработка", enabled, enabled && model.selected == model.profile?.compatible, model::allCompatible)
                    Preset("Настроить", "Выбор отдельных правил", enabled, enabled && model.selected != model.profile?.recommended && model.selected != model.profile?.compatible) { rules = true }
                    if (model.isGis) GisAdvancedPanel(model)
                    if (model.canUseUniversal) OutlinedButton(onClick = { model.updateUniversalMode(true) },enabled = !model.locked) {
                        Text("Универсальный аудит приватности")
                    }
                        } else {
                            Text("Модификации", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            Text("Для этого приложения нет готового профиля.", color = colors.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                            if (model.canUseUniversal) OutlinedButton(onClick = { model.updateUniversalMode(true) }, enabled = !model.locked) {
                                Text("Универсальный аудит приватности")
                            }
                        }
                        }
                    }
                    Text("Результат подписывается локальным ключом.", color = colors.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                    }
                    }
                    AnimatedVisibility(visible = model.report != null && !model.busy,
                        enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                        exit = fadeOut(tween(180)) + shrinkVertically(tween(220))) {
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        model.report?.let { report ->
                        HorizontalDivider(color = colors.outlineVariant)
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
                        }
                    }
                }
                                    HorizontalDivider(color = colors.outlineVariant)
                                    CollapsibleJournal(model, viewport = journalViewport,
                                        expanded = journalExpanded || journalPreview,
                                        fullscreen = journalOpen || (journalPreview && compactJournalLayout), compact = compactJournal, height = journalHeight,
                                        toggle = {
                                            if (compactJournal) journalOpen = true
                                            else journalExpanded = !(journalExpanded || journalPreview)
                                            autoClosedAt = model.startedAt
                                        },
                                        open = { autoClosedAt = model.startedAt; journalOpen = true },
                                        save = { saveLog.launch("VK-Patch.log") })
                                }
                            }
                        }
                    }
                }
                Column(Modifier.fillMaxWidth().padding(top = 8.dp),verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AnimatedVisibility(visible = model.source != null,
                        enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                        exit = fadeOut(tween(180)) + shrinkVertically(tween(220))) {
                    Column(Modifier.fillMaxWidth().padding(bottom = 2.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HorizontalDivider(color = colors.outlineVariant)
                    AnimatedVisibility(visible = model.busy || model.total > 0 || model.error != null,
                        enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                        exit = fadeOut(tween(180)) + shrinkVertically(tween(320))) {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { StageTrack(model) }
                    }
                    AnimatedVisibility(visible = !model.busy,
                        enter = fadeIn(tween(320)) + expandVertically(tween(320, easing = FastOutSlowInEasing)),
                        exit = fadeOut(tween(180)) + shrinkVertically(tween(320, easing = FastOutSlowInEasing))) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = model::analyze, enabled = model.canAnalyze, modifier = Modifier.weight(1f).heightIn(min = 48.dp),
                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 10.dp),
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = colors.onBackground, disabledContentColor = colors.onSurfaceVariant)) { Text("Анализ APK", textAlign = TextAlign.Center) }
                        Box(Modifier.weight(1.35f)) { Primary(if (model.busy) "Обработка…" else "Модифицировать", model.canModify) { strictModify = false; confirmModify = true } }
                        Box {
                            TextButton(onClick = { actionsMenu = true },enabled = model.canAnalyzeDEX || (model.canModify && !model.universalMode),contentPadding = PaddingValues(0.dp),modifier = Modifier.width(48.dp)) { Text("⋯",fontSize = 22.sp) }
                            DropdownMenu(actionsMenu,{ actionsMenu = false }) {
                                DropdownMenuItem(text = { Text("Бинарный анализ DEX") }, enabled = model.canAnalyzeDEX, onClick = { actionsMenu = false; model.analyzeDEX() })
                                DropdownMenuItem(text = { Text("Требовать совпадения всех категорий") }, enabled = model.canModify && !model.universalMode, onClick = { actionsMenu = false; strictModify = true; confirmModify = true })
                            }
                        }
                    }
                    }
                    }
                    }
                    if (model.source == null) {
                        HorizontalDivider(color = colors.outlineVariant)
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            if (model.busy) CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                            else Text(if (model.ready) "✓" else "!", color = if (model.ready) colors.primary else colors.error)
                            Spacer(Modifier.width(8.dp))
                            Text(if (model.busy) "Подготовка…" else if (model.ready) "Ядро подключено" else "Ядро недоступно",
                                Modifier.weight(1f), style = MaterialTheme.typography.bodySmall)
                            Text("ARM64 · Dev", color = colors.onSurfaceVariant, style = MaterialTheme.typography.labelSmall)
                        }
                    }
                }
            }
        }
        pendingSourceAction?.let { action ->
            AlertDialog(onDismissRequest = { pendingSourceAction = null },
                title = { Text("Результат не сохранён") },
                text = { Text("Сохраните готовый APK/APKS перед закрытием или заменой исходного файла. Продолжение без сохранения удалит временный результат.") },
                confirmButton = {
                    TextButton(onClick = {
                        pendingSourceAction = null
                        if (action == "replace") pick.launch(arrayOf("*/*")) else model.closeSource()
                    }, enabled = !model.locked) { Text("Без сохранения") }
                },
                dismissButton = {
                    TextButton(onClick = { pendingSourceAction = null; saveOutput.launch(model.outputName) },
                        enabled = model.hasOutput && !model.locked) { Text("Сохранить") }
                })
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
            StudioSurface(shape = RoundedCornerShape(22.dp)) {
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
        if ((journalOpen || (journalPreview && compactJournalLayout)) && model.source != null) StudioJournal(model, viewport = journalViewport,
            save = { saveLog.launch("VK-Patch.log") }, close = { journalOpen = false; autoClosedAt = model.startedAt })
        if (updates) StudioUpdates { updates = false }
        if (diagnostics) AndroidDiagnostics(model.profiles) { diagnostics = false }
        if (settings) StudioSettings(model) { settings = false }
        }
    }
}

@Composable
private fun WelcomeScreen(model: StudioModel, choose: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    // A real start screen: no presets, disabled modification buttons or empty log.
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 520.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(8.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Column(Modifier.fillMaxWidth().studioPanel(RoundedCornerShape(24.dp)).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                StudioBrandIcon(64.dp)
                Wordmark()
                Text("Выберите APK, APKS или .apk.zip", style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
                Text("ВКонтакте, VK Видео, 2ГИС, MAX и Яндекс Браузер",
                    color = colors.onSurfaceVariant, style = MaterialTheme.typography.bodySmall,
                    textAlign = TextAlign.Center)
                AnimatedVisibility(!model.busy, enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                    exit = fadeOut(tween(180)) + shrinkVertically(tween(320))) {
                    Primary("Открыть файл…", model.ready && !model.locked, icon = R.drawable.ic_open_file, action = choose)
                }
                AnimatedVisibility(model.busy, enter = fadeIn(tween(320)) + expandVertically(tween(320)),
                    exit = fadeOut(tween(180)) + shrinkVertically(tween(320))) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Подготовка…", color = colors.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                        LinearProgressIndicator(Modifier.fillMaxWidth())
                    }
                }
                model.error?.let { Text(it, color = colors.error, style = MaterialTheme.typography.bodySmall) }
                if (!model.ready && !model.locked) OutlinedButton(onClick = model::loadCatalog) { Text("Повторить подключение") }
            }
            Text("Локальная обработка  ·  Проверка целостности", color = colors.onSurfaceVariant,
                style = MaterialTheme.typography.bodySmall, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun Wordmark(compact: Boolean = false) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        val colors = MaterialTheme.colorScheme
        // BasicText retains the brush instead of resolving a Material text color.
        BasicText("VK", style = TextStyle(brush = Brush.horizontalGradient(listOf(colors.primary, colors.secondary)), fontWeight = FontWeight.Black, fontSize = if (compact) 21.sp else 25.sp, letterSpacing = (-1.6).sp))
        Text("Patch", color = colors.onSurface, fontWeight = FontWeight.Bold, fontSize = if (compact) 21.sp else 25.sp, letterSpacing = (-1.2).sp)
        if (!compact) Text("STUDIO", color = colors.onSurfaceVariant, fontFamily = FontFamily.Monospace, fontSize = 11.sp, letterSpacing = 2.1.sp)
    }
}
@Composable
private fun Glyph(text: String) {
    Box(Modifier.size(40.dp).clip(RoundedCornerShape(11.dp)).background(studioActionBrush(true)), contentAlignment = Alignment.Center) {
        Text(text, color = Color.White, fontWeight = FontWeight.Bold, fontSize = if (text == "APK") 12.sp else 20.sp)
    }
}
@Composable
private fun Primary(title: String, enabled: Boolean, icon: Int? = null, action: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(12.dp)
    val fill = studioActionBrush(enabled)
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed && enabled) 0.98f else 1f,
        animationSpec = tween(150, easing = FastOutSlowInEasing), label = "button-press")
    Box(Modifier.fillMaxWidth().scale(scale).clip(shape).background(fill)
        .border(1.dp, if (enabled) Color.Transparent else colors.outlineVariant, shape)
        .clickable(interactionSource = interaction, indication = LocalIndication.current,
            enabled = enabled, role = Role.Button, onClick = action).heightIn(min = 48.dp)
        .padding(horizontal = 8.dp, vertical = 12.dp), contentAlignment = Alignment.Center) {
        val foreground = if (enabled) Color.White else colors.onSurfaceVariant
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (icon != null) Icon(painterResource(icon), contentDescription = null, tint = foreground, modifier = Modifier.size(22.dp))
            Text(title, color = foreground, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, textAlign = TextAlign.Center)
        }
    }
}
@Composable
private fun Preset(title: String, detail: String, enabled: Boolean, active: Boolean, action: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(12.dp)
    Row(Modifier.fillMaxWidth().clip(shape)
        .background(studioCardBrush(raised = true, selected = active))
        .border(1.dp, if (active) colors.primary else colors.outlineVariant, shape)
        .clickable(enabled = enabled, role = Role.RadioButton, onClick = action)
        .heightIn(min = 60.dp).padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
        RadioButton(active, onClick = null, enabled = enabled,
            colors = RadioButtonDefaults.colors(selectedColor = colors.primary,
                unselectedColor = colors.onSurfaceVariant, disabledSelectedColor = colors.onSurfaceVariant,
                disabledUnselectedColor = colors.outline))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = if (active) colors.onPrimaryContainer else colors.onSurface,
                fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodyLarge)
            Text(detail, color = if (active) colors.onPrimaryContainer else colors.onSurfaceVariant,
                style = MaterialTheme.typography.bodySmall)
        }
    }
}

@Composable
internal fun JournalMetrics(model: StudioModel) {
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
internal fun StageTrack(model: StudioModel) {
    val total = model.total
    val done = model.step.coerceIn(0,total)
    val color = when {
        model.error != null -> MaterialTheme.colorScheme.error
        total > 0 && done == total -> MaterialTheme.colorScheme.primary
        !model.busy && total > 0 -> MaterialTheme.colorScheme.secondary
        else -> MaterialTheme.colorScheme.primary
    }
    Row(Modifier.fillMaxWidth(),verticalAlignment = Alignment.CenterVertically) {
        Text(if (model.error != null) "Ошибка обработки" else if (total > 0) "Выполнено $done из $total · Осталось ${total-done}" else if (model.busy) "Подготовка…" else "Ожидание запуска",
            Modifier.weight(1f),style = MaterialTheme.typography.bodySmall,fontWeight = FontWeight.Medium)
        Text(if (model.error != null) "!" else if (total > 0) "${done*100/total}%" else "—",color = color,fontWeight = FontWeight.SemiBold)
    }
    Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        repeat(if (total > 0) total else 8) { i ->
            Box(Modifier.weight(1f).height(7.dp).clip(RoundedCornerShape(8.dp)).background(
                when {
                    i < done -> if (model.error != null) color else lerp(
                        MaterialTheme.colorScheme.primary, MaterialTheme.colorScheme.secondary,
                        i.toFloat() / (total - 1).coerceAtLeast(1))
                    total > 0 && model.busy && i == done -> color.copy(alpha = .4f)
                    else -> MaterialTheme.colorScheme.outlineVariant
                }))
        }
    }
}
