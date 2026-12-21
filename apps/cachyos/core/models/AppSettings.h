#pragma once

#include "core/models/JsonHelpers.h"
#include <nlohmann/json.hpp>
#include <optional>
#include <string>

namespace classflow {

inline std::string normalizeWidgetDisplayMode(const std::string& value) {
    return (value == "smart" || value == "coursesOnly") ? value : "focusedGrid";
}

inline std::string normalizeWidgetTimeRangeMode(const std::string& value) {
    return value == "fullDay" ? "fullDay" : "auto";
}

struct AppSettings {
    bool showWeekends = true;
    bool showNonCurrentWeekCourses = true;
    bool dimNonCurrentWeekCourses = true;
    double cardOpacity = 0.88;
    std::optional<std::string> customBackgroundPath;
    std::string wallpaperPreset = "default";
    bool isCompactMode = false;
    std::string selectedTab = "timetable";
    bool enableMenuBarExtra = true;
    std::string themeMode = "system";
    bool enableStudyModule = true;

    bool usePureColorBackground = false;
    std::string headerColorHex = "#1F1F1F";
    bool showGridGuideLines = false;
    bool showSectionTimeInAxis = true;
    bool showSaturday = true;
    bool showSunday = true;

    std::string cardTextColorMode = "auto";
    std::string cardBorderColorMode = "none";
    double gridHeight = 64.0;
    double cardCornerRadius = 6.0;
    double nonCurrentWeekOpacityRatio = 0.50;
    double cardFontSize = 13.0;
    bool showTimeInCard = false;
    bool showLocationInCard = true;
    bool showAtPrefixForRoom = true;
    bool showTeacherInCard = true;
    bool showNotesInCard = false;
    bool cardTextHorizontalCenter = false;
    bool cardTextVerticalCenter = false;
    bool cardUseDottedBorder = false;
    bool cardBorderUseCardColor = true;
    bool cardTextBlendCardColor = false;

    std::string calendarName = "ClassFlow 课程表";
    std::optional<int> calendarReminderMinutes = 15;
    bool calendarIncludeNotes = true;
    std::optional<std::string> lastCalendarSyncTime;

    bool enableClassAlerts = true;
    int classAlertMinutes = 15;
    bool enableClassStartAlert = true;
    bool enableCalendarAlerts = true;
    int defaultCalendarAlertMinutes = 15;
    int allDayAlertHour = 8;
    int allDayAlertMinute = 30;
    bool enableTaskDueAlerts = true;
    int taskAlertMinutes = 30;
    bool enableDailyBriefing = true;
    int dailyBriefingHour = 7;
    int dailyBriefingMinute = 30;
    std::string notificationSoundName = "Glass";
    bool enableTimeSensitiveAlerts = true;
    bool enableFloatingReminderHUD = true;
    bool showMenuBarCountdown = true;
    // Large (L) widget display settings
    std::string widgetWeekDisplayMode = "focusedGrid"; // smart | coursesOnly | focusedGrid
    std::string widgetWeekTimeRangeMode = "auto"; // auto | fullDay
    // ExtraLarge (XL) widget display settings (independent; legacy JSON inherits Large)
    std::string widgetExtraLargeDisplayMode = "focusedGrid"; // smart | coursesOnly | focusedGrid
    std::string widgetExtraLargeTimeRangeMode = "auto"; // auto | fullDay
    bool enableFloatingFocusPill = true;
    std::string preferredFocusMode = "pomodoro";
    int preferredFocusMinutes = 25;

    bool syncOnStartup = false;
    std::string autoSyncInterval = "off";

    bool operator==(const AppSettings&) const = default;
};

inline void to_json(nlohmann::json& j, const AppSettings& s) {
    j = nlohmann::json{
        {"showWeekends", s.showWeekends},
        {"showNonCurrentWeekCourses", s.showNonCurrentWeekCourses},
        {"dimNonCurrentWeekCourses", s.dimNonCurrentWeekCourses},
        {"cardOpacity", s.cardOpacity},
        {"wallpaperPreset", s.wallpaperPreset},
        {"isCompactMode", s.isCompactMode},
        {"selectedTab", s.selectedTab},
        {"enableMenuBarExtra", s.enableMenuBarExtra},
        {"themeMode", s.themeMode},
        {"enableStudyModule", s.enableStudyModule},
        {"usePureColorBackground", s.usePureColorBackground},
        {"headerColorHex", s.headerColorHex},
        {"showGridGuideLines", s.showGridGuideLines},
        {"showSectionTimeInAxis", s.showSectionTimeInAxis},
        {"showSaturday", s.showSaturday},
        {"showSunday", s.showSunday},
        {"cardTextColorMode", s.cardTextColorMode},
        {"cardBorderColorMode", s.cardBorderColorMode},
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
        {"cardUseDottedBorder", s.cardUseDottedBorder},
        {"cardBorderUseCardColor", s.cardBorderUseCardColor},
        {"cardTextBlendCardColor", s.cardTextBlendCardColor},
        {"calendarName", s.calendarName},
        {"calendarIncludeNotes", s.calendarIncludeNotes},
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
        {"notificationSoundName", s.notificationSoundName},
        {"enableTimeSensitiveAlerts", s.enableTimeSensitiveAlerts},
        {"enableFloatingReminderHUD", s.enableFloatingReminderHUD},
        {"showMenuBarCountdown", s.showMenuBarCountdown},
        {"widgetWeekDisplayMode", s.widgetWeekDisplayMode},
        {"widgetWeekTimeRangeMode", s.widgetWeekTimeRangeMode},
        {"widgetExtraLargeDisplayMode", s.widgetExtraLargeDisplayMode},
        {"widgetExtraLargeTimeRangeMode", s.widgetExtraLargeTimeRangeMode},
        {"enableFloatingFocusPill", s.enableFloatingFocusPill},
        {"preferredFocusMode", s.preferredFocusMode},
        {"preferredFocusMinutes", s.preferredFocusMinutes},
        {"syncOnStartup", s.syncOnStartup},
        {"autoSyncInterval", s.autoSyncInterval},
    };
    json_util::putOpt(j, "customBackgroundPath", s.customBackgroundPath);
    if (s.calendarReminderMinutes.has_value()) {
        j["calendarReminderMinutes"] = *s.calendarReminderMinutes;
    } else {
        j["calendarReminderMinutes"] = nullptr;
    }
    json_util::putOpt(j, "lastCalendarSyncTime", s.lastCalendarSyncTime);
}

inline void from_json(const nlohmann::json& j, AppSettings& s) {
    s = AppSettings{};
    if (!j.is_object()) return;
    s.showWeekends = json_util::getBool(j, "showWeekends", true);
    s.showNonCurrentWeekCourses = json_util::getBool(j, "showNonCurrentWeekCourses", true);
    s.dimNonCurrentWeekCourses = json_util::getBool(j, "dimNonCurrentWeekCourses", true);
    s.cardOpacity = json_util::getDouble(j, "cardOpacity", 0.88);
    s.customBackgroundPath = json_util::optString(j, "customBackgroundPath");
    s.wallpaperPreset = json_util::getString(j, "wallpaperPreset", "default");
    s.isCompactMode = json_util::getBool(j, "isCompactMode", false);
    s.selectedTab = json_util::getString(j, "selectedTab", "timetable");
    s.enableMenuBarExtra = json_util::getBool(j, "enableMenuBarExtra", true);
    s.themeMode = json_util::getString(j, "themeMode", "system");
    s.enableStudyModule = json_util::getBool(j, "enableStudyModule", true);

    s.usePureColorBackground = json_util::getBool(j, "usePureColorBackground", false);
    s.headerColorHex = json_util::getString(j, "headerColorHex", "#1F1F1F");
    s.showGridGuideLines = json_util::getBool(j, "showGridGuideLines", false);
    s.showSectionTimeInAxis = json_util::getBool(j, "showSectionTimeInAxis", true);
    s.showSaturday = json_util::getBool(j, "showSaturday", true);
    s.showSunday = json_util::getBool(j, "showSunday", true);

    s.cardTextColorMode = json_util::getString(j, "cardTextColorMode", "auto");
    s.cardBorderColorMode = json_util::getString(j, "cardBorderColorMode", "none");
    s.gridHeight = json_util::getDouble(j, "gridHeight", 64.0);
    s.cardCornerRadius = json_util::getDouble(j, "cardCornerRadius", 6.0);
    s.nonCurrentWeekOpacityRatio = json_util::getDouble(j, "nonCurrentWeekOpacityRatio", 0.50);
    s.cardFontSize = json_util::getDouble(j, "cardFontSize", 13.0);
    s.showTimeInCard = json_util::getBool(j, "showTimeInCard", false);
    s.showLocationInCard = json_util::getBool(j, "showLocationInCard", true);
    s.showAtPrefixForRoom = json_util::getBool(j, "showAtPrefixForRoom", true);
    s.showTeacherInCard = json_util::getBool(j, "showTeacherInCard", true);
    s.showNotesInCard = json_util::getBool(j, "showNotesInCard", false);
    s.cardTextHorizontalCenter = json_util::getBool(j, "cardTextHorizontalCenter", false);
    s.cardTextVerticalCenter = json_util::getBool(j, "cardTextVerticalCenter", false);
    s.cardUseDottedBorder = json_util::getBool(j, "cardUseDottedBorder", false);
    s.cardBorderUseCardColor = json_util::getBool(j, "cardBorderUseCardColor", true);
    s.cardTextBlendCardColor = json_util::getBool(j, "cardTextBlendCardColor", false);

    s.calendarName = json_util::getString(j, "calendarName", "ClassFlow 课程表");
    if (j.contains("calendarReminderMinutes")) {
        s.calendarReminderMinutes = json_util::optInt(j, "calendarReminderMinutes");
    } else {
        s.calendarReminderMinutes = 15;
    }
    s.calendarIncludeNotes = json_util::getBool(j, "calendarIncludeNotes", true);
    s.lastCalendarSyncTime = json_util::optString(j, "lastCalendarSyncTime");

    s.enableClassAlerts = json_util::getBool(j, "enableClassAlerts", true);
    s.classAlertMinutes = json_util::getInt(j, "classAlertMinutes", 15);
    s.enableClassStartAlert = json_util::getBool(j, "enableClassStartAlert", true);
    s.enableCalendarAlerts = json_util::getBool(j, "enableCalendarAlerts", true);
    s.defaultCalendarAlertMinutes = json_util::getInt(j, "defaultCalendarAlertMinutes", 15);
    s.allDayAlertHour = json_util::getInt(j, "allDayAlertHour", 8);
    s.allDayAlertMinute = json_util::getInt(j, "allDayAlertMinute", 30);
    s.enableTaskDueAlerts = json_util::getBool(j, "enableTaskDueAlerts", true);
    s.taskAlertMinutes = json_util::getInt(j, "taskAlertMinutes", 30);
    s.enableDailyBriefing = json_util::getBool(j, "enableDailyBriefing", true);
    s.dailyBriefingHour = json_util::getInt(j, "dailyBriefingHour", 7);
    s.dailyBriefingMinute = json_util::getInt(j, "dailyBriefingMinute", 30);
    s.notificationSoundName = json_util::getString(j, "notificationSoundName", "Glass");
    s.enableTimeSensitiveAlerts = json_util::getBool(j, "enableTimeSensitiveAlerts", true);
    s.enableFloatingReminderHUD = json_util::getBool(j, "enableFloatingReminderHUD", true);
    s.showMenuBarCountdown = json_util::getBool(j, "showMenuBarCountdown", true);
    s.widgetWeekDisplayMode = normalizeWidgetDisplayMode(
        json_util::getString(j, "widgetWeekDisplayMode", "focusedGrid"));
    s.widgetWeekTimeRangeMode = normalizeWidgetTimeRangeMode(
        json_util::getString(j, "widgetWeekTimeRangeMode", "auto"));
    // Older payloads only had one shared display mode: inherit it for XL so
    // upgrading never changes the widget's appearance unexpectedly.
    const auto extraDisplay = json_util::optString(j, "widgetExtraLargeDisplayMode");
    s.widgetExtraLargeDisplayMode = normalizeWidgetDisplayMode(
        extraDisplay.value_or(s.widgetWeekDisplayMode));
    const auto extraRange = json_util::optString(j, "widgetExtraLargeTimeRangeMode");
    s.widgetExtraLargeTimeRangeMode = normalizeWidgetTimeRangeMode(
        extraRange.value_or(s.widgetWeekTimeRangeMode));
    s.enableFloatingFocusPill = json_util::getBool(j, "enableFloatingFocusPill", true);
    s.preferredFocusMode = json_util::getString(j, "preferredFocusMode", "pomodoro");
    s.preferredFocusMinutes = json_util::getInt(j, "preferredFocusMinutes", 25);

    s.syncOnStartup = json_util::getBool(j, "syncOnStartup", false);
    s.autoSyncInterval = json_util::getString(j, "autoSyncInterval", "off");
}

} // namespace classflow
