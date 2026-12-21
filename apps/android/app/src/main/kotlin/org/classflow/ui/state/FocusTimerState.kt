package org.classflow.ui.state

import androidx.compose.ui.graphics.Color

enum class StudyFocusMode(val label: String) {
    POMODORO("番茄钟"),
    COUNT_UP("正向计时")
}

enum class TimerPhase(val label: String, val color: Color) {
    IDLE("准备就绪", Color(0xFF6E6E73)),
    FOCUSING("专注中", Color(0xFF2563EB)),
    PAUSED("已暂停", Color(0xFFFF9F0A)),
    SHORT_BREAK("短休息 (5分钟)", Color(0xFF56A3A6)),
    LONG_BREAK("长休息 (15分钟)", Color(0xFF8E7DBE))
}

/** Low-frequency projection of FocusTimerState so the 1 Hz countdown only invalidates the clock leaf. */
data class FocusTimerSummary(
    val mode: StudyFocusMode,
    val phase: TimerPhase,
    val durationMinutes: Int,
    val isRunning: Boolean,
    val activeTaskId: String?
)

data class FocusTimerState(
    val mode: StudyFocusMode = StudyFocusMode.POMODORO,
    val phase: TimerPhase = TimerPhase.IDLE,
    val durationMinutes: Int = 25,
    val secondsRemaining: Int = 25 * 60,
    val countUpSeconds: Int = 0,
    val isRunning: Boolean = false,
    val completedPomodoroCount: Int = 3,
    val activeTaskId: String? = null
) {
    val isBreakPhase: Boolean
        get() = phase == TimerPhase.SHORT_BREAK || phase == TimerPhase.LONG_BREAK

    val isPausedPhase: Boolean
        get() = phase == TimerPhase.PAUSED

    val phaseTotalSeconds: Int
        get() = when (phase) {
            TimerPhase.SHORT_BREAK -> 5 * 60
            TimerPhase.LONG_BREAK -> 15 * 60
            else -> if (mode == StudyFocusMode.POMODORO) durationMinutes * 60 else 1
        }

    fun setMode(newMode: StudyFocusMode): FocusTimerState {
        if (isRunning || phase != TimerPhase.IDLE) return this
        val idle = copy(mode = newMode, phase = TimerPhase.IDLE)
        return if (newMode == StudyFocusMode.POMODORO) {
            idle.copy(secondsRemaining = durationMinutes * 60)
        } else {
            idle.copy(countUpSeconds = 0)
        }
    }

    fun setDuration(minutes: Int): FocusTimerState {
        if (isRunning || phase != TimerPhase.IDLE) return this
        val clamped = minutes.coerceIn(1, 360)
        return copy(durationMinutes = clamped, secondsRemaining = clamped * 60)
    }

    fun toggleRunning(): FocusTimerState {
        return when {
            isRunning && isBreakPhase -> copy(isRunning = false)
            isRunning -> copy(isRunning = false, phase = TimerPhase.PAUSED)
            phase == TimerPhase.PAUSED -> copy(isRunning = true, phase = TimerPhase.FOCUSING)
            isBreakPhase -> copy(isRunning = true)
            else -> copy(isRunning = true, phase = TimerPhase.FOCUSING)
        }
    }

    fun skipBreak(): FocusTimerState = if (isBreakPhase) {
        copy(isRunning = false, phase = TimerPhase.IDLE, secondsRemaining = durationMinutes * 60)
    } else this

    fun reset(): FocusTimerState = if (mode == StudyFocusMode.POMODORO) {
        copy(isRunning = false, phase = TimerPhase.IDLE, secondsRemaining = durationMinutes * 60)
    } else {
        copy(isRunning = false, phase = TimerPhase.IDLE, countUpSeconds = 0)
    }

    fun withActiveTask(taskId: String?): FocusTimerState = copy(activeTaskId = taskId)

    fun startForTask(taskId: String): FocusTimerState = copy(
        activeTaskId = taskId,
        mode = StudyFocusMode.POMODORO,
        durationMinutes = 25,
        secondsRemaining = 25 * 60,
        isRunning = true,
        phase = TimerPhase.FOCUSING
    )

    fun tick(): FocusTickResult {
        if (!isRunning) return FocusTickResult(this)
        if (isBreakPhase) {
            return if (secondsRemaining > 1) {
                FocusTickResult(copy(secondsRemaining = secondsRemaining - 1))
            } else {
                FocusTickResult(
                    copy(
                        isRunning = false,
                        phase = TimerPhase.IDLE,
                        secondsRemaining = durationMinutes * 60
                    )
                )
            }
        }
        return when (mode) {
            StudyFocusMode.POMODORO -> {
                if (secondsRemaining > 1) {
                    FocusTickResult(copy(secondsRemaining = secondsRemaining - 1))
                } else {
                    val newCount = completedPomodoroCount + 1
                    val longBreak = newCount % 4 == 0
                    FocusTickResult(
                        state = copy(
                            isRunning = false,
                            phase = if (longBreak) TimerPhase.LONG_BREAK else TimerPhase.SHORT_BREAK,
                            secondsRemaining = if (longBreak) 15 * 60 else 5 * 60,
                            completedPomodoroCount = newCount
                        ),
                        completedMinutes = durationMinutes
                    )
                }
            }
            StudyFocusMode.COUNT_UP -> FocusTickResult(copy(countUpSeconds = countUpSeconds + 1))
        }
    }

    fun settle(): FocusSettleResult {
        if (isBreakPhase) {
            return FocusSettleResult(
                state = copy(
                    isRunning = false,
                    phase = TimerPhase.IDLE,
                    secondsRemaining = durationMinutes * 60
                ),
                earnedMinutes = 0
            )
        }
        val earned = if (mode == StudyFocusMode.POMODORO) {
            ((durationMinutes * 60 - secondsRemaining).coerceAtLeast(0)) / 60
        } else {
            countUpSeconds / 60
        }
        val reset = if (mode == StudyFocusMode.POMODORO) {
            copy(isRunning = false, phase = TimerPhase.IDLE, secondsRemaining = durationMinutes * 60)
        } else {
            copy(isRunning = false, phase = TimerPhase.IDLE, countUpSeconds = 0)
        }
        return FocusSettleResult(reset, earned)
    }
}

data class FocusTickResult(
    val state: FocusTimerState,
    val completedMinutes: Int = 0
)

data class FocusSettleResult(
    val state: FocusTimerState,
    val earnedMinutes: Int
)

fun FocusTimerState.summary(): FocusTimerSummary = FocusTimerSummary(
    mode = mode,
    phase = phase,
    durationMinutes = durationMinutes,
    isRunning = isRunning,
    activeTaskId = activeTaskId
)
