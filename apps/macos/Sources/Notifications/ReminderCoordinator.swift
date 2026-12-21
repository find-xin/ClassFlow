import Foundation
import AppKit

/// App-lifetime coordinator that drives the in-app floating reminder HUD, handles wake/day-change
/// refreshes even when the main window is closed, and manages deduplicated snoozes.
@MainActor
public final class ReminderCoordinator {
    private let hudPresenter: any ReminderHUDPresenting
    private var scheduledReminders: [ScheduledReminder] = []
    private var snoozedReminders: [ScheduledReminder] = []
    private var firedIds: [String: Date] = [:]
    private var currentOptions: NotificationScheduleOptions = NotificationScheduleOptions()

    private nonisolated(unsafe) var precisionTimerTask: Task<Void, Never>?
    private nonisolated(unsafe) var periodicRefreshTask: Task<Void, Never>?
    private nonisolated(unsafe) var menuBarTickTask: Task<Void, Never>?
    private nonisolated(unsafe) var workspaceObservers: [NSObjectProtocol] = []
    private nonisolated(unsafe) var defaultCenterObservers: [NSObjectProtocol] = []
    private var isDisplayAwake: Bool = true
    private var lastWakeHandledAt: Date? = nil

    var hasActivePrecisionTimer: Bool { precisionTimerTask != nil }

    public var onOpenReminder: ((ScheduledReminder) -> Void)?
    public var onSnoozeReminder: ((ScheduledReminder, Int) -> Void)?
    public var onRefreshRequested: (() async -> Void)?
    /// Called on wake/day rollover. When set, `.NSCalendarDayChanged` delegates day rollover
    /// (including notification refresh) solely to this callback to avoid duplicate rebuilds.
    public var onDayChanged: (() -> Void)?
    public var onMenuBarTick: (() -> Void)?
    /// Returns the desired adaptive sleep duration (seconds) before the next menu bar countdown tick.
    public var nextMenuBarSleepSeconds: ((Date) -> TimeInterval?)?
    /// Returns remaining seconds when an unpaused countdown focus session is running so display sleep still completes it on time.
    public var activeFocusRemainingSeconds: ((Date) -> TimeInterval?)?

    /// Late-fire grace window after Mac wakes from sleep so recent reminders aren't dropped,
    /// while stale reminders older than 5 minutes won't spam the user.
    public let wakeGraceWindowSeconds: TimeInterval = 300

    public init(hudPresenter: any ReminderHUDPresenting = FloatingReminderHUDController.shared) {
        self.hudPresenter = hudPresenter
    }

    deinit {
        precisionTimerTask?.cancel()
        periodicRefreshTask?.cancel()
        menuBarTickTask?.cancel()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        for observer in defaultCenterObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public var pendingHUDReminders: [ScheduledReminder] {
        mergedUpcoming()
    }

    /// Starts app-level observers (wake from sleep, day change, 30-minute rolling refresh).
    public func startLifecycleMonitoring() {
        guard periodicRefreshTask == nil else { return }

        periodicRefreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(14400), tolerance: .seconds(600))
                guard !Task.isCancelled else { break }
                await self?.onRefreshRequested?()
            }
        }

        startMenuBarLoop()

        guard Bundle.main.bundleIdentifier != nil else { return }

        let wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let now = Date()
                if self.lastWakeHandledAt.map({ now.timeIntervalSince($0) >= 1.0 }) ?? true {
                    self.lastWakeHandledAt = now
                    if let onMenuBarTick = self.onMenuBarTick {
                        onMenuBarTick()
                    } else {
                        self.onDayChanged?()
                    }
                    self.pollDue(now: now)
                }
                await self.onRefreshRequested?()
            }
        }

        let dayObserver = NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if let onDayChanged = self.onDayChanged {
                    onDayChanged()
                } else {
                    self.onMenuBarTick?()
                    await self.onRefreshRequested?()
                }
            }
        }

        workspaceObservers = [wakeObserver]
        defaultCenterObservers = [dayObserver]
    }

    public func stop() {
        precisionTimerTask?.cancel()
        precisionTimerTask = nil
        periodicRefreshTask?.cancel()
        periodicRefreshTask = nil
        menuBarTickTask?.cancel()
        menuBarTickTask = nil
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        for observer in defaultCenterObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        defaultCenterObservers.removeAll()
        hudPresenter.dismissAll()
    }

    /// Updates the planned reminders snapshot and arms the precision HUD timer.
    public func updateSchedule(
        reminders: [ScheduledReminder],
        options: NotificationScheduleOptions,
        now: Date = Date()
    ) {
        currentOptions = options
        scheduledReminders = reminders
        pruneOldFiredIds(now: now)
        snoozedReminders.removeAll { now.timeIntervalSince($0.fireDate) > wakeGraceWindowSeconds || firedIds[Self.fireKey(for: $0)] != nil }
        armPrecisionTimer(now: now)
    }

    /// Registers a snoozed reminder for the in-app HUD and re-arms the precision timer.
    public func enqueueSnooze(_ snoozed: ScheduledReminder, options: NotificationScheduleOptions, now: Date = Date()) {
        currentOptions = options
        snoozedReminders.removeAll { $0.id == snoozed.id }
        snoozedReminders.append(snoozed)
        armPrecisionTimer(now: now)
    }

    /// Cancels all pending HUD reminders and closes any currently displayed cards.
    public func cancelAll() {
        scheduledReminders.removeAll()
        snoozedReminders.removeAll()
        precisionTimerTask?.cancel()
        precisionTimerTask = nil
        hudPresenter.dismissAll()
    }

    /// Pauses the 1Hz menu bar ticker and precision HUD timer while the display is asleep/locked,
    /// while preserving a single wakeup for an active focus session.
    public func setDisplayAwake(_ awake: Bool) {
        guard isDisplayAwake != awake else { return }
        isDisplayAwake = awake
        if !awake {
            precisionTimerTask?.cancel()
            precisionTimerTask = nil
            restartMenuBarTicker()
        } else {
            let now = Date()
            lastWakeHandledAt = now
            onMenuBarTick?()
            pollDue(now: now)
            armPrecisionTimer(now: now)
            restartMenuBarTicker()
        }
    }

    /// Restarts the menu bar ticker immediately (e.g. when starting or stopping a focus session)
    /// so cadence switches between 1s live focus mode and low-power idle sleep without delay.
    public func restartMenuBarTicker() {
        guard periodicRefreshTask != nil else { return }
        menuBarTickTask?.cancel()
        menuBarTickTask = nil
        startMenuBarLoop()
    }

    private func startMenuBarLoop() {
        if !isDisplayAwake {
            guard let remaining = activeFocusRemainingSeconds?(Date()), remaining > 0 else { return }
            let clamped = max(0.5, min(21600.0, remaining))
            menuBarTickTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(clamped), tolerance: .seconds(min(2.0, clamped * 0.05)))
                guard let self, !Task.isCancelled, !self.isDisplayAwake else { return }
                self.onMenuBarTick?()
            }
            return
        }
        menuBarTickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.isDisplayAwake, let sleepDuration = self.nextMenuBarSleepSeconds?(Date()) else {
                    break
                }
                let clamped = max(1.0, min(21600.0, sleepDuration))
                let tolerance = clamped >= 300 ? min(300.0, clamped * 0.05) : (clamped >= 55 ? 2.0 : (clamped <= 2.0 ? 0.1 : 0.5))
                try? await Task.sleep(for: .seconds(clamped), tolerance: .seconds(tolerance))
                guard !Task.isCancelled, self.isDisplayAwake else { break }
                self.onMenuBarTick?()
            }
        }
    }

    /// Presents a one-off reminder card immediately (e.g. Pomodoro completion alert).
    public func presentImmediate(_ reminder: ScheduledReminder, soundName: String) {
        presentSingle(reminder, soundName: soundName)
    }

    /// Immediately presents a sample reminder card so users can preview both visual HUD and sound.
    public func previewHUD(soundName: String) {
        let now = Date()
        let sample = ScheduledReminder(
            id: "classflow_hud_preview_\(UUID().uuidString)",
            category: .diagnostic,
            title: "高等数学（提醒浮窗预览）",
            subtitle: "还有 15 分钟 · 教室：三教 201",
            body: "课程与日程临近时，此悬浮卡片会在屏幕右上角提醒，支持一键稍后提醒且不抢占当前输入焦点。",
            fireDate: now,
            eventStartDate: now.addingTimeInterval(15 * 60),
            startTimeText: Self.formatClock(now.addingTimeInterval(15 * 60)),
            location: "三教 201",
            colorHex: "#4F46E5",
            targetTab: "timetable",
            sourceId: nil,
            isStartAlert: false,
            allowsSnooze: true
        )
        presentSingle(sample, soundName: soundName)
    }

    /// Evaluates due reminders at `now`, firing each eligible reminder at most once.
    @discardableResult
    public func pollDue(now: Date = Date()) -> [ScheduledReminder] {
        guard currentOptions.enableFloatingReminderHUD else {
            pruneOldFiredIds(now: now)
            return []
        }

        let candidates = mergedUpcoming()
        var triggered: [ScheduledReminder] = []

        for item in candidates {
            let key = Self.fireKey(for: item)
            guard firedIds[key] == nil else { continue }
            let elapsed = now.timeIntervalSince(item.fireDate)
            if elapsed >= 0 && elapsed <= wakeGraceWindowSeconds {
                firedIds[key] = now
                triggered.append(item)
                presentSingle(item, soundName: currentOptions.soundName)
            } else if elapsed > wakeGraceWindowSeconds {
                // Expired beyond grace window: mark consumed so it won't linger.
                firedIds[key] = now
            }
        }

        snoozedReminders.removeAll { firedIds[Self.fireKey(for: $0)] != nil }
        pruneOldFiredIds(now: now)
        armPrecisionTimer(now: now)
        return triggered
    }

    private func presentSingle(_ reminder: ScheduledReminder, soundName: String) {
        let sound = ReminderSoundOption.resolved(from: soundName)
        hudPresenter.present(
            reminder: reminder,
            soundOption: sound,
            onOpen: { [weak self] in
                self?.onOpenReminder?(reminder)
            },
            onSnooze: { [weak self] minutes in
                self?.onSnoozeReminder?(reminder, minutes)
            },
            onDismiss: {}
        )
    }

    private func mergedUpcoming() -> [ScheduledReminder] {
        (scheduledReminders + snoozedReminders)
            .filter { firedIds[Self.fireKey(for: $0)] == nil }
            .sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
    }

    /// Combines reminder ID with its scheduled fire timestamp so rescheduling an item later
    /// the same day is not suppressed by an earlier fire.
    private static func fireKey(for item: ScheduledReminder) -> String {
        "\(item.id)_\(Int(item.fireDate.timeIntervalSince1970))"
    }

    /// Pure adaptive timer interval calculation minimizing CPU wakeups overnight while remaining
    /// sub-second accurate in the final minute before a reminder fires.
    public static func adaptiveSleepInterval(forDelaySeconds delay: TimeInterval) -> (duration: TimeInterval, tolerance: TimeInterval) {
        if delay <= 0 {
            return (0.25, 0.05)
        }
        if delay <= 90 {
            return (max(0.5, delay + 0.15), 0.2)
        }
        // Sleep in coarse coalesced chunks up to 30m until 60s before fireDate.
        let chunk = min(1800.0, max(30.0, delay - 60.0))
        return (chunk, min(15.0, chunk * 0.05))
    }

    private func armPrecisionTimer(now: Date) {
        precisionTimerTask?.cancel()
        precisionTimerTask = nil
        guard isDisplayAwake else { return }
        guard currentOptions.enableFloatingReminderHUD else { return }

        let upcoming = mergedUpcoming()
        guard let next = upcoming.first else { return }

        let delay = next.fireDate.timeIntervalSince(now)
        let plan = Self.adaptiveSleepInterval(forDelaySeconds: delay)

        precisionTimerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(plan.duration), tolerance: .seconds(plan.tolerance))
            guard !Task.isCancelled else { return }
            self?.pollDue(now: Date())
        }
    }

    private func pruneOldFiredIds(now: Date) {
        let cutoff = now.addingTimeInterval(-86_400)
        firedIds = firedIds.filter { $0.value > cutoff }
    }

    private static let clockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .autoupdatingCurrent
        df.dateFormat = "HH:mm"
        return df
    }()

    private static func formatClock(_ date: Date) -> String {
        clockFormatter.string(from: date)
    }
}
