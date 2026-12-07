#include "core/engine/TimelineEngine.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <map>
#include <set>

namespace classflow {

TimelineEngine::TimelineEngine(std::string timeZoneId)
    : weekCalculator_(std::move(timeZoneId)) {}

std::vector<TimelineItem> TimelineEngine::generateOccurrences(
    const Semester& semester,
    const std::vector<Course>& courses,
    const std::vector<ScheduleException>& exceptions,
    int forWeek,
    std::optional<int> /*activeWeek*/,
    bool showNonCurrentWeekCourses) const {
    if (forWeek < 1 || forWeek > semester.totalWeeks) {
        return {};
    }

    std::vector<TimelineItem> items;

    std::map<std::string, const ScheduleException*> exceptionByOrigDateAndSchedule;
    std::map<std::string, std::vector<const ScheduleException*>> exceptionByTargetDate;
    for (const auto& ex : exceptions) {
        std::string key = toLowerAscii(ex.scheduleId) + "_" + ex.originalDate;
        if (exceptionByOrigDateAndSchedule.find(key) == exceptionByOrigDateAndSchedule.end()) {
            exceptionByOrigDateAndSchedule[key] = &ex;
        }
        if (ex.targetDate.has_value() && !ex.targetDate->empty()) {
            exceptionByTargetDate[*ex.targetDate].push_back(&ex);
        }
    }

    auto weekDates = weekCalculator_.dateStringsInWeek(forWeek, semester.startDate);
    std::set<std::string> datesInWeek(weekDates.begin(), weekDates.end());

    // 1. Regular schedules
    for (const auto& course : courses) {
        for (const auto& schedule : course.schedules) {
            if (schedule.weekPattern.type == WeekPattern::Type::Custom &&
                schedule.weekPattern.customWeeks.has_value() &&
                schedule.weekPattern.customWeeks->empty()) {
                continue;
            }
            bool isActiveInWeek = schedule.weekPattern.isActive(forWeek, semester.totalWeeks);
            if (!isActiveInWeek) {
                if (!showNonCurrentWeekCourses) {
                    continue;
                }
                if (schedule.weekPattern.type == WeekPattern::Type::Custom &&
                    schedule.weekPattern.customWeeks.has_value() &&
                    !schedule.weekPattern.customWeeks->empty()) {
                    int maxWeek = *std::max_element(schedule.weekPattern.customWeeks->begin(),
                                                    schedule.weekPattern.customWeeks->end());
                    if (forWeek > maxWeek) {
                        continue;
                    }
                }
            }

            int dayIdx = schedule.dayOfWeek - 1;
            std::string dateStr;
            if (dayIdx >= 0 && dayIdx < static_cast<int>(weekDates.size())) {
                dateStr = weekDates[static_cast<size_t>(dayIdx)];
            } else {
                dateStr = weekCalculator_.dateString(forWeek, schedule.dayOfWeek, semester.startDate);
            }

            std::optional<std::string> startTime = schedule.customStartTime;
            if (!startTime) {
                if (auto st = semester.sectionTime(schedule.startSection)) startTime = st->startTime;
            }
            std::optional<std::string> endTime = schedule.customEndTime;
            if (!endTime) {
                if (auto et = semester.sectionTime(schedule.endSection)) endTime = et->endTime;
            }

            TimelineItem item;
            item.id = "course_occ_" + schedule.id + "_" + dateStr;
            item.sourceType = TimelineItem::SourceType::Course;
            item.courseId = course.id;
            item.scheduleId = schedule.id;
            item.title = course.name;
            item.location = schedule.classroom;
            item.date = dateStr;
            item.dayOfWeek = schedule.dayOfWeek;
            item.startSection = schedule.startSection;
            item.endSection = schedule.endSection;
            item.startTime = startTime;
            item.endTime = endTime;
            item.weekNumber = forWeek;
            item.isCurrentWeek = isActiveInWeek;
            item.status = TimelineItem::OccurrenceStatus::Normal;
            item.color = course.color;
            item.teacher = schedule.teacher.has_value() ? schedule.teacher : course.teacher;
            item.notes = course.notes;
            item.credit = course.credit;
            item.isRecurring = true;

            std::string lookupKey = toLowerAscii(schedule.id) + "_" + dateStr;
            auto exIt = exceptionByOrigDateAndSchedule.find(lookupKey);
            bool skipItem = false;
            if (exIt != exceptionByOrigDateAndSchedule.end()) {
                const auto* ex = exIt->second;
                switch (ex->exceptionType) {
                case ScheduleException::ExceptionType::Cancel:
                    if (ex->reason && *ex->reason == "单次删除") {
                        skipItem = true;
                    } else {
                        item.status = TimelineItem::OccurrenceStatus::Cancelled;
                    }
                    break;
                case ScheduleException::ExceptionType::Reschedule:
                    item.status = TimelineItem::OccurrenceStatus::Cancelled;
                    if (ex->reason.has_value()) {
                        if (item.notes.has_value()) {
                            item.notes = *item.notes + " (" + *ex->reason + ")";
                        } else {
                            item.notes = *ex->reason;
                        }
                    }
                    break;
                case ScheduleException::ExceptionType::RoomChange:
                    if (ex->targetClassroom.has_value()) {
                        item.location = ex->targetClassroom;
                    }
                    break;
                case ScheduleException::ExceptionType::Makeup:
                    break;
                }
            }
            if (!skipItem) {
                items.push_back(std::move(item));
            }
        }
    }

    // 2. Rescheduled arrivals & makeup sessions
    std::map<std::string, std::pair<const Course*, const CourseSchedule*>> scheduleMap;
    for (const auto& course : courses) {
        for (const auto& sched : course.schedules) {
            scheduleMap[toLowerAscii(sched.id)] = {&course, &sched};
        }
    }

    for (const auto& [targetDate, exList] : exceptionByTargetDate) {
        if (datesInWeek.find(targetDate) == datesInWeek.end()) continue;
        for (const auto* ex : exList) {
            if (ex->exceptionType != ScheduleException::ExceptionType::Reschedule &&
                ex->exceptionType != ScheduleException::ExceptionType::Makeup) {
                continue;
            }
            auto schedIt = scheduleMap.find(toLowerAscii(ex->scheduleId));
            if (schedIt == scheduleMap.end()) continue;
            if (!ex->targetDayOfWeek || !ex->targetStartSection || !ex->targetEndSection) continue;

            const auto* course = schedIt->second.first;
            const auto* schedule = schedIt->second.second;

            std::optional<std::string> startTime;
            if (auto st = semester.sectionTime(*ex->targetStartSection)) startTime = st->startTime;
            std::optional<std::string> endTime;
            if (auto et = semester.sectionTime(*ex->targetEndSection)) endTime = et->endTime;

            TimelineItem targetItem;
            targetItem.id = "course_occ_" + ex->id + "_" + targetDate;
            targetItem.sourceType = TimelineItem::SourceType::Course;
            targetItem.courseId = course->id;
            targetItem.scheduleId = schedule->id;
            targetItem.title = course->name;
            targetItem.location = ex->targetClassroom.has_value() ? ex->targetClassroom : schedule->classroom;
            targetItem.date = targetDate;
            targetItem.dayOfWeek = *ex->targetDayOfWeek;
            targetItem.startSection = *ex->targetStartSection;
            targetItem.endSection = *ex->targetEndSection;
            targetItem.startTime = startTime;
            targetItem.endTime = endTime;
            targetItem.weekNumber = forWeek;
            targetItem.isCurrentWeek = true;
            targetItem.status = (ex->exceptionType == ScheduleException::ExceptionType::Makeup)
                                    ? TimelineItem::OccurrenceStatus::Makeup
                                    : TimelineItem::OccurrenceStatus::Rescheduled;
            targetItem.color = course->color;
            targetItem.teacher = schedule->teacher.has_value() ? schedule->teacher : course->teacher;
            targetItem.notes = ex->reason.has_value() ? ex->reason : course->notes;
            targetItem.credit = course->credit;
            items.push_back(std::move(targetItem));
        }
    }

    // 3. Conflicts
    conflictDetector_.annotateConflicts(items);

    // 4. Stable sort
    std::stable_sort(items.begin(), items.end(), [](const TimelineItem& a, const TimelineItem& b) {
        if (a.date != b.date) return a.date < b.date;
        if (a.startSection != b.startSection) return a.startSection < b.startSection;
        return a.title < b.title;
    });

    return items;
}

} // namespace classflow
