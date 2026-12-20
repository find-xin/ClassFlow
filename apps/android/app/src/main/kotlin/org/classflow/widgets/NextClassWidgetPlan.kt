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

    fun build(items: List<TimelineItem>, now: ZonedDateTime): Plan {
        val today = now.toLocalDate()
        val midnight = today.plusDays(1).atStartOfDay(now.zone).toInstant()
        val instant = now.toInstant()
        val timed = items.asSequence()
            .filter { it.date == today.toString() && it.isCurrentWeek && it.status != OccurrenceStatus.CANCELLED }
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
