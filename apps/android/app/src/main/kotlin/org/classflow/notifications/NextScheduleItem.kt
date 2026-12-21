package org.classflow.notifications

import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.TimelineItem
import java.time.LocalDate

data class NextSchedulePick(
    val item: TimelineItem,
    val isOngoing: Boolean,
    val startMinutes: Int,
    val endMinutes: Int,
    val startsInMinutes: Int,
    val remainingMinutes: Int
)

/**
 * Picks the ongoing/next item for the countdown notification, mirroring macOS MenuBarTimelinePolicy:
 * include both courses and calendar events, suppress events overlapping courses, keep an ongoing
 * item unless the next one starts within 15 minutes.
 */
object NextScheduleItem {
    private data class Entry(val item: TimelineItem, val start: Int, val end: Int)

    fun pick(items: List<TimelineItem>, today: LocalDate, nowMinutes: Int): NextSchedulePick? {
        val todayString = today.toString()
        val active = items.asSequence()
            .filter {
                it.date == todayString &&
                    it.status != OccurrenceStatus.CANCELLED &&
                    !it.isAllDay &&
                    !it.isTask &&
                    (it.calendarEventId == null || it.calendarEventId.isNotBlank())
            }
            .mapNotNull { item ->
                val start = parseMinutes(item.startTime) ?: return@mapNotNull null
                val end = parseMinutes(item.endTime) ?: return@mapNotNull null
                if (start >= end) null else Entry(item, start, end)
            }
            .toList()
        val courses = active.filter { it.item.calendarEventId == null }
        val visible = active.filter { entry ->
            if (entry.item.calendarEventId == null) return@filter true
            courses.none { course ->
                course.start < entry.end && course.end > entry.start
            }
        }.sortedWith(compareBy({ it.start }, { it.end }, { it.item.id }))

        val ongoing = visible.firstOrNull { it.start <= nowMinutes && nowMinutes < it.end }
        val next = visible.firstOrNull { it.start > nowMinutes }
        val chosen = when {
            ongoing != null && next != null && next.start - nowMinutes <= 15 -> next
            ongoing != null -> ongoing
            else -> next
        } ?: return null
        return NextSchedulePick(
            item = chosen.item,
            isOngoing = chosen.start <= nowMinutes,
            startMinutes = chosen.start,
            endMinutes = chosen.end,
            startsInMinutes = (chosen.start - nowMinutes).coerceAtLeast(0),
            remainingMinutes = (chosen.end - nowMinutes).coerceAtLeast(0)
        )
    }

    private fun parseMinutes(raw: String?): Int? {
        val value = raw?.trim()?.take(5) ?: return null
        if (value.length < 5 || value[2] != ':') return null
        val hour = value.substring(0, 2).toIntOrNull() ?: return null
        val minute = value.substring(3, 5).toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return hour * 60 + minute
    }
}
