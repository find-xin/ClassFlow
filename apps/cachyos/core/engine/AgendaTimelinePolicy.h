#pragma once

#include "core/models/CalendarEvent.h"
#include "core/models/TimelineItem.h"
#include <chrono>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

class AgendaTimelinePolicy {
public:
    static std::vector<TimelineItem> sorted(std::vector<TimelineItem> items);

    static std::optional<TimelineItem> upcoming(
        const std::vector<TimelineItem>& items,
        std::chrono::system_clock::time_point now,
        const std::string& timeZoneId = "Asia/Shanghai");

    static bool showsSections(const TimelineItem& item, const std::vector<CalendarEvent>& events);
};

} // namespace classflow
