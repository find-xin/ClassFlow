package org.classflow.ui.agenda

import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.TimelineItem

/**
 * Mirrors macOS AgendaTimelinePolicy: chronological ordering uses concrete start/end clocks,
 * never timetable section drawing coordinates.
 */
object AgendaTimelinePolicy {

    private val timeFallback = "99:99"

    fun sorted(items: List<TimelineItem>): List<TimelineItem> = items.sortedWith(comparator)

    val comparator: Comparator<TimelineItem> = Comparator { a, b ->
        val dateCmp = a.date.compareTo(b.date)
        if (dateCmp != 0) return@Comparator dateCmp
        val allDayCmp = when {
            a.isAllDay == b.isAllDay -> 0
            a.isAllDay -> -1
            else -> 1
        }
        if (allDayCmp != 0) return@Comparator allDayCmp
        val startCmp = (a.startTime ?: timeFallback).compareTo(b.startTime ?: timeFallback)
        if (startCmp != 0) return@Comparator startCmp
        val endCmp = (a.endTime ?: timeFallback).compareTo(b.endTime ?: timeFallback)
        if (endCmp != 0) return@Comparator endCmp
        a.id.compareTo(b.id)
    }

    fun clockMinutes(value: String?): Int? {
        val raw = value?.trim().orEmpty()
        if (raw.isEmpty()) return null
        val timePart = if (raw.length >= 16 && (raw.contains('T') || raw.contains(' '))) {
            raw.substringAfterLast('T').substringAfterLast(' ').take(5)
        } else {
            raw.take(5)
        }
        val parts = timePart.split(":")
        if (parts.size != 2) return null
        val hour = parts[0].toIntOrNull() ?: return null
        val minute = parts[1].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return hour * 60 + minute
    }

    /**
     * macOS hero choice: ongoing item first, otherwise the next upcoming item today.
     * All-day, cancelled and non-current week items are excluded; if nothing remains, no hero is shown.
     */
    fun heroItem(items: List<TimelineItem>, todayWeekday: Int, nowMinutes: Int): TimelineItem? {
        val candidates = sorted(items).filter { item ->
            item.dayOfWeek == todayWeekday &&
                item.isCurrentWeek &&
                item.status != OccurrenceStatus.CANCELLED &&
                !item.isAllDay
        }.filter { item ->
            val start = clockMinutes(item.startTime) ?: return@filter false
            val end = clockMinutes(item.endTime) ?: return@filter false
            end > start
        }
        val ongoing = candidates.firstOrNull { item ->
            val start = clockMinutes(item.startTime)!!
            val end = clockMinutes(item.endTime)!!
            start <= nowMinutes && end > nowMinutes
        }
        if (ongoing != null) return ongoing
        return candidates.firstOrNull { item ->
            (clockMinutes(item.startTime) ?: Int.MAX_VALUE) > nowMinutes
        }
    }
}
