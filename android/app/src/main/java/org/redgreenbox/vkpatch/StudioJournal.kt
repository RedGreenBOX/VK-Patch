package org.redgreenbox.vkpatch

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.delay

@Composable
private fun levelColor(level: JournalLevel): Color {
    val scheme = MaterialTheme.colorScheme
    val dark = scheme.surface.luminance() < 0.3f
    return when (level) {
        JournalLevel.STAGE -> scheme.primary
        JournalLevel.SUCCESS -> if (dark) Color(0xFF91E5AD) else Color(0xFF176B36)
        JournalLevel.WARNING -> if (dark) Color(0xFFFFCF85) else Color(0xFF895000)
        JournalLevel.ERROR -> scheme.error
        JournalLevel.INFO -> scheme.onSurface
    }
}

private fun marker(level: JournalLevel): String = when (level) {
    JournalLevel.STAGE -> "◆"
    JournalLevel.SUCCESS -> "✓"
    JournalLevel.WARNING -> "!"
    JournalLevel.ERROR -> "×"
    JournalLevel.INFO -> "·"
}

@Composable
private fun JournalRow(entry: JournalEntry, timestamps: Boolean, fontSize: Int, highlighted: Boolean = false) {
    val scheme = MaterialTheme.colorScheme
    Row(Modifier.fillMaxWidth()
        .background(if (highlighted) scheme.primary.copy(alpha = 0.10f) else Color.Transparent)
        .padding(horizontal = 10.dp, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.Top) {
        if (timestamps) Text(entry.timestamp, color = scheme.onSurfaceVariant,
            fontFamily = FontFamily.Monospace, fontSize = (fontSize - 1).sp, lineHeight = (fontSize + 5).sp)
        Text(marker(entry.level), color = levelColor(entry.level), fontFamily = FontFamily.Monospace,
            fontWeight = FontWeight.Bold, fontSize = fontSize.sp, lineHeight = (fontSize + 5).sp)
        Text(entry.text, modifier = Modifier.weight(1f), color = levelColor(entry.level),
            fontFamily = FontFamily.Monospace, fontSize = fontSize.sp, lineHeight = (fontSize + 5).sp,
            fontWeight = if (entry.level == JournalLevel.INFO) FontWeight.Normal else FontWeight.SemiBold)
    }
}

@Composable
internal fun JournalPreview(model: StudioModel, open: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Column(Modifier.fillMaxWidth().studioPanel(RoundedCornerShape(14.dp), raised = true).padding(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Журнал выполнения", Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
            TextButton(onClick = open) { Text("Открыть") }
        }
        JournalMetrics(model)
        HorizontalDivider(Modifier.padding(vertical = 8.dp), color = scheme.outlineVariant)
        val latest = model.journal.lastOrNull()
        if (latest == null) Text("Выберите APK и начните обработку.", color = scheme.onSurfaceVariant,
            style = MaterialTheme.typography.bodySmall)
        else Text(latest.text, color = levelColor(latest.level), fontFamily = FontFamily.Monospace,
            style = MaterialTheme.typography.bodySmall, maxLines = 3, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
internal fun StudioJournal(model: StudioModel, save: () -> Unit, close: () -> Unit) {
    var filter by rememberSaveable { mutableStateOf(JournalFilter.ALL.name) }
    var query by rememberSaveable { mutableStateOf("") }
    var paused by rememberSaveable { mutableStateOf(false) }
    var jump by remember { mutableIntStateOf(0) }
    var consumedJump by remember { mutableIntStateOf(0) }
    var fontMenu by remember { mutableStateOf(false) }
    var highlightedId by remember { mutableStateOf<Long?>(null) }
    val state = rememberLazyListState()
    val active = model.busy
    val currentFilter = JournalFilter.valueOf(filter)
    val following = JournalPolicy.follows(active, model.followJournal, paused, currentFilter, query)
    val visible = if (currentFilter == JournalFilter.ALL && query.isBlank()) model.journal
        else model.journal.filter { JournalPolicy.matches(it, currentFilter, query) }
    val tail = visible.lastOrNull()?.id
    val count = visible.size
    fun latest() {
        filter = JournalFilter.ALL.name
        query = ""
        paused = false
        if (active) model.setJournalOption("followJournal", true)
        jump++
    }
    LaunchedEffect(model.startedAt) {
        if (active) { paused = false; filter = JournalFilter.ALL.name; query = "" }
    }
    // One immediate tail reveal after append, never competing animations.
    LaunchedEffect(tail, count, following, jump) {
        val explicit = jump != consumedJump
        if (explicit) consumedJump = jump
        if ((explicit || following) && count > 0) state.scrollToItem(count)
    }
    LaunchedEffect(tail, active, model.animateJournal, following) {
        highlightedId = if (active && model.animateJournal && following) tail else null
        if (highlightedId != null) {
            delay(320)
            highlightedId = null
        }
    }
    Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        StudioSurface(Modifier.fillMaxSize().safeDrawingPadding().padding(8.dp), RoundedCornerShape(22.dp)) {
            Column(Modifier.fillMaxSize().padding(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Журнал выполнения", Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    TextButton(onClick = close) { Text("Закрыть") }
                }
                JournalMetrics(model)
                Spacer(Modifier.height(8.dp))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    JournalFilter.entries.forEach { option ->
                        FilterChip(selected = currentFilter == option, onClick = {
                            filter = option.name
                            paused = true
                        }, label = { Text(option.title) }, modifier = Modifier.weight(1f))
                    }
                }
                OutlinedTextField(value = query, onValueChange = { query = it; paused = true },
                    modifier = Modifier.fillMaxWidth(), singleLine = true,
                    label = { Text("Поиск по журналу") },
                    trailingIcon = { if (query.isNotEmpty()) TextButton(onClick = { query = "" }) { Text("×") } })
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("${visible.size} / ${model.journal.size} строк", Modifier.weight(1f),
                        style = MaterialTheme.typography.bodySmall)
                    Text(if (following) "● Прямой эфир" else "○ Просмотр",
                        color = if (following) levelColor(JournalLevel.SUCCESS) else MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall)
                    Box {
                        TextButton(onClick = { fontMenu = true }) { Text("Аа") }
                        DropdownMenu(expanded = fontMenu, onDismissRequest = { fontMenu = false }) {
                            JournalPolicy.fontSizes.forEach { size ->
                                DropdownMenuItem(text = { Text("$size sp") }, onClick = {
                                    model.updateJournalFontSize(size); fontMenu = false
                                })
                            }
                        }
                    }
                }
                val manualReview by rememberUpdatedState(newValue = { paused = true })
                Box(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surface)
                    .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(12.dp))) {
                    if (visible.isEmpty()) {
                        Text(if (model.journal.isEmpty()) "Журнал пока пуст" else "Нет подходящих строк",
                            Modifier.align(Alignment.Center), color = MaterialTheme.colorScheme.onSurfaceVariant)
                    } else {
                        SelectionContainer {
                            LazyColumn(state = state, modifier = Modifier.fillMaxSize().pointerInput(Unit) {
                                awaitEachGesture {
                                    awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                                    manualReview()
                                }
                            }, contentPadding = PaddingValues(vertical = 6.dp)) {
                                items(visible, key = { it.id }) { entry ->
                                    JournalRow(entry, model.journalTimestamps, model.journalFontSize,
                                        highlighted = highlightedId == entry.id)
                                }
                                item(key = "journal-tail") { Spacer(Modifier.height(1.dp)) }
                            }
                        }
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = { if (following) paused = true else latest() },
                        enabled = model.journal.isNotEmpty()) { Text(if (following) "Пауза" else "К концу ↓") }
                    TextButton(onClick = model::copyJournal, enabled = model.journal.isNotEmpty()) { Text("Копировать") }
                    TextButton(onClick = save, enabled = model.journal.isNotEmpty()) { Text("Сохранить") }
                }
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("Удержание строки — выделение", Modifier.weight(1f), style = MaterialTheme.typography.bodySmall)
                    TextButton(onClick = model::clearJournal, enabled = !model.locked && model.journal.isNotEmpty()) { Text("Очистить") }
                }
                StageTrack(model)
            }
        }
    }
}
