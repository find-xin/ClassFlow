#include "app/state/AppState.h"
#include "app/state/VariantHelpers.h"

#include "core/engine/CalendarEventProjector.h"
#include "core/engine/TimetableLayout.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include "platform/notifications/NotificationService.h"
#include "platform/tray/TrayCompanionController.h"

#include <algorithm>
#include <array>
#include <chrono>
#include <map>

namespace classflow {

namespace {

using detail::intSetToVariantList;
using detail::intVectorToVariantList;

constexpr std::array<const char*, 12> kPaletteHexes = {
    "#4F46E5", "#0D9488", "#0284C7", "#E11D48", "#D97706", "#059669",
    "#7C3AED", "#C026D3", "#0891B2", "#EA580C", "#57534E", "#94A3B8"
};

QColor parseHexColor(const QString& hex, const QColor& fallback = QColor("#4F46E5")) {
    QColor c(hex);
    return c.isValid() ? c : fallback;
}

double relativeLuminance(const QColor& c) {
    return 0.299 * c.redF() + 0.587 * c.greenF() + 0.114 * c.blueF();
}

std::string weekdayNameZh(int weekday) {
    static constexpr const char* kNames[] = {"", "周一", "周二", "周三", "周四", "周五", "周六", "周日"};
    if (weekday >= 1 && weekday <= 7) return kNames[weekday];
    return "周一";
}

std::string eventEffectiveStartDate(const CalendarEvent& ev) {
    if (ev.startDate && !ev.startDate->empty()) return *ev.startDate;
    return ev.startTime.substr(0, std::min<size_t>(10, ev.startTime.size()));
}

std::string eventEffectiveEndDate(const CalendarEvent& ev) {
    if (ev.endDate && !ev.endDate->empty()) return *ev.endDate;
    return eventEffectiveStartDate(ev);
}

QVariantMap sectionToVariant(const SectionTime& sec) {
    return {
        {"number", sec.section},
        {"section", sec.section},
        {"startTime", QString::fromStdString(sec.startTime)},
        {"endTime", QString::fromStdString(sec.endTime)},
    };
}

} // namespace

void AppState::recomputeAllCaches() {
    recomputeWeekCaches();
    recomputeEntityCaches();
    rebuildSettingsCache();
}

void AppState::recomputeWeekCaches() {
    cachedSemester_.reset();
    for (const auto& s : payload_.semesters) {
        if (s.isCurrent) { cachedSemester_ = s; break; }
    }
    if (!cachedSemester_ && !payload_.semesters.empty()) {
        cachedSemester_ = payload_.semesters.front();
    }

    const std::string tz = cachedSemester_ ? cachedSemester_->timeZone : "Asia/Shanghai";
    WeekCalculator calc(tz);
    auto [todayStr, _] = localDateAndMinutes(std::chrono::system_clock::now(), tz);
    cachedTodayDate_ = QString::fromStdString(todayStr);
    if (auto sd = parseIsoDate(todayStr)) {
        cachedTodayWeekday_ = isoDayOfWeek(*sd);
        std::chrono::year_month_day ymd{*sd};
        int y = static_cast<int>(ymd.year());
        unsigned m = static_cast<unsigned>(ymd.month());
        unsigned d = static_cast<unsigned>(ymd.day());
        cachedFormattedDateTitle_ = QString::asprintf("%d年%u月%u日 ", y, m, d) +
                                    QStringLiteral("星期") +
                                    QString::fromStdString(weekdayNameZh(cachedTodayWeekday_)).mid(1);
    }

    if (cachedSemester_) {
        cachedCurrentWeekOfSemester_ = std::clamp(
            calc.weekIndex(todayStr, cachedSemester_->startDate).value_or(1),
            1,
            std::max(1, cachedSemester_->totalWeeks));
        selectedWeek_ = std::clamp(selectedWeek_, 1, std::max(1, cachedSemester_->totalWeeks));

        std::vector<Course> semCourses;
        for (const auto& c : payload_.courses) {
            if (equalsIgnoreCase(c.semesterId, cachedSemester_->id)) semCourses.push_back(c);
        }
        std::string firstSemId = payload_.semesters.empty() ? "" : payload_.semesters.front().id;
        std::vector<CalendarEvent> semEvents;
        for (const auto& ev : payload_.calendarEvents) {
            if ((ev.semesterId && equalsIgnoreCase(*ev.semesterId, cachedSemester_->id)) ||
                (!ev.semesterId && equalsIgnoreCase(cachedSemester_->id, firstSemId))) {
                semEvents.push_back(ev);
            }
        }

        TimelineEngine engine(tz);
        cachedWeekOccurrences_ = engine.generateOccurrences(
            *cachedSemester_, semCourses, payload_.exceptions, selectedWeek_, cachedCurrentWeekOfSemester_, true);
        CalendarEventProjector projector(tz);
        auto evItems = projector.project(semEvents, *cachedSemester_, selectedWeek_, payload_.exceptions);
        cachedWeekOccurrences_.insert(cachedWeekOccurrences_.end(),
                                      std::make_move_iterator(evItems.begin()),
                                      std::make_move_iterator(evItems.end()));
    } else {
        cachedWeekOccurrences_.clear();
        cachedCurrentWeekOfSemester_ = 1;
    }

    cachedWeekDaysModel_.clear();
    std::vector<std::string> dates;
    if (cachedSemester_) {
        dates = calc.dateStringsInWeek(selectedWeek_, cachedSemester_->startDate);
    }
    for (int d = 1; d <= 7; ++d) {
        QVariantMap dm;
        dm["dayOfWeek"] = d;
        dm["label"] = QString::fromStdString(weekdayNameZh(d));
        QString fullDate;
        QString shortDate;
        if (static_cast<size_t>(d - 1) < dates.size()) {
            fullDate = QString::fromStdString(dates[static_cast<size_t>(d - 1)]);
            if (fullDate.size() == 10) {
                shortDate = fullDate.mid(5, 2) + "/" + fullDate.mid(8, 2);
            }
        }
        dm["date"] = fullDate;
        dm["shortDate"] = shortDate;
        dm["isToday"] = (fullDate == cachedTodayDate_);
        cachedWeekDaysModel_.push_back(dm);
    }

    cachedSectionsModel_.clear();
    cachedEffectiveSections_.clear();
    cachedEffectiveSectionsModel_.clear();
    if (cachedSemester_) {
        cachedSectionsModel_.reserve(static_cast<qsizetype>(cachedSemester_->sections.size()));
        for (const auto& sec : cachedSemester_->sections) {
            cachedSectionsModel_.push_back(sectionToVariant(sec));
        }

        cachedEffectiveSections_ = TimetableLayout::expandSections(cachedSemester_->sections, cachedWeekOccurrences_);
        cachedEffectiveSectionsModel_.reserve(static_cast<qsizetype>(cachedEffectiveSections_.size()));
        for (const auto& sec : cachedEffectiveSections_) {
            cachedEffectiveSectionsModel_.push_back(sectionToVariant(sec));
        }
    }

    cachedAllDayItemsModel_.clear();
    for (const auto& item : cachedWeekOccurrences_) {
        if (item.isAllDay) cachedAllDayItemsModel_.push_back(timelineItemToVariant(item));
    }
}

void AppState::recomputeEntityCaches() {
    cachedSemestersList_.clear();
    cachedSemestersList_.reserve(static_cast<qsizetype>(payload_.semesters.size()));
    for (const auto& s : payload_.semesters) {
        QVariantMap m;
        m["id"] = QString::fromStdString(s.id);
        m["name"] = QString::fromStdString(s.name);
        m["startDate"] = QString::fromStdString(s.startDate);
        m["endDate"] = QString::fromStdString(s.endDate);
        m["totalWeeks"] = s.totalWeeks;
        m["isCurrent"] = s.isCurrent;
        m["timeZone"] = QString::fromStdString(s.timeZone);
        cachedSemestersList_.push_back(m);
    }

    cachedCurrentSemesterMap_.clear();
    if (cachedSemester_) {
        cachedCurrentSemesterMap_["id"] = QString::fromStdString(cachedSemester_->id);
        cachedCurrentSemesterMap_["name"] = QString::fromStdString(cachedSemester_->name);
        cachedCurrentSemesterMap_["startDate"] = QString::fromStdString(cachedSemester_->startDate);
        cachedCurrentSemesterMap_["endDate"] = QString::fromStdString(cachedSemester_->endDate);
        cachedCurrentSemesterMap_["totalWeeks"] = cachedSemester_->totalWeeks;
        cachedCurrentSemesterMap_["timeZone"] = QString::fromStdString(cachedSemester_->timeZone);
    }

    cachedProfilesModel_.clear();
    cachedProfilesModel_.reserve(static_cast<qsizetype>(payload_.timetableProfiles.size()));
    for (const auto& prof : payload_.timetableProfiles) {
        QVariantMap pm;
        pm["id"] = QString::fromStdString(prof.id);
        pm["name"] = QString::fromStdString(prof.name);
        pm["sectionDurationMinutes"] = prof.sectionDurationMinutes;
        pm["sectionCount"] = static_cast<int>(prof.sections.size());
        QVariantList sectionList;
        for (const auto& sec : prof.sections) {
            sectionList.push_back(QVariantMap{
                {"section", sec.section},
                {"startTime", QString::fromStdString(sec.startTime)},
                {"endTime", QString::fromStdString(sec.endTime)},
            });
        }
        pm["sections"] = sectionList;
        cachedProfilesModel_.push_back(pm);
    }

    cachedCoursesModel_.clear();
    cachedCoursesModel_.reserve(static_cast<qsizetype>(payload_.courses.size()));
    for (const auto& c : payload_.courses) {
        if (cachedSemester_ && c.semesterId != cachedSemester_->id) continue;
        QVariantMap cm;
        cm["id"] = QString::fromStdString(c.id);
        cm["name"] = QString::fromStdString(c.name);
        cm["teacher"] = QString::fromStdString(c.teacher.value_or(""));
        cm["credit"] = c.credit.value_or(0.0);
        cm["color"] = QString::fromStdString(c.color);
        cm["notes"] = QString::fromStdString(c.notes.value_or(""));
        cm["scheduleCount"] = static_cast<int>(c.schedules.size());
        QVariantList schedList;
        for (const auto& s : c.schedules) {
            QVariantMap sm;
            sm["id"] = QString::fromStdString(s.id);
            sm["dayOfWeek"] = s.dayOfWeek;
            sm["startSection"] = s.startSection;
            sm["endSection"] = s.endSection;
            sm["classroom"] = QString::fromStdString(s.classroom.value_or(""));
            sm["teacher"] = QString::fromStdString(s.teacher.value_or(""));
            sm["customStartTime"] = QString::fromStdString(s.customStartTime.value_or(""));
            sm["customEndTime"] = QString::fromStdString(s.customEndTime.value_or(""));
            sm["timeMode"] = s.customStartTime.has_value() ? QStringLiteral("custom") : QStringLiteral("section");
            sm["startWeek"] = s.weekPattern.startWeek;
            sm["endWeek"] = s.weekPattern.endWeek;
            sm["weekType"] = QString::fromStdString(WeekPattern::typeToString(s.weekPattern.type));
            sm["customWeeks"] = s.weekPattern.customWeeks
                                    ? intVectorToVariantList(*s.weekPattern.customWeeks)
                                    : QVariantList{};
            schedList.push_back(sm);
        }
        cm["schedules"] = schedList;
        cachedCoursesModel_.push_back(cm);
    }

    cachedCalendarEventsModel_.clear();
    cachedCalendarEventsModel_.reserve(static_cast<qsizetype>(payload_.calendarEvents.size()));
    for (const auto& ev : payload_.calendarEvents) {
        if (cachedSemester_ && ev.semesterId && !ev.semesterId->empty() &&
            !equalsIgnoreCase(*ev.semesterId, cachedSemester_->id)) {
            continue;
        }
        QVariantMap em;
        em["id"] = QString::fromStdString(ev.id);
        em["title"] = QString::fromStdString(ev.title);
        em["location"] = QString::fromStdString(ev.location.value_or(""));
        em["notes"] = QString::fromStdString(ev.description.value_or(""));
        em["color"] = QString::fromStdString(ev.color);
        em["startDate"] = QString::fromStdString(eventEffectiveStartDate(ev));
        em["endDate"] = QString::fromStdString(eventEffectiveEndDate(ev));
        em["startTime"] = QString::fromStdString(ev.startTime);
        em["endTime"] = QString::fromStdString(ev.endTime);
        em["isAllDay"] = ev.isAllDay;
        em["timeMode"] = QString::fromStdString(ev.timeMode.value_or("time"));
        em["startSection"] = ev.startSection.value_or(0);
        em["endSection"] = ev.endSection.value_or(0);
        em["frequency"] = QString::fromStdString(ev.frequency.value_or("none"));
        em["customDaysOfWeek"] = ev.customDaysOfWeek ? intSetToVariantList(*ev.customDaysOfWeek) : QVariantList{};
        em["customWeeks"] = ev.customWeeks ? intSetToVariantList(*ev.customWeeks) : QVariantList{};
        em["endRepeatType"] = QString::fromStdString(ev.endRepeatType.value_or("never"));
        em["endRepeatUntil"] = QString::fromStdString(ev.endRepeatUntil.value_or(""));
        em["endRepeatCount"] = ev.endRepeatCount.value_or(0);
        em["alertMinutesBefore"] = ev.alertMinutesBefore.value_or(-1);
        QVariantList excluded;
        for (const auto& d : ev.excludedDates) excluded.push_back(QString::fromStdString(d));
        em["excludedDates"] = excluded;
        em["excludedCount"] = static_cast<int>(ev.excludedDates.size());
        cachedCalendarEventsModel_.push_back(em);
    }

    cachedTasksModel_.clear();
    recomputeTasksAndRecordsCaches();
}

void AppState::recomputeTasksAndRecordsCaches() {
    cachedTasksModel_.clear();
    cachedTasksModel_.reserve(static_cast<qsizetype>(payload_.pomodoroTasks.size()));
    for (const auto& t : payload_.pomodoroTasks) {
        if (cachedSemester_ && t.semesterId && *t.semesterId != cachedSemester_->id) continue;
        QVariantMap tm;
        tm["id"] = QString::fromStdString(t.id);
        tm["title"] = QString::fromStdString(t.title);
        tm["courseId"] = QString::fromStdString(t.courseId.value_or(""));
        tm["courseName"] = QString::fromStdString(t.courseName.value_or(""));
        tm["estimatedPomodoros"] = t.estimatedPomodoros;
        tm["targetMinutes"] = t.effectiveTargetMinutes();
        tm["completedPomodoros"] = t.completedPomodoros;
        tm["totalFocusMinutes"] = t.totalFocusMinutes;
        tm["isCompleted"] = t.isCompleted;
        tm["priority"] = QString::fromStdString(taskPriorityToString(t.priority));
        tm["notes"] = QString::fromStdString(t.notes.value_or(""));
        tm["startDate"] = QString::fromStdString(t.startDate.value_or(""));
        tm["dueDate"] = QString::fromStdString(t.dueDate.value_or(""));
        tm["frequency"] = QString::fromStdString(t.frequency.value_or("none"));
        tm["customDaysOfWeek"] = t.customDaysOfWeek ? intSetToVariantList(*t.customDaysOfWeek) : QVariantList{};
        tm["customWeeks"] = t.customWeeks ? intSetToVariantList(*t.customWeeks) : QVariantList{};
        tm["endRepeatType"] = QString::fromStdString(t.endRepeatType.value_or("never"));
        tm["endRepeatUntil"] = QString::fromStdString(t.endRepeatUntil.value_or(""));
        tm["endRepeatCount"] = t.endRepeatCount.value_or(0);
        cachedTasksModel_.push_back(tm);
    }

    cachedPomodoroRecordsModel_.clear();
    {
        const size_t total = payload_.pomodoroRecords.size();
        const size_t limit = std::min<size_t>(total, 20);
        std::vector<size_t> order(total);
        for (size_t i = 0; i < total; ++i) order[i] = i;
        auto byCompletedDesc = [&](size_t lhs, size_t rhs) {
            return payload_.pomodoroRecords[lhs].completedAt > payload_.pomodoroRecords[rhs].completedAt;
        };
        if (total > limit) {
            std::partial_sort(order.begin(), order.begin() + static_cast<std::ptrdiff_t>(limit),
                              order.end(), byCompletedDesc);
        } else {
            std::sort(order.begin(), order.end(), byCompletedDesc);
        }
        cachedPomodoroRecordsModel_.reserve(static_cast<qsizetype>(limit));
        const std::string tz = cachedSemester_ ? cachedSemester_->timeZone : "Asia/Shanghai";
        for (size_t i = 0; i < limit; ++i) {
            const auto& rec = payload_.pomodoroRecords[order[i]];
            const auto [date, minutes] = localDateAndMinutes(rec.completedAt, tz);
            QVariantMap rm;
            rm["id"] = QString::fromStdString(rec.id);
            rm["taskId"] = QString::fromStdString(rec.taskId.value_or(""));
            rm["taskTitle"] = QString::fromStdString(rec.taskTitle);
            rm["courseName"] = QString::fromStdString(rec.courseName.value_or(""));
            rm["durationMinutes"] = rec.durationMinutes;
            rm["focusMode"] = QString::fromStdString(focusModeToString(rec.focusMode));
            rm["tag"] = QString::fromStdString(rec.tag);
            rm["date"] = QString::fromStdString(date);
            rm["timeText"] = QString::asprintf("%02d:%02d", minutes / 60, minutes % 60);
            cachedPomodoroRecordsModel_.push_back(rm);
        }

        cachedStatisticsRecordsModel_.clear();
        cachedStatisticsRecordsModel_.reserve(static_cast<qsizetype>(total));
        for (const auto& rec : payload_.pomodoroRecords) {
            const auto [date, _] = localDateAndMinutes(rec.completedAt, tz);
            cachedStatisticsRecordsModel_.push_back(QVariantMap{
                {"durationMinutes", rec.durationMinutes},
                {"courseName", QString::fromStdString(rec.courseName.value_or(""))},
                {"tag", QString::fromStdString(rec.tag)},
                {"date", QString::fromStdString(date)},
            });
        }
    }
}

void AppState::rebuildSettingsCache() {
    const auto& s = payload_.settings;
    cachedSettingsMap_ = {
        {"showWeekends", s.showWeekends},
        {"showSaturday", s.showSaturday},
        {"showSunday", s.showSunday},
        {"showNonCurrentWeekCourses", s.showNonCurrentWeekCourses},
        {"dimNonCurrentWeekCourses", s.dimNonCurrentWeekCourses},
        {"cardOpacity", s.cardOpacity},
        {"wallpaperPreset", QString::fromStdString(s.wallpaperPreset)},
        {"customBackgroundPath", QString::fromStdString(s.customBackgroundPath.value_or(""))},
        {"usePureColorBackground", s.usePureColorBackground},
        {"themeMode", QString::fromStdString(s.themeMode)},
        {"selectedTab", QString::fromStdString(s.selectedTab)},
        {"enableMenuBarExtra", s.enableMenuBarExtra},
        {"enableStudyModule", s.enableStudyModule},
        {"showGridGuideLines", s.showGridGuideLines},
        {"headerColorHex", QString::fromStdString(s.headerColorHex)},
        {"showSectionTimeInAxis", s.showSectionTimeInAxis},
        {"gridHeight", s.gridHeight},
        {"cardCornerRadius", s.cardCornerRadius},
        {"nonCurrentWeekOpacityRatio", s.nonCurrentWeekOpacityRatio},
        {"cardFontSize", s.cardFontSize},
        {"showTimeInCard", s.showTimeInCard},
        {"showLocationInCard", s.showLocationInCard},
        {"showAtPrefixForRoom", s.showAtPrefixForRoom},
        {"showTeacherInCard", s.showTeacherInCard},
        {"showNotesInCard", s.showNotesInCard},
        {"cardTextHorizontalCenter", s.cardTextHorizontalCenter},
        {"cardTextVerticalCenter", s.cardTextVerticalCenter},
        {"cardTextColorMode", QString::fromStdString(s.cardTextColorMode)},
        {"cardBorderColorMode", QString::fromStdString(s.cardBorderColorMode)},
        {"cardUseDottedBorder", s.cardUseDottedBorder},
        {"cardBorderUseCardColor", s.cardBorderUseCardColor},
        {"cardTextBlendCardColor", s.cardTextBlendCardColor},
        {"enableClassAlerts", s.enableClassAlerts},
        {"classAlertMinutes", s.classAlertMinutes},
        {"enableClassStartAlert", s.enableClassStartAlert},
        {"enableCalendarAlerts", s.enableCalendarAlerts},
        {"defaultCalendarAlertMinutes", s.defaultCalendarAlertMinutes},
        {"allDayAlertHour", s.allDayAlertHour},
        {"allDayAlertMinute", s.allDayAlertMinute},
        {"enableTaskDueAlerts", s.enableTaskDueAlerts},
        {"taskAlertMinutes", s.taskAlertMinutes},
        {"enableDailyBriefing", s.enableDailyBriefing},
        {"dailyBriefingHour", s.dailyBriefingHour},
        {"dailyBriefingMinute", s.dailyBriefingMinute},
        {"notificationSoundName", QString::fromStdString(s.notificationSoundName)},
        {"enableTimeSensitiveAlerts", s.enableTimeSensitiveAlerts},
        {"enableFloatingReminderHUD", s.enableFloatingReminderHUD},
        {"showMenuBarCountdown", s.showMenuBarCountdown},
        {"widgetWeekDisplayMode", QString::fromStdString(s.widgetWeekDisplayMode)},
        {"widgetWeekTimeRangeMode", QString::fromStdString(s.widgetWeekTimeRangeMode)},
        {"widgetExtraLargeDisplayMode", QString::fromStdString(s.widgetExtraLargeDisplayMode)},
        {"widgetExtraLargeTimeRangeMode", QString::fromStdString(s.widgetExtraLargeTimeRangeMode)},
        {"enableFloatingFocusPill", s.enableFloatingFocusPill},
        {"preferredFocusMode", QString::fromStdString(s.preferredFocusMode)},
        {"preferredFocusMinutes", s.preferredFocusMinutes},
        {"calendarName", QString::fromStdString(s.calendarName)},
        {"calendarReminderMinutes", s.calendarReminderMinutes.value_or(-1)},
        {"syncOnStartup", s.syncOnStartup},
        {"autoSyncInterval", QString::fromStdString(s.autoSyncInterval)},
    };
}

QVariantMap AppState::timelineItemToVariant(const TimelineItem& item) {
    QVariantMap m;
    m["id"] = QString::fromStdString(item.id);
    m["sourceType"] = QString::fromStdString(TimelineItem::sourceTypeToString(item.sourceType));
    m["courseId"] = QString::fromStdString(item.courseId.value_or(""));
    m["scheduleId"] = QString::fromStdString(item.scheduleId.value_or(""));
    m["calendarEventId"] = QString::fromStdString(item.calendarEventId.value_or(""));
    m["title"] = QString::fromStdString(item.title);
    m["location"] = QString::fromStdString(item.location.value_or(""));
    m["recurrenceOriginDate"] = QString::fromStdString(item.recurrenceOriginDate.value_or(""));
    m["date"] = QString::fromStdString(item.date);
    m["dayOfWeek"] = item.dayOfWeek;
    m["startSection"] = item.startSection;
    m["endSection"] = item.endSection;
    m["startTime"] = QString::fromStdString(item.startTime.value_or(""));
    m["endTime"] = QString::fromStdString(item.endTime.value_or(""));
    m["weekNumber"] = item.weekNumber;
    m["isCurrentWeek"] = item.isCurrentWeek;
    m["status"] = QString::fromStdString(TimelineItem::statusToString(item.status));
    m["color"] = QString::fromStdString(item.color);
    m["teacher"] = QString::fromStdString(item.teacher.value_or(""));
    m["notes"] = QString::fromStdString(item.notes.value_or(""));
    m["credit"] = item.credit.value_or(0.0);
    m["isAllDay"] = item.isAllDay;
    m["hasConflict"] = item.hasConflict;
    m["isRecurring"] = item.isRecurring;
    return m;
}

QVariantList AppState::computeTimetableLayout(double dayColumnWidth, double periodHeight,
                                              double periodSpacing,
                                              const QString& selectedOccurrenceId) const {
    QVariantList result;
    const bool showNonCurrent = payload_.settings.showNonCurrentWeekCourses;
    const bool isDayMode = (displayMode_ == QStringLiteral("day"));

    std::vector<int> visibleDays = {1, 2, 3, 4, 5};
    if (payload_.settings.showWeekends) {
        if (payload_.settings.showSaturday) visibleDays.push_back(6);
        if (payload_.settings.showSunday) visibleDays.push_back(7);
    }

    // Bucket week occurrences by dayOfWeek in one pass instead of scanning once per column.
    std::array<std::vector<TimelineItem>, 8> itemsByDay;
    for (const auto& item : cachedWeekOccurrences_) {
        if (item.isAllDay) continue;
        if (!showNonCurrent && !item.isCurrentWeek) continue;
        if (item.dayOfWeek >= 1 && item.dayOfWeek <= 7) {
            itemsByDay[static_cast<size_t>(item.dayOfWeek)].push_back(item);
        }
    }

    const double safeWidth = std::max(40.0, dayColumnWidth);
    const double safeHeight = std::max(24.0, periodHeight);

    for (size_t colIdx = 0; colIdx < visibleDays.size(); ++colIdx) {
        int day = visibleDays[colIdx];
        if (isDayMode && day != selectedDayOfWeek_) {
            continue;
        }
        const auto& dayItems = itemsByDay[static_cast<size_t>(day)];
        if (dayItems.empty()) continue;

        auto laid = TimetableLayout::computeDayLayout(
            dayItems, cachedEffectiveSections_, safeWidth, safeHeight, periodSpacing,
            selectedOccurrenceId.toStdString());
        for (const auto& card : laid) {
            QVariantMap m = timelineItemToVariant(card.item);
            m["columnIndex"] = static_cast<int>(isDayMode ? 0 : colIdx);
            m["topOffset"] = card.topOffset;
            m["cardHeight"] = card.cardHeight;
            m["cardWidth"] = card.cardWidth;
            m["xOffset"] = card.xOffset;
            result.push_back(m);
        }
    }
    return result;
}

double AppState::timetableTimeOffset(int minutes, double periodHeight, double periodSpacing) const {
    if (!cachedSemester_) return 0.0;
    return TimetableLayout::yOffsetForMinutes(minutes, cachedEffectiveSections_, periodHeight, periodSpacing);
}

int AppState::currentMinutesOfDay() const {
    const std::string tz = cachedSemester_ ? cachedSemester_->timeZone : "Asia/Shanghai";
    auto [today, minutes] = localDateAndMinutes(std::chrono::system_clock::now(), tz);
    (void)today;
    return minutes;
}

bool AppState::recomputeLiveClockCaches(bool force) {
    const auto now = std::chrono::system_clock::now();
    const std::string tz = cachedSemester_ ? cachedSemester_->timeZone : "Asia/Shanghai";
    const auto [today, nowMinutes] = localDateAndMinutes(now, tz);
    const QString clockKey = QStringLiteral("%1:%2:%3:%4:%5")
                                 .arg(QString::fromStdString(today))
                                 .arg(nowMinutes)
                                 .arg(revision_)
                                 .arg(selectedWeek_)
                                 .arg(selectedDayOfWeek_);
    if (!force && clockKey == lastLiveClockKey_) {
        return false;
    }
    lastLiveClockKey_ = clockKey;

    cachedAgendaUpcomingHero_.clear();
    if (auto hero = AgendaTimelinePolicy::upcoming(cachedWeekOccurrences_, now, tz)) {
        QVariantMap m = timelineItemToVariant(*hero);
        m["showsSections"] = AgendaTimelinePolicy::showsSections(*hero, payload_.calendarEvents);
        cachedAgendaUpcomingHero_.push_back(m);
    }

    // The selected-day row list does not depend on the wall-clock minute;
    // rebuild it only when the projected week, selection, date or revision changes.
    const QString agendaDayKey = QStringLiteral("%1:%2:%3:%4")
                                     .arg(revision_)
                                     .arg(selectedWeek_)
                                     .arg(selectedDayOfWeek_)
                                     .arg(cachedTodayDate_);
    if (cachedAgendaDayModelKey_ != agendaDayKey) {
        std::vector<TimelineItem> selectedDay;
        for (const auto& item : cachedWeekOccurrences_) {
            if (item.dayOfWeek == selectedDayOfWeek_) selectedDay.push_back(item);
        }
        selectedDay = AgendaTimelinePolicy::sorted(std::move(selectedDay));
        cachedAgendaDayItemsModel_.clear();
        for (const auto& item : selectedDay) {
            QVariantMap m = timelineItemToVariant(item);
            m["showsSections"] = AgendaTimelinePolicy::showsSections(item, payload_.calendarEvents);
            cachedAgendaDayItemsModel_.push_back(m);
        }
        cachedAgendaDayModelKey_ = agendaDayKey;
        emit agendaDayChanged();
    }

    const QString companionKey = QStringLiteral("%1:%2:%3")
                                     .arg(QString::fromStdString(today))
                                     .arg(nowMinutes)
                                     .arg(revision_);
    if (companionKey == lastCompanionKey_) {
        return true;
    }
    lastCompanionKey_ = companionKey;

    // Minute ticks only re-partition today's cached entries; timeline and event
    // projection is rebuilt once per revision/current-week/day.
    const QString dayKey = QStringLiteral("%1:%2:%3")
                               .arg(QString::fromStdString(today))
                               .arg(cachedCurrentWeekOfSemester_)
                               .arg(revision_);
    if (!cachedCompanionDayTemplate_ || cachedCompanionDayKey_ != dayKey) {
        cachedCompanionDayTemplate_ = MenuBarTimelinePolicy::buildDayTemplate(
            cachedSemester_, payload_.courses, payload_.calendarEvents,
            payload_.exceptions, payload_.semesters, now);
        cachedCompanionDayKey_ = dayKey;
    }
    auto snap = MenuBarTimelinePolicy::snapshotFromTemplate(
        *cachedCompanionDayTemplate_, nowMinutes);

    auto entryToVariant = [&](const MenuBarScheduleSnapshot::Entry& e) {
        QVariantMap m = timelineItemToVariant(e.item);
        m["timeRangeText"] = QString::fromStdString(e.timeRangeText);
        m["subtitleText"] = QString::fromStdString(e.subtitleText);
        m["progress"] = e.progress(snap.nowMinutes);
        m["remainingMinutes"] = e.remainingMinutes(snap.nowMinutes);
        m["startsInMinutes"] = e.startsInMinutes(snap.nowMinutes);
        m["startsInText"] = QString::fromStdString(MenuBarTimelinePolicy::formatDuration(e.startsInMinutes(snap.nowMinutes)));
        return m;
    };

    QVariantList allDayList;
    for (const auto& ad : snap.allDayItems) allDayList.push_back(timelineItemToVariant(ad));

    QVariantList completedList;
    for (const auto& e : snap.completed) completedList.push_back(entryToVariant(e));

    QVariantList laterList;
    for (const auto& e : snap.later) laterList.push_back(entryToVariant(e));

    QVariantMap comp;
    comp["todayDateString"] = QString::fromStdString(snap.todayDateString);
    comp["currentWeek"] = snap.currentWeek;
    comp["nowMinutes"] = snap.nowMinutes;
    comp["allDayItems"] = allDayList;
    comp["completed"] = completedList;
    comp["completedCount"] = static_cast<int>(snap.completed.size());
    comp["hasOngoing"] = snap.ongoing.has_value();
    if (snap.ongoing) comp["ongoing"] = entryToVariant(*snap.ongoing);
    comp["concurrentCount"] = static_cast<int>(snap.concurrentOngoing.size());
    comp["hasNext"] = snap.next.has_value();
    if (snap.next) comp["next"] = entryToVariant(*snap.next);
    comp["later"] = laterList;
    comp["laterCount"] = static_cast<int>(snap.later.size());
    cachedCompanionSnapshot_ = comp;

    updateTraySummary();
    return true;
}

void AppState::recomputeAnalyticsCache() {
    const std::string tz = cachedSemester_ ? cachedSemester_->timeZone : "Asia/Shanghai";
    auto [todayStr, _] = localDateAndMinutes(std::chrono::system_clock::now(), tz);
    auto todaySd = parseIsoDate(todayStr);

    std::map<std::string, int> dailyMinutes;
    std::map<std::string, int> dailyCounts;
    std::map<std::string, int> subjectMinutes;
    int totalMinutes = 0;

    for (const auto& rec : payload_.pomodoroRecords) {
        auto [recDate, __] = localDateAndMinutes(rec.completedAt, tz);
        dailyMinutes[recDate] += rec.durationMinutes;
        dailyCounts[recDate] += 1;
        std::string subject = (rec.courseName && !rec.courseName->empty()) ? *rec.courseName : rec.tag;
        subjectMinutes[subject] += rec.durationMinutes;
        totalMinutes += rec.durationMinutes;
    }

    auto findCount = [](const std::map<std::string, int>& table, const std::string& key) -> int {
        auto it = table.find(key);
        return it == table.end() ? 0 : it->second;
    };

    int streakDays = 0;
    if (todaySd) {
        for (int offset = 0; offset < 365; ++offset) {
            std::string d = formatIsoDate(addDays(*todaySd, -offset));
            if (findCount(dailyMinutes, d) > 0) {
                ++streakDays;
            } else if (offset > 0) {
                break;
            }
        }
    }

    int completedTasks = 0;
    for (const auto& t : payload_.pomodoroTasks) {
        if (t.isCompleted) ++completedTasks;
    }

    QVariantList heatmapWeeks;
    if (todaySd) {
        int wd = isoDayOfWeek(*todaySd);
        auto thisMonday = addDays(*todaySd, -(wd - 1));
        for (int w = 25; w >= 0; --w) {
            auto weekStart = addDays(thisMonday, -w * 7);
            QVariantList days;
            days.reserve(7);
            for (int d = 0; d < 7; ++d) {
                auto daySd = addDays(weekStart, d);
                std::string key = formatIsoDate(daySd);
                int mins = findCount(dailyMinutes, key);
                int cnt = findCount(dailyCounts, key);
                int level = 0;
                if (mins > 100) level = 4;
                else if (mins > 50) level = 3;
                else if (mins > 25) level = 2;
                else if (mins > 0) level = 1;
                days.push_back(QVariantMap{
                    {"dateKey", QString::fromStdString(key)},
                    {"minutes", mins},
                    {"count", cnt},
                    {"level", level},
                    {"isFuture", daySd > *todaySd},
                    {"isToday", key == todayStr},
                });
            }
            heatmapWeeks.push_back(QVariantMap{
                {"weekOffset", w},
                {"days", days},
            });
        }
    }

    QVariantList trend7Days;
    int maxTrendMinutes = 30;
    if (todaySd) {
        for (int i = 6; i >= 0; --i) {
            auto d = addDays(*todaySd, -i);
            std::string key = formatIsoDate(d);
            int mins = findCount(dailyMinutes, key);
            maxTrendMinutes = std::max(maxTrendMinutes, mins);
            trend7Days.push_back(QVariantMap{
                {"dateKey", QString::fromStdString(key)},
                {"label", QString::fromStdString(key.substr(5))},
                {"minutes", mins},
                {"count", findCount(dailyCounts, key)},
            });
        }
    }

    QVariantList subjectDist;
    for (const auto& [subj, mins] : subjectMinutes) {
        subjectDist.push_back(QVariantMap{
            {"subject", QString::fromStdString(subj)},
            {"minutes", mins},
            {"ratio", totalMinutes > 0 ? static_cast<double>(mins) / static_cast<double>(totalMinutes) : 0.0},
        });
    }

    int activeDays = 0;
    for (const auto& [_, mins] : dailyMinutes) {
        if (mins > 0) ++activeDays;
    }

    cachedFocusAnalytics_ = {
        {"streakDays", streakDays},
        {"totalActiveDays", activeDays},
        {"totalMinutes", totalMinutes},
        {"totalPomodoros", static_cast<int>(payload_.pomodoroRecords.size())},
        {"dailyAverageMinutes", activeDays > 0 ? static_cast<double>(totalMinutes) / activeDays : 0.0},
        {"completedTaskCount", completedTasks},
        {"totalTaskCount", static_cast<int>(payload_.pomodoroTasks.size())},
        {"heatmapWeeks", heatmapWeeks},
        {"trend7Days", trend7Days},
        {"maxTrendMinutes", maxTrendMinutes},
        {"subjectDistribution", subjectDist},
    };
}

QStringList AppState::semanticPaletteHexes() const {
    QStringList out;
    for (const char* hex : kPaletteHexes) out.push_back(QString::fromLatin1(hex));
    return out;
}

QVariantMap AppState::cardAppearance(const QString& hex, bool isCurrentWeek) const {
    QColor base = parseHexColor(hex);
    double lum = relativeLuminance(base);
    bool isLight = lum > 0.68;
    QColor deepShade = base.darker(210);
    return {
        {"color", base.name()},
        {"isLight", isLight},
        {"deepShade", deepShade.name()},
        {"recommendedTextColor", isLight ? (isCurrentWeek ? deepShade.name() : "#1E293B") : "#FFFFFF"},
    };
}

} // namespace classflow
