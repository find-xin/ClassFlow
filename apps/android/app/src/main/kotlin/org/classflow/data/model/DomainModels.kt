package org.classflow.data.model

import java.util.UUID

enum class WeekPatternType {
    ALL,
    ODD,
    EVEN,
    CUSTOM
}

data class SectionTime(
    val section: Int,
    val startTime: String,
    val endTime: String
)

data class TimetableProfile(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val sections: List<SectionTime>,
    val fixedDuration: Boolean = true,
    val sectionDurationMinutes: Int = 45
) {
    companion object {
        fun standardDefault(): TimetableProfile = TimetableProfile(
            id = "11111111-1111-4111-8111-111111111101",
            name = "默认",
            sections = listOf(
                SectionTime(1, "08:30", "09:15"),
                SectionTime(2, "09:20", "10:05"),
                SectionTime(3, "10:15", "11:00"),
                SectionTime(4, "11:05", "11:50"),
                SectionTime(5, "14:30", "15:15"),
                SectionTime(6, "15:20", "16:05"),
                SectionTime(7, "16:15", "17:00"),
                SectionTime(8, "17:05", "17:50"),
                SectionTime(9, "18:30", "19:15"),
                SectionTime(10, "19:20", "20:05"),
                SectionTime(11, "20:15", "21:00"),
                SectionTime(12, "21:05", "21:50"),
                SectionTime(13, "21:35", "22:20")
            ),
            fixedDuration = true,
            sectionDurationMinutes = 45
        )

        fun earlyDefault(): TimetableProfile = TimetableProfile(
            id = "11111111-1111-4111-8111-111111111102",
            name = "早读作息 (08:00 开始)",
            sections = listOf(
                SectionTime(1, "08:00", "08:45"),
                SectionTime(2, "08:50", "09:35"),
                SectionTime(3, "10:05", "10:50"),
                SectionTime(4, "10:55", "11:40"),
                SectionTime(5, "14:00", "14:45"),
                SectionTime(6, "14:50", "15:35"),
                SectionTime(7, "15:55", "16:40"),
                SectionTime(8, "16:45", "17:30"),
                SectionTime(9, "18:30", "19:15"),
                SectionTime(10, "19:20", "20:05"),
                SectionTime(11, "20:10", "20:55"),
                SectionTime(12, "21:00", "21:45")
            ),
            fixedDuration = true,
            sectionDurationMinutes = 45
        )
    }
}

data class Semester(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val startDate: String,
    val endDate: String,
    val totalWeeks: Int,
    val isCurrent: Boolean = false,
    val timeZone: String = "Asia/Shanghai",
    val sections: List<SectionTime> = emptyList()
)

data class CourseSchedule(
    val id: String = UUID.randomUUID().toString(),
    val courseId: String? = null,
    val dayOfWeek: Int, // 1 (Mon) - 7 (Sun)
    val startSection: Int,
    val endSection: Int,
    val classroom: String? = null,
    val teacher: String? = null,
    val weekPattern: WeekPatternType = WeekPatternType.ALL,
    val customWeeks: List<Int> = emptyList(),
    val customStartTime: String? = null,
    val customEndTime: String? = null,
    val startWeek: Int = 1,
    val endWeek: Int = 30
)

data class Course(
    val id: String = UUID.randomUUID().toString(),
    val semesterId: String,
    val name: String,
    val teacher: String? = null,
    val credit: Double? = null,
    val color: String = "#4F46E5",
    val notes: String? = null,
    val schedules: List<CourseSchedule> = emptyList()
)

enum class ExceptionType {
    CANCEL,
    RESCHEDULE,
    ROOM_CHANGE,
    MAKEUP
}

data class ScheduleException(
    val id: String = UUID.randomUUID().toString(),
    val scheduleId: String,
    val originalDate: String,
    val type: ExceptionType,
    val targetDate: String? = null,
    val targetDayOfWeek: Int? = null,
    val targetStartSection: Int? = null,
    val targetEndSection: Int? = null,
    val targetClassroom: String? = null,
    val reason: String? = null,
    val unrecognizedType: String? = null
)

enum class OccurrenceStatus {
    NORMAL,
    CANCELLED,
    RESCHEDULED,
    MAKEUP
}

data class TimelineItem(
    val id: String,
    val recurrenceOriginDate: String? = null,
    val courseId: String? = null,
    val scheduleId: String? = null,
    val calendarEventId: String? = null,
    val title: String,
    val location: String? = null,
    val date: String,
    val dayOfWeek: Int,
    val startSection: Int,
    val endSection: Int,
    val startTime: String? = null,
    val endTime: String? = null,
    val weekNumber: Int = 1,
    val isCurrentWeek: Boolean = true,
    val status: OccurrenceStatus = OccurrenceStatus.NORMAL,
    val color: String = "#4F46E5",
    val teacher: String? = null,
    val notes: String? = null,
    val credit: Double? = null,
    val hasConflict: Boolean = false,
    val isAllDay: Boolean = false,
    val isTask: Boolean = false,
    val isCompleted: Boolean = false,
    val isRecurring: Boolean = false
)

enum class EditingScope {
    THIS_ONLY,
    THIS_AND_FUTURE,
    ALL
}

data class CalendarMapping(
    val id: String = UUID.randomUUID().toString(),
    val semesterId: String,
    val courseId: String,
    val scheduleId: String,
    val occurrenceDate: String,
    val startSection: Int,
    val endSection: Int,
    val externalEventId: String,
    val contentHash: String,
    val lastSyncedAt: String,
    val calendarId: Long? = null
)

data class CalendarEvent(
    val id: String = UUID.randomUUID().toString(),
    val calendarId: String = UUID.randomUUID().toString(),
    val semesterId: String? = null,
    val title: String,
    val startTime: String = "08:00",
    val endTime: String = "09:00",
    val isAllDay: Boolean = false,
    val location: String? = null,
    val description: String? = null,
    val color: String = "#FF5A5F",
    val startSection: Int? = null,
    val endSection: Int? = null,
    val frequency: String = "none",
    val customDaysOfWeek: List<Int> = emptyList(),
    val isTask: Boolean = false,
    val isCompleted: Boolean = false,
    val courseId: String? = null,
    val courseName: String? = null,
    val priority: String = "medium",
    val dueDate: String? = null,
    val targetMinutes: Int? = null,
    val customWeeks: List<Int> = emptyList(),
    val alertMinutes: Int? = null,
    val reminderConfigured: Boolean? = true,
    val timeMode: String? = null,
    val startDate: String? = null,
    val endDate: String? = null,
    val intervalWeeks: Int = 1,
    val endRepeatType: String = "never",
    val endRepeatUntil: String? = null,
    val endRepeatCount: Int? = null,
    /** Permanent recurrence-origin exclusions, shared with Swift. */
    val excludedDates: List<String> = emptyList()
)

data class StudyTask(
    val id: String = UUID.randomUUID().toString(),
    val semesterId: String? = null,
    val title: String,
    val courseName: String? = null,
    val courseId: String? = null,
    val targetMinutes: Int? = null,
    val completedMinutes: Int = 0,
    val isCompleted: Boolean = false,
    val startDate: String? = null,
    val dueDate: String? = null,
    val frequency: String = "none",
    val customDaysOfWeek: List<Int> = emptyList(),
    val customWeeks: List<Int> = emptyList(),
    val endRepeatType: String = "never",
    val endRepeatUntil: String? = null,
    val endRepeatCount: Int? = null,
    val priority: String = "medium",
    val notes: String? = null,
    /** Swift PomodoroTask.estimatedPomodoros (nil on legacy Android rows until derived). */
    val estimatedPomodoros: Int? = null,
    val completedPomodoros: Int = 0,
    /** Epoch millis of completion (Swift completedAt). */
    val completedAt: Long? = null,
    /** Epoch millis used for recurrence anchoring and merge (Swift createdAt). */
    val createdAt: Long? = null,
    /** Epoch millis used for cross-device field-level task merge (Swift updatedAt). */
    val updatedAt: Long? = null
) {
    val resolvedEstimatedPomodoros: Int
        get() = estimatedPomodoros?.takeIf { it > 0 }
            ?: targetMinutes?.takeIf { it > 0 }?.let { maxOf(1, (it + 24) / 25) }
            ?: 2

    /** Matches Swift `PomodoroTask.effectiveTargetMinutes`: explicit target, else estimated × 25 (min 15). */
    val effectiveTargetMinutes: Int
        get() = targetMinutes?.takeIf { it > 0 } ?: maxOf(15, resolvedEstimatedPomodoros * 25)
}

data class FocusRecord(
    val id: String = UUID.randomUUID().toString(),
    val taskTitle: String,
    val courseName: String? = null,
    val durationMinutes: Int,
    val completedAt: String,
    val taskId: String? = null,
    /** macOS FocusMode raw value: 番茄钟 / 正向计时 / 定目标. */
    val focusMode: String = "番茄钟",
    val tag: String = "日常自习"
) {
    companion object {
        fun normalizeFocusMode(raw: String?): String {
            return when (raw?.trim()?.lowercase()) {
                "正向计时", "countup", "count_up", "count-up" -> "正向计时"
                "定目标", "countdown" -> "定目标"
                else -> "番茄钟"
            }
        }
    }
}

data class SyncTombstone(
    val entityId: String,
    val entityType: String,
    val deletedAt: Long = System.currentTimeMillis()
)

data class AppSettings(
    val themeMode: String = "system", // "system", "light", "dark"
    val enableStudyModule: Boolean = true,
    val showWeekends: Boolean = true,
    val showNonCurrentWeekCourses: Boolean = true,
    val cardOpacity: Float = 0.88f,
    val wallpaperPreset: String = "aurora", // "aurora", "default", "midnight", "warm_cream", "mint", "sky", "lavender"
    val customWallpaperUri: String? = null,
    val usePureColorBackground: Boolean = false,
    val headerColorHex: String = "#1F1F1F",
    val showGridGuideLines: Boolean = false,
    val showSectionTimeInAxis: Boolean = true,
    val showSaturday: Boolean = true,
    val showSunday: Boolean = true,
    val cardTextColorMode: String = "auto", // "auto", "light", "dark"
    val cardBorderColorMode: String = "none", // "none", "cardColor", "subtle"
    val gridHeight: Float = 64f,
    val cardCornerRadius: Float = 6f,
    val nonCurrentWeekOpacityRatio: Float = 0.50f,
    val cardFontSize: Float = 13f,
    val showTimeInCard: Boolean = false,
    val showLocationInCard: Boolean = true,
    val showAtPrefixForRoom: Boolean = true,
    val showTeacherInCard: Boolean = true,
    val showNotesInCard: Boolean = false,
    val cardTextHorizontalCenter: Boolean = false,
    val cardTextVerticalCenter: Boolean = false,
    val cardUseDottedBorder: Boolean = false,
    val cardBorderUseCardColor: Boolean = true,
    val cardTextBlendCardColor: Boolean = false,
    val syncInterval: String = "manual", // "manual", "15m", "30m", "1h", "2h", "6h"
    val autoSyncEnabled: Boolean = false,
    val syncOnStartup: Boolean = false,
    val lastSyncedTime: String? = null,
    val calendarName: String = "ClassFlow 课程表",
    val calendarReminderMinutes: Int? = 15,
    val calendarIncludeNotes: Boolean = true,
    val widgetWeekDisplayMode: String = "smart", // "smart", "coursesOnly", "focusedGrid"
    val widgetWeekTimeRangeMode: String = "auto", // "auto", "fullDay"
    val widgetExtraLargeDisplayMode: String = "smart", // "smart", "coursesOnly", "focusedGrid"
    val widgetExtraLargeTimeRangeMode: String = "auto" // "auto", "fullDay"
)

