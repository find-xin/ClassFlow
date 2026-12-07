#pragma once

#include "core/models/CalendarEvent.h"
#include "core/models/Course.h"
#include "core/models/JsonHelpers.h"
#include "core/models/PomodoroTask.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/TimetableProfile.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include <chrono>
#include <cstdint>
#include <map>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct SyncStatus {
    enum class State {
        Unconfigured,
        Synced,
        Syncing,
        WaitingNetwork,
        ConflictDetected,
        SyncFailed
    };

    State state = State::Unconfigured;
    std::string detail;
    std::string lastSyncedAtText;

    bool operator==(const SyncStatus&) const = default;

    std::string displayText() const {
        switch (state) {
        case State::Unconfigured: return "未配置云同步";
        case State::Synced: return "已同步 (" + lastSyncedAtText + ")";
        case State::Syncing: return "正在同步中...";
        case State::WaitingNetwork: return "等待网络连接";
        case State::ConflictDetected: return "检测到数据冲突: " + detail;
        case State::SyncFailed: return "同步失败: " + detail;
        }
        return "未配置云同步";
    }
};

struct SyncOperation {
    std::string opId = generateUuid();
    std::string deviceId;
    int sequence = 0;
    std::string timestamp = formatIsoTimestampUtc(std::chrono::system_clock::now());
    std::string entityType;
    std::string entityId;
    std::string action; // "INSERT", "UPDATE", "DELETE"
    std::optional<std::string> payloadJson; // raw JSON bytes serialized as base64 in JSON (matching Swift Data)
    std::map<std::string, int> clientVectorClock;

    bool operator==(const SyncOperation&) const = default;
};

inline void to_json(nlohmann::json& j, const SyncOperation& op) {
    j = nlohmann::json{
        {"opId", op.opId},
        {"deviceId", op.deviceId},
        {"sequence", op.sequence},
        {"timestamp", op.timestamp},
        {"entityType", op.entityType},
        {"entityId", op.entityId},
        {"action", op.action},
        {"clientVectorClock", op.clientVectorClock},
    };
    if (op.payloadJson.has_value()) {
        j["payload"] = base64Encode(*op.payloadJson);
    }
}

inline void from_json(const nlohmann::json& j, SyncOperation& op) {
    auto idStr = json_util::optString(j, "opId");
    op.opId = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    op.deviceId = json_util::getString(j, "deviceId");
    op.sequence = json_util::getInt(j, "sequence", 0);
    op.timestamp = json_util::getString(j, "timestamp");
    op.entityType = json_util::getString(j, "entityType");
    op.entityId = json_util::getString(j, "entityId");
    op.action = json_util::getString(j, "action");
    if (auto it = j.find("payload"); it != j.end() && !it->is_null()) {
        if (it->is_string()) {
            auto s = it->get<std::string>();
            if (!s.empty() && (s.front() == '{' || s.front() == '[')) {
                op.payloadJson = s;
            } else if (auto dec = base64Decode(s)) {
                op.payloadJson = std::string(dec->begin(), dec->end());
            }
        } else if (it->is_object() || it->is_array()) {
            op.payloadJson = it->dump();
        }
    }
    op.clientVectorClock.clear();
    if (auto it = j.find("clientVectorClock"); it != j.end() && it->is_object()) {
        for (auto& [k, v] : it->items()) {
            if (v.is_number_integer()) op.clientVectorClock[k] = v.get<int>();
        }
    }
}

struct DeviceSyncManifest {
    int schemaVersion = 1;
    std::string deviceId;
    std::string deviceName = "CachyOS Desktop";
    std::string clientVersion = "1.2.0";
    std::string lastUpdated;
    int latestSequence = 0;
    std::string latestRevisionFile;
    std::optional<std::string> snapshotFile;

    bool operator==(const DeviceSyncManifest&) const = default;
};

inline void to_json(nlohmann::json& j, const DeviceSyncManifest& m) {
    j = nlohmann::json{
        {"schemaVersion", m.schemaVersion},
        {"deviceId", m.deviceId},
        {"deviceName", m.deviceName},
        {"clientVersion", m.clientVersion},
        {"lastUpdated", m.lastUpdated},
        {"latestSequence", m.latestSequence},
        {"latestRevisionFile", m.latestRevisionFile},
    };
    if (m.snapshotFile.has_value()) {
        j["snapshotFile"] = *m.snapshotFile;
    } else {
        j["snapshotFile"] = nullptr;
    }
}

inline void from_json(const nlohmann::json& j, DeviceSyncManifest& m) {
    m.schemaVersion = json_util::getInt(j, "schemaVersion", 1);
    m.deviceId = j.at("deviceId").get<std::string>();
    m.deviceName = json_util::getString(j, "deviceName", "Unknown Device");
    m.clientVersion = json_util::getString(j, "clientVersion", "1.0.0");
    m.lastUpdated = json_util::getString(j, "lastUpdated");
    m.latestSequence = json_util::getInt(j, "latestSequence", 0);
    m.latestRevisionFile = json_util::getString(j, "latestRevisionFile");
    m.snapshotFile = json_util::optString(j, "snapshotFile");
}

struct DeviceRegistry {
    std::map<std::string, std::string> devices;

    bool operator==(const DeviceRegistry&) const = default;
};

inline void to_json(nlohmann::json& j, const DeviceRegistry& r) {
    j = nlohmann::json{{"devices", r.devices}};
}

inline void from_json(const nlohmann::json& j, DeviceRegistry& r) {
    r.devices.clear();
    if (auto it = j.find("devices"); it != j.end() && it->is_object()) {
        for (auto& [k, v] : it->items()) {
            if (v.is_string()) r.devices[k] = v.get<std::string>();
        }
    }
}

struct SyncTombstone {
    std::string entityId;
    std::string entityType; // "course", "courseSchedule", "calendarEvent", "pomodoroTask", "exception", "semester", "timetableProfile"
    int64_t deletedAt = std::chrono::duration_cast<std::chrono::milliseconds>(
                            std::chrono::system_clock::now().time_since_epoch())
                            .count();

    bool operator==(const SyncTombstone&) const = default;
};

inline void to_json(nlohmann::json& j, const SyncTombstone& t) {
    j = nlohmann::json{
        {"entityId", t.entityId},
        {"entityType", t.entityType},
        {"deletedAt", t.deletedAt},
    };
}

inline void from_json(const nlohmann::json& j, SyncTombstone& t) {
    t.entityId = json_util::getString(j, "entityId");
    t.entityType = json_util::getString(j, "entityType");
    if (auto it = j.find("deletedAt"); it != j.end() && it->is_number_integer()) {
        t.deletedAt = it->get<int64_t>();
    }
}

template <typename T>
inline std::vector<T> decodeResilientArray(const nlohmann::json& j, const char* key) {
    std::vector<T> out;
    auto it = j.find(key);
    if (it == j.end() || !it->is_array()) return out;
    for (const auto& elem : *it) {
        try {
            out.push_back(elem.get<T>());
        } catch (...) {
            // Skip malformed element in distributed peer snapshot
        }
    }
    return out;
}

struct DeviceSnapshot {
    std::string deviceId;
    int sequence = 0;
    std::vector<Course> courses;
    std::vector<ScheduleException> exceptions;
    std::vector<Semester> semesters;
    std::vector<CalendarEvent> calendarEvents;
    std::vector<PomodoroTask> pomodoroTasks;
    std::vector<PomodoroRecord> pomodoroRecords;
    std::vector<TimetableProfile> timetableProfiles;
    std::vector<SyncTombstone> tombstones;

    bool operator==(const DeviceSnapshot&) const = default;
};

inline void to_json(nlohmann::json& j, const DeviceSnapshot& s) {
    j = nlohmann::json{
        {"deviceId", s.deviceId},
        {"sequence", s.sequence},
        {"courses", s.courses},
        {"exceptions", s.exceptions},
        {"semesters", s.semesters},
        {"calendarEvents", s.calendarEvents},
        {"schedules", s.calendarEvents},
        {"pomodoroTasks", s.pomodoroTasks},
        {"pomodoroRecords", s.pomodoroRecords},
        {"timetableProfiles", s.timetableProfiles},
        {"tombstones", s.tombstones},
    };
}

inline void from_json(const nlohmann::json& j, DeviceSnapshot& s) {
    s.deviceId = json_util::getString(j, "deviceId", "unknown_device");
    s.sequence = json_util::getInt(j, "sequence", 0);
    s.courses = decodeResilientArray<Course>(j, "courses");
    s.exceptions = decodeResilientArray<ScheduleException>(j, "exceptions");
    s.semesters = decodeResilientArray<Semester>(j, "semesters");
    auto evs = decodeResilientArray<CalendarEvent>(j, "calendarEvents");
    auto scheds = decodeResilientArray<CalendarEvent>(j, "schedules");
    s.calendarEvents = !evs.empty() ? std::move(evs) : std::move(scheds);
    auto tasks = decodeResilientArray<PomodoroTask>(j, "pomodoroTasks");
    auto studyTasks = decodeResilientArray<PomodoroTask>(j, "studyTasks");
    s.pomodoroTasks = !tasks.empty() ? std::move(tasks) : std::move(studyTasks);
    auto recs = decodeResilientArray<PomodoroRecord>(j, "pomodoroRecords");
    auto focusRecs = decodeResilientArray<PomodoroRecord>(j, "focusRecords");
    s.pomodoroRecords = !recs.empty() ? std::move(recs) : std::move(focusRecs);
    s.timetableProfiles = decodeResilientArray<TimetableProfile>(j, "timetableProfiles");
    s.tombstones = decodeResilientArray<SyncTombstone>(j, "tombstones");
}

} // namespace classflow
