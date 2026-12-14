package org.classflow.notifications

import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.*
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId

data class PlannedReminder(val key: String, val title: String, val location: String?, val fireAt: Long)

object ReminderPlan {
    fun build(semester: Semester, courses: List<Course>, events: List<CalendarEvent>,
              sections: List<SectionTime>, exceptions: List<ScheduleException>,
              courseEnabled: Boolean, courseOffset: Int, now: Long, zone: ZoneId): List<PlannedReminder> {
        val firstDay = java.time.Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
        val currentWeek = TimelineProjection.calculateCurrentWeek(semester.startDate, semester.totalWeeks, java.util.Date(now))
        val alertEvents = events.filter { !it.isAllDay && (it.alertMinutes ?: -1) >= 0 }
        val eventMap = alertEvents.associateBy { it.id }
        val plans = mutableListOf<PlannedReminder>()
        for (week in currentWeek..minOf(semester.totalWeeks, currentWeek + 2)) {
            // Project each entity independently: the screen projection merges similarly named
            // cards, which must never erase an independent reminder.
            val courseItems = if (courseEnabled) courses.flatMap { course ->
                TimelineProjection.projectOccurrences(listOf(course), emptyList(), week, currentWeek,
                    sections, semester.totalWeeks, false, semester.startDate, exceptions)
            } else emptyList()
            val eventItems = alertEvents.flatMap { event ->
                TimelineProjection.projectOccurrences(emptyList(), listOf(event), week, currentWeek,
                    sections, semester.totalWeeks, false, semester.startDate, exceptions)
            }
            // Match the timetable canvas: a current-week course suppresses a timed event that
            // occupies the same slot, so only the course reminder is delivered.
            val activeCourses = courseItems.filter {
                it.isCurrentWeek && it.status != OccurrenceStatus.CANCELLED
            }
            val items = courseItems + eventItems.filter { event ->
                activeCourses.none { course ->
                    course.date == event.date && overlapsInTime(event, course)
                }
            }
            for (item in items) {
                if (!item.isCurrentWeek || item.status == OccurrenceStatus.CANCELLED || item.isAllDay) continue
                val day = try { LocalDate.parse(item.date) } catch (_: Exception) { continue }
                if (day < firstDay || day > firstDay.plusDays(7)) continue
                val offset = if (item.calendarEventId != null) eventMap[item.calendarEventId]?.alertMinutes
                             else if (item.courseId != null && courseEnabled) courseOffset else null
                if (offset == null || offset < 0) continue
                val start = item.startTime?.let { raw ->
                    try { LocalTime.parse(raw.take(5)) } catch (_: Exception) { null }
                } ?: continue
                val fire = LocalDateTime.of(day, start).atZone(zone).toInstant().toEpochMilli() - offset * 60_000L
                if (fire > now) plans.add(PlannedReminder(item.id, item.title, item.location, fire))
            }
        }
        return plans.distinctBy { it.key }.sortedBy { it.fireAt }
    }

    /// Mirrors the timetable's active-course precedence for timed reminders.
    private fun overlapsInTime(a: TimelineItem, b: TimelineItem): Boolean {
        val aStart = parseMinutes(a.startTime) ?: return false
        val aEnd = parseMinutes(a.endTime) ?: return false
        val bStart = parseMinutes(b.startTime) ?: return false
        val bEnd = parseMinutes(b.endTime) ?: return false
        return aStart < bEnd && bStart < aEnd
    }

    private fun parseMinutes(raw: String?): Int? {
        if (raw == null || raw.length < 5) return null
        val hour = raw.substring(0, 2).toIntOrNull() ?: return null
        val minute = raw.substring(3, 5).toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return hour * 60 + minute
    }
}
