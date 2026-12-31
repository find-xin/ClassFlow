#include "core/sync/SyncEngine.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <cstdio>
#include <set>
#include <stdexcept>
#include <tuple>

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

int scheduleMergeHorizon(const CourseSchedule& a, const CourseSchedule& b) {
    int horizon = std::max(60, std::max(a.weekPattern.endWeek, b.weekPattern.endWeek));
    if (a.weekPattern.customWeeks.has_value()) {
        for (int week : *a.weekPattern.customWeeks) horizon = std::max(horizon, week);
    }
    if (b.weekPattern.customWeeks.has_value()) {
        for (int week : *b.weekPattern.customWeeks) horizon = std::max(horizon, week);
    }
    return horizon;
}

std::set<int> expandedScheduleWeeks(const WeekPattern& pattern, int horizon = 60) {
    return pattern.expandedWeeks(horizon);
}

bool schedulesCanMerge(const CourseSchedule& a, const CourseSchedule& b) {
    if (a.dayOfWeek != b.dayOfWeek) return false;
    if (std::max(a.startSection, b.startSection) > std::min(a.endSection, b.endSection)) return false;

    const std::string roomA = normalizedScheduleMeta(a.classroom);
    const std::string roomB = normalizedScheduleMeta(b.classroom);
    if (!roomA.empty() && !roomB.empty() && roomA != roomB) return false;

    const std::string teacherA = normalizedScheduleMeta(a.teacher);
    const std::string teacherB = normalizedScheduleMeta(b.teacher);
    if (!teacherA.empty() && !teacherB.empty() && teacherA != teacherB) return false;

    if (normalizedScheduleMeta(a.customStartTime) != normalizedScheduleMeta(b.customStartTime)) return false;
    if (normalizedScheduleMeta(a.customEndTime) != normalizedScheduleMeta(b.customEndTime)) return false;

    const int horizon = scheduleMergeHorizon(a, b);
    const auto weeksA = expandedScheduleWeeks(a.weekPattern, horizon);
    const auto weeksB = expandedScheduleWeeks(b.weekPattern, horizon);
    if (weeksA.empty() || weeksB.empty()) return false;
    bool overlap = false;
    for (int week : weeksB) {
        if (weeksA.count(week) > 0) {
            overlap = true;
            break;
        }
    }
    if (!overlap) return false;

    const bool sameSectionRange = (a.startSection == b.startSection && a.endSection == b.endSection);
    const bool sameWeekSet = (weeksA == weeksB);
    return sameSectionRange || sameWeekSet;
}

CourseSchedule mergedOverlappingScheduleImpl(const CourseSchedule& base, const CourseSchedule& other) {
    CourseSchedule merged = base;
    merged.startSection = std::min(base.startSection, other.startSection);
    merged.endSection = std::max(base.endSection, other.endSection);
    if (normalizedScheduleMeta(merged.classroom).empty() && !normalizedScheduleMeta(other.classroom).empty()) {
        merged.classroom = other.classroom;
    }
    if (normalizedScheduleMeta(merged.teacher).empty() && !normalizedScheduleMeta(other.teacher).empty()) {
        merged.teacher = other.teacher;
    }
    const int horizon = scheduleMergeHorizon(base, other);
    auto weeks = expandedScheduleWeeks(base.weekPattern, horizon);
    const auto otherWeeks = expandedScheduleWeeks(other.weekPattern, horizon);
    weeks.insert(otherWeeks.begin(), otherWeeks.end());
    merged.weekPattern = WeekPattern::canonicalized(weeks);
    return merged;
}

void mergeSchedulesInto(std::vector<CourseSchedule>& targetSchedules,
                        const std::vector<CourseSchedule>& peerSchedules,
                        const std::set<std::string>& tombstoneIds) {
    std::set<std::string> knownIds;
    for (const auto& schedule : targetSchedules) knownIds.insert(toLowerAscii(schedule.id));

    for (const auto& s : peerSchedules) {
        if (containsIdCI(tombstoneIds, s.id)) continue;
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
        auto overlapIt = std::find_if(targetSchedules.begin(), targetSchedules.end(),
                                     [&](const CourseSchedule& existing) {
                                         return schedulesCanMerge(existing, s);
                                     });
        if (overlapIt != targetSchedules.end()) {
            *overlapIt = mergedOverlappingScheduleImpl(*overlapIt, s);
        } else if (knownIds.count(toLowerAscii(s.id)) == 0) {
            targetSchedules.push_back(s);
            knownIds.insert(toLowerAscii(s.id));
        }
    }
}

std::optional<std::string> mergeOptionalTaskString(const std::optional<std::string>& primary,
                                                   const std::optional<std::string>& secondary,
                                                   bool strictTimestampWinner) {
    if (strictTimestampWinner) return primary;
    if (primary.has_value() && !trimAscii(*primary).empty()) return primary;
    return secondary;
}

bool hasTaskCourseBinding(const PomodoroTask& task) {
    if (task.courseId.has_value()) return true;
    return task.courseName.has_value() && !trimAscii(*task.courseName).empty();
}

PomodoroTask mergePomodoroTaskImpl(const PomodoroTask& local,
                                   const PomodoroTask& peer,
                                   const std::optional<std::string>& resolvedSemesterId,
                                   SyncEngine::TaskMergeContext context,
                                   const std::optional<std::chrono::system_clock::time_point>& opTimestamp = std::nullopt) {
    const auto localTS = local.updatedAt;
    std::optional<std::chrono::system_clock::time_point> peerTS;
    if (context == SyncEngine::TaskMergeContext::OperationUpdate) {
        peerTS = peer.updatedAt.has_value() ? peer.updatedAt : opTimestamp;
    } else {
        peerTS = peer.updatedAt;
    }

    bool peerIsPrimary = false;
    bool strictTimestampWinner = false;
    if (localTS.has_value() && peerTS.has_value() && *localTS != *peerTS) {
        peerIsPrimary = *peerTS > *localTS;
        strictTimestampWinner = true;
    } else if (localTS.has_value() != peerTS.has_value()) {
        peerIsPrimary = peerTS.has_value();
        strictTimestampWinner = false;
    } else {
        strictTimestampWinner = false;
        if (context == SyncEngine::TaskMergeContext::OperationUpdate) {
            peerIsPrimary = true;
        } else if (context == SyncEngine::TaskMergeContext::SnapshotById) {
            if (!localTS.has_value() && !peerTS.has_value()) {
                peerIsPrimary = true;
            } else {
                const auto localKey = std::make_tuple(
                    local.title, local.notes.value_or(""), local.dueDate.value_or(""),
                    taskPriorityToSlug(local.priority), local.frequency.value_or(""));
                const auto peerKey = std::make_tuple(
                    peer.title, peer.notes.value_or(""), peer.dueDate.value_or(""),
                    taskPriorityToSlug(peer.priority), peer.frequency.value_or(""));
                peerIsPrimary = (peerKey == localKey) ? true : (peerKey > localKey);
            }
        } else {
            peerIsPrimary = false;
        }
    }

    const PomodoroTask& primary = peerIsPrimary ? peer : local;
    const PomodoroTask& secondary = peerIsPrimary ? local : peer;

    PomodoroTask merged = local;
    if (resolvedSemesterId.has_value()) merged.semesterId = resolvedSemesterId;

    // Monotonic progress protection (independent of timestamps)
    merged.completedPomodoros = std::max(local.completedPomodoros, peer.completedPomodoros);
    merged.totalFocusMinutes = std::max(local.totalFocusMinutes, peer.totalFocusMinutes);
    merged.isCompleted = local.isCompleted || peer.isCompleted;
    if (!merged.isCompleted) {
        merged.completedAt = std::nullopt;
    } else if (local.completedAt.has_value() && peer.completedAt.has_value()) {
        merged.completedAt = std::min(*local.completedAt, *peer.completedAt);
    } else {
        merged.completedAt = local.completedAt.has_value() ? local.completedAt : peer.completedAt;
    }
    merged.createdAt = std::min(local.createdAt, peer.createdAt);
    if (localTS.has_value() && peerTS.has_value()) {
        merged.updatedAt = std::max(*localTS, *peerTS);
    } else {
        merged.updatedAt = localTS.has_value() ? localTS : peerTS;
    }

    const std::string primaryTitle = trimAscii(primary.title);
    merged.title = primaryTitle.empty() ? secondary.title : primary.title;
    merged.notes = mergeOptionalTaskString(primary.notes, secondary.notes, strictTimestampWinner);
    merged.startDate = mergeOptionalTaskString(primary.startDate, secondary.startDate, strictTimestampWinner);
    merged.dueDate = mergeOptionalTaskString(primary.dueDate, secondary.dueDate, strictTimestampWinner);

    if (strictTimestampWinner) {
        merged.courseId = primary.courseId;
        merged.courseName = primary.courseName;
    } else {
        const bool primaryBound = hasTaskCourseBinding(primary);
        const bool secondaryBound = hasTaskCourseBinding(secondary);
        const PomodoroTask& chosen = primaryBound ? primary : (secondaryBound ? secondary : primary);
        const PomodoroTask& other = primaryBound ? secondary : (secondaryBound ? primary : secondary);
        merged.courseId = chosen.courseId;
        merged.courseName = chosen.courseName;
        const std::string chosenName = trimAscii(chosen.courseName.value_or(""));
        const std::string otherName = trimAscii(other.courseName.value_or(""));
        if (!merged.courseId.has_value() && !chosenName.empty() && other.courseId.has_value()
            && !otherName.empty() && toLowerAscii(otherName) == toLowerAscii(chosenName)) {
            merged.courseId = other.courseId;
        } else if (chosenName.empty() && merged.courseId.has_value() && other.courseId.has_value()
                   && equalsIgnoreCase(*merged.courseId, *other.courseId) && !otherName.empty()) {
            merged.courseName = other.courseName;
        }
    }

    if (strictTimestampWinner) {
        merged.priority = primary.priority;
    } else if (primary.priority != TaskPriority::Medium) {
        merged.priority = primary.priority;
    } else if (secondary.priority != TaskPriority::Medium) {
        merged.priority = secondary.priority;
    } else {
        merged.priority = TaskPriority::Medium;
    }

    if (strictTimestampWinner) {
        merged.targetMinutes = primary.targetMinutes;
        merged.estimatedPomodoros = std::max(1, primary.estimatedPomodoros);
    } else if (primary.targetMinutes.has_value()) {
        merged.targetMinutes = primary.targetMinutes;
        const int minutes = *primary.targetMinutes;
        merged.estimatedPomodoros = minutes > 0 ? std::max(1, (minutes + 24) / 25)
                                               : std::max(1, primary.estimatedPomodoros);
    } else if (secondary.targetMinutes.has_value()) {
        merged.targetMinutes = secondary.targetMinutes;
        const int minutes = *secondary.targetMinutes;
        merged.estimatedPomodoros = minutes > 0 ? std::max(1, (minutes + 24) / 25)
                                               : std::max(1, secondary.estimatedPomodoros);
    } else {
        merged.targetMinutes = std::nullopt;
        if (primary.estimatedPomodoros != 2) {
            merged.estimatedPomodoros = std::max(1, primary.estimatedPomodoros);
        } else if (secondary.estimatedPomodoros != 2) {
            merged.estimatedPomodoros = std::max(1, secondary.estimatedPomodoros);
        } else {
            merged.estimatedPomodoros = std::max(1, primary.estimatedPomodoros);
        }
    }

    const PomodoroTask* recSource = &primary;
    if (!strictTimestampWinner) {
        const bool primaryHasRec = CalendarEventProjector::normalizedFrequency(primary.frequency) != "none";
        const bool secondaryHasRec = CalendarEventProjector::normalizedFrequency(secondary.frequency) != "none";
        if (primaryHasRec) recSource = &primary;
        else if (secondaryHasRec) recSource = &secondary;
        else recSource = &primary;
    }
    merged.frequency = recSource->frequency.value_or("none");
    merged.customDaysOfWeek = (recSource->customDaysOfWeek.has_value() && !recSource->customDaysOfWeek->empty())
                                  ? recSource->customDaysOfWeek : std::nullopt;
    merged.customWeeks = (recSource->customWeeks.has_value() && !recSource->customWeeks->empty())
                             ? recSource->customWeeks : std::nullopt;
    merged.endRepeatType = recSource->endRepeatType;
    merged.endRepeatUntil = recSource->endRepeatUntil;
    merged.endRepeatCount = recSource->endRepeatCount;
    return merged;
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
    bool restoredLocalSequenceAhead = false;
    if (!uploadedLocalOps && !hasPublishedToStorage) {
        bool ownManifestExists = false;
        try {
            auto manifestData = storage.readObject("devices/" + deviceId_ + "/device_manifest.json");
            ownManifestExists = true;
            try {
                auto ownManifest = nlohmann::json::parse(manifestData).get<DeviceSyncManifest>();
                // A persisted sequence ahead of our own manifest means offline edits
                // survived a restart and must be published instead of being overwritten.
                restoredLocalSequenceAhead = localSequence_ > ownManifest.latestSequence;
            } catch (...) {
            }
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
    bool hasUnqueuedLocalMutations = restoredLocalSequenceAhead;
    if (!uploadedLocalOps && !needsBootstrapPublish && hasPublishedToStorage
        && !hasUnqueuedLocalMutations
        && !lastPublishedStateFingerprint_.empty()
        && preSyncFingerprint != lastPublishedStateFingerprint_) {
        hasUnqueuedLocalMutations = true;
        ++localSequence_;
    }
    if (!uploadedLocalOps) publishedSequence = localSequence_;

    tombstones = garbageCollectTombstones(tombstones);

    // 3. Ingest peers
    auto isValidPeerId = [](const std::string& id) -> bool {
        if (id.empty() || id.size() > 128) return false;
        for (unsigned char c : id) {
            bool ok = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
                      (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-';
            if (!ok) return false;
        }
        return true;
    };
    auto isSafeRelPath = [](const std::string& p) -> bool {
        if (p.empty() || p.front() == '/' || p.find('\\') != std::string::npos) return false;
        size_t pos = 0;
        while (pos <= p.size()) {
            size_t slash = p.find('/', pos);
            std::string seg = (slash == std::string::npos) ? p.substr(pos) : p.substr(pos, slash - pos);
            if (seg == "..") return false;
            if (slash == std::string::npos) break;
            pos = slash + 1;
        }
        return true;
    };
    for (const auto& [peerId, _] : registry.devices) {
        if (peerId == deviceId_ || !isValidPeerId(peerId)) continue;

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
            std::string rawSnapRel = (peerManifest && peerManifest->snapshotFile)
                                         ? *peerManifest->snapshotFile
                                         : "snapshots/snapshot.json";
            std::string snapRel = isSafeRelPath(rawSnapRel) ? rawSnapRel : "snapshots/snapshot.json";
            try {
                auto snapData = storage.readObject("devices/" + peerId + "/" + snapRel);
                auto peerSnapshot = nlohmann::json::parse(snapData).get<DeviceSnapshot>();
                applyPeerSnapshot(peerSnapshot, courses, exceptions, semesters, calendarEvents,
                                  pomodoroTasks, pomodoroRecords, timetableProfiles, tombstones);
                ++summary.downloadedPeerOperationsCount;
                lastSeenSeq = std::max(lastSeenSeq, peerSnapshot.sequence);
            } catch (...) {
            }

            const bool snapshotCaughtUp = (peerManifest && lastSeenSeq >= peerManifest->latestSequence);
            if (!snapshotCaughtUp) try {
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
                    std::string revData;
                    try {
                        revData = storage.readObject(obj.key);
                    } catch (...) {
                        // Preserve the cursor at the last successfully processed revision so
                        // transient read failures are retried on the next sync.
                        break;
                    }
                    try {
                        auto peerOp = nlohmann::json::parse(revData).get<SyncOperation>();
                        if (peerOp.sequence <= lastSeenSeq) continue;
                        applyPeerOperation(peerOp, courses, exceptions, semesters, calendarEvents,
                                           pomodoroTasks, pomodoroRecords, timetableProfiles, tombstones);
                        ++summary.downloadedPeerOperationsCount;
                        lastSeenSeq = std::max(lastSeenSeq, peerOp.sequence);
                    } catch (...) {
                    }
                }
            } catch (...) {
            }

            const int targetSeq = peerManifest ? peerManifest->latestSequence : std::max(lastSeenSeq, 1);
            if (lastSeenSeq >= targetSeq) {
                int& cursor = peerSequences_[peerId];
                cursor = std::max(cursor, targetSeq);
            } else if (lastSeenSeq > 0) {
                peerSequences_[peerId] = lastSeenSeq;
            }
        }
    }

    // 4. Publish authoritative local snapshot/manifest only when needed.
    if (uploadedLocalOps || needsBootstrapPublish || hasUnqueuedLocalMutations) {
        std::string snapshotFile = "snapshots/snapshot.json";
        if (uploadedThisRound > 100 || (publishedSequence > 0 && publishedSequence % 100 == 0)) {
            snapshotFile = "snapshots/snapshot_seq" + std::to_string(publishedSequence) + ".json";
        }

        // Publish snapshot(s) before manifest so peers never observe a manifest pointing at a stale/missing snapshot.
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

        DeviceSyncManifest manifest;
        manifest.schemaVersion = 1;
        manifest.deviceId = deviceId_;
        manifest.deviceName = deviceName_;
        manifest.clientVersion = "2.0.1";
        manifest.lastUpdated = formatIsoTimestampUtc(std::chrono::system_clock::now());
        manifest.latestSequence = publishedSequence;
        manifest.latestRevisionFile = latestRevFile;
        manifest.snapshotFile = snapshotFile;
        storage.writeObject("devices/" + deviceId_ + "/device_manifest.json", nlohmann::json(manifest).dump(2));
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
    manifest.clientVersion = "2.0.1";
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
            mergeSchedulesInto(byId->schedules, pc.schedules, tombstoneIds);
            continue;
        }

        auto byName = std::find_if(courses.begin(), courses.end(), [&](const Course& c) {
            return equalsIgnoreCase(c.semesterId, resolvedSemId) && trimAscii(c.name) == pcName;
        });
        if (byName != courses.end()) {
            if (pc.teacher && (!byName->teacher || byName->teacher->empty())) byName->teacher = pc.teacher;
            if (pc.credit && !byName->credit) byName->credit = pc.credit;
            if (pc.notes && (!byName->notes || byName->notes->empty())) byName->notes = pc.notes;
            mergeSchedulesInto(byName->schedules, pc.schedules, tombstoneIds);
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
        const std::optional<std::string> resolvedSemesterOpt = resolvedSemId;
        if (byId != pomodoroTasks.end()) {
            *byId = mergePomodoroTaskImpl(*byId, pt, resolvedSemesterOpt, SyncEngine::TaskMergeContext::SnapshotById);
            continue;
        }

        auto byTitle = std::find_if(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
            bool sameSem = (!resolvedSemId.has_value() && !t.semesterId.has_value()) ||
                           (resolvedSemId.has_value() && t.semesterId.has_value()
                            && equalsIgnoreCase(*resolvedSemId, *t.semesterId));
            return sameSem && trimAscii(t.title) == ptTitle;
        });
        if (byTitle != pomodoroTasks.end()) {
            *byTitle = mergePomodoroTaskImpl(*byTitle, pt, resolvedSemesterOpt, SyncEngine::TaskMergeContext::SnapshotByTitle);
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
    std::set<std::string> tombstoneIds;
    for (const auto& t : tombstones) {
        tombstoneIds.insert(toLowerAscii(t.entityId));
    }
    auto upsertTombstone = [&](const std::string& id, const std::string& type) {
        const std::string lowerId = toLowerAscii(id);
        const int64_t nowMs = std::chrono::duration_cast<std::chrono::milliseconds>(
                                  std::chrono::system_clock::now().time_since_epoch())
                                  .count();
        auto it = std::find_if(tombstones.begin(), tombstones.end(), [&](const SyncTombstone& t) {
            return t.entityType == type && toLowerAscii(t.entityId) == lowerId;
        });
        if (it != tombstones.end()) {
            if (nowMs > it->deletedAt) it->deletedAt = nowMs;
        } else {
            tombstones.push_back(SyncTombstone{id, type, nowMs});
        }
    };
    if (op.entityType == "course") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerCourse = nlohmann::json::parse(*op.payloadJson).get<Course>();
            bool exists = std::any_of(courses.begin(), courses.end(), [&](const Course& c) {
                return equalsIgnoreCase(c.id, peerCourse.id);
            });
            if (!containsIdCI(tombstoneIds, peerCourse.id) && !exists) courses.push_back(std::move(peerCourse));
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
                if (peerCourse.credit) it->credit = peerCourse.credit;
                it->color = peerCourse.color;
                if (peerCourse.notes) it->notes = peerCourse.notes;
                mergeSchedulesInto(it->schedules, activePeerSchedules, deletedSchedIds);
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
            upsertTombstone(op.entityId, "course");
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
            upsertTombstone(op.entityId, op.entityType);
        }
    } else if (op.entityType == "exception") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerEx = nlohmann::json::parse(*op.payloadJson).get<ScheduleException>();
            bool exists = std::any_of(exceptions.begin(), exceptions.end(), [&](const ScheduleException& e) {
                return equalsIgnoreCase(e.id, peerEx.id);
            });
            if (!containsIdCI(tombstoneIds, peerEx.id) && !containsIdCI(tombstoneIds, peerEx.scheduleId) && !exists) {
                exceptions.push_back(std::move(peerEx));
            }
        } else if (op.action == "DELETE") {
            exceptions.erase(std::remove_if(exceptions.begin(), exceptions.end(), [&](const ScheduleException& e) {
                                 return equalsIgnoreCase(e.id, op.entityId);
                             }),
                             exceptions.end());
            upsertTombstone(op.entityId, "exception");
        }
    } else if (op.entityType == "semester") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerSem = nlohmann::json::parse(*op.payloadJson).get<Semester>();
            bool exists = std::any_of(semesters.begin(), semesters.end(), [&](const Semester& s) {
                return equalsIgnoreCase(s.id, peerSem.id);
            });
            if (!containsIdCI(tombstoneIds, peerSem.id) && !exists) semesters.push_back(std::move(peerSem));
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
            upsertTombstone(op.entityId, "semester");
        }
    } else if (op.entityType == "calendarEvent") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerEv = nlohmann::json::parse(*op.payloadJson).get<CalendarEvent>();
            bool exists = std::any_of(calendarEvents.begin(), calendarEvents.end(), [&](const CalendarEvent& ev) {
                return equalsIgnoreCase(ev.id, peerEv.id);
            });
            if (!containsIdCI(tombstoneIds, peerEv.id) && !exists) calendarEvents.push_back(std::move(peerEv));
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
            upsertTombstone(op.entityId, "calendarEvent");
        }
    } else if (op.entityType == "pomodoroTask") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerTask = nlohmann::json::parse(*op.payloadJson).get<PomodoroTask>();
            bool exists = std::any_of(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
                return equalsIgnoreCase(t.id, peerTask.id);
            });
            if (!containsIdCI(tombstoneIds, peerTask.id) && !exists) pomodoroTasks.push_back(std::move(peerTask));
        } else if (op.action == "UPDATE" && op.payloadJson) {
            auto peerTask = nlohmann::json::parse(*op.payloadJson).get<PomodoroTask>();
            auto it = std::find_if(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
                return equalsIgnoreCase(t.id, peerTask.id);
            });
            if (it != pomodoroTasks.end()) {
                const std::optional<std::string> resolvedSemesterOpt =
                    it->semesterId.has_value() ? it->semesterId : peerTask.semesterId;
                std::optional<std::chrono::system_clock::time_point> opTimestamp;
                if (auto parsed = parseJsonTimestamp(nlohmann::json(op.timestamp))) {
                    opTimestamp = *parsed;
                }
                *it = mergePomodoroTaskImpl(*it, peerTask, resolvedSemesterOpt,
                                        SyncEngine::TaskMergeContext::OperationUpdate, opTimestamp);
            } else {
                pomodoroTasks.push_back(std::move(peerTask));
            }
        } else if (op.action == "DELETE") {
            pomodoroTasks.erase(std::remove_if(pomodoroTasks.begin(), pomodoroTasks.end(), [&](const PomodoroTask& t) {
                                    return equalsIgnoreCase(t.id, op.entityId);
                                }),
                                pomodoroTasks.end());
            upsertTombstone(op.entityId, "pomodoroTask");
        }
    } else if (op.entityType == "pomodoroRecord") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerRec = nlohmann::json::parse(*op.payloadJson).get<PomodoroRecord>();
            bool exists = std::any_of(pomodoroRecords.begin(), pomodoroRecords.end(), [&](const PomodoroRecord& r) {
                return equalsIgnoreCase(r.id, peerRec.id);
            });
            if (!containsIdCI(tombstoneIds, peerRec.id) && !exists) pomodoroRecords.push_back(std::move(peerRec));
        } else if (op.action == "DELETE") {
            pomodoroRecords.erase(std::remove_if(pomodoroRecords.begin(), pomodoroRecords.end(),
                                                 [&](const PomodoroRecord& r) {
                                                     return equalsIgnoreCase(r.id, op.entityId);
                                                 }),
                                  pomodoroRecords.end());
            upsertTombstone(op.entityId, "pomodoroRecord");
        }
    } else if (op.entityType == "timetableProfile") {
        if (op.action == "INSERT" && op.payloadJson) {
            auto peerProf = nlohmann::json::parse(*op.payloadJson).get<TimetableProfile>();
            bool exists = std::any_of(timetableProfiles.begin(), timetableProfiles.end(), [&](const TimetableProfile& p) {
                return equalsIgnoreCase(p.id, peerProf.id);
            });
            if (!containsIdCI(tombstoneIds, peerProf.id) && !exists) timetableProfiles.push_back(std::move(peerProf));
        } else if (op.action == "UPDATE" && op.payloadJson) {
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
            upsertTombstone(op.entityId, "timetableProfile");
        }
    }
}

bool SyncEngine::canMergeOverlappingSchedules(const CourseSchedule& a, const CourseSchedule& b) {
    return schedulesCanMerge(a, b);
}

CourseSchedule SyncEngine::mergedOverlappingSchedule(const CourseSchedule& base, const CourseSchedule& other) {
    return mergedOverlappingScheduleImpl(base, other);
}

PomodoroTask SyncEngine::mergeTask(const PomodoroTask& local,
                                   const PomodoroTask& peer,
                                   const std::optional<std::string>& resolvedSemesterId,
                                   TaskMergeContext context,
                                   const std::optional<std::chrono::system_clock::time_point>& opTimestamp) {
    return mergePomodoroTaskImpl(local, peer, resolvedSemesterId, context, opTimestamp);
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
                    current = mergedOverlappingScheduleImpl(current, cand);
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
