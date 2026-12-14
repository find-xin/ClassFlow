#pragma once

#include "core/models/DatabasePayload.h"
#include <chrono>
#include <nlohmann/json.hpp>
#include <string>

namespace classflow {

/// Rich JSON snapshot consumed by the Plasma widget. The Waybar formatter is
/// intentionally terse; the desktop widget needs the ongoing/next/later cards.
class WidgetDataFormatter {
public:
    static nlohmann::json format(
        const DatabasePayload& payload,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now());

    static std::string formatJsonLine(
        const DatabasePayload& payload,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now());
};

} // namespace classflow
