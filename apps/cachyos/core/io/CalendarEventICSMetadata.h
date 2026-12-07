#pragma once

#include "core/models/CalendarEvent.h"
#include <string>
#include <vector>

namespace classflow {

class CalendarEventICSMetadata {
public:
    static std::vector<std::string> lines(const std::vector<CalendarEvent>& events);
    static std::vector<CalendarEvent> events(const std::string& content);
};

} // namespace classflow
