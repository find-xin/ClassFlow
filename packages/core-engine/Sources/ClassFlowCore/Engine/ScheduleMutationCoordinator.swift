import Foundation

/// Coordinates course schedule modifications across different temporal blast-radii (EditingScope).
public struct ScheduleMutationCoordinator: Sendable {
    public init() {}

    public struct MutationResult: Sendable, Equatable {
        public var updatedCourse: Course
        public var newExceptions: [ScheduleException]

        public init(updatedCourse: Course, newExceptions: [ScheduleException]) {
            self.updatedCourse = updatedCourse
            self.newExceptions = newExceptions
        }
    }

    /// Mutates a course schedule according to the user-selected EditingScope.
    public func applyScheduleMutation(
        course: Course,
        scheduleId: UUID,
        scope: EditingScope,
        currentWeek: Int,
        totalWeeks: Int,
        occurrenceDate: String,
        updatedDayOfWeek: Int,
        updatedStartSection: Int,
        updatedEndSection: Int,
        updatedClassroom: String?
    ) -> MutationResult {
        var mutableCourse = course
        var exceptions: [ScheduleException] = []

        guard let scheduleIndex = mutableCourse.schedules.firstIndex(where: { $0.id == scheduleId }) else {
            return MutationResult(updatedCourse: course, newExceptions: [])
        }

        let originalSchedule = mutableCourse.schedules[scheduleIndex]

        switch scope {
        case .thisOnly:
            // Does not touch CourseSchedule; emits a ScheduleException
            let isDayOrTimeChanged = (originalSchedule.dayOfWeek != updatedDayOfWeek) ||
                                     (originalSchedule.startSection != updatedStartSection) ||
                                     (originalSchedule.endSection != updatedEndSection)
            let isRoomChanged = (originalSchedule.classroom != updatedClassroom)

            let exceptionType: ScheduleException.ExceptionType
            if isDayOrTimeChanged {
                exceptionType = .reschedule
            } else if isRoomChanged {
                exceptionType = .room_change
            } else {
                exceptionType = .reschedule
            }

            let ex = ScheduleException(
                id: UUID(),
                scheduleId: originalSchedule.id,
                originalDate: occurrenceDate,
                exceptionType: exceptionType,
                targetDate: {
                    if let dayNum = FastISODate.parseDayNumber(occurrenceDate) {
                        return FastISODate.formatDayNumber(dayNum + updatedDayOfWeek - originalSchedule.dayOfWeek)
                    }
                    return occurrenceDate
                }(),
                targetDayOfWeek: updatedDayOfWeek,
                targetStartSection: updatedStartSection,
                targetEndSection: updatedEndSection,
                targetClassroom: updatedClassroom,
                reason: "单次课调课"
            )
            exceptions.append(ex)

        case .thisAndFuture:
            let effectiveWeek = max(1, currentWeek)
            let safeTotalWeeks = max(1, totalWeeks)
            // Truncate original schedule to weeks prior to effectiveWeek
            let priorUpper = min(effectiveWeek, safeTotalWeeks + 1)
            let priorWeeks = priorUpper > 1
                ? (1..<priorUpper).filter { originalSchedule.weekPattern.isActive(inWeek: $0, totalWeeks: safeTotalWeeks) }
                : []

            if priorWeeks.isEmpty {
                // If effectiveWeek is week 1 (or no prior weeks active), update the whole schedule directly
                mutableCourse.schedules[scheduleIndex].dayOfWeek = updatedDayOfWeek
                mutableCourse.schedules[scheduleIndex].startSection = updatedStartSection
                mutableCourse.schedules[scheduleIndex].endSection = updatedEndSection
                mutableCourse.schedules[scheduleIndex].classroom = updatedClassroom
            } else {
                // Truncate prior rule
                mutableCourse.schedules[scheduleIndex].weekPattern = .custom(Array(priorWeeks))

                // Create new successor rule from effectiveWeek through safeTotalWeeks when still in range
                if effectiveWeek <= safeTotalWeeks {
                    let futureWeeks = (effectiveWeek...safeTotalWeeks).filter {
                        originalSchedule.weekPattern.isActive(inWeek: $0, totalWeeks: safeTotalWeeks)
                    }
                    if !futureWeeks.isEmpty {
                        let newSchedule = CourseSchedule(
                            id: UUID(),
                            courseId: course.id,
                            dayOfWeek: updatedDayOfWeek,
                            startSection: updatedStartSection,
                            endSection: updatedEndSection,
                            classroom: updatedClassroom,
                            teacher: originalSchedule.teacher,
                            weekPattern: .custom(Array(futureWeeks)),
                            customStartTime: originalSchedule.customStartTime,
                            customEndTime: originalSchedule.customEndTime
                        )
                        mutableCourse.schedules.append(newSchedule)
                    }
                }
            }

        case .all:
            // Update the underlying schedule directly
            mutableCourse.schedules[scheduleIndex].dayOfWeek = updatedDayOfWeek
            mutableCourse.schedules[scheduleIndex].startSection = updatedStartSection
            mutableCourse.schedules[scheduleIndex].endSection = updatedEndSection
            mutableCourse.schedules[scheduleIndex].classroom = updatedClassroom
        }

        return MutationResult(updatedCourse: mutableCourse, newExceptions: exceptions)
    }

    /// Cancels a course session under the specified scope.
    public func cancelSchedule(
        course: Course,
        scheduleId: UUID,
        scope: EditingScope,
        currentWeek: Int,
        totalWeeks: Int,
        occurrenceDate: String
    ) -> MutationResult {
        var mutableCourse = course
        var exceptions: [ScheduleException] = []

        guard let scheduleIndex = mutableCourse.schedules.firstIndex(where: { $0.id == scheduleId }) else {
            return MutationResult(updatedCourse: course, newExceptions: [])
        }

        let originalSchedule = mutableCourse.schedules[scheduleIndex]

        switch scope {
        case .thisOnly:
            let ex = ScheduleException(
                id: UUID(),
                scheduleId: originalSchedule.id,
                originalDate: occurrenceDate,
                exceptionType: .cancel,
                reason: "单次停课"
            )
            exceptions.append(ex)

        case .thisAndFuture:
            let effectiveWeek = max(1, currentWeek)
            let safeTotalWeeks = max(1, totalWeeks)
            let priorUpper = min(effectiveWeek, safeTotalWeeks + 1)
            let priorWeeks = priorUpper > 1
                ? (1..<priorUpper).filter { originalSchedule.weekPattern.isActive(inWeek: $0, totalWeeks: safeTotalWeeks) }
                : []
            if priorWeeks.isEmpty {
                // Delete schedule entirely
                mutableCourse.schedules.remove(at: scheduleIndex)
            } else {
                mutableCourse.schedules[scheduleIndex].weekPattern = .custom(Array(priorWeeks))
            }

        case .all:
            mutableCourse.schedules.remove(at: scheduleIndex)
        }

        return MutationResult(updatedCourse: mutableCourse, newExceptions: exceptions)
    }
}
