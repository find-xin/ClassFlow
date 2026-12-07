#pragma once

#include "core/engine/WeekCalculator.h"
#include "core/models/Course.h"
#include "core/models/Semester.h"
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct ICSEvent {
    std::string uid;
    std::string summary;
    std::optional<std::string> location;
    std::optional<std::string> description;
    std::string dateString; // YYYY-MM-DD
    std::string startTime;  // HH:mm
    std::string endTime;    // HH:mm
    int dayOfWeek = 1;      // 1..7
    std::optional<std::string> recurrenceRule;

    bool operator==(const ICSEvent&) const = default;
};

class ICSImporter {
public:
    explicit ICSImporter(std::string timeZoneId = "Asia/Shanghai");

    std::vector<ICSEvent> parseICS(const std::string& content) const;
    std::vector<Course> convertToCourses(const std::vector<ICSEvent>& events, const Semester& semester) const;

private:
    WeekCalculator weekCalculator_;
};

} // namespace classflow
