package org.classflow.notifications

internal object ReminderAlarmChanges {
    const val REFRESH_KEY = "__refresh__"
    private const val DAY_MILLIS = 24 * 60 * 60_000L

    data class Changes(val cancel: Set<String>, val schedule: Map<String, Long>)

    fun diff(previous: Map<String, Long>, desired: Map<String, Long>, rearm: Boolean): Changes =
        Changes(previous.keys - desired.keys, desired.filter { (key, time) -> rearm || previous[key] != time })

    fun nextRefresh(previous: Long?, now: Long): Long =
        previous?.takeIf { it > now && it <= now + DAY_MILLIS } ?: (now + DAY_MILLIS)
}
