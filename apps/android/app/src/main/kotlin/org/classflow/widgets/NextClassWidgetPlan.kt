package org.classflow.widgets

import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.TimelineItem
import java.time.Instant
import java.time.ZonedDateTime

/** The two visible slots and the next time the widget must re-evaluate them. */
internal object NextClassWidgetPlan {
    data class Entry(val item: TimelineItem, val start: Instant, val end: Instant)
    data class Plan(
        val entries: List<Entry>,
        val hasTodayItems: Boolean,
        val refreshAt: Instant,
        val fallbackAt: Instant = refreshAt
    )

    private fun isSchedule(item: TimelineItem): Boolean =
        item.calendarEventId != null || item.isTask

    private fun rawRange(item: TimelineItem): Pair<Int, Int>? {
        if (item.isAllDay) return 0 to 1440
        val start = WidgetWeekLayout.minutes(item.startTime.orEmpty()) ?: return null
        val end = WidgetWeekLayout.minutes(item.endTime.orEmpty()) ?: return null
        if (start >= end) return null
        return start to end
    }

    /** Mirrors macOS suppressingEventsOverlappingCourses for the small widget's single-day plan. */
    private fun suppressEventsOverlappingCourses(items: List<TimelineItem>): List<TimelineItem> {
        val courseRanges = items.asSequence()
            .filter { !isSchedule(it) }
            .mapNotNull { rawRange(it) }
            .toList()
        if (courseRanges.isEmpty()) return items
        return items.filter { item ->
            if (!isSchedule(item)) return@filter true
            val range = rawRange(item) ?: return@filter true
            courseRanges.none { course -> course.first < range.second && course.second > range.first }
        }
    }

    fun build(items: List<TimelineItem>, now: ZonedDateTime): Plan {
        val today = now.toLocalDate()
        val midnight = today.plusDays(1).atStartOfDay(now.zone).toInstant()
        val instant = now.toInstant()
        val todayItems = items.filter {
            it.date == today.toString() && it.isCurrentWeek && it.status != OccurrenceStatus.CANCELLED
        }
        val timed = suppressEventsOverlappingCourses(todayItems).asSequence()
            .mapNotNull { item ->
                val start = if (item.isAllDay) 0 else WidgetWeekLayout.minutes(item.startTime.orEmpty()) ?: return@mapNotNull null
                val end = if (item.isAllDay) 1440 else WidgetWeekLayout.minutes(item.endTime.orEmpty()) ?: return@mapNotNull null
                if (start >= end) return@mapNotNull null
                fun at(minute: Int) = today.atStartOfDay().plusMinutes(minute.toLong()).atZone(now.zone).toInstant()
                val from = at(start)
                val until = if (end == 1440) midnight else at(end)
                if (from >= until) null else Entry(item, from, until)
            }.sortedWith(compareBy(Entry::start, Entry::end, { it.item.id })).toList()
        val active = timed.firstOrNull { it.start <= instant && instant < it.end }
        val upcoming = timed.filter { it.start > instant }
        val entries = if (active == null) upcoming.take(2) else listOf(active) + upcoming.take(1)
        val next = timed.asSequence().flatMap { sequenceOf(it.start, it.end) }
            .filter { it > instant }.minOrNull()
        val boundary = minOf(midnight, next ?: midnight)
        val fallback = instant.plusSeconds(15 * 60)
        return Plan(entries, timed.isNotEmpty(), boundary, minOf(boundary, fallback))
    }
}
