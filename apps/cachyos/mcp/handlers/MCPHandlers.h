#pragma once

#include "core/engine/CalendarCancellationCleanup.h"
#include "core/storage/LocalDatabase.h"

#include <chrono>
#include <functional>
#include <memory>
#include <mutex>
#include <nlohmann/json.hpp>
#include <optional>
#include <string>

namespace classflow::mcp {

class MCPHandlers {
public:
    struct Hooks {
        std::function<void(const DatabasePayload&)> onDatabaseChanged;
        std::function<std::string()> onTriggerCloudSync;
        std::function<std::string(const std::optional<std::string>&)> onOpenApp;
        std::function<void(const std::optional<std::string>&, std::optional<int>)> onSwitchSemesterOrWeek;
    };

    explicit MCPHandlers(LocalDatabase database = LocalDatabase(),
                         bool enablesAppIntegration = true,
                         Hooks hooks = {});

    const LocalDatabase& database() const { return database_; }
    bool enablesAppIntegration() const { return enablesAppIntegration_; }

    std::string invoke(const std::string& toolName, const nlohmann::json& arguments);

    nlohmann::json getStatus();
    nlohmann::json queryTimetable(std::optional<int> week, std::optional<int> dayOfWeek);
    nlohmann::json listCourses();
    nlohmann::json listCalendarEvents(const std::optional<std::string>& date);
    nlohmann::json listTasks(const std::optional<std::string>& filter);
    nlohmann::json getFocusStatistics();

    std::string getEditingContext(const nlohmann::json& arguments);
    std::string addCourse(const nlohmann::json& arguments);
    std::string updateCourse(const nlohmann::json& arguments);
    std::string deleteCourse(const nlohmann::json& arguments);
    std::string manageCourseSchedule(const nlohmann::json& arguments);

    std::string addCalendarEvent(const nlohmann::json& arguments);
    std::string updateCalendarEvent(const nlohmann::json& arguments);
    std::string deleteCalendarEvent(const nlohmann::json& arguments);
    std::string importCalendarEvents(const nlohmann::json& arguments);

    std::string previewCalendarCancellationCleanup(const nlohmann::json& arguments);
    std::string applyCalendarCancellationCleanup(const nlohmann::json& arguments);

    std::string addTask(const nlohmann::json& arguments);
    std::string updateTask(const nlohmann::json& arguments);
    std::string completeTask(const nlohmann::json& arguments);
    std::string deleteTask(const nlohmann::json& arguments);

    std::string startFocusTimer(const nlohmann::json& arguments);
    std::string pauseFocusTimer(bool resume);
    std::string stopFocusTimer();
    std::string resetFocusTimer();

    std::string batchEditItems(const nlohmann::json& arguments);

    std::string triggerCloudSync();
    std::string switchSemesterOrWeek(const nlohmann::json& arguments);
    std::string openApp(const nlohmann::json& arguments);

private:
    struct PendingPreview {
        std::string token;
        std::chrono::steady_clock::time_point deadline;
        CalendarCancellationCleanupPlan plan;
    };

    LocalDatabase database_;
    bool enablesAppIntegration_;
    Hooks hooks_;
    std::shared_ptr<std::mutex> previewMu_;
    std::shared_ptr<std::optional<PendingPreview>> pendingPreview_;

    void saveAndNotify(const DatabasePayload& payload) const;
    std::string editCourse(const nlohmann::json& arguments, bool creating);
    std::string editCalendar(const nlohmann::json& arguments, bool creating, bool deleting);
    std::string editTask(const nlohmann::json& arguments, bool creating);
    std::vector<std::string> selectedIds(const nlohmann::json& selection, const DatabasePayload& payload) const;
};

} // namespace classflow::mcp
