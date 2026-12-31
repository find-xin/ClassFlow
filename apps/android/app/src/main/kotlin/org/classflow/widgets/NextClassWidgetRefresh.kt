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
import kotlinx.coroutines.Job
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

    data class Snapshot(
        val now: ZonedDateTime,
        val semesterName: String,
        val themeMode: String,
        val plan: NextClassWidgetPlan.Plan,
        val currentWeek: Int = 1,
        val showAtPrefixForRoom: Boolean = true
    )

    private fun widgetIds(context: Context, receiver: Class<*>): IntArray = AppWidgetManager.getInstance(context)
        .getAppWidgetIds(ComponentName(context, receiver))

    private fun hasWidgets(context: Context): Boolean = listOf(
        NextClassWidgetReceiver::class.java,
        TodayClassesWidgetReceiver::class.java,
        WeekTimetableWidgetReceiver::class.java,
        ExtraLargeWeekTimetableWidgetReceiver::class.java
    ).any { widgetIds(context, it).isNotEmpty() }

    fun load(context: Context): Snapshot {
        val now = ZonedDateTime.now()
        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull()
        val week = semester?.let {
            TimelineProjection.calculateCurrentWeek(it.startDate, it.totalWeeks, Date.from(now.toInstant()), TimelineProjection.deviceTimeZoneId())
        } ?: 1
        val items = if (semester == null) emptyList() else {
            val isDefaultSemester = semesters.firstOrNull()?.id == semester.id
            TimelineProjection.projectOccurrences(
                courses = CourseDataManager.loadCourses(context).filter {
                    it.semesterId == semester.id || (it.semesterId.isBlank() && isDefaultSemester)
                },
                schedules = CourseDataManager.loadSchedules(context).filter {
                    it.semesterId == semester.id || (it.semesterId.isNullOrBlank() && isDefaultSemester)
                },
                selectedWeek = week, currentWeek = week,
                sectionTimes = semester.sections.ifEmpty { CourseDataManager.loadSectionTimes(context) },
                totalWeeks = semester.totalWeeks,
                showNonCurrentWeekCourses = false, semesterStartDate = semester.startDate,
                exceptions = CourseDataManager.loadExceptions(context)
            )
        }
        val plan = NextClassWidgetPlan.build(items, now)
        arm(context, plan.fallbackAt)
        val settings = SettingsManager.loadSettings(context)
        return Snapshot(
            now, semester?.name.orEmpty(), settings.themeMode, plan, week,
            showAtPrefixForRoom = settings.showAtPrefixForRoom
        )
    }

    fun invalidate() { revision.update { it + 1 } }

    suspend fun refresh(context: Context) {
        if (!hasWidgets(context)) {
            cancel(context)
            return
        }
        // Re-arm transitions/midnight/15-minute fallback for every widget kind, not only 2x2.
        runCatching { load(context) }
        invalidate()
        if (widgetIds(context, NextClassWidgetReceiver::class.java).isNotEmpty()) {
            NextClassGlanceWidget().updateAll(context)
        }
        if (widgetIds(context, TodayClassesWidgetReceiver::class.java).isNotEmpty()) {
            TodayClassesGlanceWidget().updateAll(context)
        }
        if (widgetIds(context, WeekTimetableWidgetReceiver::class.java).isNotEmpty()) {
            LargeWeekTimetableGlanceWidget().updateAll(context)
        }
        if (widgetIds(context, ExtraLargeWeekTimetableWidgetReceiver::class.java).isNotEmpty()) {
            ExtraLargeWeekTimetableGlanceWidget().updateAll(context)
        }
    }

    private val requestLock = Any()
    private var refreshJob: Job? = null
    private var refreshQueued = false
    private val completionCallbacks = ArrayList<() -> Unit>()

    /**
     * Coalesces bursts from multiple widget receivers/data changes into one refresh plus at
     * most one follow-up. [onComplete] runs after the final queued refresh finishes (used to
     * hold BroadcastReceiver.goAsync() PendingResult until updateAll completes).
     */
    fun request(context: Context, onComplete: (() -> Unit)? = null) {
        val app = context.applicationContext
        synchronized(requestLock) {
            if (onComplete != null) completionCallbacks.add(onComplete)
            if (refreshJob?.isActive == true) {
                refreshQueued = true
                return
            }
            refreshJob = scope.launch {
                try {
                    while (true) {
                        try {
                            refresh(app)
                        } catch (error: Exception) {
                            android.util.Log.w("NextClassWidget", "Widget refresh failed", error)
                        }
                        val (again, callbacks) = synchronized(requestLock) {
                            if (refreshQueued) {
                                refreshQueued = false
                                true to emptyList<() -> Unit>()
                            } else {
                                refreshJob = null
                                false to completionCallbacks.toList().also { completionCallbacks.clear() }
                            }
                        }
                        callbacks.forEach { callback -> runCatching { callback() } }
                        if (!again) break
                    }
                } catch (_: Throwable) {
                    val callbacks = synchronized(requestLock) {
                        refreshJob = null
                        refreshQueued = false
                        completionCallbacks.toList().also { completionCallbacks.clear() }
                    }
                    callbacks.forEach { callback -> runCatching { callback() } }
                }
            }
        }
    }

    fun cancelIfNoWidgets(context: Context) {
        if (!hasWidgets(context)) cancel(context)
    }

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
        manager.set(AlarmManager.RTC, time, pending)
    }

    fun receive(context: Context, action: String?, result: BroadcastReceiver.PendingResult) {
        if (action in setOf(BOUNDARY, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
                AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)) {
            // Share the coalesced queue with widget/data refreshes and hold the broadcast open
            // until the refresh (including alarm re-arm) actually finishes.
            request(context) { result.finish() }
        } else {
            result.finish()
        }
    }
}

class NextClassWidgetClockReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        NextClassWidgetRefresh.receive(context, intent.action, goAsync())
    }
}
