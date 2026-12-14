#pragma once

#include "core/models/AppSettings.h"
#include "core/models/CalendarEvent.h"
#include "core/models/PomodoroTask.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/TimelineItem.h"

#include <QHash>
#include <QVariantMap>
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

    std::string subtitle;
    std::chrono::system_clock::time_point eventStartTime{};
    std::string colorHex;
    std::string targetTab;
    std::string sourceId;
    std::string eventDate;
    bool isStartAlert = false;
    bool allowsSnooze = true;
    bool isAllDay = false;

    bool operator==(const NotificationPlanItem&) const = default;
};

class NotificationPlanner {
public:
    static constexpr size_t kMaxPreClassAlerts = 36;
    static constexpr size_t kMaxCalendarAlerts = 32;
    static constexpr size_t kMaxDailyBriefings = 7;
    static constexpr size_t kMaxTaskAlerts = 12;
    static constexpr size_t kMaxTotalNotifications = 63;

    static std::vector<TimelineItem> eligibleCourseItems(const std::vector<TimelineItem>& items);

    static std::vector<NotificationPlanItem> buildPreClassAlerts(
        const std::vector<TimelineItem>& occurrences,
        int offsetMinutes,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai",
        size_t limit = kMaxPreClassAlerts,
        bool includeStartAlert = false);

    static std::vector<NotificationPlanItem> buildCalendarAlerts(
        const std::vector<CalendarEvent>& events,
        const std::vector<Semester>& semesters,
        const std::vector<ScheduleException>& exceptions,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai",
        size_t limit = kMaxCalendarAlerts,
        std::optional<int> defaultAlertMinutes = std::nullopt,
        int allDayAlertHour = 8,
        int allDayAlertMinute = 30,
        const std::vector<TimelineItem>& courseOccurrences = {},
        const std::vector<SectionTime>& sections = {});

    static std::vector<NotificationPlanItem> buildTaskAlerts(
        const std::vector<PomodoroTask>& tasks,
        int offsetMinutes,
        int allDayAlertHour = 8,
        int allDayAlertMinute = 30,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai",
        size_t limit = kMaxTaskAlerts);

    static std::vector<NotificationPlanItem> buildDailyBriefings(
        const std::vector<TimelineItem>& occurrences,
        int hour,
        int minute,
        std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
        const std::string& timeZoneId = "Asia/Shanghai",
        const std::vector<CalendarEvent>& events = {},
        const std::vector<PomodoroTask>& tasks = {},
        const std::vector<Semester>& semesters = {},
        const std::vector<ScheduleException>& exceptions = {},
        const std::vector<SectionTime>& sections = {});

    static std::vector<NotificationPlanItem> buildFullSchedule(
        const AppSettings& settings,
        const std::vector<TimelineItem>& occurrences,
        const std::vector<CalendarEvent>& events,
        const std::vector<PomodoroTask>& tasks,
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
        const std::vector<PomodoroTask>& tasks,
        const std::vector<Semester>& semesters,
        const std::vector<ScheduleException>& exceptions,
        const std::string& timeZoneId = "Asia/Shanghai");

    bool sendImmediateNotification(const std::string& title, const std::string& body, int urgency = 1);
    bool sendDiagnosticAlert();
    bool isDBusDaemonAvailable() const;
    void refreshDBusDaemonAvailabilityAsync();

    const std::vector<NotificationPlanItem>& scheduledItems() const { return scheduled_; }
    size_t dispatchedCount() const { return dispatchedCount_; }

    int pollDueNotifications(std::chrono::system_clock::time_point now = std::chrono::system_clock::now());

    /// Adds a user-snoozed reminder back into the queue.
    void snoozePlan(const NotificationPlanItem& plan, int minutes);
    /// Cancels every queued reminder and dismisses tracked system notifications.
    void cancelAll();

signals:
    void notificationDispatched(const QString& title, const QString& body);
    void notificationTriggered(const QVariantMap& plan);
    void notificationActivated(const QVariantMap& plan, const QString& action);
    void daemonAvailabilityChanged(bool available);

private:
    QTimer checkTimer_;
    std::vector<NotificationPlanItem> scheduled_;
    std::vector<NotificationPlanItem> snoozed_;
    std::vector<std::string> firedIds_;
    DispatchFn dispatcher_;
    size_t dispatchedCount_ = 0;
    bool dbusDaemonAvailable_ = false;
    bool availabilityCheckInFlight_ = false;
    QString soundName_ = QStringLiteral("Glass");
    bool floatingHudEnabled_ = true;
    bool timeSensitiveEnabled_ = true;
    QHash<uint, NotificationPlanItem> activeNotifications_;

    bool dispatchPlan(const NotificationPlanItem& plan);
    void armNextTimer(std::chrono::system_clock::time_point now);
    QString soundNameForPlan() const;
    static QVariantMap planToVariant(const NotificationPlanItem& plan);

private slots:
    void onNotificationActionInvoked(uint id, const QString& action);
    void onNotificationClosed(uint id, uint reason);
};

} // namespace classflow
