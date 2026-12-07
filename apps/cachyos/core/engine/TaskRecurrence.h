#pragma once

#include "core/models/PomodoroTask.h"
#include "core/models/Semester.h"
#include <optional>
#include <string>

namespace classflow {

class TaskRecurrence {
public:
    static std::optional<PomodoroTask> next(
        const PomodoroTask& task,
        const Semester& semester,
        const std::string& timeZoneId = "Asia/Shanghai");
};

} // namespace classflow
