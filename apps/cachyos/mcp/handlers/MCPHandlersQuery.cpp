#include "mcp/handlers/MCPHandlers.h"
#include "mcp/handlers/MCPHandlerHelpers.h"

namespace classflow::mcp {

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

} // namespace classflow::mcp
