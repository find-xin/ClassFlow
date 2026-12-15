#include "platform/NotificationService.h"

#include "core/engine/CalendarEventProjector.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/DateUtils.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QVariantList>
#include <QVariantMap>
#include <algorithm>
#include <set>
#include <sstream>

namespace classflow {

namespace {

std::optional<std::chrono::system_clock::time_point> parseDateAndTimeInZone(
    const std::string& dateStr,
    const std::string& timeStr,
    const std::string& timeZoneId) {
    auto ymd = parseIsoDate(dateStr);
    if (!ymd.has_value()) return std::nullopt;
    int hour = 0;
    int minute = 0;
    if (timeStr.size() >= 5 && timeStr[2] == ':') {
        try {
            hour = std::stoi(timeStr.substr(0, 2));
            minute = std::stoi(timeStr.substr(3, 2));
        } catch (...) {
            return std::nullopt;
        }
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return std::nullopt;

    auto tp = localDateTimeToTimePoint(dateStr, hour * 60 + minute, timeZoneId);
    return tp;
}

std::string resolveZone(const std::string& preferred) {
    return preferred.empty() ? "Asia/Shanghai" : preferred;
}

std::optional<int> clockMinutes(const std::optional<std::string>& raw) {
    if (!raw.has_value() || raw->size() < 5 || (*raw)[2] != ':') return std::nullopt;
    try {
        const int hour = std::stoi(raw->substr(0, 2));
        const int minute = std::stoi(raw->substr(3, 2));
        if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return std::nullopt;
        return hour * 60 + minute;
    } catch (...) {
        return std::nullopt;
    }
}

bool overlapsInTime(const TimelineItem& a, const TimelineItem& b) {
    const auto aStart = clockMinutes(a.startTime);
    const auto aEnd = clockMinutes(a.endTime);
    const auto bStart = clockMinutes(b.startTime);
    const auto bEnd = clockMinutes(b.endTime);
    if (!aStart || !aEnd || !bStart || !bEnd) return false;
    return *aStart < *bEnd && *bStart < *aEnd;
}

bool isSuppressedByCourse(const TimelineItem& eventOccurrence,
                          const std::vector<TimelineItem>& activeCourses) {
    if (eventOccurrence.isAllDay) return false;
    for (const auto& course : activeCourses) {
        if (course.date == eventOccurrence.date && overlapsInTime(eventOccurrence, course)) {
            return true;
        }
    }
    return false;
}

} // namespace

std::vector<TimelineItem> NotificationPlanner::eligibleCourseItems(const std::vector<TimelineItem>& items) {
    std::vector<TimelineItem> out;
    for (const auto& item : items) {
        if (item.sourceType == TimelineItem::SourceType::Course &&
            item.isCurrentWeek &&
            item.status != TimelineItem::OccurrenceStatus::Cancelled) {
            out.push_back(item);
        }
    }
    std::sort(out.begin(), out.end(), [](const TimelineItem& a, const TimelineItem& b) {
        if (a.date != b.date) return a.date < b.date;
        std::string sa = a.startTime.value_or("99:99");
        std::string sb = b.startTime.value_or("99:99");
        if (sa != sb) return sa < sb;
        return a.id < b.id;
    });
    return out;
}

std::vector<NotificationPlanItem> NotificationPlanner::buildPreClassAlerts(
    const std::vector<TimelineItem>& occurrences,
    int offsetMinutes,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId,
    size_t limit) {
    if (offsetMinutes <= 0 || limit == 0) return {};

    const auto eligible = eligibleCourseItems(occurrences);
    const std::string tz = resolveZone(timeZoneId);
    std::vector<NotificationPlanItem> plans;
    for (const auto& item : eligible) {
        if (plans.size() >= limit) break;
        const std::string startTime = item.startTime.value_or("08:00");
        auto startTp = parseDateAndTimeInZone(item.date, startTime, tz);
        if (!startTp.has_value()) continue;
        auto fireTp = *startTp - std::chrono::minutes(offsetMinutes);
        if (fireTp <= now) continue;

        std::string body;
        if (item.location && !item.location->empty()) {
            body += "教室：" + *item.location + " | ";
        }
        if (item.teacher && !item.teacher->empty()) {
            body += "教师：" + *item.teacher + " | ";
        }
        body += "时间：" + startTime + "（第 " + std::to_string(item.startSection) + "-" +
                std::to_string(item.endSection) + " 节）";

        plans.push_back(NotificationPlanItem{
            "classflow_alert_" + item.id,
            "class_alert",
            "即将上课：" + item.title,
            body,
            fireTp,
        });
    }
    return plans;
}

std::vector<NotificationPlanItem> NotificationPlanner::buildCalendarAlerts(
    const std::vector<CalendarEvent>& events,
    const std::vector<Semester>& semesters,
    const std::vector<ScheduleException>& exceptions,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId,
    size_t limit,
    const std::vector<TimelineItem>& courseOccurrences) {
    if (limit == 0) return {};

    const std::string tz = resolveZone(timeZoneId);
    const auto activeCourses = eligibleCourseItems(courseOccurrences);
    WeekCalculator calc(tz);
    auto [todayStr, _] = localDateAndMinutes(now, tz);
    auto todayYmd = parseIsoDate(todayStr);
    if (!todayYmd.has_value()) return {};

    CalendarEventProjector projector(tz);
    std::vector<NotificationPlanItem> plans;

    for (const auto& ev : events) {
        if (!ev.alertMinutesBefore.has_value() || *ev.alertMinutesBefore < 0) continue;
        const int offset = *ev.alertMinutesBefore;

        const Semester* sem = nullptr;
        for (const auto& s : semesters) {
            if (s.id == ev.semesterId) { sem = &s; break; }
        }
        if (!sem) {
            for (const auto& s : semesters) {
                if (s.isCurrent) { sem = &s; break; }
            }
        }
        if (!sem && !semesters.empty()) sem = &semesters.front();
        if (!sem) continue;

        int horizonDays = std::max(8, offset / 1440 + 8);
        auto horizonYmd = addDays(*todayYmd, horizonDays);
        std::string horizonStr = formatIsoDate(horizonYmd);

        int firstWeek = calc.weekIndex(todayStr, sem->startDate).value_or(1);
        int lastWeek = calc.weekIndex(horizonStr, sem->startDate).value_or(firstWeek);

        auto occDates = projector.occurrenceDates(ev, *sem, horizonStr);
        std::set<std::string> validDates(occDates.begin(), occDates.end());
        std::set<std::string> seenDates;
        std::string baseDate = ev.startDate.value_or(ev.startTime.substr(0, std::min<size_t>(10, ev.startTime.size())));
        std::string freq = ev.frequency.value_or("none");

        for (int week = firstWeek; week <= std::max(firstWeek, lastWeek); ++week) {
            for (const auto& item : projector.project(ev, *sem, week, exceptions)) {
                if (item.status == TimelineItem::OccurrenceStatus::Cancelled) continue;
                if (!validDates.contains(item.date)) continue;
                if (freq == "none" && item.date != baseDate) continue;
                if (!seenDates.insert(item.date).second) continue;
                if (isSuppressedByCourse(item, activeCourses)) continue;

                auto startTp = parseDateAndTimeInZone(item.date, item.startTime.value_or("00:00"), tz);
                if (!startTp.has_value()) continue;
                auto fireTp = *startTp - std::chrono::minutes(offset);
                if (fireTp <= now) continue;

                plans.push_back(NotificationPlanItem{
                    "classflow_event_" + ev.id + "_" + item.date,
                    "calendar_event",
                    "日程提醒：" + ev.title,
                    (ev.location && !ev.location->empty()) ? *ev.location : "日程即将开始",
                    fireTp,
                });
            }
        }
    }

    std::sort(plans.begin(), plans.end(), [](const NotificationPlanItem& a, const NotificationPlanItem& b) {
        if (a.fireTime != b.fireTime) return a.fireTime < b.fireTime;
        return a.id < b.id;
    });
    if (plans.size() > limit) plans.resize(limit);
    return plans;
}

std::vector<NotificationPlanItem> NotificationPlanner::buildDailyBriefings(
    const std::vector<TimelineItem>& occurrences,
    int hour,
    int minute,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return {};

    const std::string tz = resolveZone(timeZoneId);
    auto [todayStr, _] = localDateAndMinutes(now, tz);
    auto todayYmd = parseIsoDate(todayStr);
    if (!todayYmd.has_value()) return {};

    std::string hStr = (hour < 10 ? "0" : "") + std::to_string(hour);
    std::string mStr = (minute < 10 ? "0" : "") + std::to_string(minute);
    std::string hhmm = hStr + ":" + mStr;

    const auto eligible = eligibleCourseItems(occurrences);
    std::vector<NotificationPlanItem> plans;

    for (size_t offset = 0; offset < kMaxDailyBriefings; ++offset) {
        auto dayYmd = addDays(*todayYmd, static_cast<int>(offset));
        std::string dayKey = formatIsoDate(dayYmd);
        auto fireTp = parseDateAndTimeInZone(dayKey, hhmm, tz);
        if (!fireTp.has_value() || *fireTp <= now) continue;

        std::vector<TimelineItem> dayItems;
        for (const auto& item : eligible) {
            if (item.date == dayKey) dayItems.push_back(item);
        }

        std::string body;
        if (dayItems.empty()) {
            body = "今天没有安排课程，好好休息吧！";
        } else {
            const auto& first = dayItems.front();
            std::string roomInfo = (first.location && !first.location->empty()) ? ("在 " + *first.location) : "";
            body = "今日共有 " + std::to_string(dayItems.size()) + " 节课。第一节《" + first.title + "》" +
                   roomInfo + "（" + first.startTime.value_or("") + " 开始）。";
        }

        plans.push_back(NotificationPlanItem{
            "classflow_daily_briefing_" + dayKey,
            "daily_briefing",
            "今日课表概览",
            body,
            *fireTp,
        });
    }
    return plans;
}

std::vector<NotificationPlanItem> NotificationPlanner::buildFullSchedule(
    const AppSettings& settings,
    const std::vector<TimelineItem>& occurrences,
    const std::vector<CalendarEvent>& events,
    const std::vector<Semester>& semesters,
    const std::vector<ScheduleException>& exceptions,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId) {
    std::vector<NotificationPlanItem> combined;
    if (settings.enableClassAlerts && settings.classAlertMinutes > 0) {
        auto cls = buildPreClassAlerts(occurrences, settings.classAlertMinutes, now, timeZoneId, kMaxPreClassAlerts);
        combined.insert(combined.end(), cls.begin(), cls.end());
    }
    auto cal = buildCalendarAlerts(events, semesters, exceptions, now, timeZoneId, kMaxCalendarAlerts, occurrences);
    combined.insert(combined.end(), cal.begin(), cal.end());
    if (settings.enableDailyBriefing) {
        auto br = buildDailyBriefings(occurrences, settings.dailyBriefingHour, settings.dailyBriefingMinute, now, timeZoneId);
        combined.insert(combined.end(), br.begin(), br.end());
    }
    std::sort(combined.begin(), combined.end(), [](const NotificationPlanItem& a, const NotificationPlanItem& b) {
        if (a.fireTime != b.fireTime) return a.fireTime < b.fireTime;
        return a.id < b.id;
    });
    return combined;
}

NotificationService::NotificationService(QObject* parent, DispatchFn customDispatcher)
    : QObject(parent), dispatcher_(std::move(customDispatcher)) {
    checkTimer_.setSingleShot(true);
    connect(&checkTimer_, &QTimer::timeout, this, [this]() {
        pollDueNotifications(std::chrono::system_clock::now());
    });
    if (!dispatcher_) {
        refreshDBusDaemonAvailabilityAsync();
    }
}

void NotificationService::rebuildSchedule(
    const AppSettings& settings,
    const std::vector<TimelineItem>& occurrences,
    const std::vector<CalendarEvent>& events,
    const std::vector<Semester>& semesters,
    const std::vector<ScheduleException>& exceptions,
    const std::string& timeZoneId) {
    auto now = std::chrono::system_clock::now();
    scheduled_ = NotificationPlanner::buildFullSchedule(
        settings, occurrences, events, semesters, exceptions, now, timeZoneId);
    armNextTimer(now);
}

void NotificationService::cancelAll() {
    checkTimer_.stop();
    scheduled_.clear();
}

bool NotificationService::isDBusDaemonAvailable() const {
    return dbusDaemonAvailable_;
}

void NotificationService::refreshDBusDaemonAvailabilityAsync() {
    if (availabilityCheckInFlight_) return;
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        if (dbusDaemonAvailable_) {
            dbusDaemonAvailable_ = false;
            emit daemonAvailabilityChanged(false);
        }
        return;
    }

    availabilityCheckInFlight_ = true;
    QDBusMessage query = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"),
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("NameHasOwner"));
    query << QStringLiteral("org.freedesktop.Notifications");

    auto* watcher = new QDBusPendingCallWatcher(bus.asyncCall(query), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher* w) {
        availabilityCheckInFlight_ = false;
        QDBusPendingReply<bool> reply = *w;
        const bool next = reply.isValid() && reply.value();
        w->deleteLater();
        if (next != dbusDaemonAvailable_) {
            dbusDaemonAvailable_ = next;
            emit daemonAvailabilityChanged(next);
        }
    });
}

bool NotificationService::dispatchViaDBus(const std::string& title, const std::string& body, int urgency) {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return false;

    QVariantMap hints;
    hints.insert(QStringLiteral("urgency"), static_cast<uchar>(std::clamp(urgency, 0, 2)));
    hints.insert(QStringLiteral("desktop-entry"), QStringLiteral("org.classflow.ClassFlow"));

    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"),
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("Notify"));
    msg << QStringLiteral("ClassFlow")
        << static_cast<uint>(0)
        << QStringLiteral("org.classflow.ClassFlow")
        << QString::fromStdString(title)
        << QString::fromStdString(body)
        << QStringList{}
        << hints
        << 5000;

    bus.asyncCall(msg);
    return true;
}

bool NotificationService::sendImmediateNotification(const std::string& title, const std::string& body, int urgency) {
    bool ok = dispatcher_ ? dispatcher_(title, body, urgency) : dispatchViaDBus(title, body, urgency);
    if (ok) {
        ++dispatchedCount_;
        emit notificationDispatched(QString::fromStdString(title), QString::fromStdString(body));
    }
    return ok;
}

bool NotificationService::sendDiagnosticAlert() {
    return sendImmediateNotification("ClassFlow 通知验收", "隔离测试通知，不修改课表数据", 1);
}

int NotificationService::pollDueNotifications(std::chrono::system_clock::time_point now) {
    int count = 0;
    std::vector<NotificationPlanItem> remaining;
    remaining.reserve(scheduled_.size());
    for (const auto& item : scheduled_) {
        if (item.fireTime <= now) {
            if (std::find(firedIds_.begin(), firedIds_.end(), item.id) == firedIds_.end()) {
                if (sendImmediateNotification(item.title, item.body, 1)) {
                    firedIds_.push_back(item.id);
                    if (firedIds_.size() > 256) firedIds_.erase(firedIds_.begin());
                    ++count;
                }
            }
        } else {
            remaining.push_back(item);
        }
    }
    scheduled_ = std::move(remaining);
    armNextTimer(now);
    return count;
}

void NotificationService::armNextTimer(std::chrono::system_clock::time_point now) {
    checkTimer_.stop();
    if (scheduled_.empty()) return;
    auto nextTp = scheduled_.front().fireTime;
    auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(nextTp - now).count();
    long long clampedMs = std::clamp<long long>(ms, 250LL, 3600LL * 1000LL);
    checkTimer_.start(static_cast<int>(clampedMs));
}

} // namespace classflow
