package org.redgreenbox.vkpatch

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

@Composable
internal fun GisAdvancedPanel(model: StudioModel) {
    if (!model.gisCanUseARM64) return
    val o = model.gisOptions
    val enabled = !model.locked
    HorizontalDivider()
    AdvancedToggle("Только ARM64",o.arm64,enabled) { model.updateGisOptions(o.copy(arm64 = it)) }
    Text("Экспериментально: исключить ARM32. Только для 64-битных устройств. Исходный APK сохранится.",style = MaterialTheme.typography.bodySmall)
    if (!o.arm64) return
    if (model.gisDynamicSHA != null) {
        AdvancedToggle("Динамические нативные патчи (экспериментально)",o.dynamic,enabled) { model.updateGisOptions(o.copy(dynamic = it)) }
        Text("Требуется повторная проверка исходного SHA-256. Возможны сбои на Android.",style = MaterialTheme.typography.bodySmall)
    }
    if (!model.gisCanUseNative) return
    Text("Нативные патчи · экспериментально",fontWeight = FontWeight.SemiBold)
    val labels = listOf(
        "adStories" to "Отключить рекламные и FMCG-истории",
        "saluteFlag" to "Отключить доступность Салюта и его интеграцию",
        "brandedBanners" to "Отключить баннеры, саморекламу и e-commerce рекламу",
        "commercialMarkers" to "Отключить коммерческие метки, окраску и рекламу по краям карты",
        "navigationAds" to "Отключить брендированную рекламу в навигации",
        "zvukFlags" to "Отключить интеграцию и промо «Звук» (без удаления SDK)"
    )
    for ((id,title) in labels) AdvancedToggle(title,id in o.native,enabled) { checked ->
        model.updateGisOptions(o.copy(native = if (checked) o.native + id else o.native - id))
    }
    if ("zvukFlags" !in o.native) return
    AdvancedToggle("Изолировать музыкальный интерфейс и ссылки",o.isolation,enabled) { model.updateGisOptions(o.copy(isolation = it)) }
    AdvancedToggle("Отключить автозапуск и очистить отладочные строки SDK",o.cleanup,enabled) { model.updateGisOptions(o.copy(cleanup = it)) }
    Text("Экспериментально. Возможны сбои при запуске плеера.",style = MaterialTheme.typography.bodySmall)
    if (!model.gisCanBlockStartup) return
    AdvancedToggle("Не запускать SDK и плеер",o.blockStartup,enabled) { model.updateGisOptions(o.copy(blockStartup = it)) }
    if (!o.blockStartup) return
    AdvancedToggle("Пробное удаление пустых интерфейсов SDK (до 9)",o.pruning,enabled) { model.updateGisOptions(o.copy(pruning = it)) }
    if (!o.pruning) return
    AdvancedToggle("Расширенное удаление групп SDK (до 128 классов)",o.groupPruning,enabled) { model.updateGisOptions(o.copy(groupPruning = it)) }
    if (!o.groupPruning) return
    AdvancedToggle("Вместо удаления — сокращать тела методов",o.compactOnly,enabled && !o.membersOnly) { model.updateGisOptions(o.copy(compactOnly = it)) }
    AdvancedToggle("Вместо удаления классов — удалить приватные члены",o.membersOnly,enabled && !o.compactOnly) { model.updateGisOptions(o.copy(membersOnly = it)) }
    Text("Требуется точный исходный APK. Зависимости и результат проверяются повторно. Работа на Android не подтверждена.",
        color = MaterialTheme.colorScheme.onSurfaceVariant,style = MaterialTheme.typography.bodySmall)
}

@Composable
private fun AdvancedToggle(title: String,checked: Boolean,enabled: Boolean,change: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(enabled = enabled) { change(!checked) }.heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(title,Modifier.weight(1f).padding(end = 8.dp),style = MaterialTheme.typography.bodySmall)
        Switch(checked,onCheckedChange = null,enabled = enabled)
    }
}
