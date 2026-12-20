package org.classflow.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.TimelineProjection
import java.time.Instant
import java.time.ZonedDateTime
import java.util.Date

internal object NextClassWidgetRefresh {
    private const val BOUNDARY = "org.classflow.NEXT_WIDGET_BOUNDARY"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val revision = MutableStateFlow(0L)

    data class Snapshot(val now: ZonedDateTime, val semesterName: String, val themeMode: String, val plan: NextClassWidgetPlan.Plan)

    fun load(context: Context): Snapshot {
        val now = ZonedDateTime.now()
        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull()
        val items = if (semester == null) emptyList() else {
            val week = TimelineProjection.calculateCurrentWeek(semester.startDate, semester.totalWeeks, Date.from(now.toInstant()))
            val isDefaultSemester = semesters.firstOrNull()?.id == semester.id
            TimelineProjection.projectOccurrences(
                courses = CourseDataManager.loadCourses(context).filter {
                    it.semesterId == semester.id || (it.semesterId.isBlank() && isDefaultSemester)
                },
                schedules = CourseDataManager.loadSchedules(context).filter {
                    it.semesterId == semester.id || (it.semesterId.isNullOrBlank() && isDefaultSemester)
                },
                selectedWeek = week, currentWeek = week,
                sectionTimes = CourseDataManager.loadSectionTimes(context), totalWeeks = semester.totalWeeks,
                showNonCurrentWeekCourses = false, semesterStartDate = semester.startDate,
                exceptions = CourseDataManager.loadExceptions(context)
            )
        }
        val plan = NextClassWidgetPlan.build(items, now)
        arm(context, plan.fallbackAt)
        return Snapshot(now, semester?.name.orEmpty(), SettingsManager.loadSettings(context).themeMode, plan)
    }

    fun invalidate() { revision.update { it + 1 } }

    suspend fun refresh(context: Context) {
        if (hasWidgets(context)) {
            invalidate()
            NextClassGlanceWidget().updateAll(context)
        } else cancel(context)
    }

    fun request(context: Context) {
        val app = context.applicationContext
        scope.launch {
            try { refresh(app) } catch (error: Exception) {
                android.util.Log.w("NextClassWidget", "Widget refresh failed", error)
            }
        }
    }

    private fun hasWidgets(context: Context): Boolean = AppWidgetManager.getInstance(context)
        .getAppWidgetIds(ComponentName(context, NextClassWidgetReceiver::class.java)).isNotEmpty()

    private fun alarm(context: Context) = PendingIntent.getBroadcast(context, 0,
        Intent(context, NextClassWidgetClockReceiver::class.java).setAction(BOUNDARY),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    @Synchronized fun cancel(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(alarm(context))
    }

    @Synchronized private fun arm(context: Context, at: Instant) {
        if (!hasWidgets(context)) { cancel(context); return }
        val manager = context.getSystemService(AlarmManager::class.java)
        val pending = alarm(context)
        val time = at.toEpochMilli()
        // Non-wakeup: refreshing the home screen does not justify waking a sleeping device.
        try {
            if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
                manager.setExact(AlarmManager.RTC, time, pending)
                return
            }
        } catch (_: SecurityException) { /* Permission changed; fall back to a batched alarm. */ }
        manager.setAndAllowWhileIdle(AlarmManager.RTC, time, pending)
    }

    fun receive(context: Context, action: String?, result: BroadcastReceiver.PendingResult) {
        val app = context.applicationContext
        scope.launch {
            try {
                if (action in setOf(BOUNDARY, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                        Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
                        AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)) refresh(app)
            } catch (error: Exception) {
                android.util.Log.w("NextClassWidget", "Widget clock refresh failed", error)
            } finally { result.finish() }
        }
    }
}

class NextClassWidgetClockReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        NextClassWidgetRefresh.receive(context, intent.action, goAsync())
    }
}
