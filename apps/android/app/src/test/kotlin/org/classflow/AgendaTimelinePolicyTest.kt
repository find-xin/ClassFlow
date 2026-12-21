package org.classflow

import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.TimelineItem
import org.classflow.ui.agenda.AgendaTimelinePolicy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AgendaTimelinePolicyTest {

    private fun item(
        id: String,
        start: String?,
        end: String?,
        day: Int = 1,
        allDay: Boolean = false,
        cancelled: Boolean = false,
        currentWeek: Boolean = true
    ) = TimelineItem(
        id = id,
        title = id,
        date = "2026-12-21",
        dayOfWeek = day,
        startSection = 1,
        endSection = 1,
        startTime = start,
        endTime = end,
        isCurrentWeek = currentWeek,
        status = if (cancelled) OccurrenceStatus.CANCELLED else OccurrenceStatus.NORMAL,
        isAllDay = allDay
    )

    @Test
    fun sortedUsesConcreteClocksNotSections() {
        val items = listOf(
            item("deep-work", "09:00", "11:30"),
            item("breakfast", "08:00", "08:45"),
            item("lunch", "11:30", "13:00"),
            item("tech", "13:00", "15:00")
        )
        assertEquals(
            listOf("breakfast", "deep-work", "lunch", "tech"),
            AgendaTimelinePolicy.sorted(items).map { it.id }
        )
    }

    @Test
    fun sortedPutsAllDayFirstAndHandlesMissingTimes() {
        val items = listOf(
            item("timed", "09:00", "10:00"),
            item("all-day", null, null, allDay = true),
            item("no-time", null, null)
        )
        assertEquals(
            listOf("all-day", "timed", "no-time"),
            AgendaTimelinePolicy.sorted(items).map { it.id }
        )
    }

    @Test
    fun heroPrefersOngoingOverNextAndIgnoresAllDayAndCancelled() {
        val items = listOf(
            item("ongoing", "09:00", "11:30"),
            item("next", "11:30", "13:00"),
            item("all-day", null, null, allDay = true),
            item("cancelled", "09:30", "10:30", cancelled = true),
            item("tomorrow", "10:00", "11:00", day = 2)
        )
        assertEquals(
            "ongoing",
            AgendaTimelinePolicy.heroItem(items, todayWeekday = 1, nowMinutes = 10 * 60 + 15)?.id
        )
        assertEquals(
            "next",
            AgendaTimelinePolicy.heroItem(items, todayWeekday = 1, nowMinutes = 11 * 60 + 40)?.id
        )
        // After every timed item ended and no upcoming item remains, macOS shows the empty hero state.
        val completedOnly = listOf(item("done", "08:00", "09:00"))
        assertNull(AgendaTimelinePolicy.heroItem(completedOnly, todayWeekday = 1, nowMinutes = 10 * 60))
    }

    @Test
    fun clockParserAcceptsFullTimestampsAndRejectsInvalidValues() {
        assertEquals(9 * 60 + 5, AgendaTimelinePolicy.clockMinutes("09:05"))
        assertEquals(9 * 60 + 5, AgendaTimelinePolicy.clockMinutes("2026-12-21T09:05:00"))
        assertEquals(9 * 60 + 5, AgendaTimelinePolicy.clockMinutes("2026-12-21 09:05"))
        assertNull(AgendaTimelinePolicy.clockMinutes("24:00"))
        assertNull(AgendaTimelinePolicy.clockMinutes("bad"))
        assertNull(AgendaTimelinePolicy.clockMinutes(null))
    }
}
