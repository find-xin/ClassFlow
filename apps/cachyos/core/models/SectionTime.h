#pragma once

#include "core/models/JsonHelpers.h"
#include <nlohmann/json.hpp>
#include <string>

namespace classflow {

struct SectionTime {
    int section = 1;
    std::string startTime;
    std::string endTime;

    bool operator==(const SectionTime&) const = default;
};

inline void to_json(nlohmann::json& j, const SectionTime& s) {
    j = nlohmann::json{
        {"section", s.section},
        {"startTime", s.startTime},
        {"endTime", s.endTime},
    };
}

inline void from_json(const nlohmann::json& j, SectionTime& s) {
    s.section = json_util::getInt(j, "section", 1);
    s.startTime = json_util::getString(j, "startTime");
    s.endTime = json_util::getString(j, "endTime");
}

} // namespace classflow
