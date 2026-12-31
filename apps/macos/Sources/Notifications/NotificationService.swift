import Foundation
import AppKit
import UserNotifications
import ClassFlowCore

public struct NotificationRuntimeStatus: Codable, Sendable {
    public var authorization: Int
    public var pendingCount: Int
    public var calendarAlertCount: Int
    public var nextCalendarAlerts: [String]
    public var plannedCalendarAlertCount: Int?
    public var acceptedCalendarAlertCount: Int?
    public var alertStyle: Int?
    public var soundSetting: Int?
    public var alertSetting: Int?
    public var timeSensitiveSetting: Int?
    public var courseAlertCount: Int?
    public var taskAlertCount: Int?
    public var briefingCount: Int?
    public var nextAlertsSummary: [String]?

    public init(
        authorization: Int,
        pendingCount: Int,
        calendarAlertCount: Int,
        nextCalendarAlerts: [String],
        plannedCalendarAlertCount: Int? = nil,
        acceptedCalendarAlertCount: Int? = nil,
        alertStyle: Int? = nil,
        soundSetting: Int? = nil,
        alertSetting: Int? = nil,
        timeSensitiveSetting: Int? = nil,
        courseAlertCount: Int? = nil,
        taskAlertCount: Int? = nil,
        briefingCount: Int? = nil,
        nextAlertsSummary: [String]? = nil
    ) {
        self.authorization = authorization
        self.pendingCount = pendingCount
        self.calendarAlertCount = calendarAlertCount
        self.nextCalendarAlerts = nextCalendarAlerts
        self.plannedCalendarAlertCount = plannedCalendarAlertCount
        self.acceptedCalendarAlertCount = acceptedCalendarAlertCount
        self.alertStyle = alertStyle
        self.soundSetting = soundSetting
        self.alertSetting = alertSetting
        self.timeSensitiveSetting = timeSensitiveSetting
        self.courseAlertCount = courseAlertCount
        self.taskAlertCount = taskAlertCount
        self.briefingCount = briefingCount
        self.nextAlertsSummary = nextAlertsSummary
    }
}

/// Protocol abstraction for system notification providers.
public protocol NotificationServiceProtocol: Sendable {
    func configureDelegate(onInteraction: @escaping @Sendable (ReminderInteraction) -> Void)
    func checkAccess() async -> Bool
    func requestAccess() async throws -> Bool
    func schedulePreClassAlerts(occurrences: [TimelineItem], offsetMinutes: Int) async
    func scheduleDailyBriefing(todayOccurrences: [TimelineItem], hour: Int, minute: Int) async
    func scheduleCalendarAlerts(events: [CalendarEvent], semesters: [Semester], exceptions: [ScheduleException]) async
    @discardableResult
    func scheduleReminders(_ reminders: [ScheduledReminder], options: NotificationScheduleOptions, plannedCalendarCount: Int, sourceCalendarEvents: [CalendarEvent]) async -> Bool
    func scheduleSnooze(_ reminder: ScheduledReminder, options: NotificationScheduleOptions) async
    func authorizationStatusRaw() async -> Int
    func cancelClassAlerts() async
    func cancelNotifications(withIdentifiers ids: [String]) async
    func upsertFocusCompletionNotification(_ reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) async
    func cancelAll() async
    func deliverImmediateReminder(_ reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) async -> Bool
    func sendDiagnosticAlert() async -> Bool
    func sendDiagnosticAlert(soundName: String, timeSensitive: Bool) async -> Bool
    func diagnosticStatus() async -> NotificationRuntimeStatus?
    func clearDeliveredAlerts() async
}

public extension NotificationServiceProtocol {
    func configureDelegate(onInteraction: @escaping @Sendable (ReminderInteraction) -> Void) {}
    func scheduleReminders(_ reminders: [ScheduledReminder], options: NotificationScheduleOptions, plannedCalendarCount: Int, sourceCalendarEvents: [CalendarEvent]) async -> Bool { false }
    func scheduleSnooze(_ reminder: ScheduledReminder, options: NotificationScheduleOptions) async {}
    func authorizationStatusRaw() async -> Int { UNAuthorizationStatus.notDetermined.rawValue }
    func cancelNotifications(withIdentifiers ids: [String]) async {}
    func upsertFocusCompletionNotification(_ reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) async {}
    func deliverImmediateReminder(_ reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) async -> Bool { false }
    func sendDiagnosticAlert() async -> Bool { false }
    func sendDiagnosticAlert(soundName: String, timeSensitive: Bool) async -> Bool {
        await sendDiagnosticAlert()
    }
    func diagnosticStatus() async -> NotificationRuntimeStatus? { nil }
    func clearDeliveredAlerts() async {}
}

/// Native macOS service managing local scheduled notifications, foreground presentation,
/// actionable snooze/open buttons, custom sounds, and time-sensitive alerts.
public final class NotificationService: NSObject, @unchecked Sendable, NotificationServiceProtocol, UNUserNotificationCenterDelegate {
    public static let reminderCategoryIdentifier = "CLASSFLOW_REMINDER_ACTIONABLE"
    public static let snooze5ActionIdentifier = "CLASSFLOW_ACTION_SNOOZE_5"
    public static let snooze10ActionIdentifier = "CLASSFLOW_ACTION_SNOOZE_10"
    public static let openActionIdentifier = "CLASSFLOW_ACTION_OPEN"

    private var center: UNUserNotificationCenter? {
        // UNUserNotificationCenter requires an active CFBundleIdentifier; return nil in test runners/CLI
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        return UNUserNotificationCenter.current()
    }

    private let stateLock = NSLock()
    private var lastCalendarPlan: (planned: Int, accepted: Int)?
    private var interactionHandler: (@Sendable (ReminderInteraction) -> Void)?
    private var currentSoundName: String = "Glass"
    private var currentHUDEnabled: Bool = true
    private var delegateConfigured: Bool = false

    public override init() {
        super.init()
    }

    /// Registers `UNUserNotificationCenterDelegate` and actionable categories (Snooze / Open) once per app launch.
    public func configureDelegate(onInteraction: @escaping @Sendable (ReminderInteraction) -> Void) {
        stateLock.withLock {
            self.interactionHandler = onInteraction
        }
        guard let center else { return }
        let shouldInstall = stateLock.withLock { () -> Bool in
            if delegateConfigured { return false }
            delegateConfigured = true
            return true
        }
        guard shouldInstall else { return }

        center.delegate = self

        let snooze5 = UNNotificationAction(
            identifier: Self.snooze5ActionIdentifier,
            title: "稍后 5 分钟",
            options: []
        )
        let snooze10 = UNNotificationAction(
            identifier: Self.snooze10ActionIdentifier,
            title: "稍后 10 分钟",
            options: []
        )
        let openApp = UNNotificationAction(
            identifier: Self.openActionIdentifier,
            title: "打开 ClassFlow",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: Self.reminderCategoryIdentifier,
            actions: [snooze5, snooze10, openApp],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        center.setNotificationCategories([category])
    }

    /// Checks whether notification permission has been granted.
    public func checkAccess() async -> Bool {
        guard let center = center else { return false }
        let settings = await center.notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    /// Requests notification permissions (alert, sound, badge).
    public func requestAccess() async throws -> Bool {
        guard let center = center else { return false }
        return try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Returns the raw `UNAuthorizationStatus` integer (0=notDetermined, 1=denied, 2=authorized, 3=provisional).
    public func authorizationStatusRaw() async -> Int {
        guard let center else { return UNAuthorizationStatus.notDetermined.rawValue }
        return await center.notificationSettings().authorizationStatus.rawValue
    }

    /// Schedules unified reminders (courses, calendar events, tasks, daily briefings) within macOS's 64-request budget.
    @discardableResult
    public func scheduleReminders(
        _ reminders: [ScheduledReminder],
        options: NotificationScheduleOptions,
        plannedCalendarCount: Int,
        sourceCalendarEvents: [CalendarEvent]
    ) async -> Bool {
        stateLock.withLock {
            self.currentSoundName = options.soundName
            self.currentHUDEnabled = options.enableFloatingReminderHUD
        }

        guard let center else { return false }
        guard await checkAccess() else {
            stateLock.withLock { lastCalendarPlan = (plannedCalendarCount, 0) }
            return false
        }

        // Preserve any active user-initiated snooze notifications while replacing scheduled snapshots.
        let pending = await center.pendingNotificationRequests()
        let replaceable = pending
            .filter { !$0.identifier.contains("_snooze_") }
            .map(\.identifier)
        if !replaceable.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: replaceable)
            await waitForRemoval(replaceable, center: center)
        }

        let preservedSnoozeCount = pending.count - replaceable.count
        let budget = max(0, 63 - preservedSnoozeCount)

        // Prioritize soonest actionable alerts (courses/events/tasks) while reserving up to 7 slots for daily briefings.
        let briefings = reminders
            .filter { $0.category == .dailyBriefing }
            .sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
            .prefix(7)
        let alertBudget = max(0, budget - briefings.count)
        let prioritizedAlerts = reminders
            .filter { $0.category != .dailyBriefing }
            .sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
            .prefix(alertBudget)

        let selected = Array(prioritizedAlerts) + Array(briefings)
        var acceptedCalendar = 0
        let soundName = options.soundName
        let timeSensitive = options.enableTimeSensitiveAlerts
        let maxConcurrency = 8

        await withTaskGroup(of: Bool.self) { group in
            var nextIndex = 0
            func enqueue(_ reminder: ScheduledReminder) {
                let request = makeRequest(for: reminder, soundName: soundName, timeSensitive: timeSensitive)
                let isCalendar = reminder.category == .calendarEvent
                let reminderId = reminder.id
                group.addTask {
                    do {
                        try await UNUserNotificationCenter.current().add(request)
                        return isCalendar
                    } catch {
                        NSLog("[NotificationService] Failed to schedule reminder %@ (%@)", reminderId, String(describing: type(of: error)))
                        return false
                    }
                }
            }
            while nextIndex < min(maxConcurrency, selected.count) {
                enqueue(selected[nextIndex])
                nextIndex += 1
            }
            for await addedCalendar in group {
                if addedCalendar {
                    acceptedCalendar += 1
                }
                if nextIndex < selected.count {
                    enqueue(selected[nextIndex])
                    nextIndex += 1
                }
            }
        }

        stateLock.withLock {
            lastCalendarPlan = (plannedCalendarCount, acceptedCalendar)
        }
        return true
    }

    /// Schedules a one-off snoozed reminder notification.
    public func scheduleSnooze(_ reminder: ScheduledReminder, options: NotificationScheduleOptions) async {
        guard let center, await checkAccess() else { return }
        let request = makeRequest(for: reminder, soundName: options.soundName, timeSensitive: options.enableTimeSensitiveAlerts)
        do {
            try await center.add(request)
        } catch {
            NSLog("[NotificationService] Failed to schedule snooze %@ (%@)", reminder.id, String(describing: type(of: error)))
        }
    }

    /// Legacy compatibility: schedules pre-class reminders using POSIX date parsing.
    public func schedulePreClassAlerts(occurrences: [TimelineItem], offsetMinutes: Int) async {
        guard offsetMinutes > 0, let center = center else {
            await cancelClassAlerts()
            return
        }
        guard await checkAccess() else { return }
        await cancelClassAlerts()

        let soundName = stateLock.withLock { currentSoundName }
        let plans = CourseNotificationPlan.alerts(
            occurrences: occurrences,
            offsetMinutes: offsetMinutes,
            includeStartAlert: false,
            limit: 27
        )
        for plan in plans {
            let request = makeRequest(for: plan, soundName: soundName, timeSensitive: true)
            do {
                try await center.add(request)
            } catch {
                print("[NotificationService] Failed to schedule alert for \(plan.title): \(error)")
            }
        }
    }

    /// Legacy compatibility: schedules calendar event reminders.
    public func scheduleCalendarAlerts(events: [CalendarEvent], semesters: [Semester], exceptions: [ScheduleException]) async {
        guard let center else { return }
        let pending = await center.pendingNotificationRequests()
        let obsolete = pending.filter { $0.identifier.hasPrefix("classflow_event_") && !$0.identifier.contains("_snooze_") }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: obsolete)
        await waitForRemoval(obsolete, center: center)
        guard await checkAccess() else { return }

        let soundName = stateLock.withLock { currentSoundName }
        let plans = CalendarAlertPlan.make(events: events, semesters: semesters, exceptions: exceptions, limit: 27)
        var accepted = 0
        for plan in plans {
            let request = makeRequest(for: plan.toScheduledReminder(), soundName: soundName, timeSensitive: true)
            do {
                try await center.add(request)
                accepted += 1
            } catch {
                NSLog("[NotificationService] Calendar reminder scheduling failed (%@)", String(describing: type(of: error)))
            }
        }
        stateLock.withLock { lastCalendarPlan = (plans.count, accepted) }
    }

    /// Legacy compatibility: schedules daily morning briefing notifications.
    public func scheduleDailyBriefing(todayOccurrences: [TimelineItem], hour: Int, minute: Int) async {
        guard let center = center else { return }
        guard await checkAccess() else { return }

        let pending = await center.pendingNotificationRequests()
        let briefingIds = pending.filter { $0.identifier.hasPrefix("classflow_daily_briefing") }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: briefingIds)
        await waitForRemoval(briefingIds, center: center)

        let soundName = stateLock.withLock { currentSoundName }
        let plans = CourseNotificationPlan.unifiedBriefings(
            courseOccurrences: todayOccurrences,
            events: [],
            tasks: [],
            semesters: [],
            exceptions: [],
            hour: hour,
            minute: minute
        )
        for plan in plans {
            let request = makeRequest(for: plan, soundName: soundName, timeSensitive: false)
            do {
                try await center.add(request)
            } catch {
                print("[NotificationService] Failed to schedule daily briefing: \(error)")
            }
        }
    }

    /// Cancels all scheduled pre-class alerts.
    public func cancelClassAlerts() async {
        guard let center = center else { return }
        let pending = await center.pendingNotificationRequests()
        let alertIds = pending.filter { $0.identifier.hasPrefix("classflow_alert_") }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: alertIds)
        await waitForRemoval(alertIds, center: center)
    }

    /// Cancels specific pending or already-delivered notifications by identifier.
    public func cancelNotifications(withIdentifiers ids: [String]) async {
        guard let center, !ids.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// Targets only the active focus completion fallback notification without wiping/rescheduling
    /// the entire class/event reminder queue.
    public func upsertFocusCompletionNotification(
        _ reminder: ScheduledReminder,
        soundName: String,
        timeSensitive: Bool
    ) async {
        guard let center, await checkAccess() else { return }
        center.removePendingNotificationRequests(withIdentifiers: [reminder.id])
        await waitForRemoval([reminder.id], center: center)
        let request = makeRequest(for: reminder, soundName: soundName, timeSensitive: timeSensitive)
        do {
            try await center.add(request)
        } catch {
            NSLog("[NotificationService] Failed to upsert focus completion %@ (%@)", reminder.id, String(describing: type(of: error)))
        }
    }

    /// Cancels all pending notifications (including snoozes and legacy repeating requests).
    public func cancelAll() async {
        guard let center = center else { return }
        center.removeAllPendingNotificationRequests()
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(50))
            if await center.pendingNotificationRequests().isEmpty { return }
        }
    }

    /// Unique request identifier so a later fallback-notification cancel cannot remove an
    /// already-delivered immediate alert that shares the logical focus completion ID.
    static func immediateDeliveryIdentifier(for baseId: String, now: Date = Date()) -> String {
        "\(baseId)_immediate_\(Int(now.timeIntervalSince1970 * 1000))"
    }

    /// Delivers a one-off reminder immediately via UNUserNotificationCenter (returns true when enqueued).
    public func deliverImmediateReminder(_ reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) async -> Bool {
        guard let center, await checkAccess() else { return false }
        let content = makeContent(for: reminder, soundName: soundName, timeSensitive: timeSensitive)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.immediateDeliveryIdentifier(for: reminder.id),
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(request)
            return true
        } catch {
            NSLog("[NotificationService] Failed to deliver immediate reminder %@ (%@)", reminder.id, String(describing: type(of: error)))
            return false
        }
    }

    /// Sends a real audible diagnostic notification without modifying user data.
    public func sendDiagnosticAlert() async -> Bool {
        let soundName = stateLock.withLock { currentSoundName }
        return await sendDiagnosticAlert(soundName: soundName, timeSensitive: true)
    }

    /// Sends a diagnostic notification using the user's configured sound and time-sensitive level.
    public func sendDiagnosticAlert(soundName: String, timeSensitive: Bool) async -> Bool {
        guard let center, await checkAccess() else { return false }
        let id = "classflow_diagnostic_" + UUID().uuidString
        let soundOption = ReminderSoundOption.resolved(from: soundName)

        let content = UNMutableNotificationContent()
        content.title = "ClassFlow 通知测试"
        content.subtitle = "提示音：\(soundOption.displayName)"
        content.body = "如果你看到此弹窗并听到提示音，说明系统通知已正常工作。"
        content.sound = soundOption.unNotificationSound
        content.categoryIdentifier = Self.reminderCategoryIdentifier
        if timeSensitive {
            content.interruptionLevel = .timeSensitive
        }
        content.userInfo = [
            "type": ReminderCategory.diagnostic.rawValue,
            "targetTab": "timetable"
        ]

        do {
            try await center.add(UNNotificationRequest(
                identifier: id,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            ))
            try await Task.sleep(for: .seconds(4))
            let delivered = await center.deliveredNotifications().contains { $0.request.identifier == id }
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return delivered
        } catch {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return false
        }
    }

    private func makeContent(for reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        if let subtitle = reminder.subtitle, !subtitle.isEmpty {
            content.subtitle = subtitle
        }
        content.body = reminder.body
        content.sound = ReminderSoundOption.resolved(from: soundName).unNotificationSound
        if reminder.allowsSnooze {
            content.categoryIdentifier = Self.reminderCategoryIdentifier
        }
        if timeSensitive && reminder.category != .dailyBriefing {
            content.interruptionLevel = .timeSensitive
        } else {
            content.interruptionLevel = .active
        }
        let anchorDate = reminder.eventStartDate ?? reminder.fireDate
        let dateComps = Calendar.current.dateComponents([.year, .month, .day], from: anchorDate)
        let eventDateStr = String(
            format: "%04d-%02d-%02d",
            dateComps.year ?? 1970,
            dateComps.month ?? 1,
            dateComps.day ?? 1
        )
        content.userInfo = [
            "type": reminder.category.rawValue,
            "reminderId": reminder.id,
            "title": reminder.title,
            "subtitle": reminder.subtitle ?? "",
            "body": reminder.body,
            "location": reminder.location ?? "",
            "startTimeText": reminder.startTimeText ?? "",
            "eventDate": eventDateStr,
            "colorHex": reminder.colorHex,
            "targetTab": reminder.targetTab,
            "sourceId": reminder.sourceId ?? ""
        ]
        return content
    }

    private func makeRequest(for reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) -> UNNotificationRequest {
        let content = makeContent(for: reminder, soundName: soundName, timeSensitive: timeSensitive)
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: reminder.fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger)
    }

    private func waitForRemoval(_ ids: [String], center: UNUserNotificationCenter) async {
        let removed = Set(ids)
        guard !removed.isEmpty else { return }
        for _ in 0..<20 {
            if await center.pendingNotificationRequests().allSatisfy({ !removed.contains($0.identifier) }) { return }
            try? await Task.sleep(for: .milliseconds(25))
        }
    }

    public func diagnosticStatus() async -> NotificationRuntimeStatus? {
        guard let center else { return nil }
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        let courses = pending.filter { $0.identifier.hasPrefix("classflow_alert_") }
        let events = pending.filter { $0.identifier.hasPrefix("classflow_event_") }
        let tasks = pending.filter { $0.identifier.hasPrefix("classflow_task_") }
        let briefings = pending.filter { $0.identifier.hasPrefix("classflow_daily_briefing") }

        let eventDates = events.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.sorted()

        let upcomingSummary = pending
            .compactMap { req -> (Date, String)? in
                guard let fire = (req.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() else { return nil }
                return (fire, "\(SharedFormatters.formatMonthDayClock(fire)) · \(req.content.title)")
            }
            .sorted { $0.0 < $1.0 }
            .prefix(5)
            .map(\.1)

        let lastPlan = stateLock.withLock { lastCalendarPlan }
        return NotificationRuntimeStatus(
            authorization: settings.authorizationStatus.rawValue,
            pendingCount: pending.count,
            calendarAlertCount: events.count,
            nextCalendarAlerts: eventDates.prefix(5).map { SharedFormatters.iso8601String(from: $0) },
            plannedCalendarAlertCount: lastPlan?.planned,
            acceptedCalendarAlertCount: lastPlan?.accepted,
            alertStyle: settings.alertStyle.rawValue,
            soundSetting: settings.soundSetting.rawValue,
            alertSetting: settings.alertSetting.rawValue,
            timeSensitiveSetting: settings.timeSensitiveSetting.rawValue,
            courseAlertCount: courses.count,
            taskAlertCount: tasks.count,
            briefingCount: briefings.count,
            nextAlertsSummary: upcomingSummary
        )
    }

    public func clearDeliveredAlerts() async {
        center?.removeAllDeliveredNotifications()
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Ensures notifications STILL display banners and play sound even when ClassFlow is the active foreground app.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        let typeRaw = userInfo["type"] as? String ?? ""
        let (soundName, hudEnabled) = stateLock.withLock { (currentSoundName, currentHUDEnabled) }

        // Avoid double-chime when the floating reminder HUD is already playing the exact same alert sound
        // in-process; always play sound for diagnostic alerts or when HUD is off.
        let shouldPlaySystemSound = soundName != "none" && (!hudEnabled || typeRaw == ReminderCategory.diagnostic.rawValue)
        if shouldPlaySystemSound {
            completionHandler([.banner, .list, .sound])
        } else {
            completionHandler([.banner, .list])
        }
    }

    /// Handles clicking a notification or choosing "稍后 5 分钟 / 10 分钟 / 打开 ClassFlow".
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let handler = stateLock.withLock { interactionHandler }
        let targetTab = (userInfo["targetTab"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "timetable"
        let sourceId = (userInfo["sourceId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let reminderId = (userInfo["reminderId"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? response.notification.request.identifier
        let eventDate = (userInfo["eventDate"] as? String).flatMap { $0.isEmpty ? nil : $0 }

        switch response.actionIdentifier {
        case Self.snooze5ActionIdentifier, Self.snooze10ActionIdentifier:
            let minutes = response.actionIdentifier == Self.snooze5ActionIdentifier ? 5 : 10
            let reminder = Self.reconstructReminder(from: response.notification.request)
            handler?(.snooze(reminder: reminder, minutes: minutes))
        case UNNotificationDismissActionIdentifier:
            break
        default:
            // Default tap or explicit OPEN action brings ClassFlow to front and routes to the relevant tab.
            handler?(.open(targetTab: targetTab, sourceId: sourceId, reminderId: reminderId, eventDate: eventDate))
        }
        completionHandler()
    }

    private static func reconstructReminder(from request: UNNotificationRequest) -> ScheduledReminder {
        let info = request.content.userInfo
        let category = ReminderCategory(rawValue: info["type"] as? String ?? "") ?? .calendarEvent
        return ScheduledReminder(
            id: (info["reminderId"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? request.identifier,
            category: category,
            title: request.content.title,
            subtitle: request.content.subtitle.isEmpty ? nil : request.content.subtitle,
            body: request.content.body,
            fireDate: Date(),
            eventStartDate: nil,
            startTimeText: (info["startTimeText"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            location: (info["location"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            colorHex: (info["colorHex"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            targetTab: (info["targetTab"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            sourceId: (info["sourceId"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            isStartAlert: false,
            allowsSnooze: true
        )
    }
}

/// In-memory mock notification service for unit testing in unbundled environments.
public final class MockNotificationService: @unchecked Sendable, NotificationServiceProtocol {
    public var isAuthorized: Bool
    public var scheduledPreClassAlertsCount: Int = 0
    public var dailyBriefingScheduled: Bool = false
    public var calendarAlertInput: [CalendarEvent] = []
    public var scheduledReminders: [ScheduledReminder] = []
    public var scheduleRemindersCallCount: Int = 0
    public var lastScheduleOptions: NotificationScheduleOptions?
    public var snoozedReminders: [ScheduledReminder] = []
    public var cancelledNotificationIds: [String] = []
    public var immediateDeliveredReminders: [ScheduledReminder] = []
    public var delegateConfigured: Bool = false

    public init(isAuthorized: Bool = true) {
        self.isAuthorized = isAuthorized
    }

    public func configureDelegate(onInteraction: @escaping @Sendable (ReminderInteraction) -> Void) {
        delegateConfigured = true
    }

    public func checkAccess() async -> Bool { isAuthorized }
    public func requestAccess() async throws -> Bool { isAuthorized }

    public func schedulePreClassAlerts(occurrences: [TimelineItem], offsetMinutes: Int) async {
        scheduledPreClassAlertsCount = occurrences.filter { $0.status != .cancelled }.count
    }

    public func scheduleDailyBriefing(todayOccurrences: [TimelineItem], hour: Int, minute: Int) async {
        dailyBriefingScheduled = true
    }

    public func scheduleCalendarAlerts(events: [CalendarEvent], semesters: [Semester], exceptions: [ScheduleException]) async {
        calendarAlertInput = events
    }

    public func authorizationStatusRaw() async -> Int {
        isAuthorized ? UNAuthorizationStatus.authorized.rawValue : UNAuthorizationStatus.denied.rawValue
    }

    @discardableResult
    public func scheduleReminders(
        _ reminders: [ScheduledReminder],
        options: NotificationScheduleOptions,
        plannedCalendarCount: Int,
        sourceCalendarEvents: [CalendarEvent]
    ) async -> Bool {
        scheduleRemindersCallCount += 1
        scheduledReminders = reminders
        lastScheduleOptions = options
        calendarAlertInput = sourceCalendarEvents
        scheduledPreClassAlertsCount = reminders.filter { $0.category == .course }.count
        dailyBriefingScheduled = reminders.contains { $0.category == .dailyBriefing }
        return isAuthorized
    }

    public func scheduleSnooze(_ reminder: ScheduledReminder, options: NotificationScheduleOptions) async {
        snoozedReminders.append(reminder)
    }

    public func cancelClassAlerts() async {
        scheduledPreClassAlertsCount = 0
    }

    public func cancelNotifications(withIdentifiers ids: [String]) async {
        cancelledNotificationIds.append(contentsOf: ids)
        let idSet = Set(ids)
        scheduledReminders.removeAll { idSet.contains($0.id) }
    }

    public func upsertFocusCompletionNotification(
        _ reminder: ScheduledReminder,
        soundName: String,
        timeSensitive: Bool
    ) async {
        scheduledReminders.removeAll { $0.id == reminder.id }
        scheduledReminders.append(reminder)
    }

    public func deliverImmediateReminder(_ reminder: ScheduledReminder, soundName: String, timeSensitive: Bool) async -> Bool {
        guard isAuthorized else { return false }
        immediateDeliveredReminders.append(reminder)
        return true
    }

    public func cancelAll() async {
        scheduledPreClassAlertsCount = 0
        dailyBriefingScheduled = false
        scheduledReminders.removeAll()
    }
}
