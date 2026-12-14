#pragma once

#include "core/models/EditingScope.h"
#include "core/models/Semester.h"
#include <nlohmann/json.hpp>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>

namespace classflow::mcp {

class MCPError : public std::runtime_error {
public:
    using std::runtime_error::runtime_error;
};

void validateToolArguments(const std::string& toolName, const nlohmann::json& arguments);
void validateDateIso(const std::string& value);
void validateTimeHHMM(const std::string& value);
void validateDateTimeFlex(const std::string& value);

EditingScope parseEditingScope(const nlohmann::json& arguments, EditingScope defaultValue = EditingScope::All);
std::optional<std::string> nullableStringField(const char* key,
                                               const nlohmann::json& arguments,
                                               const std::optional<std::string>& oldVal);
int intFieldInRange(const char* key, const nlohmann::json& arguments, int oldVal, int minVal, int maxVal);
std::optional<std::set<int>> intSetField(const char* key,
                                         const nlohmann::json& arguments,
                                         const std::optional<std::set<int>>& oldVal,
                                         int minVal,
                                         int maxVal);

void applyRecurrenceFields(const nlohmann::json& arguments,
                           std::optional<std::string>& frequency,
                           std::optional<std::set<int>>& days,
                           std::optional<std::set<int>>& weeks,
                           std::optional<std::string>& endType,
                           std::optional<std::string>& until,
                           std::optional<int>& count,
                           const std::string& start,
                           const Semester& semester);

std::string resolveColorHex(const std::optional<std::string>& color);

} // namespace classflow::mcp
