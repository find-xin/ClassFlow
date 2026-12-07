#pragma once

#include "core/models/CalendarEvent.h"
#include "core/models/ScheduleException.h"
#include <optional>
#include <set>
#include <string>
#include <vector>

namespace classflow {

struct CalendarCancellationCleanupPlan {
    std::vector<CalendarEvent> sourceEvents;
    std::vector<ScheduleException> sourceExceptions;
    std::set<std::string> courseScheduleIds;
    std::vector<CalendarEvent> events;
    std::vector<ScheduleException> exceptions;
    std::vector<ScheduleException> removed;
    int migratedDates = 0;
    int duplicateRecords = 0;
    int skippedRecords = 0;

    int changedSeries() const;
    std::vector<CalendarEvent> affectedSeries() const;
};

class CalendarCancellationCleanup {
public:
    static CalendarCancellationCleanupPlan preview(
        const std::vector<CalendarEvent>& events,
        const std::vector<ScheduleException>& exceptions,
        const std::set<std::string>& courseScheduleIds,
        const std::optional<std::set<std::string>>& eventIds = std::nullopt,
        bool removeRedundant = true);
};

} // namespace classflow
