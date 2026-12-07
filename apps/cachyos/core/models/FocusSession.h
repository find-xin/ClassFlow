#pragma once

#include "core/models/JsonHelpers.h"
#include "core/models/PomodoroTask.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include <algorithm>
#include <chrono>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>

namespace classflow {

struct FocusSession {
    std::string id = generateUuid();
    std::optional<std::string> taskId;
    std::string title;
    FocusMode mode = FocusMode::Pomodoro;
    int durationMinutes = 25;
    std::chrono::system_clock::time_point startedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    int accumulatedSeconds = 0;
    std::optional<std::chrono::system_clock::time_point> pausedAt;
    std::optional<std::string> courseId;
    std::optional<std::string> courseName;
    std::optional<std::string> location;

    bool operator==(const FocusSession&) const = default;

    int elapsedSeconds(std::chrono::system_clock::time_point now) const {
        auto endPoint = pausedAt.value_or(now);
        auto diff = std::chrono::duration_cast<std::chrono::seconds>(endPoint - startedAt).count();
        int elapsed = accumulatedSeconds + static_cast<int>(std::max<int64_t>(0, diff));
        return mode == FocusMode::CountUp ? elapsed : std::min(durationMinutes * 60, elapsed);
    }
};

inline void to_json(nlohmann::json& j, const FocusSession& s) {
    j = nlohmann::json{
        {"id", s.id},
        {"title", s.title},
        {"mode", focusModeToString(s.mode)},
        {"durationMinutes", s.durationMinutes},
        {"startedAt", formatIsoTimestampUtc(s.startedAt)},
        {"accumulatedSeconds", s.accumulatedSeconds},
    };
    json_util::putOpt(j, "taskId", s.taskId);
    if (s.pausedAt.has_value()) {
        j["pausedAt"] = formatIsoTimestampUtc(*s.pausedAt);
    }
    json_util::putOpt(j, "courseId", s.courseId);
    json_util::putOpt(j, "courseName", s.courseName);
    json_util::putOpt(j, "location", s.location);
}

inline void from_json(const nlohmann::json& j, FocusSession& s) {
    auto idStr = json_util::optString(j, "id");
    s.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    s.taskId = json_util::optString(j, "taskId");
    s.title = json_util::getString(j, "title");
    s.mode = focusModeFromString(json_util::getString(j, "mode", "番茄钟"));
    s.durationMinutes = json_util::getInt(j, "durationMinutes", 25);
    if (auto it = j.find("startedAt"); it != j.end() && !it->is_null()) {
        if (auto tp = parseJsonTimestamp(*it)) {
            s.startedAt = std::chrono::floor<std::chrono::seconds>(*tp);
        }
    }
    s.accumulatedSeconds = json_util::getInt(j, "accumulatedSeconds", 0);
    if (auto it = j.find("pausedAt"); it != j.end() && !it->is_null()) {
        if (auto tp = parseJsonTimestamp(*it)) {
            s.pausedAt = std::chrono::floor<std::chrono::seconds>(*tp);
        }
    } else {
        s.pausedAt = std::nullopt;
    }
    s.courseId = json_util::optString(j, "courseId");
    s.courseName = json_util::optString(j, "courseName");
    s.location = json_util::optString(j, "location");
}

} // namespace classflow
