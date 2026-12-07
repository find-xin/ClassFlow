#pragma once

#include "core/engine/ConflictDetector.h"
#include "core/engine/WeekCalculator.h"
#include "core/models/Course.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/TimelineItem.h"
#include <optional>
#include <string>
#include <vector>

namespace classflow {

class TimelineEngine {
public:
    explicit TimelineEngine(std::string timeZoneId = "Asia/Shanghai");

    const WeekCalculator& weekCalculator() const { return weekCalculator_; }
    const ConflictDetector& conflictDetector() const { return conflictDetector_; }

    std::vector<TimelineItem> generateOccurrences(
        const Semester& semester,
        const std::vector<Course>& courses,
        const std::vector<ScheduleException>& exceptions,
        int forWeek,
        std::optional<int> activeWeek = std::nullopt,
        bool showNonCurrentWeekCourses = true) const;

private:
    WeekCalculator weekCalculator_;
    ConflictDetector conflictDetector_;
};

} // namespace classflow
