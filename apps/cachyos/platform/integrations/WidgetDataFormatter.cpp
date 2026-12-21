#include "platform/integrations/WidgetDataFormatter.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/engine/CourseEventConflictResolver.h"
#include "core/engine/MenuBarTimelinePolicy.h"
#include "core/engine/TimelineEngine.h"
#include "core/utils/Uuid.h"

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
        {"isOngoing", snap.ongoing && snap.ongoing->item.id == entry.item.id},
        {"isEvent", entry.item.sourceType == TimelineItem::SourceType::CalendarEvent},
    };
    if (item.location && !item.location->empty()) out["location"] = *item.location;
    if (item.teacher && !item.teacher->empty()) out["teacher"] = *item.teacher;
    return out;
}

int minutesOfDay(const std::string& value) {
    if (value.size() < 5) return -1;
    const int hour = std::atoi(value.substr(0, 2).c_str());
    const int minute = std::atoi(value.substr(3, 2).c_str());
    if (hour < 0 || hour > 24 || minute < 0 || minute > 59) return -1;
    return hour * 60 + minute;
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

struct WeekBuildResult {
    nlohmann::json days = nlohmann::json::array();
    nlohmann::json today = nlohmann::json::array();
};

std::vector<Course> semesterCourses(const DatabasePayload& payload, const Semester& semester) {
    std::vector<Course> out;
    for (const auto& course : payload.courses) {
        if (equalsIgnoreCase(course.semesterId, semester.id)) out.push_back(course);
    }
    return out;
}

std::vector<CalendarEvent> semesterEvents(const DatabasePayload& payload, const Semester& semester) {
    std::optional<std::string> defaultSemId = payload.semesters.empty()
        ? std::nullopt
        : std::optional<std::string>(payload.semesters.front().id);
    std::vector<CalendarEvent> out;
    for (const auto& event : payload.calendarEvents) {
        const bool matchSem = event.semesterId.has_value()
            ? equalsIgnoreCase(*event.semesterId, semester.id)
            : (defaultSemId.has_value() && equalsIgnoreCase(semester.id, *defaultSemId));
        if (matchSem) out.push_back(event);
    }
    return out;
}

WeekBuildResult buildWeek(const DatabasePayload& payload,
                          const Semester& semester,
                          const std::vector<Course>& courses,
                          const std::vector<CalendarEvent>& events,
                          int weekNumber,
                          const std::string& todayDateString,
                          int nowMinutes) {
    WeekBuildResult result;
    TimelineEngine engine(semester.timeZone);
    auto courseItems = engine.generateOccurrences(
        semester, courses, payload.exceptions, weekNumber, weekNumber, false);
    CalendarEventProjector projector(semester.timeZone);
    auto rawEvents = projector.project(events, semester, weekNumber, payload.exceptions);
    std::vector<TimelineItem> timedEvents;
    for (const auto& event : rawEvents) {
        if (!event.isAllDay) timedEvents.push_back(event);
    }
    auto filteredEvents = CourseEventConflictResolver::suppressingEventOccurrences(
        timedEvents, courseItems, semester.sections);
    std::vector<TimelineItem> weekItems = courseItems;
    for (auto& event : filteredEvents) weekItems.push_back(std::move(event));

    auto weekDates = engine.weekCalculator().dateStringsInWeek(weekNumber, semester.startDate);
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
            const std::string startTime = item.startTime.value_or("");
            const std::string endTime = item.endTime.value_or("");
            const bool isTodayItem = day["date"] == todayDateString;
            const int startMinutes = minutesOfDay(startTime);
            const int endMinutes = minutesOfDay(endTime);
            const bool isOngoing = isTodayItem && startMinutes >= 0
                && nowMinutes >= startMinutes
                && (endMinutes <= startMinutes || nowMinutes < endMinutes);
            const int startsInMinutes = (isTodayItem && startMinutes > nowMinutes)
                ? startMinutes - nowMinutes : -1;
            const int remainingMinutes = isOngoing
                ? std::max(0, endMinutes - nowMinutes) : 0;
            nlohmann::json course{
                {"id", item.id},
                {"title", item.title},
                {"color", item.color},
                {"startSection", item.startSection},
                {"endSection", item.endSection},
                {"startTime", startTime},
                {"endTime", endTime},
                {"isOngoing", isOngoing},
                {"startsInMinutes", startsInMinutes},
                {"remainingMinutes", remainingMinutes},
                {"isEvent", item.sourceType == TimelineItem::SourceType::CalendarEvent},
            };
            if (item.location && !item.location->empty()) course["location"] = *item.location;
            if (item.teacher && !item.teacher->empty()) course["teacher"] = *item.teacher;
            day["courses"].push_back(std::move(course));
            if (isTodayItem) result.today.push_back(day["courses"].back());
        }
        result.days.push_back(std::move(day));
    }
    return result;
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
        {"weekDisplayMode", payload.settings.widgetWeekDisplayMode},
        {"weekTimeRangeMode", payload.settings.widgetWeekTimeRangeMode},
        {"extraLargeDisplayMode", payload.settings.widgetExtraLargeDisplayMode},
        {"extraLargeTimeRangeMode", payload.settings.widgetExtraLargeTimeRangeMode},
        {"headerColor", payload.settings.headerColorHex},
        {"cardOpacity", payload.settings.cardOpacity},
        {"cardCornerRadius", payload.settings.cardCornerRadius},
        {"showAtPrefixForRoom", payload.settings.showAtPrefixForRoom},
        {"ongoing", snap.ongoing ? itemJson(*snap.ongoing, snap) : nlohmann::json(nullptr)},
        {"next", snap.next ? itemJson(*snap.next, snap) : nlohmann::json(nullptr)},
        {"later", nlohmann::json::array()},
        {"completed", nlohmann::json::array()},
        {"allDay", nlohmann::json::array()},
        {"completedCount", static_cast<int>(snap.completed.size())},
        {"laterCount", static_cast<int>(snap.later.size())},
        {"nextWeekNumber", nullptr},
        {"nextWeekSchedule", nullptr},
    };
    // Full-week data for the Large/Extra Large widget layouts. Next week is
    // bundled so midnight / Sunday->Monday rollover can be handled locally by
    // the widget without waiting for another `classflow --widget-data` run.
    out["weekSchedule"] = nlohmann::json::array();
    out["today"] = nlohmann::json::array();
    if (currentSem) {
        const auto courses = semesterCourses(payload, *currentSem);
        const auto events = semesterEvents(payload, *currentSem);
        auto current = buildWeek(payload, *currentSem, courses, events, snap.currentWeek,
                                 snap.todayDateString, snap.nowMinutes);
        out["weekSchedule"] = std::move(current.days);
        out["today"] = std::move(current.today);

        if (snap.currentWeek < currentSem->totalWeeks) {
            const int nextWeek = snap.currentWeek + 1;
            auto next = buildWeek(payload, *currentSem, courses, events, nextWeek,
                                  snap.todayDateString, snap.nowMinutes);
            out["nextWeekNumber"] = nextWeek;
            out["nextWeekSchedule"] = std::move(next.days);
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
