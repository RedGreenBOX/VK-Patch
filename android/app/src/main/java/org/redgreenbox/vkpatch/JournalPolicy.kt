package org.redgreenbox.vkpatch

import java.util.Locale

enum class JournalLevel { INFO, STAGE, SUCCESS, WARNING, ERROR }
enum class JournalFilter(val title: String) {
    ALL("Все"), STAGES("Этапы"), ISSUES("Проблемы");
    fun includes(level: JournalLevel): Boolean = when (this) {
        ALL -> true
        STAGES -> level == JournalLevel.STAGE || level == JournalLevel.SUCCESS
        ISSUES -> level == JournalLevel.WARNING || level == JournalLevel.ERROR
    }
}
data class JournalEntry(val id: Long, val timestamp: String, val text: String, val level: JournalLevel)
internal object JournalPolicy {
    const val FONT_SP = 11
    // The operation publishes endedAt in finally, after cleanup.
    // No timer, estimated duration, or intermediate stage can close the journal.
    fun shouldAutoShow(startedAt: Long?, endedAt: Long?, closedAt: Long?): Boolean =
        startedAt != null && endedAt == null && startedAt != closedAt
    fun lines(text: String): List<String> {
        if (text.isEmpty()) return emptyList()
        val parts = text.replace("\r\n", "\n").replace('\r', '\n').split('\n')
        return if (parts.size > 1 && parts.last().isEmpty()) parts.dropLast(1) else parts
    }
    fun classify(text: String, explicit: JournalLevel = JournalLevel.INFO): JournalLevel {
        if (explicit != JournalLevel.INFO) return explicit
        val s = text.trimStart()
        val upper = s.uppercase(Locale.ROOT)
        return when {
            listOf("E:", "ERROR", "EXCEPTION IN THREAD", "FATAL", "ОШИБКА", "INSTALL_FAILED").any(upper::startsWith) ||
                s.contains(": error:", ignoreCase = true) -> JournalLevel.ERROR
            listOf("W:", "WARNING", "ПРЕДУПРЕЖДЕНИЕ", "НЕ НАЙДЕНО", "ИСКЛЮЧЕНО:", "НЕОДНОЗНАЧНОЕ ПРАВИЛО:").any(upper::startsWith) -> JournalLevel.WARNING
            else -> JournalLevel.INFO
        }
    }
    fun matches(entry: JournalEntry, filter: JournalFilter, query: String): Boolean =
        filter.includes(entry.level) && (query.isBlank() || entry.text.contains(query.trim(), ignoreCase = true))
    fun shouldRevealTail(explicitJump: Boolean, following: Boolean, count: Int): Boolean =
        count > 0 && (explicitJump || following)
    fun follows(active: Boolean, preference: Boolean, paused: Boolean, filter: JournalFilter, query: String): Boolean =
        active && preference && !paused && filter == JournalFilter.ALL && query.isBlank()
}
