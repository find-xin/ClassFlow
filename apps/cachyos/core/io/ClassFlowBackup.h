#pragma once

#include "core/models/CalendarEvent.h"
#include "core/models/Course.h"
#include "core/models/JsonHelpers.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include <cstdint>
#include <map>
#include <nlohmann/json.hpp>
#include <optional>
#include <stdexcept>
#include <string>
#include <vector>

namespace classflow {

struct BackupManifest {
    int formatVersion = 2;
    std::string appVersion = "1.2.0";
    std::string exportedAt;
    std::string checksum;
    int semestersCount = 0;
    int coursesCount = 0;
    int exceptionsCount = 0;
    std::optional<int> calendarEventsCount;

    bool operator==(const BackupManifest&) const = default;
};

inline void to_json(nlohmann::json& j, const BackupManifest& m) {
    j = nlohmann::json{
        {"formatVersion", m.formatVersion},
        {"appVersion", m.appVersion},
        {"exportedAt", m.exportedAt},
        {"checksum", m.checksum},
        {"semestersCount", m.semestersCount},
        {"coursesCount", m.coursesCount},
        {"exceptionsCount", m.exceptionsCount},
    };
    json_util::putOpt(j, "calendarEventsCount", m.calendarEventsCount);
}

inline void from_json(const nlohmann::json& j, BackupManifest& m) {
    m.formatVersion = j.at("formatVersion").get<int>();
    m.appVersion = j.at("appVersion").get<std::string>();
    m.exportedAt = j.at("exportedAt").get<std::string>();
    m.checksum = j.at("checksum").get<std::string>();
    m.semestersCount = json_util::getInt(j, "semestersCount", 0);
    m.coursesCount = json_util::getInt(j, "coursesCount", 0);
    m.exceptionsCount = json_util::getInt(j, "exceptionsCount", 0);
    m.calendarEventsCount = json_util::optInt(j, "calendarEventsCount");
}

struct ClassFlowPackage {
    BackupManifest manifest;
    std::vector<Semester> semesters;
    std::vector<Course> courses;
    std::vector<ScheduleException> exceptions;
    std::map<std::string, std::string> settings;
    std::vector<CalendarEvent> calendarEvents;

    bool operator==(const ClassFlowPackage&) const = default;
};

inline void to_json(nlohmann::json& j, const ClassFlowPackage& p) {
    j = nlohmann::json{
        {"manifest", p.manifest},
        {"semesters", p.semesters},
        {"courses", p.courses},
        {"exceptions", p.exceptions},
        {"settings", p.settings},
        {"calendarEvents", p.calendarEvents},
    };
}

inline void from_json(const nlohmann::json& j, ClassFlowPackage& p) {
    p.manifest = j.at("manifest").get<BackupManifest>();
    p.semesters = j.at("semesters").get<std::vector<Semester>>();
    p.courses = j.at("courses").get<std::vector<Course>>();
    p.exceptions = j.at("exceptions").get<std::vector<ScheduleException>>();
    if (auto it = j.find("settings"); it != j.end() && it->is_object()) {
        for (auto& [k, v] : it->items()) {
            if (v.is_string()) p.settings[k] = v.get<std::string>();
            else if (v.is_boolean()) p.settings[k] = v.get<bool>() ? "true" : "false";
            else if (v.is_number()) p.settings[k] = v.dump();
        }
    }
    if (auto it = j.find("calendarEvents"); it != j.end() && it->is_array()) {
        p.calendarEvents = it->get<std::vector<CalendarEvent>>();
    }
}

struct ImportPreview {
    int semestersCount = 0;
    std::vector<std::string> semesterNames;
    int totalCoursesCount = 0;
    int newCoursesCount = 0;
    int conflictingCoursesCount = 0;
    int exceptionsCount = 0;
    int calendarEventsCount = 0;

    bool operator==(const ImportPreview&) const = default;
};

class BackupException : public std::runtime_error {
public:
    using std::runtime_error::runtime_error;
};

class ClassFlowBackupService {
public:
    std::vector<uint8_t> exportBackup(
        const std::vector<Semester>& semesters,
        const std::vector<Course>& courses,
        const std::vector<ScheduleException>& exceptions,
        const std::map<std::string, std::string>& settings = {},
        const std::vector<CalendarEvent>& calendarEvents = {}) const;

    ClassFlowPackage importBackup(const std::vector<uint8_t>& data) const;

    ImportPreview generateImportPreview(
        const ClassFlowPackage& package,
        const std::vector<Course>& existingCourses) const;
};

} // namespace classflow
