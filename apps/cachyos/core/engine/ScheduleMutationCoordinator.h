#pragma once

#include "core/models/Course.h"
#include "core/models/EditingScope.h"
#include "core/models/ScheduleException.h"
#include <optional>
#include <string>
#include <vector>

namespace classflow {

class ScheduleMutationCoordinator {
public:
    struct MutationResult {
        Course updatedCourse;
        std::vector<ScheduleException> newExceptions;

        bool operator==(const MutationResult&) const = default;
    };

    MutationResult applyScheduleMutation(
        const Course& course,
        const std::string& scheduleId,
        EditingScope scope,
        int currentWeek,
        int totalWeeks,
        const std::string& occurrenceDate,
        int updatedDayOfWeek,
        int updatedStartSection,
        int updatedEndSection,
        const std::optional<std::string>& updatedClassroom) const;

    MutationResult cancelSchedule(
        const Course& course,
        const std::string& scheduleId,
        EditingScope scope,
        int currentWeek,
        int totalWeeks,
        const std::string& occurrenceDate) const;
};

} // namespace classflow
