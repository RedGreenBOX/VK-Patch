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
internal fun UniversalPanel(model: StudioModel) {
    Text("Реклама и приватность", fontWeight = FontWeight.SemiBold)
    Text("Без привязки к пакету и версии APK", style = MaterialTheme.typography.bodySmall)
    if (model.profile != null) OutlinedButton(onClick = { model.updateUniversalMode(false) }, enabled = !model.locked) {
        Text("Вернуться к пресетам")
    }
    HorizontalDivider()
    Text("Рекламные SDK", fontWeight = FontWeight.Medium)
    Text("Подтверждённые вызовы отключаются по выбранным категориям. Остальные точки показываются для проверки.",
        style = MaterialTheme.typography.bodySmall)
    val audit = model.universalSummary
    if (audit == null) {
        Text("1. Анализ APK\n2. Просмотр найденных точек\n3. Модификация и подпись", style = MaterialTheme.typography.bodySmall)
    } else {
        if (audit.has("privacyFindings") && !audit.isNull("privacyFindings")) {
            Text("Признаки приватности: " + audit.optInt("privacyFindings"), style = MaterialTheme.typography.bodySmall)
            Text("Признаки не доказывают фактическую слежку. Изменяются только подтверждённые правила.",
                style = MaterialTheme.typography.bodySmall)
        }
        Text("Выбор отключения", fontWeight = FontWeight.Medium)
        val categories = audit.optJSONArray("categories")
        var count = 0
        if (categories != null) for (i in 0 until categories.length()) {
            val item = categories.getJSONObject(i)
            val id = item.getString("id")
            val available = item.optInt("available")
            val checked = id in model.universalCategories
            val enabled = available > 0 && !model.locked && model.report?.optBoolean("analysisOnly") == true
            if (checked) count += available
            Row(Modifier.fillMaxWidth().clickable(enabled = enabled) { model.toggleUniversal(id) }.heightIn(min = 48.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Checkbox(checked, onCheckedChange = null, enabled = enabled)
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(item.getString("title") + " · " + available, fontWeight = FontWeight.Medium)
                    Text(item.getString("detail"), style = MaterialTheme.typography.bodySmall)
                    if (item.optInt("changed") > 0) Text("Изменено: " + item.optInt("changed"), style = MaterialTheme.typography.bodySmall)
                }
            }
        }
        Text("Выбрано вызовов: " + count + " · для проверки: " + audit.optInt("reviewCalls"), style = MaterialTheme.typography.bodySmall)
        val names = audit.optJSONArray("sdkNames")
        if (names != null && names.length() > 0) Text((0 until names.length()).joinToString(", ") { names.getString(it) },style = MaterialTheme.typography.bodySmall)
    }
    Text("Экспериментально. Возможны сбои или пустые рекламные контейнеры. Покупки, rewarded и проверки подписи не изменяются.",
        color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
}
