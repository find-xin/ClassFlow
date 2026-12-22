package org.classflow

import org.classflow.data.model.*
import org.classflow.notifications.ReminderCategory
import org.classflow.notifications.ReminderOptions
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
        assertEquals(LocalDateTime.parse("2026-10-27T08:20:00").atZone(zone).toInstant().toEpochMilli(), plans.first { it.key == "classflow_event_e_2026-10-27" }.fireAt)
        assertEquals(LocalDateTime.parse("2026-10-27T08:30:00").atZone(zone).toInstant().toEpochMilli(), plans.first { it.key == "classflow_event_zero_2026-10-27" }.fireAt)
        assertTrue(plans.none { it.title == "inactive" })
        val cancellation = ScheduleException(scheduleId = "e", originalDate = "2026-10-27", type = ExceptionType.CANCEL)
        val cancelledPlans = ReminderPlan.build(sem, listOf(inactive), listOf(event, zero),
            listOf(SectionTime(1, "08:30", "09:15")), listOf(cancellation), true, 15, now, zone)
        assertEquals(1, cancelledPlans.size)
        assertEquals("classflow_event_zero_2026-10-27", cancelledPlans.single().key)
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

        assertTrue(plans.any { it.title == "即将上课：数据结构" })
        assertTrue(plans.any { it.key == "classflow_event_e_free_2026-10-27" })
        assertTrue(plans.none { it.title == "冲突日程" })

        // macOS suppresses events overlapping current-week courses regardless of the course alert toggle.
        val eventsOnly = ReminderPlan.build(sem, listOf(course), listOf(conflicting, freeSlot),
            sections, emptyList(), false, 15, now, zone)
        assertTrue(eventsOnly.none { it.title == "冲突日程" })
        assertTrue(eventsOnly.any { it.key == "classflow_event_e_free_2026-10-27" })
        assertTrue(eventsOnly.none { it.title == "数据结构" })
    }

    @Test fun courseStartAlertAndDefaultCalendarFallback() {
        val zone = ZoneId.of("Asia/Shanghai")
        val now = LocalDateTime.parse("2026-10-27T07:00:00").atZone(zone).toInstant().toEpochMilli()
        val sem = Semester(id = "term", name = "Term", startDate = "2026-09-01", endDate = "2027-02-01", totalWeeks = 20)
        val course = Course(id = "c", semesterId = "term", name = "数据结构", teacher = "张老师", schedules = listOf(
            CourseSchedule(id = "s", dayOfWeek = 2, startSection = 1, endSection = 2, startWeek = 1, endWeek = 20)))
        val sections = listOf(SectionTime(1, "08:30", "09:15"), SectionTime(2, "09:25", "10:10"))
        val legacyEvent = CalendarEvent(id = "legacy", semesterId = "term", title = "旧日程",
            startDate = "2026-10-27", startTime = "10:30", endTime = "11:00",
            alertMinutes = null, reminderConfigured = null)
        val mutedEvent = CalendarEvent(id = "muted", semesterId = "term", title = "免打扰日程",
            startDate = "2026-10-27", startTime = "12:00", endTime = "13:00",
            alertMinutes = null, reminderConfigured = true)
        val allDay = CalendarEvent(id = "allday", semesterId = "term", title = "全天活动",
            startDate = "2026-10-28", isAllDay = true, startTime = "00:00", endTime = "23:59",
            alertMinutes = null, reminderConfigured = null)
        val task = StudyTask(id = "t1", title = "写实验报告", dueDate = "2026-10-28 10:00", notes = "提交 PDF 到教学平台")
        val options = ReminderOptions(
            courseEnabled = true, courseOffset = 15, courseStartAlert = true,
            calendarEnabled = true, defaultCalendarOffset = 15,
            allDayHour = 8, allDayMinute = 30, taskEnabled = true, taskOffset = 30,
            dailyBriefingEnabled = false
        )
        val plans = ReminderPlan.build(sem, listOf(course), listOf(legacyEvent, mutedEvent, allDay),
            sections, emptyList(), options, now, zone, listOf(task))

        val pre = plans.single {
            it.category == ReminderCategory.COURSE && it.eventDate == "2026-10-27"
        }
        assertTrue(pre.key.startsWith("classflow_alert_"))
        assertEquals("即将上课：数据结构", pre.title)
        assertEquals(LocalDateTime.parse("2026-10-27T08:15:00").atZone(zone).toInstant().toEpochMilli(), pre.fireAt)
        val start = plans.single {
            it.category == ReminderCategory.COURSE_START && it.eventDate == "2026-10-27"
        }
        assertTrue(start.key.startsWith("classflow_alert_start_"))
        assertEquals("开始上课：数据结构", start.title)
        assertEquals(LocalDateTime.parse("2026-10-27T08:30:00").atZone(zone).toInstant().toEpochMilli(), start.fireAt)

        // reminderConfigured != true fell back to defaultCalendarOffset.
        val legacyPlan = plans.single { it.key == "classflow_event_legacy_2026-10-27" }
        assertEquals(LocalDateTime.parse("2026-10-27T10:15:00").atZone(zone).toInstant().toEpochMilli(), legacyPlan.fireAt)
        assertEquals("日程提醒：旧日程", legacyPlan.title)
        assertTrue(plans.none { it.title.contains("免打扰日程") })
        val allDayPlan = plans.single { it.key.contains("allday") }
        assertEquals(LocalDateTime.parse("2026-10-28T08:30:00").atZone(zone).toInstant().toEpochMilli(), allDayPlan.fireAt)
        assertTrue(allDayPlan.title.startsWith("今日日程："))

        val taskPlan = plans.single { it.category == ReminderCategory.TASK }
        assertEquals("待办提醒：写实验报告", taskPlan.title)
        assertEquals(LocalDateTime.parse("2026-10-28T09:30:00").atZone(zone).toInstant().toEpochMilli(), taskPlan.fireAt)
        assertEquals("study", taskPlan.targetTab)
        assertTrue(taskPlan.body.contains("提交 PDF"))
    }

    @Test fun dailyBriefingSummarizesUpcomingDaysAndRespectsSnoozeFlag() {
        val zone = ZoneId.of("Asia/Shanghai")
        val now = LocalDateTime.parse("2026-10-27T06:00:00").atZone(zone).toInstant().toEpochMilli()
        val sem = Semester(id = "term", name = "Term", startDate = "2026-09-01", endDate = "2027-02-01", totalWeeks = 20)
        val course = Course(id = "c", semesterId = "term", name = "数据结构", schedules = listOf(
            CourseSchedule(id = "s", dayOfWeek = 2, startSection = 1, endSection = 2, startWeek = 1, endWeek = 20)))
        val sections = listOf(SectionTime(1, "08:30", "09:15"), SectionTime(2, "09:25", "10:10"))
        val task = StudyTask(id = "t1", title = "复习图论", dueDate = "2026-10-27")
        val options = ReminderOptions(
            courseStartAlert = false, defaultCalendarOffset = null,
            dailyBriefingEnabled = true, briefingHour = 7, briefingMinute = 30,
            courseEnabled = false, taskEnabled = false
        )
        val plans = ReminderPlan.build(sem, listOf(course), emptyList(), sections, emptyList(),
            options, now, zone, listOf(task))
        val briefings = plans.filter { it.category == ReminderCategory.DAILY_BRIEFING }
        assertEquals(7, briefings.size)
        val today = briefings.first()
        assertEquals("classflow_daily_briefing_20261027", today.key)
        assertEquals("今日行程概览", today.title)
        assertEquals("今日共 1 节课 · 1 项待办到期", today.subtitle)
        assertTrue(today.body.contains("首节课：08:30 《数据结构》"))
        assertTrue(today.body.contains("待办截止：《复习图论》"))
        assertFalse(today.allowsSnooze)
        val tomorrow = briefings[1]
        assertEquals("全天无排期", tomorrow.subtitle)
        assertEquals("今天暂无课程、日程与到期待办，享受轻松的一天！", tomorrow.body)
    }

    @Test fun completedTaskAndExplicitSilentCalendarDoNotRemind() {
        val zone = ZoneId.of("Asia/Shanghai")
        val now = LocalDateTime.parse("2026-10-27T06:00:00").atZone(zone).toInstant().toEpochMilli()
        val sem = Semester(id = "term", name = "Term", startDate = "2026-09-01", endDate = "2027-02-01", totalWeeks = 20)
        val silent = CalendarEvent(id = "silent", semesterId = "term", title = "不提醒",
            startDate = "2026-10-27", startTime = "10:00", endTime = "11:00",
            alertMinutes = null, reminderConfigured = true)
        val done = StudyTask(id = "done", title = "已完成", dueDate = "2026-10-27 09:00", isCompleted = true)
        val options = ReminderOptions(dailyBriefingEnabled = false, defaultCalendarOffset = 15)
        val plans = ReminderPlan.build(sem, emptyList(), listOf(silent), emptyList(), emptyList(),
            options, now, zone, listOf(done))
        assertTrue(plans.isEmpty())
    }

    @Test fun plannedRemindersCarryOccurrenceAndScheduleIdentity() {
        val zone = ZoneId.of("Asia/Shanghai")
        val now = LocalDateTime.parse("2026-10-27T07:00:00").atZone(zone).toInstant().toEpochMilli()
        val sem = Semester(id = "term", name = "Term", startDate = "2026-09-01", endDate = "2027-02-01", totalWeeks = 20)
        val course = Course(id = "c", semesterId = "term", name = "操作系统", schedules = listOf(
            CourseSchedule(id = "s", dayOfWeek = 2, startSection = 1, endSection = 1, startWeek = 1, endWeek = 20)))
        val sections = listOf(SectionTime(1, "08:30", "09:15"))
        val event = CalendarEvent(id = "e_free", semesterId = "term", title = "小组会",
            startDate = "2026-10-27", startTime = "10:30", endTime = "11:00", alertMinutes = 10)

        val plans = ReminderPlan.build(sem, listOf(course), listOf(event), sections, emptyList(), true, 15, now, zone)
        val coursePlan = plans.first { it.key.startsWith("classflow_alert_") }
        assertNotNull(coursePlan.occurrenceId)
        assertEquals("s", coursePlan.scheduleId)
        val eventPlan = plans.single { it.key == "classflow_event_e_free_2026-10-27" }
        assertEquals("event_occ_e_free_2026-10-27", eventPlan.occurrenceId)
        assertEquals("e_free", eventPlan.scheduleId)
    }
}
