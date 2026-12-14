#include "mcp/handlers/MCPHandlers.h"
#include "mcp/handlers/MCPValidation.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/engine/TaskRecurrence.h"
#include "core/engine/TimelineEngine.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <set>

namespace classflow::mcp {

MCPHandlers::MCPHandlers(LocalDatabase database, bool enablesAppIntegration, Hooks hooks)
    : database_(std::move(database)),
      enablesAppIntegration_(enablesAppIntegration),
      hooks_(std::move(hooks)),
      previewMu_(std::make_shared<std::mutex>()),
      pendingPreview_(std::make_shared<std::optional<PendingPreview>>()) {}

void MCPHandlers::saveAndNotify(const DatabasePayload& payload) const {
    database_.save(payload);
    if (hooks_.onDatabaseChanged) {
        hooks_.onDatabaseChanged(payload);
    }
}

std::string MCPHandlers::invoke(const std::string& toolName, const nlohmann::json& arguments) {
    validateToolArguments(toolName, arguments);
    database_.validateForAutomation();

    if (toolName == "get_status") return getStatus().dump(2);
    if (toolName == "query_timetable") {
        std::optional<int> w;
        std::optional<int> d;
        if (arguments.contains("week") && arguments.at("week").is_number_integer()) w = arguments.at("week").get<int>();
        if (arguments.contains("day_of_week") && arguments.at("day_of_week").is_number_integer()) d = arguments.at("day_of_week").get<int>();
        return queryTimetable(w, d).dump(2);
    }
    if (toolName == "list_courses") return listCourses().dump(2);
    if (toolName == "list_calendar_events") {
        std::optional<std::string> date;
        if (arguments.contains("date") && arguments.at("date").is_string()) date = arguments.at("date").get<std::string>();
        return listCalendarEvents(date).dump(2);
    }
    if (toolName == "list_tasks") {
        std::optional<std::string> filter;
        if (arguments.contains("filter") && arguments.at("filter").is_string()) filter = arguments.at("filter").get<std::string>();
        return listTasks(filter).dump(2);
    }
    if (toolName == "get_focus_statistics") return getFocusStatistics().dump(2);
    if (toolName == "get_editing_context") return getEditingContext(arguments);
    if (toolName == "add_course") return addCourse(arguments);
    if (toolName == "update_course") return updateCourse(arguments);
    if (toolName == "delete_course") return deleteCourse(arguments);
    if (toolName == "manage_course_schedule") return manageCourseSchedule(arguments);
    if (toolName == "add_calendar_event") return addCalendarEvent(arguments);
    if (toolName == "update_calendar_event") return updateCalendarEvent(arguments);
    if (toolName == "delete_calendar_event") return deleteCalendarEvent(arguments);
    if (toolName == "import_calendar_events") return importCalendarEvents(arguments);
    if (toolName == "preview_calendar_cancellation_cleanup") return previewCalendarCancellationCleanup(arguments);
    if (toolName == "apply_calendar_cancellation_cleanup") return applyCalendarCancellationCleanup(arguments);
    if (toolName == "add_task") return addTask(arguments);
    if (toolName == "update_task") return updateTask(arguments);
    if (toolName == "complete_task") return completeTask(arguments);
    if (toolName == "delete_task") return deleteTask(arguments);
    if (toolName == "start_focus_timer") return startFocusTimer(arguments);
    if (toolName == "pause_focus_timer") return pauseFocusTimer(false);
    if (toolName == "resume_focus_timer") return pauseFocusTimer(true);
    if (toolName == "stop_focus_timer") return stopFocusTimer();
    if (toolName == "reset_focus_timer") return resetFocusTimer();
    if (toolName == "batch_edit_items") return batchEditItems(arguments);
    if (toolName == "trigger_cloud_sync") return triggerCloudSync();
    if (toolName == "switch_semester_or_week") return switchSemesterOrWeek(arguments);
    if (toolName == "open_app") return openApp(arguments);

    throw MCPError("Unknown tool name: " + toolName);
}

} // namespace classflow::mcp
