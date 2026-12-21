#include "mcp/handlers/MCPHandlers.h"
#include "mcp/handlers/MCPHandlerHelpers.h"

namespace classflow::mcp {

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

    task.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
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
    const auto now = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    payload.pomodoroTasks[idx].isCompleted = isCompleted;
    payload.pomodoroTasks[idx].updatedAt = now;
    if (isCompleted) {
        payload.pomodoroTasks[idx].completedAt = now;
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

} // namespace classflow::mcp
