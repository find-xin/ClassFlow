#pragma once

#include "core/models/CalendarEvent.h"
#include "core/models/Course.h"
#include "core/models/PomodoroTask.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/SyncModels.h"
#include "core/models/TimetableProfile.h"
#include "core/sync/StorageProvider.h"
#include <chrono>
#include <map>
#include <string>
#include <vector>

namespace classflow {

class SyncEngine {
public:
    struct SyncSummary {
        int uploadedOperationsCount = 0;
        int downloadedPeerOperationsCount = 0;
        int conflictedOperationsCount = 0;
        int activeCoursesCount = 0;
        bool snapshotPublished = false;

        bool operator==(const SyncSummary&) const = default;
    };

    static constexpr int kTombstoneRetentionDays = 90;
    static constexpr size_t kMaxTombstonesCount = 1000;

    explicit SyncEngine(std::string deviceId = "",
                        std::string deviceName = "CachyOS Desktop",
                        int initialSequence = 0,
                        std::map<std::string, int> initialPeerSequences = {},
                        std::string lastPublishedStateFingerprint = {});

    const std::string& deviceId() const { return deviceId_; }
    const std::string& deviceName() const { return deviceName_; }
    int latestSequence() const { return localSequence_; }
    const std::string& lastPublishedStateFingerprint() const { return lastPublishedStateFingerprint_; }
    size_t pendingCount() const { return pendingOperations_.size(); }
    const std::map<std::string, int>& peerSequenceSnapshot() const { return peerSequences_; }
    const std::vector<SyncOperation>& pendingOperations() const { return pendingOperations_; }

    static std::vector<SyncTombstone> garbageCollectTombstones(
        const std::vector<SyncTombstone>& tombstones,
        std::chrono::system_clock::time_point referenceDate = std::chrono::system_clock::now());

    void queueInitialDataIfNeeded(
        const std::vector<Course>& courses,
        const std::vector<ScheduleException>& exceptions = {},
        const std::vector<Semester>& semesters = {},
        const std::vector<CalendarEvent>& calendarEvents = {},
        const std::vector<PomodoroTask>& pomodoroTasks = {},
        const std::vector<PomodoroRecord>& pomodoroRecords = {},
        const std::vector<TimetableProfile>& timetableProfiles = {});

    SyncOperation recordOperation(
        const std::string& action,
        const std::string& entityType,
        const std::string& entityId,
        const std::optional<std::string>& payloadJson = std::nullopt);

    SyncSummary executeSync(
        StorageProvider& storage,
        std::vector<Course>& courses,
        std::vector<ScheduleException>& exceptions);

    SyncSummary executeSync(
        StorageProvider& storage,
        std::vector<Course>& courses,
        std::vector<ScheduleException>& exceptions,
        std::vector<Semester>& semesters,
        std::vector<CalendarEvent>& calendarEvents);

    SyncSummary executeSync(
        StorageProvider& storage,
        std::vector<Course>& courses,
        std::vector<ScheduleException>& exceptions,
        std::vector<Semester>& semesters,
        std::vector<CalendarEvent>& calendarEvents,
        std::vector<PomodoroTask>& pomodoroTasks,
        std::vector<PomodoroRecord>& pomodoroRecords,
        std::vector<TimetableProfile>& timetableProfiles,
        std::vector<SyncTombstone>& tombstones);

    SyncSummary executeForcePull(
        StorageProvider& storage,
        std::vector<Course>& courses,
        std::vector<ScheduleException>& exceptions,
        std::vector<Semester>& semesters,
        std::vector<CalendarEvent>& calendarEvents,
        std::vector<PomodoroTask>& pomodoroTasks,
        std::vector<PomodoroRecord>& pomodoroRecords,
        std::vector<TimetableProfile>& timetableProfiles,
        std::vector<SyncTombstone>& tombstones);

    enum class TaskMergeContext { SnapshotById, SnapshotByTitle, OperationUpdate };

    static bool canMergeOverlappingSchedules(const CourseSchedule& a, const CourseSchedule& b);
    static CourseSchedule mergedOverlappingSchedule(const CourseSchedule& base, const CourseSchedule& other);
    static PomodoroTask mergeTask(const PomodoroTask& local,
                                  const PomodoroTask& peer,
                                  const std::optional<std::string>& resolvedSemesterId,
                                  TaskMergeContext context,
                                  const std::optional<std::chrono::system_clock::time_point>& opTimestamp = std::nullopt);
    void applyPeerOperation(
        const SyncOperation& op,
        std::vector<Course>& courses,
        std::vector<ScheduleException>& exceptions,
        std::vector<Semester>& semesters,
        std::vector<CalendarEvent>& calendarEvents,
        std::vector<PomodoroTask>& pomodoroTasks,
        std::vector<PomodoroRecord>& pomodoroRecords,
        std::vector<TimetableProfile>& timetableProfiles,
        std::vector<SyncTombstone>& tombstones);

    static std::vector<CourseSchedule> consolidateSchedules(const std::vector<CourseSchedule>& schedules);
    static std::vector<Course> consolidateCourses(const std::vector<Course>& courses);

private:
    std::string deviceId_;
    std::string deviceName_;
    int localSequence_ = 0;
    std::vector<SyncOperation> pendingOperations_;
    std::map<std::string, int> peerSequences_;
    std::string lastPublishedStateFingerprint_;

    void applyPeerSnapshot(
        const DeviceSnapshot& snapshot,
        std::vector<Course>& courses,
        std::vector<ScheduleException>& exceptions,
        std::vector<Semester>& semesters,
        std::vector<CalendarEvent>& calendarEvents,
        std::vector<PomodoroTask>& pomodoroTasks,
        std::vector<PomodoroRecord>& pomodoroRecords,
        std::vector<TimetableProfile>& timetableProfiles,
        std::vector<SyncTombstone>& tombstones);

};

} // namespace classflow
