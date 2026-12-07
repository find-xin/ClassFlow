#include "core/engine/AgendaTimelinePolicy.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include <algorithm>

namespace classflow {

std::vector<TimelineItem> AgendaTimelinePolicy::sorted(std::vector<TimelineItem> items) {
    std::sort(items.begin(), items.end(), [](const TimelineItem& a, const TimelineItem& b) {
        if (a.date != b.date) return a.date < b.date;
        if (a.isAllDay != b.isAllDay) return a.isAllDay;
        std::string aStart = a.startTime.value_or("99:99");
        std::string bStart = b.startTime.value_or("99:99");
        if (aStart != bStart) return aStart < bStart;
        std::string aEnd = a.endTime.value_or("99:99");
        std::string bEnd = b.endTime.value_or("99:99");
        if (aEnd != bEnd) return aEnd < bEnd;
        return a.id < b.id;
    });
    return items;
}

std::optional<TimelineItem> AgendaTimelinePolicy::upcoming(
    const std::vector<TimelineItem>& items,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId) {
    auto [today, nowMinutes] = localDateAndMinutes(now, timeZoneId);
    auto sItems = sorted(items);
    for (const auto& item : sItems) {
        if (item.date != today || !item.isCurrentWeek ||
            item.status == TimelineItem::OccurrenceStatus::Cancelled || item.isAllDay) {
            continue;
        }
        if (!item.startTime || !item.endTime) continue;
        auto sMin = parseClockMinutes(*item.startTime);
        auto eMin = parseClockMinutes(*item.endTime);
        if (!sMin || !eMin) continue;
        if (*eMin > *sMin && *eMin > nowMinutes) {
            return item;
        }
    }
    return std::nullopt;
}

bool AgendaTimelinePolicy::showsSections(const TimelineItem& item, const std::vector<CalendarEvent>& events) {
    if (item.startSection <= 0) return false;
    if (item.sourceType == TimelineItem::SourceType::Course) return true;
    if (!item.calendarEventId) return false;
    for (const auto& ev : events) {
        if (equalsIgnoreCase(ev.id, *item.calendarEventId) && ev.timeMode.value_or("") == "sections") {
            return true;
        }
    }
    return false;
}

} // namespace classflow
