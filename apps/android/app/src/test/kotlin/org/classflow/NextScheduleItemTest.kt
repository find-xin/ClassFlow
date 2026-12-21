package org.classflow

import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.TimelineItem
import org.classflow.notifications.NextScheduleItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class NextScheduleItemTest {
    private val today = LocalDate.of(2026, 12, 21)
    private fun item(id: String, start: String, end: String, event: Boolean = false) = TimelineItem(
        id = id,
        title = id,
        date = today.toString(),
        dayOfWeek = 1,
        startSection = 1,
        endSection = 2,
        startTime = start,
        endTime = end,
        calendarEventId = if (event) "evt-$id" else null
    )

    @Test fun picksLaterScheduleEventAfterCourseEnds() {
        val course = item("程序分析与安全", "14:30", "16:05")
        val dinner = item("晚餐", "17:30", "18:00", event = true)
        val pick = NextScheduleItem.pick(listOf(course, dinner), today, 16 * 60 + 16)
        assertEquals("晚餐", pick?.item?.title)
        assertFalse(pick!!.isOngoing)
        assertEquals(74, pick.startsInMinutes)
    }

    @Test fun suppressesEventOverlappingCourseAndPrefersImminentNext() {
        val event = item("技术学习与实践", "13:00", "15:00", event = true)
        val course = item("程序分析与安全", "14:30", "16:05")
        val at13 = NextScheduleItem.pick(listOf(event, course), today, 13 * 60 + 30)
        assertEquals("程序分析与安全", at13?.item?.title)
        assertEquals(60, at13!!.startsInMinutes)
        val at15 = NextScheduleItem.pick(listOf(event, course), today, 15 * 60)
        assertEquals("程序分析与安全", at15?.item?.title)
        assertTrue(at15!!.isOngoing)
        assertEquals(65, at15.remainingMinutes)
        // Within 15 minutes of the next item, show the next one instead of the ongoing item.
        val soon = item("紧接着的课程", "15:10", "16:00")
        val pick = NextScheduleItem.pick(listOf(course, soon), today, 15 * 60 + 2)
        assertEquals("紧接着的课程", pick?.item?.title)
        assertEquals(8, pick!!.startsInMinutes)
    }

    @Test fun ignoresCancelledAllDayAndOtherDays() {
        val cancelled = item("cancelled", "17:00", "18:00").copy(status = OccurrenceStatus.CANCELLED)
        val allDay = item("allday", "00:00", "23:59", event = true).copy(isAllDay = true)
        val tomorrow = item("tomorrow", "09:00", "10:00").copy(date = today.plusDays(1).toString())
        assertEquals(null, NextScheduleItem.pick(listOf(cancelled, allDay, tomorrow), today, 8 * 60))
    }
}
