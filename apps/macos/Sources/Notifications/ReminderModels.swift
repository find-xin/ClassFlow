import Foundation
import AppKit
import UserNotifications

/// Available macOS notification chime options backed by verified `/System/Library/Sounds` assets.
public enum ReminderSoundOption: String, CaseIterable, Identifiable, Sendable {
    case glass = "Glass"
    case hero = "Hero"
    case ping = "Ping"
    case submarine = "Submarine"
    case funk = "Funk"
    case bottle = "Bottle"
    case pop = "Pop"
    case purr = "Purr"
    case systemDefault = "default"
    case silent = "none"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .glass: return "清脆水晶 (Glass)"
        case .hero: return "明亮号角 (Hero)"
        case .ping: return "清亮叮咚 (Ping)"
        case .submarine: return "沉稳声呐 (Submarine)"
        case .funk: return "醒目节奏 (Funk)"
        case .bottle: return "柔和清音 (Bottle)"
        case .pop: return "轻快气泡 (Pop)"
        case .purr: return "温和提示 (Purr)"
        case .systemDefault: return "系统默认提示音"
        case .silent: return "静音（仅视觉提醒）"
        }
    }

    public static func resolved(from raw: String) -> ReminderSoundOption {
        ReminderSoundOption(rawValue: raw) ?? .glass
    }

    /// Maps the sound choice to a UserNotifications sound object.
    public var unNotificationSound: UNNotificationSound? {
        switch self {
        case .silent:
            return nil
        case .systemDefault:
            return .default
        default:
            return UNNotificationSound(named: UNNotificationSoundName("\(rawValue).aiff"))
        }
    }

    /// Plays the sound immediately via AppKit (`NSSound`) for previews or the floating reminder HUD.
    @MainActor
    public func playPreview() {
        switch self {
        case .silent:
            return
        case .systemDefault:
            if let sound = NSSound(named: NSSound.Name("Glass")) {
                sound.play()
            } else {
                NSSound.beep()
            }
        default:
            if let sound = NSSound(named: NSSound.Name(rawValue)) {
                sound.play()
            } else {
                NSSound.beep()
            }
        }
    }
}

/// Logical reminder category shared by system notifications and the in-app floating reminder HUD.
public enum ReminderCategory: String, Codable, Sendable, Equatable {
    case course = "class_alert"
    case calendarEvent = "calendar_event"
    case task = "task_due"
    case dailyBriefing = "daily_briefing"
    case focusComplete = "focus_complete"
    case diagnostic = "diagnostic"

    public var badgeText: String {
        switch self {
        case .course: return "课程提醒"
        case .calendarEvent: return "日程提醒"
        case .task: return "待办截止"
        case .dailyBriefing: return "今日概览"
        case .focusComplete: return "专注完成"
        case .diagnostic: return "提醒预览"
        }
    }

    public var systemImage: String {
        switch self {
        case .course: return "book.closed.fill"
        case .calendarEvent: return "calendar.badge.clock"
        case .task: return "checklist"
        case .dailyBriefing: return "sun.max.fill"
        case .focusComplete: return "checkmark.seal.fill"
        case .diagnostic: return "bell.badge.fill"
        }
    }

    public var defaultTargetTab: String {
        switch self {
        case .course: return "timetable"
        case .calendarEvent: return "timetable"
        case .task: return "study"
        case .dailyBriefing: return "schedule"
        case .focusComplete: return "study"
        case .diagnostic: return "timetable"
        }
    }

    public var defaultAccentHex: String {
        switch self {
        case .course: return "#4F46E5"
        case .calendarEvent: return "#FF5A5F"
        case .task: return "#F59E0B"
        case .dailyBriefing: return "#0EA5E9"
        case .focusComplete: return "#10B981"
        case .diagnostic: return "#10B981"
        }
    }
}

/// Unified scheduled reminder item used by both `UNUserNotificationCenter` and the floating reminder HUD.
public struct ScheduledReminder: Identifiable, Equatable, Sendable {
    public let id: String
    public let category: ReminderCategory
    public let title: String
    public let subtitle: String?
    public let body: String
    public let fireDate: Date
    public let eventStartDate: Date?
    public let startTimeText: String?
    public let location: String?
    public let colorHex: String
    public let targetTab: String
    public let sourceId: String?
    public let isStartAlert: Bool
    public let allowsSnooze: Bool

    public init(
        id: String,
        category: ReminderCategory,
        title: String,
        subtitle: String? = nil,
        body: String,
        fireDate: Date,
        eventStartDate: Date? = nil,
        startTimeText: String? = nil,
        location: String? = nil,
        colorHex: String? = nil,
        targetTab: String? = nil,
        sourceId: String? = nil,
        isStartAlert: Bool = false,
        allowsSnooze: Bool = true
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.fireDate = fireDate
        self.eventStartDate = eventStartDate
        self.startTimeText = startTimeText
        self.location = location
        self.colorHex = colorHex ?? category.defaultAccentHex
        self.targetTab = targetTab ?? category.defaultTargetTab
        self.sourceId = sourceId
        self.isStartAlert = isStartAlert
        self.allowsSnooze = allowsSnooze
    }

    /// Creates a snoozed copy firing `minutes` after `now`.
    public func snoozed(byMinutes minutes: Int, from now: Date = Date()) -> ScheduledReminder {
        let clamped = max(1, minutes)
        let suffix = Int(now.timeIntervalSince1970)
        return ScheduledReminder(
            id: "\(id)_snooze_\(clamped)m_\(suffix)",
            category: category,
            title: title,
            subtitle: subtitle,
            body: body,
            fireDate: now.addingTimeInterval(Double(clamped * 60)),
            eventStartDate: eventStartDate,
            startTimeText: startTimeText,
            location: location,
            colorHex: colorHex,
            targetTab: targetTab,
            sourceId: sourceId,
            isStartAlert: isStartAlert,
            allowsSnooze: allowsSnooze
        )
    }
}

/// Complete notification scheduling preferences extracted from `AppSettings`.
public struct NotificationScheduleOptions: Equatable, Sendable {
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
    public var soundName: String
    public var enableTimeSensitiveAlerts: Bool
    public var enableFloatingReminderHUD: Bool

    public init(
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
        soundName: String = "Glass",
        enableTimeSensitiveAlerts: Bool = true,
        enableFloatingReminderHUD: Bool = true
    ) {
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
        self.soundName = soundName
        self.enableTimeSensitiveAlerts = enableTimeSensitiveAlerts
        self.enableFloatingReminderHUD = enableFloatingReminderHUD
    }

    public init(settings: AppSettings) {
        self.init(
            enableClassAlerts: settings.enableClassAlerts,
            classAlertMinutes: settings.classAlertMinutes,
            enableClassStartAlert: settings.enableClassStartAlert,
            enableCalendarAlerts: settings.enableCalendarAlerts,
            defaultCalendarAlertMinutes: settings.defaultCalendarAlertMinutes,
            allDayAlertHour: settings.allDayAlertHour,
            allDayAlertMinute: settings.allDayAlertMinute,
            enableTaskDueAlerts: settings.enableTaskDueAlerts,
            taskAlertMinutes: settings.taskAlertMinutes,
            enableDailyBriefing: settings.enableDailyBriefing,
            dailyBriefingHour: settings.dailyBriefingHour,
            dailyBriefingMinute: settings.dailyBriefingMinute,
            soundName: settings.notificationSoundName,
            enableTimeSensitiveAlerts: settings.enableTimeSensitiveAlerts,
            enableFloatingReminderHUD: settings.enableFloatingReminderHUD
        )
    }
}

/// Callback actions emitted when the user interacts with a system notification or floating HUD.
public enum ReminderInteraction: Sendable, Equatable {
    case open(targetTab: String, sourceId: String?, reminderId: String?, eventDate: String?)
    case snooze(reminder: ScheduledReminder, minutes: Int)
}
