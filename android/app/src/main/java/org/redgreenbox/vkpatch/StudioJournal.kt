package org.redgreenbox.vkpatch

import androidx.compose.foundation.*
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.ui.unit.Dp
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.ui.semantics.Role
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
private fun JournalRow(entry: JournalEntry, timestamps: Boolean, highlighted: Boolean = false) {
    val fontSize = JournalPolicy.FONT_SP
    val scheme = MaterialTheme.colorScheme
    val highlight by animateFloatAsState(if (highlighted) 0.12f else 0f,
        animationSpec = tween(if (highlighted) 90 else 320), label = "journal-highlight")
    Row(Modifier.fillMaxWidth()
        .background(scheme.primary.copy(alpha = highlight))
        .padding(horizontal = 6.dp, vertical = 1.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.Top) {
        if (timestamps) Text(entry.timestamp, color = scheme.onSurfaceVariant,
            fontFamily = FontFamily.Monospace, fontSize = fontSize.sp, lineHeight = (fontSize + 3).sp)
        Text(marker(entry.level), color = levelColor(entry.level), fontFamily = FontFamily.Monospace,
            fontWeight = FontWeight.Bold, fontSize = fontSize.sp, lineHeight = (fontSize + 3).sp)
        Text(entry.text, modifier = Modifier.weight(1f), color = levelColor(entry.level),
            fontFamily = FontFamily.Monospace, fontSize = fontSize.sp, lineHeight = (fontSize + 3).sp,
            fontWeight = if (entry.level == JournalLevel.INFO) FontWeight.Normal else FontWeight.SemiBold)
    }
}

/** One filter, pause flag and scroll position for both presentations. */
internal class JournalViewport(val list: LazyListState) {
    var filter by mutableStateOf(JournalFilter.ALL)
    var query by mutableStateOf("")
    var paused by mutableStateOf(false)
    var searching by mutableStateOf(false)
    var jump by mutableIntStateOf(0)
    var consumedJump by mutableIntStateOf(0)
    fun latest(model: StudioModel) {
        filter = JournalFilter.ALL
        query = ""
        paused = false
        searching = false
        model.setJournalOption("followJournal", true)
        jump++
    }
}

@Composable
internal fun rememberJournalViewport(model: StudioModel): JournalViewport {
    val list = rememberLazyListState()
    val viewport = remember(list) { JournalViewport(list) }
    LaunchedEffect(model.startedAt) {
        if (model.startedAt != null && model.busy) {
            viewport.filter = JournalFilter.ALL
            viewport.query = ""
            viewport.paused = false
        }
    }
    return viewport
}

@Composable
private fun JournalTabs(viewport: JournalViewport) {
    val scheme = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(9.dp)
    Row(Modifier.fillMaxWidth().clip(shape).background(scheme.surfaceVariant)
        .selectableGroup().padding(3.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        JournalFilter.entries.forEach { option ->
            val selected = viewport.filter == option
            Box(Modifier.weight(1f).clip(shape)
                .background(if (selected) studioCardBrush(raised = true, selected = true) else androidx.compose.ui.graphics.SolidColor(Color.Transparent))
                .selectable(selected = selected, role = Role.Tab, onClick = {
                    viewport.filter = option
                    if (option != JournalFilter.ALL) viewport.paused = true
                }).heightIn(min = 40.dp).padding(horizontal = 4.dp),
                contentAlignment = Alignment.Center) {
                Text(option.title, fontSize = 12.sp, maxLines = 1,
                    color = if (selected) scheme.onPrimaryContainer else scheme.onSurfaceVariant,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
            }
        }
    }
}

@Composable
private fun JournalContent(model: StudioModel, viewport: JournalViewport, save: () -> Unit,
                           modifier: Modifier = Modifier, live: Boolean = true) {
    val scheme = MaterialTheme.colorScheme
    val visible = if (viewport.filter == JournalFilter.ALL && viewport.query.isBlank()) model.journal
        else model.journal.filter { JournalPolicy.matches(it, viewport.filter, viewport.query) }
    val count = visible.size
    val tail = visible.lastOrNull()?.id
    val following = JournalPolicy.follows(live, model.followJournal, viewport.paused, viewport.filter, viewport.query)
    var menu by remember { mutableStateOf(false) }
    var highlighted by remember { mutableStateOf<Long?>(null) }

    // Same semantics as the macOS viewport: scroll only on new content,
    // resuming follow, or an explicit jump. Never animate scrolling itself.
    LaunchedEffect(tail, count, following, viewport.jump) {
        val explicit = viewport.jump != viewport.consumedJump
        if (live && JournalPolicy.shouldRevealTail(explicit, following, count)) {
            viewport.list.requestScrollToItem(count)
            if (explicit) viewport.consumedJump = viewport.jump
        }
    }
    LaunchedEffect(tail, following, model.animateJournal, model.busy) {
        highlighted = if (following && model.busy && model.animateJournal) tail else null
        if (highlighted != null) { delay(120); highlighted = null }
    }

    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        JournalTabs(viewport)
        AnimatedVisibility(visible = viewport.searching, enter = fadeIn(tween(320)) + expandVertically(tween(320)),
            exit = fadeOut(tween(180)) + shrinkVertically(tween(220))) {
            OutlinedTextField(viewport.query, onValueChange = { viewport.query = it; viewport.paused = true },
                modifier = Modifier.fillMaxWidth(), singleLine = true,
                label = { Text("Поиск по журналу") },
                trailingIcon = { TextButton(onClick = { viewport.query = ""; viewport.searching = false }) { Text("×") } })
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("$count / ${model.journal.size}", Modifier.weight(1f), style = MaterialTheme.typography.labelSmall,
                color = scheme.onSurfaceVariant)
            val liveColor by animateColorAsState(if (following) levelColor(JournalLevel.SUCCESS) else scheme.onSurfaceVariant,
                animationSpec = tween(220), label = "live-color")
            Row(Modifier.clip(RoundedCornerShape(9.dp))
                .selectable(selected = following, role = Role.Switch, onClick = {
                    if (following) viewport.paused = true else viewport.latest(model)
                }).heightIn(min = 40.dp).padding(horizontal = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(7.dp).clip(RoundedCornerShape(50)).background(liveColor))
                Text("Прямой эфир", color = liveColor, style = MaterialTheme.typography.labelSmall,
                    fontWeight = if (following) FontWeight.SemiBold else FontWeight.Normal, maxLines = 1)
            }
            Box {
                TextButton(onClick = { menu = true }, contentPadding = PaddingValues(horizontal = 8.dp)) { Text("⋯", fontSize = 20.sp) }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text("Поиск") }, onClick = {
                        menu = false; viewport.searching = true; viewport.paused = true
                    })
                    DropdownMenuItem(text = { Text("Копировать весь журнал") }, onClick = { menu = false; model.copyJournal() },
                        enabled = model.journal.isNotEmpty())
                    DropdownMenuItem(text = { Text("Сохранить журнал") }, onClick = { menu = false; save() },
                        enabled = model.journal.isNotEmpty())
                    DropdownMenuItem(text = { Text("Очистить") }, onClick = { menu = false; model.clearJournal() },
                        enabled = !model.locked && model.journal.isNotEmpty())
                }
            }
        }
        val manualReview by rememberUpdatedState(newValue = { viewport.paused = true })
        Box(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(10.dp))
            .background(scheme.surface).border(1.dp, scheme.outlineVariant, RoundedCornerShape(10.dp))) {
            if (count == 0) {
                Text(if (model.journal.isEmpty()) "Журнал пока пуст" else "Нет подходящих строк",
                    Modifier.align(Alignment.Center).padding(6.dp), color = scheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall)
            } else SelectionContainer {
                LazyColumn(state = viewport.list, modifier = Modifier.fillMaxSize().pointerInput(Unit) {
                    awaitEachGesture {
                        awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                        manualReview()
                    }
                }, contentPadding = PaddingValues(vertical = 3.dp)) {
                    items(visible, key = { it.id }) { entry ->
                        JournalRow(entry, model.journalTimestamps, highlighted == entry.id)
                    }
                    item(key = "journal-tail") { Spacer(Modifier.height(1.dp)) }
                }
            }
        }
    }
}

@Composable
internal fun CollapsibleJournal(model: StudioModel, viewport: JournalViewport, expanded: Boolean, fullscreen: Boolean,
                                compact: Boolean, height: Dp, toggle: () -> Unit, open: () -> Unit, save: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Column(Modifier.fillMaxWidth().padding(horizontal = 10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).clickable(onClick = toggle).heightIn(min = 48.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(if (expanded && !compact && !fullscreen) "▾" else "▸", color = scheme.primary)
                Text("Журнал · ${model.journal.size}", fontWeight = FontWeight.SemiBold)
            }
            AnimatedVisibility(expanded || compact, enter = fadeIn(tween(220)) + expandHorizontally(tween(320)),
                exit = fadeOut(tween(180)) + shrinkHorizontally(tween(320))) {
                TextButton(onClick = open) { Text("На весь экран") }
            }
        }
        // Only one LazyColumn is mounted at a time (inline or fullscreen).
        // Size animation is confined to this bounded panel, not the footer.
        if (!compact && !fullscreen) {
            AnimatedVisibility(visible = expanded,
                enter = fadeIn(tween(320)) + expandVertically(tween(320, easing = FastOutSlowInEasing)),
                exit = fadeOut(tween(220)) + shrinkVertically(tween(320, easing = FastOutSlowInEasing))) {
                JournalContent(model, viewport, save, Modifier.fillMaxWidth().height(height), live = expanded)
            }
        }
    }
}

@Composable
internal fun StudioJournal(model: StudioModel, viewport: JournalViewport, save: () -> Unit, close: () -> Unit) {
    Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        StudioSurface(Modifier.fillMaxSize().safeDrawingPadding().imePadding().padding(8.dp), RoundedCornerShape(22.dp)) {
            Column(Modifier.fillMaxSize().padding(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Журнал выполнения", Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    TextButton(onClick = close) { Text("Свернуть") }
                }
                JournalMetrics(model)
                Spacer(Modifier.height(8.dp))
                JournalContent(model, viewport, save, Modifier.weight(1f).fillMaxWidth())
                StageTrack(model)
            }
        }
    }
}
