package org.classflow.data.local

import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.FocusRecord
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.Semester
import org.classflow.data.model.StudyTask
import org.classflow.data.model.TimetableProfile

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
    val removedEventIds: List<String> = emptyList(),
    val studyTasks: List<StudyTask>? = null,
    val focusRecords: List<FocusRecord>? = null,
    val dailyMinutes: Map<String, Int>? = null,
    val timetableProfiles: List<TimetableProfile>? = null,
    val removedStudyTaskIds: List<String> = emptyList(),
    val removedFocusRecordIds: List<String> = emptyList(),
    val removedProfileIds: List<String> = emptyList()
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
        mode: ClassFlowImportMode,
        currentStudyTasks: List<StudyTask> = emptyList(),
        currentFocusRecords: List<FocusRecord> = emptyList(),
        currentTimetableProfiles: List<TimetableProfile> = emptyList(),
        currentDailyMinutes: Map<String, Int> = emptyMap()
    ): ClassFlowImportPlan = when (mode) {
        ClassFlowImportMode.MERGE -> merge(
            currentSemesters, currentCourses, currentSchedules, currentExceptions, result,
            currentStudyTasks, currentFocusRecords, currentTimetableProfiles, currentDailyMinutes
        )
        ClassFlowImportMode.REPLACE -> replace(
            currentSemesters, currentCourses, currentSchedules, currentExceptions, result,
            currentStudyTasks, currentFocusRecords, currentTimetableProfiles
        )
    }

    private fun merge(
        currentSemesters: List<Semester>,
        currentCourses: List<Course>,
        currentSchedules: List<CalendarEvent>,
        currentExceptions: List<ScheduleException>,
        result: ClassFlowImportResult,
        currentStudyTasks: List<StudyTask>,
        currentFocusRecords: List<FocusRecord>,
        currentTimetableProfiles: List<TimetableProfile>,
        currentDailyMinutes: Map<String, Int> = emptyMap()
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
                schedules[index] = existing.copy(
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
        val mergedTasks = if (result.hasExtendedData) {
            val out = currentStudyTasks.toMutableList()
            result.studyTasks.forEach { incoming ->
                if (out.none { it.id.equals(incoming.id, ignoreCase = true) }) out.add(incoming)
            }
            out
        } else null
        val mergedFocus = if (result.hasExtendedData) {
            val out = currentFocusRecords.toMutableList()
            result.focusRecords.forEach { incoming ->
                if (out.none { it.id.equals(incoming.id, ignoreCase = true) }) out.add(incoming)
            }
            out
        } else null
        val mergedProfiles = if (result.hasExtendedData) {
            val out = currentTimetableProfiles.toMutableList()
            result.timetableProfiles.forEach { incoming ->
                if (out.none { it.id.equals(incoming.id, ignoreCase = true) }) out.add(incoming)
            }
            out
        } else null
        val mergedDaily = if (result.hasExtendedData) {
            // Keep legacy/stored dates that no longer have focus records, merge incoming values,
            // then let the merged focus records refine dates they actually cover.
            val map = LinkedHashMap<String, Int>()
            map.putAll(currentDailyMinutes)
            result.dailyMinutes.forEach { (k, v) -> map[k] = maxOf(map[k] ?: 0, v) }
            mergedFocus?.let { records ->
                CourseDataManager.deriveDailyMinutes(records).forEach { (k, v) -> map[k] = v }
            }
            map
        } else null
        return ClassFlowImportPlan(
            semesters = semesters,
            courses = courses,
            schedules = schedules,
            exceptions = exceptions,
            studyTasks = mergedTasks,
            focusRecords = mergedFocus,
            dailyMinutes = mergedDaily,
            timetableProfiles = mergedProfiles
        )
    }

    private fun replace(
        currentSemesters: List<Semester>,
        currentCourses: List<Course>,
        currentSchedules: List<CalendarEvent>,
        currentExceptions: List<ScheduleException>,
        result: ClassFlowImportResult,
        currentStudyTasks: List<StudyTask>,
        currentFocusRecords: List<FocusRecord>,
        currentTimetableProfiles: List<TimetableProfile>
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
        val newCourseScheduleIds = newCourses.flatMap { course -> course.schedules.map { it.id.lowercase() } }.toSet()
        val removedCourseScheduleIds = currentCourses
            .flatMap { course -> course.schedules }
            .filter { it.id.lowercase() !in newCourseScheduleIds }
            .map { it.id }
        val removedExceptionIds = currentExceptions
            .filter { it.id.lowercase() !in newExceptionIds }
            .map { it.id }
        val removedEventIds = if (replaceEvents) {
            currentSchedules.filter { it.id.lowercase() !in newEventIds }.map { it.id }
        } else {
            emptyList()
        }

        val newTaskIds = result.studyTasks.map { it.id.lowercase() }.toSet()
        val newFocusIds = result.focusRecords.map { it.id.lowercase() }.toSet()
        val newProfileIds = result.timetableProfiles.map { it.id.lowercase() }.toSet()
        return ClassFlowImportPlan(
            semesters = newSemesters,
            courses = newCourses,
            schedules = newSchedules,
            exceptions = newExceptions,
            removedSemesterIds = removedSemesterIds,
            removedCourseIds = removedCourseIds,
            removedScheduleIds = removedCourseScheduleIds.distinct(),
            removedExceptionIds = removedExceptionIds,
            removedEventIds = removedEventIds,
            studyTasks = if (result.hasExtendedData) result.studyTasks else null,
            focusRecords = if (result.hasExtendedData) result.focusRecords else null,
            dailyMinutes = if (result.hasExtendedData) {
                val derived = CourseDataManager.deriveDailyMinutes(result.focusRecords)
                if (derived.isNotEmpty()) derived else result.dailyMinutes
            } else null,
            timetableProfiles = if (result.hasExtendedData) result.timetableProfiles else null,
            removedStudyTaskIds = if (result.hasExtendedData) currentStudyTasks.filter { it.id.lowercase() !in newTaskIds }.map { it.id } else emptyList(),
            removedFocusRecordIds = if (result.hasExtendedData) currentFocusRecords.filter { it.id.lowercase() !in newFocusIds }.map { it.id } else emptyList(),
            removedProfileIds = if (result.hasExtendedData) currentTimetableProfiles.filter { it.id.lowercase() !in newProfileIds }.map { it.id } else emptyList()
        )
    }
}
