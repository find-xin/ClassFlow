#include "platform/WidgetDataFormatter.h"
#include "core/engine/MenuBarTimelinePolicy.h"
#include "core/engine/TimelineEngine.h"

namespace classflow {

namespace {

nlohmann::json itemJson(const MenuBarScheduleSnapshot::Entry& entry,
                        const MenuBarScheduleSnapshot& snap) {
    const auto& item = entry.item;
    nlohmann::json out{
        {"title", item.title},
        {"color", item.color},
        {"date", item.date},
        {"dayOfWeek", item.dayOfWeek},
        {"startSection", item.startSection},
        {"endSection", item.endSection},
        {"startTime", item.startTime},
        {"endTime", item.endTime},
        {"timeRangeText", entry.timeRangeText},
        {"subtitleText", entry.subtitleText},
        {"remainingMinutes", entry.remainingMinutes(snap.nowMinutes)},
        {"progress", entry.progress(snap.nowMinutes)},
        {"startsInMinutes", entry.startsInMinutes(snap.nowMinutes)},
        {"startsInText", MenuBarTimelinePolicy::formatDuration(entry.startsInMinutes(snap.nowMinutes))},
    };
    if (item.location && !item.location->empty()) out["location"] = *item.location;
    if (item.teacher && !item.teacher->empty()) out["teacher"] = *item.teacher;
    return out;
}

nlohmann::json allDayJson(const TimelineItem& item) {
    nlohmann::json out{
        {"title", item.title},
        {"color", item.color},
        {"date", item.date},
        {"startTime", item.startTime},
        {"endTime", item.endTime},
    };
    if (item.location && !item.location->empty()) out["location"] = *item.location;
    return out;
}

} // namespace

nlohmann::json WidgetDataFormatter::format(const DatabasePayload& payload,
                                           std::chrono::system_clock::time_point now) {
    std::optional<Semester> currentSem;
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) { currentSem = s; break; }
    }
    if (!currentSem && !payload.semesters.empty()) currentSem = payload.semesters.front();

    auto snap = MenuBarTimelinePolicy::build(
        currentSem, payload.courses, payload.calendarEvents,
        payload.exceptions, payload.semesters, now);

    nlohmann::json out{
        {"date", snap.todayDateString},
        {"week", snap.currentWeek},
        {"nowMinutes", snap.nowMinutes},
        {"semester", currentSem ? currentSem->name : std::string{}},
        {"ongoing", snap.ongoing ? itemJson(*snap.ongoing, snap) : nlohmann::json(nullptr)},
        {"next", snap.next ? itemJson(*snap.next, snap) : nlohmann::json(nullptr)},
        {"later", nlohmann::json::array()},
        {"completed", nlohmann::json::array()},
        {"allDay", nlohmann::json::array()},
        {"completedCount", static_cast<int>(snap.completed.size())},
        {"laterCount", static_cast<int>(snap.later.size())},
    };
    // Full-week data for the Large/Extra Large widget layouts.
    out["weekSchedule"] = nlohmann::json::array();
    out["today"] = nlohmann::json::array();
    if (currentSem) {
        TimelineEngine engine(currentSem->timeZone);
        auto weekItems = engine.generateOccurrences(
            *currentSem, payload.courses, payload.exceptions, snap.currentWeek, snap.currentWeek, false);
        auto weekDates = engine.weekCalculator().dateStringsInWeek(snap.currentWeek, currentSem->startDate);
        const char* dayNames[] = {"周一", "周二", "周三", "周四", "周五", "周六", "周日"};
        for (int d = 0; d < 7; ++d) {
            nlohmann::json day{
                {"dayName", dayNames[d]},
                {"dayOfWeek", d + 1},
                {"date", d < static_cast<int>(weekDates.size()) ? weekDates[static_cast<size_t>(d)] : ""},
                {"courses", nlohmann::json::array()},
            };
            std::vector<TimelineItem> dayItems;
            for (const auto& item : weekItems) {
                if (item.dayOfWeek == d + 1) dayItems.push_back(item);
            }
            std::sort(dayItems.begin(), dayItems.end(), [](const TimelineItem& a, const TimelineItem& b) {
                return a.startTime.value_or("") < b.startTime.value_or("");
            });
            for (const auto& item : dayItems) {
                nlohmann::json course{
                    {"id", item.id},
                    {"title", item.title},
                    {"color", item.color},
                    {"startSection", item.startSection},
                    {"endSection", item.endSection},
                    {"startTime", item.startTime.value_or("")},
                    {"endTime", item.endTime.value_or("")},
                    {"isOngoing", snap.ongoing && snap.ongoing->item.id == item.id},
                };
                if (item.location && !item.location->empty()) course["location"] = *item.location;
                if (item.teacher && !item.teacher->empty()) course["teacher"] = *item.teacher;
                day["courses"].push_back(std::move(course));
                if (day["date"] == snap.todayDateString) out["today"].push_back(day["courses"].back());
            }
            out["weekSchedule"].push_back(std::move(day));
        }
    }

    for (const auto& e : snap.later) out["later"].push_back(itemJson(e, snap));
    for (const auto& e : snap.completed) out["completed"].push_back(itemJson(e, snap));
    for (const auto& e : snap.allDayItems) out["allDay"].push_back(allDayJson(e));
    return out;
}

std::string WidgetDataFormatter::formatJsonLine(const DatabasePayload& payload,
                                                std::chrono::system_clock::time_point now) {
    return format(payload, now).dump();
}

} // namespace classflow
