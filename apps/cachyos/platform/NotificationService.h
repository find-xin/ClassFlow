#pragma once

#include "core/models/AppSettings.h"
#include "core/models/CalendarEvent.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/TimelineItem.h"

#include <QObject>
#include <QTimer>
#include <chrono>
#include <functional>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

struct NotificationPlanItem {
    std::string id;
    std::string category; // "class_alert", "calendar_event", "daily_briefing", "focus"
    std::string title;
    std::string body;
    std::chrono::system_clock::time_point fireTime;

    bool operator==(const NotificationPlanItem&) const = default;
};

class NotificationPlanner {
public:
    static constexpr size_t kMaxPreClassAlerts = 27;
    static constexpr size_t kMaxCalendarAlerts = 27;
    static constexpr size_t kMaxDailyBriefings = 7;

    static std::vector<TimelineItem> eligibleCourseItems(const std::vector<TimelineItem>& items);

    static std::vector<NotificationPlanItem> buildPreClassAlerts(
        const std::vector<TimelineItem>& occurrences,
        int offsetMinutes,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai",
        size_t limit = kMaxPreClassAlerts);

    static std::vector<NotificationPlanItem> buildCalendarAlerts(
        const std::vector<CalendarEvent>& events,
        const std::vector<Semester>& semesters,
        const std::vector<ScheduleException>& exceptions,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai",
        size_t limit = kMaxCalendarAlerts,
        const std::vector<TimelineItem>& courseOccurrences = {});

    static std::vector<NotificationPlanItem> buildDailyBriefings(
        const std::vector<TimelineItem>& occurrences,
        int hour,
        int minute,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai");

    static std::vector<NotificationPlanItem> buildFullSchedule(
        const AppSettings& settings,
        const std::vector<TimelineItem>& occurrences,
        const std::vector<CalendarEvent>& events,
        const std::vector<Semester>& semesters,
        const std::vector<ScheduleException>& exceptions,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai");
};

class NotificationService : public QObject {
    Q_OBJECT
public:
    using DispatchFn = std::function<bool(const std::string& title, const std::string& body, int urgency)>;

    explicit NotificationService(QObject* parent = nullptr, DispatchFn customDispatcher = {});

    void rebuildSchedule(
        const AppSettings& settings,
        const std::vector<TimelineItem>& occurrences,
        const std::vector<CalendarEvent>& events,
        const std::vector<Semester>& semesters,
        const std::vector<ScheduleException>& exceptions,
        const std::string& timeZoneId = "Asia/Shanghai");

    bool sendImmediateNotification(const std::string& title, const std::string& body, int urgency = 1);
    bool sendDiagnosticAlert();
    bool isDBusDaemonAvailable() const;
    void refreshDBusDaemonAvailabilityAsync();
    void cancelAll();

    const std::vector<NotificationPlanItem>& scheduledItems() const { return scheduled_; }
    size_t dispatchedCount() const { return dispatchedCount_; }

    int pollDueNotifications(std::chrono::system_clock::time_point now = std::chrono::system_clock::now());

signals:
    void notificationDispatched(const QString& title, const QString& body);
    void daemonAvailabilityChanged(bool available);

private:
    QTimer checkTimer_;
    std::vector<NotificationPlanItem> scheduled_;
    std::vector<std::string> firedIds_;
    DispatchFn dispatcher_;
    size_t dispatchedCount_ = 0;
    bool dbusDaemonAvailable_ = false;
    bool availabilityCheckInFlight_ = false;

    static bool dispatchViaDBus(const std::string& title, const std::string& body, int urgency);
    void armNextTimer(std::chrono::system_clock::time_point now);
};

} // namespace classflow
