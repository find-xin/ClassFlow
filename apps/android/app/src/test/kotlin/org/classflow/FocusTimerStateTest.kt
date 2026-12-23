package org.classflow

import org.classflow.data.model.StudyTask
import org.classflow.ui.state.FocusTimerState
import org.classflow.ui.state.StudyFocusMode
import org.classflow.ui.state.TimerPhase
import org.classflow.ui.state.summary
import org.classflow.ui.study.resolveCustomFocusTarget
import org.junit.Assert.*
import org.junit.Test

class FocusTimerStateTest {

    @Test fun defaultStateAndModeDurationGuards() {
        val initial = FocusTimerState()
        assertEquals(StudyFocusMode.POMODORO, initial.mode)
        assertEquals(TimerPhase.IDLE, initial.phase)
        assertEquals(25, initial.durationMinutes)
        assertEquals(25 * 60, initial.secondsRemaining)
        assertFalse(initial.isRunning)

        val countUp = initial.setMode(StudyFocusMode.COUNT_UP)
        assertEquals(StudyFocusMode.COUNT_UP, countUp.mode)
        assertEquals(0, countUp.countUpSeconds)

        val custom = countUp.setDuration(50)
        assertEquals(50, custom.durationMinutes)
        assertEquals(50 * 60, custom.secondsRemaining)

        val running = custom.toggleRunning()
        assertTrue(running.isRunning)
        assertEquals(TimerPhase.FOCUSING, running.phase)
        // Mode/duration changes are ignored while the timer is running.
        assertEquals(running, running.setMode(StudyFocusMode.POMODORO))
        assertEquals(running, running.setDuration(10))
        assertEquals(50, running.setDuration(10).durationMinutes)
    }

    @Test fun summaryIgnoresHighFrequencyCountdownChanges() {
        val running = FocusTimerState(
            mode = StudyFocusMode.POMODORO,
            phase = TimerPhase.FOCUSING,
            durationMinutes = 25,
            secondsRemaining = 25 * 60,
            isRunning = true,
            activeTaskId = "task_1"
        )
        val nextSecond = running.copy(secondsRemaining = 25 * 60 - 1)
        assertEquals(running.summary(), nextSecond.summary())
        assertTrue(running.summary() != running.copy(isRunning = false).summary())
        assertTrue(running.summary() != running.copy(activeTaskId = "task_2").summary())
    }

    @Test fun durationClampsToMacRangeOneTo360() {
        val idle = FocusTimerState()
        assertEquals(360, idle.setDuration(999).durationMinutes)
        assertEquals(360 * 60, idle.setDuration(999).secondsRemaining)
        assertEquals(1, idle.setDuration(0).durationMinutes)
        assertEquals(1 * 60, idle.setDuration(0).secondsRemaining)
    }

    @Test fun pomodoroTicksDownAndCompletesIntoShortBreak() {
        val running = FocusTimerState(durationMinutes = 2, secondsRemaining = 2 * 60).toggleRunning()
        val afterOne = running.tick()
        assertEquals(2 * 60 - 1, afterOne.state.secondsRemaining)
        assertEquals(0, afterOne.completedMinutes)
        assertTrue(afterOne.state.isRunning)

        val lastSecond = FocusTimerState(
            durationMinutes = 2,
            secondsRemaining = 1,
            isRunning = true,
            phase = TimerPhase.FOCUSING,
            completedPomodoroCount = 0
        )
        val completed = lastSecond.tick()
        assertEquals(2, completed.completedMinutes)
        assertFalse(completed.state.isRunning)
        assertEquals(TimerPhase.SHORT_BREAK, completed.state.phase)
        assertEquals(5 * 60, completed.state.secondsRemaining)
        assertEquals(1, completed.state.completedPomodoroCount)
    }

    @Test fun fourthPomodoroStartsLongBreakAndBreakTicksBackToIdle() {
        val lastSecond = FocusTimerState(
            durationMinutes = 2,
            secondsRemaining = 1,
            isRunning = true,
            phase = TimerPhase.FOCUSING,
            completedPomodoroCount = 3
        )
        val completed = lastSecond.tick()
        assertEquals(4, completed.state.completedPomodoroCount)
        assertEquals(TimerPhase.LONG_BREAK, completed.state.phase)
        assertEquals(15 * 60, completed.state.secondsRemaining)
        assertEquals(2, completed.completedMinutes)

        val breakRunning = completed.state.toggleRunning()
        assertTrue(breakRunning.isRunning)
        assertEquals(TimerPhase.LONG_BREAK, breakRunning.phase)
        val breakPaused = breakRunning.toggleRunning()
        assertFalse(breakPaused.isRunning)
        assertEquals(TimerPhase.LONG_BREAK, breakPaused.phase)
        val ended = FocusTimerState(
            phase = TimerPhase.SHORT_BREAK,
            isRunning = true,
            secondsRemaining = 1
        ).tick()
        assertEquals(TimerPhase.IDLE, ended.state.phase)
        assertFalse(ended.state.isRunning)
        assertEquals(25 * 60, ended.state.secondsRemaining)

        val skipped = completed.state.skipBreak()
        assertEquals(TimerPhase.IDLE, skipped.phase)
        assertEquals(2 * 60, skipped.secondsRemaining)
    }

    @Test fun pausingKeepsSessionAndResumingContinuesFocus() {
        val running = FocusTimerState(durationMinutes = 25).toggleRunning()
        val paused = running.copy(secondsRemaining = 20 * 60).toggleRunning()
        assertFalse(paused.isRunning)
        assertEquals(TimerPhase.PAUSED, paused.phase)
        assertEquals(20 * 60, paused.secondsRemaining)
        assertEquals(paused, paused.setMode(StudyFocusMode.COUNT_UP))
        val resumed = paused.toggleRunning()
        assertTrue(resumed.isRunning)
        assertEquals(TimerPhase.FOCUSING, resumed.phase)
        assertEquals(20 * 60, resumed.secondsRemaining)
        val settled = resumed.settle()
        assertEquals(5, settled.earnedMinutes)
    }

    @Test fun countUpTicksAndSettlesEarnedMinutes() {
        val state = FocusTimerState().setMode(StudyFocusMode.COUNT_UP).toggleRunning()
        var current = state
        repeat(125) { current = current.tick().state }
        assertEquals(125, current.countUpSeconds)

        val settled = current.settle()
        assertEquals(2, settled.earnedMinutes)
        assertFalse(settled.state.isRunning)
        assertEquals(TimerPhase.IDLE, settled.state.phase)
        assertEquals(0, settled.state.countUpSeconds)
    }

    @Test fun settlePomodoroCountsElapsedMinutesAndResets() {
        val running = FocusTimerState(durationMinutes = 25, secondsRemaining = 25 * 60).toggleRunning()
        var current = running
        repeat(90) { current = current.tick().state }
        val settled = current.settle()
        assertEquals(1, settled.earnedMinutes)
        assertFalse(settled.state.isRunning)
        assertEquals(TimerPhase.IDLE, settled.state.phase)
        assertEquals(25 * 60, settled.state.secondsRemaining)
    }

    @Test fun advanceBatchMatchesSingleTickCatchupWithoutReplay() {
        val countUp = FocusTimerState().setMode(StudyFocusMode.COUNT_UP).toggleRunning()
        val advanced = countUp.advance(7200)
        assertTrue(advanced.state.isRunning)
        assertEquals(7200, advanced.state.countUpSeconds)

        val pomodoro = FocusTimerState(
            durationMinutes = 25,
            secondsRemaining = 1,
            isRunning = true,
            phase = TimerPhase.FOCUSING,
            completedPomodoroCount = 0
        )
        val completed = pomodoro.advance(7200)
        assertFalse(completed.state.isRunning)
        assertEquals(TimerPhase.SHORT_BREAK, completed.state.phase)
        assertEquals(5 * 60, completed.state.secondsRemaining)
        assertEquals(1, completed.state.completedPomodoroCount)
        assertEquals(25, completed.completedMinutes)

        val running = FocusTimerState(durationMinutes = 25).toggleRunning()
        val mid = running.advance(60)
        assertEquals(25 * 60 - 60, mid.state.secondsRemaining)
        assertEquals(0, mid.completedMinutes)
        assertTrue(mid.state.isRunning)

        val breakState = FocusTimerState(phase = TimerPhase.SHORT_BREAK, isRunning = true, secondsRemaining = 30)
        val ended = breakState.advance(120)
        assertFalse(ended.state.isRunning)
        assertEquals(TimerPhase.IDLE, ended.state.phase)
        assertEquals(25 * 60, ended.state.secondsRemaining)
        assertEquals(0, ended.completedMinutes)
        assertEquals(running, running.advance(0).state)
    }

    @Test fun startForTaskAndResetPreserveActiveTask() {
        val started = FocusTimerState(completedPomodoroCount = 3)
            .withActiveTask("task-1")
            .startForTask("task-2")
        assertEquals("task-2", started.activeTaskId)
        assertEquals(StudyFocusMode.POMODORO, started.mode)
        assertEquals(25, started.durationMinutes)
        assertEquals(25 * 60, started.secondsRemaining)
        assertTrue(started.isRunning)
        assertEquals(TimerPhase.FOCUSING, started.phase)

        val reset = started.reset()
        assertEquals("task-2", reset.activeTaskId)
        assertFalse(reset.isRunning)
        assertEquals(TimerPhase.IDLE, reset.phase)
        assertEquals(25 * 60, reset.secondsRemaining)
    }

    @Test fun customFocusTargetReusesUnfinishedAndCreatesNewTask() {
        val tasks = listOf(
            StudyTask(id = "a", title = "背单词", semesterId = "sem"),
            StudyTask(id = "b", title = "已完成", semesterId = "sem", isCompleted = true)
        )
        val reused = resolveCustomFocusTarget(tasks, "  背单词  ", "sem", 100L)
        assertNotNull(reused)
        assertFalse(reused!!.second)
        assertEquals("a", reused.first.id)

        val created = resolveCustomFocusTarget(tasks, "高数复习", "sem", 100L)
        assertNotNull(created)
        assertTrue(created!!.second)
        assertEquals("高数复习", created.first.title)
        assertEquals("sem", created.first.semesterId)
        assertEquals(2, created.first.estimatedPomodoros)
        assertEquals(100L, created.first.createdAt)
        assertEquals(100L, created.first.updatedAt)

        assertNull(resolveCustomFocusTarget(tasks, "   ", "sem", 100L))
        val completedMatch = resolveCustomFocusTarget(
            listOf(StudyTask(id = "c", title = "已完成", isCompleted = true)),
            "已完成", "sem", 100L
        )
        assertNotNull(completedMatch)
        assertTrue(completedMatch!!.second)
    }
}
