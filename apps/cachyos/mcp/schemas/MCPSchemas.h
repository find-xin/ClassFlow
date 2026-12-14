#pragma once

#include <nlohmann/json.hpp>
#include <optional>
#include <string>
#include <vector>

namespace classflow::mcp {

std::vector<nlohmann::json> allToolDefinitions();
std::optional<nlohmann::json> findToolSchema(const std::string& name);

} // namespace classflow::mcp
