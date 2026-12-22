package org.classflow.notifications

import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.*
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

object ReminderPlan {
    private const val DAY_MILLIS = 24 * 60 * 60_000L

    fun build(
        semester: Semester,
        courses: List<Course>,
        events: List<CalendarEvent>,
        sections: List<SectionTime>,
        exceptions: List<ScheduleException>,
        courseEnabled: Boolean,
        courseOffset: Int,
        now: Long,
        zone: ZoneId
    ): List<PlannedReminder> = build(
        semester, courses, events, sections, exceptions,
        options = ReminderOptions(
            courseEnabled = courseEnabled,
            courseOffset = courseOffset,
            courseStartAlert = false,
            taskEnabled = false,
            dailyBriefingEnabled = false
        ),
        now = now, zone = zone
    )

    fun build(
        semester: Semester,
        courses: List<Course>,
        events: List<CalendarEvent>,
        sections: List<SectionTime>,
        exceptions: List<ScheduleException>,
        options: ReminderOptions,
        now: Long,
        zone: ZoneId,
        tasks: List<StudyTask> = emptyList()
    ): List<PlannedReminder> {
        val firstDay = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
        val currentWeek = TimelineProjection.calculateCurrentWeek(semester.startDate, semester.totalWeeks, java.util.Date(now), zone.id)

        val calendarEvents = events.filter { !it.isTask }
        val taskEvents = events.filter { it.isTask && !it.isCompleted }
        val allTasks = (tasks + taskEvents.map {
            StudyTask(
                id = it.id,
                title = it.title,
                courseName = it.courseName,
                isCompleted = it.isCompleted,
                dueDate = it.dueDate,
                notes = it.description
            )
        }).filter { !it.isCompleted }.distinctBy { it.id }

        val resolvedEventOffsets = calendarEvents.associate { event ->
            val offset = when {
                event.alertMinutes != null -> event.alertMinutes
                event.reminderConfigured != true -> options.defaultCalendarOffset
                else -> null
            }
            event.id to offset?.takeIf { it >= 0 }
        }
        val alertEvents = calendarEvents.filter { resolvedEventOffsets[it.id] != null }
        val briefingEvents = calendarEvents
        val maxOffsetDays = (resolvedEventOffsets.values.filterNotNull().maxOrNull() ?: 0) / 1440
        val windowDays = maxOf(8, maxOffsetDays + 8)
        val windowEnd = firstDay.plusDays(windowDays.toLong())
        val maxWeeksAhead = ((windowDays + 6) / 7) + 2

        val coursePlans = mutableListOf<PlannedReminder>()
        val eventPlans = mutableListOf<PlannedReminder>()
        val briefingCourseItems = mutableListOf<TimelineItem>()
        val briefingEventItems = mutableListOf<TimelineItem>()
        val ticketedCourseIds = mutableSetOf<String>()
        val ticketedEventIds = mutableSetOf<String>()

        for (week in currentWeek..minOf(semester.totalWeeks, currentWeek + maxWeeksAhead)) {
            // Project each entity independently: same-name cards on screen must never merge reminders.
            val projectedCourses = courses.flatMap { course ->
                TimelineProjection.projectOccurrences(
                    listOf(course), emptyList(), week, currentWeek,
                    sections, semester.totalWeeks, false, semester.startDate, exceptions
                )
            }
            val projectedAlertEvents = alertEvents.flatMap { event ->
                TimelineProjection.projectOccurrences(
                    emptyList(), listOf(event), week, currentWeek,
                    sections, semester.totalWeeks, false, semester.startDate, exceptions
                )
            }
            val projectedBriefingEvents = if (options.dailyBriefingEnabled) {
                briefingEvents.flatMap { event ->
                    TimelineProjection.projectOccurrences(
                        emptyList(), listOf(event), week, currentWeek,
                        sections, semester.totalWeeks, false, semester.startDate, exceptions
                    )
                }
            } else emptyList()

            val activeCourses = projectedCourses.filter {
                it.isCurrentWeek && it.status != OccurrenceStatus.CANCELLED
            }
            fun suppressed(candidates: List<TimelineItem>): List<TimelineItem> =
                candidates.filter { event ->
                    event.isAllDay || activeCourses.none { course ->
                        course.date == event.date && overlapsInTime(event, course, sections)
                    }
                }

            val visibleAlertEvents = suppressed(projectedAlertEvents)
            val visibleBriefingEvents = suppressed(projectedBriefingEvents)

            if (options.courseEnabled) {
                for (item in activeCourses) {
                    if (ticketedCourseIds.add(item.id).not() || item.isAllDay) continue
                    val day = parseDate(item.date) ?: continue
                    if (day < firstDay || day > windowEnd) continue
                    val start = parseStartInstant(item, day, zone) ?: continue
                    val section = sectionRangeLabel(item.startSection, item.endSection)
                    val room = item.location?.trim()?.takeIf { it.isNotEmpty() }
                    val teacher = item.teacher?.trim()?.takeIf { it.isNotEmpty() }
                    val startClock = item.startTime?.take(5).orEmpty()
                    if (options.courseOffset >= 0) {
                        val fire = start.toEpochMilli() - options.courseOffset * 60_000L
                        if (fire > now) {
                            val subtitle = buildString {
                                append("还有 ")
                                append(offsetText(options.courseOffset))
                                if (room != null) append(" · 教室：$room")
                            }
                            val body = buildString {
                                append("$startClock 上课（$section）")
                                if (teacher != null) append(" | 教师：$teacher")
                            }
                            coursePlans += PlannedReminder(
                                key = "classflow_alert_${item.id}",
                                title = "即将上课：${item.title}",
                                location = room,
                                fireAt = fire,
                                category = ReminderCategory.COURSE,
                                subtitle = subtitle,
                                body = body,
                                targetTab = "timetable",
                                sourceId = item.courseId ?: item.id,
                                eventDate = item.date,
                                colorHex = item.color,
                                startTimeText = startClock,
                                eventStartAt = start.toEpochMilli(),
                                occurrenceId = item.id,
                                scheduleId = item.scheduleId
                            )
                        }
                    }
                    if (options.courseStartAlert) {
                        val fire = start.toEpochMilli()
                        if (fire > now) {
                            val subtitle = buildString {
                                append(section)
                                if (room != null) append(" · 教室：$room")
                            }
                            val body = buildString {
                                append("现在开始（$startClock）")
                                if (teacher != null) append(" | 教师：$teacher")
                            }
                            coursePlans += PlannedReminder(
                                key = "classflow_alert_start_${item.id}",
                                title = "开始上课：${item.title}",
                                location = room,
                                fireAt = fire,
                                category = ReminderCategory.COURSE_START,
                                subtitle = subtitle,
                                body = body,
                                targetTab = "timetable",
                                sourceId = item.courseId ?: item.id,
                                eventDate = item.date,
                                colorHex = item.color,
                                startTimeText = startClock,
                                eventStartAt = start.toEpochMilli(),
                                occurrenceId = item.id,
                                scheduleId = item.scheduleId
                            )
                        }
                    }
                }
            }

            if (options.calendarEnabled) {
                for (item in visibleAlertEvents) {
                    if (item.status == OccurrenceStatus.CANCELLED) continue
                    if (item.recurrenceOriginDate != null && item.date != item.recurrenceOriginDate) continue
                    val event = calendarEvents.firstOrNull { it.id == item.calendarEventId } ?: continue
                    val offset = resolvedEventOffsets[event.id] ?: continue
                    val day = parseDate(item.date) ?: continue
                    if (day < firstDay || day > windowEnd) continue
                    val key = "classflow_event_${event.id}_${item.date}"
                    if (ticketedEventIds.add(key).not()) continue
                    val room = event.location?.trim()?.takeIf { it.isNotEmpty() }
                    val notes = event.description?.trim()?.takeIf { it.isNotEmpty() }
                    if (event.isAllDay || item.isAllDay) {
                        val anchor = day.atTime(safeHour(options.allDayHour), safeMinute(options.allDayMinute)).atZone(zone)
                        val daysBefore = if (offset >= 1440) offset / 1440 else 0
                        val fire = anchor.minusDays(daysBefore.toLong()).toInstant().toEpochMilli()
                        if (fire <= now) continue
                        val subtitle = if (room != null) "全天 · $room" else "全天日程"
                        val body = buildString {
                            if (daysBefore > 0) append("提前 $daysBefore 天提醒（${item.date}）")
                            else append("今日全天日程")
                            if (room != null) append(" | 地点：$room")
                            if (notes != null) append(" | ${notes.take(48)}")
                        }
                        eventPlans += PlannedReminder(
                            key = key,
                            title = "今日日程：${event.title}",
                            location = room,
                            fireAt = fire,
                            category = ReminderCategory.CALENDAR_EVENT,
                            subtitle = subtitle,
                            body = body,
                            targetTab = "timetable",
                            sourceId = event.id,
                            eventDate = item.date,
                            colorHex = event.color,
                            startTimeText = "全天",
                            eventStartAt = anchor.toInstant().toEpochMilli(),
                            allowsSnooze = true,
                            occurrenceId = item.id,
                            scheduleId = event.id
                        )
                    } else {
                        val start = parseStartInstant(item, day, zone) ?: continue
                        val fire = start.toEpochMilli() - offset * 60_000L
                        if (fire <= now) continue
                        val startClock = item.startTime?.take(5).orEmpty()
                        val title = if (offset == 0) "日程开始：${event.title}" else "日程提醒：${event.title}"
                        val subtitle = buildString {
                            if (offset == 0) {
                                append("$startClock 开始")
                            } else {
                                append("还有 ")
                                append(offsetText(offset))
                                append("开始")
                            }
                            if (room != null) append(" · $room")
                        }
                        val body = buildString {
                            if (offset == 0) append("日程现在开始（$startClock）")
                            else append("开始时间：$startClock")
                            if (room != null) append(" | 地点：$room")
                            if (notes != null) append(" | ${notes.take(48)}")
                        }
                        eventPlans += PlannedReminder(
                            key = key,
                            title = title,
                            location = room,
                            fireAt = fire,
                            category = ReminderCategory.CALENDAR_EVENT,
                            subtitle = subtitle,
                            body = body,
                            targetTab = "timetable",
                            sourceId = event.id,
                            eventDate = item.date,
                            colorHex = event.color,
                            startTimeText = startClock,
                            eventStartAt = start.toEpochMilli(),
                            allowsSnooze = true,
                            occurrenceId = item.id,
                            scheduleId = event.id
                        )
                    }
                }
            }

            if (options.dailyBriefingEnabled) {
                for (item in activeCourses) {
                    if (item.date >= firstDay.toString() && item.date <= firstDay.plusDays(6).toString()) {
                        briefingCourseItems += item
                    }
                }
                for (item in visibleBriefingEvents) {
                    if (item.status == OccurrenceStatus.CANCELLED) continue
                    if (item.date >= firstDay.toString() && item.date <= firstDay.plusDays(6).toString()) {
                        briefingEventItems += item
                    }
                }
            }
        }

        val uniqueCoursePlans = coursePlans.sortedWith(compareBy({ it.fireAt }, { it.key })).take(options.maxCourse)
        val uniqueEventPlans = eventPlans.sortedWith(compareBy({ it.fireAt }, { it.key })).take(options.maxCalendar)
        val taskPlans = if (options.taskEnabled) taskReminders(allTasks, options, now, zone).take(options.maxTasks) else emptyList()
        val briefingPlans = if (options.dailyBriefingEnabled) {
            dailyBriefings(
                firstDay, now, zone, options.briefingHour, options.briefingMinute,
                briefingCourseItems.distinctBy { it.id },
                briefingEventItems.distinctBy { it.id },
                allTasks
            ).take(options.maxBriefing)
        } else emptyList()

        return (uniqueCoursePlans + uniqueEventPlans + taskPlans + briefingPlans)
            .sortedWith(compareBy({ it.fireAt }, { it.key }))
            .distinctBy { it.key }
    }

    private fun taskReminders(
        tasks: List<StudyTask>,
        options: ReminderOptions,
        now: Long,
        zone: ZoneId
    ): List<PlannedReminder> {
        val horizon = now + 8 * DAY_MILLIS
        val out = mutableListOf<PlannedReminder>()
        for (task in tasks) {
            if (task.isCompleted) continue
            val raw = task.dueDate?.trim().orEmpty()
            if (raw.isEmpty()) continue
            val normalized = raw.replace('T', ' ')
            val result = if (normalized.length >= 16) {
                runCatching {
                    val day = LocalDate.parse(normalized.substring(0, 10))
                    val time = LocalTime.parse(normalized.substring(11, 16))
                    day to time
                }.getOrNull()
            } else if (normalized.length >= 10) {
                runCatching {
                    val day = LocalDate.parse(normalized.substring(0, 10))
                    day to null
                }.getOrNull()
            } else null
            val (day, time) = result ?: continue
            val hasClock = time != null
            val anchor = day.atTime(
                time ?: LocalTime.of(safeHour(options.allDayHour), safeMinute(options.allDayMinute))
            ).atZone(zone).toInstant().toEpochMilli()
            val fire = if (hasClock) anchor - options.taskOffset * 60_000L else anchor
            if (fire <= now || fire > horizon) continue
            val timeText = if (hasClock) time!!.toString().take(5) else "今日截止"
            val subtitle = when {
                !hasClock -> "今日待办截止提醒"
                options.taskOffset == 0 -> "截止时间 $timeText"
                else -> "距截止还有 ${options.taskOffset} 分钟（$timeText）"
            }
            val notes = task.notes?.trim().orEmpty()
            val body = if (notes.isNotEmpty()) "截止：$timeText | ${notes.take(60)}" else "待办事项即将截止，请及时处理。"
            out += PlannedReminder(
                key = "classflow_task_${task.id}",
                title = "待办提醒：${task.title}",
                location = null,
                fireAt = fire,
                category = ReminderCategory.TASK,
                subtitle = subtitle,
                body = body,
                targetTab = "study",
                sourceId = task.id,
                eventDate = task.dueDate?.take(10),
                colorHex = "#56A3A6",
                startTimeText = timeText,
                eventStartAt = anchor,
                allowsSnooze = true
            )
        }
        return out.sortedWith(compareBy({ it.fireAt }, { it.key }))
    }

    private fun dailyBriefings(
        firstDay: LocalDate,
        now: Long,
        zone: ZoneId,
        hour: Int,
        minute: Int,
        courses: List<TimelineItem>,
        events: List<TimelineItem>,
        tasks: List<StudyTask>
    ): List<PlannedReminder> {
        val out = mutableListOf<PlannedReminder>()
        val formatter = DateTimeFormatter.ofPattern("yyyyMMdd")
        for (offset in 0..6) {
            val day = firstDay.plusDays(offset.toLong())
            val fire = day.atTime(safeHour(hour), safeMinute(minute)).atZone(zone).toInstant().toEpochMilli()
            if (fire <= now) continue
            val keyDate = day.toString()
            val dayCourses = courses.filter { it.date == keyDate }
            val dayEvents = events.filter { it.date == keyDate }
            val dayTasks = tasks.filter { !it.isCompleted && it.dueDate?.trim()?.take(10) == keyDate }
            val countParts = buildList {
                if (dayCourses.isNotEmpty()) add("${dayCourses.size} 节课")
                if (dayEvents.isNotEmpty()) add("${dayEvents.size} 个日程")
                if (dayTasks.isNotEmpty()) add("${dayTasks.size} 项待办到期")
            }
            val title = "今日行程概览"
            val subtitle: String
            val body: String
            if (countParts.isEmpty()) {
                subtitle = "全天无排期"
                body = "今天暂无课程、日程与到期待办，享受轻松的一天！"
            } else {
                subtitle = "今日共 " + countParts.joinToString(" · ")
                val timed = (dayCourses + dayEvents)
                    .filter { !it.isAllDay }
                    .sortedWith(compareBy({ it.startTime ?: "99:99" }, { it.id }))
                val details = mutableListOf<String>()
                val first = timed.firstOrNull()
                if (first != null) {
                    val prefix = first.startTime?.take(5)?.let { "$it " } ?: ""
                    val room = first.location?.trim()?.takeIf { it.isNotEmpty() }?.let { "（$it）" } ?: ""
                    val kind = if (first.calendarEventId == null) "首节课" else "首个日程"
                    details += "$kind：$prefix《${first.title}》$room"
                } else {
                    val firstAllDay = dayEvents.firstOrNull { it.isAllDay }
                    if (firstAllDay != null) details += "全天日程：《${firstAllDay.title}》"
                }
                dayTasks.firstOrNull()?.let { details += "待办截止：《${it.title}》" }
                body = details.joinToString("；")
            }
            val tab = if (dayCourses.isEmpty() && dayEvents.isNotEmpty()) "schedule" else "timetable"
            out += PlannedReminder(
                key = "classflow_daily_briefing_${day.format(formatter)}",
                title = title,
                location = null,
                fireAt = fire,
                category = ReminderCategory.DAILY_BRIEFING,
                subtitle = subtitle,
                body = body,
                targetTab = tab,
                sourceId = day.format(formatter),
                eventDate = keyDate,
                colorHex = "#007AFF",
                startTimeText = "%02d:%02d".format(safeHour(hour), safeMinute(minute)),
                eventStartAt = fire,
                allowsSnooze = false
            )
        }
        return out
    }

    private fun parseDate(raw: String): LocalDate? =
        runCatching { LocalDate.parse(raw.take(10)) }.getOrNull()

    private fun parseStartInstant(item: TimelineItem, day: LocalDate, zone: ZoneId): Instant? {
        val raw = item.startTime?.take(5) ?: return null
        val time = runCatching { LocalTime.parse(raw) }.getOrNull() ?: return null
        return LocalDateTime.of(day, time).atZone(zone).toInstant()
    }

    private fun sectionRangeLabel(start: Int, end: Int): String =
        if (start == end) "第 $start 节" else "第 $start-$end 节"

    private fun offsetText(minutes: Int): String = when {
        minutes >= 1440 && minutes % 1440 == 0 -> "${minutes / 1440} 天"
        minutes >= 60 && minutes % 60 == 0 -> "${minutes / 60} 小时"
        else -> "$minutes 分钟"
    }

    private fun safeHour(hour: Int): Int = hour.coerceIn(0, 23)
    private fun safeMinute(minute: Int): Int = minute.coerceIn(0, 59)

    /// Mirrors macOS `TimelineItemOverlap.itemsOverlap`: minutes first, section-time fallback,
    /// then section-range overlap when either item has no parseable clock time.
    private fun overlapsInTime(a: TimelineItem, b: TimelineItem, sections: List<SectionTime>): Boolean {
        val aRange = minutesRange(a, sections)
        val bRange = minutesRange(b, sections)
        if (aRange != null && bRange != null) {
            return aRange.first < bRange.second && bRange.first < aRange.second
        }
        val aSections = minOf(a.startSection, a.endSection)..maxOf(a.startSection, a.endSection)
        val bSections = minOf(b.startSection, b.endSection)..maxOf(b.startSection, b.endSection)
        return aSections.first <= bSections.last && bSections.first <= aSections.last
    }

    private fun minutesRange(item: TimelineItem, sections: List<SectionTime>): Pair<Int, Int>? {
        val directStart = parseMinutes(item.startTime)
        val directEnd = parseMinutes(item.endTime)
        if (directStart != null && directEnd != null && directEnd > directStart) {
            return directStart to directEnd
        }
        var firstMatch: SectionTime? = null
        var lastMatch: SectionTime? = null
        for (sec in sections) {
            if (sec.section >= item.startSection && sec.section <= item.endSection) {
                if (firstMatch == null) firstMatch = sec
                lastMatch = sec
            }
        }
        val sectionStart = firstMatch?.let { parseMinutes(it.startTime) }
        val sectionEnd = lastMatch?.let { parseMinutes(it.endTime) }
        if (sectionStart != null && sectionEnd != null && sectionEnd > sectionStart) {
            return sectionStart to sectionEnd
        }
        if (directStart != null) return directStart to (directStart + 45)
        return null
    }

    private fun parseMinutes(raw: String?): Int? {
        if (raw == null || raw.length < 5) return null
        val hour = raw.substring(0, 2).toIntOrNull() ?: return null
        val minute = raw.substring(3, 5).toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return hour * 60 + minute
    }
}
