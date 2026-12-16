#pragma once

#include "core/models/CalendarEvent.h"
#include "core/models/Course.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/TimelineItem.h"
#include <algorithm>
#include <chrono>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct MenuBarScheduleSnapshot {
    struct Entry {
        TimelineItem item;
        int startMinutes = 0;
        int endMinutes = 0;
        std::string timeRangeText;
        std::string subtitleText;

        std::string id() const { return item.id; }

        double progress(int nowMinutes) const {
            int duration = std::max(1, endMinutes - startMinutes);
            int elapsed = std::max(0, std::min(duration, nowMinutes - startMinutes));
            return static_cast<double>(elapsed) / static_cast<double>(duration);
        }

        int remainingMinutes(int nowMinutes) const {
            return std::max(0, endMinutes - nowMinutes);
        }

        int startsInMinutes(int nowMinutes) const {
            return std::max(0, startMinutes - nowMinutes);
        }

        bool operator==(const Entry&) const = default;
    };

    std::string todayDateString;
    int currentWeek = 1;
    int nowMinutes = 0;
    std::vector<TimelineItem> allDayItems;
    std::vector<Entry> completed;
    std::optional<Entry> ongoing;
    std::vector<Entry> concurrentOngoing;
    std::optional<Entry> next;
    std::vector<Entry> later;

    int totalTimedCount() const {
        return static_cast<int>(completed.size()) +
               (ongoing ? 1 + static_cast<int>(concurrentOngoing.size()) : 0) +
               (next ? 1 : 0) +
               static_cast<int>(later.size());
    }

    int remainingCount() const {
        return (ongoing ? 1 + static_cast<int>(concurrentOngoing.size()) : 0) +
               (next ? 1 : 0) +
               static_cast<int>(later.size());
    }

    bool operator==(const MenuBarScheduleSnapshot&) const = default;
};

/// Static per-day projection shared by the minute companion clock cache.
/// Building it performs timeline projection, event recurrence and course
/// conflict suppression once per day/revision; minute ticks only re-partition
/// its sorted entries with snapshotFromTemplate().
struct MenuBarDayTemplate {
    std::string todayDateString;
    int currentWeek = 1;
    std::vector<TimelineItem> allDayItems;
    std::vector<MenuBarScheduleSnapshot::Entry> entries;

    bool operator==(const MenuBarDayTemplate&) const = default;
};

class MenuBarTimelinePolicy {
public:
    static MenuBarDayTemplate buildDayTemplate(
        const std::optional<Semester>& semester,
        const std::vector<Course>& courses,
        const std::vector<CalendarEvent>& events,
        const std::vector<ScheduleException>& exceptions,
        const std::vector<Semester>& allSemesters,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now());

    static MenuBarScheduleSnapshot snapshotFromTemplate(
        const MenuBarDayTemplate& dayTemplate,
        int nowMinutes);

    static MenuBarScheduleSnapshot build(
        const std::optional<Semester>& semester,
        const std::vector<Course>& courses,
        const std::vector<CalendarEvent>& events,
        const std::vector<ScheduleException>& exceptions,
        const std::vector<Semester>& allSemesters,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now());

    static std::string formatDuration(int minutes);
    static std::optional<std::pair<int, int>> minutesRange(
        const TimelineItem& item,
        const std::vector<SectionTime>& sections);
    static bool intervalsOverlap(
        const TimelineItem& lhs,
        const TimelineItem& rhs,
        const std::vector<SectionTime>& sections);
};

} // namespace classflow
