#include "core/engine/TaskRecurrence.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/models/CalendarEvent.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>

namespace classflow {

std::optional<PomodoroTask> TaskRecurrence::next(
    const PomodoroTask& task,
    const Semester& semester,
    const std::string& timeZoneId) {
    const std::string freq = CalendarEventProjector::normalizedFrequency(task.frequency);
    const std::string endType = CalendarEventProjector::normalizedEndRepeatType(task.endRepeatType);
    if (freq == "none") return std::nullopt;
    if (endType == "count" && task.endRepeatCount.value_or(0) <= 1) {
        return std::nullopt;
    }

    std::string anchor;
    if (task.startDate.has_value() && !task.startDate->empty()) {
        anchor = *task.startDate;
    } else if (task.dueDate.has_value() && task.dueDate->size() >= 10) {
        anchor = task.dueDate->substr(0, 10);
    } else {
        anchor = localDateString(task.createdAt, timeZoneId);
    }

    auto originOpt = parseIsoDate(anchor);
    if (!originOpt) return std::nullopt;
    auto horizon = addYears(*originOpt, 5);

    CalendarEvent ev;
    ev.semesterId = semester.id;
    ev.title = task.title;
    ev.startTime = anchor + "T09:00:00";
    ev.endTime = anchor + "T10:00:00";
    ev.frequency = freq;
    ev.customWeeks = task.customWeeks;
    ev.customDaysOfWeek = task.customDaysOfWeek;
    ev.startDate = anchor;
    ev.endRepeatType = (endType == "count") ? std::optional<std::string>("never") : std::optional<std::string>(endType);
    ev.endRepeatUntil = task.endRepeatUntil;

    CalendarEventProjector projector(timeZoneId);
    auto dates = projector.occurrenceDates(ev, semester, formatIsoDate(horizon));
    std::string nextStr;
    for (const auto& d : dates) {
        if (d > anchor) {
            nextStr = d;
            break;
        }
    }
    if (nextStr.empty()) return std::nullopt;
    auto nextDateOpt = parseIsoDate(nextStr);
    if (!nextDateOpt) return std::nullopt;

    std::string digest = sha256Hex(toLowerAscii(task.id) + ":" + nextStr);
    std::string nextId = uuidFromSha256Hex(digest);

    int shift = static_cast<int>((*nextDateOpt - *originOpt).count());
    std::optional<std::string> nextDue;
    if (task.dueDate.has_value() && task.dueDate->size() >= 10) {
        if (auto oldDate = parseIsoDate(task.dueDate->substr(0, 10))) {
            auto shifted = addDays(*oldDate, shift);
            nextDue = formatIsoDate(shifted) + task.dueDate->substr(10);
        }
    }

    PomodoroTask successor;
    successor.id = nextId;
    successor.semesterId = task.semesterId;
    successor.title = task.title;
    successor.courseId = task.courseId;
    successor.courseName = task.courseName;
    successor.targetMinutes = task.targetMinutes;
    if (task.targetMinutes && *task.targetMinutes > 0) {
        successor.estimatedPomodoros = std::max(1, (*task.targetMinutes + 24) / 25);
    } else {
        successor.estimatedPomodoros = std::max(1, task.estimatedPomodoros);
    }
    successor.priority = task.priority;
    successor.notes = task.notes;
    successor.startDate = nextStr;
    successor.dueDate = nextDue;
    successor.frequency = task.frequency;
    successor.customDaysOfWeek = task.customDaysOfWeek;
    successor.customWeeks = task.customWeeks;
    successor.endRepeatType = task.endRepeatType;
    successor.endRepeatUntil = task.endRepeatUntil;
    if (task.endRepeatCount.has_value()) {
        successor.endRepeatCount = std::max(1, *task.endRepeatCount - 1);
    }
    return successor;
}

} // namespace classflow
