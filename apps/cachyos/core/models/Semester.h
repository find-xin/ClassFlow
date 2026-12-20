#pragma once

#include "core/models/JsonHelpers.h"
#include "core/models/SectionTime.h"
#include "core/utils/Uuid.h"
#include <algorithm>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct Semester {
    std::string id = generateUuid();
    std::string name = "未命名学期";
    std::string startDate = "2026-09-01";
    std::string endDate = "2027-01-20";
    int totalWeeks = 20;
    bool isCurrent = false;
    std::string timeZone = "Asia/Shanghai";
    std::vector<SectionTime> sections = standardDefaultSections();

    bool operator==(const Semester&) const = default;

    static std::vector<SectionTime> standardDefaultSections() {
        return {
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
        };
    }

    std::optional<SectionTime> sectionTime(int period) const {
        for (const auto& s : sections) {
            if (s.section == period) return s;
        }
        return std::nullopt;
    }
};

inline void to_json(nlohmann::json& j, const Semester& s) {
    j = nlohmann::json{
        {"id", s.id},
        {"name", s.name},
        {"startDate", s.startDate},
        {"endDate", s.endDate},
        {"totalWeeks", s.totalWeeks},
        {"isCurrent", s.isCurrent},
        {"timeZone", s.timeZone},
        {"sections", s.sections},
    };
}

inline void from_json(const nlohmann::json& j, Semester& s) {
    auto idStr = json_util::optString(j, "id");
    s.id = (idStr && !idStr->empty()) ? parseOrDeriveUuid(*idStr) : generateUuid();
    s.name = json_util::getString(j, "name", "未命名学期");
    s.startDate = json_util::getString(j, "startDate", "2026-09-01");
    s.endDate = json_util::getString(j, "endDate", "2027-01-20");
    s.totalWeeks = std::clamp(json_util::getInt(j, "totalWeeks", 20), 1, 60);
    s.isCurrent = json_util::getBool(j, "isCurrent", false);
    s.timeZone = json_util::getString(j, "timeZone", "Asia/Shanghai");
    s.sections.clear();
    if (auto it = j.find("sections"); it != j.end() && it->is_array()) {
        for (const auto& item : *it) {
            s.sections.push_back(item.get<SectionTime>());
        }
    }
    if (s.sections.empty()) {
        s.sections = Semester::standardDefaultSections();
    }
}

} // namespace classflow
