package org.classflow.data.local

import org.classflow.data.model.*
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Calendar recurrence parity with the shared Swift projector. No network or UI dependencies. */
object CalendarEventProjection {
    private val DAY_FILTERED_FREQUENCIES = setOf("daily", "workdays", "weekends")

    private fun parseDate(value: String?): LocalDate? =
        if (value.isNullOrBlank()) null else runCatching { LocalDate.parse(value.take(10)) }.getOrNull()

    private fun parseClock(value: String, fallback: String): String = when {
        value.length >= 16 -> value.substring(11, 16)
        value.length == 5 -> value
        else -> fallback
    }

    fun project(
        event: CalendarEvent,
        semesterStart: String?,
        week: Int,
        sections: List<SectionTime>,
        exceptions: List<ScheduleException>
    ): List<TimelineItem> = project(listOf(event), semesterStart, week, sections, exceptions)

    fun project(
        events: List<CalendarEvent>,
        semesterStart: String?,
        week: Int,
        sections: List<SectionTime>,
        exceptions: List<ScheduleException>
    ): List<TimelineItem> {
        if (events.isEmpty()) return emptyList()
        val monday = runCatching { LocalDate.parse(TimelineProjection.calculateDateString(semesterStart, week, 1)) }.getOrNull()
            ?: return emptyList()
        val weekEnd = monday.plusDays(6)
        val baseMonday = runCatching { LocalDate.parse(TimelineProjection.calculateDateString(semesterStart, 1, 1)) }.getOrNull()
            ?: monday

        val grouped = HashMap<String, HashMap<String, MutableList<ScheduleException>>>()
        for (ex in exceptions) {
            if (ex.unrecognizedType != null) continue
            grouped.getOrPut(ex.scheduleId.lowercase()) { HashMap() }
                .getOrPut(ex.originalDate) { mutableListOf() }
                .add(ex)
        }
        val exceptionMap = grouped.mapValues { (_, byDate) ->
            byDate.mapNotNull { (date, list) ->
                TimelineProjection.resolveException(list)?.let { date to it }
            }.toMap()
        }
        val sectionByNumber = sections.associateBy { it.section }
        val result = ArrayList<TimelineItem>(events.size)
        for (event in events) {
            projectSingle(
                event = event,
                week = week,
                monday = monday,
                weekEnd = weekEnd,
                baseMonday = baseMonday,
                sections = sections,
                sectionByNumber = sectionByNumber,
                exceptionByDate = exceptionMap[event.id.lowercase()],
                out = result
            )
        }
        return result
    }

    private fun projectSingle(
        event: CalendarEvent,
        week: Int,
        monday: LocalDate,
        weekEnd: LocalDate,
        baseMonday: LocalDate,
        sections: List<SectionTime>,
        sectionByNumber: Map<Int, SectionTime>,
        exceptionByDate: Map<String, ScheduleException>?,
        out: MutableList<TimelineItem>
    ) {
        val start = parseDate(event.startDate) ?: parseDate(event.startTime) ?: baseMonday
        val frequency = TimelineProjection.normalizeFrequency(event.frequency)
        val endRepeatType = TaskRecurrence.normalizeEndRepeatType(event.endRepeatType)
        val cap = parseDate(event.endDate)
        val until = if (endRepeatType == "untilDate") parseDate(event.endRepeatUntil) else null
        var effectiveLast = weekEnd
        if (cap != null && cap < effectiveLast) effectiveLast = cap
        if (until != null && until < effectiveLast) effectiveLast = until

        val interval = if (frequency == "biweekly") 2 else event.intervalWeeks.coerceAtLeast(1)
        val baseWeek = ChronoUnit.WEEKS.between(baseMonday, start.minusDays((start.dayOfWeek.value - 1).toLong())).toInt() + 1
        val end = if (frequency == "none") cap ?: parseDate(event.endTime) ?: start else parseDate(event.endTime) ?: start
        val durationStart = if (frequency == "none") start else parseDate(event.startTime) ?: start
        val span = ChronoUnit.DAYS.between(durationStart, end).coerceAtLeast(0)
        val origins = ArrayList<LocalDate>()
        if (frequency == "none") {
            if (start <= weekEnd) {
                origins.add(start)
            }
        } else if (start <= effectiveLast) {
            val isCountLimited = endRepeatType == "count"
            val maxCount = event.endRepeatCount ?: 0
            val customDaysSet = if (event.customDaysOfWeek.isNotEmpty()) event.customDaysOfWeek.toHashSet() else null
            val customWeeksSet = if (event.customWeeks.isNotEmpty()) event.customWeeks.toHashSet() else null
            val applyDayFilter = frequency in DAY_FILTERED_FREQUENCIES
            val startDow = start.dayOfWeek.value
            val startDom = start.dayOfMonth
            // Only origins whose occurrence span can reach this week need to be enumerated.
            val windowStart = maxOf(start, monday.minusDays(span))
            val windowEnd = minOf(effectiveLast, weekEnd)
            var cursor = if (isCountLimited) start else windowStart
            var matchedCount = 0
            while (cursor <= windowEnd) {
                if (isCountLimited && matchedCount >= maxCount) break
                val day = cursor.dayOfWeek.value
                var matches = when (frequency) {
                    "daily" -> true
                    "workdays" -> day <= 5
                    "weekends" -> day >= 6
                    "weekly", "biweekly", "customDays", "customWeeks" ->
                        if (customDaysSet != null) day in customDaysSet else day == startDow
                    "monthly" -> cursor.dayOfMonth == startDom
                    else -> false
                }
                if (applyDayFilter && customDaysSet != null) {
                    matches = day in customDaysSet
                }
                if (matches && (customWeeksSet != null || interval > 1)) {
                    val activeWeek = Math.floorDiv(ChronoUnit.DAYS.between(baseMonday, cursor) - (day - 1), 7L).toInt() + 1
                    if (customWeeksSet != null) matches = activeWeek in customWeeksSet
                    if (interval > 1) matches = matches && Math.floorMod(activeWeek - baseWeek, interval) == 0
                }
                if (matches) {
                    matchedCount++
                    if (cursor >= windowStart) {
                        origins.add(cursor)
                    }
                }
                cursor = cursor.plusDays(1)
            }
        }
        if (origins.isEmpty()) return

        val startClock = if (event.timeMode == "sections") {
            sectionByNumber[event.startSection]?.startTime ?: parseClock(event.startTime, "08:00")
        } else {
            parseClock(event.startTime, "08:00")
        }
        val endClock = if (event.timeMode == "sections") {
            sectionByNumber[event.endSection]?.endTime ?: parseClock(event.endTime, "09:00")
        } else {
            parseClock(event.endTime, "09:00")
        }
        val excluded = if (event.excludedDates.isEmpty()) null else event.excludedDates.toHashSet()
        for (origin in origins) {
            val originStr = origin.toString()
            if (excluded != null && originStr in excluded) continue
            val exception = exceptionByDate?.get(originStr)
            if (exception?.type == ExceptionType.CANCEL && exception.reason == "单次删除") continue
            val firstOffset = maxOf(0L, ChronoUnit.DAYS.between(origin, monday))
            val lastOffset = minOf(span, ChronoUnit.DAYS.between(origin, weekEnd))
            if (firstOffset > lastOffset) continue
            for (offset in firstOffset..lastOffset) {
                val current = origin.plusDays(offset)
                val startTime = if (event.isAllDay || offset > 0) "00:00" else startClock
                val endTime = if (event.isAllDay || offset < span) "23:59" else endClock
                if (!event.isAllDay && startTime >= endTime) continue
                val first = if (event.timeMode == "sections") {
                    event.startSection ?: 1
                } else {
                    sections.firstOrNull { it.endTime > startTime }?.section ?: 1
                }
                val last = if (event.timeMode == "sections") {
                    event.endSection ?: first
                } else {
                    sections.lastOrNull { it.startTime < endTime }?.section ?: first
                }
                val currentStr = current.toString()
                out.add(
                    TimelineItem(
                        id = "event_occ_${event.id}_$currentStr",
                        recurrenceOriginDate = originStr,
                        calendarEventId = event.id,
                        scheduleId = event.id,
                        title = event.title,
                        location = event.location,
                        date = currentStr,
                        dayOfWeek = current.dayOfWeek.value,
                        startSection = first,
                        endSection = maxOf(first, last),
                        startTime = startTime,
                        endTime = endTime,
                        weekNumber = week,
                        isCurrentWeek = true,
                        status = if (exception?.type == ExceptionType.CANCEL) OccurrenceStatus.CANCELLED else OccurrenceStatus.NORMAL,
                        color = event.color,
                        notes = event.description,
                        isAllDay = event.isAllDay,
                        isTask = false,
                        isRecurring = frequency != "none"
                    )
                )
            }
        }
    }
}
