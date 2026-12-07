#pragma once

#include "core/models/JsonHelpers.h"
#include "core/utils/Uuid.h"
#include <algorithm>
#include <nlohmann/json.hpp>
#include <optional>
#include <set>
#include <string>
#include <vector>

namespace classflow {

struct CalendarEvent {
    std::string id = generateUuid();
    std::string calendarId = generateUuid();
    std::optional<std::string> semesterId;
    std::string title;
    std::string startTime;
    std::string endTime;
    bool isAllDay = false;
    std::optional<std::string> timeMode;
    std::optional<std::string> location;
    std::optional<std::string> description;
    std::optional<std::string> recurrenceRule;
    std::string color = "#FF5A5F";
    std::optional<int> startSection;
    std::optional<int> endSection;
    std::optional<int> alertMinutesBefore;
    std::optional<bool> reminderConfigured = true;
    std::optional<std::string> frequency = "none";
    std::optional<std::set<int>> customWeeks;
    std::optional<std::set<int>> customDaysOfWeek;
    std::optional<std::string> startDate;
    std::optional<std::string> endDate;
    std::optional<int> intervalWeeks = 1;
    std::optional<std::string> endRepeatType = "never";
    std::optional<std::string> endRepeatUntil;
    std::optional<int> endRepeatCount;
    std::vector<std::string> excludedDates;

    bool operator==(const CalendarEvent&) const = default;

    void setAlertMinutesBefore(std::optional<int> minutes) {
        alertMinutesBefore = minutes;
        reminderConfigured = true;
    }

    void normalizeExcludedDates() {
        std::set<std::string> uniq(excludedDates.begin(), excludedDates.end());
        excludedDates.assign(uniq.begin(), uniq.end());
    }

    CalendarEvent preservingLegacyReminder(const CalendarEvent& local) const {
        if (reminderConfigured == true || alertMinutesBefore.has_value()) {
            return *this;
        }
        CalendarEvent result = *this;
        result.alertMinutesBefore = local.alertMinutesBefore;
        result.reminderConfigured = local.reminderConfigured;
        return result;
    }

    CalendarEvent preservingExclusions(const CalendarEvent& local) const {
        CalendarEvent result = *this;
        std::set<std::string> merged(excludedDates.begin(), excludedDates.end());
        merged.insert(local.excludedDates.begin(), local.excludedDates.end());
        result.excludedDates.assign(merged.begin(), merged.end());
        return result;
    }
};

inline void to_json(nlohmann::json& j, const CalendarEvent& e) {
    j = nlohmann::json{
        {"id", e.id},
        {"calendarId", e.calendarId},
        {"title", e.title},
        {"startTime", e.startTime},
        {"endTime", e.endTime},
        {"isAllDay", e.isAllDay},
        {"color", e.color},
        {"excludedDates", e.excludedDates},
    };
    json_util::putOpt(j, "semesterId", e.semesterId);
    json_util::putOpt(j, "timeMode", e.timeMode);
    json_util::putOpt(j, "location", e.location);
    json_util::putOpt(j, "description", e.description);
    json_util::putOpt(j, "recurrenceRule", e.recurrenceRule);
    json_util::putOpt(j, "startSection", e.startSection);
    json_util::putOpt(j, "endSection", e.endSection);
    if (e.alertMinutesBefore.has_value()) {
        j["alertMinutesBefore"] = *e.alertMinutesBefore;
    } else if (e.reminderConfigured == true) {
        j["alertMinutesBefore"] = nullptr;
    }
    json_util::putOpt(j, "reminderConfigured", e.reminderConfigured);
    json_util::putOpt(j, "frequency", e.frequency);
    json_util::putIntSetOpt(j, "customWeeks", e.customWeeks);
    json_util::putIntSetOpt(j, "customDaysOfWeek", e.customDaysOfWeek);
    json_util::putOpt(j, "startDate", e.startDate);
    json_util::putOpt(j, "endDate", e.endDate);
    json_util::putOpt(j, "intervalWeeks", e.intervalWeeks);
    json_util::putOpt(j, "endRepeatType", e.endRepeatType);
    json_util::putOpt(j, "endRepeatUntil", e.endRepeatUntil);
    json_util::putOpt(j, "endRepeatCount", e.endRepeatCount);
}

inline void from_json(const nlohmann::json& j, CalendarEvent& e) {
    auto idStr = json_util::optString(j, "id");
    e.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    auto calStr = json_util::optString(j, "calendarId");
    e.calendarId = (calStr && isValidUuid(*calStr)) ? *calStr : generateUuid();
    auto semStr = json_util::optString(j, "semesterId");
    if (semStr && !semStr->empty()) {
        e.semesterId = parseOrDeriveUuid(*semStr);
    } else {
        e.semesterId = std::nullopt;
    }

    e.title = j.at("title").get<std::string>();
    e.startTime = j.at("startTime").get<std::string>();
    e.endTime = j.at("endTime").get<std::string>();
    e.isAllDay = json_util::getBool(j, "isAllDay", false);
    e.timeMode = json_util::optString(j, "timeMode");
    e.location = json_util::optString(j, "location");
    e.description = json_util::optString(j, "description");
    e.recurrenceRule = json_util::optString(j, "recurrenceRule");
    e.color = json_util::getString(j, "color", "#FF5A5F");
    e.startSection = json_util::optInt(j, "startSection");
    e.endSection = json_util::optInt(j, "endSection");
    e.alertMinutesBefore = json_util::optInt(j, "alertMinutesBefore");
    if (auto rc = json_util::optBool(j, "reminderConfigured")) {
        e.reminderConfigured = rc;
    } else if (j.contains("alertMinutesBefore")) {
        e.reminderConfigured = true;
    } else {
        e.reminderConfigured = std::nullopt;
    }
    e.frequency = json_util::optString(j, "frequency").value_or("none");
    e.customWeeks = json_util::optIntSet(j, "customWeeks");
    e.customDaysOfWeek = json_util::optIntSet(j, "customDaysOfWeek");
    e.startDate = json_util::optString(j, "startDate");
    e.endDate = json_util::optString(j, "endDate");
    e.intervalWeeks = json_util::optInt(j, "intervalWeeks");
    e.endRepeatType = json_util::optString(j, "endRepeatType");
    e.endRepeatUntil = json_util::optString(j, "endRepeatUntil");
    e.endRepeatCount = json_util::optInt(j, "endRepeatCount");
    e.excludedDates = json_util::getStringVec(j, "excludedDates");
    e.normalizeExcludedDates();
}

} // namespace classflow
