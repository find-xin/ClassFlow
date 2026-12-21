package org.classflow.data.local

import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.Semester

enum class ClassFlowImportMode {
    MERGE,
    REPLACE
}

data class ClassFlowImportPlan(
    val semesters: List<Semester>,
    val courses: List<Course>,
    val schedules: List<CalendarEvent>,
    val exceptions: List<ScheduleException>,
    val removedSemesterIds: List<String> = emptyList(),
    val removedCourseIds: List<String> = emptyList(),
    val removedScheduleIds: List<String> = emptyList(),
    val removedExceptionIds: List<String> = emptyList(),
    val removedEventIds: List<String> = emptyList()
)

/**
 * Mirrors macOS AppState+WidgetsAndIO.commitClassFlowImport merge/replace semantics so Android
 * imports never silently clear existing courses while presenting a merge option.
 */
object ClassFlowImportPlanner {

    fun plan(
        currentSemesters: List<Semester>,
        currentCourses: List<Course>,
        currentSchedules: List<CalendarEvent>,
        currentExceptions: List<ScheduleException>,
        result: ClassFlowImportResult,
        mode: ClassFlowImportMode
    ): ClassFlowImportPlan = when (mode) {
        ClassFlowImportMode.MERGE -> merge(currentSemesters, currentCourses, currentSchedules, currentExceptions, result)
        ClassFlowImportMode.REPLACE -> replace(currentSemesters, currentCourses, currentSchedules, currentExceptions, result)
    }

    private fun merge(
        currentSemesters: List<Semester>,
        currentCourses: List<Course>,
        currentSchedules: List<CalendarEvent>,
        currentExceptions: List<ScheduleException>,
        result: ClassFlowImportResult
    ): ClassFlowImportPlan {
        val semesters = currentSemesters.toMutableList()
        result.semesters.forEach { incoming ->
            if (semesters.none { it.id.equals(incoming.id, ignoreCase = true) }) semesters.add(incoming)
        }
        val courses = currentCourses.toMutableList()
        result.courses.forEach { incoming ->
            if (courses.none { it.id.equals(incoming.id, ignoreCase = true) }) courses.add(incoming)
        }
        val schedules = currentSchedules.toMutableList()
        result.schedules.forEach { incoming ->
            val index = schedules.indexOfFirst { it.id.equals(incoming.id, ignoreCase = true) }
            if (index >= 0) {
                val existing = schedules[index]
                schedules[index] = incoming.copy(
                    excludedDates = (existing.excludedDates + incoming.excludedDates).distinct().sorted()
                )
            } else {
                schedules.add(incoming)
            }
        }
        val exceptions = currentExceptions.toMutableList()
        result.exceptions.forEach { incoming ->
            if (exceptions.none { it.id.equals(incoming.id, ignoreCase = true) }) exceptions.add(incoming)
        }
        return ClassFlowImportPlan(
            semesters = semesters,
            courses = courses,
            schedules = schedules,
            exceptions = exceptions
        )
    }

    private fun replace(
        currentSemesters: List<Semester>,
        currentCourses: List<Course>,
        currentSchedules: List<CalendarEvent>,
        currentExceptions: List<ScheduleException>,
        result: ClassFlowImportResult
    ): ClassFlowImportPlan {
        val newSemesters = result.semesters
        val newCourses = result.courses
        val newExceptions = result.exceptions
        val replaceEvents = result.formatVersion >= 2
        val newSchedules = if (replaceEvents) result.schedules else currentSchedules

        val newSemesterIds = newSemesters.map { it.id.lowercase() }.toSet()
        val newCourseIds = newCourses.map { it.id.lowercase() }.toSet()
        val newExceptionIds = newExceptions.map { it.id.lowercase() }.toSet()
        val newEventIds = newSchedules.map { it.id.lowercase() }.toSet()

        val removedSemesterIds = currentSemesters
            .filter { it.id.lowercase() !in newSemesterIds }
            .map { it.id }
        val removedCourses = currentCourses.filter { it.id.lowercase() !in newCourseIds }
        val removedCourseIds = removedCourses.map { it.id }
        val removedCourseScheduleIds = removedCourses.flatMap { course -> course.schedules.map { it.id } }
        val removedExceptionIds = currentExceptions
            .filter { it.id.lowercase() !in newExceptionIds }
            .map { it.id }
        val removedEventIds = if (replaceEvents) {
            currentSchedules.filter { it.id.lowercase() !in newEventIds }.map { it.id }
        } else {
            emptyList()
        }

        return ClassFlowImportPlan(
            semesters = newSemesters,
            courses = newCourses,
            schedules = newSchedules,
            exceptions = newExceptions,
            removedSemesterIds = removedSemesterIds,
            removedCourseIds = removedCourseIds,
            removedScheduleIds = removedCourseScheduleIds.distinct(),
            removedExceptionIds = removedExceptionIds,
            removedEventIds = removedEventIds
        )
    }
}
