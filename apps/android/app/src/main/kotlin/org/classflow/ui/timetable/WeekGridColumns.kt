package org.classflow.ui.timetable

/**
 * Horizontal sizing for the week grid. Narrow windows keep a readable minimum
 * day-column width and scroll horizontally instead of squeezing all days.
 */
data class WeekGridColumns(
    val columnWidthDp: Float,
    val contentWidthDp: Float,
    val needsHorizontalScroll: Boolean
)

fun computeWeekGridColumns(
    availableWidthDp: Float,
    dayCount: Int,
    minColumnWidthDp: Float = 88f,
    gapDp: Float = 4f
): WeekGridColumns {
    if (dayCount <= 0) return WeekGridColumns(0f, 0f, false)
    val gaps = gapDp * (dayCount - 1)
    val evenWidth = (availableWidthDp - gaps).coerceAtLeast(0f) / dayCount
    val columnWidth = maxOf(evenWidth, minColumnWidthDp)
    val contentWidth = columnWidth * dayCount + gaps
    return WeekGridColumns(
        columnWidthDp = columnWidth,
        contentWidthDp = contentWidth,
        needsHorizontalScroll = contentWidth > availableWidthDp + 0.5f
    )
}
