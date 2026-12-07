#pragma once

#include <string_view>

namespace classflow {

constexpr std::string_view kAppVersion = "1.2.0";
constexpr std::string_view kProtocolVersion = "2025-06-18";

std::string_view coreVersion();

} // namespace classflow
