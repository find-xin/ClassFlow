package org.classflow.notifications

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONObject
import org.classflow.data.local.CourseDataManager
import org.classflow.ui.MainActivity
import java.time.ZoneId

object ReminderScheduler {
    private const val PREFS = "classflow_reminder_state"
    private const val CHANNEL = "classflow_reminders"
    private fun alarm(context: Context, key: String): PendingIntent = PendingIntent.getBroadcast(context, 0,
        Intent(context, ReminderReceiver::class.java).setAction("org.classflow.REMINDER")
            .setData(Uri.Builder().scheme("classflow").authority("reminder").appendPath(key).build()),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private const val SCHEDULED = "scheduled_alarms"

    private fun readScheduled(prefs: android.content.SharedPreferences): Map<String, Long> =
        runCatching {
            val json = JSONObject(prefs.getString(SCHEDULED, "{}") ?: "{}")
            json.keys().asSequence().associateWith { json.getLong(it) }
        }.getOrDefault(emptyMap())

    fun requestRebuild(context: Context, rearm: Boolean = false) {
        val app = context.applicationContext
        scope.launch { runSafely { rebuild(app, rearm) } }
    }

    private inline fun runSafely(block: () -> Unit) {
        try { block() } catch (error: Exception) {
            android.util.Log.w("ClassFlowReminders", "Reminder scheduling failed", error)
        }
    }

    internal fun receive(context: Context, intent: Intent, pending: BroadcastReceiver.PendingResult) {
        val app = context.applicationContext
        val action = intent.action
        val key = intent.data?.lastPathSegment
        scope.launch {
            try {
                runSafely {
                    if (action == "org.classflow.REMINDER") key?.let { deliver(app, it) }
                    else rebuild(app, rearm = true)
                }
            } finally { pending.finish() }
        }
    }

    @Synchronized private fun rebuild(context: Context, rearm: Boolean = false) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val manager = context.getSystemService(AlarmManager::class.java)
        val previous = readScheduled(prefs)
        val legacyKeys = prefs.getStringSet("keys", emptySet()).orEmpty()
        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull()
        val coursesEnabled = prefs.getBoolean("courses", true)
        val now = System.currentTimeMillis()
        val desired = if (semester == null) emptyMap() else {
            val courses = if (!coursesEnabled) emptyList() else CourseDataManager.loadCourses(context)
                .filter { it.semesterId == semester.id && it.schedules.isNotEmpty() }
            val events = CourseDataManager.loadSchedules(context).filter {
                it.alertMinutes?.let { minutes -> minutes >= 0 } == true && !it.isAllDay &&
                    (it.semesterId == semester.id || (it.semesterId == null && semesters.firstOrNull()?.id == semester.id))
            }
            if (courses.isEmpty() && events.isEmpty()) emptyMap() else {
                ReminderPlan.build(semester, courses, events, CourseDataManager.loadSectionTimes(context),
                    CourseDataManager.loadExceptions(context), coursesEnabled, prefs.getInt("lead", 15), now, ZoneId.systemDefault())
                    .associate { it.key to it.fireAt } +
                    (ReminderAlarmChanges.REFRESH_KEY to ReminderAlarmChanges.nextRefresh(
                        if (rearm) null else previous[ReminderAlarmChanges.REFRESH_KEY], now))
            }
        }
        val exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()
        val changes = ReminderAlarmChanges.diff(previous, desired, rearm || prefs.getBoolean("exact", false) != exact)
        (legacyKeys + changes.cancel).forEach { manager.cancel(alarm(context, it)) }
        for ((key, time) in changes.schedule) {
            val pending = alarm(context, key)
            if (exact && key != ReminderAlarmChanges.REFRESH_KEY) {
                try {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending)
                    continue
                } catch (_: SecurityException) { /* Permission changed during scheduling. */ }
            }
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending)
        }
        if (legacyKeys.isNotEmpty() || previous != desired || prefs.getBoolean("exact", false) != exact) {
            prefs.edit().remove("keys").putString(SCHEDULED, JSONObject(desired).toString()).putBoolean("exact", exact).apply()
        }
    }

    @Synchronized private fun deliver(context: Context, key: String) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val scheduled = readScheduled(prefs)
        val expected = scheduled[key] ?: return
        if (expected > now) return
        // An individual alarm has already fired. Consume only this key; all future alarms stay armed.
        prefs.edit().putString(SCHEDULED, JSONObject(scheduled - key).toString()).apply()
        if (key == ReminderAlarmChanges.REFRESH_KEY) { rebuild(context); return }
        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull() ?: return
        val plan = ReminderPlan.build(semester,
            CourseDataManager.loadCourses(context).filter { it.semesterId == semester.id },
            CourseDataManager.loadSchedules(context).filter { it.semesterId == semester.id || (it.semesterId == null && semesters.firstOrNull()?.id == semester.id) },
            CourseDataManager.loadSectionTimes(context), CourseDataManager.loadExceptions(context),
            prefs.getBoolean("courses", true), prefs.getInt("lead", 15), now - 60 * 60_000L, ZoneId.systemDefault())
            .firstOrNull { it.key == key && it.fireAt == expected && now - it.fireAt < 60 * 60_000L }
        if (plan != null && (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)) {
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "课程与日程提醒", NotificationManager.IMPORTANCE_DEFAULT))
            val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val notification = NotificationCompat.Builder(context, CHANNEL).setSmallIcon(android.R.drawable.ic_menu_my_calendar)
                .setContentTitle(plan.title).setContentText(plan.location ?: "日程即将开始")
                .setContentIntent(open).setAutoCancel(true).build()
            try { manager.notify(key, 0, notification) } catch (_: SecurityException) { /* permission changed */ }
        }
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == "org.classflow.REMINDER") ReminderScheduler.receive(context, intent, goAsync())
    }
}

class ReminderSystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
                AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)) return
        ReminderScheduler.receive(context, intent, goAsync())
    }
}
