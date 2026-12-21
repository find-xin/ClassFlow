package org.classflow

import org.classflow.notifications.FocusNotificationPlan
import org.classflow.notifications.ReminderOptions
import org.classflow.notifications.ReminderSettingsSnapshot
import org.classflow.notifications.ReminderSnooze
import org.classflow.notifications.ReminderSounds
import org.classflow.ui.state.FocusTimerState
import org.classflow.ui.state.StudyFocusMode
import org.classflow.ui.state.TimerPhase
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class Build86NotificationParityTest {
    @Test fun focusPlanCoversPomodoroPauseCountUpAndBreaks() {
        val now = 1_000_000L
        val idle = FocusTimerState()
        assertFalse(FocusNotificationPlan.build(idle, null, now).isActive)

        val running = FocusTimerState(
            mode = StudyFocusMode.POMODORO,
            phase = TimerPhase.FOCUSING,
            durationMinutes = 25,
            secondsRemaining = 1500,
            isRunning = true
        )
        val runningModel = FocusNotificationPlan.build(running, "操作系统原理", now)
        assertTrue(runningModel.isActive)
        assertEquals("操作系统原理", runningModel.title)
        assertEquals("专注中 · 剩余时间", runningModel.text)
        assertTrue(runningModel.usesChronometer)
        assertTrue(runningModel.countDown)
        assertEquals(now + 1_500_000L, runningModel.chronometerBaseAt)
        assertEquals("暂停", runningModel.toggleLabel)
        assertEquals("结算", runningModel.settleLabel)

        val paused = running.copy(isRunning = false, phase = TimerPhase.PAUSED, secondsRemaining = 900)
        val pausedModel = FocusNotificationPlan.build(paused, "操作系统原理", now)
        assertEquals("已暂停 · 剩余 15:00", pausedModel.text)
        assertFalse(pausedModel.usesChronometer)
        assertEquals("继续", pausedModel.toggleLabel)

        val countUp = FocusTimerState(
            mode = StudyFocusMode.COUNT_UP,
            phase = TimerPhase.FOCUSING,
            countUpSeconds = 70,
            isRunning = true
        )
        val countModel = FocusNotificationPlan.build(countUp, null, now)
        assertEquals("正向计时", countModel.title)
        assertEquals("正向计时 · 已专注时间", countModel.text)
        assertFalse(countModel.countDown)
        assertEquals(now - 70_000L, countModel.chronometerBaseAt)

        val shortBreak = running.copy(
            isRunning = true,
            phase = TimerPhase.SHORT_BREAK,
            secondsRemaining = 300
        )
        val breakModel = FocusNotificationPlan.build(shortBreak, "操作系统原理", now)
        assertEquals("短休息", breakModel.title)
        assertEquals("休息中 · 剩余时间", breakModel.text)
        assertEquals("跳过休息", breakModel.settleLabel)
        assertTrue(breakModel.isBreak)

        val longBreak = shortBreak.copy(phase = TimerPhase.LONG_BREAK, secondsRemaining = 900)
        assertEquals("长休息", FocusNotificationPlan.build(longBreak, null, now).title)
    }

    @Test fun snoozeKeyAndSoundChannelKeysAreStable() {
        assertEquals("classflow_task_1_snooze_5m_1234", ReminderSnooze.snoozeKey("classflow_task_1", 5, 1234))
        assertEquals(1234L + 5 * 60_000L, ReminderSnooze.fireAt(5, 1234))
        assertEquals(1234L + 60_000L, ReminderSnooze.fireAt(0, 1234))

        assertEquals("def", ReminderSounds.channelKey(null))
        assertEquals("def", ReminderSounds.channelKey("default"))
        assertEquals("silent", ReminderSounds.channelKey("silent"))
        val custom = ReminderSounds.channelKey("content://settings/system/notification_sound")
        assertNotEquals("def", custom)
        assertNotEquals("silent", custom)
        assertEquals(custom, ReminderSounds.channelKey("content://settings/system/notification_sound"))
    }

    @Test fun reminderSettingsDefaultsMirrorMacAndMapToOptions() {
        val defaults = ReminderSettingsSnapshot()
        assertTrue(defaults.courses)
        assertEquals(15, defaults.lead)
        assertTrue(defaults.courseStartAlert)
        assertTrue(defaults.calendarAlerts)
        assertEquals(15, defaults.calendarDefaultLead)
        assertEquals(8, defaults.allDayHour)
        assertEquals(30, defaults.allDayMinute)
        assertTrue(defaults.taskAlerts)
        assertEquals(30, defaults.taskLead)
        assertTrue(defaults.dailyBriefing)
        assertEquals(7, defaults.briefingHour)
        assertEquals(30, defaults.briefingMinute)
        assertEquals("default", defaults.soundId)

        val options = defaults.copy(
            lead = 10,
            calendarDefaultLead = 5,
            taskLead = 0,
            briefingHour = 6,
            briefingMinute = 15
        ).toOptions()
        assertEquals(ReminderOptions(
            courseEnabled = true,
            courseOffset = 10,
            courseStartAlert = true,
            calendarEnabled = true,
            defaultCalendarOffset = 5,
            allDayHour = 8,
            allDayMinute = 30,
            taskEnabled = true,
            taskOffset = 0,
            dailyBriefingEnabled = true,
            briefingHour = 6,
            briefingMinute = 15
        ), options)
    }
}
