#pragma once

#include "core/models/JsonHelpers.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include <chrono>
#include <nlohmann/json.hpp>
#include <string>

namespace classflow {

struct CalendarMapping {
    std::string id = generateUuid();
    std::string semesterId;
    std::string courseId;
    std::string scheduleId;
    std::string occurrenceDate;
    int startSection = 1;
    int endSection = 1;
    std::string externalEventId;
    std::string contentHash;
    std::string lastSyncedAt = formatIsoTimestampUtc(std::chrono::system_clock::now());

    bool operator==(const CalendarMapping&) const = default;

    std::string logicalKey() const {
        return courseId + "_" + occurrenceDate + "_" + std::to_string(startSection) + "_" + std::to_string(endSection);
    }
};

inline void to_json(nlohmann::json& j, const CalendarMapping& m) {
    j = nlohmann::json{
        {"id", m.id},
        {"semesterId", m.semesterId},
        {"courseId", m.courseId},
        {"scheduleId", m.scheduleId},
        {"occurrenceDate", m.occurrenceDate},
        {"startSection", m.startSection},
        {"endSection", m.endSection},
        {"externalEventId", m.externalEventId},
        {"contentHash", m.contentHash},
        {"lastSyncedAt", m.lastSyncedAt},
    };
}

inline void from_json(const nlohmann::json& j, CalendarMapping& m) {
    auto idStr = json_util::optString(j, "id");
    m.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    m.semesterId = json_util::getString(j, "semesterId");
    m.courseId = json_util::getString(j, "courseId");
    m.scheduleId = json_util::getString(j, "scheduleId");
    m.occurrenceDate = json_util::getString(j, "occurrenceDate");
    m.startSection = json_util::getInt(j, "startSection", 1);
    m.endSection = json_util::getInt(j, "endSection", 1);
    m.externalEventId = json_util::getString(j, "externalEventId");
    m.contentHash = json_util::getString(j, "contentHash");
    m.lastSyncedAt = json_util::getString(j, "lastSyncedAt");
}

} // namespace classflow
