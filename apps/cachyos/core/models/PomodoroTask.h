#pragma once

#include "core/models/JsonHelpers.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include <algorithm>
#include <chrono>
#include <nlohmann/json.hpp>
#include <optional>
#include <set>
#include <string>

namespace classflow {

enum class FocusMode {
    Pomodoro,
    CountUp,
    Countdown
};

inline std::string focusModeToString(FocusMode m) {
    switch (m) {
    case FocusMode::Pomodoro: return "番茄钟";
    case FocusMode::CountUp: return "正向计时";
    case FocusMode::Countdown: return "定目标";
    }
    return "番茄钟";
}

inline std::string focusModeToSlug(FocusMode m) {
    switch (m) {
    case FocusMode::Pomodoro: return "pomodoro";
    case FocusMode::CountUp: return "count_up";
    case FocusMode::Countdown: return "countdown";
    }
    return "pomodoro";
}

inline FocusMode focusModeFromString(std::string_view s) {
    auto lower = toLowerAscii(s);
    if (s == "正向计时" || lower == "count_up" || lower == "countup") return FocusMode::CountUp;
    if (s == "定目标" || lower == "countdown") return FocusMode::Countdown;
    return FocusMode::Pomodoro;
}

enum class TaskPriority {
    High,
    Medium,
    Low
};

inline std::string taskPriorityToString(TaskPriority p) {
    switch (p) {
    case TaskPriority::High: return "重要且紧急";
    case TaskPriority::Medium: return "日常重要";
    case TaskPriority::Low: return "普通备忘";
    }
    return "日常重要";
}

inline std::string taskPriorityToSlug(TaskPriority p) {
    switch (p) {
    case TaskPriority::High: return "high";
    case TaskPriority::Medium: return "medium";
    case TaskPriority::Low: return "low";
    }
    return "medium";
}

inline TaskPriority taskPriorityFromString(std::string_view s) {
    auto lower = toLowerAscii(s);
    if (lower == "high" || s == "重要且紧急" || s == "高") return TaskPriority::High;
    if (lower == "low" || s == "普通备忘" || s == "低") return TaskPriority::Low;
    return TaskPriority::Medium;
}

struct PomodoroTask {
    std::string id = generateUuid();
    std::optional<std::string> semesterId;
    std::string title;
    std::optional<std::string> courseId;
    std::optional<std::string> courseName;
    int estimatedPomodoros = 2;
    std::optional<int> targetMinutes;
    int completedPomodoros = 0;
    int totalFocusMinutes = 0;
    bool isCompleted = false;
    TaskPriority priority = TaskPriority::Medium;
    std::optional<std::string> notes;
    std::optional<std::string> startDate;
    std::optional<std::string> dueDate;
    std::optional<std::string> frequency = "none";
    std::optional<std::set<int>> customDaysOfWeek;
    std::optional<std::set<int>> customWeeks;
    std::optional<std::string> endRepeatType = "never";
    std::optional<std::string> endRepeatUntil;
    std::optional<int> endRepeatCount;
    std::chrono::system_clock::time_point createdAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    std::optional<std::chrono::system_clock::time_point> completedAt;
    std::optional<std::chrono::system_clock::time_point> updatedAt;

    bool operator==(const PomodoroTask&) const = default;

    int effectiveTargetMinutes() const {
        if (targetMinutes && *targetMinutes > 0) return *targetMinutes;
        return std::max(15, estimatedPomodoros * 25);
    }
};

inline void to_json(nlohmann::json& j, const PomodoroTask& t) {
    j = nlohmann::json{
        {"id", t.id},
        {"title", t.title},
        {"estimatedPomodoros", t.estimatedPomodoros},
        {"completedPomodoros", t.completedPomodoros},
        {"totalFocusMinutes", t.totalFocusMinutes},
        {"completedMinutes", t.totalFocusMinutes},
        {"isCompleted", t.isCompleted},
        {"priority", taskPriorityToString(t.priority)},
        {"frequency", t.frequency.value_or("none")},
        {"createdAt", formatIsoTimestampUtc(t.createdAt)},
    };
    json_util::putOpt(j, "semesterId", t.semesterId);
    json_util::putOpt(j, "courseId", t.courseId);
    json_util::putOpt(j, "courseName", t.courseName);
    json_util::putOpt(j, "targetMinutes", t.targetMinutes);
    json_util::putOpt(j, "notes", t.notes);
    json_util::putOpt(j, "startDate", t.startDate);
    json_util::putOpt(j, "dueDate", t.dueDate);
    json_util::putIntSetOpt(j, "customDaysOfWeek", t.customDaysOfWeek);
    json_util::putIntSetOpt(j, "customWeeks", t.customWeeks);
    json_util::putOpt(j, "endRepeatType", t.endRepeatType);
    json_util::putOpt(j, "endRepeatUntil", t.endRepeatUntil);
    json_util::putOpt(j, "endRepeatCount", t.endRepeatCount);
    if (t.completedAt.has_value()) {
        j["completedAt"] = formatIsoTimestampUtc(*t.completedAt);
    }
    if (t.updatedAt.has_value()) {
        j["updatedAt"] = formatIsoTimestampUtc(*t.updatedAt);
    }
}

inline void from_json(const nlohmann::json& j, PomodoroTask& t) {
    auto idStr = json_util::optString(j, "id");
    t.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    auto semStr = json_util::optString(j, "semesterId");
    t.semesterId = (semStr && !semStr->empty()) ? std::optional<std::string>(parseOrDeriveUuid(*semStr)) : std::nullopt;
    t.title = j.at("title").get<std::string>();
    auto cStr = json_util::optString(j, "courseId");
    t.courseId = (cStr && isValidUuid(*cStr)) ? cStr : std::nullopt;
    t.courseName = json_util::optString(j, "courseName");
    t.targetMinutes = json_util::optInt(j, "targetMinutes");
    int est = json_util::getInt(j, "estimatedPomodoros", 2);
    t.estimatedPomodoros = std::max(1, est);
    t.completedPomodoros = json_util::getInt(j, "completedPomodoros", 0);
    auto tfm = json_util::optInt(j, "totalFocusMinutes");
    auto cm = json_util::optInt(j, "completedMinutes");
    t.totalFocusMinutes = tfm.value_or(cm.value_or(0));
    t.isCompleted = json_util::getBool(j, "isCompleted", false);
    t.priority = taskPriorityFromString(json_util::getString(j, "priority", "日常重要"));
    t.notes = json_util::optString(j, "notes");
    t.startDate = json_util::optString(j, "startDate");
    t.dueDate = json_util::optString(j, "dueDate");
    t.frequency = json_util::optString(j, "frequency").value_or("none");
    t.customDaysOfWeek = json_util::optIntSet(j, "customDaysOfWeek");
    t.customWeeks = json_util::optIntSet(j, "customWeeks");
    t.endRepeatType = json_util::optString(j, "endRepeatType").value_or("never");
    t.endRepeatUntil = json_util::optString(j, "endRepeatUntil");
    t.endRepeatCount = json_util::optInt(j, "endRepeatCount");
    if (auto it = j.find("createdAt"); it != j.end() && !it->is_null()) {
        if (auto tp = parseJsonTimestamp(*it)) {
            t.createdAt = std::chrono::floor<std::chrono::seconds>(*tp);
        }
    }
    if (auto it = j.find("completedAt"); it != j.end() && !it->is_null()) {
        if (auto tp = parseJsonTimestamp(*it)) {
            t.completedAt = std::chrono::floor<std::chrono::seconds>(*tp);
        }
    } else {
        t.completedAt = std::nullopt;
    }
    t.updatedAt = std::nullopt;
    if (auto it = j.find("updatedAt"); it != j.end() && !it->is_null()) {
        if (auto tp = parseJsonTimestamp(*it)) {
            t.updatedAt = std::chrono::floor<std::chrono::seconds>(*tp);
        }
    }
}

struct PomodoroRecord {
    std::string id = generateUuid();
    std::optional<std::string> taskId;
    std::string taskTitle;
    std::optional<std::string> courseName;
    FocusMode focusMode = FocusMode::Pomodoro;
    int durationMinutes = 25;
    std::chrono::system_clock::time_point completedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    std::string tag = "日常自习";

    bool operator==(const PomodoroRecord&) const = default;
};

inline void to_json(nlohmann::json& j, const PomodoroRecord& r) {
    j = nlohmann::json{
        {"id", r.id},
        {"taskTitle", r.taskTitle},
        {"focusMode", focusModeToString(r.focusMode)},
        {"durationMinutes", r.durationMinutes},
        {"completedAt", formatIsoTimestampUtc(r.completedAt)},
        {"tag", r.tag},
    };
    json_util::putOpt(j, "taskId", r.taskId);
    json_util::putOpt(j, "courseName", r.courseName);
}

inline void from_json(const nlohmann::json& j, PomodoroRecord& r) {
    auto idStr = json_util::optString(j, "id");
    r.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    auto tStr = json_util::optString(j, "taskId");
    r.taskId = (tStr && isValidUuid(*tStr)) ? tStr : std::nullopt;
    r.taskTitle = json_util::getString(j, "taskTitle", "自由专注");
    r.courseName = json_util::optString(j, "courseName");
    r.focusMode = focusModeFromString(json_util::getString(j, "focusMode", "番茄钟"));
    r.durationMinutes = std::max(1, json_util::getInt(j, "durationMinutes", 25));
    if (auto it = j.find("completedAt"); it != j.end() && !it->is_null()) {
        if (auto tp = parseJsonTimestamp(*it)) {
            r.completedAt = std::chrono::floor<std::chrono::seconds>(*tp);
        }
    }
    r.tag = json_util::getString(j, "tag", "日常自习");
}

} // namespace classflow
