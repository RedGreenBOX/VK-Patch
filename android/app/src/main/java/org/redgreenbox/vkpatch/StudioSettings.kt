package org.redgreenbox.vkpatch

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

private val sections = listOf("Основные", "Производительность", "Внешний вид", "Компоненты", "Дополнительно")
@Composable
fun StudioSettings(model: StudioModel, close: () -> Unit) {
    var section by remember { mutableIntStateOf(0) }
    var reset by remember { mutableStateOf(false) }
    Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        StudioSurface(Modifier.fillMaxWidth().padding(12.dp).heightIn(max = 700.dp), shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Настройки", fontWeight = FontWeight.Bold, fontSize = 20.sp)
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = close) { Text("Готово") }
                }
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    sections.forEachIndexed { index, title ->
                        FilterChip(selected = section == index, onClick = { section = index }, label = { Text(title) })
                    }
                }
                HorizontalDivider()
                Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    when (section) {
                        0 -> {
                            SettingsPanel("Результат обработки") {
                                Text("Сохранение через системный диалог Android.", style = MaterialTheme.typography.bodySmall)
                                Text("Исходный APK никогда не перезаписывается.")
                                JournalToggle("Предлагать сохранение сразу","Открыть системный диалог после успешной обработки.",model.promptSave) { model.setProcessingPreference("promptSave",it) }
                                Text("При отмене диалога проверенный результат можно сохранить вручную.", style = MaterialTheme.typography.bodySmall)
                            }
                            SettingsPanel("Безопасность обработки") {
                                JournalToggle("Только совместимые по умолчанию","При выключении требуется совпадение всех выбранных категорий.",model.compatibleByDefault) { model.setProcessingPreference("compatibleByDefault",it) }
                                Text("Проверки совместимости находятся в общем ядре. Универсальный аудит использует собственное подтверждение SHA-256.")
                                Text("Модификация и подпись подключены экспериментально.", style = MaterialTheme.typography.bodySmall)
                            }
                        }
                        1 -> {
                            SettingsPanel("Режим производительности") {
                                Text("Количество потоков", fontWeight = FontWeight.Medium)
                                (listOf(0 to "Авто — рекомендуется (до ${model.maxWorkers})") +
                                    (1..model.maxWorkers).map { it to if (it == 1) "1 — минимальная нагрузка" else it.toString() }).forEach { (value,title) ->
                                    Row(Modifier.fillMaxWidth().clickable(enabled = !model.locked) { model.updateWorkers(value) }, verticalAlignment = Alignment.CenterVertically) {
                                        RadioButton(model.workers == value,onClick = null,enabled = !model.locked)
                                        Spacer(Modifier.width(10.dp)); Text(title)
                                    }
                                }
                                HorizontalDivider()
                                Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.SpaceBetween) {
                                    Column { Text(model.cpuCount.toString(),fontWeight = FontWeight.SemiBold); Text("Ядер доступно",style = MaterialTheme.typography.bodySmall) }
                                    Column { Text((model.memoryBytes / 1073741824L).toString()+" ГБ",fontWeight = FontWeight.SemiBold); Text("ОЗУ",style = MaterialTheme.typography.bodySmall) }
                                    Column { Text(model.effectiveWorkers.toString(),fontWeight = FontWeight.SemiBold); Text("Лимит потоков",style = MaterialTheme.typography.bodySmall) }
                                }
                                Text("Память ART: ${model.heapBytes / 1048576} МиБ · обычный класс ${model.normalHeapMiB} МиБ · расширенный ${model.largeHeapMiB} МиБ. Запрошен увеличенный heap; фактический предел определяет Android. Параллелизм адаптируется к свободной памяти.", style = MaterialTheme.typography.bodySmall)
                            }
                            SettingsPanel("Ресурсы APK") {
                                Text("Распознавание и чтение ресурсов выполняет Swift-ядро.")
                            }
                        }
                        2 -> {
                            SettingsPanel("Оформление") {
                                listOf("system" to "Системная", "light" to "Светлая", "dark" to "Тёмная").forEach { (id, label) ->
                                    Row(Modifier.fillMaxWidth().clickable { model.updateAppearance(id) }, verticalAlignment = Alignment.CenterVertically) {
                                        RadioButton(model.appearance == id, onClick = null)
                                        Spacer(Modifier.width(10.dp)); Text(label)
                                    }
                                }
                            }
                            SettingsPanel("Журнал выполнения") {
                                JournalToggle("Автопрокрутка", "Следовать за новыми сообщениями.", model.followJournal) { model.setJournalOption("followJournal", it) }
                                JournalToggle("Анимация строк", "Краткая подсветка новых строк, без анимации прокрутки.", model.animateJournal) { model.setJournalOption("animateJournal", it) }
                                JournalToggle("Время сообщений", "Показывать время каждой строки.", model.journalTimestamps) { model.setJournalOption("journalTimestamps", it) }
                                Text("Полный журнал сохраняется независимо от оформления.", style = MaterialTheme.typography.bodySmall)
                            }
                        }
                        3 -> {
                            SettingsPanel("Проверка работоспособности") {
                                Text(if (model.ready) "Swift-ядро подключено · C ABI v1" else "Swift-ядро недоступно")
                                OutlinedButton(onClick = model::diagnoseTools, enabled = model.ready && !model.locked) { Text(if (model.checkingTools) "Проверка…" else "Проверить компоненты") }
                                if (model.checkingTools) LinearProgressIndicator(Modifier.fillMaxWidth())
                                if (model.checks.isNotEmpty()) {
                                    val required = model.checks.filter { it.state != "notRequired" }
                                    Text("Проверено: "+required.count { it.state == "passed" || it.state == "failed" }+" из "+required.size+
                                        " · Успешно: "+required.count { it.state == "passed" }+
                                        " · Ошибок: "+required.count { it.state == "failed" }+
                                        " · Не требуется: "+model.checks.count { it.state == "notRequired" })
                                    model.checks.forEach { check ->
                                        HorizontalDivider()
                                        var expanded by remember(check.id) { mutableStateOf(false) }
                                        TextButton(onClick = { expanded = !expanded }) {
                                            Text(check.title + " · " + when(check.state) { "passed" -> "Работает"; "failed" -> "Ошибка"; "notRequired" -> "Не требуется"; else -> "Не проверен" })
                                        }
                                        if (expanded) Text(check.detail,style = MaterialTheme.typography.bodySmall)
                                    }
                                }
                                model.toolCheckError?.let { Text(it,color = MaterialTheme.colorScheme.error) }
                                Text("Каждый мобильный компонент проходит функциональный тест на изолированных данных. Java CLI, AAPT2 и настольный Apktool не входят в мобильный комплект. Полная совместимость конкретного APK проверяется отдельно.",style = MaterialTheme.typography.bodySmall)
                                Text("Smali/Baksmali 3.0.9 · экспериментальный анализ без AAPT2. Zipalign 4 / 16384 байт встроен. APKSigner (apksig 8.13.2) встроен. Встроена генерация локального ключа RSA-2048/PKCS12.", style = MaterialTheme.typography.bodySmall)
                            }
                            SettingsPanel("Версии встроенного комплекта") { Text("ARM64 · Swift 6.4.3 · Dev") }
                        }
                        4 -> {
                            SettingsPanel("Пути к инструментам") { Text("Автоматический встроенный комплект. На Android отдельные системные пути не требуются.") }
                            SettingsPanel("Обслуживание") {
                                OutlinedButton(onClick = model::cleanWorkspaces, enabled = model.ready && !model.locked) { Text("Временные файлы") }
                                Text("Только старые неактивные рабочие каталоги.", style = MaterialTheme.typography.bodySmall)
                                OutlinedButton(onClick = { reset = true }, enabled = !model.locked) { Text("Сбросить настройки…") }
                                Text("Исходные файлы и журнал не удаляются.", style = MaterialTheme.typography.bodySmall)
                            }
                        }
                    }
                }
                HorizontalDivider()
                Text("Настройки сохраняются автоматически. · ARM64 Dev", style = MaterialTheme.typography.bodySmall)
            }
        }
    }
    if (reset) AlertDialog(onDismissRequest = { reset = false },
        title = { Text("Восстановить настройки по умолчанию?") },
        text = { Text("Исходные APK и журнал не удаляются.") },
        confirmButton = { TextButton(onClick = { model.resetPreferences(); reset = false }) { Text("Сбросить настройки") } },
        dismissButton = { TextButton(onClick = { reset = false }) { Text("Отмена") } })
}

@Composable
private fun SettingsPanel(title: String, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth().studioPanel(RoundedCornerShape(16.dp), raised = true).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, fontWeight = FontWeight.SemiBold)
        content()
    }
}
@Composable
private fun JournalToggle(title: String, detail: String, checked: Boolean, change: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clickable { change(!checked) }.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, fontWeight = FontWeight.Medium)
            Text(detail, style = MaterialTheme.typography.bodySmall)
        }
        Switch(checked = checked, onCheckedChange = null)
    }
}
