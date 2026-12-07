#include "core/engine/CalendarCancellationCleanup.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <map>

namespace classflow {

int CalendarCancellationCleanupPlan::changedSeries() const {
    int count = 0;
    size_t n = std::min(sourceEvents.size(), events.size());
    for (size_t i = 0; i < n; ++i) {
        if (sourceEvents[i] != events[i]) ++count;
    }
    return count;
}

std::vector<CalendarEvent> CalendarCancellationCleanupPlan::affectedSeries() const {
    std::set<std::string> removedOwners;
    for (const auto& rem : removed) {
        removedOwners.insert(toLowerAscii(rem.scheduleId));
    }
    std::vector<CalendarEvent> out;
    size_t n = std::min(sourceEvents.size(), events.size());
    for (size_t i = 0; i < n; ++i) {
        if (sourceEvents[i] != events[i] || removedOwners.count(toLowerAscii(events[i].id)) > 0) {
            out.push_back(events[i]);
        }
    }
    return out;
}

CalendarCancellationCleanupPlan CalendarCancellationCleanup::preview(
    const std::vector<CalendarEvent>& events,
    const std::vector<ScheduleException>& exceptions,
    const std::set<std::string>& courseScheduleIds,
    const std::optional<std::set<std::string>>& eventIds,
    bool removeRedundant) {
    std::map<std::string, std::vector<size_t>> owners;
    for (size_t i = 0; i < events.size(); ++i) {
        owners[toLowerAscii(events[i].id)].push_back(i);
    }

    std::set<std::string> lowerCourseSchedIds;
    for (const auto& sid : courseScheduleIds) {
        lowerCourseSchedIds.insert(toLowerAscii(sid));
    }

    std::optional<std::set<std::string>> lowerFilterEventIds;
    if (eventIds.has_value()) {
        std::set<std::string> s;
        for (const auto& id : *eventIds) s.insert(toLowerAscii(id));
        lowerFilterEventIds = std::move(s);
    }

    std::map<std::string, std::vector<size_t>> groups;
    std::map<std::string, std::vector<size_t>> ids;
    for (size_t i = 0; i < exceptions.size(); ++i) {
        std::string gKey = toLowerAscii(exceptions[i].scheduleId) + "/" + exceptions[i].originalDate;
        groups[gKey].push_back(i);
        ids[toLowerAscii(exceptions[i].id)].push_back(i);
    }

    std::vector<CalendarEvent> updated = events;
    std::set<size_t> removedIndices;
    int migrated = 0;
    int duplicates = 0;
    int skipped = 0;

    for (const auto& [gKey, indices] : groups) {
        std::set<size_t> groupIndices(indices.begin(), indices.end());
        const auto& first = exceptions[indices[0]];
        std::string firstSchedLower = toLowerAscii(first.scheduleId);

        if (lowerFilterEventIds.has_value() && lowerFilterEventIds->count(firstSchedLower) == 0) {
            continue;
        }

        std::vector<size_t> cancellations;
        for (size_t idx : indices) {
            if (exceptions[idx].exceptionType == ScheduleException::ExceptionType::Cancel &&
                !exceptions[idx].unrecognizedType.has_value()) {
                cancellations.push_back(idx);
            }
        }
        if (cancellations.empty()) continue;

        auto ownerIt = owners.find(firstSchedLower);
        bool validOwner = (ownerIt != owners.end() && ownerIt->second.size() == 1);
        bool isCourse = (lowerCourseSchedIds.count(firstSchedLower) > 0);
        bool isRecurring = validOwner &&
                           CalendarEventProjector::normalizedFrequency(events[ownerIt->second[0]].frequency) != "none";
        bool allCancelled = (cancellations.size() == indices.size());

        auto parsedDate = parseIsoDate(first.originalDate);
        bool validDate = parsedDate.has_value() && (formatIsoDate(*parsedDate) == first.originalDate);

        bool allSafe = validOwner && !isCourse && isRecurring && allCancelled && validDate;
        if (allSafe) {
            for (size_t idx : cancellations) {
                const auto& rec = exceptions[idx];
                if (rec.targetDate.has_value() || rec.targetDayOfWeek.has_value() ||
                    rec.targetStartSection.has_value() || rec.targetEndSection.has_value() ||
                    rec.targetClassroom.has_value()) {
                    allSafe = false;
                    break;
                }
                auto idIt = ids.find(toLowerAscii(rec.id));
                if (idIt != ids.end()) {
                    for (size_t sameIdIdx : idIt->second) {
                        if (groupIndices.count(sameIdIdx) == 0) {
                            allSafe = false;
                            break;
                        }
                    }
                }
                if (!allSafe) break;
            }
        }

        if (!allSafe) {
            skipped += static_cast<int>(cancellations.size());
            continue;
        }

        size_t ownerIdx = ownerIt->second[0];
        auto& exDates = updated[ownerIdx].excludedDates;
        if (std::find(exDates.begin(), exDates.end(), first.originalDate) == exDates.end()) {
            exDates.push_back(first.originalDate);
            updated[ownerIdx].normalizeExcludedDates();
            ++migrated;
        }
        duplicates += static_cast<int>(cancellations.size()) - 1;
        if (removeRedundant) {
            removedIndices.insert(cancellations.begin(), cancellations.end());
        }
    }

    CalendarCancellationCleanupPlan plan;
    plan.sourceEvents = events;
    plan.sourceExceptions = exceptions;
    plan.courseScheduleIds = courseScheduleIds;
    plan.events = std::move(updated);
    for (size_t i = 0; i < exceptions.size(); ++i) {
        if (removedIndices.count(i) > 0) {
            plan.removed.push_back(exceptions[i]);
        } else {
            plan.exceptions.push_back(exceptions[i]);
        }
    }
    plan.migratedDates = migrated;
    plan.duplicateRecords = duplicates;
    plan.skippedRecords = skipped;
    return plan;
}

} // namespace classflow
