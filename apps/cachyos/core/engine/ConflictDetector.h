#pragma once

#include "core/models/ConflictWarning.h"
#include "core/models/TimelineItem.h"
#include <vector>

namespace classflow {

class ConflictDetector {
public:
    std::vector<ConflictWarning> detectConflicts(const std::vector<TimelineItem>& items) const;
    void annotateConflicts(std::vector<TimelineItem>& items) const;
};

} // namespace classflow
