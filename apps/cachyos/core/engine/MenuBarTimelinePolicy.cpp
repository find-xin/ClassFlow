#include "core/engine/MenuBarTimelinePolicy.h"
#include "core/engine/AgendaTimelinePolicy.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/engine/TimelineEngine.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>

namespace classflow {

std::string MenuBarTimelinePolicy::formatDuration(int minutes) {
    int clamped = std::max(0, minutes);
    if (clamped < 60) {
        return std::to_string(clamped) + " 分钟";
    }
    int hours = clamped / 60;
    int mins = clamped % 60;
    if (mins == 0) {
        return std::to_string(hours) + " 小时";
    }
    return std::to_string(hours) + " 小时 " + std::to_string(mins) + " 分钟";
}

std::optional<std::pair<int, int>> MenuBarTimelinePolicy::minutesRange(
    const TimelineItem& item,
    const std::vector<SectionTime>& sections) {
    if (item.startTime && item.endTime) {
        auto sm = parseClockMinutes(*item.startTime);
        auto em = parseClockMinutes(*item.endTime);
        if (sm && em && *em > *sm) {
            return std::make_pair(*sm, *em);
        }
    }
    int low = std::min(item.startSection, item.endSection);
    int high = std::max(item.startSection, item.endSection);
    std::vector<SectionTime> matching;
    for (const auto& s : sections) {
        if (s.section >= low && s.section <= high) {
            matching.push_back(s);
        }
    }
    std::sort(matching.begin(), matching.end(), [](const SectionTime& a, const SectionTime& b) {
        return a.section < b.section;
    });
    if (!matching.empty()) {
        auto sm = parseClockMinutes(matching.front().startTime);
        auto em = parseClockMinutes(matching.back().endTime);
        if (sm && em && *em > *sm) {
            return std::make_pair(*sm, *em);
        }
    }
    if (item.startTime) {
        if (auto sm = parseClockMinutes(*item.startTime)) {
            return std::make_pair(*sm, *sm + 45);
        }
    }
    return std::nullopt;
}

bool MenuBarTimelinePolicy::intervalsOverlap(
    const TimelineItem& lhs,
    const TimelineItem& rhs,
    const std::vector<SectionTime>& sections) {
    auto a = minutesRange(lhs, sections);
    auto b = minutesRange(rhs, sections);
    if (a && b) {
        return a->first < b->second && b->first < a->second;
    }
    int aLow = std::min(lhs.startSection, lhs.endSection);
    int aHigh = std::max(lhs.startSection, lhs.endSection);
    int bLow = std::min(rhs.startSection, rhs.endSection);
    int bHigh = std::max(rhs.startSection, rhs.endSection);
    return aLow <= bHigh && bLow <= aHigh;
}

MenuBarDayTemplate MenuBarTimelinePolicy::buildDayTemplate(
    const std::optional<Semester>& semester,
    const std::vector<Course>& courses,
    const std::vector<CalendarEvent>& events,
    const std::vector<ScheduleException>& exceptions,
    const std::vector<Semester>& allSemesters,
    std::chrono::system_clock::time_point now) {
    MenuBarDayTemplate day;
    const std::string tz = semester ? semester->timeZone : "Asia/Shanghai";
    const auto [today, nowMinutes] = localDateAndMinutes(now, tz);
    (void)nowMinutes;
    day.todayDateString = today;
    if (!semester) {
        day.currentWeek = 1;
        return day;
    }

    WeekCalculator calculator(tz);
    auto todayDays = parseIsoDate(today);
    int rawWeek = 1;
    if (todayDays) {
        rawWeek = calculator.weekIndex(*todayDays, semester->startDate);
    }
    const int week = std::max(1, std::min(semester->totalWeeks, rawWeek));
    day.currentWeek = week;

    const auto& sections = semester->sections.empty() ? Semester::standardDefaultSections() : semester->sections;

    std::vector<Course> semesterCourses;
    for (const auto& c : courses) {
        if (equalsIgnoreCase(c.semesterId, semester->id)) {
            semesterCourses.push_back(c);
        }
    }

    TimelineEngine engine(tz);
    auto occurrences = engine.generateOccurrences(*semester, semesterCourses, exceptions, week, week, false);

    std::optional<std::string> defaultSemId = allSemesters.empty()
                                                  ? std::nullopt
                                                  : std::optional<std::string>(allSemesters.front().id);
    std::vector<CalendarEvent> semesterEvents;
    for (const auto& ev : events) {
        bool matchSem = ev.semesterId.has_value()
                            ? equalsIgnoreCase(*ev.semesterId, semester->id)
                            : (defaultSemId.has_value() && equalsIgnoreCase(semester->id, *defaultSemId));
        if (matchSem) {
            semesterEvents.push_back(ev);
        }
    }

    CalendarEventProjector projector(tz);
    auto projectedEvents = projector.project(semesterEvents, *semester, week, exceptions);
    occurrences.insert(occurrences.end(),
                       std::make_move_iterator(projectedEvents.begin()),
                       std::make_move_iterator(projectedEvents.end()));

    std::vector<TimelineItem> todayActive;
    for (const auto& occ : occurrences) {
        if (occ.date == today && occ.isCurrentWeek && occ.status != TimelineItem::OccurrenceStatus::Cancelled) {
            todayActive.push_back(occ);
        }
    }

    for (const auto& occ : todayActive) {
        if (occ.isAllDay) day.allDayItems.push_back(occ);
    }
    std::sort(day.allDayItems.begin(), day.allDayItems.end(),
              [](const TimelineItem& a, const TimelineItem& b) { return a.id < b.id; });

    std::vector<TimelineItem> timedRaw;
    std::vector<TimelineItem> activeCourses;
    for (const auto& occ : todayActive) {
        if (!occ.isAllDay) {
            timedRaw.push_back(occ);
            if (occ.sourceType == TimelineItem::SourceType::Course) {
                activeCourses.push_back(occ);
            }
        }
    }

    std::vector<TimelineItem> visibleTimed;
    for (const auto& item : timedRaw) {
        if (item.sourceType == TimelineItem::SourceType::CalendarEvent) {
            bool overlaps = false;
            for (const auto& courseItem : activeCourses) {
                if (intervalsOverlap(item, courseItem, sections)) {
                    overlaps = true;
                    break;
                }
            }
            if (overlaps) continue;
        }
        visibleTimed.push_back(item);
    }

    for (const auto& item : visibleTimed) {
        auto range = minutesRange(item, sections);
        if (!range) continue;

        std::string startClock = item.startTime.value_or(formatClockMinutes(range->first));
        std::string endClock = item.endTime.value_or(formatClockMinutes(range->second));
        std::string timeRangeText = startClock + "–" + endClock;

        std::vector<std::string> parts;
        if (AgendaTimelinePolicy::showsSections(item, semesterEvents)) {
            int low = std::min(item.startSection, item.endSection);
            int high = std::max(item.startSection, item.endSection);
            parts.push_back(low == high ? ("第 " + std::to_string(low) + " 节")
                                        : ("第 " + std::to_string(low) + "–" + std::to_string(high) + " 节"));
        }
        if (item.location.has_value()) {
            auto trimmed = trimAscii(*item.location);
            if (!trimmed.empty()) parts.push_back(trimmed);
        } else if (item.sourceType == TimelineItem::SourceType::Course && item.teacher.has_value()) {
            auto trimmed = trimAscii(*item.teacher);
            if (!trimmed.empty()) parts.push_back(trimmed);
        }

        std::string subtitle;
        for (size_t i = 0; i < parts.size(); ++i) {
            if (i > 0) subtitle += " · ";
            subtitle += parts[i];
        }

        MenuBarScheduleSnapshot::Entry entry;
        entry.item = item;
        entry.startMinutes = range->first;
        entry.endMinutes = range->second;
        entry.timeRangeText = std::move(timeRangeText);
        entry.subtitleText = std::move(subtitle);
        day.entries.push_back(std::move(entry));
    }

    std::sort(day.entries.begin(), day.entries.end(),
              [](const MenuBarScheduleSnapshot::Entry& a, const MenuBarScheduleSnapshot::Entry& b) {
                  if (a.startMinutes != b.startMinutes) return a.startMinutes < b.startMinutes;
                  if (a.endMinutes != b.endMinutes) return a.endMinutes < b.endMinutes;
                  return a.id() < b.id();
              });
    return day;
}

MenuBarScheduleSnapshot MenuBarTimelinePolicy::snapshotFromTemplate(
    const MenuBarDayTemplate& dayTemplate,
    int nowMinutes) {
    MenuBarScheduleSnapshot snapshot;
    snapshot.todayDateString = dayTemplate.todayDateString;
    snapshot.currentWeek = dayTemplate.currentWeek;
    snapshot.nowMinutes = nowMinutes;
    snapshot.allDayItems = dayTemplate.allDayItems;

    std::vector<MenuBarScheduleSnapshot::Entry> ongoingAll;
    std::vector<MenuBarScheduleSnapshot::Entry> upcomingAll;
    snapshot.completed.reserve(dayTemplate.entries.size());
    for (const auto& entry : dayTemplate.entries) {
        if (entry.endMinutes <= nowMinutes) {
            snapshot.completed.push_back(entry);
        } else if (entry.startMinutes <= nowMinutes) {
            ongoingAll.push_back(entry);
        } else {
            upcomingAll.push_back(entry);
        }
    }

    if (!ongoingAll.empty()) {
        snapshot.ongoing = ongoingAll.front();
        if (ongoingAll.size() > 1) {
            snapshot.concurrentOngoing.assign(ongoingAll.begin() + 1, ongoingAll.end());
        }
    }
    if (!upcomingAll.empty()) {
        snapshot.next = upcomingAll.front();
        if (upcomingAll.size() > 1) {
            snapshot.later.assign(upcomingAll.begin() + 1, upcomingAll.end());
        }
    }
    return snapshot;
}

MenuBarScheduleSnapshot MenuBarTimelinePolicy::build(
    const std::optional<Semester>& semester,
    const std::vector<Course>& courses,
    const std::vector<CalendarEvent>& events,
    const std::vector<ScheduleException>& exceptions,
    const std::vector<Semester>& allSemesters,
    std::chrono::system_clock::time_point now) {
    const std::string tz = semester ? semester->timeZone : "Asia/Shanghai";
    auto dayTemplate = buildDayTemplate(semester, courses, events, exceptions, allSemesters, now);
    const int nowMinutes = localDateAndMinutes(now, tz).second;
    return snapshotFromTemplate(dayTemplate, nowMinutes);
}

} // namespace classflow
