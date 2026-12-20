package org.classflow.data.local

import org.classflow.data.model.StudyTask
import java.time.DayOfWeek
import java.time.LocalDate

/** Shared recurrence aliases and task successor rules mirrored from the Core engine. */
object TaskRecurrence {

    fun normalizeEndRepeatType(raw: String?): String {
        val value = raw?.trim()?.lowercase().orEmpty()
        return when {
            value.isEmpty() || value == "never" || value == "none" || value == "不重复" -> "never"
            value == "until_date" || value == "until" || value == "untildate" || value == "untilDate".lowercase() -> "untilDate"
            value == "count" || value == "times" || value == "次数" -> "count"
            else -> raw!!.trim()
        }
    }

    fun normalizeFrequency(raw: String?): String = TimelineProjection.normalizeFrequency(raw)

    fun normalizeTask(task: StudyTask): StudyTask = task.copy(
        frequency = normalizeFrequency(task.frequency),
        endRepeatType = normalizeEndRepeatType(task.endRepeatType),
        customDaysOfWeek = task.customDaysOfWeek.filter { it in 1..7 }.distinct().sorted(),
        customWeeks = task.customWeeks.filter { it in 1..60 }.distinct().sorted()
    )

    /** Returns the next successor date strictly after the task origin, or null if not repeating/ended. */
    fun nextOccurrenceDate(task: StudyTask): String? {
        val frequency = normalizeFrequency(task.frequency)
        if (frequency == "none") return null
        val origin = parseDate(task.dueDate) ?: parseDate(task.startDate) ?: return null
        val interval = 1
        val customDays = task.customDaysOfWeek.filter { it in 1..7 }.distinct().sorted()
        var candidate: LocalDate? = when (frequency) {
            "daily" -> origin.plusDays(1)
            "workdays" -> nextWeekday(origin, setOf(DayOfWeek.MONDAY, DayOfWeek.TUESDAY, DayOfWeek.WEDNESDAY, DayOfWeek.THURSDAY, DayOfWeek.FRIDAY))
            "weekends" -> nextWeekday(origin, setOf(DayOfWeek.SATURDAY, DayOfWeek.SUNDAY))
            "weekly", "customWeeks" -> origin.plusWeeks(interval.toLong())
            "biweekly" -> origin.plusWeeks(2L * interval)
            "monthly" -> origin.plusMonths(1)
            "customDays" -> if (customDays.isEmpty()) origin.plusWeeks(interval.toLong()) else nextCustomWeekday(origin, customDays)
            else -> null
        }
        // Every recurrence rule must advance strictly past its origin.
        while (candidate != null && frequency in setOf("customDays", "workdays", "weekends") && !candidate.isAfter(origin)) {
            candidate = candidate.plusDays(1)
        }
        if (candidate == null || !candidate.isAfter(origin) || candidate == origin) return null

        val endType = normalizeEndRepeatType(task.endRepeatType)
        when (endType) {
            "untilDate" -> {
                val until = parseDate(task.endRepeatUntil) ?: return candidate.toString()
                if (candidate.isAfter(until)) return null
            }
            "count" -> {
                val count = task.endRepeatCount
                if (count != null && count <= 1) return null
            }
        }
        return candidate.toString()
    }

    private fun nextWeekday(origin: LocalDate, allowed: Set<DayOfWeek>): LocalDate {
        var cursor = origin.plusDays(1)
        while (cursor.dayOfWeek !in allowed) cursor = cursor.plusDays(1)
        return cursor
    }

    private fun nextCustomWeekday(origin: LocalDate, days: List<Int>): LocalDate {
        var cursor = origin.plusDays(1)
        while (cursor.dayOfWeek.value !in days) cursor = cursor.plusDays(1)
        return cursor
    }

    private fun parseDate(raw: String?): LocalDate? {
        if (raw.isNullOrBlank()) return null
        val trimmed = raw.trim()
        val datePart = if (trimmed.length >= 10 && trimmed[4] == '-' && trimmed[7] == '-') trimmed.substring(0, 10) else trimmed
        return runCatching { LocalDate.parse(datePart) }.getOrNull()
    }
}
