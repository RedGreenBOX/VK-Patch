package org.redgreenbox.vkpatch

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.json.JSONArray
import org.json.JSONObject

private fun JSONArray?.strings(): List<String> = this?.let { array -> List(array.length()) { array.getString(it) } }.orEmpty()

@Composable
internal fun StudioReport(model: StudioModel,export: () -> Unit,close: () -> Unit) {
    val summary = model.reportSummary ?: return
    val report = model.report ?: return
    var query by remember { mutableStateOf("") }
    var onlyProblems by remember { mutableStateOf(false) }
    val cards = remember(summary) {
        val array = summary.optJSONArray("compatibility")
        List(array?.length() ?: 0) { i -> array!!.getJSONObject(i) }
    }
    val diagnostics = remember(summary) { summary.optJSONArray("diagnosticLines").strings() }
    val filtered = remember(cards,query,onlyProblems) {
        cards.filter { card ->
            (!onlyProblems || !card.optBoolean("compatible")) &&
                (query.isBlank() || card.optString("title").contains(query,true) ||
                    card.optString("status").contains(query,true) ||
                    card.optJSONArray("lines").strings().any { it.contains(query,true) })
        }
    }
    val lines = remember(diagnostics,query) { diagnostics.filter { query.isBlank() || it.contains(query,true) } }
    Dialog(onDismissRequest = close,properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize().safeDrawingPadding().padding(10.dp),shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.padding(14.dp),verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Отчёт совместимости",fontWeight = FontWeight.Bold,style = MaterialTheme.typography.titleLarge)
                Text(summary.optString("analysisSummary"),style = MaterialTheme.typography.bodyMedium)
                Text("Файлов: "+report.optInt("scannedFiles")+" · Пропущено: "+report.optInt("skippedFiles")+
                    " · Кандидатов: "+(report.optJSONArray("candidates")?.length() ?: 0),style = MaterialTheme.typography.bodySmall)
                OutlinedTextField(query,{ query = it },modifier = Modifier.fillMaxWidth(),singleLine = true,
                    label = { Text("Поиск по отчёту") })
                if (cards.isNotEmpty()) Row(verticalAlignment = Alignment.CenterVertically) {
                    FilterChip(onlyProblems,{ onlyProblems = !onlyProblems },label = { Text("Только проблемы") })
                    Spacer(Modifier.width(10.dp))
                    Text("${filtered.size} из ${cards.size}",style = MaterialTheme.typography.bodySmall)
                }
                LazyColumn(Modifier.weight(1f).fillMaxWidth(),verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(filtered,key = { it.getString("id") }) { item -> CompatibilityCard(item,query) }
                    if (!onlyProblems) {
                        val signing = summary.optJSONArray("signingLines").strings().filter { query.isBlank() || it.contains(query,true) }
                        if (signing.isNotEmpty()) item {
                            ReportSection("Подпись APK",signing,signing.size)
                        }
                        item {
                            ReportSection("Дополнительная диагностика",lines,summary.optInt("diagnosticLineCount",diagnostics.size))
                        }
                    }
                    if (filtered.isEmpty() && (onlyProblems || lines.isEmpty())) item { Text("Нет совпадений в отображаемых данных.") }
                }
                Text("На экране — ограниченная выборка. Полный отчёт доступен в JSON.",style = MaterialTheme.typography.bodySmall)
                Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.SpaceBetween) {
                    OutlinedButton(onClick = export) { Text("Сохранить JSON…") }
                    TextButton(onClick = close) { Text("Закрыть") }
                }
            }
        }
    }
}
@Composable
private fun CompatibilityCard(card: JSONObject,query: String) {
    var expanded by remember(card.getString("id")) { mutableStateOf(false) }
    val details = remember(card,query) {
        val all = card.optJSONArray("lines").strings()
        if (query.isBlank() || card.optString("title").contains(query,true)) all else all.filter { it.contains(query,true) }
    }
    val eligible = card.optBoolean("compatible")
    val color = if (eligible) androidx.compose.ui.graphics.Color(0xFF219653) else MaterialTheme.colorScheme.error
    Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.onSurface.copy(alpha=.045f),RoundedCornerShape(12.dp)).padding(12.dp)) {
        Row(Modifier.fillMaxWidth().clickable { expanded = !expanded }.heightIn(min = 48.dp),verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(card.getString("title"),fontWeight = FontWeight.SemiBold)
                Text(card.optString("status"),color = color,style = MaterialTheme.typography.bodySmall)
                Text("Правил: "+card.optInt("matched")+"/"+card.optInt("expected")+" · Кандидатов: "+card.optInt("candidateCount"),
                    style = MaterialTheme.typography.bodySmall)
                if (card.optBoolean("applied")) Text("Применено",style = MaterialTheme.typography.bodySmall)
            }
            Text(if (expanded) "−" else "+",fontWeight = FontWeight.Bold)
        }
        if (expanded) {
            SelectionContainer {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    details.forEach { Text(it,fontFamily = FontFamily.Monospace,style = MaterialTheme.typography.bodySmall) }
                }
            }
            Text("Показано ${details.size} из ${card.optInt("lineCount")}",style = MaterialTheme.typography.bodySmall)
        }
    }
}
@Composable
private fun ReportSection(title: String,lines: List<String>,count: Int) {
    var expanded by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.onSurface.copy(alpha=.045f),RoundedCornerShape(12.dp)).padding(12.dp)) {
        TextButton(onClick = { expanded = !expanded }) { Text(title + " · " + lines.size + if (expanded) " −" else " +") }
        if (expanded) {
            SelectionContainer { Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                lines.forEach { Text(it,style = MaterialTheme.typography.bodySmall) }
            } }
            Text("Показано ${lines.size} из $count",style = MaterialTheme.typography.bodySmall)
        }
    }
}
