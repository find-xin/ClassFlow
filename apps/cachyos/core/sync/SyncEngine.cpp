#include "core/sync/SyncEngine.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <cstdio>
#include <set>
#include <stdexcept>

namespace classflow {

namespace {

std::string formatRevisionFileName(int sequence, const std::string& opId) {
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%06d_", sequence);
    return std::string(buf) + toUpperAscii(opId) + ".json";
}

std::set<std::string> buildLowerTombstoneIds(const std::vector<SyncTombstone>& tombstones) {
    std::set<std::string> ids;
    for (const auto& t : tombstones) {
        ids.insert(toLowerAscii(t.entityId));
    }
    return ids;
}

bool containsIdCI(const std::set<std::string>& lowerSet, const std::string& id) {
    return lowerSet.count(toLowerAscii(id)) > 0;
}

std::string normalizedScheduleMeta(const std::optional<std::string>& value) {
    return value ? toLowerAscii(trimAscii(*value)) : std::string();
}

std::set<int> expandedScheduleWeeks(const WeekPattern& pattern) {
    int maxWeek = std::max(1, pattern.endWeek);
    if (pattern.customWeeks.has_value()) {
        for (int week : *pattern.customWeeks) maxWeek = std::max(maxWeek, week);
    }
    maxWeek = std::min(60, maxWeek);
    std::set<int> weeks;
    for (int week = 1; week <= maxWeek; ++week) {
        if (pattern.isActive(week, maxWeek)) weeks.insert(week);
    }
    return weeks;
}

bool schedulesCanMerge(const CourseSchedule& a, const CourseSchedule& b) {
    if (a.dayOfWeek != b.dayOfWeek) return false;
    if (std::max(a.startSection, b.startSection) > std::min(a.endSection, b.endSection)) return false;
    if (normalizedScheduleMeta(a.classroom) != normalizedScheduleMeta(b.classroom)) return false;
    if (normalizedScheduleMeta(a.teacher) != normalizedScheduleMeta(b.teacher)) return false;
    if (normalizedScheduleMeta(a.customStartTime) != normalizedScheduleMeta(b.customStartTime)) return false;
    if (normalizedScheduleMeta(a.customEndTime) != normalizedScheduleMeta(b.customEndTime)) return false;
    const auto weeksA = expandedScheduleWeeks(a.weekPattern);
    const auto weeksB = expandedScheduleWeeks(b.weekPattern);
    for (int week : weeksB) {
        if (weeksA.count(week) > 0) return true;
    }
    return false;
}

std::optional<int> revisionSequenceFromKey(const std::string& key) {
    const auto slash = key.find_last_of('/');
    const std::string name = slash == std::string::npos ? key : key.substr(slash + 1);
    if (name.size() < 6) return std::nullopt;
    int sequence = 0;
    for (size_t i = 0; i < 6; ++i) {
        if (name[i] < '0' || name[i] > '9') return std::nullopt;
        sequence = sequence * 10 + (name[i] - '0');
    }
    return sequence;
}

std::set<int> mergedScheduleWeeks(const CourseSchedule& a, const CourseSchedule& b) {
    auto weeks = expandedScheduleWeeks(a.weekPattern);
    const auto other = expandedScheduleWeeks(b.weekPattern);
    weeks.insert(other.begin(), other.end());
    return weeks;
}

std::vector<SectionTime> syncStandardSections() {
    return {
        {1, "08:30", "09:15"},
        {2, "09:20", "10:05"},
        {3, "10:15", "11:00"},
        {4, "11:05", "11:50"},
        {5, "14:30", "15:15"},
        {6, "15:20", "16:05"},
        {7, "16:15", "17:00"},
        {8, "17:05", "17:50"},
        {9, "18:30", "19:15"},
        {10, "19:20", "20:05"},
        {11, "20:15", "21:00"},
        {12, "21:05", "21:50"},
    };
}

} // namespace

SyncEngine::SyncEngine(std::string deviceId,
                       std::string deviceName,
                       int initialSequence,
                       std::map<std::string, int> initialPeerSequences,
                       std::string lastPublishedStateFingerprint)
    : deviceId_(deviceId.empty() ? ("dev_" + toLowerAscii(generateUuid().substr(0, 8))) : std::move(deviceId)),
      deviceName_(std::move(deviceName)),
      localSequence_(initialSequence),
      peerSequences_(std::move(initialPeerSequences)),
      lastPublishedStateFingerprint_(std::move(lastPublishedStateFingerprint)) {}

std::vector<SyncTombstone> SyncEngine::garbageCollectTombstones(
    const std::vector<SyncTombstone>& tombstones,
    std::chrono::system_clock::time_point referenceDate) {
    int64_t refMs = std::chrono::duration_cast<std::chrono::milliseconds>(referenceDate.time_since_epoch()).count();
    int64_t cutoff = refMs - static_cast<int64_t>(kTombstoneRetentionDays) * 86400LL * 1000LL;
    std::vector<SyncTombstone> active;
    active.reserve(tombstones.size());
    for (const auto& t : tombstones) {
        if (t.deletedAt >= cutoff) active.push_back(t);
    }
    if (active.size() > kMaxTombstonesCount) {
        std::sort(active.begin(), active.end(), [](const SyncTombstone& a, const SyncTombstone& b) {
            return a.deletedAt > b.deletedAt;
        });
        active.resize(kMaxTombstonesCount);
    }
    return active;
}

void SyncEngine::queueInitialDataIfNeeded(
    const std::vector<Course>& courses,
    const std::vector<ScheduleException>& exceptions,
    const std::vector<Semester>& semesters,
    const std::vector<CalendarEvent>& calendarEvents,
    const std::vector<PomodoroTask>& pomodoroTasks,
    const std::vector<PomodoroRecord>& pomodoroRecords,
    const std::vector<TimetableProfile>& timetableProfiles) {
    if (localSequence_ != 0 || !pendingOperations_.empty()) return;

    for (const auto& s : semesters) {
        recordOperation("INSERT", "semester", s.id, nlohmann::json(s).dump());
    }
    for (const auto& c : courses) {
        recordOperation("INSERT", "course", c.id, nlohmann::json(c).dump());
    }
    for (const auto& e : exceptions) {
        recordOperation("INSERT", "exception", e.id, nlohmann::json(e).dump());
    }
    for (const auto& ev : calendarEvents) {
        recordOperation("INSERT", "calendarEvent", ev.id, nlohmann::json(ev).dump());
    }
    for (const auto& pt : pomodoroTasks) {
        recordOperation("INSERT", "pomodoroTask", pt.id, nlohmann::json(pt).dump());
    }
    for (const auto& pr : pomodoroRecords) {
        recordOperation("INSERT", "pomodoroRecord", pr.id, nlohmann::json(pr).dump());
    }
    for (const auto& pp : timetableProfiles) {
        recordOperation("INSERT", "timetableProfile", pp.id, nlohmann::json(pp).dump());
    }
}

SyncOperation SyncEngine::recordOperation(
    const std::string& action,
    const std::string& entityType,
    const std::string& entityId,
    const std::optional<std::string>& payloadJson) {
    ++localSequence_;
    auto vectorClock = peerSequences_;
    vectorClock[deviceId_] = localSequence_;

    SyncOperation op;
    op.opId = generateUuid();
    op.deviceId = deviceId_;
    op.sequence = localSequence_;
    op.timestamp = formatIsoTimestampUtc(std::chrono::system_clock::now());
    op.entityType = entityType;
    op.entityId = entityId;
    op.action = action;
    op.payloadJson = payloadJson;
    op.clientVectorClock = std::move(vectorClock);
    pendingOperations_.push_back(op);
    return op;
}

SyncEngine::SyncSummary SyncEngine::executeSync(
    StorageProvider& storage,
    std::vector<Course>& courses,
    std::vector<ScheduleException>& exceptions) {
    std::vector<Semester> semesters;
    std::vector<CalendarEvent> events;
    std::vector<PomodoroTask> tasks;
    std::vector<PomodoroRecord> records;
    std::vector<TimetableProfile> profiles;
    std::vector<SyncTombstone> tombstones;
    return executeSync(storage, courses, exceptions, semesters, events, tasks, records, profiles, tombstones);
}

SyncEngine::SyncSummary SyncEngine::executeSync(
    StorageProvider& storage,
    std::vector<Course>& courses,
    std::vector<ScheduleException>& exceptions,
    std::vector<Semester>& semesters,
    std::vector<CalendarEvent>& calendarEvents) {
    std::vector<PomodoroTask> tasks;
    std::vector<PomodoroRecord> records;
    std::vector<TimetableProfile> profiles;
    std::vector<SyncTombstone> tombstones;
    return executeSync(storage, courses, exceptions, semesters, calendarEvents, tasks, records, profiles, tombstones);
}

SyncEngine::SyncSummary SyncEngine::executeSync(
    StorageProvider& storage,
    std::vector<Course>& courses,
    std::vector<ScheduleException>& exceptions,
    std::vector<Semester>& semesters,
    std::vector<CalendarEvent>& calendarEvents,
    std::vector<PomodoroTask>& pomodoroTasks,
    std::vector<PomodoroRecord>& pomodoroRecords,
    std::vector<TimetableProfile>& timetableProfiles,
    std::vector<SyncTombstone>& tombstones) {
    SyncSummary summary;

    // 1. Register self in global device registry
    const std::string registryPath = "global/device_registry.json";
    DeviceRegistry registry;
    try {
        auto regData = storage.readObject(registryPath);
        registry = nlohmann::json::parse(regData).get<DeviceRegistry>();
    } catch (...) {
    }
    if (registry.devices.find(deviceId_) == registry.devices.end() ||
        registry.devices[deviceId_] != deviceName_) {
        registry.devices[deviceId_] = deviceName_;
        storage.writeObject(registryPath, nlohmann::json(registry).dump(2));
    }

    auto stateFingerprint = [&]() {
        nlohmann::json j;
        j["courses"] = courses;
        j["exceptions"] = exceptions;
        j["semesters"] = semesters;
        j["calendarEvents"] = calendarEvents;
        j["pomodoroTasks"] = pomodoroTasks;
        j["pomodoroRecords"] = pomodoroRecords;
        j["timetableProfiles"] = timetableProfiles;
        j["tombstones"] = tombstones;
        return sha256Hex(j.dump());
    };

    // 2. Upload pending operations
    std::string latestRevFile = "revisions/latest.json";
    size_t uploadedThisRound = 0;
    const bool uploadedLocalOps = !pendingOperations_.empty();
    int publishedSequence = localSequence_;
    if (uploadedLocalOps) {
        // Snapshot the upload batch before touching the network/storage. Any
        // operation queued while this batch is uploading stays pending and is
        // never advertised as part of the published revision.
        const auto batch = pendingOperations_;
        pendingOperations_.clear();
        try {
            for (const auto& op : batch) {
                std::string revName = formatRevisionFileName(op.sequence, op.opId);
                std::string revPath = "devices/" + deviceId_ + "/revisions/" + revName;
                storage.writeObject(revPath, nlohmann::json(op).dump(2));
                ++summary.uploadedOperationsCount;
                ++uploadedThisRound;
            }
            const auto& latestOp = batch.back();
            latestRevFile = "revisions/" + formatRevisionFileName(latestOp.sequence, latestOp.opId);
            publishedSequence = latestOp.sequence;
        } catch (...) {
            // Keep the batch (and anything queued meanwhile) for the next retry.
            pendingOperations_.insert(pendingOperations_.begin(), batch.begin(), batch.end());
            throw;
        }
    }

    const std::string preSyncFingerprint = stateFingerprint();
    bool hasPublishedToStorage = !lastPublishedStateFingerprint_.empty();
    bool needsBootstrapPublish = false;
    if (!uploadedLocalOps && !hasPublishedToStorage) {
        bool ownManifestExists = false;
        try {
            (void)storage.readObject("devices/" + deviceId_ + "/device_manifest.json");
            ownManifestExists = true;
        } catch (...) {
        }
        if (!ownManifestExists) {
            needsBootstrapPublish = true;
            if (localSequence_ == 0) localSequence_ = 1;
        } else {
            hasPublishedToStorage = true;
        }
    }

    // Direct array/tombstone mutations made without recordOperation (legacy
    // peers and tests) still publish once; a normal idle sync does not bump
    // the sequence or rewrite its snapshot/manifest.
    bool hasUnqueuedLocalMutations = false;
    if (!uploadedLocalOps && !needsBootstrapPublish && hasPublishedToStorage
        && !lastPublishedStateFingerprint_.empty()
        && preSyncFingerprint != lastPublishedStateFingerprint_) {
        hasUnqueuedLocalMutations = true;
        ++localSequence_;
    }
    if (!uploadedLocalOps) publishedSequence = localSequence_;

    tombstones = garbageCollectTombstones(tombstones);

    // 3. Ingest peers
    for (const auto& [peerId, _] : registry.devices) {
        if (peerId == deviceId_) continue;

        std::optional<DeviceSyncManifest> peerManifest;
        try {
            auto pmData = storage.readObject("devices/" + peerId + "/device_manifest.json");
            peerManifest = nlohmann::json::parse(pmData).get<DeviceSyncManifest>();
        } catch (...) {
        }

        bool hasNeverSynced = (peerSequences_.find(peerId) == peerSequences_.end());
        int lastSeenSeq = hasNeverSynced ? 0 : peerSequences_[peerId];
        int peerSeq = peerManifest ? peerManifest->latestSequence : (hasNeverSynced ? 1 : 0);

        if (peerSeq > lastSeenSeq || hasNeverSynced) {
            std::string snapRel = (peerManifest && peerManifest->snapshotFile)
                                      ? *peerManifest->snapshotFile
                                      : "snapshots/snapshot.json";
            try {
                auto snapData = storage.readObject("devices/" + peerId + "/" + snapRel);
                auto peerSnapshot = nlohmann::json::parse(snapData).get<DeviceSnapshot>();
                applyPeerSnapshot(peerSnapshot, courses, exceptions, semesters, calendarEvents,
                                  pomodoroTasks, pomodoroRecords, timetableProfiles, tombstones);
                ++summary.downloadedPeerOperationsCount;
                lastSeenSeq = std::max(lastSeenSeq, peerSnapshot.sequence);
            } catch (...) {
            }

            try {
                auto revObjects = storage.listObjects("devices/" + peerId + "/revisions/");
                std::sort(revObjects.begin(), revObjects.end(),
                          [](const StorageObjectSummary& a, const StorageObjectSummary& b) {
                              return a.key < b.key;
                          });
                for (const auto& obj : revObjects) {
                    if (auto sequence = revisionSequenceFromKey(obj.key);
                        sequence.has_value() && *sequence <= lastSeenSeq) {
                        continue;
                    }
                    try {
                        auto revData = storage.readObject(obj.key);
                        auto peerOp = nlohmann::json::parse(revData).get<SyncOperation>();
                        if (peerOp.sequence <= lastSeenSeq) continue;
                        applyPeerOperation(peerOp, courses, exceptions, semesters, calendarEvents,
                                           pomodoroTasks, pomodoroRecords, timetableProfiles, tombstones);
                        ++summary.downloadedPeerOperationsCount;
                    } catch (...) {
                    }
                }
            } catch (...) {
            }

            peerSequences_[peerId] = peerManifest ? peerManifest->latestSequence : std::max(lastSeenSeq, 1);
        }
    }

    // 4. Publish authoritative local snapshot/manifest only when needed.
    if (uploadedLocalOps || needsBootstrapPublish || hasUnqueuedLocalMutations) {
        std::string snapshotFile = "snapshots/snapshot.json";
        if (uploadedThisRound > 100 || (publishedSequence > 0 && publishedSequence % 100 == 0)) {
            snapshotFile = "snapshots/snapshot_seq" + std::to_string(publishedSequence) + ".json";
        }

        DeviceSyncManifest manifest;
        manifest.schemaVersion = 1;
        manifest.deviceId = deviceId_;
        manifest.deviceName = deviceName_;
        manifest.clientVersion = "1.2.0";
        manifest.lastUpdated = formatIsoTimestampUtc(std::chrono::system_clock::now());
        manifest.latestSequence = publishedSequence;
        manifest.latestRevisionFile = latestRevFile;
        manifest.snapshotFile = snapshotFile;
        storage.writeObject("devices/" + deviceId_ + "/device_manifest.json", nlohmann::json(manifest).dump(2));

        DeviceSnapshot snapshot;
        snapshot.deviceId = deviceId_;
        snapshot.sequence = publishedSequence;
        snapshot.courses = courses;
        snapshot.exceptions = exceptions;
        snapshot.semesters = semesters;
        snapshot.calendarEvents = calendarEvents;
        snapshot.pomodoroTasks = pomodoroTasks;
        snapshot.pomodoroRecords = pomodoroRecords;
        snapshot.timetableProfiles = timetableProfiles;
        snapshot.tombstones = tombstones;
        std::string snapDump = nlohmann::json(snapshot).dump(2);
        storage.writeObject("devices/" + deviceId_ + "/" + snapshotFile, snapDump);
        if (snapshotFile != "snapshots/snapshot.json") {
            storage.writeObject("devices/" + deviceId_ + "/snapshots/snapshot.json", snapDump);
        }
        hasPublishedToStorage = true;
        summary.snapshotPublished = true;
    }

    if (hasPublishedToStorage) {
        lastPublishedStateFingerprint_ = stateFingerprint();
    }

    summary.activeCoursesCount = static_cast<int>(courses.size());
    return summary;
}

SyncEngine::SyncSummary SyncEngine::executeForcePull(
    StorageProvider& storage,
    std::vector<Course>& courses,
    std::vector<ScheduleException>& exceptions,
    std::vector<Semester>& semesters,
    std::vector<CalendarEvent>& calendarEvents,
    std::vector<PomodoroTask>& pomodoroTasks,
    std::vector<PomodoroRecord>& pomodoroRecords,
    std::vector<TimetableProfile>& timetableProfiles,
    std::vector<SyncTombstone>& tombstones) {
    DeviceRegistry registry;
    try {
        auto regData = storage.readObject("global/device_registry.json");
        registry = nlohmann::json::parse(regData).get<DeviceRegistry>();
    } catch (...) {
        throw std::runtime_error("无法读取云端设备注册表");
    }

    std::optional<DeviceSnapshot> bestSnapshot;
    std::string bestPeerId;
    int bestPeerSeq = 0;
    bool bestHasCourses = false;
    auto bestUpdatedAt = std::chrono::system_clock::time_point::min();
    int bestCourseCount = -1;

    for (const auto& [peerId, _] : registry.devices) {
        if (peerId == deviceId_) continue;
        std::optional<DeviceSyncManifest> peerManifest;
        try {
            auto mData = storage.readObject("devices/" + peerId + "/device_manifest.json");
            peerManifest = nlohmann::json::parse(mData).get<DeviceSyncManifest>();
        } catch (...) {
        }
        std::string snapPath = "devices/" + peerId + "/" +
                               ((peerManifest && peerManifest->snapshotFile) ? *peerManifest->snapshotFile
                                                                             : "snapshots/snapshot.json");
        DeviceSnapshot snap;
        try {
            auto sData = storage.readObject(snapPath);
            snap = nlohmann::json::parse(sData).get<DeviceSnapshot>();
        } catch (...) {
            continue;
        }

        bool hasCourses = !snap.courses.empty();
        auto updatedAt = std::chrono::system_clock::time_point::min();
        if (peerManifest && !peerManifest->lastUpdated.empty()) {
            if (auto tp = parseIsoTimestamp(peerManifest->lastUpdated)) {
                updatedAt = *tp;
            }
        }
        int peerSeq = std::max(peerManifest ? peerManifest->latestSequence : 0, snap.sequence);

        bool isBetter = false;
        if (!bestSnapshot.has_value()) {
            isBetter = true;
        } else if (hasCourses != bestHasCourses) {
            isBetter = hasCourses;
        } else if (updatedAt != bestUpdatedAt) {
            isBetter = (updatedAt > bestUpdatedAt);
        } else if (peerSeq != bestPeerSeq) {
            isBetter = (peerSeq > bestPeerSeq);
        } else {
            isBetter = (static_cast<int>(snap.courses.size()) > bestCourseCount);
        }

        if (isBetter) {
            bestSnapshot = std::move(snap);
            bestPeerId = peerId;
            bestPeerSeq = peerSeq;
            bestHasCourses = hasCourses;
            bestUpdatedAt = updatedAt;
            bestCourseCount = static_cast<int>(bestSnapshot->courses.size());
        }
    }

    if (!bestSnapshot.has_value()) {
        throw std::runtime_error("未在云端找到其他设备的有效快照");
    }

    tombstones = garbageCollectTombstones(bestSnapshot->tombstones);
    auto tombstoneIds = buildLowerTombstoneIds(tombstones);

    courses.clear();
    for (auto c : bestSnapshot->courses) {
        if (containsIdCI(tombstoneIds, c.id)) continue;
        c.schedules.erase(std::remove_if(c.schedules.begin(), c.schedules.end(),
                                         [&](const CourseSchedule& s) { return containsIdCI(tombstoneIds, s.id); }),
                          c.schedules.end());
        courses.push_back(std::move(c));
    }

    exceptions.clear();
    for (const auto& ex : bestSnapshot->exceptions) {
        if (!containsIdCI(tombstoneIds, ex.id) && !containsIdCI(tombstoneIds, ex.scheduleId)) {
            exceptions.push_back(ex);
        }
    }

    if (!bestSnapshot->semesters.empty()) {
        semesters = bestSnapshot->semesters;
    }

    std::map<std::string, CalendarEvent> exclusionSources;
    for (const auto& ev : calendarEvents) {
        std::string key = toLowerAscii(ev.id);
        if (exclusionSources.find(key) == exclusionSources.end()) {
            exclusionSources[key] = ev;
        }
    }
    calendarEvents.clear();
    for (const auto& ev : bestSnapshot->calendarEvents) {
        if (containsIdCI(tombstoneIds, ev.id)) continue;
        auto it = exclusionSources.find(toLowerAscii(ev.id));
        if (it != exclusionSources.end()) {
            calendarEvents.push_back(ev.preservingExclusions(it->second));
        } else {
            calendarEvents.push_back(ev);
        }
    }

    pomodoroTasks.clear();
    for (const auto& pt : bestSnapshot->pomodoroTasks) {
        if (!containsIdCI(tombstoneIds, pt.id)) pomodoroTasks.push_back(pt);
    }

    pomodoroRecords.clear();
    for (const auto& pr : bestSnapshot->pomodoroRecords) {
        if (!containsIdCI(tombstoneIds, pr.id)) pomodoroRecords.push_back(pr);
    }

    if (!bestSnapshot->timetableProfiles.empty()) {
        timetableProfiles.clear();
        for (const auto& pp : bestSnapshot->timetableProfiles) {
            if (!containsIdCI(tombstoneIds, pp.id)) timetableProfiles.push_back(pp);
        }
    }

    pendingOperations_.clear();
    if (!bestPeerId.empty()) {
        peerSequences_[bestPeerId] = std::max(peerSequences_[bestPeerId], bestPeerSeq);
    }
    ++localSequence_;

    const std::string snapFile = "snapshots/snapshot.json";
    DeviceSnapshot snapshot;
    snapshot.deviceId = deviceId_;
    snapshot.sequence = localSequence_;
    snapshot.courses = courses;
    snapshot.exceptions = exceptions;
    snapshot.semesters = semesters;
    snapshot.calendarEvents = calendarEvents;
    snapshot.pomodoroTasks = pomodoroTasks;
    snapshot.pomodoroRecords = pomodoroRecords;
    snapshot.timetableProfiles = timetableProfiles;
    snapshot.tombstones = tombstones;
    storage.writeObject("devices/" + deviceId_ + "/" + snapFile, nlohmann::json(snapshot).dump(2));

    DeviceSyncManifest manifest;
    manifest.schemaVersion = 1;
    manifest.deviceId = deviceId_;
    manifest.deviceName = deviceName_;
    manifest.clientVersion = "1.2.0";
    manifest.lastUpdated = formatIsoTimestampUtc(std::chrono::system_clock::now());
    manifest.latestSequence = localSequence_;
    manifest.latestRevisionFile = "revisions/latest.json";
    manifest.snapshotFile = snapFile;
    storage.writeObject("devices/" + deviceId_ + "/device_manifest.json", nlohmann::json(manifest).dump(2));

    SyncSummary summary;
    summary.uploadedOperationsCount = 1;
    summary.downloadedPeerOperationsCount = static_cast<int>(courses.size());
    summary.activeCoursesCount = static_cast<int>(courses.size());
    summary.snapshotPublished = true;

    {
        nlohmann::json j;
        j["courses"] = courses;
        j["exceptions"] = exceptions;
        j["semesters"] = semesters;
        j["calendarEvents"] = calendarEvents;
        j["pomodoroTasks"] = pomodoroTasks;
        j["pomodoroRecords"] = pomodoroRecords;
        j["timetableProfiles"] = timetableProfiles;
        j["tombstones"] = tombstones;
        lastPublishedStateFingerprint_ = sha256Hex(j.dump());
    }
    return summary;
}

void SyncEngine::applyPeerSnapshot(
    const DeviceSnapshot& snapshot,
    std::vector<Course>& courses,
    std::vector<ScheduleException>& exceptions,
    std::vector<Semester>& semesters,
    std::vector<CalendarEvent>& calendarEvents,
    std::vector<PomodoroTask>& pomodoroTasks,
    std::vector<PomodoroRecord>& pomodoroRecords,
    std::vector<TimetableProfile>& timetableProfiles,
    std::vector<SyncTombstone>& tombstones) {
    // 1. Merge tombstones
    auto validPeerTombstones = garbageCollectTombstones(snapshot.tombstones);
    for (const auto& pt : validPeerTombstones) {
        auto it = std::find_if(tombstones.begin(), tombstones.end(), [&](const SyncTombstone& t) {
            return equalsIgnoreCase(t.entityId, pt.entityId);
        });
        if (it != tombstones.end()) {
            if (pt.deletedAt > it->deletedAt) *it = pt;
        } else {
            tombstones.push_back(pt);
        }
    }
    tombstones = garbageCollectTombstones(tombstones);
    auto tombstoneIds = buildLowerTombstoneIds(tombstones);

    // 2. Purge local tombstoned entities
    courses.erase(std::remove_if(courses.begin(), courses.end(),
                                 [&](const Course& c) { return containsIdCI(tombstoneIds, c.id); }),
                  courses.end());
    for (auto& c : courses) {
        c.schedules.erase(std::remove_if(c.schedules.begin(), c.schedules.end(),
                                         [&](const CourseSchedule& s) { return containsIdCI(tombstoneIds, s.id); }),
                          c.schedules.end());
    }
    exceptions.erase(std::remove_if(exceptions.begin(), exceptions.end(),
                                    [&](const ScheduleException& ex) {
                                        return containsIdCI(tombstoneIds, ex.id) ||
                                               containsIdCI(tombstoneIds, ex.scheduleId);
                                    }),
                     exceptions.end());
    calendarEvents.erase(std::remove_if(calendarEvents.begin(), calendarEvents.end(),
                                        [&](const CalendarEvent& ev) { return containsIdCI(tombstoneIds, ev.id); }),
                         calendarEvents.end());
    pomodoroTasks.erase(std::remove_if(pomodoroTasks.begin(), pomodoroTasks.end(),
                                       [&](const PomodoroTask& pt) { return containsIdCI(tombstoneIds, pt.id); }),
                        pomodoroTasks.end());
    pomodoroRecords.erase(std::remove_if(pomodoroRecords.begin(), pomodoroRecords.end(),
                                         [&](const PomodoroRecord& pr) { return containsIdCI(tombstoneIds, pr.id); }),
                          pomodoroRecords.end());
    timetableProfiles.erase(std::remove_if(timetableProfiles.begin(), timetableProfiles.end(),
                                           [&](const TimetableProfile& pp) { return containsIdCI(tombstoneIds, pp.id); }),
                            timetableProfiles.end());

    // 3. Merge Semesters
    auto stdSections = syncStandardSections();
    std::map<std::string, std::string> semesterIdMap;
    for (const auto& ps : snapshot.semesters) {
        if (containsIdCI(tombstoneIds, ps.id)) continue;
        std::string psName = trimAscii(ps.name);

        auto byId = std::find_if(semesters.begin(), semesters.end(),
                                 [&](const Semester& s) { return equalsIgnoreCase(s.id, ps.id); });
        if (byId != semesters.end()) {
            semesterIdMap[toLowerAscii(ps.id)] = byId->id;
            byId->totalWeeks = std::max(byId->totalWeeks, ps.totalWeeks);
            bool isCurDefault = byId->sections.empty() || byId->sections == stdSections;
            if (!ps.sections.empty() && (isCurDefault || ps.sections != byId->sections)) {
                byId->sections = ps.sections;
            }
            if (byId->sections.empty()) {
                byId->sections = ps.sections.empty() ? stdSections : ps.sections;
            }
            continue;
        }

        auto byName = std::find_if(semesters.begin(), semesters.end(),
                                   [&](const Semester& s) { return trimAscii(s.name) == psName; });
        if (byName != semesters.end()) {
            semesterIdMap[toLowerAscii(ps.id)] = byName->id;
            byName->totalWeeks = std::max(byName->totalWeeks, ps.totalWeeks);
            bool isCurDefault = byName->sections.empty() || byName->sections == stdSections;
            if (!ps.sections.empty() && (isCurDefault || ps.sections != byName->sections)) {
                byName->sections = ps.sections;
            }
            if (byName->sections.empty()) {
                byName->sections = ps.sections.empty() ? stdSections : ps.sections;
            }
            continue;
        }

        Semester newSem = ps;
        if (newSem.sections.empty()) newSem.sections = stdSections;
        semesterIdMap[toLowerAscii(ps.id)] = newSem.id;
        semesters.push_back(std::move(newSem));
    }

    auto resolveSemId = [&](const std::string& rawSemId) -> std::string {
        auto it = semesterIdMap.find(toLowerAscii(rawSemId));
        if (it != semesterIdMap.end()) return it->second;
        for (const auto& s : semesters) {
            if (equalsIgnoreCase(s.id, rawSemId)) return s.id;
        }
        if (!semesters.empty()) return semesters.front().id;
        return rawSemId;
    };

    // 4. Merge Courses
    auto mergeSchedulesInto = [&](std::vector<CourseSchedule>& targetSchedules, const std::vector<CourseSchedule>& peerSchedules) {
        std::set<std::string> knownIds;
        for (const auto& s : targetSchedules) knownIds.insert(toLowerAscii(s.id));

        for (const auto& s : peerSchedules) {
            if (containsIdCI(tombstoneIds, s.id)) continue;
            // Same schedule UUID means the same logical session even if its day/sections
            // were edited elsewhere; update in place instead of letting overlap merge drop it.
            auto sameIdIt = std::find_if(targetSchedules.begin(), targetSchedules.end(),
                                         [&](const CourseSchedule& existing) {
                                             return equalsIgnoreCase(existing.id, s.id);
                                         });
            if (sameIdIt != targetSchedules.end()) {
                CourseSchedule updated = s;
                if (!updated.classroom || trimAscii(*updated.classroom).empty()) {
                    updated.classroom = sameIdIt->classroom;
                }
                if (!updated.teacher || trimAscii(*updated.teacher).empty()) {
                    updated.teacher = sameIdIt->teacher;
                }
                if (updated.weekPattern.type == WeekPattern::Type::Custom &&
                    !updated.weekPattern.customWeeks.has_value()) {
                    updated.weekPattern = sameIdIt->weekPattern;
                }
                *sameIdIt = std::move(updated);
                continue;
            }
            auto overlapIt = std::find_if(targetSchedules.begin(), targetSchedules.end(), [&](const CourseSchedule& existing) {
                return schedulesCanMerge(existing, s);
            });
            if (overlapIt != targetSchedules.end()) {
                overlapIt->startSection = std::min(overlapIt->startSection, s.startSection);
                overlapIt->endSection = std::max(overlapIt->endSection, s.endSection);
                if (!overlapIt->classroom || overlapIt->classroom->empty()) {
                    overlapIt->classroom = s.classroom;
                }
                if (!overlapIt->teacher || overlapIt->teacher->empty()) {
                    overlapIt->teacher = s.teacher;
                }
                const auto merged = mergedScheduleWeeks(*overlapIt, s);
                overlapIt->weekPattern = WeekPattern::custom(
                    std::vector<int>(merged.begin(), merged.end()));
            } else if (knownIds.count(toLowerAscii(s.id)) == 0) {
                targetSchedules.push_back(s);
                knownIds.insert(toLowerAscii(s.id));
            }
        }
    };

    for (const auto& pc : snapshot.courses) {
        if (containsIdCI(tombstoneIds, pc.id)) continue;
        std::string resolvedSemId = resolveSemId(pc.semesterId);
        std::string pcName = trimAscii(pc.name);

        auto byId = std::find_if(courses.begin(), courses.end(),
                                 [&](const Course& c) { return equalsIgnoreCase(c.id, pc.id); });
        if (byId != courses.end()) {
            byId->semesterId = resolvedSemId;
            byId->name = pc.name;
            if (pc.teacher) byId->teacher = pc.teacher;
            if (pc.credit) byId->credit = pc.credit;
            byId->color = pc.color;
            if (pc.notes) byId->notes = pc.notes;
            mergeSchedulesInto(byId->schedules, pc.schedules);
            continue;
        }

        auto byName = std::find_if(courses.begin(), courses.end(), [&](const Course& c) {
            return equalsIgnoreCase(c.semesterId, resolvedSemId) && trimAscii(c.name) == pcName;
        });
        if (byName != courses.end()) {
            if (pc.teacher && (!byName->teacher || byName->teacher->empty())) byName->teacher = pc.teacher;
            if (pc.credit && !byName->credit) byName->credit = pc.credit;
            if (pc.notes && (!byName->notes || byName->notes->empty())) byName->notes = pc.notes;
            mergeSchedulesInto(byName->schedules, pc.schedules);
            continue;
        }

        Course newC = pc;
        newC.semesterId = resolvedSemId;
        newC.schedules.erase(std::remove_if(newC.schedules.begin(), newC.schedules.end(),
                                            [&](const CourseSchedule& s) { return containsIdCI(tombstoneIds, s.id); }),
                             newC.schedules.end());
        courses.push_back(std::move(newC));
    }

    // 5. Exceptions
    for (const auto& pe : snapshot.exceptions) {
        if (containsIdCI(tombstoneIds, pe.id) || containsIdCI(tombstoneIds, pe.scheduleId)) continue;
        bool exists = std::any_of(exceptions.begin(), exceptions.end(), [&](const ScheduleException& e) {
            return equalsIgnoreCase(e.id, pe.id);
        });
        if (!exists) exceptions.push_back(pe);
    }

    // 6. Calendar events
    for (const auto& pev : snapshot.calendarEvents) {
        if (containsIdCI(tombstoneIds, pev.id)) continue;
        std::optional<std::string> resolvedSemId = pev.semesterId;
        if (pev.semesterId) {
            resolvedSemId = resolveSemId(*pev.semesterId);
        }
        auto it = std::find_if(calendarEvents.begin(), calendarEvents.end(), [&](const CalendarEvent& ev) {
            return equalsIgnoreCase(ev.id, pev.id);
        });
        if (it != calendarEvents.end()) {
            CalendarEvent merged = pev.preservingLegacyReminder(*it).preservingExclusions(*it);
            merged.semesterId = resolvedSemId;
            *it = std::move(merged);
        } else {
            CalendarEvent newEv = pev;
            newEv.semesterId = resolvedSemId;
            calendarEvents.push_back(std::move(newEv));
        }
    }

    // 7. Pomodoro tasks
    for (const auto& pt : snapshot.pomodoroTasks) {
        if (containsIdCI(tombstoneIds, pt.id)) continue;
        std::optional<std::string> resolvedSemId = pt.semesterId;
        if (pt.semesterId) resolvedSemId = resolveSemId(*pt.semesterId);
        std::string ptTitle = trimAscii(pt.title);

        auto byId = std::find_if(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
            return equalsIgnoreCase(t.id, pt.id);
        });
        if (byId != pomodoroTasks.end()) {
            byId->semesterId = resolvedSemId;
            if (pt.isCompleted) {
                byId->isCompleted = true;
                byId->completedAt = pt.completedAt;
            }
            byId->completedPomodoros = std::max(byId->completedPomodoros, pt.completedPomodoros);
            byId->totalFocusMinutes = std::max(byId->totalFocusMinutes, pt.totalFocusMinutes);
            continue;
        }

        auto byTitle = std::find_if(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
            bool sameSem = (!resolvedSemId && !t.semesterId) ||
                           (resolvedSemId && t.semesterId && equalsIgnoreCase(*resolvedSemId, *t.semesterId));
            return sameSem && trimAscii(t.title) == ptTitle;
        });
        if (byTitle != pomodoroTasks.end()) {
            if (pt.isCompleted) {
                byTitle->isCompleted = true;
                byTitle->completedAt = pt.completedAt;
            }
            byTitle->completedPomodoros = std::max(byTitle->completedPomodoros, pt.completedPomodoros);
            byTitle->totalFocusMinutes = std::max(byTitle->totalFocusMinutes, pt.totalFocusMinutes);
            continue;
        }

        PomodoroTask newT = pt;
        newT.semesterId = resolvedSemId;
        pomodoroTasks.push_back(std::move(newT));
    }

    // 8. Pomodoro records
    for (const auto& pr : snapshot.pomodoroRecords) {
        if (containsIdCI(tombstoneIds, pr.id)) continue;
        bool exists = std::any_of(pomodoroRecords.begin(), pomodoroRecords.end(), [&](const PomodoroRecord& r) {
            return equalsIgnoreCase(r.id, pr.id);
        });
        if (!exists) pomodoroRecords.push_back(pr);
    }

    // 9. Timetable profiles
    for (const auto& pp : snapshot.timetableProfiles) {
        if (containsIdCI(tombstoneIds, pp.id)) continue;
        auto it = std::find_if(timetableProfiles.begin(), timetableProfiles.end(), [&](const TimetableProfile& p) {
            return equalsIgnoreCase(p.id, pp.id);
        });
        if (it != timetableProfiles.end()) {
            *it = pp;
        } else {
            timetableProfiles.push_back(pp);
        }
    }
}

void SyncEngine::applyPeerOperation(
    const SyncOperation& op,
    std::vector<Course>& courses,
    std::vector<ScheduleException>& exceptions,
    std::vector<Semester>& semesters,
    std::vector<CalendarEvent>& calendarEvents,
    std::vector<PomodoroTask>& pomodoroTasks,
    std::vector<PomodoroRecord>& pomodoroRecords,
    std::vector<TimetableProfile>& timetableProfiles,
    std::vector<SyncTombstone>& tombstones) {
    if (op.entityType == "course") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerCourse = nlohmann::json::parse(*op.payloadJson).get<Course>();
            bool exists = std::any_of(courses.begin(), courses.end(), [&](const Course& c) {
                return equalsIgnoreCase(c.id, peerCourse.id);
            });
            if (!exists) courses.push_back(std::move(peerCourse));
        } else if (op.action == "UPDATE" && op.payloadJson) {
            auto peerCourse = nlohmann::json::parse(*op.payloadJson).get<Course>();
            std::set<std::string> deletedSchedIds;
            for (const auto& t : tombstones) {
                if (t.entityType == "schedule" || t.entityType == "courseSchedule") {
                    deletedSchedIds.insert(toLowerAscii(t.entityId));
                }
            }
            std::vector<CourseSchedule> activePeerSchedules;
            for (const auto& s : peerCourse.schedules) {
                if (!containsIdCI(deletedSchedIds, s.id)) activePeerSchedules.push_back(s);
            }
            auto it = std::find_if(courses.begin(), courses.end(), [&](const Course& c) {
                return equalsIgnoreCase(c.id, peerCourse.id);
            });
            if (it != courses.end()) {
                it->name = peerCourse.name;
                if (peerCourse.teacher) it->teacher = peerCourse.teacher;
                it->color = peerCourse.color;
                if (!activePeerSchedules.empty() || peerCourse.schedules.empty()) {
                    it->schedules = std::move(activePeerSchedules);
                }
            } else {
                // Delete vs Modify conflict: Modify wins
                peerCourse.schedules = std::move(activePeerSchedules);
                courses.push_back(std::move(peerCourse));
            }
        } else if (op.action == "DELETE") {
            courses.erase(std::remove_if(courses.begin(), courses.end(), [&](const Course& c) {
                              return equalsIgnoreCase(c.id, op.entityId);
                          }),
                          courses.end());
            tombstones.push_back(SyncTombstone{op.entityId, "course"});
        }
    } else if (op.entityType == "schedule" || op.entityType == "courseSchedule") {
        if (op.action == "DELETE") {
            for (auto& c : courses) {
                c.schedules.erase(std::remove_if(c.schedules.begin(), c.schedules.end(), [&](const CourseSchedule& s) {
                                      return equalsIgnoreCase(s.id, op.entityId);
                                  }),
                                  c.schedules.end());
            }
            exceptions.erase(std::remove_if(exceptions.begin(), exceptions.end(), [&](const ScheduleException& ex) {
                                 return equalsIgnoreCase(ex.scheduleId, op.entityId);
                             }),
                             exceptions.end());
            tombstones.push_back(SyncTombstone{op.entityId, op.entityType});
        }
    } else if (op.entityType == "exception") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerEx = nlohmann::json::parse(*op.payloadJson).get<ScheduleException>();
            bool exists = std::any_of(exceptions.begin(), exceptions.end(), [&](const ScheduleException& e) {
                return equalsIgnoreCase(e.id, peerEx.id);
            });
            if (!exists) exceptions.push_back(std::move(peerEx));
        } else if (op.action == "DELETE") {
            exceptions.erase(std::remove_if(exceptions.begin(), exceptions.end(), [&](const ScheduleException& e) {
                                 return equalsIgnoreCase(e.id, op.entityId);
                             }),
                             exceptions.end());
            tombstones.push_back(SyncTombstone{op.entityId, "exception"});
        }
    } else if (op.entityType == "semester") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerSem = nlohmann::json::parse(*op.payloadJson).get<Semester>();
            bool exists = std::any_of(semesters.begin(), semesters.end(), [&](const Semester& s) {
                return equalsIgnoreCase(s.id, peerSem.id);
            });
            if (!exists) semesters.push_back(std::move(peerSem));
        } else if (op.action == "UPDATE" && op.payloadJson) {
            auto peerSem = nlohmann::json::parse(*op.payloadJson).get<Semester>();
            auto it = std::find_if(semesters.begin(), semesters.end(), [&](const Semester& s) {
                return equalsIgnoreCase(s.id, peerSem.id);
            });
            if (it != semesters.end()) *it = peerSem;
            else semesters.push_back(std::move(peerSem));
        } else if (op.action == "DELETE") {
            semesters.erase(std::remove_if(semesters.begin(), semesters.end(), [&](const Semester& s) {
                                return equalsIgnoreCase(s.id, op.entityId);
                            }),
                            semesters.end());
            tombstones.push_back(SyncTombstone{op.entityId, "semester"});
        }
    } else if (op.entityType == "calendarEvent") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerEv = nlohmann::json::parse(*op.payloadJson).get<CalendarEvent>();
            bool exists = std::any_of(calendarEvents.begin(), calendarEvents.end(), [&](const CalendarEvent& ev) {
                return equalsIgnoreCase(ev.id, peerEv.id);
            });
            if (!exists) calendarEvents.push_back(std::move(peerEv));
        } else if (op.action == "UPDATE" && op.payloadJson) {
            auto peerEv = nlohmann::json::parse(*op.payloadJson).get<CalendarEvent>();
            auto it = std::find_if(calendarEvents.begin(), calendarEvents.end(), [&](const CalendarEvent& ev) {
                return equalsIgnoreCase(ev.id, peerEv.id);
            });
            if (it != calendarEvents.end()) {
                *it = peerEv.preservingLegacyReminder(*it).preservingExclusions(*it);
            } else {
                calendarEvents.push_back(std::move(peerEv));
            }
        } else if (op.action == "DELETE") {
            calendarEvents.erase(std::remove_if(calendarEvents.begin(), calendarEvents.end(), [&](const CalendarEvent& ev) {
                                     return equalsIgnoreCase(ev.id, op.entityId);
                                 }),
                                 calendarEvents.end());
            tombstones.push_back(SyncTombstone{op.entityId, "calendarEvent"});
        }
    } else if (op.entityType == "pomodoroTask") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerTask = nlohmann::json::parse(*op.payloadJson).get<PomodoroTask>();
            bool exists = std::any_of(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
                return equalsIgnoreCase(t.id, peerTask.id);
            });
            if (!exists) pomodoroTasks.push_back(std::move(peerTask));
        } else if (op.action == "UPDATE" && op.payloadJson) {
            auto peerTask = nlohmann::json::parse(*op.payloadJson).get<PomodoroTask>();
            auto it = std::find_if(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
                return equalsIgnoreCase(t.id, peerTask.id);
            });
            if (it != pomodoroTasks.end()) {
                if (peerTask.isCompleted) {
                    it->isCompleted = true;
                    it->completedAt = peerTask.completedAt;
                }
                it->completedPomodoros = std::max(it->completedPomodoros, peerTask.completedPomodoros);
                it->totalFocusMinutes = std::max(it->totalFocusMinutes, peerTask.totalFocusMinutes);
            } else {
                pomodoroTasks.push_back(std::move(peerTask));
            }
        } else if (op.action == "DELETE") {
            pomodoroTasks.erase(std::remove_if(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
                                    return equalsIgnoreCase(t.id, op.entityId);
                                }),
                                pomodoroTasks.end());
            tombstones.push_back(SyncTombstone{op.entityId, "pomodoroTask"});
        }
    } else if (op.entityType == "pomodoroRecord") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerRec = nlohmann::json::parse(*op.payloadJson).get<PomodoroRecord>();
            bool exists = std::any_of(pomodoroRecords.begin(), pomodoroRecords.end(), [&](const PomodoroRecord& r) {
                return equalsIgnoreCase(r.id, peerRec.id);
            });
            if (!exists) pomodoroRecords.push_back(std::move(peerRec));
        }
    } else if (op.entityType == "timetableProfile") {
        if ((op.action == "INSERT" || op.action == "UPDATE") && op.payloadJson) {
            auto peerProf = nlohmann::json::parse(*op.payloadJson).get<TimetableProfile>();
            auto it = std::find_if(timetableProfiles.begin(), timetableProfiles.end(), [&](const TimetableProfile& p) {
                return equalsIgnoreCase(p.id, peerProf.id);
            });
            if (it != timetableProfiles.end()) *it = peerProf;
            else timetableProfiles.push_back(std::move(peerProf));
        } else if (op.action == "DELETE") {
            timetableProfiles.erase(std::remove_if(timetableProfiles.begin(), timetableProfiles.end(), [&](const TimetableProfile& p) {
                                        return equalsIgnoreCase(p.id, op.entityId);
                                    }),
                                    timetableProfiles.end());
            tombstones.push_back(SyncTombstone{op.entityId, "timetableProfile"});
        }
    }
}

std::vector<CourseSchedule> SyncEngine::consolidateSchedules(const std::vector<CourseSchedule>& schedules) {
    if (schedules.size() <= 1) return schedules;
    std::map<int, std::vector<CourseSchedule>> grouped;
    for (const auto& s : schedules) grouped[s.dayOfWeek].push_back(s);

    std::vector<CourseSchedule> result;
    for (auto& [day, dayScheds] : grouped) {
        std::sort(dayScheds.begin(), dayScheds.end(), [](const CourseSchedule& a, const CourseSchedule& b) {
            return a.startSection < b.startSection;
        });
        size_t i = 0;
        while (i < dayScheds.size()) {
            CourseSchedule current = dayScheds[i];
            bool mergedAny = false;
            size_t j = i + 1;
            while (j < dayScheds.size()) {
                const auto& cand = dayScheds[j];
                if (schedulesCanMerge(current, cand)) {
                    const auto mergedWeeks = mergedScheduleWeeks(current, cand);
                    current.startSection = std::min(current.startSection, cand.startSection);
                    current.endSection = std::max(current.endSection, cand.endSection);
                    if (!current.classroom || current.classroom->empty()) {
                        current.classroom = cand.classroom;
                    }
                    if (!current.teacher || current.teacher->empty()) {
                        current.teacher = cand.teacher;
                    }
                    current.weekPattern = WeekPattern::custom(
                        std::vector<int>(mergedWeeks.begin(), mergedWeeks.end()));
                    dayScheds.erase(dayScheds.begin() + static_cast<ptrdiff_t>(j));
                    dayScheds[i] = current;
                    mergedAny = true;
                } else {
                    ++j;
                }
            }
            if (!mergedAny) {
                result.push_back(std::move(current));
                ++i;
            }
        }
    }

    std::sort(result.begin(), result.end(), [](const CourseSchedule& a, const CourseSchedule& b) {
        if (a.dayOfWeek != b.dayOfWeek) return a.dayOfWeek < b.dayOfWeek;
        return a.startSection < b.startSection;
    });
    return result;
}

std::vector<Course> SyncEngine::consolidateCourses(const std::vector<Course>& courses) {
    if (courses.size() <= 1) {
        auto out = courses;
        for (auto& c : out) c.schedules = consolidateSchedules(c.schedules);
        return out;
    }
    std::map<std::string, std::vector<Course>> grouped;
    std::vector<std::string> order;
    for (const auto& c : courses) {
        std::string key = toLowerAscii(c.semesterId) + "___" + toLowerAscii(trimAscii(c.name));
        if (grouped.find(key) == grouped.end()) order.push_back(key);
        grouped[key].push_back(c);
    }

    std::vector<Course> result;
    for (const auto& key : order) {
        const auto& group = grouped[key];
        if (group.size() == 1) {
            Course c = group.front();
            c.schedules = consolidateSchedules(c.schedules);
            result.push_back(std::move(c));
        } else {
            Course first = group.front();
            std::vector<CourseSchedule> allSchedules;
            for (const auto& c : group) {
                allSchedules.insert(allSchedules.end(), c.schedules.begin(), c.schedules.end());
                if ((!first.teacher || first.teacher->empty()) && c.teacher && !c.teacher->empty()) {
                    first.teacher = c.teacher;
                }
                if ((!first.notes || first.notes->empty()) && c.notes && !c.notes->empty()) {
                    first.notes = c.notes;
                }
            }
            first.schedules = consolidateSchedules(allSchedules);
            result.push_back(std::move(first));
        }
    }
    return result;
}

} // namespace classflow
