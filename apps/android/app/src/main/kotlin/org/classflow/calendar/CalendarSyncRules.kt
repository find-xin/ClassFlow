package org.classflow.calendar

import java.security.MessageDigest
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import org.classflow.data.model.TimelineItem
import java.util.Locale

/** Pure CalendarContract mapping helpers (keys, timezone instants, content hashes). */
object CalendarSyncRules {
    data class SyncSpan(
        val item: TimelineItem,
        val mappingDate: String,
        val endDateExclusive: String
    )

    /**
     * Merges contiguous all-day occurrences that share the same event and recurrence origin
     * into one CalendarContract event span. Timed occurrences remain one span per date.
     */
    fun occurrencesToSyncSpans(occurrences: List<TimelineItem>): List<SyncSpan> {
        val spans = mutableListOf<SyncSpan>()
        val allDayGroups = linkedMapOf<Triple<String, String, String>, MutableList<TimelineItem>>()
        for (item in occurrences) {
            if (item.isAllDay) {
                val eventKey = item.calendarEventId ?: item.scheduleId ?: item.id
                val originKey = item.recurrenceOriginDate ?: item.date
                allDayGroups.getOrPut(Triple(eventKey, item.courseId.orEmpty(), originKey)) { mutableListOf() }.add(item)
            } else {
                spans.add(SyncSpan(item, item.date, item.date))
            }
        }
        for ((_, items) in allDayGroups) {
            val sorted = items.sortedBy { it.date }
            var runStart = sorted.firstOrNull() ?: continue
            var previousDate = runCatching { LocalDate.parse(runStart.date.take(10)) }.getOrNull() ?: continue
            var runEnd = previousDate
            fun flush() {
                spans.add(SyncSpan(runStart, runStart.date, runEnd.plusDays(1).toString()))
            }
            for (index in 1 until sorted.size) {
                val candidate = sorted[index]
                val parsed = runCatching { LocalDate.parse(candidate.date.take(10)) }.getOrNull() ?: continue
                if (parsed == previousDate.plusDays(1)) {
                    previousDate = parsed
                    runEnd = parsed
                } else if (parsed != previousDate) {
                    flush()
                    runStart = candidate
                    previousDate = parsed
                    runEnd = parsed
                }
            }
            flush()
        }
        return spans.sortedWith(compareBy({ it.mappingDate }, { it.item.startSection }, { it.item.title }))
    }

    fun mappingKey(
        semesterId: String,
        courseId: String?,
        scheduleId: String?,
        occurrenceDate: String,
        startSection: Int,
        endSection: Int
    ): String = listOf(
        semesterId,
        courseId.orEmpty(),
        scheduleId.orEmpty(),
        occurrenceDate,
        startSection.toString(),
        endSection.toString()
    ).joinToString("|")

    fun eventEpochMillis(date: String, clock: String, zoneId: String?): Long? = runCatching {
        val zone = if (zoneId.isNullOrBlank()) ZoneId.systemDefault() else ZoneId.of(zoneId)
        val cleaned = clock.trim().take(8)
        val time = when (cleaned.length) {
            5 -> LocalTime.parse(cleaned)
            else -> LocalTime.parse(cleaned.take(5))
        }
        LocalDate.parse(date.take(10)).atTime(time).atZone(zone).toInstant().toEpochMilli()
    }.getOrNull()

    /** All-day CalendarContract events use UTC midnight and a mutually-exclusive next-day DTEND. */
    fun allDayStartMillis(date: String): Long? = runCatching {
        LocalDate.parse(date.take(10)).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
    }.getOrNull()

    fun allDayEndMillis(date: String): Long? = runCatching {
        LocalDate.parse(date.take(10)).plusDays(1).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
    }.getOrNull()

    fun contentHash(
        title: String,
        location: String,
        description: String,
        startMillis: Long,
        endMillis: Long,
        reminderMinutes: Int,
        timeZoneId: String,
        isAllDay: Boolean,
        calendarId: Long? = null
    ): String {
        val payload = listOf(
            title, location, description, startMillis.toString(), endMillis.toString(),
            reminderMinutes.toString(), timeZoneId, if (isAllDay) "1" else "0", calendarId?.toString().orEmpty()
        ).joinToString("\u0000")
        val digest = MessageDigest.getInstance("SHA-256").digest(payload.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { String.format(Locale.US, "%02x", it) }
    }
}
