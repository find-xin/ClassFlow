import SwiftUI
import ClassFlowCore

extension StudyFocusView {
    // MARK: - Timer Logic

    func checkPendingTimerExpirations() {
        let now = Date()
        if isInBreakPhase, isRunning, let end = breakEndDate, end <= now {
            handleBreakCompletion()
            return
        }
        if let session = appState.focusSession,
           session.mode != .countUp,
           session.pausedAt == nil,
           session.isCompleted(at: now) {
            handleTimerCompletion()
        }
    }

    func restoreFocusSession(previousSession: FocusSession? = nil) {
        guard let session = appState.focusSession else {
            // Preserve active/paused break phases across tab switches unless already expired.
            if isInBreakPhase {
                if let end = breakEndDate, end <= Date() {
                    handleBreakCompletion()
                }
                return
            }
            if let previousSession,
               previousSession.mode == .pomodoro,
               previousSession.pausedAt == nil,
               previousSession.remainingSeconds(at: Date()) <= 1,
               timerState == .focusing {
                enterBreakPhaseAfterPomodoro()
                return
            }
            focusMode = (appState.settings.preferredFocusMode == "countUp") ? .countUp : .pomodoro
            focusDurationMinutes = max(1, min(360, appState.settings.preferredFocusMinutes))
            isRunning = false
            timerState = .idle
            breakEndDate = nil
            breakPausedRemainingSeconds = nil
            return
        }
        focusMode = session.mode
        focusDurationMinutes = max(1, min(360, session.durationMinutes))
        isRunning = (session.pausedAt == nil)
        timerState = .focusing
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
    }

    /// Starting a task from its row must always start a focus session, even while a break
    /// countdown is paused/running after a completed pomodoro.
    func startFocusFromTaskRow() {
        if isInBreakPhase {
            skipBreakPhase()
        }
        toggleTimer()
    }

    func toggleTimer() {
        if isInBreakPhase {
            let defaultBreakSecs = (timerState == .longBreak) ? 15 * 60 : 5 * 60
            if isRunning {
                let remaining = max(1, Int(ceil((breakEndDate ?? Date()).timeIntervalSinceNow)))
                breakPausedRemainingSeconds = remaining
                breakEndDate = nil
                isRunning = false
            } else {
                let remaining = max(1, breakPausedRemainingSeconds ?? defaultBreakSecs)
                breakEndDate = Date().addingTimeInterval(TimeInterval(remaining))
                breakPausedRemainingSeconds = nil
                isRunning = true
            }
            return
        }
        let safeDuration = max(1, min(360, focusDurationMinutes))
        focusDurationMinutes = safeDuration
        if appState.focusSession != nil {
            appState.toggleFocusPause()
        } else {
            appState.settings.preferredFocusMode = (focusMode == .countUp) ? "countUp" : "pomodoro"
            appState.settings.preferredFocusMinutes = safeDuration
            appState.startFocusSession(
                taskId: activeTask?.id,
                title: activeTask?.title ?? "自由心流专注",
                mode: focusMode,
                durationMinutes: safeDuration,
                courseId: activeTask?.courseId,
                courseName: activeTask?.courseName
            )
        }
        restoreFocusSession()
    }

    func skipBreakPhase() {
        isRunning = false
        timerState = .idle
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
        focusMode = (appState.settings.preferredFocusMode == "countUp") ? .countUp : .pomodoro
        focusDurationMinutes = max(1, min(360, appState.settings.preferredFocusMinutes))
    }

    func resetTimerState() {
        appState.cancelActiveFocusSession()
        isRunning = false
        timerState = .idle
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
    }

    func handleTimerCompletion() {
        guard timerState == .focusing else { return }
        let completedMode = appState.focusSession?.mode
        appState.completeActiveFocusSessionAndNotify()
        quoteIndex = (quoteIndex + 1) % quotes.count
        if completedMode == .pomodoro {
            enterBreakPhaseAfterPomodoro()
        } else {
            isRunning = false
            timerState = .idle
            breakEndDate = nil
            breakPausedRemainingSeconds = nil
        }
    }

    func enterBreakPhaseAfterPomodoro() {
        completedPomodoroCount += 1

        let breakMins = (completedPomodoroCount % 4 == 0) ? 15 : 5
        timerState = (breakMins == 15) ? .longBreak : .shortBreak
        breakEndDate = nil
        breakPausedRemainingSeconds = breakMins * 60
        isRunning = false
    }

    func handleBreakCompletion() {
        guard isInBreakPhase else { return }
        ReminderSoundOption.resolved(from: appState.settings.notificationSoundName).playPreview()
        timerState = .idle
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
        isRunning = false
    }

    func harvestPomodoro() {
        if appState.focusSession != nil {
            do {
                try appState.finishFocusSession()
                appState.syncFloatingFocusPill()
                appState.reminderCoordinator.restartMenuBarTicker()
            } catch {
                appState.importErrorMessage = "保存专注记录失败：\(error.localizedDescription)"
                return
            }
        }
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
        isRunning = false
        timerState = .idle
    }
}
