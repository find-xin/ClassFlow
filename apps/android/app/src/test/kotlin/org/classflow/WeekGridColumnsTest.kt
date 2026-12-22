package org.classflow

import org.classflow.ui.timetable.computeWeekGridColumns
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WeekGridColumnsTest {
    @Test fun tabletWidthFillsAllSevenDaysWithoutScrolling() {
        val columns = computeWeekGridColumns(availableWidthDp = 1168f, dayCount = 7)
        assertFalse(columns.needsHorizontalScroll)
        assertEquals((1168f - 24f) / 7f, columns.columnWidthDp, 0.01f)
        assertEquals(1168f, columns.contentWidthDp, 0.01f)
    }

    @Test fun compactWidthKeepsReadableColumnsAndScrolls() {
        val columns = computeWeekGridColumns(availableWidthDp = 358f, dayCount = 7)
        assertTrue(columns.needsHorizontalScroll)
        assertEquals(88f, columns.columnWidthDp, 0.01f)
        assertEquals(88f * 7f + 24f, columns.contentWidthDp, 0.01f)
    }

    @Test fun singleDayUsesWholeAvailableWidth() {
        val columns = computeWeekGridColumns(availableWidthDp = 358f, dayCount = 1)
        assertFalse(columns.needsHorizontalScroll)
        assertEquals(358f, columns.columnWidthDp, 0.01f)
        assertEquals(358f, columns.contentWidthDp, 0.01f)
    }

    @Test fun exactMinimumColumnFitDoesNotScroll() {
        val available = 88f * 7f + 24f
        val columns = computeWeekGridColumns(availableWidthDp = available, dayCount = 7)
        assertFalse(columns.needsHorizontalScroll)
        assertEquals(88f, columns.columnWidthDp, 0.01f)
    }

    @Test fun largeFontScaleWidensMinimumColumns() {
        val columns = computeWeekGridColumns(availableWidthDp = 581f, dayCount = 7, minColumnWidthDp = 88f * 1.4f)
        assertTrue(columns.needsHorizontalScroll)
        assertEquals(88f * 1.4f, columns.columnWidthDp, 0.01f)
    }
}
