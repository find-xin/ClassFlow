#pragma once

#include "core/models/AppSettings.h"
#include "core/models/CalendarEvent.h"
#include "core/models/CalendarMapping.h"
#include "core/models/Course.h"
#include "core/models/FocusSession.h"
#include "core/models/JsonHelpers.h"
#include "core/models/PomodoroTask.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/SyncModels.h"
#include "core/models/TimetableProfile.h"
#include <map>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct CalendarImportReceipt {
    std::string digest;
    std::string result;

    bool operator==(const CalendarImportReceipt&) const = default;
};

inline void to_json(nlohmann::json& j, const CalendarImportReceipt& r) {
    j = nlohmann::json{{"digest", r.digest}, {"result", r.result}};
}

inline void from_json(const nlohmann::json& j, CalendarImportReceipt& r) {
    r.digest = json_util::getString(j, "digest");
    r.result = json_util::getString(j, "result");
}

struct DatabasePayload {
    std::vector<Semester> semesters;
    std::vector<Course> courses;
    std::vector<ScheduleException> exceptions;
    AppSettings settings;
    std::vector<CalendarMapping> calendarMappings;
    std::vector<TimetableProfile> timetableProfiles = {
        TimetableProfile::standardDefault(),
        TimetableProfile::earlyDefault(),
    };
    std::optional<std::string> activeProfileId;
    std::vector<PomodoroTask> pomodoroTasks;
    std::vector<PomodoroRecord> pomodoroRecords;
    std::vector<CalendarEvent> calendarEvents;
    std::vector<SyncTombstone> tombstones;
    std::optional<std::string> syncDeviceId;
    std::optional<int> syncSequence;
    std::optional<std::map<std::string, int>> syncPeerSequences;
    std::optional<FocusSession> focusSession;
    std::optional<std::map<std::string, CalendarImportReceipt>> calendarImportReceipts;

    bool operator==(const DatabasePayload&) const = default;
};

inline void to_json(nlohmann::json& j, const DatabasePayload& p) {
    j = nlohmann::json{
        {"semesters", p.semesters},
        {"courses", p.courses},
        {"exceptions", p.exceptions},
        {"settings", p.settings},
        {"calendarMappings", p.calendarMappings},
        {"timetableProfiles", p.timetableProfiles},
        {"pomodoroTasks", p.pomodoroTasks},
        {"pomodoroRecords", p.pomodoroRecords},
        {"calendarEvents", p.calendarEvents},
        {"tombstones", p.tombstones},
    };
    json_util::putOpt(j, "activeProfileId", p.activeProfileId);
    json_util::putOpt(j, "syncDeviceId", p.syncDeviceId);
    json_util::putOpt(j, "syncSequence", p.syncSequence);
    json_util::putOpt(j, "syncPeerSequences", p.syncPeerSequences);
    json_util::putOpt(j, "focusSession", p.focusSession);
    json_util::putOpt(j, "calendarImportReceipts", p.calendarImportReceipts);
}

inline void from_json(const nlohmann::json& j, DatabasePayload& p) {
    p = DatabasePayload{};
    if (!j.is_object()) {
        throw std::runtime_error("DatabasePayload root must be a JSON object");
    }
    if (auto it = j.find("semesters"); it != j.end() && !it->is_null()) {
        p.semesters = it->get<std::vector<Semester>>();
    }
    if (auto it = j.find("courses"); it != j.end() && !it->is_null()) {
        p.courses = it->get<std::vector<Course>>();
    }
    if (auto it = j.find("exceptions"); it != j.end() && !it->is_null()) {
        p.exceptions = it->get<std::vector<ScheduleException>>();
    }
    if (auto it = j.find("settings"); it != j.end() && !it->is_null()) {
        p.settings = it->get<AppSettings>();
    }
    if (auto it = j.find("calendarMappings"); it != j.end() && !it->is_null()) {
        p.calendarMappings = it->get<std::vector<CalendarMapping>>();
    }
    if (auto it = j.find("timetableProfiles"); it != j.end() && !it->is_null()) {
        p.timetableProfiles = it->get<std::vector<TimetableProfile>>();
    }
    p.activeProfileId = json_util::optString(j, "activeProfileId");
    if (auto it = j.find("pomodoroTasks"); it != j.end() && !it->is_null()) {
        p.pomodoroTasks = it->get<std::vector<PomodoroTask>>();
    }
    if (auto it = j.find("pomodoroRecords"); it != j.end() && !it->is_null()) {
        p.pomodoroRecords = it->get<std::vector<PomodoroRecord>>();
    }
    if (auto it = j.find("calendarEvents"); it != j.end() && !it->is_null()) {
        p.calendarEvents = it->get<std::vector<CalendarEvent>>();
    }
    if (auto it = j.find("tombstones"); it != j.end() && !it->is_null()) {
        p.tombstones = it->get<std::vector<SyncTombstone>>();
    }
    p.syncDeviceId = json_util::optString(j, "syncDeviceId");
    p.syncSequence = json_util::optInt(j, "syncSequence");
    if (auto it = j.find("syncPeerSequences"); it != j.end() && it->is_object()) {
        std::map<std::string, int> seqs;
        for (auto& [k, v] : it->items()) {
            if (v.is_number_integer()) seqs[k] = v.get<int>();
        }
        p.syncPeerSequences = std::move(seqs);
    }
    if (auto it = j.find("focusSession"); it != j.end() && it->is_object()) {
        p.focusSession = it->get<FocusSession>();
    }
    if (auto it = j.find("calendarImportReceipts"); it != j.end() && it->is_object()) {
        std::map<std::string, CalendarImportReceipt> receipts;
        for (auto& [k, v] : it->items()) {
            receipts[k] = v.get<CalendarImportReceipt>();
        }
        p.calendarImportReceipts = std::move(receipts);
    }
}

} // namespace classflow
