package org.classflow.data.local

import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.EditingScope
import org.classflow.data.model.ExceptionType
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.WeekPatternType
import java.time.LocalDate
import java.util.UUID

/**
 * Pure Kotlin analogue of macOS ScheduleMutationCoordinator:
 * mutates a course schedule according to the user-selected EditingScope.
 */
object ScheduleMutationCoordinator {

    data class MutationResult(
        val updatedCourse: Course,
        val newExceptions: List<ScheduleException>
    )

    fun applyMutation(
        course: Course,
        scheduleId: String,
        scope: EditingScope,
        currentWeek: Int,
        totalWeeks: Int,
        occurrenceDate: String,
        updatedDayOfWeek: Int,
        updatedStartSection: Int,
        updatedEndSection: Int,
        updatedClassroom: String?
    ): MutationResult {
        val scheduleIndex = course.schedules.indexOfFirst { it.id.equals(scheduleId, ignoreCase = true) }
        if (scheduleIndex < 0) {
            return MutationResult(updatedCourse = course, newExceptions = emptyList())
        }

        val normalizedDay = updatedDayOfWeek.coerceIn(1, 7)
        val normalizedStart = maxOf(1, updatedStartSection)
        val normalizedEnd = maxOf(normalizedStart, updatedEndSection)
        val normalizedClassroom = updatedClassroom?.trim()?.ifEmpty { null }

        val originalSchedule = course.schedules[scheduleIndex]
        val schedules = course.schedules.toMutableList()
        val exceptions = mutableListOf<ScheduleException>()

        when (scope) {
            EditingScope.THIS_ONLY -> {
                val isDayOrTimeChanged = originalSchedule.dayOfWeek != normalizedDay ||
                    originalSchedule.startSection != normalizedStart ||
                    originalSchedule.endSection != normalizedEnd
                val isRoomChanged = originalSchedule.classroom != normalizedClassroom

                val exceptionType = when {
                    isDayOrTimeChanged -> ExceptionType.RESCHEDULE
                    isRoomChanged -> ExceptionType.ROOM_CHANGE
                    else -> ExceptionType.RESCHEDULE
                }

                val targetDate = try {
                    LocalDate.parse(occurrenceDate)
                        .plusDays((normalizedDay - originalSchedule.dayOfWeek).toLong())
                        .toString()
                } catch (_: Exception) {
                    occurrenceDate
                }

                exceptions.add(
                    ScheduleException(
                        id = UUID.randomUUID().toString(),
                        scheduleId = originalSchedule.id,
                        originalDate = occurrenceDate,
                        type = exceptionType,
                        targetDate = targetDate,
                        targetDayOfWeek = normalizedDay,
                        targetStartSection = normalizedStart,
                        targetEndSection = normalizedEnd,
                        targetClassroom = normalizedClassroom,
                        reason = "单次课调课"
                    )
                )
            }

            EditingScope.THIS_AND_FUTURE -> {
                val effectiveWeek = maxOf(1, currentWeek)
                val safeTotalWeeks = maxOf(1, totalWeeks)
                val priorUpper = minOf(effectiveWeek, safeTotalWeeks + 1)
                val priorWeeks = if (priorUpper > 1) {
                    (1 until priorUpper).filter {
                        isWeekActive(originalSchedule, it, safeTotalWeeks)
                    }
                } else {
                    emptyList()
                }

                if (priorWeeks.isEmpty()) {
                    schedules[scheduleIndex] = originalSchedule.copy(
                        dayOfWeek = normalizedDay,
                        startSection = normalizedStart,
                        endSection = normalizedEnd,
                        classroom = normalizedClassroom
                    )
                } else {
                    schedules[scheduleIndex] = originalSchedule.copy(
                        weekPattern = WeekPatternType.CUSTOM,
                        customWeeks = priorWeeks,
                        startWeek = priorWeeks.first(),
                        endWeek = priorWeeks.last()
                    )

                    if (effectiveWeek <= safeTotalWeeks) {
                        val futureWeeks = (effectiveWeek..safeTotalWeeks).filter {
                            isWeekActive(originalSchedule, it, safeTotalWeeks)
                        }
                        if (futureWeeks.isNotEmpty()) {
                            schedules.add(
                                CourseSchedule(
                                    id = UUID.randomUUID().toString(),
                                    courseId = course.id,
                                    dayOfWeek = normalizedDay,
                                    startSection = normalizedStart,
                                    endSection = normalizedEnd,
                                    classroom = normalizedClassroom,
                                    teacher = originalSchedule.teacher,
                                    weekPattern = WeekPatternType.CUSTOM,
                                    customWeeks = futureWeeks,
                                    customStartTime = originalSchedule.customStartTime,
                                    customEndTime = originalSchedule.customEndTime,
                                    startWeek = futureWeeks.first(),
                                    endWeek = futureWeeks.last()
                                )
                            )
                        }
                    }
                }
            }

            EditingScope.ALL -> {
                schedules[scheduleIndex] = originalSchedule.copy(
                    dayOfWeek = normalizedDay,
                    startSection = normalizedStart,
                    endSection = normalizedEnd,
                    classroom = normalizedClassroom
                )
            }
        }

        val updatedCourse = if (scope == EditingScope.THIS_ONLY) {
            course
        } else {
            course.copy(schedules = schedules)
        }
        return MutationResult(updatedCourse = updatedCourse, newExceptions = exceptions)
    }

    /** Returns the schedule limited to active weeks strictly before [week], preserving ODD/EVEN/CUSTOM semantics. */
    fun truncateBefore(schedule: CourseSchedule, week: Int, totalWeeks: Int): CourseSchedule? {
        val safeTotal = maxOf(1, totalWeeks)
        val cutoff = week.coerceAtLeast(1)
        val remaining = WeekPatternRules.expandedWeeks(
            schedule.weekPattern,
            schedule.startWeek,
            schedule.endWeek,
            schedule.customWeeks,
            safeTotal
        ).filter { it in 1 until cutoff }.sorted()
        if (remaining.isEmpty()) return null
        val canonical = WeekPatternRules.canonicalize(remaining)
        return schedule.copy(
            weekPattern = canonical.type,
            startWeek = canonical.startWeek,
            endWeek = canonical.endWeek,
            customWeeks = canonical.customWeeks
        )
    }

    private fun isWeekActive(
        schedule: CourseSchedule,
        week: Int,
        totalWeeks: Int
    ): Boolean = WeekPatternRules.isActive(
        type = schedule.weekPattern,
        startWeek = schedule.startWeek,
        endWeek = schedule.endWeek,
        customWeeks = schedule.customWeeks,
        weekNumber = week,
        totalWeeks = totalWeeks
    )
}
