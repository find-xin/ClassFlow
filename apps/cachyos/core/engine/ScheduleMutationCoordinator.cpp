#include "core/engine/ScheduleMutationCoordinator.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

namespace classflow {

ScheduleMutationCoordinator::MutationResult ScheduleMutationCoordinator::applyScheduleMutation(
    const Course& course,
    const std::string& scheduleId,
    EditingScope scope,
    int currentWeek,
    int totalWeeks,
    const std::string& occurrenceDate,
    int updatedDayOfWeek,
    int updatedStartSection,
    int updatedEndSection,
    const std::optional<std::string>& updatedClassroom) const {
    Course mutableCourse = course;
    std::vector<ScheduleException> exceptions;

    int scheduleIndex = -1;
    for (int i = 0; i < static_cast<int>(mutableCourse.schedules.size()); ++i) {
        if (equalsIgnoreCase(mutableCourse.schedules[static_cast<size_t>(i)].id, scheduleId)) {
            scheduleIndex = i;
            break;
        }
    }
    if (scheduleIndex < 0) {
        return {course, {}};
    }

    CourseSchedule originalSchedule = mutableCourse.schedules[static_cast<size_t>(scheduleIndex)];

    switch (scope) {
    case EditingScope::ThisOnly: {
        bool isDayOrTimeChanged = (originalSchedule.dayOfWeek != updatedDayOfWeek) ||
                                  (originalSchedule.startSection != updatedStartSection) ||
                                  (originalSchedule.endSection != updatedEndSection);
        bool isRoomChanged = (originalSchedule.classroom != updatedClassroom);

        ScheduleException::ExceptionType exType;
        if (isDayOrTimeChanged) {
            exType = ScheduleException::ExceptionType::Reschedule;
        } else if (isRoomChanged) {
            exType = ScheduleException::ExceptionType::RoomChange;
        } else {
            exType = ScheduleException::ExceptionType::Reschedule;
        }

        std::string targetDate = occurrenceDate;
        if (auto origDay = parseIsoDate(occurrenceDate)) {
            targetDate = formatIsoDate(addDays(*origDay, updatedDayOfWeek - originalSchedule.dayOfWeek));
        }

        ScheduleException ex;
        ex.id = generateUuid();
        ex.scheduleId = originalSchedule.id;
        ex.originalDate = occurrenceDate;
        ex.exceptionType = exType;
        ex.targetDate = targetDate;
        ex.targetDayOfWeek = updatedDayOfWeek;
        ex.targetStartSection = updatedStartSection;
        ex.targetEndSection = updatedEndSection;
        ex.targetClassroom = updatedClassroom;
        ex.reason = "单次课调课";
        exceptions.push_back(std::move(ex));
        break;
    }
    case EditingScope::ThisAndFuture: {
        std::vector<int> priorWeeks;
        for (int w = 1; w < currentWeek; ++w) {
            if (originalSchedule.weekPattern.isActive(w, totalWeeks)) {
                priorWeeks.push_back(w);
            }
        }
        if (priorWeeks.empty()) {
            auto& sched = mutableCourse.schedules[static_cast<size_t>(scheduleIndex)];
            sched.dayOfWeek = updatedDayOfWeek;
            sched.startSection = updatedStartSection;
            sched.endSection = updatedEndSection;
            sched.classroom = updatedClassroom;
        } else {
            mutableCourse.schedules[static_cast<size_t>(scheduleIndex)].weekPattern =
                WeekPattern::custom(priorWeeks);

            std::vector<int> futureWeeks;
            for (int w = currentWeek; w <= totalWeeks; ++w) {
                if (originalSchedule.weekPattern.isActive(w, totalWeeks)) {
                    futureWeeks.push_back(w);
                }
            }
            if (!futureWeeks.empty()) {
                CourseSchedule newSched;
                newSched.id = generateUuid();
                newSched.courseId = course.id;
                newSched.dayOfWeek = updatedDayOfWeek;
                newSched.startSection = updatedStartSection;
                newSched.endSection = updatedEndSection;
                newSched.classroom = updatedClassroom;
                newSched.teacher = originalSchedule.teacher;
                newSched.weekPattern = WeekPattern::custom(futureWeeks);
                newSched.customStartTime = originalSchedule.customStartTime;
                newSched.customEndTime = originalSchedule.customEndTime;
                mutableCourse.schedules.push_back(std::move(newSched));
            }
        }
        break;
    }
    case EditingScope::All: {
        auto& sched = mutableCourse.schedules[static_cast<size_t>(scheduleIndex)];
        sched.dayOfWeek = updatedDayOfWeek;
        sched.startSection = updatedStartSection;
        sched.endSection = updatedEndSection;
        sched.classroom = updatedClassroom;
        break;
    }
    }

    return {std::move(mutableCourse), std::move(exceptions)};
}

ScheduleMutationCoordinator::MutationResult ScheduleMutationCoordinator::cancelSchedule(
    const Course& course,
    const std::string& scheduleId,
    EditingScope scope,
    int currentWeek,
    int totalWeeks,
    const std::string& occurrenceDate) const {
    Course mutableCourse = course;
    std::vector<ScheduleException> exceptions;

    int scheduleIndex = -1;
    for (int i = 0; i < static_cast<int>(mutableCourse.schedules.size()); ++i) {
        if (equalsIgnoreCase(mutableCourse.schedules[static_cast<size_t>(i)].id, scheduleId)) {
            scheduleIndex = i;
            break;
        }
    }
    if (scheduleIndex < 0) {
        return {course, {}};
    }

    const auto& originalSchedule = mutableCourse.schedules[static_cast<size_t>(scheduleIndex)];

    switch (scope) {
    case EditingScope::ThisOnly: {
        ScheduleException ex;
        ex.id = generateUuid();
        ex.scheduleId = originalSchedule.id;
        ex.originalDate = occurrenceDate;
        ex.exceptionType = ScheduleException::ExceptionType::Cancel;
        ex.reason = "单次停课";
        exceptions.push_back(std::move(ex));
        break;
    }
    case EditingScope::ThisAndFuture: {
        std::vector<int> priorWeeks;
        for (int w = 1; w < currentWeek; ++w) {
            if (originalSchedule.weekPattern.isActive(w, totalWeeks)) {
                priorWeeks.push_back(w);
            }
        }
        if (priorWeeks.empty()) {
            mutableCourse.schedules.erase(mutableCourse.schedules.begin() + scheduleIndex);
        } else {
            mutableCourse.schedules[static_cast<size_t>(scheduleIndex)].weekPattern =
                WeekPattern::custom(priorWeeks);
        }
        break;
    }
    case EditingScope::All: {
        mutableCourse.schedules.erase(mutableCourse.schedules.begin() + scheduleIndex);
        break;
    }
    }

    return {std::move(mutableCourse), std::move(exceptions)};
}

} // namespace classflow
