package org.classflow

import org.classflow.data.local.ScheduleMutationCoordinator
import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.EditingScope
import org.classflow.data.model.ExceptionType
import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.SectionTime
import org.classflow.data.model.WeekPatternType
import org.junit.Assert.*
import org.junit.Test

class ScheduleMutationCoordinatorTest {

    private fun courseWith(schedule: CourseSchedule): Course = Course(
        id = "course_1",
        semesterId = "sem_1",
        name = "高等数学",
        teacher = "张老师",
        color = "#4F46E5",
        schedules = listOf(schedule)
    )

    private fun baseSchedule(
        id: String = "sched_1",
        dayOfWeek: Int = 1,
        startSection: Int = 1,
        endSection: Int = 2,
        classroom: String? = "A101",
        weekPattern: WeekPatternType = WeekPatternType.ALL,
        customWeeks: List<Int> = emptyList(),
        startWeek: Int = 1,
        endWeek: Int = 20
    ): CourseSchedule = CourseSchedule(
        id = id,
        courseId = "course_1",
        dayOfWeek = dayOfWeek,
        startSection = startSection,
        endSection = endSection,
        classroom = classroom,
        teacher = "张老师",
        weekPattern = weekPattern,
        customWeeks = customWeeks,
        customStartTime = "08:00",
        customEndTime = "09:35",
        startWeek = startWeek,
        endWeek = endWeek
    )

    @Test
    fun testThisOnlyProducesRescheduleAndShiftsTargetDate() {
        val schedule = baseSchedule(dayOfWeek = 1)
        val course = courseWith(schedule)

        // Forward shift: Monday -> Sunday (+6 days)
        val forward = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = schedule.id,
            scope = EditingScope.THIS_ONLY,
            currentWeek = 1,
            totalWeeks = 20,
            occurrenceDate = "2026-09-07",
            updatedDayOfWeek = 7,
            updatedStartSection = 3,
            updatedEndSection = 4,
            updatedClassroom = "B202"
        )

        assertEquals(course, forward.updatedCourse)
        val scheduleAfterForward = forward.updatedCourse.schedules.single()
        assertEquals(schedule, scheduleAfterForward)
        assertEquals(1, forward.newExceptions.size)

        val forwardEx = forward.newExceptions.single()
        assertEquals(ExceptionType.RESCHEDULE, forwardEx.type)
        assertEquals(schedule.id, forwardEx.scheduleId)
        assertEquals("2026-09-07", forwardEx.originalDate)
        assertEquals("2026-09-13", forwardEx.targetDate)
        assertEquals(7, forwardEx.targetDayOfWeek)
        assertEquals(3, forwardEx.targetStartSection)
        assertEquals(4, forwardEx.targetEndSection)
        assertEquals("B202", forwardEx.targetClassroom)
        assertEquals("单次课调课", forwardEx.reason)

        // Negative shift crossing into the previous week: Sunday occurrence -> Monday (-6 days)
        val sundaySchedule = baseSchedule(dayOfWeek = 7)
        val sundayCourse = courseWith(sundaySchedule)
        val backward = ScheduleMutationCoordinator.applyMutation(
            course = sundayCourse,
            scheduleId = sundaySchedule.id,
            scope = EditingScope.THIS_ONLY,
            currentWeek = 2,
            totalWeeks = 20,
            occurrenceDate = "2026-09-14",
            updatedDayOfWeek = 1,
            updatedStartSection = 1,
            updatedEndSection = 2,
            updatedClassroom = "A101"
        )

        assertEquals(sundayCourse, backward.updatedCourse)
        val backwardEx = backward.newExceptions.single()
        assertEquals(ExceptionType.RESCHEDULE, backwardEx.type)
        assertEquals("2026-09-08", backwardEx.targetDate)
        assertEquals(1, backwardEx.targetDayOfWeek)
    }

    @Test
    fun testThisOnlyRoomChangeProducesRoomChangeException() {
        val schedule = baseSchedule(dayOfWeek = 2, startSection = 3, endSection = 4, classroom = "A101")
        val course = courseWith(schedule)

        val result = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = schedule.id,
            scope = EditingScope.THIS_ONLY,
            currentWeek = 1,
            totalWeeks = 20,
            occurrenceDate = "2026-09-08",
            updatedDayOfWeek = 2,
            updatedStartSection = 3,
            updatedEndSection = 4,
            updatedClassroom = "C303"
        )

        assertEquals(course, result.updatedCourse)
        val ex = result.newExceptions.single()
        assertEquals(ExceptionType.ROOM_CHANGE, ex.type)
        assertEquals("2026-09-08", ex.originalDate)
        assertEquals("2026-09-08", ex.targetDate)
        assertEquals(2, ex.targetDayOfWeek)
        assertEquals(3, ex.targetStartSection)
        assertEquals(4, ex.targetEndSection)
        assertEquals("C303", ex.targetClassroom)
        assertEquals("单次课调课", ex.reason)
    }

    @Test
    fun testThisAndFutureSplitsScheduleAndPreservesCustomTimesAndTeacher() {
        val schedule = baseSchedule(
            dayOfWeek = 1,
            startSection = 1,
            endSection = 2,
            classroom = "A101",
            weekPattern = WeekPatternType.ALL,
            startWeek = 1,
            endWeek = 20
        )
        val course = courseWith(schedule)

        val result = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = schedule.id,
            scope = EditingScope.THIS_AND_FUTURE,
            currentWeek = 7,
            totalWeeks = 20,
            occurrenceDate = "2026-10-19",
            updatedDayOfWeek = 3,
            updatedStartSection = 5,
            updatedEndSection = 6,
            updatedClassroom = "D404"
        )

        assertTrue(result.newExceptions.isEmpty())
        assertEquals(2, result.updatedCourse.schedules.size)

        val truncated = result.updatedCourse.schedules.first { it.id == schedule.id }
        assertEquals(WeekPatternType.CUSTOM, truncated.weekPattern)
        assertEquals((1..6).toList(), truncated.customWeeks)
        assertEquals(1, truncated.startWeek)
        assertEquals(6, truncated.endWeek)
        assertEquals(1, truncated.dayOfWeek)
        assertEquals(1, truncated.startSection)
        assertEquals(2, truncated.endSection)
        assertEquals("A101", truncated.classroom)
        assertEquals("08:00", truncated.customStartTime)
        assertEquals("09:35", truncated.customEndTime)
        assertEquals("张老师", truncated.teacher)

        val successor = result.updatedCourse.schedules.first { it.id != schedule.id }
        assertTrue(successor.id.isNotBlank())
        assertEquals(course.id, successor.courseId)
        assertEquals(3, successor.dayOfWeek)
        assertEquals(5, successor.startSection)
        assertEquals(6, successor.endSection)
        assertEquals("D404", successor.classroom)
        assertEquals("张老师", successor.teacher)
        assertEquals(WeekPatternType.CUSTOM, successor.weekPattern)
        assertEquals((7..20).toList(), successor.customWeeks)
        assertEquals(7, successor.startWeek)
        assertEquals(20, successor.endWeek)
        assertEquals("08:00", successor.customStartTime)
        assertEquals("09:35", successor.customEndTime)
    }

    @Test
    fun testThisAndFutureAtWeekOneUpdatesScheduleInPlace() {
        val schedule = baseSchedule(dayOfWeek = 1, startWeek = 1, endWeek = 20)
        val course = courseWith(schedule)

        val result = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = schedule.id,
            scope = EditingScope.THIS_AND_FUTURE,
            currentWeek = 1,
            totalWeeks = 20,
            occurrenceDate = "2026-09-07",
            updatedDayOfWeek = 4,
            updatedStartSection = 3,
            updatedEndSection = 4,
            updatedClassroom = "E505"
        )

        assertEquals(1, result.updatedCourse.schedules.size)
        val updated = result.updatedCourse.schedules.single()
        assertEquals(schedule.id, updated.id)
        assertEquals(4, updated.dayOfWeek)
        assertEquals(3, updated.startSection)
        assertEquals(4, updated.endSection)
        assertEquals("E505", updated.classroom)
        assertEquals(WeekPatternType.ALL, updated.weekPattern)
    }

    @Test
    fun testAllScopeUpdatesScheduleInPlaceAndKeepsWeekPattern() {
        val schedule = baseSchedule(
            dayOfWeek = 2,
            startSection = 1,
            endSection = 2,
            classroom = "A101",
            weekPattern = WeekPatternType.CUSTOM,
            customWeeks = listOf(1, 3, 5),
            startWeek = 1,
            endWeek = 5
        )
        val course = courseWith(schedule)

        val result = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = schedule.id,
            scope = EditingScope.ALL,
            currentWeek = 3,
            totalWeeks = 20,
            occurrenceDate = "2026-09-14",
            updatedDayOfWeek = 5,
            updatedStartSection = 7,
            updatedEndSection = 8,
            updatedClassroom = "F606"
        )

        assertTrue(result.newExceptions.isEmpty())
        assertEquals(1, result.updatedCourse.schedules.size)
        val updated = result.updatedCourse.schedules.single()
        assertEquals(schedule.id, updated.id)
        assertEquals(5, updated.dayOfWeek)
        assertEquals(7, updated.startSection)
        assertEquals(8, updated.endSection)
        assertEquals("F606", updated.classroom)
        assertEquals(WeekPatternType.CUSTOM, updated.weekPattern)
        assertEquals(listOf(1, 3, 5), updated.customWeeks)
        assertEquals(1, updated.startWeek)
        assertEquals(5, updated.endWeek)
        assertEquals("张老师", updated.teacher)
    }

    @Test
    fun testUnknownScheduleIdReturnsOriginalCourseAndNoExceptions() {
        val course = courseWith(baseSchedule())

        val result = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = "missing_schedule",
            scope = EditingScope.ALL,
            currentWeek = 1,
            totalWeeks = 20,
            occurrenceDate = "2026-09-07",
            updatedDayOfWeek = 2,
            updatedStartSection = 3,
            updatedEndSection = 4,
            updatedClassroom = "B202"
        )

        assertEquals(course, result.updatedCourse)
        assertTrue(result.newExceptions.isEmpty())
    }

    @Test
    fun testMutationNormalizesSectionsWeekdayAndClassroom() {
        val schedule = baseSchedule(dayOfWeek = 1)
        val course = courseWith(schedule)

        val result = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = schedule.id,
            scope = EditingScope.ALL,
            currentWeek = 1,
            totalWeeks = 20,
            occurrenceDate = "2026-09-07",
            updatedDayOfWeek = 9,
            updatedStartSection = 0,
            updatedEndSection = 0,
            updatedClassroom = "   "
        )

        val updated = result.updatedCourse.schedules.single()
        assertEquals(7, updated.dayOfWeek)
        assertEquals(1, updated.startSection)
        assertEquals(1, updated.endSection)
        assertNull(updated.classroom)
    }

    @Test
    fun testRescheduleExceptionProjectsCancelledOriginAndRescheduledArrival() {
        val schedule = baseSchedule(dayOfWeek = 1, startSection = 1, endSection = 2, classroom = "A101")
        val course = courseWith(schedule)

        val mutation = ScheduleMutationCoordinator.applyMutation(
            course = course,
            scheduleId = schedule.id,
            scope = EditingScope.THIS_ONLY,
            currentWeek = 1,
            totalWeeks = 20,
            occurrenceDate = "2026-09-07",
            updatedDayOfWeek = 2,
            updatedStartSection = 3,
            updatedEndSection = 4,
            updatedClassroom = "B202"
        )

        val sections = listOf(
            SectionTime(1, "08:00", "08:45"),
            SectionTime(2, "08:50", "09:35"),
            SectionTime(3, "10:00", "10:45"),
            SectionTime(4, "10:50", "11:35")
        )

        val occurrences = TimelineProjection.projectOccurrences(
            courses = listOf(mutation.updatedCourse),
            schedules = emptyList(),
            selectedWeek = 1,
            currentWeek = 1,
            sectionTimes = sections,
            totalWeeks = 20,
            semesterStartDate = "2026-09-07",
            exceptions = mutation.newExceptions
        )

        val origin = occurrences.firstOrNull { it.date == "2026-09-07" && it.scheduleId == schedule.id }
        assertNotNull("Original occurrence should still be projected as cancelled", origin)
        assertEquals(OccurrenceStatus.CANCELLED, origin!!.status)

        val arrival = occurrences.firstOrNull { it.date == "2026-09-08" && it.status == OccurrenceStatus.RESCHEDULED }
        assertNotNull("Rescheduled arrival should be projected on the target date", arrival)
        assertEquals(2, arrival!!.dayOfWeek)
        assertEquals(3, arrival.startSection)
        assertEquals(4, arrival.endSection)
        assertEquals("B202", arrival.location)
    }
}
