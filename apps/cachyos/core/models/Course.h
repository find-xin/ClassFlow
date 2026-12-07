#pragma once

#include "core/models/CourseSchedule.h"
#include "core/models/JsonHelpers.h"
#include "core/utils/Uuid.h"
#include <nlohmann/json.hpp>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct Course {
    std::string id = generateUuid();
    std::string semesterId;
    std::string name;
    std::optional<std::string> teacher;
    std::optional<double> credit;
    std::string color = "#4F46E5";
    std::optional<std::string> notes;
    std::vector<CourseSchedule> schedules;

    bool operator==(const Course&) const = default;
};

inline void to_json(nlohmann::json& j, const Course& c) {
    j = nlohmann::json{
        {"id", c.id},
        {"semesterId", c.semesterId},
        {"name", c.name},
        {"color", c.color},
        {"schedules", c.schedules},
    };
    json_util::putOpt(j, "teacher", c.teacher);
    json_util::putOpt(j, "credit", c.credit);
    json_util::putOpt(j, "notes", c.notes);
}

inline void from_json(const nlohmann::json& j, Course& c) {
    auto idStr = json_util::optString(j, "id");
    c.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    auto semIdStr = json_util::optString(j, "semesterId");
    c.semesterId = (semIdStr && !semIdStr->empty()) ? parseOrDeriveUuid(*semIdStr) : generateUuid();
    c.name = j.at("name").get<std::string>();
    c.teacher = json_util::optString(j, "teacher");
    c.credit = json_util::optDouble(j, "credit");
    c.color = json_util::getString(j, "color", "#4F46E5");
    c.notes = json_util::optString(j, "notes");
    c.schedules.clear();
    if (auto it = j.find("schedules"); it != j.end() && it->is_array()) {
        for (const auto& item : *it) {
            CourseSchedule sched = item.get<CourseSchedule>();
            if (item.find("courseId") == item.end() || item.at("courseId").is_null()) {
                sched.courseId = c.id;
            }
            c.schedules.push_back(std::move(sched));
        }
    }
}

} // namespace classflow
