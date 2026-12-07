#pragma once

#include "core/engine/TimelineEngine.h"
#include "core/models/CalendarEvent.h"
#include "core/models/Course.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include <string>
#include <vector>

namespace classflow {

class ICSExporter {
public:
    explicit ICSExporter(std::string timeZoneId = "Asia/Shanghai");

    std::string exportToICS(
        const Semester& semester,
        const std::vector<Course>& courses,
        const std::vector<ScheduleException>& exceptions,
        const std::vector<CalendarEvent>& calendarEvents = {}) const;

private:
    TimelineEngine timelineEngine_;
};

} // namespace classflow
