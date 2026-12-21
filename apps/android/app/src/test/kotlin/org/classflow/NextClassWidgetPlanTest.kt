package org.classflow

import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.TimelineItem
import org.classflow.widgets.NextClassWidgetPlan
import org.junit.Assert.*
import org.junit.Test
import java.time.ZonedDateTime

class NextClassWidgetPlanTest {
    private fun now(time: String) = ZonedDateTime.parse("2026-11-07T$time:00+08:00[Asia/Shanghai]")
    private fun item(id: String, start: String, end: String, section: Int = 1) =
        TimelineItem(id = id, title = id, date = "2026-11-07", dayOfWeek = 6, startSection = section,
            endSection = section, startTime = start, endTime = end)

    @Test fun advancesAtExactStartAndEndRegardlessOfSectionOrder() {
        val items = listOf(item("late", "12:00", "13:00", 1), item("early", "08:00", "09:00", 4),
            item("middle", "09:00", "10:00", 3))
        fun check(time: String, ids: List<String>, refresh: String) {
            val plan = NextClassWidgetPlan.build(items, now(time))
            assertEquals(ids, plan.entries.map { it.item.id })
            assertEquals(now(refresh).toInstant(), plan.refreshAt)
        }
        check("07:59", listOf("early", "middle"), "08:00")
        check("08:00", listOf("early", "middle"), "09:00")
        check("09:00", listOf("middle", "late"), "10:00")
        check("10:00", listOf("late"), "12:00")
        val ended = NextClassWidgetPlan.build(items, now("13:00"))
        assertTrue(ended.entries.isEmpty())
        assertTrue(ended.hasTodayItems)
        assertEquals(now("00:00").plusDays(1).toInstant(), ended.refreshAt)
    }

    @Test fun overlappingCurrentItemsDoNotDisplaceTheNextFutureItem() {
        val items = listOf(item("current", "08:00", "10:00"), item("overlap", "08:30", "10:30"), item("next", "11:00", "12:00"))
        val plan = NextClassWidgetPlan.build(items, now("09:00"))
        assertEquals(listOf("current", "next"), plan.entries.map { it.item.id })
        assertEquals(now("10:00").toInstant(), plan.refreshAt)
        assertEquals(listOf("overlap", "next"), NextClassWidgetPlan.build(items, now("10:00")).entries.map { it.item.id })
    }

    @Test fun ignoresCancelledOtherDayInactiveAndInvalidItems() {
        val items = listOf(item("cancelled", "08:00", "09:00").copy(status = OccurrenceStatus.CANCELLED),
            item("tomorrow", "08:00", "09:00").copy(date = "2026-11-08"),
            item("inactive", "08:00", "09:00").copy(isCurrentWeek = false),
            item("invalid", "08:00", "07:00"))
        val plan = NextClassWidgetPlan.build(items, now("07:00"))
        assertFalse(plan.hasTodayItems)
        assertTrue(plan.entries.isEmpty())
        assertEquals(now("00:00").plusDays(1).toInstant(), plan.refreshAt)
    }

    @Test fun suppressesScheduleEventOverlappingCourseLikeMac() {
        val event = item("event", "13:00", "15:00").copy(calendarEventId = "evt-1")
        val course = item("course", "14:30", "16:05")
        val plan = NextClassWidgetPlan.build(listOf(event, course), now("13:30"))
        assertEquals(listOf("course"), plan.entries.map { it.item.id })
        assertEquals(now("14:30").toInstant(), plan.refreshAt)

        val nonOverlapping = item("event2", "13:00", "14:00").copy(calendarEventId = "evt-2")
        val both = NextClassWidgetPlan.build(listOf(nonOverlapping, course), now("13:30"))
        assertEquals(listOf("event2", "course"), both.entries.map { it.item.id })
    }

    @Test fun allDayEndsAtLocalMidnightAcrossDaylightSavingChange() {
        val dst = ZonedDateTime.parse("2026-11-01T23:59:00-05:00[America/New_York]")
        val allDay = item("all-day", "00:00", "23:59").copy(date = "2026-11-01", isAllDay = true)
        val plan = NextClassWidgetPlan.build(listOf(allDay), dst)
        assertEquals("all-day", plan.entries.single().item.id)
        assertEquals(dst.toLocalDate().plusDays(1).atStartOfDay(dst.zone).toInstant(), plan.refreshAt)
    }
}
