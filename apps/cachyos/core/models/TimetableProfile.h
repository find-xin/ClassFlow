#pragma once

#include "core/models/JsonHelpers.h"
#include "core/models/SectionTime.h"
#include "core/utils/Uuid.h"
#include <nlohmann/json.hpp>
#include <string>
#include <vector>

namespace classflow {

struct TimetableProfile {
    std::string id = generateUuid();
    std::string name;
    std::vector<SectionTime> sections;
    bool fixedDuration = true;
    int sectionDurationMinutes = 45;

    bool operator==(const TimetableProfile&) const = default;

    static TimetableProfile standardDefault() {
        return TimetableProfile{
            "11111111-1111-4111-8111-111111111101",
            "默认",
            {
                {1, "08:30", "09:15"},
                {2, "09:20", "10:05"},
                {3, "10:15", "11:00"},
                {4, "11:05", "11:50"},
                {5, "14:30", "15:15"},
                {6, "15:20", "16:05"},
                {7, "16:15", "17:00"},
                {8, "17:05", "17:50"},
                {9, "18:30", "19:15"},
                {10, "19:20", "20:05"},
                {11, "20:15", "21:00"},
                {12, "21:05", "21:50"},
                {13, "21:35", "22:20"},
            },
            true,
            45
        };
    }

    static TimetableProfile earlyDefault() {
        return TimetableProfile{
            "11111111-1111-4111-8111-111111111102",
            "早读作息 (08:00 开始)",
            {
                {1, "08:00", "08:45"},
                {2, "08:50", "09:35"},
                {3, "10:05", "10:50"},
                {4, "10:55", "11:40"},
                {5, "14:00", "14:45"},
                {6, "14:50", "15:35"},
                {7, "15:55", "16:40"},
                {8, "16:45", "17:30"},
                {9, "18:30", "19:15"},
                {10, "19:20", "20:05"},
                {11, "20:10", "20:55"},
                {12, "21:00", "21:45"},
            },
            true,
            45
        };
    }
};

inline void to_json(nlohmann::json& j, const TimetableProfile& p) {
    j = nlohmann::json{
        {"id", p.id},
        {"name", p.name},
        {"sections", p.sections},
        {"fixedDuration", p.fixedDuration},
        {"sectionDurationMinutes", p.sectionDurationMinutes},
    };
}

inline void from_json(const nlohmann::json& j, TimetableProfile& p) {
    auto idStr = json_util::optString(j, "id");
    p.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    p.name = json_util::getString(j, "name", "默认");
    p.sections.clear();
    if (auto it = j.find("sections"); it != j.end() && it->is_array()) {
        for (const auto& item : *it) {
            p.sections.push_back(item.get<SectionTime>());
        }
    }
    p.fixedDuration = json_util::getBool(j, "fixedDuration", true);
    p.sectionDurationMinutes = json_util::getInt(j, "sectionDurationMinutes", 45);
}

} // namespace classflow
