#include "platform/notifications/NotificationService.h"
#include "core/engine/CourseEventConflictResolver.h"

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

QString freedesktopSoundName(const QString& sound) {
    if (sound == QStringLiteral("none") || sound.isEmpty()) return {};
    if (sound == QStringLiteral("default")) return QStringLiteral("bell");
    if (sound == QStringLiteral("Glass")) return QStringLiteral("complete");
    if (sound == QStringLiteral("Hero")) return QStringLiteral("message");
    if (sound == QStringLiteral("Ping")) return QStringLiteral("message-new-instant");
    if (sound == QStringLiteral("Submarine")) return QStringLiteral("alarm-clock-elapsed");
    if (sound == QStringLiteral("Funk")) return QStringLiteral("audio-test-signal");
    if (sound == QStringLiteral("Bottle")) return QStringLiteral("bell");
    if (sound == QStringLiteral("Pop")) return QStringLiteral("message");
    if (sound == QStringLiteral("Purr")) return QStringLiteral("service-login");
    return QStringLiteral("bell");
}

bool dispatchViaDBus(const std::string& title, const std::string& body, int urgency) {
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
    size_t limit,
    bool includeStartAlert) {
    if (limit == 0 || (offsetMinutes <= 0 && !includeStartAlert)) return {};

    const auto eligible = eligibleCourseItems(occurrences);
    const std::string tz = resolveZone(timeZoneId);
    std::vector<NotificationPlanItem> plans;
    for (const auto& item : eligible) {
        const std::string startTime = item.startTime.value_or("08:00");
        auto startTp = parseDateAndTimeInZone(item.date, startTime, tz);
        if (!startTp.has_value()) continue;

        const std::string sectionLabel = item.startSection == item.endSection
                                             ? "第 " + std::to_string(item.startSection) + " 节"
                                             : "第 " + std::to_string(item.startSection) + "-" +
                                                   std::to_string(item.endSection) + " 节";
        std::string location = item.location.value_or("");
        std::string teacher = item.teacher.value_or("");
        const std::string sourceId = item.courseId.value_or(item.id);

        if (offsetMinutes > 0) {
            auto fireTp = *startTp - std::chrono::minutes(offsetMinutes);
            if (fireTp > now) {
                std::string subtitle = "还有 " + std::to_string(offsetMinutes) + " 分钟";
                if (!location.empty()) subtitle += " · 教室：" + location;
                std::string body = startTime + " 上课（" + sectionLabel + "）";
                if (!teacher.empty()) body += " | 教师：" + teacher;
                if (!location.empty()) body += " | 教室：" + location;
                plans.push_back(NotificationPlanItem{
                    "classflow_alert_" + item.id,
                    "class_alert",
                    "即将上课：" + item.title,
                    body,
                    fireTp,
                    subtitle,
                    *startTp,
                    item.color,
                    "timetable",
                    sourceId,
                    item.date,
                    false,
                    true,
                    false,
                });
            }
        }

        if (includeStartAlert && *startTp > now) {
            std::string subtitle = sectionLabel;
            if (!location.empty()) subtitle += " · 教室：" + location;
            std::string body = "现在开始（" + startTime + "）";
            if (!teacher.empty()) body += " | 教师：" + teacher;
            if (!location.empty()) body += " | 教室：" + location;
            plans.push_back(NotificationPlanItem{
                "classflow_alert_start_" + item.id,
                "class_alert",
                "开始上课：" + item.title,
                body,
                *startTp,
                subtitle,
                *startTp,
                item.color,
                "timetable",
                sourceId,
                item.date,
                true,
                true,
                false,
            });
        }
    }

    std::sort(plans.begin(), plans.end(), [](const NotificationPlanItem& a, const NotificationPlanItem& b) {
        if (a.fireTime != b.fireTime) return a.fireTime < b.fireTime;
        return a.id < b.id;
    });
    if (plans.size() > limit) plans.resize(limit);
    return plans;
}

std::vector<NotificationPlanItem> NotificationPlanner::buildCalendarAlerts(
    const std::vector<CalendarEvent>& events,
    const std::vector<Semester>& semesters,
    const std::vector<ScheduleException>& exceptions,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId,
    size_t limit,
    std::optional<int> defaultAlertMinutes,
    int allDayAlertHour,
    int allDayAlertMinute,
    const std::vector<TimelineItem>& courseOccurrences,
    const std::vector<SectionTime>& sections) {
    if (limit == 0) return {};

    const std::string tz = resolveZone(timeZoneId);
    WeekCalculator calc(tz);
    auto [todayStr, _] = localDateAndMinutes(now, tz);
    auto todayYmd = parseIsoDate(todayStr);
    if (!todayYmd.has_value()) return {};

    const int safeAllDayHour = std::clamp(allDayAlertHour, 0, 23);
    const int safeAllDayMinute = std::clamp(allDayAlertMinute, 0, 59);
    CalendarEventProjector projector(tz);
    std::vector<NotificationPlanItem> plans;

    for (const auto& ev : events) {
        std::optional<int> resolvedOffset;
        if (ev.alertMinutesBefore.has_value()) {
            resolvedOffset = *ev.alertMinutesBefore;
        } else if (ev.reminderConfigured != true && defaultAlertMinutes.has_value()) {
            resolvedOffset = *defaultAlertMinutes;
        }
        if (!resolvedOffset.has_value() || *resolvedOffset < 0) continue;
        const int offset = *resolvedOffset;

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
        if (lastWeek < 1) continue;

        auto occDates = projector.occurrenceDates(ev, *sem, horizonStr);
        std::set<std::string> validDates(occDates.begin(), occDates.end());
        std::set<std::string> seenDates;
        std::string baseDate = ev.startDate.value_or(ev.startTime.substr(0, std::min<size_t>(10, ev.startTime.size())));
        const bool recurring = CalendarEventProjector::normalizedFrequency(ev.frequency) != "none";

        for (int week = std::max(1, firstWeek); week <= std::max(firstWeek, lastWeek); ++week) {
            for (const auto& item : projector.project(ev, *sem, week, exceptions)) {
                if (item.status == TimelineItem::OccurrenceStatus::Cancelled) continue;
                if (CourseEventConflictResolver::isSuppressed(item, courseOccurrences, sections)) continue;
                if (!validDates.contains(item.date)) continue;
                if (!recurring && item.date != baseDate) continue;
                if (!seenDates.insert(item.date).second) continue;

                const bool allDay = ev.isAllDay || item.isAllDay;
                std::chrono::system_clock::time_point startTp{};
                std::chrono::system_clock::time_point fireTp{};
                std::string startClock;
                if (allDay) {
                    std::string hhmm = (safeAllDayHour < 10 ? "0" : "") + std::to_string(safeAllDayHour) +
                                       ":" + (safeAllDayMinute < 10 ? "0" : "") + std::to_string(safeAllDayMinute);
                    auto morning = parseDateAndTimeInZone(item.date, hhmm, tz);
                    if (!morning.has_value()) continue;
                    const int daysBefore = offset >= 1440 ? offset / 1440 : 0;
                    startTp = *morning;
                    fireTp = *morning - std::chrono::hours(24 * daysBefore);
                    startClock = "全天";
                } else {
                    auto parsed = parseDateAndTimeInZone(item.date, item.startTime.value_or("00:00"), tz);
                    if (!parsed.has_value()) continue;
                    startTp = *parsed;
                    fireTp = *parsed - std::chrono::minutes(offset);
                    startClock = item.startTime.value_or("00:00");
                }
                if (fireTp <= now) continue;

                std::string title;
                std::string subtitle;
                std::string body;
                if (allDay) {
                    title = "今日日程：" + ev.title;
                    subtitle = ev.location && !ev.location->empty() ? "全天 · " + *ev.location : "全天日程";
                    body = offset >= 1440
                               ? "提前 " + std::to_string(offset / 1440) + " 天提醒（" + item.date + "）"
                               : "今日全天日程";
                } else if (offset == 0) {
                    title = "日程开始：" + ev.title;
                    subtitle = ev.location && !ev.location->empty()
                                   ? startClock + " · " + *ev.location
                                   : startClock + " 开始";
                    body = "日程现在开始（" + startClock + "）";
                } else {
                    title = "日程提醒：" + ev.title;
                    std::string lead = offset >= 60 && offset % 60 == 0
                                           ? std::to_string(offset / 60) + " 小时"
                                           : std::to_string(offset) + " 分钟";
                    subtitle = ev.location && !ev.location->empty()
                                   ? "还有 " + lead + " · " + *ev.location
                                   : "还有 " + lead + "开始";
                    body = "开始时间：" + startClock;
                }
                if (ev.location && !ev.location->empty() && !allDay) body += " | 地点：" + *ev.location;

                plans.push_back(NotificationPlanItem{
                    "classflow_event_" + ev.id + "_" + item.date,
                    "calendar_event",
                    title,
                    body,
                    fireTp,
                    subtitle,
                    startTp,
                    ev.color,
                    "timetable",
                    ev.id,
                    item.date,
                    !allDay && offset == 0,
                    true,
                    allDay,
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

std::vector<NotificationPlanItem> NotificationPlanner::buildTaskAlerts(
    const std::vector<PomodoroTask>& tasks,
    int offsetMinutes,
    int allDayAlertHour,
    int allDayAlertMinute,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId,
    size_t limit) {
    if (limit == 0 || offsetMinutes < 0) return {};
    const std::string tz = resolveZone(timeZoneId);
    auto [todayStr, _] = localDateAndMinutes(now, tz);
    auto todayYmd = parseIsoDate(todayStr);
    if (!todayYmd.has_value()) return {};
    const std::string horizon = formatIsoDate(addDays(*todayYmd, 8));
    const int safeHour = std::clamp(allDayAlertHour, 0, 23);
    const int safeMinute = std::clamp(allDayAlertMinute, 0, 59);
    const std::string hhmm = (safeHour < 10 ? "0" : "") + std::to_string(safeHour) + ":" +
                             (safeMinute < 10 ? "0" : "") + std::to_string(safeMinute);

    std::vector<NotificationPlanItem> plans;
    for (const auto& task : tasks) {
        if (task.isCompleted || !task.dueDate.has_value()) continue;
        std::string raw = *task.dueDate;
        std::string normalized = raw;
        std::replace(normalized.begin(), normalized.end(), 'T', ' ');
        if (normalized.size() < 10) continue;
        const std::string dayKey = normalized.substr(0, 10);
        if (dayKey < todayStr || dayKey > horizon) continue;

        std::chrono::system_clock::time_point dueTp{};
        std::chrono::system_clock::time_point fireTp{};
        std::string timeText;
        bool dateOnly = true;
        if (normalized.size() >= 16 && normalized[10] == ' ') {
            auto parsed = parseDateAndTimeInZone(dayKey, normalized.substr(11, 5), tz);
            if (parsed.has_value()) {
                dueTp = *parsed;
                fireTp = *parsed - std::chrono::minutes(offsetMinutes);
                timeText = normalized.substr(11, 5);
                dateOnly = false;
            }
        }
        if (dateOnly) {
            auto parsed = parseDateAndTimeInZone(dayKey, hhmm, tz);
            if (!parsed.has_value()) continue;
            dueTp = *parsed;
            fireTp = *parsed;
            timeText = "今日截止";
        }
        if (fireTp <= now) continue;

        std::string subtitle = dateOnly
                                   ? "今日待办截止提醒"
                                   : (offsetMinutes == 0 ? "截止时间 " + timeText
                                                         : "距截止还有 " + std::to_string(offsetMinutes) +
                                                               " 分钟（" + timeText + "）");
        std::string body = "待办事项即将截止，请及时处理。";
        if (task.notes.has_value() && !task.notes->empty()) {
            const QString truncated = QString::fromStdString(*task.notes).left(60);
            body = "截止：" + timeText + " | " + truncated.toStdString();
        }
        plans.push_back(NotificationPlanItem{
            "classflow_task_" + task.id,
            "task_due",
            "待办提醒：" + task.title,
            body,
            fireTp,
            subtitle,
            dueTp,
            "#F59E0B",
            "study",
            task.id,
            dayKey,
            offsetMinutes == 0,
            true,
            false,
        });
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
    const std::string& timeZoneId,
    const std::vector<CalendarEvent>& events,
    const std::vector<PomodoroTask>& tasks,
    const std::vector<Semester>& semesters,
    const std::vector<ScheduleException>& exceptions,
    const std::vector<SectionTime>& sections) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return {};

    const std::string tz = resolveZone(timeZoneId);
    auto [todayStr, _] = localDateAndMinutes(now, tz);
    auto todayYmd = parseIsoDate(todayStr);
    if (!todayYmd.has_value()) return {};

    std::string hhmm = (hour < 10 ? "0" : "") + std::to_string(hour) + ":" +
                       (minute < 10 ? "0" : "") + std::to_string(minute);

    const auto eligible = eligibleCourseItems(occurrences);

    std::vector<TimelineItem> projectedEvents;
    if (!events.empty() && !semesters.empty()) {
        const std::string horizon = formatIsoDate(addDays(*todayYmd, 8));
        WeekCalculator calc(tz);
        CalendarEventProjector projector(tz);
        std::set<std::string> seen;
        for (const auto& ev : events) {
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
            const int firstWeek = std::max(1, calc.weekIndex(todayStr, sem->startDate).value_or(1));
            const int lastWeek = std::max(firstWeek, calc.weekIndex(horizon, sem->startDate).value_or(firstWeek));
            for (int week = firstWeek; week <= lastWeek; ++week) {
                for (const auto& item : projector.project(ev, *sem, week, exceptions)) {
                    if (item.status == TimelineItem::OccurrenceStatus::Cancelled) continue;
                    if (CourseEventConflictResolver::isSuppressed(item, eligible, sections)) continue;
                    if (item.date < todayStr || item.date > horizon) continue;
                    if (!seen.insert(item.date + "|" + item.id).second) continue;
                    projectedEvents.push_back(item);
                }
            }
        }
    }

    std::vector<NotificationPlanItem> plans;
    for (size_t offset = 0; offset < kMaxDailyBriefings; ++offset) {
        auto dayYmd = addDays(*todayYmd, static_cast<int>(offset));
        std::string dayKey = formatIsoDate(dayYmd);
        auto fireTp = parseDateAndTimeInZone(dayKey, hhmm, tz);
        if (!fireTp.has_value() || *fireTp <= now) continue;

        std::vector<TimelineItem> dayCourses;
        for (const auto& item : eligible) {
            if (item.date == dayKey) dayCourses.push_back(item);
        }
        std::vector<TimelineItem> dayEvents;
        for (const auto& item : projectedEvents) {
            if (item.date == dayKey) dayEvents.push_back(item);
        }
        std::vector<const PomodoroTask*> dayTasks;
        for (const auto& task : tasks) {
            if (task.isCompleted || !task.dueDate.has_value()) continue;
            std::string due = *task.dueDate;
            std::replace(due.begin(), due.end(), 'T', ' ');
            if (due.size() >= 10 && due.substr(0, 10) == dayKey) dayTasks.push_back(&task);
        }

        std::vector<std::string> countParts;
        if (!dayCourses.empty()) countParts.push_back(std::to_string(dayCourses.size()) + " 节课");
        if (!dayEvents.empty()) countParts.push_back(std::to_string(dayEvents.size()) + " 个日程");
        if (!dayTasks.empty()) countParts.push_back(std::to_string(dayTasks.size()) + " 项待办到期");

        std::string subtitle;
        std::string body;
        if (countParts.empty()) {
            subtitle = "全天无排期";
            body = "今天暂无课程、日程与到期待办，享受轻松的一天！";
        } else {
            subtitle = "今日共 ";
            for (size_t i = 0; i < countParts.size(); ++i) {
                if (i > 0) subtitle += " · ";
                subtitle += countParts[i];
            }
            std::vector<TimelineItem> timed = dayCourses;
            for (const auto& item : dayEvents) {
                if (!item.isAllDay) timed.push_back(item);
            }
            std::sort(timed.begin(), timed.end(), [](const TimelineItem& a, const TimelineItem& b) {
                return a.startTime.value_or("99:99") < b.startTime.value_or("99:99");
            });
            std::vector<std::string> details;
            if (!timed.empty()) {
                const auto& first = timed.front();
                std::string room = (first.location && !first.location->empty()) ? "（" + *first.location + "）" : "";
                std::string kind = first.sourceType == TimelineItem::SourceType::Course ? "首节课" : "首个日程";
                details.push_back(kind + "：" + first.startTime.value_or("") + "《" + first.title + "》" + room);
            } else {
                for (const auto& item : dayEvents) {
                    if (item.isAllDay) {
                        details.push_back("全天日程：《" + item.title + "》");
                        break;
                    }
                }
            }
            if (!dayTasks.empty()) details.push_back("待办截止：《" + dayTasks.front()->title + "》");
            body = details.empty() ? "今日行程已准备就绪。" : details[0];
            for (size_t i = 1; i < details.size(); ++i) body += "；" + details[i];
        }

        plans.push_back(NotificationPlanItem{
            "classflow_daily_briefing_" + dayKey,
            "daily_briefing",
            "今日行程概览",
            body,
            *fireTp,
            subtitle,
            *fireTp,
            "#0EA5E9",
            dayCourses.empty() && !dayEvents.empty() ? "schedule" : "timetable",
            dayKey,
            dayKey,
            false,
            false,
            false,
        });
    }
    return plans;
}

std::vector<NotificationPlanItem> NotificationPlanner::buildFullSchedule(
    const AppSettings& settings,
    const std::vector<TimelineItem>& occurrences,
    const std::vector<CalendarEvent>& events,
    const std::vector<PomodoroTask>& tasks,
    const std::vector<Semester>& semesters,
    const std::vector<ScheduleException>& exceptions,
    std::chrono::system_clock::time_point now,
    const std::string& timeZoneId) {
    std::vector<NotificationPlanItem> combined;
    std::vector<SectionTime> currentSections;
    for (const auto& semester : semesters) {
        if (semester.isCurrent) { currentSections = semester.sections; break; }
    }
    if (settings.enableClassAlerts && settings.classAlertMinutes > 0) {
        auto cls = buildPreClassAlerts(occurrences, settings.classAlertMinutes, now, timeZoneId,
                                       kMaxPreClassAlerts, settings.enableClassStartAlert);
        combined.insert(combined.end(), cls.begin(), cls.end());
    }
    if (settings.enableCalendarAlerts) {
        auto cal = buildCalendarAlerts(events, semesters, exceptions, now, timeZoneId,
                                       kMaxCalendarAlerts, settings.defaultCalendarAlertMinutes,
                                       settings.allDayAlertHour, settings.allDayAlertMinute,
                                       occurrences, currentSections);
        combined.insert(combined.end(), cal.begin(), cal.end());
    }
    if (settings.enableTaskDueAlerts) {
        auto due = buildTaskAlerts(tasks, settings.taskAlertMinutes, settings.allDayAlertHour,
                                   settings.allDayAlertMinute, now, timeZoneId);
        combined.insert(combined.end(), due.begin(), due.end());
    }
    if (settings.enableDailyBriefing) {
        auto br = buildDailyBriefings(occurrences, settings.dailyBriefingHour,
                                      settings.dailyBriefingMinute, now, timeZoneId,
                                      events, tasks, semesters, exceptions, currentSections);
        combined.insert(combined.end(), br.begin(), br.end());
    }
    std::sort(combined.begin(), combined.end(), [](const NotificationPlanItem& a, const NotificationPlanItem& b) {
        if (a.fireTime != b.fireTime) return a.fireTime < b.fireTime;
        return a.id < b.id;
    });
    if (combined.size() > kMaxTotalNotifications) combined.resize(kMaxTotalNotifications);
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
        auto bus = QDBusConnection::sessionBus();
        bus.connect(QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("/org/freedesktop/Notifications"),
                    QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("ActionInvoked"),
                    this, SLOT(onNotificationActionInvoked(uint,QString)));
        bus.connect(QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("/org/freedesktop/Notifications"),
                    QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("NotificationClosed"),
                    this, SLOT(onNotificationClosed(uint,uint)));
    }
}

void NotificationService::rebuildSchedule(
    const AppSettings& settings,
    const std::vector<TimelineItem>& occurrences,
    const std::vector<CalendarEvent>& events,
    const std::vector<PomodoroTask>& tasks,
    const std::vector<Semester>& semesters,
    const std::vector<ScheduleException>& exceptions,
    const std::string& timeZoneId) {
    auto now = std::chrono::system_clock::now();
    soundName_ = QString::fromStdString(settings.notificationSoundName);
    floatingHudEnabled_ = settings.enableFloatingReminderHUD;
    timeSensitiveEnabled_ = settings.enableTimeSensitiveAlerts;
    scheduled_ = NotificationPlanner::buildFullSchedule(
        settings, occurrences, events, tasks, semesters, exceptions, now, timeZoneId);
    for (const auto& snoozed : snoozed_) {
        scheduled_.push_back(snoozed);
    }
    std::sort(scheduled_.begin(), scheduled_.end(), [](const NotificationPlanItem& a, const NotificationPlanItem& b) {
        if (a.fireTime != b.fireTime) return a.fireTime < b.fireTime;
        return a.id < b.id;
    });
    if (scheduled_.size() > NotificationPlanner::kMaxTotalNotifications) {
        scheduled_.resize(NotificationPlanner::kMaxTotalNotifications);
    }
    armNextTimer(now);
}

void NotificationService::cancelAll() {
    checkTimer_.stop();
    scheduled_.clear();
    snoozed_.clear();
    if (!activeNotifications_.isEmpty()) {
        auto bus = QDBusConnection::sessionBus();
        for (auto it = activeNotifications_.constBegin(); it != activeNotifications_.constEnd(); ++it) {
            if (!bus.isConnected()) break;
            QDBusMessage msg = QDBusMessage::createMethodCall(
                QStringLiteral("org.freedesktop.Notifications"),
                QStringLiteral("/org/freedesktop/Notifications"),
                QStringLiteral("org.freedesktop.Notifications"),
                QStringLiteral("CloseNotification"));
            msg << it.key();
            bus.asyncCall(msg);
        }
        activeNotifications_.clear();
    }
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
            const auto seconds = std::chrono::duration_cast<std::chrono::seconds>(
                item.fireTime.time_since_epoch()).count();
            const std::string fireKey = item.id + "_" + std::to_string(seconds);
            if (std::find(firedIds_.begin(), firedIds_.end(), fireKey) == firedIds_.end()) {
                firedIds_.push_back(fireKey);
                if (firedIds_.size() > 256) firedIds_.erase(firedIds_.begin());
                const auto age = std::chrono::duration_cast<std::chrono::seconds>(now - item.fireTime);
                if (age <= std::chrono::seconds(300)) {
                    const bool ok = dispatcher_
                                        ? dispatcher_(item.title, item.body, timeSensitiveEnabled_ ? 2 : 1)
                                        : dispatchPlan(item);
                    if (ok) ++count;
                    emit notificationTriggered(planToVariant(item));
                }
            }
        } else {
            remaining.push_back(item);
        }
    }
    scheduled_ = std::move(remaining);
    snoozed_.erase(std::remove_if(snoozed_.begin(), snoozed_.end(), [&](const NotificationPlanItem& s) {
        if (s.fireTime > now) return false;
        const auto seconds = std::chrono::duration_cast<std::chrono::seconds>(
            s.fireTime.time_since_epoch()).count();
        const std::string key = s.id + "_" + std::to_string(seconds);
        return std::find(firedIds_.begin(), firedIds_.end(), key) != firedIds_.end();
    }), snoozed_.end());
    armNextTimer(now);
    return count;
}

QString NotificationService::soundNameForPlan() const {
    return freedesktopSoundName(soundName_);
}

QVariantMap NotificationService::planToVariant(const NotificationPlanItem& plan) {
    auto seconds = [](std::chrono::system_clock::time_point tp) -> qint64 {
        return std::chrono::duration_cast<std::chrono::seconds>(tp.time_since_epoch()).count();
    };
    return {
        {"id", QString::fromStdString(plan.id)},
        {"category", QString::fromStdString(plan.category)},
        {"title", QString::fromStdString(plan.title)},
        {"subtitle", QString::fromStdString(plan.subtitle)},
        {"body", QString::fromStdString(plan.body)},
        {"fireTime", seconds(plan.fireTime)},
        {"eventStartTime", seconds(plan.eventStartTime)},
        {"color", QString::fromStdString(plan.colorHex)},
        {"targetTab", QString::fromStdString(plan.targetTab)},
        {"sourceId", QString::fromStdString(plan.sourceId)},
        {"eventDate", QString::fromStdString(plan.eventDate)},
        {"isStartAlert", plan.isStartAlert},
        {"allowsSnooze", plan.allowsSnooze},
        {"isAllDay", plan.isAllDay},
    };
}

bool NotificationService::dispatchPlan(const NotificationPlanItem& plan) {
    // The in-app HUD is the single visible surface while it is enabled. Showing
    // a second system notification here caused duplicate, overlapping cards.
    if (floatingHudEnabled_) return true;

    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return false;

    QVariantMap hints;
    hints.insert(QStringLiteral("urgency"), static_cast<uchar>(timeSensitiveEnabled_ ? 2 : 1));
    hints.insert(QStringLiteral("desktop-entry"), QStringLiteral("org.classflow.ClassFlow"));
    const QString sound = soundNameForPlan();
    if (!sound.isEmpty()) {
        hints.insert(QStringLiteral("sound-name"), sound);
    } else if (soundName_ == QStringLiteral("none")) {
        hints.insert(QStringLiteral("suppress-sound"), true);
    }

    QStringList actions;
    if (plan.allowsSnooze) {
        actions << QStringLiteral("default") << QStringLiteral("查看")
                << QStringLiteral("snooze") << QStringLiteral("稍后 5 分钟");
    } else {
        actions << QStringLiteral("default") << QStringLiteral("查看");
    }

    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"),
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("Notify"));
    msg << QStringLiteral("ClassFlow")
        << static_cast<uint>(0)
        << QStringLiteral("org.classflow.ClassFlow")
        << QString::fromStdString(plan.title)
        << QString::fromStdString(plan.body)
        << actions
        << hints
        << 10000;

    auto* watcher = new QDBusPendingCallWatcher(bus.asyncCall(msg), this);
    const NotificationPlanItem captured = plan;
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, captured](QDBusPendingCallWatcher* w) {
        QDBusPendingReply<uint> reply = *w;
        if (reply.isValid()) {
            activeNotifications_.insert(reply.value(), captured);
        }
        w->deleteLater();
    });
    return true;
}

void NotificationService::snoozePlan(const NotificationPlanItem& plan, int minutes) {
    if (minutes <= 0) return;
    NotificationPlanItem snoozed = plan;
    const auto now = std::chrono::system_clock::now();
    snoozed.fireTime = now + std::chrono::minutes(minutes);
    const auto epoch = std::chrono::duration_cast<std::chrono::seconds>(
        now.time_since_epoch()).count();
    snoozed.id = plan.id + "_snooze_" + std::to_string(minutes) + "m_" + std::to_string(epoch);
    snoozed.title = "稍后提醒：" + plan.title;
    snoozed_.push_back(snoozed);
    scheduled_.push_back(std::move(snoozed));
    std::sort(scheduled_.begin(), scheduled_.end(), [](const NotificationPlanItem& a, const NotificationPlanItem& b) {
        if (a.fireTime != b.fireTime) return a.fireTime < b.fireTime;
        return a.id < b.id;
    });
    armNextTimer(std::chrono::system_clock::now());
}

void NotificationService::onNotificationActionInvoked(uint id, const QString& action) {
    auto it = activeNotifications_.find(id);
    if (it == activeNotifications_.end()) return;
    emit notificationActivated(planToVariant(it.value()),
                               action == QStringLiteral("snooze") ? QStringLiteral("snooze")
                                                                  : QStringLiteral("open"));
}

void NotificationService::onNotificationClosed(uint id, uint /*reason*/) {
    activeNotifications_.remove(id);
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
