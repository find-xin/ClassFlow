import Foundation
import ClassFlowCore

extension AppState {
    // MARK: - Pomodoro ToDo & Focus Session Management

    public var currentSemesterPomodoroTasks: [PomodoroTask] {
        guard let current = currentSemester else { return [] }
        let defaultSemId = semesters.first?.id
        return pomodoroTasks.filter {
            $0.semesterId == current.id || ($0.semesterId == nil && current.id == defaultSemId)
        }
    }

    public func addPomodoroTask(_ task: PomodoroTask, setAsActive: Bool = true) {
        var t = task
        if t.semesterId == nil {
            t.semesterId = currentSemester?.id
        }
        if t.updatedAt == nil {
            t.updatedAt = Date()
        }
        pomodoroTasks.insert(t, at: 0)
        if setAsActive || activePomodoroTaskId == nil {
            activePomodoroTaskId = t.id
        }
        if let data = try? JSONEncoder().encode(t) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroTask", entityId: t.id, payload: data)
        }
        save()
    }

    public func startFocusForCourse(_ item: TimelineItem) {
        selectedOccurrence = nil
        let targetTasks = currentSemesterPomodoroTasks
        if let existing = targetTasks.first(where: { !$0.isCompleted && ($0.courseName == item.title || $0.courseId == item.courseId) }) {
            activePomodoroTaskId = existing.id
        } else {
            let newTask = PomodoroTask(
                semesterId: currentSemester?.id,
                title: "\(item.title) 课前预习与复习",
                courseId: item.courseId,
                courseName: item.title,
                estimatedPomodoros: 2,
                priority: .medium
            )
            addPomodoroTask(newTask, setAsActive: true)
        }
        settings.selectedTab = "study"
    }

    public func startFocusForTask(_ task: PomodoroTask) {
        activePomodoroTaskId = task.id
        settings.selectedTab = "study"
    }

    @discardableResult
    public func setFocusTargetTitle(_ rawTitle: String) -> PomodoroTask? {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = String(trimmed.prefix(80))
        guard !normalized.isEmpty else { return nil }
        if let existing = currentSemesterPomodoroTasks.first(where: {
            !$0.isCompleted && $0.title.trimmingCharacters(in: .whitespacesAndNewlines) == normalized
        }) {
            activePomodoroTaskId = existing.id
            return existing
        }
        let newTask = PomodoroTask(
            semesterId: currentSemester?.id,
            title: normalized,
            estimatedPomodoros: 2,
            priority: .medium
        )
        addPomodoroTask(newTask, setAsActive: true)
        return newTask
    }

    public nonisolated static func focusCompletionNotificationId(for sessionId: UUID) -> String {
        "classflow_focus_complete_\(sessionId.uuidString)"
    }

    public nonisolated static func makeFocusFallbackReminder(for session: FocusSession, now: Date = Date()) -> ScheduledReminder? {
        guard let completionDate = session.expectedCompletionDate(), completionDate > now else {
            return nil
        }
        // Schedule the OS notification 3s after target solely as a quit-app fallback;
        // while ClassFlow is running, `completeActiveFocusSessionAndNotify` cancels it
        // and presents exactly one completion alert.
        let fallbackDate = completionDate.addingTimeInterval(3)
        return ScheduledReminder(
            id: focusCompletionNotificationId(for: session.id),
            category: .focusComplete,
            title: "专注完成：\(session.title)",
            subtitle: "已完成 \(session.durationMinutes) 分钟专注",
            body: "本次专注已到时，休息一下再继续吧。",
            fireDate: fallbackDate,
            eventStartDate: completionDate,
            startTimeText: nil,
            location: nil,
            colorHex: ReminderCategory.focusComplete.defaultAccentHex,
            targetTab: "study",
            sourceId: session.taskId?.uuidString,
            isStartAlert: true,
            allowsSnooze: false
        )
    }

    /// Serializes focus fallback-notification upserts/cancels so a delayed upsert (e.g. waiting for
    /// notification authorization) can never land after a later cancel/pause/finish for the same session.
    private func enqueueFocusNotificationTask(
        _ operation: @escaping @MainActor (any NotificationServiceProtocol) async -> Void
    ) {
        let previous = focusNotificationTask
        focusNotificationTask = Task { @MainActor [weak self] in
            _ = await previous?.value
            guard !Task.isCancelled, let self else { return }
            await operation(self.notificationService)
        }
    }

    /// Targets only the focus completion fallback notification instead of flushing/re-scheduling all 63 OS notifications.
    func syncFocusCompletionNotification(previousSessionId: UUID? = nil) {
        let soundName = settings.notificationSoundName
        let timeSensitive = settings.enableTimeSensitiveAlerts
        let currentSession = focusSession
        let obsoleteId = previousSessionId.flatMap {
            $0 == currentSession?.id ? nil : Self.focusCompletionNotificationId(for: $0)
        }
        let currentReminder = currentSession.flatMap { Self.makeFocusFallbackReminder(for: $0) }
        let currentId = currentSession.map { Self.focusCompletionNotificationId(for: $0.id) }
        guard obsoleteId != nil || currentReminder != nil || currentId != nil else { return }

        enqueueFocusNotificationTask { service in
            if let obsoleteId {
                await service.cancelNotifications(withIdentifiers: [obsoleteId])
            }
            if let currentReminder {
                await service.upsertFocusCompletionNotification(
                    currentReminder,
                    soundName: soundName,
                    timeSensitive: timeSensitive
                )
            } else if let currentId {
                await service.cancelNotifications(withIdentifiers: [currentId])
            }
        }
    }

    public func startFocusSession(
        taskId: UUID?,
        title: String,
        mode: FocusMode,
        durationMinutes: Int,
        courseId: UUID?,
        courseName: String?
    ) {
        let prevId = focusSession?.id
        let safeDuration = max(1, min(360, durationMinutes))
        isFloatingPillHiddenForSession = false
        focusSession = FocusSession(
            taskId: taskId,
            title: title,
            mode: mode,
            durationMinutes: safeDuration,
            startedAt: Date(),
            courseId: courseId,
            courseName: courseName
        )
        save()
        syncFocusCompletionNotification(previousSessionId: prevId)
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    public func cancelActiveFocusSession() {
        let activeId = focusSession?.id
        focusSession = nil
        isFloatingPillHiddenForSession = false
        if let activeId {
            let notifId = Self.focusCompletionNotificationId(for: activeId)
            enqueueFocusNotificationTask { service in
                await service.cancelNotifications(withIdentifiers: [notifId])
            }
        }
        save()
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    public func finishFocusSession(now: Date = Date()) throws {
        guard let session = focusSession else { return }
        let finishedSessionId = session.id
        let elapsedSeconds = session.elapsedSeconds(at: now)
        let elapsedMinutes = elapsedSeconds / 60
        let reachedPomodoroTarget = session.mode == .pomodoro && elapsedSeconds >= max(1, session.durationMinutes * 60 - 2)
        let recordedMinutes = reachedPomodoroTarget ? max(1, session.durationMinutes) : elapsedMinutes

        focusSession = nil
        isFloatingPillHiddenForSession = false

        let notifId = Self.focusCompletionNotificationId(for: finishedSessionId)
        enqueueFocusNotificationTask { service in
            await service.cancelNotifications(withIdentifiers: [notifId])
        }

        if recordedMinutes >= 1 {
            let record = PomodoroRecord(
                taskId: session.taskId,
                taskTitle: session.title,
                courseName: session.courseName,
                focusMode: session.mode == .countUp ? .countUp : .pomodoro,
                durationMinutes: recordedMinutes,
                completedAt: now,
                tag: "日常自习"
            )
            pomodoroRecords.insert(record, at: 0)
            if let data = try? JSONEncoder().encode(record) {
                _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroRecord", entityId: record.id, payload: data)
            }

            if let tId = session.taskId {
                applyCompletedPomodoro(toTaskId: tId, durationMinutes: recordedMinutes, incrementPomodoroCount: session.mode == .pomodoro, at: now)
            }
        }

        save()
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    /// Toggles pause/resume for the active focus session from any entry point (Study page, Menu Bar, or Floating Pill).
    public func toggleFocusPause(now: Date = Date()) {
        guard var session = focusSession else { return }
        if session.pausedAt == nil {
            session.pausedAt = now
        } else {
            session.accumulatedSeconds = session.elapsedSeconds(at: now)
            session.startedAt = now
            session.pausedAt = nil
        }
        focusSession = session
        save()
        syncFocusCompletionNotification()
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    /// Toggles persisted visibility preference for the compact draggable desktop focus pill.
    public func setFloatingFocusPillVisible(_ visible: Bool) {
        let changed = (settings.enableFloatingFocusPill != visible)
        settings.enableFloatingFocusPill = visible
        isFloatingPillHiddenForSession = false
        if changed {
            save()
        }
        syncFloatingFocusPill()
    }

    /// Temporarily hides the desktop focus pill for the current session only, without forgetting the user's saved toggle preference.
    public func hideFloatingFocusPillForCurrentSession() {
        isFloatingPillHiddenForSession = true
        syncFloatingFocusPill()
    }

    /// Synchronizes the floating desktop focus pill with the current active session.
    public func syncFloatingFocusPill() {
        let targetMins = focusSession?.taskId.flatMap { id in
            pomodoroTasks.first(where: { $0.id == id })?.effectiveTargetMinutes
        }
        FocusFloatingHUDController.shared.sync(
            session: focusSession,
            targetMinutes: targetMins,
            enabled: settings.enableFloatingFocusPill && !isFloatingPillHiddenForSession
        )
    }

    /// Completes and saves the active focus session (works even when the Study tab or main window is closed)
    /// and notifies the user with sound and a single completion alert (never duplicating across HUD & OS banners).
    public func completeActiveFocusSessionAndNotify(now: Date = Date()) {
        guard let session = focusSession else { return }
        if notifiedFocusSessionIds.count > 64 {
            notifiedFocusSessionIds.removeAll(keepingCapacity: true)
        }
        guard notifiedFocusSessionIds.insert(session.id).inserted else { return }

        let elapsedSecs = session.elapsedSeconds(at: now)
        let reachedTarget = session.mode == .pomodoro && elapsedSecs >= max(1, session.durationMinutes * 60 - 2)
        let elapsedMins = reachedTarget ? max(1, session.durationMinutes) : (elapsedSecs / 60)
        let title = session.title
        do {
            try finishFocusSession(now: now)
        } catch {
            importErrorMessage = "保存专注记录失败：\(error.localizedDescription)"
            return
        }
        refreshMenuBarCountdown(now: now)

        let subtitleText = elapsedMins >= 1
            ? "本次专注 \(elapsedMins) 分钟"
            : "本次专注 \(elapsedSecs) 秒（不足 1 分钟未计入统计）"
        let completionReminder = ScheduledReminder(
            id: Self.focusCompletionNotificationId(for: session.id),
            category: .focusComplete,
            title: "专注完成：\(title)",
            subtitle: subtitleText,
            body: "已完成本次专注目标，站起来活动一下、喝口水吧。",
            fireDate: now,
            eventStartDate: now,
            startTimeText: nil,
            location: nil,
            colorHex: ReminderCategory.focusComplete.defaultAccentHex,
            targetTab: "study",
            sourceId: session.taskId?.uuidString,
            isStartAlert: true,
            allowsSnooze: false
        )
        if settings.enableFloatingReminderHUD {
            reminderCoordinator.presentImmediate(completionReminder, soundName: settings.notificationSoundName)
        } else {
            let soundName = settings.notificationSoundName
            let timeSensitive = settings.enableTimeSensitiveAlerts
            Task { @MainActor [weak self] in
                guard let self else { return }
                let delivered = await self.notificationService.deliverImmediateReminder(
                    completionReminder,
                    soundName: soundName,
                    timeSensitive: timeSensitive
                )
                if !delivered {
                    ReminderSoundOption.resolved(from: soundName).playPreview()
                }
            }
        }
    }

    public func updatePomodoroTask(_ task: PomodoroTask) {
        if let idx = pomodoroTasks.firstIndex(where: { $0.id == task.id }) {
            var updated = task
            updated.updatedAt = Date()
            pomodoroTasks[idx] = updated
            if let data = try? JSONEncoder().encode(updated) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "pomodoroTask", entityId: updated.id, payload: data)
            }
            save()
        }
    }

    public func toggleTaskCompletion(id: UUID) {
        if let idx = pomodoroTasks.firstIndex(where: { $0.id == id }) {
            let now = Date()
            pomodoroTasks[idx].isCompleted.toggle()
            pomodoroTasks[idx].completedAt = pomodoroTasks[idx].isCompleted ? now : nil
            pomodoroTasks[idx].updatedAt = now
            spawnNextRecurrenceIfNeeded(for: pomodoroTasks[idx])
            if let data = try? JSONEncoder().encode(pomodoroTasks[idx]) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "pomodoroTask", entityId: id, payload: data)
            }
            save()
        }
    }

    public func deletePomodoroTask(id: UUID) {
        pomodoroTasks.removeAll(where: { $0.id == id })
        if activePomodoroTaskId == id {
            activePomodoroTaskId = pomodoroTasks.first(where: { !$0.isCompleted })?.id
        }
        if focusSession?.taskId == id {
            focusSession?.taskId = nil
        }
        tombstones.append(SyncTombstone(entityId: id.uuidString, entityType: "pomodoroTask"))
        _ = syncEngine.recordOperation(action: "DELETE", entityType: "pomodoroTask", entityId: id)
        save()
    }

    public func recordCompletedPomodoro(
        taskId: UUID?,
        taskTitle: String,
        courseName: String?,
        focusMode: FocusMode,
        durationMinutes: Int,
        tag: String = "日常自习"
    ) {
        let record = PomodoroRecord(
            taskId: taskId,
            taskTitle: taskTitle,
            courseName: courseName,
            focusMode: focusMode,
            durationMinutes: durationMinutes,
            completedAt: Date(),
            tag: tag
        )
        pomodoroRecords.insert(record, at: 0)
        if let data = try? JSONEncoder().encode(record) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroRecord", entityId: record.id, payload: data)
        }

        if let tId = taskId {
            applyCompletedPomodoro(toTaskId: tId, durationMinutes: durationMinutes, incrementPomodoroCount: true, at: Date())
        }
        save()
    }

    private func applyCompletedPomodoro(
        toTaskId taskId: UUID,
        durationMinutes: Int,
        incrementPomodoroCount: Bool,
        at now: Date
    ) {
        guard let idx = pomodoroTasks.firstIndex(where: { $0.id == taskId }) else { return }
        pomodoroTasks[idx].totalFocusMinutes += durationMinutes
        pomodoroTasks[idx].updatedAt = now
        if incrementPomodoroCount {
            pomodoroTasks[idx].completedPomodoros += 1
            if pomodoroTasks[idx].completedPomodoros >= pomodoroTasks[idx].estimatedPomodoros && !pomodoroTasks[idx].isCompleted {
                pomodoroTasks[idx].isCompleted = true
                pomodoroTasks[idx].completedAt = now
                spawnNextRecurrenceIfNeeded(for: pomodoroTasks[idx])
            }
        }
        if let tData = try? JSONEncoder().encode(pomodoroTasks[idx]) {
            _ = syncEngine.recordOperation(action: "UPDATE", entityType: "pomodoroTask", entityId: taskId, payload: tData)
        }
    }

    private func spawnNextRecurrenceIfNeeded(for task: PomodoroTask) {
        guard task.isCompleted,
              let semester = semesters.first(where: { $0.id == task.semesterId }) ?? currentSemester,
              let next = TaskRecurrence.next(after: task, semester: semester),
              !pomodoroTasks.contains(where: { $0.id == next.id }) else { return }
        pomodoroTasks.append(next)
        if let data = try? JSONEncoder().encode(next) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroTask", entityId: next.id, payload: data)
        }
    }

    public func clearPomodoroRecords() {
        for record in pomodoroRecords {
            tombstones.append(SyncTombstone(entityId: record.id.uuidString, entityType: "pomodoroRecord"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "pomodoroRecord", entityId: record.id)
        }
        pomodoroRecords.removeAll()
        save()
    }

    func bindFocusFloatingHUD() {
        FocusFloatingHUDController.shared.onTogglePause = { [weak self] in
            self?.toggleFocusPause()
        }
        FocusFloatingHUDController.shared.onFinish = { [weak self] in
            self?.completeActiveFocusSessionAndNotify()
        }
        FocusFloatingHUDController.shared.onOpenStudy = { [weak self] in
            self?.openFromReminder(targetTab: "study")
        }
        FocusFloatingHUDController.shared.onHidePill = { [weak self] in
            self?.hideFloatingFocusPillForCurrentSession()
        }
    }
}
