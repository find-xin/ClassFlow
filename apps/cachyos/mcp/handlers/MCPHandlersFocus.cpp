#include "mcp/handlers/MCPHandlers.h"
#include "mcp/handlers/MCPHandlerHelpers.h"

namespace classflow::mcp {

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
                created.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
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
                created.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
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
                    t.updatedAt = now;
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

} // namespace classflow::mcp
