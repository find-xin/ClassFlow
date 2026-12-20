#pragma once

#include "core/models/JsonHelpers.h"
#include "core/models/WeekPattern.h"
#include "core/utils/Uuid.h"
#include <algorithm>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>

namespace classflow {

struct CourseSchedule {
    std::string id = generateUuid();
    std::string courseId = generateUuid();
    int dayOfWeek = 1;
    int startSection = 1;
    int endSection = 1;
    std::optional<std::string> classroom;
    std::optional<std::string> teacher;
    WeekPattern weekPattern = WeekPattern::all();
    std::optional<std::string> customStartTime;
    std::optional<std::string> customEndTime;

    bool operator==(const CourseSchedule&) const = default;

    int sectionSpan() const { return endSection - startSection + 1; }
};

inline void to_json(nlohmann::json& j, const CourseSchedule& s) {
    j = nlohmann::json{
        {"id", s.id},
        {"courseId", s.courseId},
        {"dayOfWeek", s.dayOfWeek},
        {"startSection", s.startSection},
        {"endSection", s.endSection},
        {"weekPattern", s.weekPattern},
    };
    json_util::putOpt(j, "classroom", s.classroom);
    json_util::putOpt(j, "teacher", s.teacher);
    json_util::putOpt(j, "customStartTime", s.customStartTime);
    json_util::putOpt(j, "customEndTime", s.customEndTime);
}

inline void from_json(const nlohmann::json& j, CourseSchedule& s) {
    auto idStr = json_util::optString(j, "id");
    s.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    auto cIdStr = json_util::optString(j, "courseId");
    s.courseId = (cIdStr && isValidUuid(*cIdStr)) ? *cIdStr : generateUuid();
    s.dayOfWeek = std::clamp(json_util::getInt(j, "dayOfWeek", 1), 1, 7);
    s.startSection = std::max(1, json_util::getInt(j, "startSection", 1));
    s.endSection = std::max(s.startSection, json_util::getInt(j, "endSection", s.startSection));
    s.classroom = json_util::optString(j, "classroom");
    s.teacher = json_util::optString(j, "teacher");
    if (auto it = j.find("weekPattern"); it != j.end() && !it->is_null()) {
        s.weekPattern = it->get<WeekPattern>();
    } else {
        s.weekPattern = WeekPattern::all();
    }
    if (auto schedCustom = json_util::optIntVec(j, "customWeeks");
        schedCustom && !schedCustom->empty() &&
        (!s.weekPattern.customWeeks || s.weekPattern.customWeeks->empty())) {
        std::sort(schedCustom->begin(), schedCustom->end());
        s.weekPattern.customWeeks = std::move(schedCustom);
    }
    s.customStartTime = json_util::optString(j, "customStartTime");
    s.customEndTime = json_util::optString(j, "customEndTime");
}

} // namespace classflow
