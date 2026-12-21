import Foundation

/// User preferences governing timetable presentation, calendar sync, notifications, and UI appearance.
public struct AppSettings: Codable, Sendable, Equatable {
    public var showWeekends: Bool
    public var showNonCurrentWeekCourses: Bool
    public var dimNonCurrentWeekCourses: Bool
    public var cardOpacity: Double
    public var customBackgroundPath: String?
    public var wallpaperPreset: String // "default", "aurora", "midnight", "warm_cream", "mint", "sky"
    public var isCompactMode: Bool
    public var selectedTab: String // "schedule", "timetable", "study", "profile"
    public var enableMenuBarExtra: Bool
    public var themeMode: String // "system", "light", "dark"
    public var enableStudyModule: Bool

    // Timetable Interface Settings (Images 3 & 4)
    public var usePureColorBackground: Bool
    public var headerColorHex: String
    public var showGridGuideLines: Bool
    public var showSectionTimeInAxis: Bool
    public var showSaturday: Bool
    public var showSunday: Bool

    // Course Card Grid Settings (Image 4)
    public var cardTextColorMode: String // "auto", "light", "dark"
    public var cardBorderColorMode: String // "none", "cardColor", "subtle"
    public var gridHeight: Double // 50 to 90
    public var cardCornerRadius: Double // 0 to 16
    public var nonCurrentWeekOpacityRatio: Double // 0.1 to 1.0
    public var cardFontSize: Double // 11 to 18
    public var showTimeInCard: Bool
    public var showLocationInCard: Bool
    public var showAtPrefixForRoom: Bool
    public var showTeacherInCard: Bool
    public var showNotesInCard: Bool
    public var cardTextHorizontalCenter: Bool
    public var cardTextVerticalCenter: Bool
    public var cardUseDottedBorder: Bool
    public var cardBorderUseCardColor: Bool
    public var cardTextBlendCardColor: Bool

    // Calendar Integration Settings
    public var calendarName: String
    public var calendarReminderMinutes: Int?
    public var calendarIncludeNotes: Bool
    public var lastCalendarSyncTime: String?

    // Notification Settings
    public var enableClassAlerts: Bool
    public var classAlertMinutes: Int
    public var enableClassStartAlert: Bool
    public var enableCalendarAlerts: Bool
    public var defaultCalendarAlertMinutes: Int
    public var allDayAlertHour: Int
    public var allDayAlertMinute: Int
    public var enableTaskDueAlerts: Bool
    public var taskAlertMinutes: Int
    public var enableDailyBriefing: Bool
    public var dailyBriefingHour: Int
    public var dailyBriefingMinute: Int
    public var notificationSoundName: String // "default", "Glass", "Hero", "Ping", "Submarine", "Funk", "Bottle", "Pop", "Purr", "none"
    public var enableTimeSensitiveAlerts: Bool
    public var enableFloatingReminderHUD: Bool
    public var showMenuBarCountdown: Bool
    public var enableFloatingFocusPill: Bool
    public var preferredFocusMode: String // "pomodoro", "countUp"
    public var preferredFocusMinutes: Int

    // Cloud Sync Settings (Remote Save Two-Step Control)
    public var syncOnStartup: Bool
    public var autoSyncInterval: String // "off", "15m", "30m", "1h", "2h", "6h"

    // Desktop Widget Display Settings (Large uses widgetWeek*; ExtraLarge uses widgetExtraLarge*)
    public var widgetWeekDisplayMode: String // "smart", "coursesOnly", "focusedGrid"
    public var widgetWeekTimeRangeMode: String // "auto", "fullDay"
    public var widgetExtraLargeDisplayMode: String // "smart", "coursesOnly", "focusedGrid"
    public var widgetExtraLargeTimeRangeMode: String // "auto", "fullDay"

    public init(
        showWeekends: Bool = true,
        showNonCurrentWeekCourses: Bool = true,
        dimNonCurrentWeekCourses: Bool = true,
        cardOpacity: Double = 0.88,
        customBackgroundPath: String? = nil,
        wallpaperPreset: String = "default",
        isCompactMode: Bool = false,
        selectedTab: String = "timetable",
        enableMenuBarExtra: Bool = true,
        themeMode: String = "system",
        enableStudyModule: Bool = true,
        usePureColorBackground: Bool = false,
        headerColorHex: String = "#1F1F1F",
        showGridGuideLines: Bool = false,
        showSectionTimeInAxis: Bool = true,
        showSaturday: Bool = true,
        showSunday: Bool = true,
        cardTextColorMode: String = "auto",
        cardBorderColorMode: String = "none",
        gridHeight: Double = 64.0,
        cardCornerRadius: Double = 6.0,
        nonCurrentWeekOpacityRatio: Double = 0.50,
        cardFontSize: Double = 13.0,
        showTimeInCard: Bool = false,
        showLocationInCard: Bool = true,
        showAtPrefixForRoom: Bool = true,
        showTeacherInCard: Bool = true,
        showNotesInCard: Bool = false,
        cardTextHorizontalCenter: Bool = false,
        cardTextVerticalCenter: Bool = false,
        cardUseDottedBorder: Bool = false,
        cardBorderUseCardColor: Bool = true,
        cardTextBlendCardColor: Bool = false,
        calendarName: String = "ClassFlow 课程表",
        calendarReminderMinutes: Int? = 15,
        calendarIncludeNotes: Bool = true,
        lastCalendarSyncTime: String? = nil,
        enableClassAlerts: Bool = true,
        classAlertMinutes: Int = 15,
        enableClassStartAlert: Bool = true,
        enableCalendarAlerts: Bool = true,
        defaultCalendarAlertMinutes: Int = 15,
        allDayAlertHour: Int = 8,
        allDayAlertMinute: Int = 30,
        enableTaskDueAlerts: Bool = true,
        taskAlertMinutes: Int = 30,
        enableDailyBriefing: Bool = true,
        dailyBriefingHour: Int = 7,
        dailyBriefingMinute: Int = 30,
        notificationSoundName: String = "Glass",
        enableTimeSensitiveAlerts: Bool = true,
        enableFloatingReminderHUD: Bool = true,
        showMenuBarCountdown: Bool = true,
        enableFloatingFocusPill: Bool = true,
        preferredFocusMode: String = "pomodoro",
        preferredFocusMinutes: Int = 25,
        syncOnStartup: Bool = false,
        autoSyncInterval: String = "off",
        widgetWeekDisplayMode: String = "smart",
        widgetWeekTimeRangeMode: String = "auto",
        widgetExtraLargeDisplayMode: String? = nil,
        widgetExtraLargeTimeRangeMode: String? = nil
    ) {
        self.showWeekends = showWeekends
        self.showNonCurrentWeekCourses = showNonCurrentWeekCourses
        self.dimNonCurrentWeekCourses = dimNonCurrentWeekCourses
        self.cardOpacity = cardOpacity
        self.customBackgroundPath = customBackgroundPath
        self.wallpaperPreset = wallpaperPreset
        self.isCompactMode = isCompactMode
        self.selectedTab = selectedTab
        self.enableMenuBarExtra = enableMenuBarExtra
        self.themeMode = themeMode
        self.enableStudyModule = enableStudyModule
        self.usePureColorBackground = usePureColorBackground
        self.headerColorHex = headerColorHex
        self.showGridGuideLines = showGridGuideLines
        self.showSectionTimeInAxis = showSectionTimeInAxis
        self.showSaturday = showSaturday
        self.showSunday = showSunday
        self.cardTextColorMode = cardTextColorMode
        self.cardBorderColorMode = cardBorderColorMode
        self.gridHeight = gridHeight
        self.cardCornerRadius = cardCornerRadius
        self.nonCurrentWeekOpacityRatio = nonCurrentWeekOpacityRatio
        self.cardFontSize = cardFontSize
        self.showTimeInCard = showTimeInCard
        self.showLocationInCard = showLocationInCard
        self.showAtPrefixForRoom = showAtPrefixForRoom
        self.showTeacherInCard = showTeacherInCard
        self.showNotesInCard = showNotesInCard
        self.cardTextHorizontalCenter = cardTextHorizontalCenter
        self.cardTextVerticalCenter = cardTextVerticalCenter
        self.cardUseDottedBorder = cardUseDottedBorder
        self.cardBorderUseCardColor = cardBorderUseCardColor
        self.cardTextBlendCardColor = cardTextBlendCardColor
        self.calendarName = calendarName
        self.calendarReminderMinutes = calendarReminderMinutes
        self.calendarIncludeNotes = calendarIncludeNotes
        self.lastCalendarSyncTime = lastCalendarSyncTime
        self.enableClassAlerts = enableClassAlerts
        self.classAlertMinutes = classAlertMinutes
        self.enableClassStartAlert = enableClassStartAlert
        self.enableCalendarAlerts = enableCalendarAlerts
        self.defaultCalendarAlertMinutes = defaultCalendarAlertMinutes
        self.allDayAlertHour = allDayAlertHour
        self.allDayAlertMinute = allDayAlertMinute
        self.enableTaskDueAlerts = enableTaskDueAlerts
        self.taskAlertMinutes = taskAlertMinutes
        self.enableDailyBriefing = enableDailyBriefing
        self.dailyBriefingHour = dailyBriefingHour
        self.dailyBriefingMinute = dailyBriefingMinute
        self.notificationSoundName = notificationSoundName
        self.enableTimeSensitiveAlerts = enableTimeSensitiveAlerts
        self.enableFloatingReminderHUD = enableFloatingReminderHUD
        self.showMenuBarCountdown = showMenuBarCountdown
        self.enableFloatingFocusPill = enableFloatingFocusPill
        self.preferredFocusMode = preferredFocusMode
        self.preferredFocusMinutes = max(1, min(360, preferredFocusMinutes))
        self.syncOnStartup = syncOnStartup
        self.autoSyncInterval = autoSyncInterval
        self.widgetWeekDisplayMode = widgetWeekDisplayMode
        self.widgetWeekTimeRangeMode = widgetWeekTimeRangeMode
        self.widgetExtraLargeDisplayMode = widgetExtraLargeDisplayMode ?? widgetWeekDisplayMode
        self.widgetExtraLargeTimeRangeMode = widgetExtraLargeTimeRangeMode ?? widgetWeekTimeRangeMode
    }

    enum CodingKeys: String, CodingKey {
        case showWeekends, showNonCurrentWeekCourses, dimNonCurrentWeekCourses, cardOpacity
        case customBackgroundPath, wallpaperPreset, isCompactMode, selectedTab
        case enableMenuBarExtra, themeMode, enableStudyModule
        case usePureColorBackground, headerColorHex, showGridGuideLines, showSectionTimeInAxis
        case showSaturday, showSunday
        case cardTextColorMode, cardBorderColorMode, gridHeight, cardCornerRadius
        case nonCurrentWeekOpacityRatio, cardFontSize
        case showTimeInCard, showLocationInCard, showAtPrefixForRoom, showTeacherInCard, showNotesInCard
        case cardTextHorizontalCenter, cardTextVerticalCenter, cardUseDottedBorder
        case cardBorderUseCardColor, cardTextBlendCardColor
        case calendarName, calendarReminderMinutes, calendarIncludeNotes, lastCalendarSyncTime
        case enableClassAlerts, classAlertMinutes, enableClassStartAlert
        case enableCalendarAlerts, defaultCalendarAlertMinutes, allDayAlertHour, allDayAlertMinute
        case enableTaskDueAlerts, taskAlertMinutes
        case enableDailyBriefing, dailyBriefingHour, dailyBriefingMinute
        case notificationSoundName, enableTimeSensitiveAlerts, enableFloatingReminderHUD
        case showMenuBarCountdown, enableFloatingFocusPill, preferredFocusMode, preferredFocusMinutes
        case syncOnStartup, autoSyncInterval
        case widgetWeekDisplayMode, widgetWeekTimeRangeMode
        case widgetExtraLargeDisplayMode, widgetExtraLargeTimeRangeMode
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.showWeekends = try container.decodeIfPresent(Bool.self, forKey: .showWeekends) ?? true
        self.showNonCurrentWeekCourses = try container.decodeIfPresent(Bool.self, forKey: .showNonCurrentWeekCourses) ?? true
        self.dimNonCurrentWeekCourses = try container.decodeIfPresent(Bool.self, forKey: .dimNonCurrentWeekCourses) ?? true
        self.cardOpacity = try container.decodeIfPresent(Double.self, forKey: .cardOpacity) ?? 0.88
        self.customBackgroundPath = try container.decodeIfPresent(String.self, forKey: .customBackgroundPath)
        self.wallpaperPreset = try container.decodeIfPresent(String.self, forKey: .wallpaperPreset) ?? "default"
        self.isCompactMode = try container.decodeIfPresent(Bool.self, forKey: .isCompactMode) ?? false
        let rawTab = try container.decodeIfPresent(String.self, forKey: .selectedTab) ?? "timetable"
        self.selectedTab = (rawTab == "courses" || rawTab == "profile") ? "timetable" : rawTab
        self.enableMenuBarExtra = try container.decodeIfPresent(Bool.self, forKey: .enableMenuBarExtra) ?? true
        self.themeMode = try container.decodeIfPresent(String.self, forKey: .themeMode) ?? "system"
        self.enableStudyModule = try container.decodeIfPresent(Bool.self, forKey: .enableStudyModule) ?? true

        self.usePureColorBackground = try container.decodeIfPresent(Bool.self, forKey: .usePureColorBackground) ?? false
        self.headerColorHex = try container.decodeIfPresent(String.self, forKey: .headerColorHex) ?? "#1F1F1F"
        self.showGridGuideLines = try container.decodeIfPresent(Bool.self, forKey: .showGridGuideLines) ?? false
        self.showSectionTimeInAxis = try container.decodeIfPresent(Bool.self, forKey: .showSectionTimeInAxis) ?? true
        self.showSaturday = try container.decodeIfPresent(Bool.self, forKey: .showSaturday) ?? true
        self.showSunday = try container.decodeIfPresent(Bool.self, forKey: .showSunday) ?? true

        self.cardTextColorMode = try container.decodeIfPresent(String.self, forKey: .cardTextColorMode) ?? "auto"
        self.cardBorderColorMode = try container.decodeIfPresent(String.self, forKey: .cardBorderColorMode) ?? "none"
        self.gridHeight = try container.decodeIfPresent(Double.self, forKey: .gridHeight) ?? 64.0
        self.cardCornerRadius = try container.decodeIfPresent(Double.self, forKey: .cardCornerRadius) ?? 6.0
        self.nonCurrentWeekOpacityRatio = try container.decodeIfPresent(Double.self, forKey: .nonCurrentWeekOpacityRatio) ?? 0.50
        self.cardFontSize = try container.decodeIfPresent(Double.self, forKey: .cardFontSize) ?? 13.0
        self.showTimeInCard = try container.decodeIfPresent(Bool.self, forKey: .showTimeInCard) ?? false
        self.showLocationInCard = try container.decodeIfPresent(Bool.self, forKey: .showLocationInCard) ?? true
        self.showAtPrefixForRoom = try container.decodeIfPresent(Bool.self, forKey: .showAtPrefixForRoom) ?? true
        self.showTeacherInCard = try container.decodeIfPresent(Bool.self, forKey: .showTeacherInCard) ?? true
        self.showNotesInCard = try container.decodeIfPresent(Bool.self, forKey: .showNotesInCard) ?? false
        self.cardTextHorizontalCenter = try container.decodeIfPresent(Bool.self, forKey: .cardTextHorizontalCenter) ?? false
        self.cardTextVerticalCenter = try container.decodeIfPresent(Bool.self, forKey: .cardTextVerticalCenter) ?? false
        self.cardUseDottedBorder = try container.decodeIfPresent(Bool.self, forKey: .cardUseDottedBorder) ?? false
        self.cardBorderUseCardColor = try container.decodeIfPresent(Bool.self, forKey: .cardBorderUseCardColor) ?? true
        self.cardTextBlendCardColor = try container.decodeIfPresent(Bool.self, forKey: .cardTextBlendCardColor) ?? false

        self.calendarName = try container.decodeIfPresent(String.self, forKey: .calendarName) ?? "ClassFlow 课程表"
        if container.contains(.calendarReminderMinutes) {
            self.calendarReminderMinutes = try container.decodeIfPresent(Int.self, forKey: .calendarReminderMinutes)
        } else {
            self.calendarReminderMinutes = 15
        }
        self.calendarIncludeNotes = try container.decodeIfPresent(Bool.self, forKey: .calendarIncludeNotes) ?? true
        self.lastCalendarSyncTime = try container.decodeIfPresent(String.self, forKey: .lastCalendarSyncTime)

        self.enableClassAlerts = try container.decodeIfPresent(Bool.self, forKey: .enableClassAlerts) ?? true
        self.classAlertMinutes = try container.decodeIfPresent(Int.self, forKey: .classAlertMinutes) ?? 15
        self.enableClassStartAlert = try container.decodeIfPresent(Bool.self, forKey: .enableClassStartAlert) ?? true
        self.enableCalendarAlerts = try container.decodeIfPresent(Bool.self, forKey: .enableCalendarAlerts) ?? true
        self.defaultCalendarAlertMinutes = try container.decodeIfPresent(Int.self, forKey: .defaultCalendarAlertMinutes) ?? 15
        self.allDayAlertHour = try container.decodeIfPresent(Int.self, forKey: .allDayAlertHour) ?? 8
        self.allDayAlertMinute = try container.decodeIfPresent(Int.self, forKey: .allDayAlertMinute) ?? 30
        self.enableTaskDueAlerts = try container.decodeIfPresent(Bool.self, forKey: .enableTaskDueAlerts) ?? true
        self.taskAlertMinutes = try container.decodeIfPresent(Int.self, forKey: .taskAlertMinutes) ?? 30
        self.enableDailyBriefing = try container.decodeIfPresent(Bool.self, forKey: .enableDailyBriefing) ?? true
        self.dailyBriefingHour = try container.decodeIfPresent(Int.self, forKey: .dailyBriefingHour) ?? 7
        self.dailyBriefingMinute = try container.decodeIfPresent(Int.self, forKey: .dailyBriefingMinute) ?? 30
        self.notificationSoundName = try container.decodeIfPresent(String.self, forKey: .notificationSoundName) ?? "Glass"
        self.enableTimeSensitiveAlerts = try container.decodeIfPresent(Bool.self, forKey: .enableTimeSensitiveAlerts) ?? true
        self.enableFloatingReminderHUD = try container.decodeIfPresent(Bool.self, forKey: .enableFloatingReminderHUD) ?? true
        self.showMenuBarCountdown = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarCountdown) ?? true
        self.enableFloatingFocusPill = try container.decodeIfPresent(Bool.self, forKey: .enableFloatingFocusPill) ?? true
        self.preferredFocusMode = try container.decodeIfPresent(String.self, forKey: .preferredFocusMode) ?? "pomodoro"
        let decodedMinutes = try container.decodeIfPresent(Int.self, forKey: .preferredFocusMinutes) ?? 25
        self.preferredFocusMinutes = max(1, min(360, decodedMinutes))
        self.syncOnStartup = try container.decodeIfPresent(Bool.self, forKey: .syncOnStartup) ?? false
        self.autoSyncInterval = try container.decodeIfPresent(String.self, forKey: .autoSyncInterval) ?? "off"
        let rawWidgetDisplay = try container.decodeIfPresent(String.self, forKey: .widgetWeekDisplayMode) ?? "smart"
        switch rawWidgetDisplay {
        case "coursesOnly", "focusedGrid", "smart":
            self.widgetWeekDisplayMode = rawWidgetDisplay
        default:
            self.widgetWeekDisplayMode = "smart"
        }
        let rawWidgetRange = try container.decodeIfPresent(String.self, forKey: .widgetWeekTimeRangeMode) ?? "auto"
        self.widgetWeekTimeRangeMode = (rawWidgetRange == "fullDay") ? "fullDay" : "auto"
        // Older payloads only had one shared widget mode; inherit it for ExtraLarge.
        let rawExtraDisplay = try container.decodeIfPresent(String.self, forKey: .widgetExtraLargeDisplayMode) ?? self.widgetWeekDisplayMode
        switch rawExtraDisplay {
        case "coursesOnly", "focusedGrid", "smart":
            self.widgetExtraLargeDisplayMode = rawExtraDisplay
        default:
            self.widgetExtraLargeDisplayMode = "smart"
        }
        let rawExtraRange = try container.decodeIfPresent(String.self, forKey: .widgetExtraLargeTimeRangeMode) ?? self.widgetWeekTimeRangeMode
        self.widgetExtraLargeTimeRangeMode = (rawExtraRange == "fullDay") ? "fullDay" : "auto"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(showWeekends, forKey: .showWeekends)
        try container.encode(showNonCurrentWeekCourses, forKey: .showNonCurrentWeekCourses)
        try container.encode(dimNonCurrentWeekCourses, forKey: .dimNonCurrentWeekCourses)
        try container.encode(cardOpacity, forKey: .cardOpacity)
        try container.encodeIfPresent(customBackgroundPath, forKey: .customBackgroundPath)
        try container.encode(wallpaperPreset, forKey: .wallpaperPreset)
        try container.encode(isCompactMode, forKey: .isCompactMode)
        try container.encode(selectedTab, forKey: .selectedTab)
        try container.encode(enableMenuBarExtra, forKey: .enableMenuBarExtra)
        try container.encode(themeMode, forKey: .themeMode)
        try container.encode(enableStudyModule, forKey: .enableStudyModule)

        try container.encode(usePureColorBackground, forKey: .usePureColorBackground)
        try container.encode(headerColorHex, forKey: .headerColorHex)
        try container.encode(showGridGuideLines, forKey: .showGridGuideLines)
        try container.encode(showSectionTimeInAxis, forKey: .showSectionTimeInAxis)
        try container.encode(showSaturday, forKey: .showSaturday)
        try container.encode(showSunday, forKey: .showSunday)

        try container.encode(cardTextColorMode, forKey: .cardTextColorMode)
        try container.encode(cardBorderColorMode, forKey: .cardBorderColorMode)
        try container.encode(gridHeight, forKey: .gridHeight)
        try container.encode(cardCornerRadius, forKey: .cardCornerRadius)
        try container.encode(nonCurrentWeekOpacityRatio, forKey: .nonCurrentWeekOpacityRatio)
        try container.encode(cardFontSize, forKey: .cardFontSize)
        try container.encode(showTimeInCard, forKey: .showTimeInCard)
        try container.encode(showLocationInCard, forKey: .showLocationInCard)
        try container.encode(showAtPrefixForRoom, forKey: .showAtPrefixForRoom)
        try container.encode(showTeacherInCard, forKey: .showTeacherInCard)
        try container.encode(showNotesInCard, forKey: .showNotesInCard)
        try container.encode(cardTextHorizontalCenter, forKey: .cardTextHorizontalCenter)
        try container.encode(cardTextVerticalCenter, forKey: .cardTextVerticalCenter)
        try container.encode(cardUseDottedBorder, forKey: .cardUseDottedBorder)
        try container.encode(cardBorderUseCardColor, forKey: .cardBorderUseCardColor)
        try container.encode(cardTextBlendCardColor, forKey: .cardTextBlendCardColor)

        try container.encode(calendarName, forKey: .calendarName)
        if let mins = calendarReminderMinutes {
            try container.encode(mins, forKey: .calendarReminderMinutes)
        } else {
            // Explicitly write null so "不提醒" persists instead of reverting to 15 on next load.
            try container.encodeNil(forKey: .calendarReminderMinutes)
        }
        try container.encode(calendarIncludeNotes, forKey: .calendarIncludeNotes)
        try container.encodeIfPresent(lastCalendarSyncTime, forKey: .lastCalendarSyncTime)

        try container.encode(enableClassAlerts, forKey: .enableClassAlerts)
        try container.encode(classAlertMinutes, forKey: .classAlertMinutes)
        try container.encode(enableClassStartAlert, forKey: .enableClassStartAlert)
        try container.encode(enableCalendarAlerts, forKey: .enableCalendarAlerts)
        try container.encode(defaultCalendarAlertMinutes, forKey: .defaultCalendarAlertMinutes)
        try container.encode(allDayAlertHour, forKey: .allDayAlertHour)
        try container.encode(allDayAlertMinute, forKey: .allDayAlertMinute)
        try container.encode(enableTaskDueAlerts, forKey: .enableTaskDueAlerts)
        try container.encode(taskAlertMinutes, forKey: .taskAlertMinutes)
        try container.encode(enableDailyBriefing, forKey: .enableDailyBriefing)
        try container.encode(dailyBriefingHour, forKey: .dailyBriefingHour)
        try container.encode(dailyBriefingMinute, forKey: .dailyBriefingMinute)
        try container.encode(notificationSoundName, forKey: .notificationSoundName)
        try container.encode(enableTimeSensitiveAlerts, forKey: .enableTimeSensitiveAlerts)
        try container.encode(enableFloatingReminderHUD, forKey: .enableFloatingReminderHUD)
        try container.encode(showMenuBarCountdown, forKey: .showMenuBarCountdown)
        try container.encode(enableFloatingFocusPill, forKey: .enableFloatingFocusPill)
        try container.encode(preferredFocusMode, forKey: .preferredFocusMode)
        try container.encode(preferredFocusMinutes, forKey: .preferredFocusMinutes)
        try container.encode(syncOnStartup, forKey: .syncOnStartup)
        try container.encode(autoSyncInterval, forKey: .autoSyncInterval)
        try container.encode(widgetWeekDisplayMode, forKey: .widgetWeekDisplayMode)
        try container.encode(widgetWeekTimeRangeMode, forKey: .widgetWeekTimeRangeMode)
        try container.encode(widgetExtraLargeDisplayMode, forKey: .widgetExtraLargeDisplayMode)
        try container.encode(widgetExtraLargeTimeRangeMode, forKey: .widgetExtraLargeTimeRangeMode)
    }
}
