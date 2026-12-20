#include "core/engine/CalendarEventProjector.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <chrono>
#include <map>
#include <set>

namespace classflow {

CalendarEventProjector::CalendarEventProjector(std::string timeZoneId)
    : timeZoneId_(std::move(timeZoneId)) {}

std::string CalendarEventProjector::normalizedFrequency(const std::optional<std::string>& value) {
    std::string raw = trimAscii(value.value_or("none"));
    if (raw == "不重复") return "none";
    if (raw == "每天") return "daily";
    if (raw == "工作日" || raw == "workday" || toLowerAscii(raw) == "workday") return "workdays";
    if (raw == "周末") return "weekends";
    if (raw == "每周") return "weekly";
    if (raw == "每两周") return "biweekly";
    if (raw == "每月") return "monthly";
    if (raw == "自定义" || raw == "自定义星期" || raw == "自定义每周某几天") return "customDays";
    if (raw == "自定义周次") return "customWeeks";
    return raw;
}

std::string CalendarEventProjector::normalizedEndRepeatType(const std::optional<std::string>& value) {
    std::string raw = toLowerAscii(trimAscii(value.value_or("never")));
    if (raw == "until_date" || raw == "until" || raw == "untildate") return "untilDate";
    if (raw == "count") return "count";
    return raw;
}

std::vector<std::string> CalendarEventProjector::occurrenceDates(
    const CalendarEvent& event,
    const Semester& semester,
    const std::string& through,
    bool includingExcluded,
    const std::string& fromDate) const {
    std::string start = event.startDate.has_value()
                            ? *event.startDate
                            : event.startTime.substr(0, std::min<size_t>(10, event.startTime.size()));
    auto firstOpt = parseIsoDate(start);
    auto lastOpt = parseIsoDate(through);
    if (!firstOpt || !lastOpt || *firstOpt > *lastOpt) {
        return {};
    }

    auto hasExcluded = [&](const std::string& d) {
        if (includingExcluded) return false;
        return std::find(event.excludedDates.begin(), event.excludedDates.end(), d) != event.excludedDates.end();
    };

    std::string freq = normalizedFrequency(event.frequency);
    if (freq == "none") {
        return hasExcluded(start) ? std::vector<std::string>{} : std::vector<std::string>{start};
    }

    WeekCalculator calculator(timeZoneId_);
    std::chrono::sys_days firstMonday{};
    try {
        firstMonday = calculator.mondayOfFirstWeek(semester.startDate);
    } catch (const std::exception&) {
        return {};
    }
    auto fastWeekIndex = [&](std::chrono::sys_days d) -> int {
        int wd = isoDayOfWeek(d);
        auto monday = addDays(d, -(wd - 1));
        int days = static_cast<int>((monday - firstMonday).count());
        return (days / 7) + 1;
    };

    int baseWeek = fastWeekIndex(*firstOpt);
    int baseDay = isoDayOfWeek(*firstOpt);
    int interval = (freq == "biweekly") ? 2 : std::max(1, event.intervalWeeks.value_or(1));
    unsigned monthlyDay = static_cast<unsigned>(std::chrono::year_month_day{*firstOpt}.day());

    std::chrono::sys_days effectiveLast = *lastOpt;
    if (event.endDate.has_value()) {
        if (auto cap = parseIsoDate(*event.endDate); cap && *cap < effectiveLast) {
            effectiveLast = *cap;
        }
    }
    const std::string endType = normalizedEndRepeatType(event.endRepeatType);
    if (endType == "untilDate" && event.endRepeatUntil.has_value()) {
        if (auto untilCap = parseIsoDate(*event.endRepeatUntil); untilCap && *untilCap < effectiveLast) {
            effectiveLast = *untilCap;
        }
    }
    if (*firstOpt > effectiveLast) {
        return {};
    }

    bool isCountLimited = (endType == "count");
    int maxCount = event.endRepeatCount.value_or(0);

    bool hasCustomDays = event.customDaysOfWeek.has_value() && !event.customDaysOfWeek->empty();
    bool hasCustomWeeks = event.customWeeks.has_value() && !event.customWeeks->empty();
    bool applyCustomDaysFilter = (freq == "daily" || freq == "workdays" || freq == "weekends");

    // Count-limited series must count matches from the series origin, but
    // open-ended / until-date series can skip days before the projection
    // window because every rule uses absolute week/day comparisons.
    std::chrono::sys_days loopStart = *firstOpt;
    if (!isCountLimited && !fromDate.empty()) {
        if (auto fromOpt = parseIsoDate(fromDate); fromOpt && *fromOpt > loopStart) {
            loopStart = *fromOpt;
        }
    }

    std::vector<std::string> result;
    for (auto d = loopStart; d <= effectiveLast; d = addDays(d, 1)) {
        if (isCountLimited && static_cast<int>(result.size()) >= maxCount) {
            break;
        }
        int day = isoDayOfWeek(d);
        bool matches = false;
        if (freq == "daily") {
            matches = true;
        } else if (freq == "workdays") {
            matches = (day <= 5);
        } else if (freq == "weekends") {
            matches = (day >= 6);
        } else if (freq == "weekly" || freq == "biweekly" || freq == "customDays" || freq == "customWeeks") {
            if (hasCustomDays) {
                matches = event.customDaysOfWeek->count(day) > 0;
            } else {
                matches = (day == baseDay);
            }
        } else if (freq == "monthly") {
            matches = static_cast<unsigned>(std::chrono::year_month_day{d}.day()) == monthlyDay;
        }

        if (applyCustomDaysFilter && hasCustomDays) {
            matches = event.customDaysOfWeek->count(day) > 0;
        }

        if (matches && (hasCustomWeeks || interval > 1)) {
            int week = fastWeekIndex(d);
            if (hasCustomWeeks) {
                matches = event.customWeeks->count(week) > 0;
            }
            if (interval > 1) {
                matches = matches && ((week - baseWeek) % interval == 0);
            }
        }

        if (matches) {
            result.push_back(formatIsoDate(d));
        }
    }

    if (includingExcluded || event.excludedDates.empty()) {
        return result;
    }
    std::set<std::string> excluded(event.excludedDates.begin(), event.excludedDates.end());
    std::vector<std::string> filtered;
    filtered.reserve(result.size());
    for (auto& d : result) {
        if (excluded.find(d) == excluded.end()) {
            filtered.push_back(std::move(d));
        }
    }
    return filtered;
}

std::vector<TimelineItem> CalendarEventProjector::project(
    const CalendarEvent& event,
    const Semester& semester,
    int week,
    const std::vector<ScheduleException>& exceptions) const {
    return project(std::vector<CalendarEvent>{event}, semester, week, exceptions);
}

std::vector<TimelineItem> CalendarEventProjector::project(
    const std::vector<CalendarEvent>& events,
    const Semester& semester,
    int week,
    const std::vector<ScheduleException>& exceptions) const {
    if (events.empty()) return {};

    WeekCalculator calculator(timeZoneId_);
    auto dates = calculator.dateStringsInWeek(week, semester.startDate);
    if (dates.empty()) return {};
    auto firstOpt = parseIsoDate(dates.front());
    auto lastOpt = parseIsoDate(dates.back());
    if (!firstOpt || !lastOpt) return {};

    std::map<std::string, int> dayIndices;
    for (int i = 0; i < static_cast<int>(dates.size()); ++i) {
        dayIndices[dates[static_cast<size_t>(i)]] = i;
    }

    std::map<std::string, std::map<std::string, const ScheduleException*>> exceptionIndex;
    for (const auto& ex : exceptions) {
        std::string sid = toLowerAscii(ex.scheduleId);
        if (exceptionIndex[sid].find(ex.originalDate) == exceptionIndex[sid].end()) {
            exceptionIndex[sid][ex.originalDate] = &ex;
        }
    }

    auto extractClock = [](const std::string& text) -> std::string {
        if (text.size() >= 16) return text.substr(11, 5);
        return text.substr(0, std::min<size_t>(5, text.size()));
    };

    std::vector<TimelineItem> out;
    const std::string& lastKey = dates.back();

    for (const auto& event : events) {
        std::string base = event.startDate.has_value()
                               ? *event.startDate
                               : event.startTime.substr(0, std::min<size_t>(10, event.startTime.size()));
        auto baseDateOpt = parseIsoDate(base);
        if (!baseDateOpt) continue;

        bool isSections = (event.timeMode.value_or("") == "sections");
        std::string startClock = extractClock(event.startTime);
        if (isSections) {
            if (auto st = semester.sectionTime(event.startSection.value_or(1))) {
                startClock = st->startTime;
            }
        }
        std::string endClock = extractClock(event.endTime);
        if (isSections) {
            int endSecNum = event.endSection.value_or(event.startSection.value_or(1));
            if (auto et = semester.sectionTime(endSecNum)) {
                endClock = et->endTime;
            }
        }

        std::string freq = normalizedFrequency(event.frequency);
        std::string endTimeDatePrefix = event.endTime.substr(0, std::min<size_t>(10, event.endTime.size()));
        std::string endKey = (freq == "none") ? event.endDate.value_or(endTimeDatePrefix) : endTimeDatePrefix;

        std::string startTimeDatePrefix = event.startTime.substr(0, std::min<size_t>(10, event.startTime.size()));
        std::chrono::sys_days durationStart = *baseDateOpt;
        if (freq != "none") {
            if (auto p = parseIsoDate(startTimeDatePrefix)) {
                durationStart = *p;
            }
        }

        int span = 0;
        if (auto endKeyDate = parseIsoDate(endKey)) {
            int diff = static_cast<int>((*endKeyDate - durationStart).count());
            span = std::max(0, diff);
        }

        // Occurrences whose duration extends into this week can have started
        // up to `span` days before its first day.
        const std::string windowStart = formatIsoDate(addDays(*firstOpt, -span));
        auto occDates = occurrenceDates(event, semester, lastKey, false, windowStart);
        std::string evLowerId = toLowerAscii(event.id);
        auto evExMapIt = exceptionIndex.find(evLowerId);

        for (const auto& occ : occDates) {
            auto originOpt = parseIsoDate(occ);
            if (!originOpt) continue;

            const ScheduleException* ex = nullptr;
            if (evExMapIt != exceptionIndex.end()) {
                auto exIt = evExMapIt->second.find(occ);
                if (exIt != evExMapIt->second.end()) {
                    ex = exIt->second;
                }
            }
            if (ex && ex->exceptionType == ScheduleException::ExceptionType::Cancel &&
                ex->reason.has_value() && *ex->reason == "单次删除") {
                continue;
            }

            int firstOffset = std::max(0, static_cast<int>((*firstOpt - *originOpt).count()));
            int lastOffset = std::min(span, static_cast<int>((*lastOpt - *originOpt).count()));
            if (firstOffset > lastOffset) continue;

            for (int offset = firstOffset; offset <= lastOffset; ++offset) {
                auto day = addDays(*originOpt, offset);
                std::string date = formatIsoDate(day);
                auto idxIt = dayIndices.find(date);
                if (idxIt == dayIndices.end()) continue;

                std::string start = (event.isAllDay || offset > 0) ? "00:00" : startClock;
                std::string end = (event.isAllDay || offset < span) ? "23:59" : endClock;
                if (!event.isAllDay && start >= end) continue;

                std::optional<int> startSection;
                std::optional<int> endSection;
                if (isSections) {
                    startSection = event.startSection;
                    endSection = event.endSection;
                } else {
                    for (const auto& s : semester.sections) {
                        if (s.endTime > start) {
                            startSection = s.section;
                            break;
                        }
                    }
                    for (const auto& s : semester.sections) {
                        if (s.startTime < end) {
                            endSection = s.section;
                        }
                    }
                }

                int finalStartSec = startSection.value_or(1);
                int finalEndSec = std::max(finalStartSec, endSection.value_or(finalStartSec));

                TimelineItem item;
                item.id = "event_occ_" + event.id + "_" + date;
                item.sourceType = TimelineItem::SourceType::CalendarEvent;
                item.calendarEventId = event.id;
                item.title = event.title;
                item.location = event.location;
                item.date = date;
                item.dayOfWeek = idxIt->second + 1;
                item.startSection = finalStartSec;
                item.endSection = finalEndSec;
                item.startTime = start;
                item.endTime = end;
                item.weekNumber = week;
                item.isCurrentWeek = true;
                item.status = (ex && ex->exceptionType == ScheduleException::ExceptionType::Cancel)
                                  ? TimelineItem::OccurrenceStatus::Cancelled
                                  : TimelineItem::OccurrenceStatus::Normal;
                item.color = event.color;
                item.notes = event.description;
                item.isAllDay = event.isAllDay;
                item.isRecurring = (freq != "none");
                item.recurrenceOriginDate = occ;
                out.push_back(std::move(item));
            }
        }
    }
    return out;
}

} // namespace classflow
