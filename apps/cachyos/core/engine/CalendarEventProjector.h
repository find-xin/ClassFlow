#pragma once

#include "core/models/CalendarEvent.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/TimelineItem.h"
#include <optional>
#include <string>
#include <vector>

namespace classflow {

class CalendarEventProjector {
public:
    explicit CalendarEventProjector(std::string timeZoneId = "Asia/Shanghai");

    static std::string normalizedFrequency(const std::optional<std::string>& value);
    static std::string normalizedEndRepeatType(const std::optional<std::string>& value);

    std::vector<std::string> occurrenceDates(
        const CalendarEvent& event,
        const Semester& semester,
        const std::string& through,
        bool includingExcluded = false,
        const std::string& fromDate = {}) const;

    std::vector<TimelineItem> project(
        const CalendarEvent& event,
        const Semester& semester,
        int week,
        const std::vector<ScheduleException>& exceptions = {}) const;

    std::vector<TimelineItem> project(
        const std::vector<CalendarEvent>& events,
        const Semester& semester,
        int week,
        const std::vector<ScheduleException>& exceptions = {}) const;

private:
    std::string timeZoneId_;
};

} // namespace classflow
