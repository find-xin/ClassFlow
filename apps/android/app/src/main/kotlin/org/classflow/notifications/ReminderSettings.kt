package org.classflow.notifications

import android.content.Context
import android.content.SharedPreferences
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build

data class ReminderSettingsSnapshot(
    val courses: Boolean = true,
    val lead: Int = 15,
    val courseStartAlert: Boolean = true,
    val calendarAlerts: Boolean = true,
    val calendarDefaultLead: Int = 15,
    val allDayHour: Int = 8,
    val allDayMinute: Int = 30,
    val taskAlerts: Boolean = true,
    val taskLead: Int = 30,
    val dailyBriefing: Boolean = true,
    val briefingHour: Int = 7,
    val briefingMinute: Int = 30,
    val headsUp: Boolean = false,
    val timeSensitive: Boolean = false,
    val countdown: Boolean = false,
    val focusNotification: Boolean = false,
    val soundId: String = ReminderSounds.DEFAULT_ID
) {
    fun toOptions(): ReminderOptions = ReminderOptions(
        courseEnabled = courses,
        courseOffset = lead,
        courseStartAlert = courseStartAlert,
        calendarEnabled = calendarAlerts,
        defaultCalendarOffset = calendarDefaultLead,
        allDayHour = allDayHour,
        allDayMinute = allDayMinute,
        taskEnabled = taskAlerts,
        taskOffset = taskLead,
        dailyBriefingEnabled = dailyBriefing,
        briefingHour = briefingHour,
        briefingMinute = briefingMinute
    )
}

object ReminderPreferences {
    const val PREFS = "classflow_reminder_state"
    const val KEY_COURSES = "courses"
    const val KEY_LEAD = "lead"
    const val KEY_COURSE_START = "course_start_alert"
    const val KEY_CALENDAR_ALERTS = "calendar_alerts"
    const val KEY_CALENDAR_DEFAULT_LEAD = "calendar_default_lead"
    const val KEY_ALL_DAY_HOUR = "all_day_hour"
    const val KEY_ALL_DAY_MINUTE = "all_day_minute"
    const val KEY_TASK_ALERTS = "task_alerts"
    const val KEY_TASK_LEAD = "task_lead"
    const val KEY_DAILY_BRIEFING = "daily_briefing"
    const val KEY_BRIEFING_HOUR = "briefing_hour"
    const val KEY_BRIEFING_MINUTE = "briefing_minute"
    const val KEY_HEADS_UP = "heads_up"
    const val KEY_TIME_SENSITIVE = "time_sensitive"
    const val KEY_COUNTDOWN = "countdown"
    const val KEY_FOCUS_NOTIFICATION = "focus_notification"
    const val KEY_SOUND_ID = "sound_id"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun read(prefs: SharedPreferences): ReminderSettingsSnapshot = ReminderSettingsSnapshot(
        courses = prefs.getBoolean(KEY_COURSES, true),
        lead = prefs.getInt(KEY_LEAD, 15),
        courseStartAlert = prefs.getBoolean(KEY_COURSE_START, true),
        calendarAlerts = prefs.getBoolean(KEY_CALENDAR_ALERTS, true),
        calendarDefaultLead = prefs.getInt(KEY_CALENDAR_DEFAULT_LEAD, 15),
        allDayHour = prefs.getInt(KEY_ALL_DAY_HOUR, 8).coerceIn(0, 23),
        allDayMinute = prefs.getInt(KEY_ALL_DAY_MINUTE, 30).coerceIn(0, 59),
        taskAlerts = prefs.getBoolean(KEY_TASK_ALERTS, true),
        taskLead = prefs.getInt(KEY_TASK_LEAD, 30),
        dailyBriefing = prefs.getBoolean(KEY_DAILY_BRIEFING, true),
        briefingHour = prefs.getInt(KEY_BRIEFING_HOUR, 7).coerceIn(0, 23),
        briefingMinute = prefs.getInt(KEY_BRIEFING_MINUTE, 30).coerceIn(0, 59),
        headsUp = prefs.getBoolean(KEY_HEADS_UP, false),
        timeSensitive = prefs.getBoolean(KEY_TIME_SENSITIVE, false),
        countdown = prefs.getBoolean(KEY_COUNTDOWN, false),
        focusNotification = prefs.getBoolean(KEY_FOCUS_NOTIFICATION, false),
        soundId = prefs.getString(KEY_SOUND_ID, ReminderSounds.DEFAULT_ID) ?: ReminderSounds.DEFAULT_ID
    )

    fun read(context: Context): ReminderSettingsSnapshot = read(prefs(context))
}

data class ReminderSoundChoice(val id: String, val label: String)

object ReminderSounds {
    const val DEFAULT_ID = "default"
    const val SILENT_ID = "silent"

    /** Pure channel-suffix key so each sound gets an immutable Android notification channel. */
    fun channelKey(id: String?): String = when (val value = id?.trim().orEmpty()) {
        "", DEFAULT_ID -> "def"
        SILENT_ID -> "silent"
        else -> "s" + Integer.toHexString(value.hashCode())
    }

    fun label(context: Context, id: String?): String = when (val value = id?.trim().orEmpty()) {
        "", DEFAULT_ID -> "系统默认提示音"
        SILENT_ID -> "静音"
        else -> catalog(context).firstOrNull { it.id == value }?.label ?: "系统提示音"
    }

    fun catalog(context: Context): List<ReminderSoundChoice> {
        val choices = mutableListOf(
            ReminderSoundChoice(DEFAULT_ID, "系统默认提示音"),
            ReminderSoundChoice(SILENT_ID, "静音")
        )
        runCatching {
            val manager = RingtoneManager(context)
            manager.setType(RingtoneManager.TYPE_NOTIFICATION)
            val cursor = manager.cursor
            cursor?.use { c ->
                val seen = mutableSetOf<String>()
                var added = 0
                while (c.moveToNext() && added < 6) {
                    val uri = runCatching { manager.getRingtoneUri(c.position) }.getOrNull() ?: continue
                    val id = uri.toString()
                    val title = runCatching {
                        c.getString(RingtoneManager.TITLE_COLUMN_INDEX)
                    }.getOrNull()?.takeIf { it.isNotBlank() } ?: "系统提示音 ${added + 1}"
                    if (seen.add(id)) {
                        choices.add(ReminderSoundChoice(id, title))
                        added++
                    }
                }
            }
        }
        return choices
    }

    fun resolveUri(context: Context, id: String?): Uri? = when (val value = id?.trim().orEmpty()) {
        "", DEFAULT_ID -> runCatching {
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        }.getOrNull()
        SILENT_ID -> null
        else -> runCatching { Uri.parse(value) }.getOrNull()
    }

    fun playPreview(context: Context, id: String?) {
        val uri = resolveUri(context, id) ?: return
        runCatching {
            RingtoneManager.getRingtone(context, uri)?.play()
        }
    }

    fun channelAudioAttributes(): AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
}
