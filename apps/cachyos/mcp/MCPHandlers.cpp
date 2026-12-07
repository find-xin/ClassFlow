#include "mcp/MCPHandlers.h"
#include "mcp/MCPValidation.h"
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
size_t uniqueIndex(const std::vector<T>& values, const std::string& rawQuery, IdFn getId, TitleFn getTitle) {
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

Semester resolveSemester(const std::optional<std::string>& semId, const DatabasePayload& payload) {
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

int currentWeekForSemester(const Semester& sem) {
    WeekCalculator calc(sem.timeZone);
    auto [today, _] = localDateAndMinutes(std::chrono::system_clock::now(), sem.timeZone);
    auto todayDays = parseIsoDate(today);
    if (!todayDays) return 1;
    int w = calc.weekIndex(*todayDays, sem.startDate);
    return std::max(1, std::min(sem.totalWeeks, w));
}

std::string clockFromIsoOrHHMM(const std::string& val, const std::string& fallback) {
    if (val.size() >= 16) return val.substr(11, 5);
    if (val.size() == 5) return val;
    return fallback;
}

void removeScheduleData(const std::string& scheduleId, DatabasePayload& payload) {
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

void removeEventExceptions(const std::string& eventId, DatabasePayload& payload) {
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

CourseSchedule buildCourseScheduleDraft(const std::optional<CourseSchedule>& original,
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

CalendarEvent buildCalendarDraft(const std::optional<CalendarEvent>& original,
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

MCPHandlers::MCPHandlers(LocalDatabase database, bool enablesAppIntegration, Hooks hooks)
    : database_(std::move(database)),
      enablesAppIntegration_(enablesAppIntegration),
      hooks_(std::move(hooks)),
      previewMu_(std::make_shared<std::mutex>()),
      pendingPreview_(std::make_shared<std::optional<PendingPreview>>()) {}

void MCPHandlers::saveAndNotify(const DatabasePayload& payload) const {
    database_.save(payload);
    if (hooks_.onDatabaseChanged) {
        hooks_.onDatabaseChanged(payload);
    }
}

std::string MCPHandlers::invoke(const std::string& toolName, const nlohmann::json& arguments) {
    validateToolArguments(toolName, arguments);
    database_.validateForAutomation();

    if (toolName == "get_status") return getStatus().dump(2);
    if (toolName == "query_timetable") {
        std::optional<int> w;
        std::optional<int> d;
        if (arguments.contains("week") && arguments.at("week").is_number_integer()) w = arguments.at("week").get<int>();
        if (arguments.contains("day_of_week") && arguments.at("day_of_week").is_number_integer()) d = arguments.at("day_of_week").get<int>();
        return queryTimetable(w, d).dump(2);
    }
    if (toolName == "list_courses") return listCourses().dump(2);
    if (toolName == "list_calendar_events") {
        std::optional<std::string> date;
        if (arguments.contains("date") && arguments.at("date").is_string()) date = arguments.at("date").get<std::string>();
        return listCalendarEvents(date).dump(2);
    }
    if (toolName == "list_tasks") {
        std::optional<std::string> filter;
        if (arguments.contains("filter") && arguments.at("filter").is_string()) filter = arguments.at("filter").get<std::string>();
        return listTasks(filter).dump(2);
    }
    if (toolName == "get_focus_statistics") return getFocusStatistics().dump(2);
    if (toolName == "get_editing_context") return getEditingContext(arguments);
    if (toolName == "add_course") return addCourse(arguments);
    if (toolName == "update_course") return updateCourse(arguments);
    if (toolName == "delete_course") return deleteCourse(arguments);
    if (toolName == "manage_course_schedule") return manageCourseSchedule(arguments);
    if (toolName == "add_calendar_event") return addCalendarEvent(arguments);
    if (toolName == "update_calendar_event") return updateCalendarEvent(arguments);
    if (toolName == "delete_calendar_event") return deleteCalendarEvent(arguments);
    if (toolName == "import_calendar_events") return importCalendarEvents(arguments);
    if (toolName == "preview_calendar_cancellation_cleanup") return previewCalendarCancellationCleanup(arguments);
    if (toolName == "apply_calendar_cancellation_cleanup") return applyCalendarCancellationCleanup(arguments);
    if (toolName == "add_task") return addTask(arguments);
    if (toolName == "update_task") return updateTask(arguments);
    if (toolName == "complete_task") return completeTask(arguments);
    if (toolName == "delete_task") return deleteTask(arguments);
    if (toolName == "start_focus_timer") return startFocusTimer(arguments);
    if (toolName == "pause_focus_timer") return pauseFocusTimer(false);
    if (toolName == "resume_focus_timer") return pauseFocusTimer(true);
    if (toolName == "stop_focus_timer") return stopFocusTimer();
    if (toolName == "reset_focus_timer") return resetFocusTimer();
    if (toolName == "batch_edit_items") return batchEditItems(arguments);
    if (toolName == "trigger_cloud_sync") return triggerCloudSync();
    if (toolName == "switch_semester_or_week") return switchSemesterOrWeek(arguments);
    if (toolName == "open_app") return openApp(arguments);

    throw MCPError("Unknown tool name: " + toolName);
}

nlohmann::json MCPHandlers::getStatus() {
    auto payload = database_.loadForAutomation();
    const Semester* currentSem = nullptr;
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) {
            currentSem = &s;
            break;
        }
    }
    if (!currentSem && !payload.semesters.empty()) currentSem = &payload.semesters.front();

    int currentWeek = currentSem ? currentWeekForSemester(*currentSem) : 1;
    std::string tz = currentSem ? currentSem->timeZone : "Asia/Shanghai";
    auto now = std::chrono::system_clock::now();
    auto todayStr = localDateString(now, tz);
    int dayOfWeek = 1;
    if (auto d = parseIsoDate(todayStr)) dayOfWeek = isoDayOfWeek(*d);

    static const char* kDayNames[] = {"周一", "周二", "周三", "周四", "周五", "周六", "周日"};
    int pendingTasks = 0;
    for (const auto& t : payload.pomodoroTasks) {
        if (!t.isCompleted) ++pendingTasks;
    }

    nlohmann::json semObj = {
        {"id", currentSem ? currentSem->id : ""},
        {"name", currentSem ? currentSem->name : "未配置学期"},
        {"start_date", currentSem ? currentSem->startDate : ""},
        {"total_weeks", currentSem ? currentSem->totalWeeks : 16},
        {"current_week", currentWeek},
    };

    nlohmann::json activeTitle = nullptr;
    if (payload.focusSession) activeTitle = payload.focusSession->title;

    return {
        {"current_semester", semObj},
        {"today", {
            {"date", todayStr},
            {"day_of_week", dayOfWeek},
            {"day_name", kDayNames[dayOfWeek - 1]},
        }},
        {"counts", {
            {"courses", payload.courses.size()},
            {"calendar_events", payload.calendarEvents.size()},
            {"tasks_total", payload.pomodoroTasks.size()},
            {"tasks_in_progress", pendingTasks},
            {"focus_records", payload.pomodoroRecords.size()},
        }},
        {"active_focus_task", activeTitle},
        {"focus_running", payload.focusSession.has_value() && !payload.focusSession->pausedAt.has_value()},
        {"focus_elapsed_seconds", payload.focusSession ? payload.focusSession->elapsedSeconds(now) : 0},
        {"cloud_sync_provider", "byoc"},
    };
}

nlohmann::json MCPHandlers::queryTimetable(std::optional<int> week, std::optional<int> dayOfWeek) {
    auto payload = database_.loadForAutomation();
    const Semester* semester = nullptr;
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) { semester = &s; break; }
    }
    if (!semester && !payload.semesters.empty()) semester = &payload.semesters.front();
    if (!semester) return {{"error", "当前没有找到激活的学期课表。"}};

    int currentWeek = currentWeekForSemester(*semester);
    int targetWeek = week.value_or(currentWeek);
    if (targetWeek < 1 || targetWeek > semester->totalWeeks) {
        return {{"error", "查询周次超出学期范围（1.." + std::to_string(semester->totalWeeks) + " 周）。"}};
    }

    std::vector<Course> semCourses;
    for (const auto& c : payload.courses) {
        if (equalsIgnoreCase(c.semesterId, semester->id)) semCourses.push_back(c);
    }

    std::string firstSemId = payload.semesters.empty() ? "" : payload.semesters.front().id;
    std::vector<CalendarEvent> semEvents;
    for (const auto& ev : payload.calendarEvents) {
        if ((ev.semesterId && equalsIgnoreCase(*ev.semesterId, semester->id)) ||
            (!ev.semesterId && equalsIgnoreCase(semester->id, firstSemId))) {
            semEvents.push_back(ev);
        }
    }

    TimelineEngine engine(semester->timeZone);
    auto items = engine.generateOccurrences(*semester, semCourses, payload.exceptions, targetWeek, currentWeek, true);
    CalendarEventProjector projector(semester->timeZone);
    auto evItems = projector.project(semEvents, *semester, targetWeek, payload.exceptions);
    items.insert(items.end(), std::make_move_iterator(evItems.begin()), std::make_move_iterator(evItems.end()));

    if (dayOfWeek.has_value()) {
        items.erase(std::remove_if(items.begin(), items.end(),
                                   [&](const TimelineItem& item) { return item.dayOfWeek != *dayOfWeek; }),
                    items.end());
    }

    std::sort(items.begin(), items.end(), [](const TimelineItem& a, const TimelineItem& b) {
        if (a.dayOfWeek != b.dayOfWeek) return a.dayOfWeek < b.dayOfWeek;
        return a.startSection < b.startSection;
    });

    static const char* kDayNames[] = {"周一", "周二", "周三", "周四", "周五", "周六", "周日"};
    nlohmann::json formatted = nlohmann::json::array();
    for (const auto& occ : items) {
        nlohmann::json d{
            {"id", occ.id},
            {"title", occ.title},
            {"day_of_week", occ.dayOfWeek},
            {"day_name", (occ.dayOfWeek >= 1 && occ.dayOfWeek <= 7) ? kDayNames[occ.dayOfWeek - 1]
                                                                    : ("周" + std::to_string(occ.dayOfWeek))},
            {"date", occ.date},
            {"start_section", occ.startSection},
            {"end_section", occ.endSection},
            {"start_time", occ.startTime.value_or("08:00")},
            {"end_time", occ.endTime.value_or("09:35")},
            {"is_current_week", occ.isCurrentWeek},
            {"color", occ.color},
            {"has_conflict", occ.hasConflict},
            {"type", occ.calendarEventId ? "calendar_event" : "course"},
        };
        if (occ.location && !occ.location->empty()) d["location"] = *occ.location;
        if (occ.teacher && !occ.teacher->empty()) d["teacher"] = *occ.teacher;
        if (occ.notes && !occ.notes->empty()) d["notes"] = *occ.notes;
        if (occ.credit) d["credit"] = *occ.credit;
        formatted.push_back(std::move(d));
    }

    return {
        {"semester_name", semester->name},
        {"week", targetWeek},
        {"is_current_week", targetWeek == currentWeek},
        {"total_items", formatted.size()},
        {"items", formatted},
    };
}

nlohmann::json MCPHandlers::listCourses() {
    auto payload = database_.loadForAutomation();
    const Semester* semester = nullptr;
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) { semester = &s; break; }
    }
    if (!semester && !payload.semesters.empty()) semester = &payload.semesters.front();

    nlohmann::json out = nlohmann::json::array();
    for (const auto& c : payload.courses) {
        if (semester && !equalsIgnoreCase(c.semesterId, semester->id)) continue;
        nlohmann::json scheds = nlohmann::json::array();
        for (const auto& s : c.schedules) {
            scheds.push_back({
                {"id", s.id},
                {"day_of_week", s.dayOfWeek},
                {"sections", std::to_string(s.startSection) + "-" + std::to_string(s.endSection)},
                {"classroom", s.classroom.value_or("")},
                {"weeks", s.weekPattern.summary()},
            });
        }
        out.push_back({
            {"id", c.id},
            {"name", c.name},
            {"teacher", c.teacher.value_or("")},
            {"credit", c.credit ? nlohmann::json(*c.credit) : nlohmann::json(nullptr)},
            {"color", c.color},
            {"notes", c.notes.value_or("")},
            {"schedules_count", c.schedules.size()},
            {"schedules", scheds},
        });
    }
    return out;
}

nlohmann::json MCPHandlers::listCalendarEvents(const std::optional<std::string>& date) {
    auto payload = database_.loadForAutomation();
    std::vector<CalendarEvent> events = payload.calendarEvents;
    std::map<std::string, TimelineItem> instances;

    if (date && !date->empty()) {
        std::vector<CalendarEvent> filtered;
        for (const auto& ev : events) {
            const Semester* sem = nullptr;
            if (ev.semesterId) {
                for (const auto& s : payload.semesters) {
                    if (equalsIgnoreCase(s.id, *ev.semesterId)) { sem = &s; break; }
                }
            }
            if (!sem) {
                for (const auto& s : payload.semesters) {
                    if (s.isCurrent) { sem = &s; break; }
                }
            }
            if (!sem && !payload.semesters.empty()) sem = &payload.semesters.front();
            if (!sem) continue;

            WeekCalculator calc(sem->timeZone);
            auto w = calc.weekIndex(*date, sem->startDate);
            if (!w) continue;
            CalendarEventProjector projector(sem->timeZone);
            auto proj = projector.project(ev, *sem, *w, payload.exceptions);
            for (const auto& item : proj) {
                if (item.date == *date && item.status != TimelineItem::OccurrenceStatus::Cancelled) {
                    instances[toLowerAscii(ev.id)] = item;
                    filtered.push_back(ev);
                    break;
                }
            }
        }
        events = std::move(filtered);
    }

    nlohmann::json out = nlohmann::json::array();
    for (const auto& ev : events) {
        std::string evDate = ev.startDate.value_or(
            ev.startTime.substr(0, std::min<size_t>(10, ev.startTime.size())));
        auto instIt = instances.find(toLowerAscii(ev.id));
        if (instIt != instances.end()) evDate = instIt->second.date;

        out.push_back({
            {"id", ev.id},
            {"title", ev.title},
            {"date", evDate},
            {"start_time", ev.startTime},
            {"end_time", ev.endTime},
            {"is_all_day", ev.isAllDay},
            {"location", ev.location.value_or("")},
            {"frequency", ev.frequency.value_or("none")},
            {"color", ev.color},
            {"notes", ev.description.value_or("")},
            {"alert_minutes_before", ev.alertMinutesBefore ? nlohmann::json(*ev.alertMinutesBefore) : nlohmann::json(nullptr)},
            {"excluded_dates", ev.excludedDates},
        });
    }
    return out;
}

nlohmann::json MCPHandlers::listTasks(const std::optional<std::string>& filter) {
    auto payload = database_.loadForAutomation();
    std::string normFilter = filter ? toLowerAscii(*filter) : "in_progress";
    std::vector<PomodoroTask> tasks;

    for (const auto& t : payload.pomodoroTasks) {
        if (normFilter == "pending" || normFilter == "in_progress" || normFilter == "进行中") {
            if (!t.isCompleted) tasks.push_back(t);
        } else if (normFilter == "completed" || normFilter == "已完成") {
            if (t.isCompleted) tasks.push_back(t);
        } else {
            tasks.push_back(t);
        }
    }

    std::sort(tasks.begin(), tasks.end(), [](const PomodoroTask& a, const PomodoroTask& b) {
        if (a.isCompleted != b.isCompleted) return !a.isCompleted;
        return taskPriorityToString(a.priority) < taskPriorityToString(b.priority);
    });

    nlohmann::json out = nlohmann::json::array();
    for (const auto& t : tasks) {
        out.push_back({
            {"id", t.id},
            {"title", t.title},
            {"is_completed", t.isCompleted},
            {"estimated_pomodoros", t.estimatedPomodoros},
            {"completed_pomodoros", t.completedPomodoros},
            {"priority", taskPriorityToString(t.priority)},
            {"due_date", t.dueDate.value_or("")},
            {"notes", t.notes.value_or("")},
            {"total_focus_minutes", t.totalFocusMinutes},
            {"created_at", formatIsoTimestampUtc(t.createdAt)},
        });
    }
    return out;
}

nlohmann::json MCPHandlers::getFocusStatistics() {
    auto payload = database_.loadForAutomation();
    auto now = std::chrono::system_clock::now();
    std::string tz = payload.semesters.empty() ? "Asia/Shanghai" : payload.semesters.front().timeZone;
    std::string today = localDateString(now, tz);
    auto todayDays = parseIsoDate(today);
    int todayWd = todayDays ? isoDayOfWeek(*todayDays) : 1;
    auto weekMon = todayDays ? addDays(*todayDays, -(todayWd - 1)) : std::chrono::sys_days{};
    std::string weekStartStr = todayDays ? formatIsoDate(weekMon) : today;
    std::string weekEndStr = todayDays ? formatIsoDate(addDays(weekMon, 6)) : today;

    int todayMinutes = 0;
    int todayPomos = 0;
    int weekMinutes = 0;
    nlohmann::json todayRecs = nlohmann::json::array();

    for (const auto& r : payload.pomodoroRecords) {
        auto [recDate, recMin] = localDateAndMinutes(r.completedAt, tz);
        if (recDate == today) {
            todayMinutes += r.durationMinutes;
            if (r.focusMode == FocusMode::Pomodoro) todayPomos += r.durationMinutes / 25;
            todayRecs.push_back({
                {"duration", r.durationMinutes},
                {"notes", r.taskTitle},
                {"time", formatClockMinutes(recMin)},
            });
        }
        if (recDate >= weekStartStr && recDate <= weekEndStr) {
            weekMinutes += r.durationMinutes;
        }
    }

    return {
        {"today_focus_minutes", todayMinutes},
        {"today_completed_pomodoros", todayPomos},
        {"week_focus_minutes", weekMinutes},
        {"total_records_count", payload.pomodoroRecords.size()},
        {"today_records", todayRecs},
    };
}

std::vector<std::string> MCPHandlers::selectedIds(const nlohmann::json& selection, const DatabasePayload& payload) const {
    static const std::set<std::string> kAllowed = {
        "kind", "all", "ids", "title_contains", "date_from", "date_to", "semester_id", "course_id", "is_completed"
    };
    if (!selection.is_object() || !selection.contains("kind") || !selection.at("kind").is_string()) {
        throw MCPError("selection.kind 必须为 events/courses/tasks，且不得含未知字段。");
    }
    std::set<std::string> filters;
    for (auto& [k, _] : selection.items()) {
        if (kAllowed.count(k) == 0) throw MCPError("selection.kind 必须为 events/courses/tasks，且不得含未知字段。");
        if (k != "kind" && k != "all") filters.insert(k);
    }
    std::string kind = selection.at("kind").get<std::string>();
    if (kind != "events" && kind != "courses" && kind != "tasks") {
        throw MCPError("selection.kind 必须为 events/courses/tasks，且不得含未知字段。");
    }
    bool allFlag = selection.contains("all") && selection.at("all").is_boolean() && selection.at("all").get<bool>();
    if (filters.empty() && !allFlag) {
        throw MCPError("请提供筛选条件；选择全部必须显式 all=true。");
    }
    if (selection.contains("all")) {
        if (!selection.at("all").is_boolean() || (allFlag && !filters.empty())) {
            throw MCPError("all=true 不能同时提供筛选条件。");
        }
    }

    std::optional<std::set<std::string>> ids;
    if (selection.contains("ids")) {
        const auto& val = selection.at("ids");
        if (!val.is_array() || val.empty() || val.size() > 5000) {
            throw MCPError("ids 需要 1–5000 个 UUID。");
        }
        std::set<std::string> s;
        for (const auto& item : val) {
            if (!item.is_string() || !isValidUuid(item.get<std::string>())) {
                throw MCPError("ids 含无效 UUID。");
            }
            s.insert(toLowerAscii(item.get<std::string>()));
        }
        ids = std::move(s);
    }

    auto optNonEmptyStr = [&](const char* k) -> std::optional<std::string> {
        if (!selection.contains(k)) return std::nullopt;
        if (!selection.at(k).is_string()) throw MCPError(std::string(k) + " 必须是非空文本。");
        std::string s = selection.at(k).get<std::string>();
        if (trimAscii(s).empty()) throw MCPError(std::string(k) + " 必须是非空文本。");
        return s;
    };

    auto title = optNonEmptyStr("title_contains");
    if (title) *title = toLowerAscii(*title);
    auto from = optNonEmptyStr("date_from");
    auto to = optNonEmptyStr("date_to");
    if (from) validateDateIso(*from);
    if (to) validateDateIso(*to);
    if (from && to && *from > *to) throw MCPError("date_from 不能晚于 date_to。");

    auto optUuid = [&](const char* k) -> std::optional<std::string> {
        auto s = optNonEmptyStr(k);
        if (!s) return std::nullopt;
        if (!isValidUuid(*s)) throw MCPError(std::string(k) + " 必须是 UUID。");
        return s;
    };

    auto semester = optUuid("semester_id");
    auto course = optUuid("course_id");
    std::optional<bool> completed;
    if (selection.contains("is_completed")) {
        if (!selection.at("is_completed").is_boolean()) throw MCPError("is_completed 必须是布尔值。");
        completed = selection.at("is_completed").get<bool>();
    }

    if (kind != "tasks" && (course.has_value() || completed.has_value())) {
        throw MCPError("course_id / is_completed 仅用于待办筛选。");
    }
    if (kind == "courses" && (from.has_value() || to.has_value())) {
        throw MCPError("课程请按 semester_id 筛选；日期筛选适用于日程开始日期或待办截止/开始日期。");
    }

    auto matches = [&](const std::string& id, const std::string& name,
                       const std::optional<std::string>& sem, const std::optional<std::string>& dateStr) {
        if (ids && ids->count(toLowerAscii(id)) == 0) return false;
        if (title && toLowerAscii(name).find(*title) == std::string::npos) return false;
        if (semester && (!sem || !equalsIgnoreCase(*sem, *semester))) return false;
        if (from || to) {
            if (!dateStr) return false;
            if (from && *dateStr < *from) return false;
            if (to && *dateStr > *to) return false;
        }
        return true;
    };

    std::vector<std::string> result;
    std::set<std::string> existing;
    if (kind == "events") {
        for (const auto& ev : payload.calendarEvents) {
            existing.insert(toLowerAscii(ev.id));
            std::string d = ev.startDate.value_or(ev.startTime.substr(0, std::min<size_t>(10, ev.startTime.size())));
            if (matches(ev.id, ev.title, ev.semesterId, d)) result.push_back(ev.id);
        }
    } else if (kind == "courses") {
        for (const auto& c : payload.courses) {
            existing.insert(toLowerAscii(c.id));
            if (matches(c.id, c.name, c.semesterId, std::nullopt)) result.push_back(c.id);
        }
    } else {
        for (const auto& t : payload.pomodoroTasks) {
            existing.insert(toLowerAscii(t.id));
            std::optional<std::string> d;
            if (t.dueDate && t.dueDate->size() >= 10) d = t.dueDate->substr(0, 10);
            else if (t.startDate && t.startDate->size() >= 10) d = t.startDate->substr(0, 10);
            if (matches(t.id, t.title, t.semesterId, d) &&
                (!course || (t.courseId && equalsIgnoreCase(*t.courseId, *course))) &&
                (!completed || t.isCompleted == *completed)) {
                result.push_back(t.id);
            }
        }
    }

    if (ids) {
        for (const auto& reqId : *ids) {
            if (existing.count(reqId) == 0) {
                throw MCPError("ids 中有项目不存在于指定领域，整批未执行。");
            }
        }
    }
    if (result.size() > 5000) {
        throw MCPError("匹配超过 5000 项，请按日期或学期缩小范围。");
    }
    return result;
}

std::string MCPHandlers::getEditingContext(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    nlohmann::json totals{
        {"semesters", payload.semesters.size()},
        {"courses", payload.courses.size()},
        {"events", payload.calendarEvents.size()},
        {"tasks", payload.pomodoroTasks.size()},
        {"exceptions", payload.exceptions.size()},
    };

    std::string kind = (arguments.contains("kind") && arguments.at("kind").is_string())
                           ? arguments.at("kind").get<std::string>()
                           : "all";
    if (arguments.contains("selection") && arguments.at("selection").is_object()) {
        const auto& sel = arguments.at("selection");
        if (!sel.contains("kind") || !sel.at("kind").is_string() || sel.at("kind").get<std::string>() != kind) {
            throw MCPError("selection.kind 必须与 kind 一致。");
        }
        auto ids = selectedIds(sel, payload);
        std::set<std::string> idSet;
        for (const auto& id : ids) idSet.insert(toLowerAscii(id));
        if (kind == "events") {
            payload.calendarEvents.erase(
                std::remove_if(payload.calendarEvents.begin(), payload.calendarEvents.end(),
                               [&](const CalendarEvent& e) { return idSet.count(toLowerAscii(e.id)) == 0; }),
                payload.calendarEvents.end());
        } else if (kind == "courses") {
            payload.courses.erase(
                std::remove_if(payload.courses.begin(), payload.courses.end(),
                               [&](const Course& c) { return idSet.count(toLowerAscii(c.id)) == 0; }),
                payload.courses.end());
        } else if (kind == "tasks") {
            payload.pomodoroTasks.erase(
                std::remove_if(payload.pomodoroTasks.begin(), payload.pomodoroTasks.end(),
                               [&](const PomodoroTask& t) { return idSet.count(toLowerAscii(t.id)) == 0; }),
                payload.pomodoroTasks.end());
        }
    }

    int offset = intFieldInRange("offset", arguments, 0, 0, 1000000);
    int limit = intFieldInRange("limit", arguments, 50, 1, 1000);

    auto sliceVec = [&](const auto& vec, const std::string& name) {
        nlohmann::json arr = nlohmann::json::array();
        if (kind != "all" && kind != name) return arr;
        size_t start = std::min(vec.size(), static_cast<size_t>(offset));
        size_t end = std::min(vec.size(), start + static_cast<size_t>(limit));
        for (size_t i = start; i < end; ++i) arr.push_back(vec[i]);
        return arr;
    };

    nlohmann::json ctx{
        {"semesters", sliceVec(payload.semesters, "semesters")},
        {"courses", sliceVec(payload.courses, "courses")},
        {"events", sliceVec(payload.calendarEvents, "events")},
        {"tasks", sliceVec(payload.pomodoroTasks, "tasks")},
        {"exceptions", sliceVec(payload.exceptions, "exceptions")},
        {"focusSession", payload.focusSession ? nlohmann::json(*payload.focusSession) : nlohmann::json(nullptr)},
        {"totals", totals},
        {"matching_totals", {
            {"semesters", payload.semesters.size()},
            {"courses", payload.courses.size()},
            {"events", payload.calendarEvents.size()},
            {"tasks", payload.pomodoroTasks.size()},
            {"exceptions", payload.exceptions.size()},
        }},
        {"offset", offset},
        {"limit", limit},
    };
    return ctx.dump();
}

std::string MCPHandlers::addCourse(const nlohmann::json& arguments) {
    return editCourse(arguments, true);
}

std::string MCPHandlers::updateCourse(const nlohmann::json& arguments) {
    return editCourse(arguments, false);
}

std::string MCPHandlers::editCourse(const nlohmann::json& arguments, bool creating) {
    auto payload = database_.loadForAutomation();

    std::optional<size_t> index;
    if (creating) {
        std::string curSemId = resolveSemester(std::nullopt, payload).id;
        std::string reqName = (arguments.contains("name") && arguments.at("name").is_string())
                                  ? arguments.at("name").get<std::string>()
                                  : "";
        std::vector<size_t> matches;
        for (size_t i = 0; i < payload.courses.size(); ++i) {
            if (payload.courses[i].name == reqName && equalsIgnoreCase(payload.courses[i].semesterId, curSemId)) {
                matches.push_back(i);
            }
        }
        if (matches.size() > 1) throw MCPError("同名课程不唯一，请使用 update_course 和 course_id。");
        if (!matches.empty()) index = matches.front();
    } else {
        std::string query = (arguments.contains("course_id") && arguments.at("course_id").is_string())
                                ? arguments.at("course_id").get<std::string>()
                                : ((arguments.contains("name") && arguments.at("name").is_string())
                                       ? arguments.at("name").get<std::string>()
                                       : "");
        index = uniqueIndex(payload.courses, query,
                            [](const Course& c) { return c.id; },
                            [](const Course& c) { return c.name; });
    }

    const Semester& semester = resolveSemester(
        index ? std::optional<std::string>(payload.courses[*index].semesterId) : std::nullopt, payload);

    Course course;
    if (index) {
        course = payload.courses[*index];
    } else {
        course.semesterId = semester.id;
    }

    const char* nameKey = creating ? "name" : "new_name";
    if (arguments.contains(nameKey) && arguments.at(nameKey).is_string()) {
        course.name = trimAscii(arguments.at(nameKey).get<std::string>());
    }
    if (course.name.empty()) throw MCPError("课程名称不能为空。");

    course.notes = nullableStringField("notes", arguments, course.notes);
    if (arguments.contains("credit")) {
        const auto& cred = arguments.at("credit");
        if (cred.is_null()) {
            course.credit = std::nullopt;
        } else if (!cred.is_boolean() && cred.is_number() && cred.get<double>() >= 0.0) {
            course.credit = cred.get<double>();
        } else {
            throw MCPError("学分必须是非负数字或 null。");
        }
    }
    if (arguments.contains("color") && arguments.at("color").is_string()) {
        course.color = resolveColorHex(arguments.at("color").get<std::string>());
    }

    if (arguments.contains("schedules") && arguments.at("schedules").is_array()) {
        const auto& rows = arguments.at("schedules");
        if (rows.size() > 100) throw MCPError("一门课最多提交 100 个时段。");
        std::vector<CourseSchedule> schedules;
        std::set<std::string> ids;
        for (const auto& row : rows) {
            std::optional<CourseSchedule> prior;
            if (row.contains("schedule_id") && row.at("schedule_id").is_string()) {
                std::string sid = row.at("schedule_id").get<std::string>();
                for (const auto& existing : course.schedules) {
                    if (equalsIgnoreCase(existing.id, sid)) { prior = existing; break; }
                }
                if (!prior) throw MCPError("时段 UUID 不属于这门课。");
            }
            auto sched = buildCourseScheduleDraft(prior, row, course.id, semester);
            std::string lowerId = toLowerAscii(sched.id);
            if (!ids.insert(lowerId).second) throw MCPError("不能重复提交同一时段 UUID。");
            schedules.push_back(std::move(sched));
        }

        if (creating && index) {
            for (const auto& existing : course.schedules) {
                if (ids.count(toLowerAscii(existing.id)) > 0) {
                    throw MCPError("追加时段不能重复现有 schedule_id；请使用 update_course。");
                }
            }
            course.schedules.insert(course.schedules.end(),
                                    std::make_move_iterator(schedules.begin()),
                                    std::make_move_iterator(schedules.end()));
        } else {
            for (const auto& existing : course.schedules) {
                if (ids.count(toLowerAscii(existing.id)) == 0) {
                    removeScheduleData(existing.id, payload);
                }
            }
            course.schedules = std::move(schedules);
        }
    } else if (creating) {
        course.schedules.push_back(buildCourseScheduleDraft(std::nullopt, arguments, course.id, semester));
    } else {
        static const std::vector<const char*> kSchedFields = {
            "day_of_week", "start_section", "end_section", "time_mode",
            "custom_start_time", "custom_end_time", "start_week", "end_week",
            "week_pattern", "custom_weeks", "teacher", "classroom"
        };
        bool anySchedField = std::any_of(kSchedFields.begin(), kSchedFields.end(),
                                         [&](const char* f) { return arguments.contains(f); });
        if (anySchedField) {
            if (arguments.contains("schedule_id") && arguments.at("schedule_id").is_string()) {
                std::string sid = arguments.at("schedule_id").get<std::string>();
                bool found = false;
                for (auto& sched : course.schedules) {
                    if (equalsIgnoreCase(sched.id, sid)) {
                        sched = buildCourseScheduleDraft(sched, arguments, course.id, semester);
                        found = true;
                        break;
                    }
                }
                if (!found) throw MCPError("未找到此课程的时段 UUID。");
            } else {
                bool hasTemporal = std::any_of(kSchedFields.begin(), kSchedFields.end(), [&](const char* f) {
                    return std::string(f) != "teacher" && std::string(f) != "classroom" && arguments.contains(f);
                });
                if (course.schedules.size() != 1 && hasTemporal) {
                    throw MCPError("多个时段时，必须指定 schedule_id 或完整 schedules。");
                }
                for (auto& sched : course.schedules) {
                    sched = buildCourseScheduleDraft(sched, arguments, course.id, semester);
                }
            }
        }
    }

    if (arguments.contains("teacher") && !arguments.contains("schedule_id")) {
        course.teacher = nullableStringField("teacher", arguments, course.teacher);
    }

    if (index) {
        payload.courses[*index] = course;
    } else {
        payload.courses.push_back(course);
    }
    saveAndNotify(payload);

    std::vector<std::string> schedIds;
    for (const auto& s : course.schedules) schedIds.push_back(s.id);

    return nlohmann::json({
        {"course_id", course.id},
        {"name", course.name},
        {"message", "已成功更新课程"},
        {"schedule_ids", schedIds},
        {"updated", true},
    }).dump();
}

std::string MCPHandlers::deleteCourse(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    std::string query;
    for (const char* k : {"course_id", "name", "id"}) {
        if (arguments.contains(k) && arguments.at(k).is_string()) {
            query = arguments.at(k).get<std::string>();
            break;
        }
    }
    size_t idx = uniqueIndex(payload.courses, query,
                             [](const Course& c) { return c.id; },
                             [](const Course& c) { return c.name; });
    Course course = payload.courses[idx];
    EditingScope scope = parseEditingScope(arguments);

    if (scope == EditingScope::All && arguments.contains("schedule_id") && arguments.at("schedule_id").is_string()) {
        std::string sid = arguments.at("schedule_id").get<std::string>();
        auto it = std::find_if(course.schedules.begin(), course.schedules.end(),
                               [&](const CourseSchedule& s) { return equalsIgnoreCase(s.id, sid); });
        if (it == course.schedules.end()) throw MCPError("时段不属于此课程。");
        std::string removedId = it->id;
        course.schedules.erase(it);
        removeScheduleData(removedId, payload);
        payload.courses[idx] = course;
    } else if (scope == EditingScope::All) {
        for (const auto& slot : course.schedules) removeScheduleData(slot.id, payload);
        payload.courses.erase(payload.courses.begin() + static_cast<ptrdiff_t>(idx));
        payload.tombstones.push_back({course.id, "course"});
    } else {
        const Semester& semester = resolveSemester(course.semesterId, payload);
        WeekCalculator calc(semester.timeZone);
        std::string date;
        if (arguments.contains("occurrence_date") && arguments.at("occurrence_date").is_string()) {
            date = arguments.at("occurrence_date").get<std::string>();
        } else if (arguments.contains("date") && arguments.at("date").is_string()) {
            date = arguments.at("date").get<std::string>();
        } else {
            date = localDateString(std::chrono::system_clock::now(), semester.timeZone);
        }
        validateDateIso(date);

        int week = (arguments.contains("week") && arguments.at("week").is_number_integer())
                       ? arguments.at("week").get<int>()
                       : calc.weekIndex(date, semester.startDate).value_or(0);
        if (week < 1 || week > semester.totalWeeks) throw MCPError("周次超出学期。");

        std::optional<std::string> requested;
        if (arguments.contains("schedule_id") && arguments.at("schedule_id").is_string()) {
            requested = arguments.at("schedule_id").get<std::string>();
            bool belongs = std::any_of(course.schedules.begin(), course.schedules.end(),
                                       [&](const CourseSchedule& s) { return equalsIgnoreCase(s.id, *requested); });
            if (!belongs) throw MCPError("时段不属于此课程。");
        }

        std::vector<CourseSchedule> remaining;
        int affected = 0;
        for (auto slot : course.schedules) {
            bool matches = !requested || equalsIgnoreCase(slot.id, *requested);
            if (scope == EditingScope::ThisOnly) {
                if (matches &&
                    calc.dateString(week, slot.dayOfWeek, semester.startDate) == date &&
                    slot.weekPattern.isActive(week, semester.totalWeeks)) {
                    ++affected;
                    for (const auto& ex : payload.exceptions) {
                        if (equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate == date) {
                            payload.tombstones.push_back({ex.id, "exception"});
                        }
                    }
                    payload.exceptions.erase(
                        std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                                       [&](const ScheduleException& ex) {
                                           return equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate == date;
                                       }),
                        payload.exceptions.end());
                    ScheduleException ex;
                    ex.scheduleId = slot.id;
                    ex.originalDate = date;
                    ex.exceptionType = ScheduleException::ExceptionType::Cancel;
                    ex.reason = "单次删除";
                    payload.exceptions.push_back(std::move(ex));
                }
                remaining.push_back(std::move(slot));
            } else if (matches) {
                ++affected;
                std::vector<int> prior;
                for (int w = 1; w < week; ++w) {
                    if (slot.weekPattern.isActive(w, semester.totalWeeks)) prior.push_back(w);
                }
                if (prior.empty()) {
                    removeScheduleData(slot.id, payload);
                } else {
                    slot.weekPattern = WeekPattern::custom(prior);
                    remaining.push_back(slot);
                    std::string cutoff = calc.dateString(week, slot.dayOfWeek, semester.startDate);
                    for (const auto& ex : payload.exceptions) {
                        if (equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate >= cutoff) {
                            payload.tombstones.push_back({ex.id, "exception"});
                        }
                    }
                    payload.exceptions.erase(
                        std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                                       [&](const ScheduleException& ex) {
                                           return equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate >= cutoff;
                                       }),
                        payload.exceptions.end());
                }
            } else {
                remaining.push_back(std::move(slot));
            }
        }
        if (affected == 0) throw MCPError("所选日期没有匹配的有效课时。");
        course.schedules = std::move(remaining);
        payload.courses[idx] = course;
    }

    saveAndNotify(payload);
    std::string scopeStr = scope == EditingScope::ThisOnly
                               ? "thisOnly"
                               : (scope == EditingScope::ThisAndFuture ? "thisAndFuture" : "all");
    return nlohmann::json({
        {"course_id", course.id},
        {"scope", scopeStr},
        {"deleted", true},
        {"message", "已删除课程安排"},
    }).dump();
}

std::string MCPHandlers::manageCourseSchedule(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    std::string query = (arguments.contains("course_id") && arguments.at("course_id").is_string())
                            ? arguments.at("course_id").get<std::string>()
                            : ((arguments.contains("name") && arguments.at("name").is_string())
                                   ? arguments.at("name").get<std::string>()
                                   : "");
    size_t index = uniqueIndex(payload.courses, query,
                               [](const Course& c) { return c.id; },
                               [](const Course& c) { return c.name; });
    Course course = payload.courses[index];
    const Semester& semester = resolveSemester(course.semesterId, payload);
    if (!arguments.contains("action") || !arguments.at("action").is_string()) throw MCPError("缺少 action。");
    std::string action = arguments.at("action").get<std::string>();

    if (action == "add") {
        auto added = buildCourseScheduleDraft(std::nullopt, arguments, course.id, semester);
        course.schedules.push_back(added);
        payload.courses[index] = course;
        saveAndNotify(payload);
        return nlohmann::json({{"course_id", course.id}, {"schedule_id", added.id}}).dump();
    }

    if (!arguments.contains("schedule_id") || !arguments.at("schedule_id").is_string()) {
        throw MCPError("必须提供此课程的 schedule_id。");
    }
    std::string sid = arguments.at("schedule_id").get<std::string>();
    int slotIdx = -1;
    for (int i = 0; i < static_cast<int>(course.schedules.size()); ++i) {
        if (equalsIgnoreCase(course.schedules[static_cast<size_t>(i)].id, sid)) {
            slotIdx = i;
            break;
        }
    }
    if (slotIdx < 0) throw MCPError("必须提供此课程的 schedule_id。");
    CourseSchedule original = course.schedules[static_cast<size_t>(slotIdx)];

    if (action == "update") {
        course.schedules[static_cast<size_t>(slotIdx)] = buildCourseScheduleDraft(original, arguments, course.id, semester);
    } else if (action == "delete") {
        course.schedules.erase(course.schedules.begin() + slotIdx);
        removeScheduleData(original.id, payload);
    } else if (action == "restore" || action == "cancel" || action == "reschedule") {
        EditingScope scope = parseEditingScope(arguments, EditingScope::ThisOnly);
        std::string occurrence = semester.startDate;
        int week = 1;
        if (scope != EditingScope::All || action == "restore") {
            occurrence = (arguments.contains("occurrence_date") && arguments.at("occurrence_date").is_string())
                             ? arguments.at("occurrence_date").get<std::string>()
                             : "";
            validateDateIso(occurrence);
            WeekCalculator calc(semester.timeZone);
            week = calc.weekIndex(occurrence, semester.startDate).value_or(0);
            if (week < 1 || week > semester.totalWeeks ||
                calc.dateString(week, original.dayOfWeek, semester.startDate) != occurrence ||
                !original.weekPattern.isActive(week, semester.totalWeeks)) {
                throw MCPError("该日期不是所选时段的有效课时。");
            }
        }

        if (action == "restore") {
            for (const auto& ex : payload.exceptions) {
                if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence;
                               }),
                payload.exceptions.end());
        } else if (scope == EditingScope::ThisOnly) {
            for (const auto& ex : payload.exceptions) {
                if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence;
                               }),
                payload.exceptions.end());
            if (action == "cancel") {
                ScheduleException ex;
                ex.scheduleId = original.id;
                ex.originalDate = occurrence;
                ex.exceptionType = ScheduleException::ExceptionType::Cancel;
                ex.reason = (arguments.contains("reason") && arguments.at("reason").is_string())
                                ? arguments.at("reason").get<std::string>()
                                : "单次停课";
                payload.exceptions.push_back(std::move(ex));
            } else {
                if (arguments.contains("custom_start_time") || arguments.contains("custom_end_time") || arguments.contains("time_mode")) {
                    throw MCPError("单次调课使用节次；自定义时间请修改时段或拆分后续规则。");
                }
                auto draft = buildCourseScheduleDraft(original, arguments, course.id, semester);
                WeekCalculator calc(semester.timeZone);
                std::string target = (arguments.contains("target_date") && arguments.at("target_date").is_string())
                                         ? arguments.at("target_date").get<std::string>()
                                         : calc.dateString(week, draft.dayOfWeek, semester.startDate);
                validateDateIso(target);
                auto targetDays = parseIsoDate(target);
                int day = targetDays ? isoDayOfWeek(*targetDays) : draft.dayOfWeek;
                bool isRoomOnly = (target == occurrence &&
                                   draft.startSection == original.startSection &&
                                   draft.endSection == original.endSection);

                ScheduleException ex;
                ex.scheduleId = original.id;
                ex.originalDate = occurrence;
                ex.exceptionType = isRoomOnly ? ScheduleException::ExceptionType::RoomChange
                                              : ScheduleException::ExceptionType::Reschedule;
                if (!isRoomOnly) ex.targetDate = target;
                ex.targetDayOfWeek = day;
                ex.targetStartSection = draft.startSection;
                ex.targetEndSection = draft.endSection;
                ex.targetClassroom = arguments.contains("classroom")
                                         ? std::optional<std::string>(draft.classroom.value_or(""))
                                         : draft.classroom;
                ex.reason = (arguments.contains("reason") && arguments.at("reason").is_string())
                                ? arguments.at("reason").get<std::string>()
                                : "单次调课";
                payload.exceptions.push_back(std::move(ex));
            }
        } else {
            std::vector<int> prior;
            std::vector<int> future;
            for (int w = 1; w <= semester.totalWeeks; ++w) {
                if (!original.weekPattern.isActive(w, semester.totalWeeks)) continue;
                if (scope == EditingScope::All || w >= week) future.push_back(w);
                else prior.push_back(w);
            }
            if (future.empty()) throw MCPError("所选范围没有有效课时。");

            if (prior.empty()) {
                course.schedules.erase(course.schedules.begin() + slotIdx);
                removeScheduleData(original.id, payload);
            } else {
                course.schedules[static_cast<size_t>(slotIdx)].weekPattern = WeekPattern::custom(prior);
                for (const auto& ex : payload.exceptions) {
                    if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occurrence) {
                        payload.tombstones.push_back({ex.id, "exception"});
                    }
                }
                payload.exceptions.erase(
                    std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                                   [&](const ScheduleException& ex) {
                                       return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occurrence;
                                   }),
                    payload.exceptions.end());
            }

            if (action == "reschedule") {
                auto draft = buildCourseScheduleDraft(original, arguments, course.id, semester);
                draft.id = prior.empty() ? original.id : generateUuid();
                draft.weekPattern = WeekPattern::custom(future);
                course.schedules.push_back(draft);
                payload.tombstones.erase(
                    std::remove_if(payload.tombstones.begin(), payload.tombstones.end(),
                                   [&](const SyncTombstone& t) {
                                       return equalsIgnoreCase(t.entityId, draft.id) &&
                                              (t.entityType == "schedule" || t.entityType == "courseSchedule");
                                   }),
                    payload.tombstones.end());
            }
        }
    } else {
        throw MCPError("action 必须为 add/update/delete/reschedule/cancel/restore。");
    }

    payload.courses[index] = course;
    saveAndNotify(payload);

    std::vector<std::string> schedIds;
    for (const auto& s : course.schedules) schedIds.push_back(s.id);
    return nlohmann::json({{"course_id", course.id}, {"schedule_ids", schedIds}, {"action", action}}).dump();
}

std::string MCPHandlers::addCalendarEvent(const nlohmann::json& arguments) {
    return editCalendar(arguments, true, false);
}

std::string MCPHandlers::updateCalendarEvent(const nlohmann::json& arguments) {
    return editCalendar(arguments, false, false);
}

std::string MCPHandlers::deleteCalendarEvent(const nlohmann::json& arguments) {
    return editCalendar(arguments, false, true);
}

std::string MCPHandlers::editCalendar(const nlohmann::json& arguments, bool creating, bool deleting) {
    auto payload = database_.loadForAutomation();
    if (creating) {
        auto ev = buildCalendarDraft(std::nullopt, arguments, payload);
        payload.calendarEvents.push_back(ev);
        saveAndNotify(payload);
        return nlohmann::json({{"event_id", ev.id}, {"title", ev.title}, {"created", true}}).dump();
    }

    std::string query = (arguments.contains("event_id") && arguments.at("event_id").is_string())
                            ? arguments.at("event_id").get<std::string>()
                            : ((arguments.contains("title") && arguments.at("title").is_string())
                                   ? arguments.at("title").get<std::string>()
                                   : "");
    size_t idx = uniqueIndex(payload.calendarEvents, query,
                             [](const CalendarEvent& e) { return e.id; },
                             [](const CalendarEvent& e) { return e.title; });
    CalendarEvent original = payload.calendarEvents[idx];
    EditingScope scope = parseEditingScope(arguments);
    const Semester& semester = resolveSemester(original.semesterId, payload);

    if (scope == EditingScope::All || original.frequency.value_or("none") == "none") {
        if (deleting) {
            payload.calendarEvents.erase(payload.calendarEvents.begin() + static_cast<ptrdiff_t>(idx));
            removeEventExceptions(original.id, payload);
            payload.tombstones.push_back({original.id, "calendarEvent"});
        } else {
            payload.calendarEvents[idx] = buildCalendarDraft(original, arguments, payload);
        }
        saveAndNotify(payload);
        return nlohmann::json({
            {"event_id", original.id},
            {"scope", "all"},
            {"deleted", deleting},
            {"message", deleting ? "已删除日程" : "已更新日程"},
        }).dump();
    }

    if (!arguments.contains("occurrence_date") || !arguments.at("occurrence_date").is_string()) {
        throw MCPError("单次或后续范围必须提供 occurrence_date。");
    }
    std::string occDate = arguments.at("occurrence_date").get<std::string>();
    validateDateIso(occDate);

    CalendarEventProjector projector(semester.timeZone);
    auto dates = projector.occurrenceDates(original, semester, occDate, true);
    if (dates.empty() || dates.back() != occDate) {
        throw MCPError("该日期不是此日程的有效发生日期。");
    }

    std::string newId;
    if (scope == EditingScope::ThisOnly) {
        payload.calendarEvents[idx].excludedDates.push_back(occDate);
        payload.calendarEvents[idx].normalizeExcludedDates();
    } else {
        if (occDate == dates.front()) {
            payload.calendarEvents.erase(payload.calendarEvents.begin() + static_cast<ptrdiff_t>(idx));
            removeEventExceptions(original.id, payload);
            payload.tombstones.push_back({original.id, "calendarEvent"});
        } else {
            auto occDays = parseIsoDate(occDate);
            std::string prev = occDays ? formatIsoDate(addDays(*occDays, -1)) : occDate;
            payload.calendarEvents[idx].endDate = prev;
            payload.calendarEvents[idx].endRepeatType = "untilDate";
            payload.calendarEvents[idx].endRepeatUntil = prev;
            for (const auto& ex : payload.exceptions) {
                if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occDate) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occDate;
                               }),
                payload.exceptions.end());
        }
    }

    if (!deleting) {
        CalendarEvent successor = original;
        successor.id = generateUuid();
        successor.startDate = occDate;
        successor.startTime = occDate + "T" + clockFromIsoOrHHMM(original.startTime, "09:00") + ":00";
        successor.endTime = occDate + "T" + clockFromIsoOrHHMM(original.endTime, "10:00") + ":00";
        if (scope == EditingScope::ThisOnly) {
            successor.excludedDates.clear();
            successor.frequency = "none";
            successor.endDate = occDate;
            successor.customDaysOfWeek = std::nullopt;
            successor.customWeeks = std::nullopt;
            successor.endRepeatType = "never";
        } else if (original.endRepeatType.value_or("never") == "count") {
            successor.endRepeatCount = std::max(1, original.endRepeatCount.value_or(1) - static_cast<int>(dates.size()) + 1);
        }
        successor = buildCalendarDraft(successor, arguments, payload);
        newId = successor.id;
        payload.calendarEvents.push_back(std::move(successor));
    }

    saveAndNotify(payload);
    std::string scopeStr = scope == EditingScope::ThisOnly ? "thisOnly" : "thisAndFuture";
    return nlohmann::json({
        {"event_id", original.id},
        {"new_event_id", newId},
        {"scope", scopeStr},
        {"deleted", deleting},
    }).dump();
}

std::string MCPHandlers::importCalendarEvents(const nlohmann::json& arguments) {
    if (!arguments.is_object() ||
        !arguments.contains("batch_id") || !arguments.at("batch_id").is_string() ||
        trimAscii(arguments.at("batch_id").get<std::string>()).empty() ||
        arguments.at("batch_id").get<std::string>().size() > 200 ||
        !arguments.contains("events") || !arguments.at("events").is_array() ||
        arguments.at("events").empty() || arguments.at("events").size() > 2000) {
        throw MCPError("请提供 batch_id 和 1–2000 条 events；重试时保持批次 ID 和内容不变。");
    }
    for (auto& [k, _] : arguments.items()) {
        if (k != "batch_id" && k != "events" && k != "dry_run") {
            throw MCPError("未知参数，或 dry_run 不是布尔值。");
        }
    }
    if (arguments.contains("dry_run") && !arguments.at("dry_run").is_boolean()) {
        throw MCPError("未知参数，或 dry_run 不是布尔值。");
    }

    std::string batchId = arguments.at("batch_id").get<std::string>();
    const auto& rows = arguments.at("events");
    bool dryRun = arguments.contains("dry_run") ? arguments.at("dry_run").get<bool>() : false;

    std::string canonical = rows.dump();
    if (canonical.size() > 4 * 1024 * 1024) {
        throw MCPError("批次超过 4 MiB，请拆分后导入。");
    }
    std::string digest = sha256Hex(canonical);

    auto payload = database_.loadForAutomation();
    if (payload.calendarImportReceipts) {
        auto it = payload.calendarImportReceipts->find(batchId);
        if (it != payload.calendarImportReceipts->end()) {
            if (it->second.digest != digest) {
                throw MCPError("该 batch_id 已用于不同内容，请为新内容使用新的批次 ID。");
            }
            auto res = nlohmann::json::parse(it->second.result);
            res["replayed"] = true;
            res["dry_run"] = dryRun;
            return res.dump();
        }
    }

    std::optional<std::string> semId;
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) { semId = s.id; break; }
    }
    if (!semId && !payload.semesters.empty()) semId = payload.semesters.front().id;
    std::string calendarId = generateUuid();

    static const std::set<std::string> kStrFields = {
        "title", "date", "start_time", "end_time", "end_date", "location", "notes", "color", "frequency"
    };

    std::vector<CalendarEvent> candidates;
    candidates.reserve(rows.size());
    for (size_t i = 0; i < rows.size(); ++i) {
        const auto& row = rows[i];
        try {
            if (!row.is_object()) throw MCPError("未知字段或字段类型不正确。");
            for (auto& [k, v] : row.items()) {
                if (k == "is_all_day") {
                    if (!v.is_boolean()) throw MCPError("未知字段或字段类型不正确。");
                } else if (kStrFields.count(k) > 0) {
                    if (!v.is_string()) throw MCPError("未知字段或字段类型不正确。");
                } else {
                    throw MCPError("未知字段或字段类型不正确。");
                }
            }
            if (!row.contains("title") || !row.contains("date") ||
                !row.contains("start_time") || !row.contains("end_time")) {
                throw MCPError("必须提供 title、date、start_time 和 end_time。");
            }
            std::string rawTitle = trimAscii(row.at("title").get<std::string>());
            if (rawTitle.empty()) throw MCPError("必须提供 title、date、start_time 和 end_time。");
            std::string date = row.at("date").get<std::string>();
            std::string start = row.at("start_time").get<std::string>();
            std::string end = row.at("end_time").get<std::string>();
            std::string endDate = row.contains("end_date") ? row.at("end_date").get<std::string>() : date;

            validateDateIso(date);
            validateDateIso(endDate);
            validateTimeHHMM(start);
            validateTimeHHMM(end);

            bool allDay = row.contains("is_all_day") ? row.at("is_all_day").get<bool>() : false;
            std::string startStamp = date + "T" + start + ":00";
            std::string endStamp = endDate + "T" + end + ":00";
            if (endDate < date || (!allDay && endStamp <= startStamp)) {
                throw MCPError("结束时间必须晚于开始时间。");
            }
            if (row.contains("frequency") && row.at("frequency").get<std::string>() != "none") {
                throw MCPError("请先将重复日程展开为独立日期，不能静默丢弃重复规则。");
            }
            std::string color = "#FF5A5F";
            if (row.contains("color")) {
                color = row.at("color").get<std::string>();
                if (color.size() != 7 || color[0] != '#' ||
                    !std::all_of(color.begin() + 1, color.end(), [](unsigned char c) { return std::isxdigit(c) != 0; })) {
                    throw MCPError("颜色必须为 #RRGGBB。");
                }
            }

            CalendarEvent ev;
            ev.calendarId = calendarId;
            ev.semesterId = semId;
            ev.title = rawTitle;
            ev.startTime = startStamp;
            ev.endTime = endStamp;
            ev.isAllDay = allDay;
            if (row.contains("location")) ev.location = row.at("location").get<std::string>();
            if (row.contains("notes")) ev.description = row.at("notes").get<std::string>();
            ev.color = color;
            ev.frequency = "none";
            ev.startDate = date;
            ev.endDate = endDate;
            candidates.push_back(std::move(ev));
        } catch (const std::exception& e) {
            throw MCPError("第 " + std::to_string(i + 1) + " 条日程无效：" + e.what() + " 整批尚未写入。");
        }
    }

    auto identity = [](const CalendarEvent& ev) -> std::string {
        return nlohmann::json({
            trimAscii(ev.title),
            ev.startTime,
            ev.endTime,
            ev.isAllDay ? "all-day" : "timed",
            ev.location.value_or(""),
            ev.frequency.value_or("none"),
            ev.recurrenceRule.value_or(""),
        }).dump();
    };

    std::set<std::string> seen;
    for (const auto& existing : payload.calendarEvents) {
        seen.insert(identity(existing));
    }
    std::vector<CalendarEvent> inserted;
    for (const auto& cand : candidates) {
        if (seen.insert(identity(cand)).second) {
            inserted.push_back(cand);
        }
    }

    std::string resultStr = nlohmann::json({
        {"batch_id", batchId},
        {"requested", rows.size()},
        {"inserted", inserted.size()},
        {"skipped_duplicates", rows.size() - inserted.size()},
        {"total_after", payload.calendarEvents.size() + inserted.size()},
        {"dry_run", dryRun},
        {"replayed", false},
    }).dump();

    if (!dryRun) {
        payload.calendarEvents.insert(payload.calendarEvents.end(),
                                      std::make_move_iterator(inserted.begin()),
                                      std::make_move_iterator(inserted.end()));
        if (!payload.calendarImportReceipts) payload.calendarImportReceipts.emplace();
        (*payload.calendarImportReceipts)[batchId] = CalendarImportReceipt{digest, resultStr};
        saveAndNotify(payload);
    }
    return resultStr;
}

std::string MCPHandlers::previewCalendarCancellationCleanup(const nlohmann::json& arguments) {
    auto before = database_.loadForAutomation();
    bool remove = arguments.contains("remove_redundant") ? arguments.at("remove_redundant").get<bool>() : true;

    std::set<std::string> courseSchedIds;
    for (const auto& c : before.courses) {
        for (const auto& s : c.schedules) courseSchedIds.insert(s.id);
    }

    auto plan = CalendarCancellationCleanup::preview(
        before.calendarEvents, before.exceptions, courseSchedIds, std::nullopt, remove);

    std::string token = generateUuid();
    {
        std::lock_guard<std::mutex> lock(*previewMu_);
        *pendingPreview_ = PendingPreview{
            token,
            std::chrono::steady_clock::now() + std::chrono::seconds(600),
            plan,
        };
    }

    std::map<std::string, std::set<std::string>> prevExclusions;
    for (const auto& ev : before.calendarEvents) {
        prevExclusions[toLowerAscii(ev.id)] = std::set<std::string>(ev.excludedDates.begin(), ev.excludedDates.end());
    }
    std::map<std::string, std::vector<std::string>> removedDatesByEvent;
    for (const auto& r : plan.removed) {
        removedDatesByEvent[toLowerAscii(r.scheduleId)].push_back(r.originalDate);
    }

    nlohmann::json seriesJson = nlohmann::json::array();
    for (const auto& ev : plan.affectedSeries()) {
        std::string lowerId = toLowerAscii(ev.id);
        std::set<std::string> dates;
        const auto& prev = prevExclusions[lowerId];
        for (const auto& d : ev.excludedDates) {
            if (prev.count(d) == 0) dates.insert(d);
        }
        for (const auto& d : removedDatesByEvent[lowerId]) {
            dates.insert(d);
        }
        seriesJson.push_back({
            {"event_id", ev.id},
            {"title", ev.title},
            {"dates", std::vector<std::string>(dates.begin(), dates.end())},
        });
    }

    return nlohmann::json({
        {"preview_token", token},
        {"expires_in_seconds", 600},
        {"series", seriesJson},
        {"migrated_dates", plan.migratedDates},
        {"removed_records", plan.removed.size()},
        {"duplicate_records", plan.duplicateRecords},
        {"skipped_records", plan.skippedRecords},
        {"skip_policy", "保留课程、非重复或无归属、日期无效及存在冲突的取消记录。"},
    }).dump();
}

std::string MCPHandlers::applyCalendarCancellationCleanup(const nlohmann::json& arguments) {
    bool confirmed = arguments.contains("confirmed") && arguments.at("confirmed").is_boolean() &&
                     arguments.at("confirmed").get<bool>();
    std::string token = (arguments.contains("preview_token") && arguments.at("preview_token").is_string())
                            ? arguments.at("preview_token").get<std::string>()
                            : "";

    std::optional<PendingPreview> pending;
    {
        std::lock_guard<std::mutex> lock(*previewMu_);
        if (!confirmed || !pendingPreview_->has_value() ||
            (*pendingPreview_)->token != token ||
            std::chrono::steady_clock::now() >= (*pendingPreview_)->deadline) {
            throw MCPError("需要用户确认及有效预览；请重新预览。");
        }
        pending = std::move(*pendingPreview_);
        pendingPreview_->reset();
    }

    if (pending->plan.migratedDates > 0 || !pending->plan.removed.empty()) {
        if (database_.isInMemoryWorkspace()) {
            auto p = database_.loadForAutomation();
            p.calendarEvents = pending->plan.events;
            p.exceptions = pending->plan.exceptions;
            for (const auto& r : pending->plan.removed) {
                p.tombstones.push_back({r.id, "exception"});
            }
            saveAndNotify(p);
        } else {
            (void)database_.applyCalendarCancellationCleanup(pending->plan);
            if (hooks_.onDatabaseChanged) {
                hooks_.onDatabaseChanged(database_.loadForAutomation());
            }
        }
    }

    return nlohmann::json({
        {"applied", true},
        {"migrated_dates", pending->plan.migratedDates},
        {"removed_records", pending->plan.removed.size()},
    }).dump();
}

std::string MCPHandlers::addTask(const nlohmann::json& arguments) {
    return editTask(arguments, true);
}

std::string MCPHandlers::updateTask(const nlohmann::json& arguments) {
    return editTask(arguments, false);
}

std::string MCPHandlers::editTask(const nlohmann::json& arguments, bool creating) {
    auto payload = database_.loadForAutomation();
    std::optional<size_t> index;
    if (!creating) {
        std::string query = (arguments.contains("task_id") && arguments.at("task_id").is_string())
                                ? arguments.at("task_id").get<std::string>()
                                : ((arguments.contains("title") && arguments.at("title").is_string())
                                       ? arguments.at("title").get<std::string>()
                                       : "");
        index = uniqueIndex(payload.pomodoroTasks, query,
                            [](const PomodoroTask& t) { return t.id; },
                            [](const PomodoroTask& t) { return t.title; });
    }

    PomodoroTask task;
    if (index) {
        task = payload.pomodoroTasks[*index];
    } else {
        for (const auto& s : payload.semesters) {
            if (s.isCurrent) { task.semesterId = s.id; break; }
        }
        task.estimatedPomodoros = 1;
    }

    const char* titleKey = creating ? "title" : "new_title";
    if (arguments.contains(titleKey) && arguments.at(titleKey).is_string()) {
        task.title = trimAscii(arguments.at(titleKey).get<std::string>());
    }
    if (task.title.empty()) throw MCPError("待办标题不能为空。");

    const Semester& semester = resolveSemester(task.semesterId, payload);
    task.notes = nullableStringField("notes", arguments, task.notes);

    if (arguments.contains("course_id")) {
        const auto& val = arguments.at("course_id");
        if (val.is_null() || (val.is_string() && val.get<std::string>().empty())) {
            task.courseId = std::nullopt;
            task.courseName = std::nullopt;
        } else if (val.is_string() && isValidUuid(val.get<std::string>())) {
            std::string cid = val.get<std::string>();
            const Course* found = nullptr;
            for (const auto& c : payload.courses) {
                if (equalsIgnoreCase(c.id, cid)) { found = &c; break; }
            }
            if (!found) throw MCPError("关联课程 UUID 不存在。");
            task.courseId = found->id;
            task.courseName = found->name;
            task.semesterId = found->semesterId;
        } else {
            throw MCPError("关联课程 UUID 不存在。");
        }
    }

    if (arguments.contains("priority")) {
        const auto& pri = arguments.at("priority");
        if (pri.is_number_integer() && !pri.is_boolean()) {
            int n = pri.get<int>();
            if (n < 0 || n > 3) throw MCPError("优先级数字为 0–3。");
            task.priority = n >= 2 ? TaskPriority::High : (n == 1 ? TaskPriority::Medium : TaskPriority::Low);
        } else if (pri.is_string()) {
            std::string s = pri.get<std::string>();
            if (s != "high" && s != "medium" && s != "low") throw MCPError("优先级为 high/medium/low 或 0–3。");
            task.priority = taskPriorityFromString(s);
        } else {
            throw MCPError("优先级为 high/medium/low 或 0–3。");
        }
    }

    if (arguments.contains("target_minutes")) {
        task.targetMinutes = intFieldInRange("target_minutes", arguments, task.effectiveTargetMinutes(), 1, 100000);
        task.estimatedPomodoros = (*task.targetMinutes + 24) / 25;
    } else if (arguments.contains("estimated_pomodoros")) {
        task.estimatedPomodoros = intFieldInRange("estimated_pomodoros", arguments, task.estimatedPomodoros, 1, 10000);
        task.targetMinutes = task.estimatedPomodoros * 25;
    }

    task.startDate = nullableStringField("start_date", arguments, task.startDate);
    task.dueDate = nullableStringField("due_date", arguments, task.dueDate);
    if (task.startDate) validateDateIso(*task.startDate);
    if (task.dueDate) validateDateTimeFlex(*task.dueDate);
    if (task.startDate && task.dueDate && *task.dueDate < *task.startDate) {
        throw MCPError("截止时间不能早于开始日期。");
    }

    std::string anchor = task.startDate.value_or(
        (task.dueDate && task.dueDate->size() >= 10)
            ? task.dueDate->substr(0, 10)
            : localDateString(task.createdAt, semester.timeZone));
    applyRecurrenceFields(arguments, task.frequency, task.customDaysOfWeek, task.customWeeks,
                          task.endRepeatType, task.endRepeatUntil, task.endRepeatCount,
                          anchor, semester);

    if (index) payload.pomodoroTasks[*index] = task;
    else payload.pomodoroTasks.push_back(task);

    saveAndNotify(payload);
    return nlohmann::json({
        {"task_id", task.id},
        {"title", task.title},
        {"target_minutes", task.effectiveTargetMinutes()},
        {"updated", true},
    }).dump();
}

std::string MCPHandlers::completeTask(const nlohmann::json& arguments) {
    std::string query;
    for (const char* k : {"title", "task_title", "task_id", "id"}) {
        if (arguments.contains(k) && arguments.at(k).is_string() && !trimAscii(arguments.at(k).get<std::string>()).empty()) {
            query = arguments.at(k).get<std::string>();
            break;
        }
    }
    if (query.empty()) throw MCPError("缺少任务标题或ID (title / task_id)");

    auto payload = database_.loadForAutomation();
    size_t idx = uniqueIndex(payload.pomodoroTasks, query,
                             [](const PomodoroTask& t) { return t.id; },
                             [](const PomodoroTask& t) { return t.title; });

    bool isCompleted = (arguments.contains("is_completed") && arguments.at("is_completed").is_boolean())
                           ? arguments.at("is_completed").get<bool>()
                           : true;
    bool wasCompleted = payload.pomodoroTasks[idx].isCompleted;
    payload.pomodoroTasks[idx].isCompleted = isCompleted;
    if (isCompleted) {
        payload.pomodoroTasks[idx].completedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    } else {
        payload.pomodoroTasks[idx].completedAt = std::nullopt;
    }

    if (isCompleted && !wasCompleted && !payload.semesters.empty()) {
        const Semester& sem = resolveSemester(payload.pomodoroTasks[idx].semesterId, payload);
        if (auto next = TaskRecurrence::next(payload.pomodoroTasks[idx], sem, sem.timeZone)) {
            bool exists = std::any_of(payload.pomodoroTasks.begin(), payload.pomodoroTasks.end(),
                                      [&](const PomodoroTask& t) { return equalsIgnoreCase(t.id, next->id); });
            if (!exists) payload.pomodoroTasks.push_back(std::move(*next));
        }
    }

    saveAndNotify(payload);
    return isCompleted
               ? ("已将待办任务「" + payload.pomodoroTasks[idx].title + "」标记为已完成。")
               : ("已将待办任务「" + payload.pomodoroTasks[idx].title + "」重新标记为进行中。");
}

std::string MCPHandlers::deleteTask(const nlohmann::json& arguments) {
    std::string query;
    for (const char* k : {"title", "task_title", "task_id", "id"}) {
        if (arguments.contains(k) && arguments.at(k).is_string() && !trimAscii(arguments.at(k).get<std::string>()).empty()) {
            query = arguments.at(k).get<std::string>();
            break;
        }
    }
    if (query.empty()) throw MCPError("缺少任务标题或ID (title / task_id)");

    auto payload = database_.loadForAutomation();
    size_t idx = uniqueIndex(payload.pomodoroTasks, query,
                             [](const PomodoroTask& t) { return t.id; },
                             [](const PomodoroTask& t) { return t.title; });
    PomodoroTask t = payload.pomodoroTasks[idx];
    payload.pomodoroTasks.erase(payload.pomodoroTasks.begin() + static_cast<ptrdiff_t>(idx));
    payload.tombstones.push_back({t.id, "pomodoroTask"});
    saveAndNotify(payload);
    return "已成功删除待办任务「" + t.title + "」。";
}

std::string MCPHandlers::startFocusTimer(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    if (payload.focusSession.has_value()) throw MCPError("已有专注会话，请先结束或暂停。");

    std::optional<PomodoroTask> task;
    if (arguments.contains("task_id") && arguments.at("task_id").is_string()) {
        size_t idx = uniqueIndex(payload.pomodoroTasks, arguments.at("task_id").get<std::string>(),
                                 [](const PomodoroTask& t) { return t.id; },
                                 [](const PomodoroTask& t) { return t.title; });
        task = payload.pomodoroTasks[idx];
    }

    std::optional<Course> course;
    if (arguments.contains("course_id") && arguments.at("course_id").is_string()) {
        size_t idx = uniqueIndex(payload.courses, arguments.at("course_id").get<std::string>(),
                                 [](const Course& c) { return c.id; },
                                 [](const Course& c) { return c.name; });
        course = payload.courses[idx];
        if (task && (!task->courseId || !equalsIgnoreCase(*task->courseId, course->id))) {
            throw MCPError("待办与指定课程不一致。");
        }
        if (!task) {
            for (const auto& t : payload.pomodoroTasks) {
                if (t.courseId && equalsIgnoreCase(*t.courseId, course->id) && !t.isCompleted) {
                    task = t;
                    break;
                }
            }
            if (!task) {
                PomodoroTask created;
                created.semesterId = course->semesterId;
                created.title = course->name + " 课前预习与复习";
                created.courseId = course->id;
                created.courseName = course->name;
                payload.pomodoroTasks.push_back(created);
                task = created;
            }
        }
    }

    if (!task && arguments.contains("task_title") && arguments.at("task_title").is_string()) {
        std::string title = trimAscii(arguments.at("task_title").get<std::string>());
        if (!title.empty()) {
            std::vector<PomodoroTask> found;
            for (const auto& t : payload.pomodoroTasks) {
                if (t.title == title && !t.isCompleted) found.push_back(t);
            }
            if (found.size() > 1) throw MCPError("同名待办不唯一，请使用 task_id。");
            if (!found.empty()) {
                task = found.front();
            } else {
                PomodoroTask created;
                for (const auto& s : payload.semesters) {
                    if (s.isCurrent) { created.semesterId = s.id; break; }
                }
                created.title = title;
                payload.pomodoroTasks.push_back(created);
                task = created;
            }
        }
    }

    if (task && task->isCompleted) throw MCPError("已完成待办不能开始专注。");

    std::string modeName = (arguments.contains("mode") && arguments.at("mode").is_string())
                               ? arguments.at("mode").get<std::string>()
                               : "pomodoro";
    if (modeName != "pomodoro" && modeName != "count_up" && modeName != "countdown" &&
        modeName != "番茄钟" && modeName != "正向计时" && modeName != "定目标") {
        throw MCPError("mode 为 pomodoro/count_up/countdown。");
    }
    FocusMode mode = focusModeFromString(modeName);
    int defaultMin = (mode == FocusMode::Countdown && task) ? task->effectiveTargetMinutes() : 25;
    int minutes = intFieldInRange("duration_minutes", arguments, defaultMin, 1, 1440);

    if (!course && task && task->courseId) {
        for (const auto& c : payload.courses) {
            if (equalsIgnoreCase(c.id, *task->courseId)) { course = c; break; }
        }
    }

    std::optional<CourseSchedule> schedule;
    if (arguments.contains("schedule_id") && arguments.at("schedule_id").is_string()) {
        std::string sid = arguments.at("schedule_id").get<std::string>();
        if (course) {
            for (const auto& s : course->schedules) {
                if (equalsIgnoreCase(s.id, sid)) { schedule = s; break; }
            }
        }
        if (!schedule) throw MCPError("时段不属于专注课程。");
    } else if (course && course->schedules.size() == 1) {
        schedule = course->schedules.front();
    }

    FocusSession session;
    if (task) session.taskId = task->id;
    session.title = task ? task->title : (course ? course->name : "日常专注");
    session.mode = mode;
    session.durationMinutes = minutes;
    session.startedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    if (course) session.courseId = course->id;
    session.courseName = course ? std::optional<std::string>(course->name) : (task ? task->courseName : std::nullopt);
    if (schedule) session.location = schedule->classroom;

    payload.focusSession = session;
    payload.settings.selectedTab = "study";
    payload.settings.enableStudyModule = true;
    saveAndNotify(payload);

    return nlohmann::json({
        {"message", "已为任务开启 " + std::to_string(minutes) + " 分钟专注"},
        {"session_id", session.id},
        {"mode", modeName},
        {"duration_minutes", minutes},
        {"course_id", course ? course->id : ""},
    }).dump();
}

std::string MCPHandlers::pauseFocusTimer(bool resume) {
    auto payload = database_.loadForAutomation();
    if (!payload.focusSession) throw MCPError("当前没有专注会话。");
    auto now = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    if (resume && payload.focusSession->pausedAt.has_value()) {
        payload.focusSession->accumulatedSeconds = payload.focusSession->elapsedSeconds(now);
        payload.focusSession->startedAt = now;
        payload.focusSession->pausedAt = std::nullopt;
    } else if (!resume && !payload.focusSession->pausedAt.has_value()) {
        payload.focusSession->pausedAt = now;
    }
    saveAndNotify(payload);
    return resume ? "专注计时已继续。" : "专注计时已暂停。";
}

std::string MCPHandlers::stopFocusTimer() {
    auto payload = database_.loadForAutomation();
    if (!payload.focusSession) throw MCPError("当前没有专注会话，不会生成虚假记录。");
    auto session = *payload.focusSession;
    auto now = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    int minutes = session.elapsedSeconds(now) / 60;
    if (minutes > 0) {
        PomodoroRecord rec;
        rec.id = session.id;
        rec.taskId = session.taskId;
        rec.taskTitle = session.title;
        rec.courseName = session.courseName;
        rec.focusMode = session.mode;
        rec.durationMinutes = minutes;
        rec.completedAt = now;
        rec.tag = session.courseName ? "课程专注" : "日常自习";
        payload.pomodoroRecords.push_back(std::move(rec));

        if (session.taskId) {
            for (auto& t : payload.pomodoroTasks) {
                if (equalsIgnoreCase(t.id, *session.taskId)) {
                    t.totalFocusMinutes += minutes;
                    if (session.mode == FocusMode::Pomodoro) {
                        t.completedPomodoros += minutes / 25;
                    }
                    break;
                }
            }
        }
    }
    payload.focusSession = std::nullopt;
    saveAndNotify(payload);
    return "已结束专注计时，实际专注 " + std::to_string(minutes) + " 分钟。";
}

std::string MCPHandlers::resetFocusTimer() {
    auto payload = database_.loadForAutomation();
    payload.focusSession = std::nullopt;
    saveAndNotify(payload);
    return "已重置专注计时，本次不计入统计。";
}

std::string MCPHandlers::batchEditItems(const nlohmann::json& arguments) {
    if (!arguments.contains("batch_id") || !arguments.at("batch_id").is_string() ||
        trimAscii(arguments.at("batch_id").get<std::string>()).empty() ||
        arguments.at("batch_id").get<std::string>().size() > 200) {
        throw MCPError("需提供非空 batch_id（最多200字节）。");
    }
    std::string batchId = arguments.at("batch_id").get<std::string>();
    bool hasSelection = arguments.contains("selection") && arguments.at("selection").is_object();
    bool hasOperations = arguments.contains("operations") && arguments.at("operations").is_array();
    if (hasSelection == hasOperations) {
        throw MCPError("operations 与 selection 必须且只能提供一项。");
    }
    if (hasOperations) {
        const auto& ops = arguments.at("operations");
        if (ops.empty() || ops.size() > 1000) throw MCPError("operations 每批支持 1–1000 项。");
        if (arguments.contains("action") || arguments.contains("changes")) {
            throw MCPError("action/changes 仅用于 selection 模式。");
        }
    }

    nlohmann::json canonical = nlohmann::json::object();
    for (auto& [k, v] : arguments.items()) {
        if (k != "batch_id" && k != "dry_run" && k != "result_mode") {
            canonical[k] = v;
        }
    }
    std::string canonicalDump = canonical.dump();
    if (canonicalDump.size() > 8 * 1024 * 1024) {
        throw MCPError("请求超过8 MiB，请缩小批次。");
    }
    std::string digest = sha256Hex(canonicalDump);

    auto payload = database_.loadForAutomation();
    std::string receiptKey = "editing:" + batchId;
    if (payload.calendarImportReceipts) {
        auto it = payload.calendarImportReceipts->find(receiptKey);
        if (it != payload.calendarImportReceipts->end()) {
            std::string legacyDigest = hasOperations ? sha256Hex(arguments.at("operations").dump()) : "";
            if (it->second.digest != digest && (legacyDigest.empty() || it->second.digest != legacyDigest)) {
                throw MCPError("batch_id 已用于不同内容。");
            }
            return it->second.result;
        }
    }

    auto staging = LocalDatabase::makeInMemoryWorkspace(payload);
    MCPHandlers stagingHandlers(staging, false);
    bool dryRun = arguments.contains("dry_run") && arguments.at("dry_run").is_boolean() && arguments.at("dry_run").get<bool>();
    size_t opCount = hasOperations ? arguments.at("operations").size() : 0;
    bool full = (arguments.contains("result_mode") && arguments.at("result_mode").is_string() &&
                 arguments.at("result_mode").get<std::string>() == "full") ||
                (!arguments.contains("result_mode") && !hasSelection && opCount <= 100);

    size_t count = 0;
    std::vector<std::string> results;
    std::vector<std::string> sampleIds;

    if (hasSelection) {
        const auto& selection = arguments.at("selection");
        auto ids = selectedIds(selection, payload);
        count = ids.size();
        for (size_t i = 0; i < std::min<size_t>(20, ids.size()); ++i) sampleIds.push_back(ids[i]);
        std::string kind = selection.at("kind").get<std::string>();

        if (!arguments.contains("action") || !arguments.at("action").is_string()) {
            throw MCPError("selection 模式须指定 action=delete/update/complete。");
        }
        std::string action = arguments.at("action").get<std::string>();
        if (action != "delete" && action != "update" && action != "complete") {
            throw MCPError("selection 模式须指定 action=delete/update/complete。");
        }
        nlohmann::json changes = (arguments.contains("changes") && arguments.at("changes").is_object())
                                     ? arguments.at("changes")
                                     : nlohmann::json::object();

        static const std::set<std::string> kForbidden = {
            "event_id", "task_id", "title", "name", "scope", "occurrence_date", "schedule_id", "id"
        };
        for (auto& [k, _] : changes.items()) {
            if (kForbidden.count(k) > 0 || (kind != "tasks" && k == "course_id")) {
                throw MCPError("changes 不得修改定位字段或范围；重命名请用 new_title/new_name。");
            }
        }

        if (action == "delete") {
            if (!changes.empty()) throw MCPError("删除不能提供 changes。");
            std::set<std::string> targets;
            for (const auto& id : ids) targets.insert(toLowerAscii(id));

            std::set<std::string> linked = (kind == "events") ? targets : std::set<std::string>{};
            if (kind == "courses") {
                for (const auto& c : payload.courses) {
                    if (targets.count(toLowerAscii(c.id)) > 0) {
                        for (const auto& s : c.schedules) linked.insert(toLowerAscii(s.id));
                    }
                }
            }
            for (const auto& ex : payload.exceptions) {
                if (linked.count(toLowerAscii(ex.scheduleId)) > 0) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return linked.count(toLowerAscii(ex.scheduleId)) > 0;
                               }),
                payload.exceptions.end());

            if (kind == "events") {
                payload.calendarEvents.erase(
                    std::remove_if(payload.calendarEvents.begin(), payload.calendarEvents.end(),
                                   [&](const CalendarEvent& e) { return targets.count(toLowerAscii(e.id)) > 0; }),
                    payload.calendarEvents.end());
            } else if (kind == "tasks") {
                payload.pomodoroTasks.erase(
                    std::remove_if(payload.pomodoroTasks.begin(), payload.pomodoroTasks.end(),
                                   [&](const PomodoroTask& t) { return targets.count(toLowerAscii(t.id)) > 0; }),
                    payload.pomodoroTasks.end());
            } else {
                for (const auto& sid : linked) payload.tombstones.push_back({sid, "schedule"});
                payload.courses.erase(
                    std::remove_if(payload.courses.begin(), payload.courses.end(),
                                   [&](const Course& c) { return targets.count(toLowerAscii(c.id)) > 0; }),
                    payload.courses.end());
            }
            std::string tType = (kind == "events") ? "calendarEvent" : (kind == "tasks" ? "pomodoroTask" : "course");
            for (const auto& id : ids) payload.tombstones.push_back({id, tType});
            staging.save(payload);
            if (full) {
                for (const auto& id : ids) {
                    results.push_back(nlohmann::json({{"id", id}, {"deleted", true}}).dump());
                }
            }
        } else {
            if (action == "complete" && kind != "tasks") throw MCPError("complete 仅适用于待办。");
            if (action == "update" && changes.empty()) throw MCPError("update 必须提供非空 changes。");
            if (action == "complete") {
                for (auto& [k, _] : changes.items()) {
                    if (k != "is_completed") throw MCPError("complete 只接受 is_completed。");
                }
            }
            std::string tool = (action == "complete")
                                   ? "complete_task"
                                   : (kind == "events" ? "update_calendar_event"
                                                       : (kind == "courses" ? "update_course" : "update_task"));
            std::string idKey = (kind == "events") ? "event_id" : (kind == "courses" ? "course_id" : "task_id");
            for (const auto& id : ids) {
                nlohmann::json args = changes;
                args[idKey] = id;
                if (action == "complete" && args.contains("is_completed") && !args.at("is_completed").is_boolean()) {
                    throw MCPError("is_completed 必须是布尔值。");
                }
                std::string res = stagingHandlers.invoke(tool, args);
                if (full) results.push_back(std::move(res));
            }
        }
    } else {
        static const std::set<std::string> kAllowedBatchTools = {
            "add_course", "update_course", "delete_course", "manage_course_schedule",
            "add_calendar_event", "update_calendar_event", "delete_calendar_event",
            "add_task", "update_task", "complete_task", "delete_task",
        };
        const auto& ops = arguments.at("operations");
        for (size_t i = 0; i < ops.size(); ++i) {
            const auto& op = ops[i];
            std::string name = op.at("tool").get<std::string>();
            if (kAllowedBatchTools.count(name) == 0) {
                throw MCPError("第 " + std::to_string(i + 1) + " 项操作无效或不支持批量执行。");
            }
            try {
                std::string res = stagingHandlers.invoke(name, op.at("arguments"));
                if (full) results.push_back(std::move(res));
            } catch (const std::exception& e) {
                throw MCPError("第 " + std::to_string(i + 1) + " 项失败，整批未写入：" + e.what());
            }
        }
        count = ops.size();
    }

    nlohmann::json response{
        {"batch_id", batchId},
        {"dry_run", dryRun},
        {"count", count},
        {"sample_ids", sampleIds},
    };
    if (hasSelection) {
        response["matched"] = count;
        response["action"] = arguments.at("action");
    }
    if (full) {
        response["results"] = results;
    }
    std::string resultStr = response.dump();
    if (!dryRun) {
        auto finalPayload = staging.loadForAutomation();
        if (!finalPayload.calendarImportReceipts) finalPayload.calendarImportReceipts.emplace();
        (*finalPayload.calendarImportReceipts)[receiptKey] = CalendarImportReceipt{digest, resultStr};
        saveAndNotify(finalPayload);
    }
    return resultStr;
}

std::string MCPHandlers::triggerCloudSync() {
    if (hooks_.onTriggerCloudSync) {
        return hooks_.onTriggerCloudSync();
    }
    throw MCPError("请先在 ClassFlow 桌面端设置中配置云同步凭据并启动桌面端，或通过桌面端执行器触发同步。");
}

std::string MCPHandlers::switchSemesterOrWeek(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    std::vector<std::string> changes;
    std::optional<std::string> targetSemId;
    std::optional<int> targetWeek;

    if (arguments.contains("semester_name") && arguments.at("semester_name").is_string() &&
        !arguments.at("semester_name").get<std::string>().empty()) {
        size_t idx = uniqueIndex(payload.semesters, arguments.at("semester_name").get<std::string>(),
                                 [](const Semester& s) { return s.id; },
                                 [](const Semester& s) { return s.name; });
        targetSemId = payload.semesters[idx].id;
        for (size_t i = 0; i < payload.semesters.size(); ++i) {
            payload.semesters[i].isCurrent = (i == idx);
        }
        changes.push_back("切换当前学期为「" + payload.semesters[idx].name + "」");
    }

    if (arguments.contains("week") && arguments.at("week").is_number_integer()) {
        int week = arguments.at("week").get<int>();
        const Semester& curSem = resolveSemester(targetSemId, payload);
        if (week < 1 || week > curSem.totalWeeks) throw MCPError("周次超出学期范围。");
        targetWeek = week;
        changes.push_back("查看第 " + std::to_string(week) + " 周课表");
    }

    saveAndNotify(payload);
    if (hooks_.onSwitchSemesterOrWeek) {
        hooks_.onSwitchSemesterOrWeek(targetSemId, targetWeek);
    }

    std::string summary;
    for (size_t i = 0; i < changes.size(); ++i) {
        if (i > 0) summary += "，";
        summary += changes[i];
    }
    return "已更新学期/周次设置：" + summary + "。";
}

std::string MCPHandlers::openApp(const nlohmann::json& arguments) {
    std::optional<std::string> tab;
    if (arguments.contains("tab") && arguments.at("tab").is_string()) {
        tab = arguments.at("tab").get<std::string>();
    }
    if (hooks_.onOpenApp) {
        return hooks_.onOpenApp(tab);
    }
    return "已打开 ClassFlow。";
}

} // namespace classflow::mcp
