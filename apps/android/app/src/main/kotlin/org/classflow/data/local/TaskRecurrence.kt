package org.classflow.data.local

import org.classflow.data.model.Semester
import org.classflow.data.model.StudyTask
import java.security.MessageDigest
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.UUID

/** Shared recurrence aliases and task successor rules mirrored from the Core engine. */
object TaskRecurrence {

    fun normalizeEndRepeatType(raw: String?): String {
        val value = raw?.trim()?.lowercase().orEmpty()
        return when {
            value.isEmpty() || value == "never" || value == "none" || value == "不重复" -> "never"
            value == "until_date" || value == "until" || value == "untilldate" || value == "untildate" || value == "untilDate".lowercase() -> "untilDate"
            value == "count" || value == "times" || value == "次数" -> "count"
            else -> raw!!.trim()
        }
    }

    fun normalizeFrequency(raw: String?): String = TimelineProjection.normalizeFrequency(raw)

    fun normalizePriority(raw: String?): String = when (raw?.trim()?.lowercase()) {
        "high", "重要且紧急", "高" -> "high"
        "low", "普通备忘", "低" -> "low"
        else -> "medium"
    }

    fun normalizeTask(task: StudyTask): StudyTask = task.copy(
        frequency = normalizeFrequency(task.frequency),
        endRepeatType = normalizeEndRepeatType(task.endRepeatType),
        customDaysOfWeek = task.customDaysOfWeek.filter { it in 1..7 }.distinct().sorted(),
        customWeeks = task.customWeeks.filter { it in 1..60 }.distinct().sorted(),
        priority = normalizePriority(task.priority)
    )

    /**
     * Returns the next successor date strictly after the task's anchor, or null if
     * not repeating/ended. Mirrors macOS `TaskRecurrence.next` + `CalendarEventProjector`.
     */
    fun nextOccurrenceDate(
        task: StudyTask,
        semesterStartDate: String? = null,
        timeZoneId: String? = null
    ): String? {
        val normalized = normalizeTask(task)
        val frequency = normalized.frequency
        if (frequency == "none") return null
        val endType = normalized.endRepeatType
        if (endType == "count") {
            val count = normalized.endRepeatCount ?: 0
            if (count <= 1) return null
        }
        val createdAtDate = createdAtDate(normalized, timeZoneId)
        val anchorRaw = firstNonBlank(normalized.startDate, normalized.dueDate, createdAtDate) ?: return null
        val origin = parseDate(anchorRaw) ?: return null
        val until = if (endType == "untilDate") parseDate(normalized.endRepeatUntil) else null
        if (until != null && !origin.isBefore(until)) return null

        val startMonday = parseDate(semesterStartDate)?.let { it.minusDays((it.dayOfWeek.value - 1).toLong()) }
        val baseMonday = startMonday ?: origin.minusDays((origin.dayOfWeek.value - 1).toLong())
        val originWeek = weekIndex(baseMonday, origin)
        val customDays = normalized.customDaysOfWeek.toSet()
        val customWeeks = normalized.customWeeks.toSet()

        var cursor = origin.plusDays(1)
        val horizon = origin.plusDays(1827)
        while (!cursor.isAfter(horizon)) {
            if (until != null && cursor.isAfter(until)) return null
            var matches = when (frequency) {
                "daily" -> true
                "workdays" -> cursor.dayOfWeek.value <= 5
                "weekends" -> cursor.dayOfWeek.value >= 6
                "weekly", "biweekly", "customDays", "customWeeks" ->
                    if (customDays.isNotEmpty()) cursor.dayOfWeek.value in customDays
                    else cursor.dayOfWeek == origin.dayOfWeek
                "monthly" -> cursor.dayOfMonth == origin.dayOfMonth
                else -> false
            }
            if (matches && frequency in setOf("daily", "workdays", "weekends") && customDays.isNotEmpty()) {
                matches = cursor.dayOfWeek.value in customDays
            }
            if (matches && (frequency == "biweekly" || customWeeks.isNotEmpty())) {
                val activeWeek = weekIndex(baseMonday, cursor)
                if (customWeeks.isNotEmpty()) matches = activeWeek in customWeeks
                if (frequency == "biweekly") {
                    matches = matches && Math.floorMod((activeWeek - originWeek), 2) == 0
                }
            }
            if (matches && cursor.isAfter(origin)) return cursor.toString()
            cursor = cursor.plusDays(1)
        }
        return null
    }

    /**
     * Builds the deterministic successor task on completion, matching Swift:
     * startDate anchors, dueDate shifts preserving its time suffix, count decrements,
     * and the successor UUID is stable for replay-safe sync.
     */
    fun nextTask(task: StudyTask, semester: Semester? = null): StudyTask? {
        val normalized = normalizeTask(task)
        val deviceZone = java.time.ZoneId.systemDefault().id
        val nextDateStr = nextOccurrenceDate(normalized, semester?.startDate, deviceZone) ?: return null
        val origin = parseDate(normalized.startDate) ?: parseDate(normalized.dueDate) ?: parseDate(createdAtDate(normalized, deviceZone)) ?: return null
        val nextDate = parseDate(nextDateStr) ?: return null
        val shiftDays = ChronoUnit.DAYS.between(origin, nextDate)
        val shiftedDue = normalized.dueDate?.let { shiftDatePreservingSuffix(it, shiftDays) }
        val now = System.currentTimeMillis()
        return normalized.copy(
            id = stableSuccessorId(normalized.id, nextDateStr),
            startDate = nextDateStr,
            dueDate = shiftedDue,
            completedMinutes = 0,
            completedPomodoros = 0,
            isCompleted = false,
            completedAt = null,
            endRepeatCount = normalized.endRepeatCount?.let { maxOf(1, it - 1) },
            createdAt = now,
            updatedAt = null
        )
    }

    internal fun stableSuccessorId(taskId: String, nextDate: String): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest("${taskId.lowercase()}:$nextDate".toByteArray(Charsets.UTF_8))
        val hex = digest.joinToString("") { "%02x".format(it) }
        val uuid = "${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20, 32)}"
        return runCatching { UUID.fromString(uuid).toString() }.getOrElse { UUID.nameUUIDFromBytes("${taskId.lowercase()}:$nextDate".toByteArray()).toString() }
    }

    private fun shiftDatePreservingSuffix(raw: String, shiftDays: Long): String? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        val date = parseDate(trimmed) ?: return null
        val suffix = if (trimmed.length > 10) trimmed.drop(10) else ""
        return date.plusDays(shiftDays).toString() + suffix
    }

    private fun createdAtDate(task: StudyTask, timeZoneId: String?): String? {
        val millis = task.createdAt ?: return null
        val zone = runCatching {
            java.time.ZoneId.of(timeZoneId?.takeIf { it.isNotBlank() } ?: java.time.ZoneId.systemDefault().id)
        }.getOrDefault(java.time.ZoneId.systemDefault())
        return java.time.Instant.ofEpochMilli(millis).atZone(zone).toLocalDate().toString()
    }

    private fun firstNonBlank(vararg values: String?): String? =
        values.firstOrNull { !it.isNullOrBlank() }?.trim()

    private fun weekIndex(baseMonday: LocalDate, date: LocalDate): Int {
        val monday = date.minusDays((date.dayOfWeek.value - 1).toLong())
        return (ChronoUnit.DAYS.between(baseMonday, monday) / 7L).toInt() + 1
    }

    private fun parseDate(raw: String?): LocalDate? {
        if (raw.isNullOrBlank()) return null
        val trimmed = raw.trim().replace('/', '-')
        val datePart = if (trimmed.length >= 10 && trimmed[4] == '-' && trimmed[7] == '-') trimmed.substring(0, 10) else trimmed
        return runCatching { LocalDate.parse(datePart) }.getOrNull()
    }
}
