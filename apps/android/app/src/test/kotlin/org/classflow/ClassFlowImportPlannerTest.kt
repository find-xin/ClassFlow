package org.classflow

import org.classflow.data.local.ClassFlowImportMode
import org.classflow.data.local.ClassFlowImportPlanner
import org.classflow.data.local.ClassFlowImportResult
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.Semester
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ClassFlowImportPlannerTest {

    private fun semester(id: String, name: String) = Semester(
        id = id,
        name = name,
        startDate = "2026-09-01",
        endDate = "2026-12-31",
        totalWeeks = 16,
        isCurrent = false,
        sections = emptyList()
    )

    private fun course(id: String, semesterId: String, name: String, scheduleId: String = "s_$id") = Course(
        id = id,
        semesterId = semesterId,
        name = name,
        schedules = listOf(
            CourseSchedule(id = scheduleId, dayOfWeek = 1, startSection = 1, endSection = 2)
        )
    )

    private fun event(id: String, excluded: List<String> = emptyList()) = CalendarEvent(
        id = id,
        title = "Event $id",
        startDate = "2026-10-12",
        excludedDates = excluded
    )

    @Test
    fun mergeKeepsExistingAndUnionsExclusionsByUUID() {
        val current = ClassFlowImportResult(
            semesters = listOf(semester("sem_old", "当前学期")),
            courses = listOf(course("c_old", "sem_old", "现有课程")),
            schedules = listOf(event("e1", listOf("2026-10-12"))),
            exceptions = listOf(ScheduleException(id = "x1", scheduleId = "s1", originalDate = "2026-10-12", type = org.classflow.data.model.ExceptionType.CANCEL))
        )
        val imported = ClassFlowImportResult(
            semesters = listOf(semester("sem_new", "新学期"), semester("sem_old", "重复学期")),
            courses = listOf(course("c_new", "sem_new", "导入课程"), course("c_old", "sem_old", "重复课程")),
            schedules = listOf(event("e1", listOf("2026-10-19")), event("e2")),
            exceptions = listOf(
                ScheduleException(id = "x1", scheduleId = "s1", originalDate = "2026-10-12", type = org.classflow.data.model.ExceptionType.CANCEL),
                ScheduleException(id = "x2", scheduleId = "s2", originalDate = "2026-10-19", type = org.classflow.data.model.ExceptionType.CANCEL)
            )
        )

        val plan = ClassFlowImportPlanner.plan(
            currentSemesters = current.semesters,
            currentCourses = current.courses,
            currentSchedules = current.schedules,
            currentExceptions = current.exceptions,
            result = imported,
            mode = ClassFlowImportMode.MERGE
        )

        assertEquals(listOf("sem_old", "sem_new"), plan.semesters.map { it.id })
        assertEquals(listOf("c_old", "c_new"), plan.courses.map { it.id })
        assertEquals(listOf("现有课程"), listOf(plan.courses[0].name))
        assertEquals(listOf("e1", "e2"), plan.schedules.map { it.id })
        assertEquals(listOf("2026-10-12", "2026-10-19"), plan.schedules[0].excludedDates)
        assertEquals(listOf("x1", "x2"), plan.exceptions.map { it.id })
        assertTrue(plan.removedCourseIds.isEmpty())
        assertTrue(plan.removedEventIds.isEmpty())
    }

    @Test
    fun replaceSwapsDataAndReportsRemovedIdsForTombstones() {
        val current = ClassFlowImportResult(
            semesters = listOf(semester("sem_old", "旧学期")),
            courses = listOf(course("c_old", "sem_old", "旧课程", scheduleId = "s_old")),
            schedules = listOf(event("event_old")),
            exceptions = listOf(
                ScheduleException(id = "ex_old", scheduleId = "s_old", originalDate = "2026-10-12", type = org.classflow.data.model.ExceptionType.CANCEL)
            )
        )
        val imported = ClassFlowImportResult(
            semesters = listOf(semester("sem_new", "新学期")),
            courses = listOf(course("c_new", "sem_new", "新课程", scheduleId = "s_new")),
            schedules = listOf(event("event_new")),
            exceptions = emptyList(),
            formatVersion = 2
        )

        val plan = ClassFlowImportPlanner.plan(
            currentSemesters = current.semesters,
            currentCourses = current.courses,
            currentSchedules = current.schedules,
            currentExceptions = current.exceptions,
            result = imported,
            mode = ClassFlowImportMode.REPLACE
        )

        assertEquals(listOf("sem_new"), plan.semesters.map { it.id })
        assertEquals(listOf("c_new"), plan.courses.map { it.id })
        assertEquals(listOf("event_new"), plan.schedules.map { it.id })
        assertTrue(plan.exceptions.isEmpty())
        assertEquals(listOf("sem_old"), plan.removedSemesterIds)
        assertEquals(listOf("c_old"), plan.removedCourseIds)
        assertEquals(listOf("s_old"), plan.removedScheduleIds)
        assertEquals(listOf("ex_old"), plan.removedExceptionIds)
        assertEquals(listOf("event_old"), plan.removedEventIds)
    }

    @Test
    fun replaceV1KeepsCalendarEventsBecauseV1HasNoEventsSection() {
        val current = ClassFlowImportResult(
            semesters = listOf(semester("sem_old", "旧学期")),
            courses = listOf(course("c_old", "sem_old", "旧课程")),
            schedules = listOf(event("event_old")),
            exceptions = emptyList()
        )
        val imported = ClassFlowImportResult(
            semesters = listOf(semester("sem_new", "新学期")),
            courses = listOf(course("c_new", "sem_new", "新课程")),
            schedules = emptyList(),
            exceptions = emptyList(),
            formatVersion = 1
        )

        val plan = ClassFlowImportPlanner.plan(
            currentSemesters = current.semesters,
            currentCourses = current.courses,
            currentSchedules = current.schedules,
            currentExceptions = current.exceptions,
            result = imported,
            mode = ClassFlowImportMode.REPLACE
        )

        assertEquals(listOf("event_old"), plan.schedules.map { it.id })
        assertTrue(plan.removedEventIds.isEmpty())
        assertEquals(listOf("c_old"), plan.removedCourseIds)
        assertEquals(listOf("sem_old"), plan.removedSemesterIds)
    }

    @Test
    fun importPackageReportsFormatVersion() {
        val result = ClassFlowImportResult(formatVersion = 2)
        assertEquals(2, result.formatVersion)
    }
}
