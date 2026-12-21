package org.classflow.ui.timetable

import org.classflow.data.local.TaskRecurrence
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

internal data class ScheduleAlertChoice(
    val code: String,
    val label: String
)

/**
 * Pure form rules mirrored from macOS ScheduleItemCreateSheet / PomodoroTaskCreateSheet.
 */
internal object ScheduleFormLogic {

    val frequencyLabels: List<String> = listOf(
        "不重复",
        "每天",
        "工作日 (周一至周五)",
        "周末 (周六周日)",
        "每周",
        "每两周",
        "每月",
        "自定义每周某几天",
        "按周次重复"
    )

    private val labelToCode: Map<String, String> = mapOf(
        "不重复" to "none",
        "每天" to "daily",
        "工作日 (周一至周五)" to "workdays",
        "周末 (周六周日)" to "weekends",
        "每周" to "weekly",
        "每两周" to "biweekly",
        "每月" to "monthly",
        "自定义每周某几天" to "customDays",
        "按周次重复" to "customWeeks"
    )

    private val standardAlertMinutes = setOf(0, 5, 10, 15, 30, 60, 1440)

    fun frequencyLabel(raw: String?): String {
        val code = TaskRecurrence.normalizeFrequency(raw)
        return labelToCode.entries.firstOrNull { it.value == code }?.key ?: "不重复"
    }

    fun frequencyCode(label: String): String = labelToCode[label] ?: "none"

    /** Mirrors macOS ScheduleDisplayFormatters.frequencyLabel for task tag chips. */
    /** Mirrors macOS ScheduleDisplayFormatters.sectionRangeLabel. */
    fun sectionRangeLabel(start: Int, end: Int, spaced: Boolean = false): String {
        val gap = if (spaced) " " else ""
        return if (start == end) {
            "第${gap}${start}${gap}节"
        } else {
            "第${gap}${start}-${end}${gap}节"
        }
    }

    fun recurrenceDisplayLabel(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        val trimmed = raw.trim()
        if (trimmed.equals("none", ignoreCase = true)) return null
        return when (trimmed.lowercase()) {
            "daily", "每天" -> "每天"
            "workday", "workdays", "工作日" -> "工作日"
            "weekends", "周末" -> "周末"
            "weekly", "每周" -> "每周"
            "biweekly", "双周", "隔周", "每两周" -> "每两周"
            "monthly", "每月" -> "每月"
            "customdays" -> "自定义日期"
            "customweeks" -> "自定义周次"
            else -> trimmed
        }
    }

    /** Order and labels match macOS ScheduleItemCreateSheet.AlertOption. */
    fun alertOptions(customMinutes: Int?): List<ScheduleAlertChoice> {
        val leading = listOf(
            ScheduleAlertChoice("none", "无提醒"),
            ScheduleAlertChoice("0", "日程开始时"),
            ScheduleAlertChoice("5", "提前 5 分钟"),
            ScheduleAlertChoice("10", "提前 10 分钟")
        )
        val trailing = listOf(
            ScheduleAlertChoice("15", "提前 15 分钟"),
            ScheduleAlertChoice("30", "提前 30 分钟"),
            ScheduleAlertChoice("60", "提前 1 小时"),
            ScheduleAlertChoice("1440", "提前 1 天")
        )
        val custom = customMinutes
            ?.takeIf { it !in standardAlertMinutes }
            ?.let { ScheduleAlertChoice("custom", "提前 $it 分钟") }
            ?: return leading + trailing
        return leading + custom + trailing
    }

    fun alertCodeForMinutes(minutes: Int?): String = when {
        minutes == null -> "none"
        minutes in standardAlertMinutes -> minutes.toString()
        else -> "custom"
    }

    fun resolveAlertMinutes(code: String, customMinutes: Int?): Int? = when (code) {
        "custom" -> customMinutes
        "none" -> null
        else -> code.toIntOrNull()
    }

    fun normalizeClock(raw: String): String? {
        val parts = raw.trim().split(":")
        if (parts.size != 2) return null
        val hour = parts[0].toIntOrNull() ?: return null
        val minute = parts[1].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return String.format(Locale.US, "%02d:%02d", hour, minute)
    }

    fun clockMinutes(raw: String): Int? {
        val normalized = normalizeClock(raw) ?: return null
        val parts = normalized.split(":")
        return parts[0].toInt() * 60 + parts[1].toInt()
    }

    fun canSaveEvent(
        title: String,
        frequencyLabel: String,
        customWeeks: Set<Int>,
        isAllDay: Boolean,
        timeMode: String,
        startTime: String,
        endTime: String
    ): Boolean {
        if (title.trim().isEmpty()) return false
        if (frequencyLabel == "按周次重复" && customWeeks.isEmpty()) return false
        if (!isAllDay && timeMode == "byTime") {
            val start = clockMinutes(startTime) ?: return false
            val end = clockMinutes(endTime) ?: return false
            if (end <= start) return false
        }
        return true
    }

    fun canSaveTask(
        title: String,
        frequencyLabel: String,
        customWeeks: Set<Int>
    ): Boolean {
        if (title.trim().isEmpty()) return false
        if (frequencyLabel == "按周次重复" && customWeeks.isEmpty()) return false
        return true
    }

    fun formatDate(millis: Long): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(Date(millis))

    fun formatDateTime(millis: Long): String =
        SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.getDefault()).format(Date(millis))

    fun defaultEndRepeatUntil(nowMillis: Long = System.currentTimeMillis()): String {
        val cal = Calendar.getInstance().apply {
            timeInMillis = nowMillis
            add(Calendar.MONTH, 3)
        }
        return formatDate(cal.timeInMillis)
    }

    fun defaultDueDateTime(
        nowMillis: Long = System.currentTimeMillis(),
        plusHours: Int = 0
    ): String {
        val cal = Calendar.getInstance().apply {
            timeInMillis = nowMillis
            add(Calendar.HOUR_OF_DAY, plusHours)
        }
        return formatDateTime(cal.timeInMillis)
    }

    /** macOS: dueDate = hasStartDate ? max(taskStartDate, taskDueDate) : taskDueDate. */
    fun effectiveDueDateTime(startDate: String, dueDateTime: String): String {
        val due = dueDateTime.trim().let { if (it.length == 10) "$it 00:00" else it }
        val start = "${startDate.trim()} 00:00"
        return if (due < start) start else due
    }

    fun maxDate(first: String, second: String): String {
        val a = first.trim().replace("/", "-")
        val b = second.trim().replace("/", "-")
        return if (a >= b) first.trim() else second.trim()
    }
}
