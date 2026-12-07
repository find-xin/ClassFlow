#pragma once

#include "core/models/JsonHelpers.h"
#include <nlohmann/json.hpp>
#include <optional>
#include <string>

namespace classflow {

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
    bool enableDailyBriefing = true;
    int dailyBriefingHour = 7;
    int dailyBriefingMinute = 30;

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
        {"enableDailyBriefing", s.enableDailyBriefing},
        {"dailyBriefingHour", s.dailyBriefingHour},
        {"dailyBriefingMinute", s.dailyBriefingMinute},
        {"syncOnStartup", s.syncOnStartup},
        {"autoSyncInterval", s.autoSyncInterval},
    };
    json_util::putOpt(j, "customBackgroundPath", s.customBackgroundPath);
    json_util::putOpt(j, "calendarReminderMinutes", s.calendarReminderMinutes);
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
    s.enableDailyBriefing = json_util::getBool(j, "enableDailyBriefing", true);
    s.dailyBriefingHour = json_util::getInt(j, "dailyBriefingHour", 7);
    s.dailyBriefingMinute = json_util::getInt(j, "dailyBriefingMinute", 30);

    s.syncOnStartup = json_util::getBool(j, "syncOnStartup", false);
    s.autoSyncInterval = json_util::getString(j, "autoSyncInterval", "off");
}

} // namespace classflow
