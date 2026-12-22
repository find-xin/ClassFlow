package org.classflow.data.local

import org.classflow.data.model.WeekPatternType

/**
 * Shared week-pattern semantics mirroring macOS `WeekPattern`:
 * startWeek/endWeek bound every non-custom pattern; customWeeks only drives CUSTOM.
 */
object WeekPatternRules {
    data class CanonicalWeekPattern(
        val type: WeekPatternType,
        val startWeek: Int,
        val endWeek: Int,
        val customWeeks: List<Int>
    )

    fun expandedWeeks(
        type: WeekPatternType,
        startWeek: Int,
        endWeek: Int,
        customWeeks: List<Int>,
        totalWeeks: Int = 60
    ): Set<Int> {
        if (totalWeeks < 1) return emptySet()
        val safeStart = startWeek.coerceAtLeast(1)
        val safeEnd = maxOf(safeStart, endWeek)
        if (type == WeekPatternType.CUSTOM) {
            return customWeeks.filter { it in 1..totalWeeks }.toSet()
        }
        val upper = minOf(safeEnd, totalWeeks)
        if (safeStart > upper) return emptySet()
        return when (type) {
            WeekPatternType.ALL -> (safeStart..upper).toSet()
            WeekPatternType.ODD -> (safeStart..upper).filter { it % 2 == 1 }.toSet()
            WeekPatternType.EVEN -> (safeStart..upper).filter { it % 2 == 0 }.toSet()
            WeekPatternType.CUSTOM -> emptySet()
        }
    }

    fun isActive(
        type: WeekPatternType,
        startWeek: Int,
        endWeek: Int,
        customWeeks: List<Int>,
        weekNumber: Int,
        totalWeeks: Int = 60
    ): Boolean {
        if (weekNumber < 1 || weekNumber > totalWeeks) return false
        if (type == WeekPatternType.CUSTOM) {
            return customWeeks.contains(weekNumber)
        }
        val safeStart = startWeek.coerceAtLeast(1)
        val upper = minOf(maxOf(safeStart, endWeek), totalWeeks)
        if (weekNumber < safeStart || weekNumber > upper) return false
        return when (type) {
            WeekPatternType.ALL -> true
            WeekPatternType.ODD -> weekNumber % 2 == 1
            WeekPatternType.EVEN -> weekNumber % 2 == 0
            WeekPatternType.CUSTOM -> false
        }
    }

    /** Matches Swift `WeekPattern.canonicalized(from:)`. */
    fun canonicalize(weeks: Collection<Int>): CanonicalWeekPattern {
        val sorted = weeks.filter { it >= 1 }.distinct().sorted()
        if (sorted.isEmpty()) {
            return CanonicalWeekPattern(WeekPatternType.CUSTOM, 1, 30, emptyList())
        }
        val first = sorted.first()
        val last = sorted.last()
        if (sorted.size >= 2) {
            if (last - first == sorted.size - 1) {
                return CanonicalWeekPattern(WeekPatternType.ALL, first, last, emptyList())
            }
            if (sorted.all { it % 2 == 1 } && last - first == (sorted.size - 1) * 2) {
                return CanonicalWeekPattern(WeekPatternType.ODD, first, last, emptyList())
            }
            if (sorted.all { it % 2 == 0 } && last - first == (sorted.size - 1) * 2) {
                return CanonicalWeekPattern(WeekPatternType.EVEN, first, last, emptyList())
            }
        }
        return CanonicalWeekPattern(WeekPatternType.CUSTOM, first, last, sorted)
    }
}
