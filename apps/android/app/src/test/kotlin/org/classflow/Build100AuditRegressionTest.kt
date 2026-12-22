package org.classflow

import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.ClassFlowImportMode
import org.classflow.data.local.ClassFlowImportPlanner
import org.classflow.data.local.ClassFlowImportResult
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.AppSettings
import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.SectionTime
import org.classflow.data.model.StudyTask
import org.classflow.data.model.WeekPatternType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream

class Build100AuditRegressionTest {

    @Test
    fun taskTimestampsSerializeAtWholeSecondsForSwiftISO8601() {
        val millis = 1766380000123L
        val task = StudyTask(
            id = "task_ts",
            title = "时间戳",
            createdAt = millis,
            updatedAt = millis + 456L,
            completedAt = millis + 789L
        )
        val json = CourseDataManager.serializeStudyTasks(listOf(task))
        assertFalse("Swift ISO8601DateFormatter rejects fractional seconds", json.contains("."))
        assertTrue(json.contains("Z\""))
        val restored = CourseDataManager.deserializeStudyTasks(json).single()
        val truncatedCreated = (millis / 1000L) * 1000L
        assertEquals(truncatedCreated, restored.createdAt)
    }

    @Test
    fun timelineProjectsGhostCourseOutsideWeekRangeWhenEnabled() {
        val course = Course(
            id = "c_late",
            semesterId = "sem_1",
            name = "后半学期课程",
            schedules = listOf(
                CourseSchedule(
                    id = "s_late",
                    dayOfWeek = 1,
                    startSection = 1,
                    endSection = 2,
                    weekPattern = WeekPatternType.ALL,
                    startWeek = 9,
                    endWeek = 16
                )
            )
        )
        val sections = listOf(SectionTime(1, "08:00", "08:45"), SectionTime(2, "08:50", "09:35"))

        val ghosts = TimelineProjection.projectOccurrences(
            courses = listOf(course),
            schedules = emptyList(),
            selectedWeek = 5,
            currentWeek = 5,
            sectionTimes = sections,
            totalWeeks = 16,
            showNonCurrentWeekCourses = true
        )
        assertEquals(1, ghosts.size)
        assertFalse(ghosts.single().isCurrentWeek)

        val hidden = TimelineProjection.projectOccurrences(
            courses = listOf(course),
            schedules = emptyList(),
            selectedWeek = 5,
            currentWeek = 5,
            sectionTimes = sections,
            totalWeeks = 16,
            showNonCurrentWeekCourses = false
        )
        assertTrue(hidden.isEmpty())
    }

    @Test
    fun replaceReportsRemovedScheduleInsideKeptCourse() {
        val currentCourse = Course(
            id = "c_keep",
            semesterId = "sem_1",
            name = "保留课程",
            schedules = listOf(CourseSchedule(id = "s_old", dayOfWeek = 1, startSection = 1, endSection = 2))
        )
        val importedCourse = currentCourse.copy(
            schedules = listOf(CourseSchedule(id = "s_new", dayOfWeek = 2, startSection = 3, endSection = 4))
        )
        val plan = ClassFlowImportPlanner.plan(
            currentSemesters = emptyList(),
            currentCourses = listOf(currentCourse),
            currentSchedules = emptyList(),
            currentExceptions = emptyList(),
            result = ClassFlowImportResult(
                courses = listOf(importedCourse),
                formatVersion = 2
            ),
            mode = ClassFlowImportMode.REPLACE
        )
        assertTrue(plan.removedCourseIds.isEmpty())
        assertEquals(listOf("s_old"), plan.removedScheduleIds)
    }

    @Test
    fun mergeKeepsLegacyDailyMinutesWithoutFocusRecords() {
        val plan = ClassFlowImportPlanner.plan(
            currentSemesters = emptyList(),
            currentCourses = emptyList(),
            currentSchedules = emptyList(),
            currentExceptions = emptyList(),
            result = ClassFlowImportResult(
                dailyMinutes = mapOf("2026-10-01" to 30),
                hasExtendedData = true
            ),
            mode = ClassFlowImportMode.MERGE,
            currentDailyMinutes = mapOf("2026-09-01" to 45, "2026-10-01" to 10)
        )
        assertEquals(45, plan.dailyMinutes?.get("2026-09-01"))
        assertEquals(30, plan.dailyMinutes?.get("2026-10-01"))
    }

    @Test
    fun macFlatSettingsImportMergesIntoBase() {
        val base = AppSettings(cardOpacity = 0.7f)
        val parsed = SettingsManager.parseImportedSettings(
            mapOf("themeMode" to "dark", "showWeekends" to "false"),
            base = base
        )
        assertEquals("dark", parsed?.themeMode)
        assertEquals(false, parsed?.showWeekends)
        assertEquals(0.7f, parsed?.cardOpacity ?: 0f, 0.0001f)
        assertEquals(null, SettingsManager.parseImportedSettings(emptyMap()))
    }

    @Test
    fun icsOrdinaryEventWithCourseCharacterInTitleStaysCalendarEvent() {
        val ics = """
            BEGIN:VCALENDAR
            VERSION:2.0
            BEGIN:VEVENT
            UID:party-ics-1
            SUMMARY:党课
            DTSTART:20261012T140000Z
            DTEND:20261012T150000Z
            END:VEVENT
            END:VCALENDAR
        """.trimIndent()
        val result = ClassFlowBackupManager.importICS(
            ByteArrayInputStream(ics.toByteArray(Charsets.UTF_8)),
            targetZone = java.time.ZoneId.of("Asia/Shanghai"),
            semesterStartDate = "2026-09-01",
            totalWeeks = 20
        )
        assertTrue(result.courses.isEmpty())
        assertEquals(1, result.schedules.size)
        assertEquals("党课", result.schedules.single().title)
    }
}
