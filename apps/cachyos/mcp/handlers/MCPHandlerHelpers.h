#pragma once

#include "mcp/handlers/MCPValidation.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/engine/TaskRecurrence.h"
#include "core/engine/TimelineEngine.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <set>

namespace classflow::mcp {

namespace {

template <typename T, typename IdFn, typename TitleFn>
[[maybe_unused]] size_t uniqueIndex(const std::vector<T>& values, const std::string& rawQuery, IdFn getId, TitleFn getTitle) {
    std::string key = toLowerAscii(trimAscii(rawQuery));
    if (key.empty()) throw MCPError("请提供名称或 UUID。");

    if (isValidUuid(key)) {
        for (size_t i = 0; i < values.size(); ++i) {
            if (equalsIgnoreCase(getId(values[i]), key)) return i;
        }
        throw MCPError("未找到 UUID 对应的项目。");
    }

    std::vector<size_t> exact;
    for (size_t i = 0; i < values.size(); ++i) {
        if (toLowerAscii(getTitle(values[i])) == key) exact.push_back(i);
    }
    if (exact.size() == 1) return exact.front();

    std::vector<size_t> matches = exact;
    if (matches.empty()) {
        for (size_t i = 0; i < values.size(); ++i) {
            if (toLowerAscii(getTitle(values[i])).find(key) != std::string::npos) {
                matches.push_back(i);
            }
        }
    }
    if (matches.size() == 1) return matches.front();
    throw MCPError(matches.empty() ? "未找到匹配项目。" : "匹配到多个项目，请先查询列表，再使用 UUID 操作。");
}

[[maybe_unused]] Semester resolveSemester(const std::optional<std::string>& semId, const DatabasePayload& payload) {
    if (semId && !semId->empty()) {
        for (const auto& s : payload.semesters) {
            if (equalsIgnoreCase(s.id, *semId)) return s;
        }
    }
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) return s;
    }
    if (!payload.semesters.empty()) return payload.semesters.front();
    throw MCPError("请先创建学期。");
}

[[maybe_unused]] int currentWeekForSemester(const Semester& sem) {
    WeekCalculator calc(sem.timeZone);
    auto [today, _] = localDateAndMinutes(std::chrono::system_clock::now(), sem.timeZone);
    auto todayDays = parseIsoDate(today);
    if (!todayDays) return 1;
    int w = calc.weekIndex(*todayDays, sem.startDate);
    return std::max(1, std::min(sem.totalWeeks, w));
}

[[maybe_unused]] std::string clockFromIsoOrHHMM(const std::string& val, const std::string& fallback) {
    if (val.size() >= 16) return val.substr(11, 5);
    if (val.size() == 5) return val;
    return fallback;
}

[[maybe_unused]] void removeScheduleData(const std::string& scheduleId, DatabasePayload& payload) {
    payload.tombstones.push_back({scheduleId, "schedule"});
    for (const auto& ex : payload.exceptions) {
        if (equalsIgnoreCase(ex.scheduleId, scheduleId)) {
            payload.tombstones.push_back({ex.id, "exception"});
        }
    }
    payload.exceptions.erase(
        std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                       [&](const ScheduleException& ex) { return equalsIgnoreCase(ex.scheduleId, scheduleId); }),
        payload.exceptions.end());
}

[[maybe_unused]] void removeEventExceptions(const std::string& eventId, DatabasePayload& payload) {
    for (const auto& ex : payload.exceptions) {
        if (equalsIgnoreCase(ex.scheduleId, eventId)) {
            payload.tombstones.push_back({ex.id, "exception"});
        }
    }
    payload.exceptions.erase(
        std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                       [&](const ScheduleException& ex) { return equalsIgnoreCase(ex.scheduleId, eventId); }),
        payload.exceptions.end());
}

[[maybe_unused]] CourseSchedule buildCourseScheduleDraft(const std::optional<CourseSchedule>& original,
                                        const nlohmann::json& arguments,
                                        const std::string& courseId,
                                        const Semester& semester) {
    int day = intFieldInRange("day_of_week", arguments, original ? original->dayOfWeek : 1, 1, 7);
    int start = intFieldInRange("start_section", arguments, original ? original->startSection : 1, 1, 1000);
    int end = intFieldInRange("end_section", arguments, original ? original->endSection : start, start, 1000);
    if (!semester.sectionTime(start) || !semester.sectionTime(end)) {
        throw MCPError("起止节次不存在。");
    }

    auto customStart = nullableStringField("custom_start_time", arguments, original ? original->customStartTime : std::nullopt);
    auto customEnd = nullableStringField("custom_end_time", arguments, original ? original->customEndTime : std::nullopt);
    if (arguments.contains("time_mode") && arguments.at("time_mode").is_string()) {
        std::string mode = arguments.at("time_mode").get<std::string>();
        if (mode != "sections" && mode != "time") throw MCPError("time_mode 必须为 sections 或 time。");
        if (mode == "sections") {
            customStart = std::nullopt;
            customEnd = std::nullopt;
        } else if (!customStart || !customEnd) {
            throw MCPError("具体时间模式需提供 custom_start_time 与 custom_end_time。");
        }
    }
    if (customStart.has_value() != customEnd.has_value()) {
        throw MCPError("具体起止时间必须成对提供。");
    }
    if (customStart && customEnd) {
        validateTimeHHMM(*customStart);
        validateTimeHHMM(*customEnd);
        if (*customStart >= *customEnd) throw MCPError("结束时间必须晚于开始时间。");
    }

    WeekPattern pattern = original ? original->weekPattern : WeekPattern::range(1, semester.totalWeeks);
    if (arguments.contains("custom_weeks") && arguments.at("custom_weeks").is_array()) {
        std::set<int> uniq;
        for (const auto& w : arguments.at("custom_weeks")) {
            if (!w.is_number_integer()) throw MCPError("周次超出学期。");
            int wn = w.get<int>();
            if (wn < 1 || wn > semester.totalWeeks) throw MCPError("周次超出学期。");
            uniq.insert(wn);
        }
        pattern = WeekPattern::custom(std::vector<int>(uniq.begin(), uniq.end()));
    } else if (arguments.contains("start_week") || arguments.contains("end_week") || arguments.contains("week_pattern")) {
        int first = intFieldInRange("start_week", arguments, pattern.startWeek, 1, semester.totalWeeks);
        int last = intFieldInRange("end_week", arguments, std::min(pattern.endWeek, semester.totalWeeks), first, semester.totalWeeks);
        std::string pname = (arguments.contains("week_pattern") && arguments.at("week_pattern").is_string())
                                ? arguments.at("week_pattern").get<std::string>()
                                : WeekPattern::typeToString(pattern.type);
        if (pname != "all" && pname != "odd" && pname != "even") {
            throw MCPError("周次模式为 all/odd/even；custom 必须提供 custom_weeks。");
        }
        pattern = WeekPattern::range(first, last, WeekPattern::typeFromString(pname));
    }

    std::optional<std::string> teacher = original ? original->teacher : std::nullopt;
    if (arguments.contains("teacher")) {
        if (arguments.at("teacher").is_null() ||
            (arguments.at("teacher").is_string() && arguments.at("teacher").get<std::string>().empty())) {
            teacher = std::string("");
        } else {
            teacher = nullableStringField("teacher", arguments, teacher);
        }
    }

    CourseSchedule sched;
    sched.id = original ? original->id : generateUuid();
    sched.courseId = courseId;
    sched.dayOfWeek = day;
    sched.startSection = start;
    sched.endSection = end;
    sched.classroom = nullableStringField("classroom", arguments, original ? original->classroom : std::nullopt);
    sched.teacher = teacher;
    sched.weekPattern = pattern;
    sched.customStartTime = customStart;
    sched.customEndTime = customEnd;
    return sched;
}

[[maybe_unused]] CalendarEvent buildCalendarDraft(const std::optional<CalendarEvent>& original,
                                 const nlohmann::json& arguments,
                                 const DatabasePayload& payload) {
    const Semester& semester = resolveSemester(original ? original->semesterId : std::nullopt, payload);
    CalendarEvent event;
    if (original) {
        event = *original;
    } else {
        event.semesterId = semester.id;
    }
    event.frequency = CalendarEventProjector::normalizedFrequency(event.frequency);

    const char* titleKey = original ? "new_title" : "title";
    if (arguments.contains(titleKey) && arguments.at(titleKey).is_string()) {
        event.title = trimAscii(arguments.at(titleKey).get<std::string>());
    }
    if (event.title.empty()) throw MCPError("日程标题不能为空。");

    std::string oldDate = event.startDate.value_or(
        event.startTime.substr(0, std::min<size_t>(10, event.startTime.size())));
    std::string oldEndDate = event.endDate.value_or(
        event.endTime.substr(0, std::min<size_t>(10, event.endTime.size())));

    std::string startDate = (arguments.contains("date") && arguments.at("date").is_string())
                                ? arguments.at("date").get<std::string>()
                                : oldDate;
    validateDateIso(startDate);

    auto endDate = nullableStringField(
        "end_date", arguments,
        (event.frequency.value_or("none") == "none" && original) ? std::optional<std::string>(oldEndDate) : event.endDate);
    if (arguments.contains("date") && !arguments.contains("end_date") && event.frequency.value_or("none") == "none") {
        auto dFirst = parseIsoDate(oldDate);
        auto dLast = parseIsoDate(oldEndDate);
        auto dNew = parseIsoDate(startDate);
        if (dFirst && dLast && dNew) {
            int span = std::max(0, static_cast<int>((*dLast - *dFirst).count()));
            endDate = formatIsoDate(addDays(*dNew, span));
        }
    }

    if (arguments.contains("is_all_day") && arguments.at("is_all_day").is_boolean()) {
        event.isAllDay = arguments.at("is_all_day").get<bool>();
    }
    if (arguments.contains("time_mode") && arguments.at("time_mode").is_string()) {
        std::string mode = arguments.at("time_mode").get<std::string>();
        if (mode != "sections" && mode != "time") throw MCPError("time_mode 必须为 sections 或 time。");
        event.timeMode = mode;
    }
    if (!arguments.contains("time_mode") && (arguments.contains("start_section") || arguments.contains("end_section"))) {
        event.timeMode = "sections";
    }
    if (!arguments.contains("time_mode") && (arguments.contains("start_time") || arguments.contains("end_time"))) {
        event.timeMode = "time";
    }

    std::string start = (arguments.contains("start_time") && arguments.at("start_time").is_string())
                            ? arguments.at("start_time").get<std::string>()
                            : clockFromIsoOrHHMM(event.startTime, "09:00");
    std::string end = (arguments.contains("end_time") && arguments.at("end_time").is_string())
                          ? arguments.at("end_time").get<std::string>()
                          : clockFromIsoOrHHMM(event.endTime, "10:00");

    if (event.isAllDay) {
        start = "00:00";
        end = "23:59";
    } else if (event.timeMode.value_or("") == "sections") {
        int s = intFieldInRange("start_section", arguments, event.startSection.value_or(1), 1, 1000);
        int e = intFieldInRange("end_section", arguments, event.endSection.value_or(s), s, 1000);
        auto firstSec = semester.sectionTime(s);
        auto lastSec = semester.sectionTime(e);
        if (!firstSec || !lastSec) throw MCPError("节次不存在。");
        event.startSection = s;
        event.endSection = e;
        start = firstSec->startTime;
        end = lastSec->endTime;
    } else {
        event.startSection = std::nullopt;
        event.endSection = std::nullopt;
    }
    validateTimeHHMM(start);
    validateTimeHHMM(end);

    applyRecurrenceFields(arguments, event.frequency, event.customDaysOfWeek, event.customWeeks,
                          event.endRepeatType, event.endRepeatUntil, event.endRepeatCount,
                          startDate, semester);

    if (arguments.contains("frequency") && event.frequency.value_or("none") != "none" && !arguments.contains("end_date")) {
        endDate = std::nullopt;
    }
    if (event.frequency.value_or("none") == "none" && !endDate.has_value()) {
        endDate = startDate;
    }
    if (endDate) {
        validateDateIso(*endDate);
        if (*endDate < startDate) throw MCPError("结束日期早于开始日期。");
    }
    std::string timeEndDate = (event.frequency.value_or("none") == "none") ? endDate.value_or(startDate) : startDate;
    if (!event.isAllDay && (timeEndDate + "T" + end) <= (startDate + "T" + start)) {
        throw MCPError("结束时间必须晚于开始时间。");
    }

    event.startDate = startDate;
    event.endDate = endDate;
    event.startTime = startDate + "T" + start + ":00";
    event.endTime = timeEndDate + "T" + end + ":00";
    event.location = nullableStringField("location", arguments, event.location);
    event.description = nullableStringField("notes", arguments, event.description);
    if (arguments.contains("color") && arguments.at("color").is_string()) {
        event.color = resolveColorHex(arguments.at("color").get<std::string>());
    }
    if (arguments.contains("alert_minutes_before")) {
        if (arguments.at("alert_minutes_before").is_null()) {
            event.setAlertMinutesBefore(std::nullopt);
        } else {
            event.setAlertMinutesBefore(
                intFieldInRange("alert_minutes_before", arguments, event.alertMinutesBefore.value_or(15), 0, 10080));
        }
    }
    event.intervalWeeks = intFieldInRange("interval_weeks", arguments, event.intervalWeeks.value_or(1), 1, 52);
    return event;
}

} // namespace

} // namespace classflow::mcp
