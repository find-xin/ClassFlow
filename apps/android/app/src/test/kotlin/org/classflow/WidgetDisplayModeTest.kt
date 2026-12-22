package org.classflow

import org.classflow.data.local.WidgetData
import org.classflow.data.local.WidgetOccurrence
import org.classflow.widgets.WidgetDisplayMode
import org.junit.Assert.*
import org.junit.Test

class WidgetDisplayModeTest {
    private val sectionTimes = listOf(
        "1" to "08:30\n09:15",
        "2" to "09:20\n10:05",
        "3" to "14:30\n15:15",
        "6" to "15:20\n16:05",
        "9" to "19:00\n19:45",
        "10" to "19:55\n20:40"
    )

    private fun occ(
        id: String,
        day: Int = 1,
        start: String = "",
        end: String = "",
        week: Int = 10,
        isSchedule: Boolean = false,
        date: String = "",
        startSection: Int = 1,
        endSection: Int = 2,
        isCurrentWeek: Boolean = true
    ) = WidgetOccurrence(
        id = id,
        title = "Title $id",
        teacher = null,
        classroom = null,
        dayOfWeek = day,
        startSection = startSection,
        endSection = endSection,
        startTime = start,
        endTime = end,
        colorHex = "#4F46E5",
        isCurrentWeek = isCurrentWeek,
        isSchedule = isSchedule,
        date = date,
        weekNumber = week
    )

    private fun data(items: List<WidgetOccurrence>, currentWeek: Int = 10) =
        WidgetData(currentWeek = currentWeek, items = items, sectionTimes = sectionTimes)

    @Test fun normalizeAcceptsOnlyKnownModes() {
        assertEquals("smart", WidgetDisplayMode.normalize("smart"))
        assertEquals("coursesOnly", WidgetDisplayMode.normalize("coursesOnly"))
        assertEquals("focusedGrid", WidgetDisplayMode.normalize("focusedGrid"))
        assertEquals("coursesOnly", WidgetDisplayMode.normalize(" coursesOnly "))
        assertEquals("smart", WidgetDisplayMode.normalize("unknown"))
        assertEquals("smart", WidgetDisplayMode.normalize(""))
        assertEquals("smart", WidgetDisplayMode.normalize(null))
    }

    @Test fun normalizeTimeRangeAcceptsOnlyFullDayAndDefaultsToAuto() {
        assertEquals("auto", WidgetDisplayMode.normalizeTimeRange("auto"))
        assertEquals("fullDay", WidgetDisplayMode.normalizeTimeRange("fullDay"))
        assertEquals("fullDay", WidgetDisplayMode.normalizeTimeRange(" fullDay "))
        assertEquals("auto", WidgetDisplayMode.normalizeTimeRange("unknown"))
        assertEquals("auto", WidgetDisplayMode.normalizeTimeRange(""))
        assertEquals("auto", WidgetDisplayMode.normalizeTimeRange(null))
    }

    @Test fun fullDayTimeRangeUsesDynamicStartAndMidnightEnd() {
        assertEquals(480..1440, WidgetDisplayMode.timeRangeWindow("fullDay"))
        assertNull(WidgetDisplayMode.timeRangeWindow("auto"))
        val items = listOf(occ("morning", start = "08:30", end = "10:15"), occ("late", start = "23:30", end = "24:00"))
        assertEquals(480..1440, WidgetDisplayMode.gridMinuteWindow(items, "smart", sectionTimes, "fullDay"))
        val early = listOf(occ("early", start = "06:20", end = "07:10"), occ("late", start = "23:30", end = "24:00"))
        assertEquals(360..1440, WidgetDisplayMode.gridMinuteWindow(early, "smart", sectionTimes, "fullDay"))
        // focusedGrid ignores the auto/fullDay picker and uses the current 8-hour window (10:00 -> 08:00-16:00).
        assertEquals(480..960, WidgetDisplayMode.gridMinuteWindow(items, "focusedGrid", sectionTimes, "fullDay", nowMinutes = 600))
        // Auto range rounds to even hours covering items (08:30-10:15 .. 23:30-24:00 -> 08:00-24:00).
        assertEquals(480..1440, WidgetDisplayMode.gridMinuteWindow(items, "smart", sectionTimes, "auto"))
        assertEquals(480..1440, WidgetDisplayMode.autoTimeRangeWindow(items, sectionTimes))
        assertEquals(480..1440, WidgetDisplayMode.gridMinuteWindow(items, "coursesOnly", sectionTimes, "auto"))
        assertEquals(480..960, WidgetDisplayMode.gridMinuteWindow(items, "focusedGrid", sectionTimes, "auto", nowMinutes = 600))
        assertEquals(720..1200, WidgetDisplayMode.gridMinuteWindow(items, "focusedGrid", sectionTimes, "auto", nowMinutes = 800))
        assertEquals(960..1440, WidgetDisplayMode.gridMinuteWindow(items, "focusedGrid", sectionTimes, "auto", nowMinutes = 1200))
    }

    @Test fun filterItemsCoursesOnlyDropsSchedulesAndOtherWeeks() {
        val items = listOf(
            occ("course", start = "08:30", end = "09:15"),
            occ("schedule", start = "09:20", end = "10:05", isSchedule = true),
            occ("otherWeek", start = "10:15", end = "11:00", week = 9),
            occ("weekZero", start = "11:05", end = "11:50", week = 0),
            occ("badDay", day = 8, start = "14:30", end = "15:15")
        )
        val filtered = WidgetDisplayMode.filterItems(items, "coursesOnly", currentWeek = 10)
        assertEquals(listOf("course", "weekZero"), filtered.map { it.id })
    }

    @Test fun filterItemsFocusedGridKeepsOnlyItemsOverlappingWindow() {
        val items = listOf(
            occ("morning", start = "08:30", end = "10:15"),
            occ("midnight", start = "23:30", end = "24:00")
        )
        val filtered = WidgetDisplayMode.filterItems(items, "focusedGrid", currentWeek = 10, nowMinutes = 600)
        assertEquals(listOf("morning"), filtered.map { it.id })
    }

    @Test fun filterItemsFocusedGridUsesSectionFallbackWhenClockTimesAreMissing() {
        val times = sectionTimes + ("12" to "23:30\n24:00")
        val items = listOf(
            occ("sectionCourse", startSection = 1, endSection = 2),
            occ("lateSection", startSection = 12, endSection = 12)
        )
        val filtered = WidgetDisplayMode.filterItems(items, "focusedGrid", currentWeek = 10, sectionTimes = times, nowMinutes = 600)
        assertEquals(listOf("sectionCourse"), filtered.map { it.id })
        assertEquals(510..605, WidgetDisplayMode.resolveItemRange(items[0], times))
    }

    @Test fun focusedWindowUsesMacTimeBands() {
        assertEquals(480..960, WidgetDisplayMode.focusedTimeWindow(0))
        assertEquals(480..960, WidgetDisplayMode.focusedTimeWindow(12 * 60 + 59))
        assertEquals(720..1200, WidgetDisplayMode.focusedTimeWindow(13 * 60))
        assertEquals(720..1200, WidgetDisplayMode.focusedTimeWindow(17 * 60 + 59))
        assertEquals(960..1440, WidgetDisplayMode.focusedTimeWindow(18 * 60))
        assertEquals(960..1440, WidgetDisplayMode.focusedTimeWindow(23 * 60 + 59))
    }

    @Test fun focusedWindowLabelsFollowMacCopy() {
        assertEquals("上午–午后", WidgetDisplayMode.focusedWindowLabel(10 * 60))
        assertEquals("午后–傍晚", WidgetDisplayMode.focusedWindowLabel(15 * 60))
        assertEquals("傍晚–夜间", WidgetDisplayMode.focusedWindowLabel(20 * 60))
        assertEquals(480..960, WidgetDisplayMode.focusedWindowFor(emptyList(), 600))
    }

    @Test fun todayItemsPrefersExactDateMatchesAndSortsByStartTime() {
        val items = listOf(
            occ("late", start = "14:00", end = "15:40", date = "2026-12-20", day = 1),
            occ("early", start = "08:30", end = "10:15", date = "2026-12-20", day = 1),
            occ("otherDate", start = "09:00", end = "10:00", date = "2026-12-21", day = 1),
            occ("oldWeek", start = "07:00", end = "08:00", date = "2026-12-20", day = 1, isCurrentWeek = false)
        )
        val result = WidgetDisplayMode.todayItems(data(items), "2026-12-20", todayWeekday = 1)
        assertEquals(listOf("early", "late"), result.map { it.id })
    }

    @Test fun todayItemsDatedCacheWithoutMatchDoesNotFallBackToWeekday() {
        val items = listOf(
            occ("otherDate", start = "09:00", end = "10:00", date = "2026-12-21", day = 1)
        )
        val result = WidgetDisplayMode.todayItems(data(items), "2026-12-20", todayWeekday = 1)
        assertTrue(result.isEmpty())
    }

    @Test fun todayItemsFallsBackToWeekAndWeekdayWhenNoDatesCached() {
        val items = listOf(
            occ("second", start = "10:15", end = "11:00", day = 3),
            occ("first", start = "08:30", end = "09:15", day = 3),
            occ("otherDay", start = "08:00", end = "09:00", day = 4),
            occ("otherWeek", start = "08:00", end = "09:00", day = 3, week = 9),
            occ("weekZero", start = "09:20", end = "10:05", day = 3, week = 0)
        )
        val result = WidgetDisplayMode.todayItems(data(items), "2026-12-20", todayWeekday = 3)
        assertEquals(listOf("first", "weekZero", "second"), result.map { it.id })
    }

    @Test fun filterDataForModeKeepsMetadataAndClipsItems() {
        val source = data(
            listOf(
                occ("course", start = "09:00", end = "10:00"),
                occ("schedule", start = "09:30", end = "10:30", isSchedule = true),
                occ("midnight", start = "23:30", end = "24:00")
            )
        )
        val coursesOnly = WidgetDisplayMode.filterDataForMode(source, "coursesOnly")
        assertEquals(10, coursesOnly.currentWeek)
        assertEquals(sectionTimes, coursesOnly.sectionTimes)
        assertEquals(listOf("course", "midnight"), coursesOnly.items.map { it.id })

        // Focused grid filters to the active window and suppresses events overlapping a course.
        val focused = WidgetDisplayMode.filterDataForMode(source, "focusedGrid", nowMinutes = 600)
        assertEquals(listOf("course"), focused.items.map { it.id })
    }

    @Test fun resolveItemRangePrefersClockTimesAndRejectsInvalidRanges() {
        val item = occ("mixed", start = "08:30", end = "10:15", startSection = 9, endSection = 10)
        assertEquals(510..615, WidgetDisplayMode.resolveItemRange(item, sectionTimes))
        assertNull(WidgetDisplayMode.resolveItemRange(occ("bad", start = "10:00", end = "09:00")))
    }

    @Test fun smartAndFocusedGridSuppressEventsOverlappingCourses() {
        val items = listOf(
            occ("course", day = 1, start = "10:15", end = "11:50"),
            occ("overlap", day = 1, start = "11:00", end = "12:00", isSchedule = true),
            occ("adjacent", day = 1, start = "12:00", end = "13:00", isSchedule = true),
            occ("otherDay", day = 2, start = "10:30", end = "11:30", isSchedule = true)
        )
        val smart = WidgetDisplayMode.filterItems(items, "smart", currentWeek = 10)
        assertEquals(listOf("course", "adjacent", "otherDay"), smart.map { it.id })
        val focused = WidgetDisplayMode.filterItems(items, "focusedGrid", currentWeek = 10, nowMinutes = 600)
        assertEquals(listOf("course", "adjacent", "otherDay"), focused.map { it.id })
        assertEquals(
            listOf("course", "adjacent", "otherDay"),
            WidgetDisplayMode.suppressEventsOverlappingCourses(items, emptyList()).map { it.id }
        )
    }
}
