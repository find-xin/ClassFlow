package org.classflow

import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.ScheduleMutationCoordinator
import org.classflow.data.local.TaskRecurrence
import org.classflow.data.local.TimelineProjection
import org.classflow.data.local.WeekPatternRules
import org.classflow.data.model.*
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.util.Date

class CoreAuditRegressionTest {

    private val semesterStart = "2026-09-07"

    @Test fun missingCustomWeeksDoesNotInventWeekLimit() {
        val json = JSONArray().put(JSONObject().apply {
            put("id", "c_all"); put("semesterId", "s"); put("name", "全学期课")
            put("schedules", JSONArray().put(JSONObject().apply {
                put("id", "sc_all"); put("dayOfWeek", 1); put("startSection", 1); put("endSection", 2)
                put("weekPattern", JSONObject().apply {
                    put("type", "all"); put("startWeek", 1); put("endWeek", 20)
                })
            }))
        })
        val course = CourseDataManager.deserializeCourses(json.toString()).single()
        val schedule = course.schedules.single()
        assertTrue(schedule.customWeeks.isEmpty())

        val week20 = TimelineProjection.projectOccurrences(
            courses = listOf(course), schedules = emptyList(), selectedWeek = 20, currentWeek = 20,
            sectionTimes = emptyList(), totalWeeks = 20, showNonCurrentWeekCourses = false,
            semesterStartDate = semesterStart
        )
        assertEquals(1, week20.size)
        assertTrue(week20.single().isCurrentWeek)
    }

    @Test fun weekPatternRulesMatchSwiftSemantics() {
        assertTrue(WeekPatternRules.isActive(WeekPatternType.ALL, 1, 20, emptyList(), 20, 20))
        assertTrue(WeekPatternRules.isActive(WeekPatternType.ALL, 3, 10, listOf(3, 4, 5), 4, 20))
        assertTrue(WeekPatternRules.isActive(WeekPatternType.ODD, 1, 10, listOf(2), 3, 20))
        assertFalse(WeekPatternRules.isActive(WeekPatternType.ODD, 1, 10, listOf(4), 4, 20))
        assertTrue(WeekPatternRules.isActive(WeekPatternType.CUSTOM, 1, 3, listOf(1, 3), 3, 20))
        assertFalse(WeekPatternRules.isActive(WeekPatternType.CUSTOM, 1, 3, listOf(1, 3), 2, 20))

        val contiguous = WeekPatternRules.canonicalize(listOf(1, 2, 3, 4))
        assertEquals(WeekPatternType.ALL, contiguous.type)
        assertEquals(1, contiguous.startWeek)
        assertEquals(4, contiguous.endWeek)
        val odd = WeekPatternRules.canonicalize(listOf(1, 3, 5))
        assertEquals(WeekPatternType.ODD, odd.type)
        val even = WeekPatternRules.canonicalize(listOf(2, 4, 6))
        assertEquals(WeekPatternType.EVEN, even.type)
        val custom = WeekPatternRules.canonicalize(listOf(1, 2, 4))
        assertEquals(WeekPatternType.CUSTOM, custom.type)
        assertEquals(listOf(1, 2, 4), custom.customWeeks)
    }

    @Test fun currentWeekIsDstSafeInSemesterTimeZone() {
        // America/New_York springs forward on 2026-03-08; civil day math must still see 63/70 days.
        val mar9 = Date.from(Instant.parse("2026-03-09T16:00:00Z"))
        val mar16 = Date.from(Instant.parse("2026-03-16T16:00:00Z"))
        assertEquals(10, TimelineProjection.calculateCurrentWeek("2026-01-05", 20, mar9, "America/New_York"))
        assertEquals(11, TimelineProjection.calculateCurrentWeek("2026-01-05", 20, mar16, "America/New_York"))
        assertEquals("2026-03-16", TimelineProjection.calculateDateString("2026-01-05", 11, 1))
    }

    @Test fun taskRecurrenceAnchorsStartDatePreservesDueTimeAndCount() {
        val semester = Semester(id = "s", name = "x", startDate = semesterStart, endDate = "2027-01-24", totalWeeks = 20)
        val task = StudyTask(
            id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            title = "复习",
            startDate = "2026-10-19",
            dueDate = "2026-10-23 18:00",
            frequency = "weekly",
            endRepeatType = "count",
            endRepeatCount = 3
        )
        assertEquals("2026-10-26", TaskRecurrence.nextOccurrenceDate(task, semester.startDate))
        val successor = TaskRecurrence.nextTask(task, semester)!!
        assertEquals("2026-10-26", successor.startDate)
        assertEquals("2026-10-30 18:00", successor.dueDate)
        assertEquals(2, successor.endRepeatCount)
        assertEquals(0, successor.completedMinutes)
        assertFalse(successor.isCompleted)

        val replay = TaskRecurrence.nextTask(task, semester)!!
        assertEquals(successor.id, replay.id)
        val second = TaskRecurrence.nextTask(successor, semester)!!
        assertEquals(1, second.endRepeatCount)
        assertNull(TaskRecurrence.nextTask(second, semester))
    }

    @Test fun taskRecurrenceHonorsCustomWeeksAndCustomDays() {
        val semester = Semester(id = "s", name = "x", startDate = semesterStart, endDate = "2027-01-24", totalWeeks = 20)
        val customWeeks = StudyTask(
            id = "t-week", title = "隔周任务", startDate = "2026-09-07", dueDate = "2026-09-07",
            frequency = "customWeeks", customWeeks = listOf(1, 3)
        )
        assertEquals("2026-09-21", TaskRecurrence.nextOccurrenceDate(customWeeks, semester.startDate))

        val customDays = StudyTask(
            id = "t-day", title = "周一周三", startDate = "2026-09-07", dueDate = "2026-09-07",
            frequency = "customDays", customDaysOfWeek = listOf(1, 3)
        )
        assertEquals("2026-09-09", TaskRecurrence.nextOccurrenceDate(customDays, semester.startDate))
    }

    @Test fun exceptionLookupAndScheduleMutationIgnoreCase() {
        val schedule = CourseSchedule(
            id = "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA",
            courseId = "c", dayOfWeek = 1, startSection = 1, endSection = 2,
            weekPattern = WeekPatternType.ALL, startWeek = 1, endWeek = 20
        )
        val course = Course(id = "c", semesterId = "s", name = "数学", schedules = listOf(schedule))
        val exception = ScheduleException(
            id = "e1",
            scheduleId = schedule.id.lowercase(),
            originalDate = "2026-09-07",
            type = ExceptionType.CANCEL,
            reason = "单次删除"
        )
        val occurrences = TimelineProjection.projectOccurrences(
            courses = listOf(course), schedules = emptyList(), selectedWeek = 1, currentWeek = 1,
            sectionTimes = emptyList(), totalWeeks = 20, semesterStartDate = semesterStart,
            exceptions = listOf(exception)
        )
        assertTrue(occurrences.none { it.scheduleId == schedule.id })

        val mutation = ScheduleMutationCoordinator.applyMutation(
            course = course, scheduleId = schedule.id.lowercase(), scope = EditingScope.ALL,
            currentWeek = 1, totalWeeks = 20, occurrenceDate = "2026-09-07",
            updatedDayOfWeek = 2, updatedStartSection = 3, updatedEndSection = 4, updatedClassroom = "B1"
        )
        assertEquals(2, mutation.updatedCourse.schedules.single().dayOfWeek)
    }
}
