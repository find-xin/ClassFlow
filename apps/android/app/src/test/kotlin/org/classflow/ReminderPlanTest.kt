package org.classflow

import org.classflow.data.model.*
import org.classflow.notifications.ReminderPlan
import org.junit.Assert.*
import org.junit.Test
import java.time.*

class ReminderPlanTest {
    @Test fun respectsCourseWeeksAndEventOffsets() {
        val zone = ZoneId.of("Asia/Shanghai")
        val now = LocalDateTime.parse("2026-10-27T07:00:00").atZone(zone).toInstant().toEpochMilli()
        val sem = Semester(id = "term", name = "Term", startDate = "2026-09-01", endDate = "2027-02-01", totalWeeks = 20)
        val inactive = Course(id = "c", semesterId = "term", name = "inactive", schedules = listOf(
            CourseSchedule(id = "s", dayOfWeek = 2, startSection = 1, endSection = 1, startWeek = 11, endWeek = 16)))
        val event = CalendarEvent(id = "e", semesterId = "term", title = "event", startDate = "2026-10-27", startTime = "08:30", endTime = "09:00", alertMinutes = 10)
        val none = event.copy(id = "nil", alertMinutes = null)
        val zero = event.copy(id = "zero", alertMinutes = 0)
        val plans = ReminderPlan.build(sem, listOf(inactive), listOf(event, none, zero),
            listOf(SectionTime(1, "08:30", "09:15")), emptyList(), true, 15, now, zone)
        assertEquals(2, plans.size)
        assertEquals(LocalDateTime.parse("2026-10-27T08:20:00").atZone(zone).toInstant().toEpochMilli(), plans.first { it.key.contains("event_occ_e_") }.fireAt)
        assertEquals(LocalDateTime.parse("2026-10-27T08:30:00").atZone(zone).toInstant().toEpochMilli(), plans.first { it.key.contains("event_occ_zero_") }.fireAt)
        assertTrue(plans.none { it.title == "inactive" })
        val cancellation = ScheduleException(scheduleId = "e", originalDate = "2026-10-27", type = ExceptionType.CANCEL)
        val cancelledPlans = ReminderPlan.build(sem, listOf(inactive), listOf(event, zero),
            listOf(SectionTime(1, "08:30", "09:15")), listOf(cancellation), true, 15, now, zone)
        assertEquals(1, cancelledPlans.size)
        assertTrue(cancelledPlans.single().key.contains("event_occ_zero_"))
    }

    @Test fun overlappingCourseSuppressesEventReminderOnly() {
        val zone = ZoneId.of("Asia/Shanghai")
        val now = LocalDateTime.parse("2026-10-27T07:00:00").atZone(zone).toInstant().toEpochMilli()
        val sem = Semester(id = "term", name = "Term", startDate = "2026-09-01", endDate = "2027-02-01", totalWeeks = 20)
        val course = Course(id = "c", semesterId = "term", name = "数据结构", schedules = listOf(
            CourseSchedule(id = "s", dayOfWeek = 2, startSection = 1, endSection = 2, startWeek = 1, endWeek = 20)))
        val sections = listOf(SectionTime(1, "08:30", "09:15"), SectionTime(2, "09:25", "10:10"))
        val conflicting = CalendarEvent(id = "e_conflict", semesterId = "term", title = "冲突日程",
            startDate = "2026-10-27", startTime = "08:40", endTime = "09:00", alertMinutes = 10)
        val freeSlot = CalendarEvent(id = "e_free", semesterId = "term", title = "空闲日程",
            startDate = "2026-10-27", startTime = "10:30", endTime = "11:00", alertMinutes = 10)

        val plans = ReminderPlan.build(sem, listOf(course), listOf(conflicting, freeSlot),
            sections, emptyList(), true, 15, now, zone)

        assertTrue(plans.any { it.title == "数据结构" })
        assertTrue(plans.any { it.key.contains("event_occ_e_free_") })
        assertTrue(plans.none { it.title == "冲突日程" })

        // Disabling course reminders removes the suppression source, so both events notify again.
        val eventsOnly = ReminderPlan.build(sem, listOf(course), listOf(conflicting, freeSlot),
            sections, emptyList(), false, 15, now, zone)
        assertTrue(eventsOnly.any { it.title == "冲突日程" })
        assertTrue(eventsOnly.any { it.title == "空闲日程" })
        assertTrue(eventsOnly.none { it.title == "数据结构" })
    }
}
