#include "app/state/AppState.h"
#include "app/state/VariantHelpers.h"

#include "core/engine/CalendarEventProjector.h"
#include "core/engine/ScheduleMutationCoordinator.h"
#include "core/engine/TaskRecurrence.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include "platform/notifications/NotificationService.h"

#include <QDateTime>
#include <algorithm>
#include <chrono>
#include <set>

namespace classflow {

namespace {

using detail::boolVal;
using detail::dblVal;
using detail::intVal;
using detail::strVal;
using detail::variantListToIntSet;
using detail::variantListToIntVector;

std::optional<CourseSchedule> courseScheduleFromVariant(const QVariantMap& m, int totalWeeks, bool* valid) {
    CourseSchedule s;
    const QString id = strVal(m, "id").trimmed();
    s.id = id.isEmpty() ? generateUuid() : id.toStdString();
    s.dayOfWeek = std::clamp(intVal(m, "dayOfWeek", 1), 1, 7);
    s.startSection = std::max(1, intVal(m, "startSection", 1));
    s.endSection = std::max(s.startSection, intVal(m, "endSection", s.startSection + 1));
    if (QString room = strVal(m, "classroom").trimmed(); !room.isEmpty()) {
        s.classroom = room.toStdString();
    }
    if (QString teacher = strVal(m, "teacher").trimmed(); !teacher.isEmpty()) {
        s.teacher = teacher.toStdString();
    }
    const QString timeMode = strVal(m, "timeMode", QStringLiteral("")).trimmed();
    if (timeMode != QStringLiteral("section")) {
        if (QString start = strVal(m, "customStartTime").trimmed(); !start.isEmpty()) {
            s.customStartTime = start.toStdString();
        }
        if (QString end = strVal(m, "customEndTime").trimmed(); !end.isEmpty()) {
            s.customEndTime = end.toStdString();
        }
    }
    s.weekPattern.startWeek = std::max(1, intVal(m, "startWeek", 1));
    s.weekPattern.endWeek = std::max(s.weekPattern.startWeek,
                                     intVal(m, "endWeek", std::max(1, totalWeeks)));
    s.weekPattern.type = WeekPattern::typeFromString(
        strVal(m, "weekType", QStringLiteral("all")).toStdString());
    if (s.weekPattern.type == WeekPattern::Type::Custom) {
        auto weeks = variantListToIntVector(m.value("customWeeks").toList());
        if (weeks.empty()) {
            if (valid) *valid = false;
            return std::nullopt;
        }
        s.weekPattern.customWeeks = std::move(weeks);
    }
    if (valid) *valid = true;
    return s;
}

QString formatMMSS(int totalSeconds) {
    int clamped = std::max(0, totalSeconds);
    int m = clamped / 60;
    int s = clamped % 60;
    return QString::asprintf("%02d:%02d", m, s);
}

std::string eventEffectiveStartDate(const CalendarEvent& ev) {
    if (ev.startDate && !ev.startDate->empty()) return *ev.startDate;
    return ev.startTime.substr(0, std::min<size_t>(10, ev.startTime.size()));
}

void normalizeEventRecurrence(CalendarEvent& ev) {
    const bool recurring = CalendarEventProjector::normalizedFrequency(ev.frequency) != "none";
    if (!recurring) {
        ev.endRepeatType = "never";
        ev.endRepeatUntil.reset();
        ev.endRepeatCount.reset();
        if (!ev.isAllDay) ev.endDate.reset();
        return;
    }
    ev.endDate.reset();
    const std::string repeat = CalendarEventProjector::normalizedEndRepeatType(ev.endRepeatType);
    if (repeat != "untilDate") ev.endRepeatUntil.reset();
    if (repeat != "count") ev.endRepeatCount.reset();
    if (ev.endRepeatCount.has_value()) ev.endRepeatCount = std::max(1, *ev.endRepeatCount);
}

} // namespace

QString AppState::addCourse(const QVariantMap& input) {
    if (!cachedSemester_) return {};
    QString name = strVal(input, "name").trimmed();
    if (name.isEmpty()) {
        setToast(QStringLiteral("课程名称不能为空"), true);
        return {};
    }
    Course c;
    c.id = generateUuid();
    c.semesterId = cachedSemester_->id;
    c.name = name.toStdString();
    if (QString t = strVal(input, "teacher").trimmed(); !t.isEmpty()) c.teacher = t.toStdString();
    if (double cr = dblVal(input, "credit", 0.0); cr > 0.0) c.credit = cr;
    if (QString n = strVal(input, "notes").trimmed(); !n.isEmpty()) c.notes = n.toStdString();
    QString color = strVal(input, "color", QStringLiteral("#4F46E5"));
    c.color = color.isEmpty() ? "#4F46E5" : color.toStdString();

    QVariantList scheduleMaps;
    if (input.contains("schedules")) {
        scheduleMaps = input.value("schedules").toList();
    } else {
        scheduleMaps.push_back(input);
    }
    for (const auto& value : scheduleMaps) {
        const QVariantMap scheduleMap = value.toMap();
        bool valid = false;
        auto schedule = courseScheduleFromVariant(scheduleMap, cachedSemester_->totalWeeks, &valid);
        if (!valid || !schedule.has_value()) {
            setToast(QStringLiteral("自定义周次模式至少需要选择 1 周"), true);
            return {};
        }
        c.schedules.push_back(std::move(*schedule));
    }
    if (c.schedules.empty()) {
        setToast(QStringLiteral("课程至少需要一个上课时段"), true);
        return {};
    }
    QString newId = QString::fromStdString(c.id);
    payload_.courses.push_back(std::move(c));
    saveAndRefresh(true);
    setToast(QStringLiteral("已添加课程：%1").arg(name));
    return newId;
}

bool AppState::updateCourse(const QString& courseId, const QVariantMap& input) {
    const std::string cid = courseId.toStdString();
    for (auto& c : payload_.courses) {
        if (c.id != cid) continue;
        if (input.contains("name")) {
            QString n = strVal(input, "name").trimmed();
            if (!n.isEmpty()) c.name = n.toStdString();
        }
        if (input.contains("teacher")) {
            QString t = strVal(input, "teacher").trimmed();
            c.teacher = t.isEmpty() ? std::nullopt : std::optional<std::string>(t.toStdString());
        }
        if (input.contains("credit")) {
            double cr = dblVal(input, "credit", 0.0);
            c.credit = cr > 0.0 ? std::optional<double>(cr) : std::nullopt;
        }
        if (input.contains("notes")) {
            QString n = strVal(input, "notes").trimmed();
            c.notes = n.isEmpty() ? std::nullopt : std::optional<std::string>(n.toStdString());
        }
        if (input.contains("color")) {
            QString col = strVal(input, "color");
            if (!col.isEmpty()) c.color = col.toStdString();
        }
        if (input.contains("schedules")) {
            std::set<std::string> previousIds;
            for (const auto& s : c.schedules) previousIds.insert(toLowerAscii(s.id));
            std::vector<CourseSchedule> nextSchedules;
            std::set<std::string> nextIds;
            for (const auto& value : input.value("schedules").toList()) {
                bool valid = false;
                auto schedule = courseScheduleFromVariant(value.toMap(), totalWeeks(), &valid);
                if (!valid || !schedule.has_value()) {
                    setToast(QStringLiteral("自定义周次模式至少需要选择 1 周"), true);
                    return false;
                }
                nextIds.insert(toLowerAscii(schedule->id));
                nextSchedules.push_back(std::move(*schedule));
            }
            if (nextSchedules.empty()) {
                setToast(QStringLiteral("课程至少需要一个上课时段"), true);
                return false;
            }
            for (const auto& oldId : previousIds) {
                if (!nextIds.contains(oldId)) {
                    payload_.tombstones.push_back(SyncTombstone{oldId, "schedule"});
                }
            }
            // A schedule that still exists must not stay tombstoned from an
            // earlier delete/undo cycle.
            payload_.tombstones.erase(
                std::remove_if(payload_.tombstones.begin(), payload_.tombstones.end(),
                               [&](const SyncTombstone& tomb) {
                                   return (tomb.entityType == "schedule" || tomb.entityType == "courseSchedule") &&
                                          nextIds.contains(toLowerAscii(tomb.entityId));
                               }),
                payload_.tombstones.end());
            c.schedules = std::move(nextSchedules);
        } else if (input.contains("scheduleId") && !c.schedules.empty()) {
            const std::string sid = strVal(input, "scheduleId").toStdString();
            for (auto& s : c.schedules) {
                if (!sid.empty() && s.id != sid) continue;
                if (input.contains("dayOfWeek")) s.dayOfWeek = std::clamp(intVal(input, "dayOfWeek", s.dayOfWeek), 1, 7);
                if (input.contains("startSection")) s.startSection = std::max(1, intVal(input, "startSection", s.startSection));
                if (input.contains("endSection")) s.endSection = std::max(s.startSection, intVal(input, "endSection", s.endSection));
                if (input.contains("classroom")) {
                    QString r = strVal(input, "classroom").trimmed();
                    s.classroom = r.isEmpty() ? std::nullopt : std::optional<std::string>(r.toStdString());
                }
                if (input.contains("startWeek")) s.weekPattern.startWeek = std::max(1, intVal(input, "startWeek", s.weekPattern.startWeek));
                if (input.contains("endWeek")) s.weekPattern.endWeek = std::max(s.weekPattern.startWeek, intVal(input, "endWeek", s.weekPattern.endWeek));
                if (input.contains("weekType")) {
                    s.weekPattern.type = WeekPattern::typeFromString(strVal(input, "weekType", QStringLiteral("all")).toStdString());
                }
                if (input.contains("customWeeks")) {
                    auto cw = variantListToIntVector(input.value("customWeeks").toList());
                    s.weekPattern.customWeeks = cw.empty() ? std::nullopt : std::optional<std::vector<int>>(std::move(cw));
                }
                break;
            }
        }
        saveAndRefresh(true);
        setToast(QStringLiteral("已更新课程：%1").arg(QString::fromStdString(c.name)));
        return true;
    }
    return false;
}

bool AppState::deleteCourse(const QString& courseId) {
    const std::string cid = courseId.toStdString();
    auto it = std::find_if(payload_.courses.begin(), payload_.courses.end(),
                           [&](const Course& c) { return c.id == cid; });
    if (it == payload_.courses.end()) return false;
    std::set<std::string> schedIds;
    for (const auto& s : it->schedules) {
        schedIds.insert(s.id);
        payload_.tombstones.push_back(SyncTombstone{s.id, "schedule"});
    }
    payload_.tombstones.push_back(SyncTombstone{cid, "course"});
    payload_.courses.erase(it);
    for (auto exIt = payload_.exceptions.begin(); exIt != payload_.exceptions.end();) {
        if (schedIds.count(exIt->scheduleId) > 0) {
            payload_.tombstones.push_back(SyncTombstone{exIt->id, "exception"});
            exIt = payload_.exceptions.erase(exIt);
        } else {
            ++exIt;
        }
    }
    saveAndRefresh(true);
    setToast(QStringLiteral("已删除课程"));
    return true;
}

bool AppState::applyCourseMutation(const QString& courseId,
                                     const QString& scheduleId,
                                     const QString& scopeStr,
                                     const QString& occurrenceDate,
                                     int dayOfWeek,
                                     int startSection,
                                     int endSection,
                                     const QString& classroom) {
    if (!cachedSemester_) return false;
    const std::string cid = courseId.toStdString();
    auto it = std::find_if(payload_.courses.begin(), payload_.courses.end(),
                           [&](const Course& c) { return c.id == cid; });
    if (it == payload_.courses.end()) return false;

    EditingScope scope = EditingScope::ThisOnly;
    if (scopeStr == QStringLiteral("thisAndFuture") || scopeStr == QStringLiteral("this_and_future")) {
        scope = EditingScope::ThisAndFuture;
    } else if (scopeStr == QStringLiteral("all")) {
        scope = EditingScope::All;
    }

    ScheduleMutationCoordinator coord;
    std::optional<std::string> room = classroom.trimmed().isEmpty()
                                          ? std::nullopt
                                          : std::optional<std::string>(classroom.trimmed().toStdString());
    auto res = coord.applyScheduleMutation(
        *it, scheduleId.toStdString(), scope, selectedWeek_, cachedSemester_->totalWeeks,
        occurrenceDate.toStdString(), dayOfWeek, startSection, endSection, room);
    *it = res.updatedCourse;
    for (const auto& incoming : res.newExceptions) {
        for (auto exIt = payload_.exceptions.begin(); exIt != payload_.exceptions.end();) {
            if (equalsIgnoreCase(exIt->scheduleId, incoming.scheduleId) &&
                exIt->originalDate == incoming.originalDate) {
                payload_.tombstones.push_back(SyncTombstone{exIt->id, "exception"});
                exIt = payload_.exceptions.erase(exIt);
            } else {
                ++exIt;
            }
        }
        payload_.exceptions.push_back(incoming);
    }
    saveAndRefresh(true);
    setToast(QStringLiteral("已保存调课变更"));
    return true;
}

bool AppState::cancelCourseOccurrence(const QString& courseId,
                                      const QString& scheduleId,
                                      const QString& scopeStr,
                                      const QString& occurrenceDate) {
    if (!cachedSemester_) return false;
    const std::string cid = courseId.toStdString();
    auto it = std::find_if(payload_.courses.begin(), payload_.courses.end(),
                           [&](const Course& c) { return c.id == cid; });
    if (it == payload_.courses.end()) return false;

    EditingScope scope = (scopeStr == QStringLiteral("thisAndFuture") || scopeStr == QStringLiteral("this_and_future"))
                             ? EditingScope::ThisAndFuture
                             : (scopeStr == QStringLiteral("all") ? EditingScope::All : EditingScope::ThisOnly);
    ScheduleMutationCoordinator coord;
    std::set<std::string> beforeScheduleIds;
    for (const auto& s : it->schedules) beforeScheduleIds.insert(s.id);
    auto res = coord.cancelSchedule(
        *it, scheduleId.toStdString(), scope, selectedWeek_, cachedSemester_->totalWeeks,
        occurrenceDate.toStdString());
    *it = res.updatedCourse;
    std::set<std::string> afterScheduleIds;
    for (const auto& s : it->schedules) afterScheduleIds.insert(s.id);
    std::set<std::string> removedScheduleIds;
    for (const auto& sid : beforeScheduleIds) {
        if (afterScheduleIds.count(sid) == 0) {
            removedScheduleIds.insert(sid);
            payload_.tombstones.push_back(SyncTombstone{sid, "schedule"});
        }
    }
    for (auto exIt = payload_.exceptions.begin(); exIt != payload_.exceptions.end();) {
        if (removedScheduleIds.count(exIt->scheduleId) > 0) {
            payload_.tombstones.push_back(SyncTombstone{exIt->id, "exception"});
            exIt = payload_.exceptions.erase(exIt);
        } else {
            ++exIt;
        }
    }
    for (const auto& incoming : res.newExceptions) {
        for (auto exIt = payload_.exceptions.begin(); exIt != payload_.exceptions.end();) {
            if (equalsIgnoreCase(exIt->scheduleId, incoming.scheduleId) &&
                exIt->originalDate == incoming.originalDate) {
                payload_.tombstones.push_back(SyncTombstone{exIt->id, "exception"});
                exIt = payload_.exceptions.erase(exIt);
            } else {
                ++exIt;
            }
        }
        payload_.exceptions.push_back(incoming);
    }
    if (it->schedules.empty()) {
        payload_.tombstones.push_back(SyncTombstone{it->id, "course"});
        payload_.courses.erase(it);
    }
    saveAndRefresh(true);
    setToast(QStringLiteral("已处理停课"));
    return true;
}

bool AppState::restoreCancelledOccurrence(const QString& /*courseId*/,
                                          const QString& scheduleId,
                                          const QString& occurrenceDate) {
    const std::string sid = scheduleId.toStdString();
    const std::string date = occurrenceDate.toStdString();
    size_t before = payload_.exceptions.size();
    for (auto exIt = payload_.exceptions.begin(); exIt != payload_.exceptions.end();) {
        if (equalsIgnoreCase(exIt->scheduleId, sid) && exIt->originalDate == date) {
            payload_.tombstones.push_back(SyncTombstone{exIt->id, "exception"});
            exIt = payload_.exceptions.erase(exIt);
        } else {
            ++exIt;
        }
    }
    if (payload_.exceptions.size() == before) return false;
    saveAndRefresh(true);
    setToast(QStringLiteral("已恢复正常上课"));
    return true;
}

QString AppState::addCalendarEvent(const QVariantMap& input) {
    if (!cachedSemester_) return {};
    QString title = strVal(input, "title").trimmed();
    if (title.isEmpty()) {
        setToast(QStringLiteral("日程标题不能为空"), true);
        return {};
    }
    CalendarEvent ev;
    ev.id = generateUuid();
    ev.semesterId = cachedSemester_->id;
    ev.title = title.toStdString();
    if (QString l = strVal(input, "location").trimmed(); !l.isEmpty()) ev.location = l.toStdString();
    if (QString n = strVal(input, "notes").trimmed(); !n.isEmpty()) ev.description = n.toStdString();
    ev.color = strVal(input, "color", QStringLiteral("#0D9488")).toStdString();
    ev.startDate = strVal(input, "startDate", cachedTodayDate_).toStdString();
    QString endDate = strVal(input, "endDate", QString::fromStdString(*ev.startDate));
    if (!endDate.isEmpty()) ev.endDate = endDate.toStdString();
    ev.startTime = strVal(input, "startTime", QStringLiteral("09:00")).toStdString();
    ev.endTime = strVal(input, "endTime", QStringLiteral("10:00")).toStdString();
    ev.isAllDay = boolVal(input, "isAllDay", false);
    if (QString tm = strVal(input, "timeMode"); !tm.isEmpty()) ev.timeMode = tm.toStdString();
    if (int ss = intVal(input, "startSection", 0); ss > 0) ev.startSection = ss;
    if (int es = intVal(input, "endSection", 0); es > 0) ev.endSection = es;
    ev.frequency = strVal(input, "frequency", QStringLiteral("none")).toStdString();
    if (input.contains("customDaysOfWeek")) {
        auto s = variantListToIntSet(input.value("customDaysOfWeek").toList());
        if (!s.empty()) ev.customDaysOfWeek = s;
    }
    if (input.contains("customWeeks")) {
        auto s = variantListToIntSet(input.value("customWeeks").toList());
        if (!s.empty()) ev.customWeeks = s;
    }
    if (QString ert = strVal(input, "endRepeatType"); !ert.isEmpty()) ev.endRepeatType = ert.toStdString();
    if (QString eru = strVal(input, "endRepeatUntil"); !eru.isEmpty()) ev.endRepeatUntil = eru.toStdString();
    if (int erc = intVal(input, "endRepeatCount", 0); erc > 0) ev.endRepeatCount = erc;
    if (int alert = intVal(input, "alertMinutesBefore", -1); alert >= 0) {
        ev.setAlertMinutesBefore(alert);
    } else {
        ev.setAlertMinutesBefore(std::nullopt);
    }
    if (!ev.isAllDay) ev.endDate.reset();
    normalizeEventRecurrence(ev);

    QString newId = QString::fromStdString(ev.id);
    payload_.calendarEvents.push_back(std::move(ev));
    saveAndRefresh(true);
    setToast(QStringLiteral("已添加日程：%1").arg(title));
    return newId;
}

bool AppState::updateCalendarEvent(const QString& eventId, const QVariantMap& input) {
    const std::string eid = eventId.toStdString();
    for (auto& ev : payload_.calendarEvents) {
        if (ev.id != eid) continue;
        if (input.contains("title")) {
            QString t = strVal(input, "title").trimmed();
            if (!t.isEmpty()) ev.title = t.toStdString();
        }
        if (input.contains("location")) {
            QString l = strVal(input, "location").trimmed();
            ev.location = l.isEmpty() ? std::nullopt : std::optional<std::string>(l.toStdString());
        }
        if (input.contains("notes")) {
            QString n = strVal(input, "notes").trimmed();
            ev.description = n.isEmpty() ? std::nullopt : std::optional<std::string>(n.toStdString());
        }
        if (input.contains("color")) ev.color = strVal(input, "color", QStringLiteral("#0D9488")).toStdString();
        if (input.contains("startDate")) ev.startDate = strVal(input, "startDate").toStdString();
        if (input.contains("endDate")) {
            QString d = strVal(input, "endDate").trimmed();
            ev.endDate = d.isEmpty() ? std::nullopt : std::optional<std::string>(d.toStdString());
        }
        if (input.contains("startTime")) ev.startTime = strVal(input, "startTime").toStdString();
        if (input.contains("endTime")) ev.endTime = strVal(input, "endTime").toStdString();
        if (input.contains("isAllDay")) ev.isAllDay = boolVal(input, "isAllDay", false);
        if (input.contains("timeMode")) ev.timeMode = strVal(input, "timeMode", QStringLiteral("time")).toStdString();
        if (input.contains("startSection")) {
            int ss = intVal(input, "startSection", 0);
            ev.startSection = ss > 0 ? std::optional<int>(ss) : std::nullopt;
        }
        if (input.contains("endSection")) {
            int es = intVal(input, "endSection", 0);
            ev.endSection = es > 0 ? std::optional<int>(es) : std::nullopt;
        }
        if (input.contains("frequency")) ev.frequency = strVal(input, "frequency", QStringLiteral("none")).toStdString();
        if (input.contains("customDaysOfWeek")) {
            auto s = variantListToIntSet(input.value("customDaysOfWeek").toList());
            ev.customDaysOfWeek = s.empty() ? std::nullopt : std::optional<std::set<int>>(std::move(s));
        }
        if (input.contains("customWeeks")) {
            auto s = variantListToIntSet(input.value("customWeeks").toList());
            ev.customWeeks = s.empty() ? std::nullopt : std::optional<std::set<int>>(std::move(s));
        }
        if (input.contains("endRepeatType")) ev.endRepeatType = strVal(input, "endRepeatType", QStringLiteral("never")).toStdString();
        if (input.contains("endRepeatUntil")) {
            QString u = strVal(input, "endRepeatUntil").trimmed();
            ev.endRepeatUntil = u.isEmpty() ? std::nullopt : std::optional<std::string>(u.toStdString());
        }
        if (input.contains("endRepeatCount")) {
            int c = intVal(input, "endRepeatCount", 0);
            ev.endRepeatCount = c > 0 ? std::optional<int>(c) : std::nullopt;
        }
        if (input.contains("alertMinutesBefore")) {
            int a = intVal(input, "alertMinutesBefore", -1);
            ev.setAlertMinutesBefore(a >= 0 ? std::optional<int>(a) : std::nullopt);
        }
        if (ev.startSection.has_value() && ev.endSection.has_value() &&
            *ev.endSection < *ev.startSection) {
            ev.endSection = ev.startSection;
        }
        normalizeEventRecurrence(ev);
        saveAndRefresh(true);
        setToast(QStringLiteral("已更新日程：%1").arg(QString::fromStdString(ev.title)));
        return true;
    }
    return false;
}

QString AppState::restoreAllCalendarExclusions(const QString& eventId) {
    const std::string oldId = eventId.toStdString();
    for (auto& ev : payload_.calendarEvents) {
        if (ev.id != oldId) continue;
        // Rotate UUID & write calendarEvent tombstone so cloud sync never resurrects old excludedDates.
        ev.excludedDates.clear();
        ev.id = generateUuid();
        payload_.tombstones.push_back(SyncTombstone{oldId, "calendarEvent"});
        for (auto& ex : payload_.exceptions) {
            if (equalsIgnoreCase(ex.scheduleId, oldId)) ex.scheduleId = ev.id;
        }
        QString newId = QString::fromStdString(ev.id);
        saveAndRefresh(true);
        setToast(QStringLiteral("已恢复全部跳过日期（并更新同步标识防复活）"));
        return newId;
    }
    return {};
}

bool AppState::deleteCalendarEvent(const QString& eventId, const QString& scopeStr, const QString& occurrenceDate) {
    const std::string eid = eventId.toStdString();
    auto it = std::find_if(payload_.calendarEvents.begin(), payload_.calendarEvents.end(),
                           [&](const CalendarEvent& ev) { return ev.id == eid; });
    if (it == payload_.calendarEvents.end()) return false;

    const bool recurring = CalendarEventProjector::normalizedFrequency(it->frequency) != "none";
    if (scopeStr == QStringLiteral("thisOnly") && !occurrenceDate.isEmpty() && recurring) {
        const std::string d = occurrenceDate.toStdString();
        if (std::find(it->excludedDates.begin(), it->excludedDates.end(), d) == it->excludedDates.end()) {
            it->excludedDates.push_back(d);
            it->normalizeExcludedDates();
        }
        saveAndRefresh(true);
        setToast(QStringLiteral("已跳过本次日程 (%1)").arg(occurrenceDate));
        return true;
    }

    if (scopeStr == QStringLiteral("thisAndFuture") && !occurrenceDate.isEmpty() && recurring) {
        auto occSd = parseIsoDate(occurrenceDate.toStdString());
        if (occSd && occurrenceDate.toStdString() > eventEffectiveStartDate(*it)) {
            it->endRepeatType = "untilDate";
            it->endRepeatUntil = formatIsoDate(addDays(*occSd, -1));
            saveAndRefresh(true);
            setToast(QStringLiteral("已终止 %1 及之后的重复日程").arg(occurrenceDate));
            return true;
        }
    }

    payload_.tombstones.push_back(SyncTombstone{eid, "calendarEvent"});
    payload_.calendarEvents.erase(it);
    payload_.exceptions.erase(
        std::remove_if(payload_.exceptions.begin(), payload_.exceptions.end(),
                       [&](const ScheduleException& ex) {
                           if (equalsIgnoreCase(ex.scheduleId, eid)) {
                               payload_.tombstones.push_back(SyncTombstone{ex.id, "exception"});
                               return true;
                           }
                           return false;
                       }),
        payload_.exceptions.end());
    saveAndRefresh(true);
    setToast(QStringLiteral("已删除日程"));
    return true;
}

QString AppState::addTask(const QVariantMap& input) {
    QString title = strVal(input, "title").trimmed();
    if (title.isEmpty()) {
        setToast(QStringLiteral("任务标题不能为空"), true);
        return {};
    }
    PomodoroTask t;
    t.id = generateUuid();
    if (cachedSemester_) t.semesterId = cachedSemester_->id;
    t.title = title.toStdString();
    if (QString cid = strVal(input, "courseId"); !cid.isEmpty()) t.courseId = cid.toStdString();
    if (QString cn = strVal(input, "courseName"); !cn.isEmpty()) t.courseName = cn.toStdString();
    t.estimatedPomodoros = std::max(1, intVal(input, "estimatedPomodoros", 2));
    if (int tm = intVal(input, "targetMinutes", 0); tm > 0) t.targetMinutes = tm;
    t.priority = taskPriorityFromString(strVal(input, "priority", QStringLiteral("日常重要")).toStdString());
    if (QString sd = strVal(input, "startDate"); !sd.isEmpty()) t.startDate = sd.toStdString();
    if (QString dd = strVal(input, "dueDate"); !dd.isEmpty()) t.dueDate = dd.toStdString();
    if (QString freq = strVal(input, "frequency"); !freq.isEmpty()) t.frequency = freq.toStdString();
    if (input.contains("customDaysOfWeek")) {
        auto days = variantListToIntSet(input.value("customDaysOfWeek").toList());
        if (!days.empty()) t.customDaysOfWeek = days;
    }
    if (input.contains("customWeeks")) {
        auto weeks = variantListToIntSet(input.value("customWeeks").toList());
        if (!weeks.empty()) t.customWeeks = weeks;
    }
    if (QString ert = strVal(input, "endRepeatType"); !ert.isEmpty()) t.endRepeatType = ert.toStdString();
    if (QString eru = strVal(input, "endRepeatUntil").trimmed(); !eru.isEmpty()) t.endRepeatUntil = eru.toStdString();
    if (int erc = intVal(input, "endRepeatCount", 0); erc > 0) t.endRepeatCount = erc;
    if (QString notes = strVal(input, "notes"); !notes.isEmpty()) t.notes = notes.toStdString();
    t.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());

    QString newId = QString::fromStdString(t.id);
    payload_.pomodoroTasks.push_back(std::move(t));
    saveTasksOnly();
    setToast(QStringLiteral("已添加待办：%1").arg(title));
    return newId;
}

bool AppState::updateTask(const QString& taskId, const QVariantMap& input) {
    const std::string tid = taskId.toStdString();
    for (auto& t : payload_.pomodoroTasks) {
        if (t.id != tid) continue;
        if (input.contains("title")) {
            QString title = strVal(input, "title").trimmed();
            if (!title.isEmpty()) t.title = title.toStdString();
        }
        if (input.contains("estimatedPomodoros")) {
            t.estimatedPomodoros = std::max(1, intVal(input, "estimatedPomodoros", t.estimatedPomodoros));
        }
        if (input.contains("targetMinutes")) {
            const int tm = intVal(input, "targetMinutes", 0);
            t.targetMinutes = tm > 0 ? std::optional<int>(tm) : std::nullopt;
        }
        if (input.contains("priority")) {
            t.priority = taskPriorityFromString(strVal(input, "priority").toStdString());
        }
        if (input.contains("startDate")) {
            QString d = strVal(input, "startDate").trimmed();
            t.startDate = d.isEmpty() ? std::nullopt : std::optional<std::string>(d.toStdString());
        }
        if (input.contains("dueDate")) {
            QString d = strVal(input, "dueDate").trimmed();
            t.dueDate = d.isEmpty() ? std::nullopt : std::optional<std::string>(d.toStdString());
        }
        if (input.contains("frequency")) {
            t.frequency = strVal(input, "frequency", QStringLiteral("none")).toStdString();
        }
        if (input.contains("customDaysOfWeek")) {
            auto days = variantListToIntSet(input.value("customDaysOfWeek").toList());
            t.customDaysOfWeek = days.empty() ? std::nullopt
                                              : std::optional<std::set<int>>(std::move(days));
        }
        if (input.contains("customWeeks")) {
            auto weeks = variantListToIntSet(input.value("customWeeks").toList());
            t.customWeeks = weeks.empty() ? std::nullopt
                                          : std::optional<std::set<int>>(std::move(weeks));
        }
        if (input.contains("endRepeatType")) {
            t.endRepeatType = strVal(input, "endRepeatType", QStringLiteral("never")).toStdString();
        }
        if (input.contains("endRepeatUntil")) {
            QString until = strVal(input, "endRepeatUntil").trimmed();
            t.endRepeatUntil = until.isEmpty() ? std::nullopt
                                               : std::optional<std::string>(until.toStdString());
        }
        if (input.contains("endRepeatCount")) {
            int count = intVal(input, "endRepeatCount", 0);
            t.endRepeatCount = count > 0 ? std::optional<int>(count) : std::nullopt;
        }
        if (input.contains("courseId")) {
            QString cid = strVal(input, "courseId").trimmed();
            t.courseId = cid.isEmpty() ? std::nullopt : std::optional<std::string>(cid.toStdString());
        }
        if (input.contains("courseName")) {
            QString cn = strVal(input, "courseName").trimmed();
            t.courseName = cn.isEmpty() ? std::nullopt : std::optional<std::string>(cn.toStdString());
        }
        if (input.contains("notes")) {
            QString n = strVal(input, "notes").trimmed();
            t.notes = n.isEmpty() ? std::nullopt : std::optional<std::string>(n.toStdString());
        }
        t.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
        saveTasksOnly();
        return true;
    }
    return false;
}

bool AppState::toggleTaskCompleted(const QString& taskId) {
    const std::string tid = taskId.toStdString();
    for (size_t i = 0; i < payload_.pomodoroTasks.size(); ++i) {
        if (payload_.pomodoroTasks[i].id != tid) continue;
        auto& t = payload_.pomodoroTasks[i];
        const auto now = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
        t.isCompleted = !t.isCompleted;
        t.updatedAt = now;
        if (t.isCompleted) {
            t.completedAt = now;
            if (cachedSemester_ && t.frequency.value_or("none") != "none") {
                if (auto nextTask = TaskRecurrence::next(t, *cachedSemester_, cachedSemester_->timeZone)) {
                    const bool exists = std::any_of(
                        payload_.pomodoroTasks.begin(), payload_.pomodoroTasks.end(),
                        [&](const PomodoroTask& existing) { return existing.id == nextTask->id; });
                    if (!exists) payload_.pomodoroTasks.push_back(*nextTask);
                }
            }
        } else {
            t.completedAt = std::nullopt;
        }
        saveTasksOnly();
        return true;
    }
    return false;
}

bool AppState::deleteTask(const QString& taskId) {
    const std::string tid = taskId.toStdString();
    auto it = std::find_if(payload_.pomodoroTasks.begin(), payload_.pomodoroTasks.end(),
                           [&](const PomodoroTask& t) { return t.id == tid; });
    if (it == payload_.pomodoroTasks.end()) return false;
    payload_.tombstones.push_back(SyncTombstone{tid, "pomodoroTask"});
    payload_.pomodoroTasks.erase(it);
    if (activeTaskId_ == taskId) activeTaskId_.clear();
    saveTasksOnly();
    return true;
}

void AppState::setActiveTask(const QString& taskId) {
    activeTaskId_ = taskId;
    emit focusTick();
}

QString AppState::focusMode() const {
    if (!payload_.focusSession) return QStringLiteral("pomodoro");
    return QString::fromStdString(focusModeToSlug(payload_.focusSession->mode));
}

int AppState::focusTargetMinutes() const {
    return payload_.focusSession ? payload_.focusSession->durationMinutes : 25;
}

int AppState::focusElapsedSeconds() const {
    if (!payload_.focusSession) return 0;
    return payload_.focusSession->elapsedSeconds(std::chrono::system_clock::now());
}

int AppState::focusSecondsRemaining() const {
    if (!payload_.focusSession) return 25 * 60;
    if (payload_.focusSession->mode == FocusMode::CountUp) {
        return focusElapsedSeconds();
    }
    int target = payload_.focusSession->durationMinutes * 60;
    return std::max(0, target - focusElapsedSeconds());
}

QString AppState::focusDisplayTime() const {
    if (!payload_.focusSession) return QStringLiteral("25:00");
    if (payload_.focusSession->mode == FocusMode::CountUp) {
        return formatMMSS(focusElapsedSeconds());
    }
    return formatMMSS(focusSecondsRemaining());
}

double AppState::focusProgress() const {
    if (!payload_.focusSession) return 0.0;
    if (payload_.focusSession->mode == FocusMode::CountUp) return 1.0;
    double total = static_cast<double>(std::max(1, payload_.focusSession->durationMinutes * 60));
    return std::clamp(static_cast<double>(focusElapsedSeconds()) / total, 0.0, 1.0);
}

QString AppState::focusPhaseText() const {
    if (!payload_.focusSession) return QStringLiteral("准备就绪");
    return payload_.focusSession->pausedAt.has_value()
               ? QStringLiteral("已暂停")
               : QString::fromStdString(focusModeToString(payload_.focusSession->mode) + " · 专注中");
}

namespace {
QString compactFocusDuration(int totalSeconds) {
    const int clamped = std::max(0, totalSeconds);
    const int hours = clamped / 3600;
    const int mins = (clamped % 3600) / 60;
    const int secs = clamped % 60;
    if (hours > 0) {
        return mins > 0 ? QStringLiteral("%1小时%2分").arg(hours).arg(mins)
                        : QStringLiteral("%1小时").arg(hours);
    }
    if (mins > 0) {
        return (secs > 0 && mins < 10)
                   ? QStringLiteral("%1分%2秒").arg(mins).arg(secs)
                   : QStringLiteral("%1分钟").arg(mins);
    }
    return QStringLiteral("%1秒").arg(secs);
}
} // namespace

QString AppState::focusDetailText() const {
    if (!payload_.focusSession) return {};
    const int elapsed = focusElapsedSeconds();
    const QString elapsedText = compactFocusDuration(elapsed);
    if (payload_.focusSession->mode == FocusMode::CountUp) {
        const int target = focusTargetMinutes();
        if (target > 0) {
            const int targetSecs = target * 60;
            if (elapsed < targetSecs) {
                return QStringLiteral("已专注 %1 · 距目标还差 %2")
                    .arg(elapsedText, compactFocusDuration(targetSecs - elapsed));
            }
            return QStringLiteral("已专注 %1 · 已达成 %2 分钟目标").arg(elapsedText).arg(target);
        }
        return QStringLiteral("已专注 %1").arg(elapsedText);
    }
    const int remaining = focusSecondsRemaining();
    return QStringLiteral("已专注 %1 · 还剩 %2")
        .arg(elapsedText, compactFocusDuration(remaining));
}

QString AppState::activeTaskTitle() const {
    if (payload_.focusSession) {
        return QString::fromStdString(payload_.focusSession->title);
    }
    if (!activeTaskId_.isEmpty()) {
        const std::string tid = activeTaskId_.toStdString();
        for (const auto& t : payload_.pomodoroTasks) {
            if (t.id == tid) return QString::fromStdString(t.title);
        }
    }
    return QStringLiteral("自由专注");
}

void AppState::startFocus(const QString& mode, int targetMinutes, const QString& title, const QString& taskId) {
    FocusSession s;
    s.id = generateUuid();
    s.mode = focusModeFromString(mode.toStdString());
    s.durationMinutes = std::clamp(targetMinutes, 1, 360);
    focusPillHiddenForSession_ = false;
    payload_.settings.preferredFocusMode = focusModeToSlug(s.mode);
    payload_.settings.preferredFocusMinutes = s.durationMinutes;
    s.startedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    if (!taskId.isEmpty()) {
        s.taskId = taskId.toStdString();
        activeTaskId_ = taskId;
        for (const auto& t : payload_.pomodoroTasks) {
            if (t.id == *s.taskId) {
                s.title = title.isEmpty() ? t.title : title.toStdString();
                s.courseId = t.courseId;
                s.courseName = t.courseName;
                break;
            }
        }
    }
    if (s.title.empty()) {
        s.title = title.trimmed().isEmpty() ? "自由专注" : title.trimmed().toStdString();
    }
    payload_.focusSession = std::move(s);
    saveFocusStateOnly(false);
}

void AppState::startFocusForItem(const QString& title, const QString& taskId) {
    const QString mode = QString::fromStdString(payload_.settings.preferredFocusMode);
    const int minutes = std::clamp(payload_.settings.preferredFocusMinutes, 1, 360);
    startFocus(mode.isEmpty() ? QStringLiteral("pomodoro") : mode, minutes, title, taskId);
    updateSettings({{"selectedTab", QStringLiteral("study")}});
    emit showMainWindowRequested(QStringLiteral("study"));
}

void AppState::startFocusForCourse(const QString& courseId, const QString& courseTitle) {
    const QString title = courseTitle.trimmed();
    if (title.isEmpty() || !cachedSemester_) return;
    const QString normalizedCourseId = courseId.trimmed();
    const bool isFirstSemester =
        !payload_.semesters.empty() &&
        equalsIgnoreCase(cachedSemester_->id, payload_.semesters.front().id);

    for (const auto& task : payload_.pomodoroTasks) {
        if (task.isCompleted) continue;
        const bool inCurrentSemester =
            task.semesterId.has_value()
                ? equalsIgnoreCase(*task.semesterId, cachedSemester_->id)
                : isFirstSemester;
        if (!inCurrentSemester) continue;
        const bool sameCourseId =
            !normalizedCourseId.isEmpty() && task.courseId.has_value() &&
            equalsIgnoreCase(*task.courseId, normalizedCourseId.toStdString());
        const bool sameCourseName =
            task.courseName.has_value() &&
            QString::fromStdString(*task.courseName).trimmed() == title;
        if (!sameCourseId && !sameCourseName) continue;
        setActiveTask(QString::fromStdString(task.id));
        updateSettings({{"selectedTab", QStringLiteral("study")}});
        emit showMainWindowRequested(QStringLiteral("study"));
        return;
    }

    PomodoroTask task;
    task.id = generateUuid();
    task.semesterId = cachedSemester_->id;
    task.title = (title + QStringLiteral(" 课前预习与复习")).toStdString();
    if (!normalizedCourseId.isEmpty()) task.courseId = normalizedCourseId.toStdString();
    task.courseName = title.toStdString();
    task.estimatedPomodoros = 2;
    task.priority = TaskPriority::Medium;
    task.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    activeTaskId_ = QString::fromStdString(task.id);
    payload_.pomodoroTasks.insert(payload_.pomodoroTasks.begin(), std::move(task));
    saveTasksOnly();
    updateSettings({{"selectedTab", QStringLiteral("study")}});
    emit showMainWindowRequested(QStringLiteral("study"));
}

QString AppState::setFocusTargetTitle(const QString& title) {
    const QString trimmed = title.trimmed();
    if (trimmed.isEmpty() || !cachedSemester_) return {};
    const bool isFirstSemester =
        !payload_.semesters.empty() &&
        equalsIgnoreCase(cachedSemester_->id, payload_.semesters.front().id);
    for (const auto& task : payload_.pomodoroTasks) {
        if (task.isCompleted) continue;
        const bool inCurrentSemester =
            task.semesterId.has_value()
                ? equalsIgnoreCase(*task.semesterId, cachedSemester_->id)
                : isFirstSemester;
        if (!inCurrentSemester) continue;
        if (QString::fromStdString(task.title).trimmed() != trimmed) continue;
        const QString existingId = QString::fromStdString(task.id);
        setActiveTask(existingId);
        return existingId;
    }

    PomodoroTask task;
    task.id = generateUuid();
    task.semesterId = cachedSemester_->id;
    task.title = trimmed.toStdString();
    task.estimatedPomodoros = 2;
    task.priority = TaskPriority::Medium;
    task.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    const QString newId = QString::fromStdString(task.id);
    payload_.pomodoroTasks.insert(payload_.pomodoroTasks.begin(), std::move(task));
    activeTaskId_ = newId;
    saveTasksOnly();
    return newId;
}

void AppState::hideFocusPillForSession() {
    if (focusPillHiddenForSession_) return;
    focusPillHiddenForSession_ = true;
    emit focusTick();
}

void AppState::requestOpenTab(const QString& tab) {
    QString target = tab;
    if (target != QStringLiteral("timetable") && target != QStringLiteral("schedule") && target != QStringLiteral("study")) {
        target = QStringLiteral("timetable");
    }
    if (target == QStringLiteral("study") && !payload_.settings.enableStudyModule) target = QStringLiteral("timetable");
    updateSettings({{"selectedTab", target}});
    emit showMainWindowRequested(target);
}

void AppState::pauseFocus() {
    if (!payload_.focusSession || payload_.focusSession->pausedAt.has_value()) return;
    payload_.focusSession->pausedAt =
        std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    saveFocusStateOnly(false);
}

void AppState::resumeFocus() {
    if (!payload_.focusSession || !payload_.focusSession->pausedAt.has_value()) return;
    auto now = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    payload_.focusSession->accumulatedSeconds = payload_.focusSession->elapsedSeconds(now);
    payload_.focusSession->startedAt = now;
    payload_.focusSession->pausedAt.reset();
    saveFocusStateOnly(false);
}

void AppState::stopFocus(bool recordIfCompleted) {
    if (!payload_.focusSession) return;
    const auto s = *payload_.focusSession;
    int elapsedSecs = s.elapsedSeconds(std::chrono::system_clock::now());
    payload_.focusSession.reset();

    bool recorded = false;
    if (recordIfCompleted) {
        int mins = std::max(1, elapsedSecs / 60);
        if (s.mode != FocusMode::CountUp && s.durationMinutes > 0 && elapsedSecs >= s.durationMinutes * 60 - 2) {
            mins = s.durationMinutes;
        }
        if (elapsedSecs >= 60) {
            recorded = true;
            PomodoroRecord rec;
            rec.id = generateUuid();
            rec.taskId = s.taskId;
            rec.taskTitle = s.title;
            rec.courseName = s.courseName;
            rec.focusMode = s.mode;
            rec.durationMinutes = mins;
            rec.completedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
            rec.tag = (s.courseName && !s.courseName->empty()) ? *s.courseName : "日常自习";
            payload_.pomodoroRecords.push_back(rec);
            if (s.mode == FocusMode::Pomodoro) ++focusCompletedPomodoros_;

            if (s.taskId) {
                for (auto& t : payload_.pomodoroTasks) {
                    if (t.id != *s.taskId) continue;
                    if (s.mode == FocusMode::Pomodoro) ++t.completedPomodoros;
                    t.totalFocusMinutes += mins;
                    t.updatedAt = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
                    break;
                }
            }
        }
        const std::string body = elapsedSecs >= 60
                                     ? "已完成《" + s.title + "》（" + std::to_string(mins) + " 分钟）"
                                     : "本次专注已结束（不足 1 分钟，未计入统计）";
        if (notifications_ && !payload_.settings.enableFloatingReminderHUD) {
            notifications_->sendImmediateNotification("专注完成", body, 1);
        }
        if (payload_.settings.enableFloatingReminderHUD) {
            const qint64 now = QDateTime::currentSecsSinceEpoch();
            QVariantMap plan{
                {"id", QStringLiteral("classflow_focus_complete_%1").arg(QString::fromStdString(s.id))},
                {"category", QStringLiteral("focus_complete")},
                {"title", QStringLiteral("专注完成")},
                {"subtitle", QString::fromStdString(s.title)},
                {"body", QString::fromStdString(body)},
                {"fireTime", now},
                {"eventStartTime", now},
                {"color", QStringLiteral("#10B981")},
                {"targetTab", QStringLiteral("study")},
                {"sourceId", QString()},
                {"eventDate", cachedTodayDate_},
                {"isStartAlert", false},
                {"allowsSnooze", false},
                {"isAllDay", false},
            };
            handleNotificationTriggered(plan);
        }
    }
    saveFocusStateOnly(recorded);
}

void AppState::resetFocus() {
    payload_.focusSession.reset();
    focusPillHiddenForSession_ = false;
    saveFocusStateOnly(false);
}

void AppState::startOrStopFocusTimer() {
    if (focusIsRunning()) {
        if (!focusTimer_.isActive()) focusTimer_.start();
    } else {
        if (focusTimer_.isActive()) focusTimer_.stop();
    }
}

void AppState::handleFocusTimerTick() {
    if (!focusIsRunning()) {
        focusTimer_.stop();
        return;
    }
    if (payload_.focusSession->mode != FocusMode::CountUp && focusSecondsRemaining() <= 0) {
        stopFocus(true);
        return;
    }
    emit focusTick();
}

void AppState::clearPomodoroRecords() {
    for (const auto& record : payload_.pomodoroRecords) {
        payload_.tombstones.push_back(SyncTombstone{record.id, "pomodoroRecord"});
    }
    payload_.pomodoroRecords.clear();
    saveTasksOnly();
    setToast(QStringLiteral("已清空专注历史记录"));
}

} // namespace classflow
