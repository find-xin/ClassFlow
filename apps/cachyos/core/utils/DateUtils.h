#pragma once

#include <chrono>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>
#include <string_view>

namespace classflow {

// Apple Cocoa reference epoch: 2001-01-01T00:00:00Z in Unix seconds
constexpr double kAppleReferenceEpochOffsetSeconds = 978307200.0;

std::optional<std::chrono::sys_days> parseIsoDate(std::string_view s);
std::string formatIsoDate(std::chrono::sys_days day);
int isoDayOfWeek(std::chrono::sys_days day); // 1 = Monday .. 7 = Sunday
std::chrono::sys_days addDays(std::chrono::sys_days day, int delta);
std::chrono::sys_days addYears(std::chrono::sys_days day, int years);

std::optional<int> parseClockMinutes(std::string_view s);
std::string formatClockMinutes(int minutes);

std::optional<std::chrono::system_clock::time_point> parseIsoTimestamp(std::string_view s);
std::optional<std::chrono::system_clock::time_point> parseJsonTimestamp(const nlohmann::json& j);
std::string formatIsoTimestampUtc(std::chrono::system_clock::time_point tp);

std::pair<std::string, int> localDateAndMinutes(std::chrono::system_clock::time_point tp,
                                                std::string_view timeZoneId);
std::string localDateString(std::chrono::system_clock::time_point tp,
                            std::string_view timeZoneId);
std::chrono::system_clock::time_point localDateTimeToTimePoint(std::string_view dateIso,
                                                               int minutes,
                                                               std::string_view timeZoneId);

} // namespace classflow
