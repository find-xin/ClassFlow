package org.classflow.notifications

enum class ReminderCategory {
    COURSE,
    COURSE_START,
    CALENDAR_EVENT,
    TASK,
    DAILY_BRIEFING
}

data class PlannedReminder(
    val key: String,
    val title: String,
    val location: String?,
    val fireAt: Long,
    val category: ReminderCategory = ReminderCategory.COURSE,
    val subtitle: String = "",
    val body: String = "",
    val targetTab: String = "timetable",
    val sourceId: String? = null,
    val eventDate: String? = null,
    val colorHex: String? = null,
    val startTimeText: String = "",
    val eventStartAt: Long? = null,
    val allowsSnooze: Boolean = true,
    val occurrenceId: String? = null,
    val scheduleId: String? = null
)

data class ReminderOptions(
    val courseEnabled: Boolean = true,
    val courseOffset: Int = 15,
    val courseStartAlert: Boolean = true,
    val calendarEnabled: Boolean = true,
    val defaultCalendarOffset: Int? = 15,
    val allDayHour: Int = 8,
    val allDayMinute: Int = 30,
    val taskEnabled: Boolean = true,
    val taskOffset: Int = 30,
    val dailyBriefingEnabled: Boolean = true,
    val briefingHour: Int = 7,
    val briefingMinute: Int = 30,
    val maxCourse: Int = 36,
    val maxCalendar: Int = 32,
    val maxTasks: Int = 12,
    val maxBriefing: Int = 7
)

/** Pure helper for the "稍后 5/10 分钟" notification action. */
object ReminderSnooze {
    fun snoozeKey(originalKey: String, minutes: Int, now: Long): String =
        "${originalKey}_snooze_${minutes.coerceAtLeast(1)}m_$now"

    fun fireAt(minutes: Int, now: Long): Long = now + minutes.coerceAtLeast(1) * 60_000L
}
