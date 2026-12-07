#pragma once

#include "core/models/JsonHelpers.h"
#include <algorithm>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct TimelineItem {
    enum class SourceType { Course, CalendarEvent };
    enum class OccurrenceStatus { Normal, Cancelled, Rescheduled, Makeup };

    std::string id;
    SourceType sourceType = SourceType::Course;
    std::optional<std::string> courseId;
    std::optional<std::string> scheduleId;
    std::optional<std::string> calendarEventId;
    std::string title;
    std::optional<std::string> location;
    std::optional<std::string> recurrenceOriginDate;
    std::string date;
    int dayOfWeek = 1;
    int startSection = 1;
    int endSection = 1;
    std::optional<std::string> startTime;
    std::optional<std::string> endTime;
    int weekNumber = 1;
    bool isCurrentWeek = true;
    OccurrenceStatus status = OccurrenceStatus::Normal;
    std::string color = "#4F46E5";
    std::optional<std::string> teacher;
    std::optional<std::string> notes;
    std::optional<double> credit;
    bool isAllDay = false;
    bool hasConflict = false;
    std::vector<std::string> conflictingItemIds;
    bool isRecurring = false;

    bool operator==(const TimelineItem&) const = default;

    int sectionSpan() const { return std::max(1, endSection - startSection + 1); }

    static std::string sourceTypeToString(SourceType st) {
        return st == SourceType::Course ? "course" : "calendarEvent";
    }
    static SourceType sourceTypeFromString(std::string_view s) {
        return s == "calendarEvent" ? SourceType::CalendarEvent : SourceType::Course;
    }
    static std::string statusToString(OccurrenceStatus st) {
        switch (st) {
        case OccurrenceStatus::Normal: return "normal";
        case OccurrenceStatus::Cancelled: return "cancelled";
        case OccurrenceStatus::Rescheduled: return "rescheduled";
        case OccurrenceStatus::Makeup: return "makeup";
        }
        return "normal";
    }
    static OccurrenceStatus statusFromString(std::string_view s) {
        if (s == "cancelled") return OccurrenceStatus::Cancelled;
        if (s == "rescheduled") return OccurrenceStatus::Rescheduled;
        if (s == "makeup") return OccurrenceStatus::Makeup;
        return OccurrenceStatus::Normal;
    }
};

inline void to_json(nlohmann::json& j, const TimelineItem& t) {
    j = nlohmann::json{
        {"id", t.id},
        {"sourceType", TimelineItem::sourceTypeToString(t.sourceType)},
        {"title", t.title},
        {"date", t.date},
        {"dayOfWeek", t.dayOfWeek},
        {"startSection", t.startSection},
        {"endSection", t.endSection},
        {"weekNumber", t.weekNumber},
        {"isCurrentWeek", t.isCurrentWeek},
        {"status", TimelineItem::statusToString(t.status)},
        {"color", t.color},
        {"isAllDay", t.isAllDay},
        {"hasConflict", t.hasConflict},
        {"conflictingItemIds", t.conflictingItemIds},
        {"isRecurring", t.isRecurring},
    };
    json_util::putOpt(j, "courseId", t.courseId);
    json_util::putOpt(j, "scheduleId", t.scheduleId);
    json_util::putOpt(j, "calendarEventId", t.calendarEventId);
    json_util::putOpt(j, "location", t.location);
    json_util::putOpt(j, "recurrenceOriginDate", t.recurrenceOriginDate);
    json_util::putOpt(j, "startTime", t.startTime);
    json_util::putOpt(j, "endTime", t.endTime);
    json_util::putOpt(j, "teacher", t.teacher);
    json_util::putOpt(j, "notes", t.notes);
    json_util::putOpt(j, "credit", t.credit);
}

inline void from_json(const nlohmann::json& j, TimelineItem& t) {
    t.id = j.at("id").get<std::string>();
    t.sourceType = TimelineItem::sourceTypeFromString(json_util::getString(j, "sourceType", "course"));
    t.courseId = json_util::optString(j, "courseId");
    t.scheduleId = json_util::optString(j, "scheduleId");
    t.calendarEventId = json_util::optString(j, "calendarEventId");
    t.title = j.at("title").get<std::string>();
    t.location = json_util::optString(j, "location");
    t.recurrenceOriginDate = json_util::optString(j, "recurrenceOriginDate");
    t.date = json_util::getString(j, "date");
    t.dayOfWeek = json_util::getInt(j, "dayOfWeek", 1);
    t.startSection = json_util::getInt(j, "startSection", 1);
    t.endSection = json_util::getInt(j, "endSection", 1);
    t.startTime = json_util::optString(j, "startTime");
    t.endTime = json_util::optString(j, "endTime");
    t.weekNumber = json_util::getInt(j, "weekNumber", 1);
    t.isCurrentWeek = json_util::getBool(j, "isCurrentWeek", true);
    t.status = TimelineItem::statusFromString(json_util::getString(j, "status", "normal"));
    t.color = json_util::getString(j, "color", "#4F46E5");
    t.teacher = json_util::optString(j, "teacher");
    t.notes = json_util::optString(j, "notes");
    t.credit = json_util::optDouble(j, "credit");
    t.isAllDay = json_util::getBool(j, "isAllDay", false);
    t.hasConflict = json_util::getBool(j, "hasConflict", false);
    t.conflictingItemIds = json_util::getStringVec(j, "conflictingItemIds");
    t.isRecurring = json_util::getBool(j, "isRecurring", false);
}

} // namespace classflow
