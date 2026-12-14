#pragma once

#include "core/models/DatabasePayload.h"
#include <chrono>
#include <nlohmann/json.hpp>
#include <string>

namespace classflow {

class WaybarStatusFormatter {
public:
    static nlohmann::json formatStatus(
        const DatabasePayload& payload,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now());

    static std::string formatJsonLine(
        const DatabasePayload& payload,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now());
};

} // namespace classflow
