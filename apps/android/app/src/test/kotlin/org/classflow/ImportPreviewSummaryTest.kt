package org.classflow

import org.classflow.data.local.ClassFlowImportResult
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.ExceptionType
import org.classflow.data.model.Course
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.Semester
import org.classflow.ui.import.ImportArchiveKind
import org.classflow.ui.import.buildImportPreviewSummary
import org.junit.Assert.assertEquals
import org.junit.Test

class ImportPreviewSummaryTest {
    @Test fun summaryCountsSemestersCoursesEventsExceptionsAndConflicts() {
        val result = ClassFlowImportResult(
            semesters = listOf(
                Semester(id = "s1", name = "2026-2027 秋季学期", startDate = "2026-09-01", endDate = "2027-01-20", totalWeeks = 16, isCurrent = true),
                Semester(id = "s2", name = "2026-2027 春季学期", startDate = "2027-02-20", endDate = "2027-07-01", totalWeeks = 16)
            ),
            courses = listOf(
                Course(id = "c1", semesterId = "s1", name = "高等数学"),
                Course(id = "c2", semesterId = "s1", name = "大学物理"),
                Course(id = "c3", semesterId = "s1", name = "高等数学 ")
            ),
            schedules = listOf(
                CalendarEvent(id = "e1", title = "复习", startTime = "2026-09-01T08:00", endTime = "2026-09-01T09:00", excludedDates = listOf("2026-09-08")),
                CalendarEvent(id = "e2", title = "社团", startTime = "2026-09-02T18:00", endTime = "2026-09-02T19:00")
            ),
            exceptions = listOf(ScheduleException(scheduleId = "sc1", originalDate = "2026-09-01", type = ExceptionType.CANCEL))
        )

        val summary = buildImportPreviewSummary(
            kind = ImportArchiveKind.CLASSFLOW,
            result = result,
            existingCourseNames = listOf("高等数学", "线性代数")
        )
        assertEquals("ClassFlow 格式备份包", summary.kindLabel)
        assertEquals(listOf("2026-2027 秋季学期", "2026-2027 春季学期"), summary.semesterNames)
        assertEquals(3, summary.courseCount)
        assertEquals(2, summary.scheduleCount)
        assertEquals(1, summary.exceptionCount)
        assertEquals(listOf("高等数学"), summary.conflictingCourseNames)
        assertEquals(1, summary.schedulesWithExclusions)
    }
}
