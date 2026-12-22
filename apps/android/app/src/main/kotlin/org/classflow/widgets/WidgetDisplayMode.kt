package org.classflow.widgets

import org.classflow.data.local.WidgetData
import org.classflow.data.local.WidgetOccurrence

object WidgetDisplayMode {
    const val SMART = "smart"
    const val COURSES_ONLY = "coursesOnly"
    const val FOCUSED_GRID = "focusedGrid"
    const val TIME_RANGE_AUTO = "auto"
    const val TIME_RANGE_FULL_DAY = "fullDay"
    const val FULL_DAY_START_MINUTE = 480
    const val FULL_DAY_END_MINUTE = 1440


    fun normalize(raw: String?): String {
        val value = raw?.trim()
        return when (value) {
            COURSES_ONLY -> COURSES_ONLY
            FOCUSED_GRID -> FOCUSED_GRID
            else -> SMART
        }
    }

    fun normalizeTimeRange(raw: String?): String {
        val value = raw?.trim()
        return if (value == TIME_RANGE_FULL_DAY) TIME_RANGE_FULL_DAY else TIME_RANGE_AUTO
    }

    fun timeRangeWindow(mode: String?): IntRange? =
        if (normalizeTimeRange(mode) == TIME_RANGE_FULL_DAY) {
            FULL_DAY_START_MINUTE..FULL_DAY_END_MINUTE
        } else null

    /** Mirrors macOS WidgetWeekLayoutEngine fullDay: dynamic 06:00–08:00 start, fixed 24:00 end. */
    fun fullDayWindow(
        items: List<WidgetOccurrence>,
        sectionTimes: List<Pair<String, String>> = emptyList()
    ): IntRange {
        val ranges = items.mapNotNull { resolveItemRange(it, sectionTimes) }
        if (ranges.isEmpty()) return FULL_DAY_START_MINUTE..FULL_DAY_END_MINUTE
        val earliest = ranges.minOf { it.first }
        val startHour = maxOf(6, minOf(8, (earliest / 120) * 2))
        return startHour * 60..FULL_DAY_END_MINUTE
    }

    fun gridMinuteWindow(
        items: List<WidgetOccurrence>,
        mode: String,
        sectionTimes: List<Pair<String, String>> = emptyList(),
        timeRangeMode: String? = null,
        nowMinutes: Int = -1
    ): IntRange? {
        // macOS focusedGrid always centers on the current 8-hour window and ignores the
        // auto/fullDay picker, which only affects Smart / CoursesOnly grids.
        if (normalize(mode) == FOCUSED_GRID) return focusedTimeWindow(resolveNow(nowMinutes))
        if (normalizeTimeRange(timeRangeMode) == TIME_RANGE_FULL_DAY) return fullDayWindow(items, sectionTimes)
        return autoTimeRangeWindow(items, sectionTimes)
    }

    /** Mirrors macOS WidgetWeekLayoutEngine.focusedWindowRange(forMinutes:). */
    fun focusedTimeWindow(nowMinutes: Int): IntRange = when {
        nowMinutes < 13 * 60 -> 480..960
        nowMinutes < 18 * 60 -> 720..1200
        else -> 960..1440
    }

    fun focusedWindowLabel(nowMinutes: Int): String = when {
        nowMinutes < 13 * 60 -> "上午–午后"
        nowMinutes < 18 * 60 -> "午后–傍晚"
        else -> "傍晚–夜间"
    }

    private fun resolveNow(nowMinutes: Int): Int =
        if (nowMinutes >= 0) nowMinutes else java.time.LocalTime.now().let { it.hour * 60 + it.minute }

    /** Mirrors macOS computeTimeRange(.auto): even-hour bounds covering the items, at least 08:00–20:00. */
    fun autoTimeRangeWindow(
        items: List<WidgetOccurrence>,
        sectionTimes: List<Pair<String, String>> = emptyList()
    ): IntRange {
        val sections = parseSectionRanges(sectionTimes)
        val ranges = items.mapNotNull { resolveItemRange(it, sections) }
        if (ranges.isEmpty()) return 480..1200
        val earliest = ranges.minOf { it.first }
        val latest = ranges.maxOf { it.last }
        val startHour = maxOf(6, minOf(8, (earliest / 120) * 2))
        val endHour = minOf(24, maxOf(20, ((latest + 119) / 120) * 2))
        return startHour * 60..endHour * 60
    }

    fun resolveItemRange(
        item: WidgetOccurrence,
        sectionTimes: List<Pair<String, String>> = emptyList()
    ): IntRange? = resolveItemRange(item, parseSectionRanges(sectionTimes))

    private fun resolveItemRange(
        item: WidgetOccurrence,
        sections: Map<Int, Pair<Int, Int>>
    ): IntRange? {
        val start = WidgetWeekLayout.minutes(item.startTime) ?: sections[item.startSection]?.first
        val end = WidgetWeekLayout.minutes(item.endTime) ?: sections[item.endSection]?.second
        if (start == null || end == null || end <= start) return null
        return start..end
    }

    fun filterItems(
        items: List<WidgetOccurrence>,
        mode: String,
        currentWeek: Int,
        sectionTimes: List<Pair<String, String>> = emptyList(),
        nowMinutes: Int = -1
    ): List<WidgetOccurrence> {
        val normalized = normalize(mode)
        val base = items.filter {
            it.dayOfWeek in 1..7 && it.isCurrentWeek && !it.isCancelled &&
                (it.weekNumber == currentWeek || it.weekNumber == 0)
        }
        if (normalized == COURSES_ONLY) return base.filter { !it.isSchedule }
        val suppressed = suppressEventsOverlappingCourses(base, sectionTimes)
        if (normalized != FOCUSED_GRID) return suppressed

        val window = focusedTimeWindow(resolveNow(nowMinutes))
        val sections = parseSectionRanges(sectionTimes)
        return suppressed.filter { item ->
            val range = resolveItemRange(item, sections)
            range == null || (range.first < window.last && range.last > window.first)
        }
    }

    /**
     * Mirrors macOS WidgetWeekLayoutEngine.suppressingEventsOverlappingCourses:
     * timetable/course cards stay intact and routine calendar events overlapping a course
     * on the same day are omitted from the week grid.
     */
    fun suppressEventsOverlappingCourses(
        items: List<WidgetOccurrence>,
        sectionTimes: List<Pair<String, String>> = emptyList()
    ): List<WidgetOccurrence> {
        val sections = parseSectionRanges(sectionTimes)
        val courses = items.filter { !it.isSchedule }
        if (courses.isEmpty()) return items
        val courseRanges = courses.map { it to resolveItemRange(it, sections) }
        return items.filter { item ->
            if (!item.isSchedule) return@filter true
            val range = resolveItemRange(item, sections) ?: return@filter true
            courseRanges.none { (course, courseRange) ->
                course.dayOfWeek == item.dayOfWeek &&
                    courseRange != null &&
                    courseRange.first < range.last && courseRange.last > range.first
            }
        }
    }

    fun filterDataForMode(data: WidgetData, mode: String, nowMinutes: Int = -1): WidgetData =
        data.copy(items = filterItems(data.items, mode, data.currentWeek, data.sectionTimes, nowMinutes))

    fun focusedWindowFor(items: List<WidgetOccurrence>, nowMinutes: Int = -1): IntRange =
        focusedTimeWindow(resolveNow(nowMinutes))

    fun todayItems(data: WidgetData, todayDateStr: String, todayWeekday: Int): List<WidgetOccurrence> {
        val hasDatedItems = data.items.any { it.date.isNotBlank() }
        val raw = if (hasDatedItems) {
            data.items.filter { it.date == todayDateStr && it.isCurrentWeek && !it.isCancelled }
        } else {
            data.items.filter {
                it.dayOfWeek in 1..7 &&
                    (it.weekNumber == data.currentWeek || it.weekNumber == 0) &&
                    it.dayOfWeek == todayWeekday &&
                    it.isCurrentWeek && !it.isCancelled
            }
        }
        return raw.sortedWith(
            compareBy<WidgetOccurrence> { startSortKey(it) }
                .thenBy { endSortKey(it) }
                .thenBy { it.id }
        )
    }

    private fun startSortKey(item: WidgetOccurrence): Int =
        WidgetWeekLayout.minutes(item.startTime) ?: (item.startSection * 60)

    private fun endSortKey(item: WidgetOccurrence): Int =
        WidgetWeekLayout.minutes(item.endTime) ?: (item.endSection * 60)

    private fun parseSectionRanges(
        sectionTimes: List<Pair<String, String>>
    ): Map<Int, Pair<Int, Int>> {
        val result = mutableMapOf<Int, Pair<Int, Int>>()
        for ((label, times) in sectionTimes) {
            val number = label.trim().toIntOrNull() ?: continue
            val parts = times.lines()
            val start = parts.firstOrNull()?.let(WidgetWeekLayout::minutes) ?: continue
            val end = parts.getOrNull(1)?.let(WidgetWeekLayout::minutes) ?: continue
            if (end > start) result[number] = start to end
        }
        return result
    }
}
