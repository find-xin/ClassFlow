package org.classflow

import org.classflow.notifications.ReminderAlarmChanges
import org.junit.Assert.*
import org.junit.Test

class ReminderAlarmChangesTest {
    @Test fun unchangedAlarmsAreNotRescheduledWhenOneItemChanges() {
        val old = mapOf("retained" to 100L, "moved" to 200L, "removed" to 300L)
        val new = mapOf("retained" to 100L, "moved" to 240L, "added" to 400L)
        val changes = ReminderAlarmChanges.diff(old, new, rearm = false)
        assertEquals(setOf("removed"), changes.cancel)
        assertEquals(mapOf("moved" to 240L, "added" to 400L), changes.schedule)
    }

    @Test fun systemResetRearmsFutureAlarmsAndEmptyPlanCancelsPreviousAlarms() {
        val scheduled = mapOf("event" to 100L, ReminderAlarmChanges.REFRESH_KEY to 200L)
        assertEquals(scheduled, ReminderAlarmChanges.diff(scheduled, scheduled, rearm = true).schedule)
        val disabled = ReminderAlarmChanges.diff(scheduled, emptyMap(), rearm = false)
        assertEquals(scheduled.keys, disabled.cancel)
        assertTrue(disabled.schedule.isEmpty())
    }

    @Test fun dataChangesDoNotPostponeMaintenanceButClockChangesCanInvalidateIt() {
        val day = 86_400_000L
        val first = ReminderAlarmChanges.nextRefresh(null, 100L)
        assertEquals(first, ReminderAlarmChanges.nextRefresh(first, 200L))
        assertEquals(first + day, ReminderAlarmChanges.nextRefresh(first, first))
        assertEquals(day, ReminderAlarmChanges.nextRefresh(first, 0))
    }
}
