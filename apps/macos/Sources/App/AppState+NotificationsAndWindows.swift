import Foundation
import AppKit
import UserNotifications
import ClassFlowCore

extension AppState {
    // MARK: - Calendar Synchronization (EventKit)

    public func allSemesterOccurrences(for semester: Semester) -> [TimelineItem] {
        let semesterCourses = courses.filter { $0.semesterId == semester.id }
        var allItems: [TimelineItem] = []
        let currentWeek = calculatedCurrentWeek
        for week in 1...max(1, semester.totalWeeks) {
            let weekItems = timelineEngine.generateOccurrences(
                semester: semester,
                courses: semesterCourses,
                exceptions: exceptions,
                forWeek: week,
                activeWeek: currentWeek,
                showNonCurrentWeekCourses: false
            )
            allItems.append(contentsOf: weekItems)
        }
        return allItems
    }

    public func syncToSystemCalendar() async throws -> CalendarSyncExecutionResult {
        guard let current = currentSemester else {
            throw NSError(domain: "ClassFlow", code: 400, userInfo: [NSLocalizedDescriptionKey: "未选择当前学期"])
        }

        let allOccurrences = allSemesterOccurrences(for: current)
        let options = CalendarSyncOptions(
            calendarName: settings.calendarName,
            reminderMinutes: settings.calendarReminderMinutes,
            includeTeacherAndNotes: settings.calendarIncludeNotes
        )

        let plan = calendarPlanner.generatePlan(
            occurrences: allOccurrences,
            semester: current,
            existingMappings: calendarMappings,
            options: options
        )

        let result = try await calendarService.executePlan(plan, inCalendarNamed: settings.calendarName)

        // Prune deleted mappings
        let deletedKeys = Set(plan.toDelete.map { $0.logicalKey })
        calendarMappings.removeAll(where: { deletedKeys.contains($0.logicalKey) })

        // Apply new/updated mappings (deduplicate keys safely)
        let updatedDict = Dictionary(result.newMappings.map { ($0.logicalKey, $0) }, uniquingKeysWith: { _, latest in latest })
        for i in 0..<calendarMappings.count {
            if let updated = updatedDict[calendarMappings[i].logicalKey] {
                calendarMappings[i] = updated
            }
        }
        for newMapping in result.newMappings {
            if !calendarMappings.contains(where: { $0.logicalKey == newMapping.logicalKey }) {
                calendarMappings.append(newMapping)
            }
        }

        settings.lastCalendarSyncTime = SharedFormatters.iso8601String(from: Date())
        save()
        return result
    }

    public func clearSystemCalendar() async throws -> Int {
        let count = try calendarService.clearMappedEvents(calendarMappings, inCalendarNamed: settings.calendarName)
        calendarMappings.removeAll()
        settings.lastCalendarSyncTime = nil
        save()
        return count
    }

    // MARK: - Notifications & Reminder Bridge

    func configureReminderBridge() {
        reminderCoordinator.onOpenReminder = { [weak self] reminder in
            self?.openFromReminder(reminder)
        }
        reminderCoordinator.onSnoozeReminder = { [weak self] reminder, minutes in
            Task { @MainActor [weak self] in
                await self?.snoozeReminder(reminder, minutes: minutes)
            }
        }
        reminderCoordinator.onRefreshRequested = { [weak self] in
            await self?.scheduleNotifications()
        }
        reminderCoordinator.onDayChanged = { [weak self] in
            self?.handlePotentialDayRollover()
        }
        reminderCoordinator.onMenuBarTick = { [weak self] in
            self?.handlePotentialDayRollover()
            self?.refreshMenuBarCountdown()
        }
        reminderCoordinator.activeFocusRemainingSeconds = { [weak self] now in
            guard let self,
                  let session = self.focusSession,
                  session.pausedAt == nil,
                  session.mode != .countUp else { return nil }
            let remaining = TimeInterval(session.remainingSeconds(at: now))
            return remaining > 0 ? remaining : 0.5
        }
        reminderCoordinator.nextMenuBarSleepSeconds = { [weak self] now in
            guard let self else { return nil }
            let hasUnpausedFocus = (self.focusSession != nil && self.focusSession?.pausedAt == nil)
            let focusRemaining: TimeInterval? = hasUnpausedFocus
                ? self.focusSession.flatMap { $0.mode == .countUp ? nil : TimeInterval($0.remainingSeconds(at: now)) }
                : nil
            let snapshot: MenuBarScheduleSnapshot? = (self.settings.enableMenuBarExtra && self.settings.showMenuBarCountdown && !hasUnpausedFocus)
                ? self.menuBarSnapshot(at: now)
                : nil
            return Self.computeMenuBarSleepSeconds(
                hasActiveUnpausedFocus: hasUnpausedFocus,
                enableMenuBarExtra: self.settings.enableMenuBarExtra,
                showMenuBarCountdown: self.settings.showMenuBarCountdown,
                snapshot: snapshot,
                now: now,
                focusRemainingSeconds: focusRemaining
            )
        }
        // Only register delegate eagerly outside a bundled GUI app (e.g. unit tests);
        // bundled GUI launches register inside `startReminderServices()` after AppKit finishes launching.
        if Bundle.main.bundleIdentifier == nil {
            installNotificationDelegate()
        }
    }

    func installNotificationDelegate() {
        notificationService.configureDelegate { [weak self] interaction in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch interaction {
                case .open(let targetTab, let sourceId, let reminderId, let eventDate):
                    self.openFromReminder(
                        targetTab: targetTab,
                        sourceId: sourceId,
                        reminderId: reminderId,
                        eventDateString: eventDate
                    )
                case .snooze(let reminder, let minutes):
                    await self.snoozeReminder(reminder, minutes: minutes)
                }
            }
        }
    }

    /// Pure calculation returning optimal background sleep seconds (or `nil` to stop waking entirely).
    public static func computeMenuBarSleepSeconds(
        hasActiveUnpausedFocus: Bool,
        enableMenuBarExtra: Bool,
        showMenuBarCountdown: Bool,
        snapshot: MenuBarScheduleSnapshot?,
        now: Date,
        calendar: Calendar = .current,
        focusRemainingSeconds: TimeInterval? = nil
    ) -> TimeInterval? {
        if hasActiveUnpausedFocus {
            if enableMenuBarExtra {
                return 1.0
            }
            guard let remaining = focusRemainingSeconds else { return nil }
            return max(1.0, min(21600.0, remaining))
        }
        guard enableMenuBarExtra, showMenuBarCountdown else {
            return nil
        }
        let nowMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let secondsIntoMinute = calendar.component(.second, from: now)
        let toNextMinute = max(5.0, Double(60 - secondsIntoMinute) + 0.5)
        if snapshot?.ongoing != nil {
            return toNextMinute
        }
        if let next = snapshot?.next {
            let startsIn = next.startsInMinutes(at: nowMinutes)
            if startsIn <= 62 {
                return toNextMinute
            }
            return min(7200.0, Double(max(1, startsIn - 61)) * 60.0)
        }
        if let tomorrowStart = calendar.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 0, second: 5),
            matchingPolicy: .nextTime
        ) {
            return min(21600.0, max(60.0, tomorrowStart.timeIntervalSince(now)))
        }
        return 3600.0
    }

    /// Starts app-level notification lifecycle monitoring (persists even when the main window is closed).
    public func startReminderServices() {
        installNotificationDelegate()
        installWindowVisibilityObservers()
        bindFocusFloatingHUD()
        lastMenuBarTickerEnabled = settings.enableMenuBarExtra && settings.showMenuBarCountdown
        refreshMenuBarCountdown()
        syncFloatingFocusPill()
        updateMainWindowVisibility()
        reminderCoordinator.startLifecycleMonitoring()
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.requestNotificationAccessIfNeededOnLaunch()
            await self.scheduleNotifications()
        }
    }

    public func stopReminderServices() {
        for observer in windowVisibilityObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowVisibilityObservers.removeAll()
        for observer in workspaceSleepObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceSleepObservers.removeAll()
        wallpaperEvictionTask?.cancel()
        wallpaperEvictionTask = nil
        debouncedNotificationTask?.cancel()
        debouncedNotificationTask = nil
        autoSyncTask?.cancel()
        autoSyncTask = nil
        automationReceiver?.stop()
        automationReceiver = nil
        reminderCoordinator.stop()
        FocusFloatingHUDController.shared.hide()
    }

    private func installWindowVisibilityObservers() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        if windowVisibilityObservers.isEmpty {
            let names: [Notification.Name] = [
                NSWindow.didChangeOcclusionStateNotification,
                NSWindow.willMiniaturizeNotification,
                NSWindow.didDeminiaturizeNotification,
                NSWindow.willCloseNotification,
                NSWindow.didBecomeMainNotification,
                NSApplication.didHideNotification,
                NSApplication.didUnhideNotification,
                NSApplication.didBecomeActiveNotification,
                NSNotification.Name.NSSystemTimeZoneDidChange
            ]
            windowVisibilityObservers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        if name == NSWindow.didBecomeMainNotification {
                            self?.closeDuplicateMainWindowsIfNeeded()
                        }
                        if name == NSApplication.didBecomeActiveNotification
                            || name == NSWindow.didBecomeMainNotification
                            || name == NSNotification.Name.NSSystemTimeZoneDidChange {
                            self?.handlePotentialDayRollover()
                        }
                        self?.updateMainWindowVisibility()
                    }
                }
            }
        }
        if workspaceSleepObservers.isEmpty {
            let ws = NSWorkspace.shared.notificationCenter
            let sleepNames: [(Notification.Name, Bool)] = [
                (NSWorkspace.screensDidSleepNotification, false),
                (NSWorkspace.willSleepNotification, false),
                (NSWorkspace.screensDidWakeNotification, true),
                (NSWorkspace.didWakeNotification, true)
            ]
            workspaceSleepObservers = sleepNames.map { pair in
                ws.addObserver(forName: pair.0, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.handleDisplayAwakeChange(pair.1)
                    }
                }
            }
        }
    }

    private func handleDisplayAwakeChange(_ awake: Bool) {
        guard isDisplayAwake != awake else { return }
        isDisplayAwake = awake
        reminderCoordinator.setDisplayAwake(awake)
        TunnelManager.shared.setDisplayAwake(awake)
        FocusFloatingHUDController.shared.setDisplayAwake(awake)
        if awake {
            handlePotentialDayRollover()
            refreshMenuBarCountdown()
        }
        updateMainWindowVisibility()
    }

    public func handlePotentialDayRollover(now: Date = Date()) {
        let currentTimeZoneId = TimeZone.current.identifier
        let timeZoneChanged = currentTimeZoneId != timelineEngine.weekCalculator.timeZone.identifier
        if timeZoneChanged {
            timelineEngine = TimelineEngine(timeZoneId: currentTimeZoneId)
            _cachedDayTimeZoneId = ""
            _cachedMenuBarTimeZoneId = ""
            invalidateOccurrencesCache()
        }

        let today = timelineEngine.weekCalculator.formatDate(now)
        let newCurrentWeek = calculatedCurrentWeek(at: now)
        guard timeZoneChanged || today != lastKnownCalendarDay || newCurrentWeek != lastKnownCurrentWeek else { return }

        let wasViewingCurrent = (selectedWeek == lastKnownCurrentWeek || selectedWeek == newCurrentWeek)
        lastKnownCalendarDay = today
        lastKnownCurrentWeek = newCurrentWeek

        invalidateOccurrencesCache()
        if wasViewingCurrent {
            selectedWeek = newCurrentWeek
            var localCalendar = Calendar(identifier: .gregorian)
            localCalendar.timeZone = TimeZone.current
            let weekday = localCalendar.component(.weekday, from: now)
            selectedDayOfWeek = (weekday == 1) ? 7 : (weekday - 1)
        }
        updateWidgetData(force: true)
        refreshMenuBarCountdown()
        reminderCoordinator.restartMenuBarTicker()
        Task { @MainActor [weak self] in
            await self?.scheduleNotifications()
        }
    }

    public func updateMainWindowVisibility() {
        guard Bundle.main.bundleIdentifier != nil else {
            isMainWindowVisible = true
            return
        }
        let visible = isDisplayAwake && !NSApp.isHidden && (primaryMainWindow().map {
            $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible)
        } ?? false)
        if visible {
            wallpaperEvictionTask?.cancel()
            wallpaperEvictionTask = nil
        }
        guard isMainWindowVisible != visible else { return }
        isMainWindowVisible = visible
        if !visible {
            trimTransientCachesOnBackground()
            scheduleWallpaperCacheEviction()
        }
    }

    private func scheduleWallpaperCacheEviction() {
        wallpaperEvictionTask?.cancel()
        wallpaperEvictionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
            guard !Task.isCancelled, let self, !self.isMainWindowVisible else { return }
            WallpaperImageCache.shared.clearCache()
        }
    }

    /// Frees materialized weekly timeline caches when the main window is hidden/occluded without invalidating SwiftUI state.
    public func trimTransientCachesOnBackground() {
        _cachedOccurrences = nil
        _cachedWeekDates = nil
        _cachedDatesWeekNumber = nil
        _cachedDatesSemesterId = nil
        _cachedWeekNumber = nil
        _cachedSemesterId = nil
        if Bundle.main.bundleIdentifier != nil && primaryMainWindow() == nil {
            WallpaperImageCache.shared.clearCache()
        }
    }

    /// Prompts for macOS notification authorization once on launch when reminders are enabled and status is notDetermined.
    public func requestNotificationAccessIfNeededOnLaunch() async {
        let wantsAlerts = settings.enableClassAlerts || settings.enableCalendarAlerts || settings.enableDailyBriefing || settings.enableTaskDueAlerts
        guard wantsAlerts else { return }
        let rawStatus = await notificationService.authorizationStatusRaw()
        if rawStatus == UNAuthorizationStatus.notDetermined.rawValue {
            _ = try? await notificationService.requestAccess()
        }
    }

    private func isSettingsWindow(_ win: NSWindow) -> Bool {
        win.identifier?.rawValue.localizedCaseInsensitiveContains("settings") == true ||
        win.title == "Settings" ||
        win.title == "设置" ||
        win.title == "偏好设置"
    }

    private func mainWindowCandidates(in windows: [NSWindow]) -> [MainWindowCandidate] {
        windows.map { win in
            MainWindowCandidate(
                id: win.identifier?.rawValue,
                title: win.title,
                canBecomeMain: win.canBecomeMain,
                isPanel: win is NSPanel,
                isSettings: isSettingsWindow(win),
                isVisible: win.isVisible,
                isMiniaturized: win.isMiniaturized,
                isKeyWindow: win.isKeyWindow
            )
        }
    }

    private func primaryMainWindow() -> NSWindow? {
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        let windows = NSApp.windows
        let candidates = mainWindowCandidates(in: windows)
        guard let idx = MainWindowSelectionPolicy.primaryIndex(in: candidates) else { return nil }
        return windows[idx]
    }

    public func closeDuplicateMainWindowsIfNeeded() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let windows = NSApp.windows
        let candidates = mainWindowCandidates(in: windows)
        let dupIndices = MainWindowSelectionPolicy.duplicateIndices(in: candidates)
        for idx in dupIndices {
            let win = windows[idx]
            win.close()
        }
    }

    @discardableResult
    public func bringMainWindowToFront() -> Bool {
        guard Bundle.main.bundleIdentifier != nil else { return false }
        closeDuplicateMainWindowsIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
        if let mainWin = primaryMainWindow() {
            if mainWin.isMiniaturized { mainWin.deminiaturize(nil) }
            mainWin.makeKeyAndOrderFront(nil)
            return true
        } else if let openMainWindowAction {
            openMainWindowAction()
            return true
        }
        return false
    }

    public func openSettingsWindow() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        NSApp.activate(ignoringOtherApps: true)
        if let openSettingsAction {
            openSettingsAction()
        } else {
            bringMainWindowToFront()
            isShowingSettings = true
        }
    }

    public func openFromReminder(_ reminder: ScheduledReminder) {
        let anchorDate = reminder.eventStartDate ?? reminder.fireDate
        let eventDateStr = (reminder.category == .course || reminder.category == .calendarEvent)
            ? SharedFormatters.formatYYYYMMDD(anchorDate)
            : nil
        let targetTab = reminder.category == .calendarEvent ? "timetable" : reminder.targetTab
        openFromReminder(
            targetTab: targetTab,
            sourceId: reminder.sourceId,
            reminderId: reminder.id,
            eventDateString: eventDateStr
        )
    }

    public func openFromReminder(
        targetTab: String,
        sourceId: String? = nil,
        reminderId: String? = nil,
        eventDateString: String? = nil
    ) {
        let baseReminderId = reminderId?.components(separatedBy: "_snooze_").first ?? reminderId
        var normalized = (targetTab == "courses" || targetTab == "profile") ? "timetable" : targetTab
        if let baseReminderId, baseReminderId.hasPrefix("classflow_event_") || baseReminderId.hasPrefix("classflow_alert_") {
            normalized = "timetable"
        }

        if normalized == "study" {
            settings.selectedTab = settings.enableStudyModule ? "study" : "timetable"
        } else if ["timetable", "schedule"].contains(normalized) {
            settings.selectedTab = normalized
        }

        let resolvedDateStr: String? = {
            if let explicit = eventDateString, FastISODate.parseDayNumber(explicit) != nil {
                return explicit
            }
            if let base = baseReminderId, base.count >= 10 {
                let candidate = String(base.suffix(10))
                if FastISODate.parseDayNumber(candidate) != nil {
                    return candidate
                }
            }
            return nil
        }()

        if let dateStr = resolvedDateStr, let sem = currentSemester {
            if let weekIdx = timelineEngine.weekCalculator.weekIndex(for: dateStr, semesterStartDate: sem.startDate) {
                selectedWeek = max(1, min(sem.totalWeeks, weekIdx))
            }
            if let dayNum = FastISODate.parseDayNumber(dateStr) {
                selectedDayOfWeek = FastISODate.weekdayISO(dayNumber: dayNum)
            }
        } else {
            jumpToCurrentWeek()
        }

        let matchedItem: TimelineItem? = (settings.selectedTab == "timetable")
            ? resolveReminderOccurrence(sourceId: sourceId, baseReminderId: baseReminderId, dateString: resolvedDateStr)
            : nil

        bringMainWindowToFront()

        if let matched = matchedItem {
            ensureVisibleDisplayMode(forDayOfWeek: matched.dayOfWeek)
            presentOccurrenceSelection(matched, scrollToItem: true, deferred: Bundle.main.bundleIdentifier != nil)
        }
    }

    public func openOccurrenceInTimetable(_ item: TimelineItem) {
        settings.selectedTab = "timetable"
        if let sem = currentSemester,
           let weekIdx = timelineEngine.weekCalculator.weekIndex(for: item.date, semesterStartDate: sem.startDate) {
            selectedWeek = max(1, min(sem.totalWeeks, weekIdx))
        } else {
            jumpToCurrentWeek()
        }
        selectedDayOfWeek = item.dayOfWeek
        ensureVisibleDisplayMode(forDayOfWeek: item.dayOfWeek)
        bringMainWindowToFront()
        presentOccurrenceSelection(item, scrollToItem: true, deferred: Bundle.main.bundleIdentifier != nil)
    }

    public func clearPendingOccurrenceNavigation() {
        pendingOccurrenceSelectionTask?.cancel()
        pendingOccurrenceSelectionTask = nil
        pendingTimetableScrollRequest = nil
    }

    private func ensureVisibleDisplayMode(forDayOfWeek dayOfWeek: Int) {
        guard timetableDisplayMode == .week else { return }
        let isHiddenSaturday = (dayOfWeek == 6 && (!settings.showWeekends || !settings.showSaturday))
        let isHiddenSunday = (dayOfWeek == 7 && (!settings.showWeekends || !settings.showSunday))
        if isHiddenSaturday || isHiddenSunday {
            timetableDisplayMode = .day
        }
    }

    private func presentOccurrenceSelection(_ item: TimelineItem, scrollToItem: Bool = true, deferred: Bool) {
        pendingOccurrenceSelectionTask?.cancel()
        pendingOccurrenceSelectionTask = nil

        let request = TimetableScrollRequest(occurrence: item)
        if scrollToItem {
            pendingTimetableScrollRequest = request
        }

        if deferred {
            selectedOccurrence = nil
            pendingOccurrenceSelectionTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(280))
                guard !Task.isCancelled, let self else { return }
                if scrollToItem, self.pendingTimetableScrollRequest?.nonce != request.nonce {
                    return
                }
                self.selectedOccurrence = item
            }
        } else {
            selectedOccurrence = item
        }
    }

    private func resolveReminderOccurrence(
        sourceId: String?,
        baseReminderId: String?,
        dateString: String?
    ) -> TimelineItem? {
        let weekItems = currentWeekOccurrences
        if let baseReminderId {
            let candidateOccurrenceId: String?
            if baseReminderId.hasPrefix("classflow_alert_start_") {
                candidateOccurrenceId = String(baseReminderId.dropFirst("classflow_alert_start_".count))
            } else if baseReminderId.hasPrefix("classflow_alert_") {
                candidateOccurrenceId = String(baseReminderId.dropFirst("classflow_alert_".count))
            } else {
                candidateOccurrenceId = nil
            }
            if let candidateOccurrenceId, let exact = weekItems.first(where: { $0.id == candidateOccurrenceId }) {
                return exact
            }
        }

        if let sId = sourceId, let uuid = UUID(uuidString: sId) {
            let eventMatches = weekItems.filter { $0.calendarEventId == uuid }
            if !eventMatches.isEmpty {
                if let dateString, let dated = eventMatches.first(where: { $0.date == dateString }) {
                    return dated
                }
                return eventMatches.first
            }

            let courseMatches = weekItems.filter { $0.courseId == uuid }
            if !courseMatches.isEmpty {
                if let dateString, let dated = courseMatches.first(where: { $0.date == dateString }) {
                    return dated
                }
                return courseMatches.first
            }
        }

        if let sId = sourceId {
            return weekItems.first(where: { $0.id == sId })
        }
        return nil
    }

    public func snoozeReminder(_ reminder: ScheduledReminder, minutes: Int, now: Date = Date()) async {
        let options = NotificationScheduleOptions(settings: settings)
        let snoozed = reminder.snoozed(byMinutes: minutes, from: now)
        reminderCoordinator.enqueueSnooze(snoozed, options: options, now: now)
        await notificationService.scheduleSnooze(snoozed, options: options)
    }

    public func cancelAllNotifications() async {
        lastAppliedNotificationPlanSignature = nil
        reminderCoordinator.cancelAll()
        await notificationService.cancelAll()
    }

    public func scheduleNotifications() async {
        let previous = notificationUpdateTask
        let update = Task { @MainActor in
            await previous?.value
            await self.rebuildNotifications()
        }
        notificationUpdateTask = update
        await update.value
    }

    private struct NotificationPlanComputeOutput: Sendable {
        let fingerprint: Int
        let planSignature: Int
        let options: NotificationScheduleOptions
        let hasCurrentSemester: Bool
        let allReminders: [ScheduledReminder]
        let hudReminders: [ScheduledReminder]
        let plannedCalendarCount: Int
        let calendarEvents: [CalendarEvent]
        let now: Date
    }

    /// Fingerprint of the actual scheduled result (reminder IDs/fire times/content + options) so
    /// wake/periodic refreshes that produce an identical plan skip wiping and re-adding OS alerts.
    nonisolated static func computeNotificationPlanSignature(
        reminders: [ScheduledReminder],
        options: NotificationScheduleOptions
    ) -> Int {
        var hasher = Hasher()
        hasher.combine(options.enableClassAlerts)
        hasher.combine(options.classAlertMinutes)
        hasher.combine(options.enableClassStartAlert)
        hasher.combine(options.enableCalendarAlerts)
        hasher.combine(options.defaultCalendarAlertMinutes)
        hasher.combine(options.allDayAlertHour)
        hasher.combine(options.allDayAlertMinute)
        hasher.combine(options.enableTaskDueAlerts)
        hasher.combine(options.taskAlertMinutes)
        hasher.combine(options.enableDailyBriefing)
        hasher.combine(options.dailyBriefingHour)
        hasher.combine(options.dailyBriefingMinute)
        hasher.combine(options.soundName)
        hasher.combine(options.enableTimeSensitiveAlerts)
        hasher.combine(options.enableFloatingReminderHUD)
        let sorted = reminders.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        for reminder in sorted {
            hasher.combine(reminder.id)
            hasher.combine(Int(reminder.fireDate.timeIntervalSince1970))
            hasher.combine(reminder.category.rawValue)
            hasher.combine(reminder.title)
            hasher.combine(reminder.subtitle)
            hasher.combine(reminder.body)
            hasher.combine(reminder.eventStartDate.map { Int($0.timeIntervalSince1970) })
            hasher.combine(reminder.startTimeText)
            hasher.combine(reminder.location)
            hasher.combine(reminder.colorHex)
            hasher.combine(reminder.targetTab)
            hasher.combine(reminder.sourceId)
            hasher.combine(reminder.isStartAlert)
            hasher.combine(reminder.allowsSnooze)
        }
        return hasher.finalize()
    }

    private func rebuildNotifications() async {
        // Flush queued async saves before reading disk so notifications always reflect the latest edit.
        await databaseWriter.flushAsync()

        let db = self.database
        let targetSemesterId = self.currentSemesterId
        let timeZoneId = TimeZone.current.identifier

        // Offload database decode and 7-day notification planning onto a utility background executor.
        let computed: NotificationPlanComputeOutput? = await Task.detached(priority: .utility) {
            guard let snapshot = try? db.loadForAutomation() else { return nil }
            let fp = AppState.computeNotificationFingerprint(for: snapshot, currentSemesterId: targetSemesterId)
            let options = NotificationScheduleOptions(settings: snapshot.settings)
            let semesters = snapshot.semesters
            let courses = snapshot.courses
            let exceptions = snapshot.exceptions
            let calendarEvents = snapshot.calendarEvents
            let tasks = snapshot.pomodoroTasks
            let now = Date()

            guard var current = semesters.first(where: { $0.id == targetSemesterId }) ?? semesters.first else {
                return NotificationPlanComputeOutput(
                    fingerprint: fp,
                    planSignature: AppState.computeNotificationPlanSignature(reminders: [], options: options),
                    options: options,
                    hasCurrentSemester: false,
                    allReminders: [],
                    hudReminders: [],
                    plannedCalendarCount: 0,
                    calendarEvents: calendarEvents,
                    now: now
                )
            }
            if current.sections.isEmpty {
                current.sections = snapshot.timetableProfiles.first?.sections ?? Semester.standardDefaultSections
            }

            let tz = TimeZone(identifier: timeZoneId) ?? .current
            var calendar = Calendar.current
            calendar.timeZone = tz
            let engine = TimelineEngine(timeZoneId: timeZoneId)
            let today = engine.weekCalculator.formatDate(now)
            let end = calendar.date(byAdding: .day, value: 7, to: now) ?? now
            let lastDate = engine.weekCalculator.formatDate(end)
            let rawCurrentWeek = engine.weekCalculator.weekIndex(for: today, semesterStartDate: current.startDate) ?? 1
            let firstWeek = max(1, min(rawCurrentWeek, current.totalWeeks))
            let lastWeek = engine.weekCalculator.weekIndex(for: lastDate, semesterStartDate: current.startDate) ?? firstWeek

            let semesterCourses = courses.filter { $0.semesterId == current.id }
            var occurrences: [TimelineItem] = []
            for week in max(1, firstWeek)...max(1, lastWeek) {
                occurrences += engine.generateOccurrences(
                    semester: current,
                    courses: semesterCourses,
                    exceptions: exceptions,
                    forWeek: week,
                    activeWeek: week,
                    showNonCurrentWeekCourses: false
                ).filter { $0.date >= today && $0.date < lastDate }
            }

            var allReminders: [ScheduledReminder] = []

            if options.enableClassAlerts {
                allReminders.append(contentsOf: CourseNotificationPlan.alerts(
                    occurrences: occurrences,
                    offsetMinutes: options.classAlertMinutes,
                    includeStartAlert: options.enableClassStartAlert,
                    now: now,
                    calendar: calendar,
                    limit: 36
                ))
            }

            var plannedCalendarCount = 0
            if options.enableCalendarAlerts {
                let calendarPlans = CalendarAlertPlan.make(
                    events: calendarEvents,
                    semesters: semesters,
                    exceptions: exceptions,
                    courseOccurrences: occurrences,
                    sections: current.sections,
                    now: now,
                    limit: 32,
                    defaultAlertMinutes: options.defaultCalendarAlertMinutes,
                    allDayAlertHour: options.allDayAlertHour,
                    allDayAlertMinute: options.allDayAlertMinute,
                    calendar: calendar
                )
                plannedCalendarCount = calendarPlans.count
                allReminders.append(contentsOf: calendarPlans.map { $0.toScheduledReminder() })
            }

            if options.enableTaskDueAlerts {
                allReminders.append(contentsOf: TaskAlertPlan.make(
                    tasks: tasks,
                    offsetMinutes: options.taskAlertMinutes,
                    allDayAlertHour: options.allDayAlertHour,
                    allDayAlertMinute: options.allDayAlertMinute,
                    now: now,
                    limit: 12,
                    calendar: calendar
                ))
            }

            if options.enableDailyBriefing {
                allReminders.append(contentsOf: CourseNotificationPlan.unifiedBriefings(
                    courseOccurrences: occurrences,
                    events: calendarEvents,
                    tasks: tasks,
                    semesters: semesters,
                    exceptions: exceptions,
                    sections: current.sections,
                    hour: options.dailyBriefingHour,
                    minute: options.dailyBriefingMinute,
                    now: now,
                    calendar: calendar
                ))
            }

            if let session = snapshot.focusSession,
               let focusFallback = AppState.makeFocusFallbackReminder(for: session, now: now) {
                allReminders.append(focusFallback)
            }

            let hudReminders = allReminders.filter { $0.category != .focusComplete }
            return NotificationPlanComputeOutput(
                fingerprint: fp,
                planSignature: AppState.computeNotificationPlanSignature(reminders: allReminders, options: options),
                options: options,
                hasCurrentSemester: true,
                allReminders: allReminders,
                hudReminders: hudReminders,
                plannedCalendarCount: plannedCalendarCount,
                calendarEvents: calendarEvents,
                now: now
            )
        }.value

        guard let computed else { return }
        lastScheduledNotificationFingerprint = computed.fingerprint
        guard computed.hasCurrentSemester else {
            lastAppliedNotificationPlanSignature = nil
            await notificationService.cancelAll()
            reminderCoordinator.cancelAll()
            return
        }

        // Wake/periodic/day-change refreshes call this even when the generated plan is unchanged.
        // Skip the remove-all + re-add OS notification churn unless the actual plan changed; still
        // refresh the in-app HUD schedule below.
        if lastAppliedNotificationPlanSignature != computed.planSignature {
            let applied = await notificationService.scheduleReminders(
                computed.allReminders,
                options: computed.options,
                plannedCalendarCount: computed.plannedCalendarCount,
                sourceCalendarEvents: computed.calendarEvents
            )
            lastAppliedNotificationPlanSignature = applied ? computed.planSignature : nil
        }
        // Exclude `.focusComplete` from the in-app HUD polling schedule because the focus engine
        // itself presents the single completion HUD card when the session finishes.
        reminderCoordinator.updateSchedule(
            reminders: computed.hudReminders,
            options: computed.options,
            now: computed.now
        )
    }
}
