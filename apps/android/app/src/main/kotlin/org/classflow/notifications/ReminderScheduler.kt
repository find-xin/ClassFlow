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
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.classflow.data.local.CourseDataManager
import org.classflow.data.model.Semester
import org.classflow.data.model.StudyTask
import org.classflow.ui.MainActivity
import org.json.JSONObject
import java.time.ZoneId

object ReminderScheduler {
    private const val PREFS = ReminderPreferences.PREFS
    private const val CHANNEL_PREFIX = "classflow_reminders_v3"
    private const val LEGACY_CHANNEL = "classflow_reminders"
    private const val LEGACY_CHANNEL_V2 = "classflow_reminders_v2"
    private const val LEGACY_CHANNEL_DEFAULT = "classflow_reminders_default"
    private const val COUNTDOWN_CHANNEL = "classflow_countdown"
    private const val COUNTDOWN_NOTIFICATION_ID = 7401
    private const val SCHEDULED = "scheduled_alarms"
    private const val SNOOZES = "snoozed_reminders"
    private const val ALERT_META = "scheduled_alert_meta"

    const val ACTION_REMINDER = "org.classflow.REMINDER"
    const val ACTION_SNOOZE = "org.classflow.REMINDER_SNOOZE"
    const val ACTION_COUNTDOWN_BOUNDARY = "org.classflow.COUNTDOWN_BOUNDARY"
    private const val COUNTDOWN_BOUNDARY_KEY = "countdown_boundary"
    const val EXTRA_KEY = "reminder_key"
    const val EXTRA_MINUTES = "snooze_minutes"
    const val EXTRA_PAYLOAD = "reminder_payload"

    private fun alarm(context: Context, key: String): PendingIntent = PendingIntent.getBroadcast(context, 0,
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_REMINDER)
            .setData(Uri.Builder().scheme("classflow").authority("reminder").appendPath(key).build()),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun boundaryAlarm(context: Context): PendingIntent = PendingIntent.getBroadcast(context, 1,
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_COUNTDOWN_BOUNDARY)
            .setData(Uri.Builder().scheme("classflow").authority("countdown").appendPath(COUNTDOWN_BOUNDARY_KEY).build()),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private fun readScheduled(prefs: android.content.SharedPreferences): Map<String, Long> =
        runCatching {
            val json = JSONObject(prefs.getString(SCHEDULED, "{}") ?: "{}")
            json.keys().asSequence().associateWith { json.getLong(it) }
        }.getOrDefault(emptyMap())

    internal fun channelId(headsUp: Boolean, soundId: String?): String =
        "${CHANNEL_PREFIX}_${if (headsUp) "high" else "def"}_${ReminderSounds.channelKey(soundId)}"

    fun channelIdFor(context: Context): String {
        val snapshot = ReminderPreferences.read(context)
        return channelId(snapshot.headsUp, snapshot.soundId)
    }

    fun ensureChannel(
        context: Context,
        headsUp: Boolean = ReminderPreferences.read(context).headsUp,
        soundId: String = ReminderPreferences.read(context).soundId
    ): NotificationChannel? = runCatching {
        val manager = context.getSystemService(NotificationManager::class.java)
        val id = channelId(headsUp, soundId)
        if (manager.getNotificationChannel(id) == null) {
            val channel = NotificationChannel(
                id,
                if (headsUp) "课程与日程提醒（横幅）" else "课程与日程提醒",
                if (headsUp) NotificationManager.IMPORTANCE_HIGH else NotificationManager.IMPORTANCE_DEFAULT
            )
            val uri = ReminderSounds.resolveUri(context, soundId)
            channel.setSound(
                uri,
                if (uri == null) null else ReminderSounds.channelAudioAttributes()
            )
            channel.enableVibration(true)
            manager.createNotificationChannel(channel)
        }
        listOf(LEGACY_CHANNEL, LEGACY_CHANNEL_V2, LEGACY_CHANNEL_DEFAULT).forEach { legacy ->
            runCatching { manager.deleteNotificationChannel(legacy) }
        }
        manager.getNotificationChannel(id)
    }.getOrNull()

    data class PendingAlert(
        val key: String,
        val title: String,
        val fireAt: Long,
        val category: ReminderCategory = ReminderCategory.COURSE
    )

    private fun loadAllTasks(context: Context): List<StudyTask> =
        CourseDataManager.loadStudyTasks(context) + CourseDataManager.loadSchedules(context)
            .filter { it.isTask && !it.isCompleted }
            .map {
                StudyTask(
                    id = it.id,
                    title = it.title,
                    courseName = it.courseName,
                    isCompleted = it.isCompleted,
                    dueDate = it.dueDate,
                    notes = it.description
                )
            }

    internal fun loadPlans(
        context: Context,
        semester: Semester,
        semesters: List<Semester>,
        snapshot: ReminderSettingsSnapshot,
        now: Long,
        zone: ZoneId = ZoneId.systemDefault()
    ): List<PlannedReminder> {
        val isDefaultSemester = semesters.firstOrNull()?.id == semester.id
        val courses = CourseDataManager.loadCourses(context).filter {
            it.semesterId == semester.id || (it.semesterId.isBlank() && isDefaultSemester)
        }
        val schedules = CourseDataManager.loadSchedules(context).filter {
            it.semesterId == semester.id || (it.semesterId == null && isDefaultSemester)
        }
        return ReminderPlan.build(
            semester = semester,
            courses = courses,
            events = schedules,
            sections = CourseDataManager.loadSectionTimes(context),
            exceptions = CourseDataManager.loadExceptions(context),
            options = snapshot.toOptions(),
            now = now,
            zone = zone,
            tasks = loadAllTasks(context)
        )
    }

    private fun encodeAlertMeta(plans: List<PlannedReminder>): String =
        JSONObject().apply {
            plans.forEach { plan ->
                put(plan.key, JSONObject().apply {
                    put("title", plan.title)
                    put("category", plan.category.name)
                })
            }
        }.toString()

    private fun readAlertMeta(prefs: android.content.SharedPreferences): Map<String, Pair<String, ReminderCategory>> =
        runCatching {
            val root = JSONObject(prefs.getString(ALERT_META, "{}") ?: "{}")
            buildMap {
                root.keys().asSequence().forEach { key ->
                    val obj = root.optJSONObject(key) ?: return@forEach
                    val title = obj.optString("title", "提醒")
                    val category = runCatching { ReminderCategory.valueOf(obj.optString("category", "COURSE")) }
                        .getOrDefault(ReminderCategory.COURSE)
                    put(key, title to category)
                }
            }
        }.getOrDefault(emptyMap())

    fun pendingAlerts(context: Context): List<PendingAlert> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val scheduled = readScheduled(prefs).filterKeys { it != ReminderAlarmChanges.REFRESH_KEY }
        if (scheduled.isEmpty()) return emptyList()
        val snoozes = readSnoozes(prefs)
        val meta = readAlertMeta(prefs)
        if (meta.isNotEmpty()) {
            // Cached plan metadata written by rebuild(); avoids re-reading every collection and
            // re-projecting the whole semester every poll tick on the settings page.
            return scheduled.entries
                .map { (key, fireAt) ->
                    val entry = meta[key]
                    val snooze = snoozes[key]?.second
                    PendingAlert(
                        key = key,
                        title = entry?.first ?: snooze?.title ?: "提醒",
                        fireAt = fireAt,
                        category = entry?.second ?: snooze?.category ?: ReminderCategory.COURSE
                    )
                }
                .sortedBy { it.fireAt }
        }
        val snapshot = ReminderPreferences.read(prefs)
        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull()
        val plans = if (semester != null) runCatching {
            loadPlans(context, semester, semesters, snapshot, System.currentTimeMillis() - 60 * 60_000L)
        }.getOrDefault(emptyList()) else emptyList()
        val plannedMap = plans.associateBy { it.key }
        return scheduled.entries
            .map { (key, fireAt) ->
                val planned = plannedMap[key] ?: snoozes[key]?.second
                PendingAlert(
                    key = key,
                    title = planned?.title ?: "提醒",
                    fireAt = fireAt,
                    category = planned?.category ?: ReminderCategory.COURSE
                )
            }
            .sortedBy { it.fireAt }
    }

    fun sendTestNotification(context: Context) {
        val app = context.applicationContext
        scope.launch {
            runSafely {
                delay(2_000)
                if (!canPostNotifications(app)) return@runSafely
                val snapshot = ReminderPreferences.read(app)
                val manager = app.getSystemService(NotificationManager::class.java)
                val channel = ensureChannel(app, snapshot.headsUp, snapshot.soundId) ?: return@runSafely
                val open = PendingIntent.getActivity(
                    app, 2,
                    Intent(app, MainActivity::class.java).putExtra("open_tab", "timetable"),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                val builder = NotificationCompat.Builder(app, channel.id)
                    .setSmallIcon(android.R.drawable.ic_menu_my_calendar)
                    .setContentTitle("ClassFlow 通知测试")
                    .setContentText("当前提示音：${ReminderSounds.label(app, snapshot.soundId)} · 通知工作正常")
                    .setContentIntent(open)
                    .setAutoCancel(true)
                if (snapshot.headsUp) builder.setPriority(NotificationCompat.PRIORITY_HIGH)
                manager.notify("test_notification", 7501, builder.build())
            }
        }
    }

    fun sendPreviewReminder(context: Context) {
        val app = context.applicationContext
        scope.launch {
            runSafely {
                if (!canPostNotifications(app)) return@runSafely
                val now = System.currentTimeMillis()
                val preview = PlannedReminder(
                    key = "preview_reminder",
                    title = "日程提醒：课程设计组会",
                    location = "创新工场 402",
                    fireAt = now + 15 * 60_000L,
                    category = ReminderCategory.CALENDAR_EVENT,
                    subtitle = "还有 15 分钟开始 · 创新工场 402",
                    body = "开始时间：15:00 | 地点：创新工场 402 | 预览提醒，仅用于样式预览",
                    targetTab = "timetable",
                    sourceId = "preview",
                    eventDate = null,
                    colorHex = "#FF5A5F",
                    startTimeText = "15:00",
                    eventStartAt = now + 15 * 60_000L,
                    allowsSnooze = true
                )
                postPlannedReminder(app, preview)
            }
        }
    }

    fun cancelAllKnown(context: Context) {
        val app = context.applicationContext
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val manager = app.getSystemService(AlarmManager::class.java)
        val scheduled = readScheduled(prefs)
        val snoozes = readSnoozes(prefs)
        (scheduled.keys + snoozes.keys + prefs.getStringSet("keys", emptySet()).orEmpty()).forEach { key ->
            manager.cancel(alarm(app, key))
        }
        manager.cancel(boundaryAlarm(app))
        prefs.edit().remove(SCHEDULED).remove("keys").remove(SNOOZES).apply()
        runCatching { app.getSystemService(NotificationManager::class.java).cancel(COUNTDOWN_NOTIFICATION_ID) }
    }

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
        receive(context, intent) { pending.finish() }
    }

    internal fun receive(context: Context, intent: Intent, onFinished: () -> Unit) {
        val app = context.applicationContext
        val action = intent.action
        val key = intent.data?.lastPathSegment
        scope.launch {
            try {
                runSafely {
                    when (action) {
                        ACTION_REMINDER -> key?.let { deliver(app, it) }
                        ACTION_COUNTDOWN_BOUNDARY -> refreshCountdownBoundary(app)
                        else -> rebuild(app, rearm = true)
                    }
                }
            } finally { onFinished() }
        }
    }

    @Synchronized private fun rebuild(context: Context, rearm: Boolean = false) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val manager = context.getSystemService(AlarmManager::class.java)
        val previous = readScheduled(prefs)
        val legacyKeys = prefs.getStringSet("keys", emptySet()).orEmpty()
        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull()
        val now = System.currentTimeMillis()
        val snapshot = ReminderPreferences.read(prefs)
        val snoozes = readSnoozes(prefs).filterValues { it.first > now }
        val planned = if (semester == null) emptyList() else loadPlans(context, semester, semesters, snapshot, now)
        val baseDesired = if (semester == null) emptyMap() else {
            val refreshAt = ReminderAlarmChanges.nextRefresh(
                if (rearm) null else previous[ReminderAlarmChanges.REFRESH_KEY], now
            )
            planned.associate { it.key to it.fireAt } +
                (ReminderAlarmChanges.REFRESH_KEY to refreshAt)
        }
        val desired = baseDesired + snoozes.mapValues { it.value.first }
        val exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()
        val changes = ReminderAlarmChanges.diff(previous, desired, rearm || prefs.getBoolean("exact", false) != exact)
        (legacyKeys + changes.cancel).forEach { key ->
            manager.cancel(alarm(context, key))
        }
        for ((key, time) in changes.schedule) {
            val pending = alarm(context, key)
            if (exact) {
                try {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending)
                    continue
                } catch (_: SecurityException) { /* Permission changed during scheduling. */ }
            }
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending)
        }
        val metaJson = encodeAlertMeta(planned)
        if (legacyKeys.isNotEmpty() || previous != desired ||
            prefs.getBoolean("exact", false) != exact || prefs.getString(ALERT_META, null) != metaJson
        ) {
            prefs.edit()
                .remove("keys")
                .putString(SCHEDULED, JSONObject(desired).toString())
                .putBoolean("exact", exact)
                .putString(ALERT_META, metaJson)
                .apply()
        }
        if (snoozes.size != readSnoozes(prefs).size) {
            writeSnoozes(prefs, snoozes)
        }
        updateCountdownNotification(context, prefs, snapshot, semester, semesters, now)
        scheduleCountdownBoundary(context, semester, semesters, snapshot, now)
    }

    private fun refreshCountdownBoundary(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val snapshot = ReminderPreferences.read(prefs)
        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull()
        val now = System.currentTimeMillis()
        updateCountdownNotification(context, prefs, snapshot, semester, semesters, now)
        scheduleCountdownBoundary(context, semester, semesters, snapshot, now)
    }

    private fun scheduleCountdownBoundary(
        context: Context,
        semester: Semester?,
        semesters: List<Semester>,
        snapshot: ReminderSettingsSnapshot,
        now: Long
    ) {
        val manager = context.getSystemService(AlarmManager::class.java)
        val pending = boundaryAlarm(context)
        manager.cancel(pending)
        if (semester == null || !snapshot.countdown || !canPostNotifications(context)) return
        val boundary = nextCountdownBoundary(context, semester, semesters, snapshot, now) ?: return
        val exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()
        try {
            if (exact) {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, boundary, pending)
            } else {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, boundary, pending)
            }
        } catch (_: SecurityException) {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, boundary, pending)
        }
    }

    private fun countdownPick(
        context: Context,
        semester: Semester,
        semesters: List<Semester>,
        now: Long
    ): NextSchedulePick? {
        val isDefaultSemester = semesters.firstOrNull()?.id == semester.id
        val courses = CourseDataManager.loadCourses(context).filter {
            it.semesterId == semester.id || (it.semesterId.isNullOrBlank() && isDefaultSemester)
        }
        val events = CourseDataManager.loadSchedules(context).filter {
            !it.isTask && (it.semesterId == semester.id || (it.semesterId.isNullOrBlank() && isDefaultSemester))
        }
        val currentWeek = org.classflow.data.local.TimelineProjection.calculateCurrentWeek(
            semester.startDate, semester.totalWeeks, java.util.Date(now),
            org.classflow.data.local.TimelineProjection.deviceTimeZoneId()
        )
        val occurrences = org.classflow.data.local.TimelineProjection.projectOccurrences(
            courses = courses,
            schedules = events,
            selectedWeek = currentWeek,
            currentWeek = currentWeek,
            sectionTimes = CourseDataManager.loadSectionTimes(context),
            totalWeeks = semester.totalWeeks,
            showNonCurrentWeekCourses = false,
            semesterStartDate = semester.startDate,
            exceptions = CourseDataManager.loadExceptions(context)
        )
        val zonedNow = java.time.Instant.ofEpochMilli(now).atZone(ZoneId.systemDefault())
        return NextScheduleItem.pick(occurrences, zonedNow.toLocalDate(), zonedNow.hour * 60 + zonedNow.minute)
    }

    /** Next class start/end transition (or midnight) so the countdown label never stays stale. */
    private fun nextCountdownBoundary(
        context: Context,
        semester: Semester,
        semesters: List<Semester>,
        snapshot: ReminderSettingsSnapshot,
        now: Long
    ): Long? {
        if (!snapshot.countdown) return null
        val zone = ZoneId.systemDefault()
        val local = java.time.Instant.ofEpochMilli(now).atZone(zone)
        val midnight = local.toLocalDate().plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli() + 1000L
        val pick = countdownPick(context, semester, semesters, now) ?: return midnight
        val targetMinute = if (pick.isOngoing) pick.endMinutes else pick.startMinutes
        val targetDate = runCatching { java.time.LocalDate.parse(pick.item.date.take(10)) }.getOrNull()
        if (targetDate != null) {
            val extraDays = (targetMinute / 1440).toLong()
            val modMinute = targetMinute % 1440
            val target = targetDate.plusDays(extraDays).atTime(modMinute / 60, modMinute % 60)
                .atZone(zone).toInstant().toEpochMilli() + 1000L
            if (target > now) return minOf(target, midnight)
        }
        return minOf(now + 60_000L, midnight)
    }

    private fun updateCountdownNotification(
        context: Context,
        prefs: android.content.SharedPreferences,
        snapshot: ReminderSettingsSnapshot,
        semester: Semester?,
        semesters: List<Semester>,
        now: Long
    ) {
        runCatching {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!snapshot.countdown || semester == null || !canPostNotifications(context)) {
                manager.cancel(COUNTDOWN_NOTIFICATION_ID)
                return@runCatching
            }
            val pick = countdownPick(context, semester, semesters, now)
            if (pick == null) {
                manager.cancel(COUNTDOWN_NOTIFICATION_ID)
                return@runCatching
            }
            val isCourse = pick.item.calendarEventId == null && !pick.item.isTask
            val channel = manager.getNotificationChannel(COUNTDOWN_CHANNEL)
                ?: NotificationChannel(COUNTDOWN_CHANNEL, "上课倒计时", NotificationManager.IMPORTANCE_LOW).also {
                    manager.createNotificationChannel(it)
                }
            val open = PendingIntent.getActivity(
                context, 1,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    .putExtra("open_tab", "timetable"),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val prefix = when {
                pick.isOngoing && isCourse -> "上课中"
                pick.isOngoing -> "进行中"
                isCourse -> "下一节"
                else -> "下个日程"
            }
            val location = pick.item.location?.trim()?.takeIf { it.isNotEmpty() }
            val contentText = if (pick.isOngoing) {
                buildString {
                    append("剩余时间")
                    append(" · ")
                    append(location ?: (pick.item.endTime?.take(5) ?: "进行中"))
                }
            } else {
                buildString {
                    append(pick.item.startTime?.take(5).orEmpty())
                    append(" · ")
                    append(location ?: "还有 ${pick.startsInMinutes} 分钟")
                }
            }
            val targetMinute = if (pick.isOngoing) pick.endMinutes else pick.startMinutes
            val targetMillis = runCatching {
                java.time.LocalDate.parse(pick.item.date.take(10))
                    .atTime(targetMinute / 60, targetMinute % 60)
                    .atZone(ZoneId.systemDefault())
                    .toInstant().toEpochMilli()
            }.getOrNull()
            val whenMillis = targetMillis ?: (now + if (pick.isOngoing) {
                pick.remainingMinutes * 60_000L
            } else {
                pick.startsInMinutes * 60_000L
            })
            val notification = NotificationCompat.Builder(context, COUNTDOWN_CHANNEL)
                .setSmallIcon(android.R.drawable.ic_menu_my_calendar)
                .setContentTitle("$prefix · ${pick.item.title}")
                .setContentText(contentText)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setWhen(whenMillis)
                .setContentIntent(open)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .build()
            manager.notify(COUNTDOWN_NOTIFICATION_ID, notification)
        }
    }

    private fun canPostNotifications(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        return NotificationManagerCompat.from(context).areNotificationsEnabled()
    }

    @Synchronized private fun deliver(context: Context, key: String) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val scheduled = readScheduled(prefs)
        val expected = scheduled[key] ?: return
        if (expected > now) return
        prefs.edit().putString(SCHEDULED, JSONObject(scheduled - key).toString()).apply()
        if (key == ReminderAlarmChanges.REFRESH_KEY) { rebuild(context, rearm = false); return }
        if (!canPostNotifications(context)) return

        val snoozes = readSnoozes(prefs)
        val snoozed = snoozes[key]
        if (snoozed != null) {
            prefs.edit().putString(SNOOZES, encodeSnoozes(snoozes - key).toString()).apply()
            postPlannedReminder(context, snoozed.second)
            return
        }

        val semesters = CourseDataManager.loadSemesters(context)
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull() ?: return
        val snapshot = ReminderPreferences.read(prefs)
        val plan = loadPlans(context, semester, semesters, snapshot, now - 60 * 60_000L)
            .firstOrNull { it.key == key && it.fireAt == expected }
        if (plan != null) postPlannedReminder(context, plan)
    }

    private fun postPlannedReminder(context: Context, reminder: PlannedReminder) {
        val snapshot = ReminderPreferences.read(context)
        val channel = ensureChannel(context, snapshot.headsUp, snapshot.soundId)
        val manager = context.getSystemService(NotificationManager::class.java)
        val openIntent = Intent(context, MainActivity::class.java)
            .setAction("org.classflow.REMINDER_OPEN")
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .setData(Uri.parse("classflow://open/${Uri.encode(reminder.key)}"))
            .putExtra("open_tab", reminder.targetTab)
            .putExtra("reminder_key", reminder.key)
            .putExtra("reminder_source_id", reminder.sourceId)
            .putExtra("reminder_event_date", reminder.eventDate)
            .putExtra("reminder_occurrence_id", reminder.occurrenceId)
            .putExtra("reminder_schedule_id", reminder.scheduleId)
        val open = PendingIntent.getActivity(
            context,
            reminder.key.hashCode(),
            openIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val text = reminder.subtitle.ifBlank { reminder.location ?: "日程即将开始" }
        val bigText = listOf(reminder.subtitle, reminder.body)
            .filter { it.isNotBlank() }
            .joinToString("\n")
            .ifBlank { text }
        val builder = NotificationCompat.Builder(context, channel?.id ?: channelId(snapshot.headsUp, snapshot.soundId))
            .setSmallIcon(android.R.drawable.ic_menu_my_calendar)
            .setContentTitle(reminder.title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(bigText))
            .setContentIntent(open)
            .setAutoCancel(true)
        if (reminder.allowsSnooze) {
            listOf(5, 10).forEach { minutes ->
                val actionIntent = Intent(context, ReminderActionReceiver::class.java)
                    .setAction(ACTION_SNOOZE)
                    .setData(Uri.parse("classflow://snooze/${Uri.encode(reminder.key)}/$minutes"))
                    .putExtra(EXTRA_KEY, reminder.key)
                    .putExtra(EXTRA_MINUTES, minutes)
                    .putExtra(EXTRA_PAYLOAD, encodeReminder(reminder).toString())
                val actionPending = PendingIntent.getBroadcast(
                    context,
                    (reminder.key + minutes).hashCode(),
                    actionIntent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                builder.addAction(
                    android.R.drawable.ic_lock_idle_alarm,
                    "稍后 $minutes 分钟",
                    actionPending
                )
            }
            builder.addAction(android.R.drawable.ic_menu_view, "查看", open)
        }
        if (snapshot.headsUp) {
            builder.setPriority(NotificationCompat.PRIORITY_HIGH)
        }
        if (snapshot.timeSensitive && reminder.category != ReminderCategory.DAILY_BRIEFING) {
            builder.setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
        }
        if (reminder.colorHex != null) {
            runCatching {
                val color = android.graphics.Color.parseColor(reminder.colorHex)
                builder.setColor(color)
                builder.setColorized(false)
            }
        }
        runCatching { manager.notify(reminder.key, 0, builder.build()) }
    }

    fun notifyImmediate(
        context: Context,
        title: String,
        text: String,
        body: String = "",
        targetTab: String = "study",
        tag: String = "focus_complete"
    ) {
        if (!canPostNotifications(context)) return
        val snapshot = ReminderPreferences.read(context)
        val channel = ensureChannel(context, snapshot.headsUp, snapshot.soundId)
        val manager = context.getSystemService(NotificationManager::class.java)
        val open = PendingIntent.getActivity(
            context,
            tag.hashCode(),
            Intent(context, MainActivity::class.java)
                .setAction("org.classflow.REMINDER_OPEN")
                .putExtra("open_tab", targetTab),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = NotificationCompat.Builder(context, channel?.id ?: channelId(snapshot.headsUp, snapshot.soundId))
            .setSmallIcon(android.R.drawable.ic_menu_my_calendar)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .setAutoCancel(true)
        if (body.isNotBlank()) builder.setStyle(NotificationCompat.BigTextStyle().bigText(body))
        if (snapshot.headsUp) builder.setPriority(NotificationCompat.PRIORITY_HIGH)
        if (snapshot.timeSensitive) {
            builder.setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
        }
        runCatching { manager.notify(tag, 0, builder.build()) }
    }

    @Synchronized
    fun scheduleSnooze(context: Context, reminder: PlannedReminder, minutes: Int) {
        if (reminder.key == "preview_reminder" || reminder.sourceId == "preview") return
        val app = context.applicationContext
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val snoozeKey = ReminderSnooze.snoozeKey(reminder.key, minutes, now)
        val fireAt = ReminderSnooze.fireAt(minutes, now)
        val snoozes = readSnoozes(prefs).toMutableMap()
        snoozes[snoozeKey] = fireAt to reminder.copy(key = snoozeKey, fireAt = fireAt)
        writeSnoozes(prefs, snoozes)
        val scheduled = readScheduled(prefs).toMutableMap()
        scheduled[snoozeKey] = fireAt
        prefs.edit().putString(SCHEDULED, JSONObject(scheduled).toString()).apply()
        val manager = app.getSystemService(AlarmManager::class.java)
        val exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()
        val pending = alarm(app, snoozeKey)
        if (exact) {
            try {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pending)
                return
            } catch (_: SecurityException) { /* fall through */ }
        }
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pending)
    }

    private fun encodeReminder(reminder: PlannedReminder): JSONObject = JSONObject().apply {
        put("key", reminder.key)
        put("title", reminder.title)
        if (reminder.location != null) put("location", reminder.location)
        put("fireAt", reminder.fireAt)
        put("category", reminder.category.name)
        put("subtitle", reminder.subtitle)
        put("body", reminder.body)
        put("targetTab", reminder.targetTab)
        if (reminder.sourceId != null) put("sourceId", reminder.sourceId)
        if (reminder.eventDate != null) put("eventDate", reminder.eventDate)
        if (reminder.colorHex != null) put("colorHex", reminder.colorHex)
        put("startTimeText", reminder.startTimeText)
        if (reminder.eventStartAt != null) put("eventStartAt", reminder.eventStartAt)
        if (reminder.occurrenceId != null) put("occurrenceId", reminder.occurrenceId)
        if (reminder.scheduleId != null) put("scheduleId", reminder.scheduleId)
        put("allowsSnooze", reminder.allowsSnooze)
    }

    internal fun decodeReminder(json: JSONObject): PlannedReminder? = runCatching {
        PlannedReminder(
            key = json.getString("key"),
            title = json.getString("title"),
            location = json.optString("location").takeIf { json.has("location") && !json.isNull("location") },
            fireAt = json.getLong("fireAt"),
            category = runCatching { ReminderCategory.valueOf(json.optString("category", "COURSE")) }
                .getOrDefault(ReminderCategory.COURSE),
            subtitle = json.optString("subtitle"),
            body = json.optString("body"),
            targetTab = json.optString("targetTab", "timetable"),
            sourceId = json.optString("sourceId").takeIf { json.has("sourceId") && !json.isNull("sourceId") },
            eventDate = json.optString("eventDate").takeIf { json.has("eventDate") && !json.isNull("eventDate") },
            colorHex = json.optString("colorHex").takeIf { json.has("colorHex") && !json.isNull("colorHex") },
            startTimeText = json.optString("startTimeText"),
            eventStartAt = if (json.has("eventStartAt") && !json.isNull("eventStartAt")) json.getLong("eventStartAt") else null,
            allowsSnooze = json.optBoolean("allowsSnooze", true),
            occurrenceId = json.optString("occurrenceId").takeIf {
                json.has("occurrenceId") && !json.isNull("occurrenceId") && it.isNotBlank()
            },
            scheduleId = json.optString("scheduleId").takeIf {
                json.has("scheduleId") && !json.isNull("scheduleId") && it.isNotBlank()
            }
        )
    }.getOrNull()

    private fun readSnoozes(prefs: android.content.SharedPreferences): Map<String, Pair<Long, PlannedReminder>> =
        runCatching {
            val root = JSONObject(prefs.getString(SNOOZES, "{}") ?: "{}")
            buildMap {
                root.keys().asSequence().forEach { key ->
                    val obj = root.optJSONObject(key) ?: return@forEach
                    val reminder = decodeReminder(obj) ?: return@forEach
                    put(key, reminder.fireAt to reminder)
                }
            }
        }.getOrDefault(emptyMap())

    private fun encodeSnoozes(map: Map<String, Pair<Long, PlannedReminder>>): JSONObject =
        JSONObject().apply {
            map.forEach { (key, entry) -> put(key, encodeReminder(entry.second)) }
        }

    private fun writeSnoozes(prefs: android.content.SharedPreferences, map: Map<String, Pair<Long, PlannedReminder>>) {
        prefs.edit().putString(SNOOZES, encodeSnoozes(map).toString()).apply()
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ReminderScheduler.ACTION_REMINDER ||
            intent.action == ReminderScheduler.ACTION_COUNTDOWN_BOUNDARY
        ) ReminderScheduler.receive(context, intent, goAsync())
    }
}

class ReminderActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ReminderScheduler.ACTION_SNOOZE) return
        val key = intent.getStringExtra(ReminderScheduler.EXTRA_KEY) ?: return
        val minutes = intent.getIntExtra(ReminderScheduler.EXTRA_MINUTES, 5)
        val payload = intent.getStringExtra(ReminderScheduler.EXTRA_PAYLOAD)
            ?.let { runCatching { ReminderScheduler.decodeReminder(JSONObject(it)) }.getOrNull() } ?: return
        runCatching { NotificationManagerCompat.from(context).cancel(key, 0) }
        if (key == "preview_reminder" || payload.sourceId == "preview") return
        ReminderScheduler.scheduleSnooze(context, payload, minutes)
    }
}

class ReminderSystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
                AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)) return
        runCatching { FocusNotificationController.rescheduleAfterClockChange(context) }
        val pending = goAsync()
        val remaining = java.util.concurrent.atomic.AtomicInteger(2)
        val finishOne = {
            if (remaining.decrementAndGet() == 0) {
                pending.finish()
            }
        }
        try {
            org.classflow.widgets.NextClassWidgetRefresh.request(context) { finishOne() }
        } catch (_: Throwable) {
            finishOne()
        }
        ReminderScheduler.receive(context, intent) { finishOne() }
    }
}
