package org.classflow.notifications

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.classflow.ui.MainActivity
import org.classflow.ui.state.FocusTickResult
import org.classflow.ui.state.FocusTimerState
import org.classflow.ui.state.StudyFocusMode
import org.classflow.ui.state.TimerPhase
import org.json.JSONObject
import java.util.Locale

data class FocusNotificationModel(
    val title: String,
    val text: String,
    val subText: String?,
    val isActive: Boolean,
    val isBreak: Boolean,
    val usesChronometer: Boolean,
    val countDown: Boolean,
    val chronometerBaseAt: Long,
    val ongoing: Boolean,
    val toggleLabel: String,
    val settleLabel: String
)

/** Pure notification projection for the tablet adaptation of the macOS focus pill/companion. */
object FocusNotificationPlan {
    fun build(state: FocusTimerState, taskTitle: String?, now: Long): FocusNotificationModel {
        val active = state.phase != TimerPhase.IDLE ||
            state.isRunning ||
            (state.mode == StudyFocusMode.POMODORO && state.secondsRemaining < state.durationMinutes * 60) ||
            (state.mode == StudyFocusMode.COUNT_UP && state.countUpSeconds > 0)
        val cleanTitle = taskTitle?.trim()?.takeIf { it.isNotEmpty() }
        if (!active) {
            return FocusNotificationModel(
                title = "", text = "", subText = null, isActive = false, isBreak = false,
                usesChronometer = false, countDown = false, chronometerBaseAt = now,
                ongoing = false, toggleLabel = "", settleLabel = ""
            )
        }
        if (state.isBreakPhase) {
            val longBreak = state.phase == TimerPhase.LONG_BREAK
            val title = if (longBreak) "长休息" else "短休息"
            val remaining = state.secondsRemaining.coerceAtLeast(0)
            val text = if (state.isRunning) {
                "休息中 · 剩余时间"
            } else {
                "休息已暂停 · 剩余 ${formatClock(remaining)}"
            }
            return FocusNotificationModel(
                title = title,
                text = text,
                subText = if (longBreak) "15 分钟长休息 · 放松一下" else "5 分钟短休息 · 放松一下",
                isActive = true,
                isBreak = true,
                usesChronometer = state.isRunning,
                countDown = true,
                chronometerBaseAt = now + remaining * 1000L,
                ongoing = true,
                toggleLabel = if (state.isRunning) "暂停" else "继续休息",
                settleLabel = "跳过休息"
            )
        }
        if (state.mode == StudyFocusMode.COUNT_UP) {
            val elapsed = state.countUpSeconds.coerceAtLeast(0)
            return FocusNotificationModel(
                title = cleanTitle ?: "正向计时",
                text = if (state.isRunning) "正向计时 · 已专注时间" else "已暂停 · 已专注 ${formatClock(elapsed)}",
                subText = if (cleanTitle != null) null else "自由专注",
                isActive = true,
                isBreak = false,
                usesChronometer = state.isRunning,
                countDown = false,
                chronometerBaseAt = now - elapsed * 1000L,
                ongoing = true,
                toggleLabel = if (state.isRunning) "暂停" else "继续",
                settleLabel = "结算"
            )
        }
        val remaining = state.secondsRemaining.coerceAtLeast(0)
        return FocusNotificationModel(
            title = cleanTitle ?: "专注中",
            text = if (state.isRunning) "专注中 · 剩余时间" else "已暂停 · 剩余 ${formatClock(remaining)}",
            subText = if (cleanTitle != null) "番茄钟 · 专注中" else "自由专注",
            isActive = true,
            isBreak = false,
            usesChronometer = state.isRunning,
            countDown = true,
            chronometerBaseAt = now + remaining * 1000L,
            ongoing = true,
            toggleLabel = if (state.isRunning) "暂停" else "继续",
            settleLabel = "结算"
        )
    }

    private fun formatClock(totalSeconds: Int): String {
        val clamped = totalSeconds.coerceAtLeast(0)
        val h = clamped / 3600
        val m = (clamped % 3600) / 60
        val s = clamped % 60
        return if (h > 0) {
            String.format(Locale.US, "%d:%02d:%02d", h, m, s)
        } else {
            String.format(Locale.US, "%02d:%02d", m, s)
        }
    }
}

data class FocusPendingCompletion(
    val minutes: Int,
    val title: String?,
    val taskId: String? = null,
    val sessionId: String? = null,
    val focusMode: String? = null,
    /** "complete" for a finished pomodoro, "settle" for a manual stop that must not enter break. */
    val kind: String = "complete"
)

internal data class FocusSessionSnapshot(
    val state: FocusTimerState,
    val taskTitle: String?,
    val completedMinutes: Int = 0,
    val completedBreak: Boolean = false
)

object FocusNotificationController {
    const val CHANNEL = "classflow_focus_timer"
    const val NOTIFICATION_ID = 40961
    const val ACTION_TOGGLE = "org.classflow.FOCUS_TOGGLE"
    const val ACTION_SETTLE = "org.classflow.FOCUS_SETTLE"
    const val CMD_TOGGLE = "toggle"
    const val CMD_SETTLE = "settle"
    const val CMD_COMPLETE = "complete"
    const val CMD_BREAK_FINISHED = "break_finished"

    private const val SESSION_PREFS = "classflow_focus_session"
    private const val KEY_SESSION = "session_json"
    private const val KEY_PENDING_COMPLETION = "pending_completion_json"
    private const val ALARM_REQUEST_CODE = 40963
    private const val ACTION_COMPLETE = "org.classflow.FOCUS_COMPLETE"
    private const val EXTRA_SESSION_ID = "focus_session_id"
    private const val EXTRA_EXPECTED_AT = "focus_expected_at"
    private const val EXTRA_TASK_ID = "focus_task_id"
    private const val EXTRA_MINUTES = "focus_minutes"
    private const val EXTRA_TITLE = "focus_title"

    @Volatile
    var actionListener: ((String) -> Unit)? = null

    private var lastSignature: String? = null
    private var lastAlarmKey: String? = null
    private var lastPersistedState: FocusTimerState? = null
    private var lastPersistedTitle: String? = null
    private var lastPersistAt: Long = 0L

    @Synchronized
    fun markExternalCompletion(
        minutes: Int,
        title: String?,
        taskId: String? = null,
        sessionId: String? = null,
        focusMode: String? = null,
        kind: String = "complete"
    ) {
        val app = currentAppContext ?: return
        val json = JSONObject().apply {
            put("minutes", minutes.coerceAtLeast(1))
            if (title != null) put("title", title)
            if (taskId != null) put("taskId", taskId)
            if (sessionId != null) put("sessionId", sessionId)
            if (focusMode != null) put("focusMode", focusMode)
            put("kind", kind)
        }
        app.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_PENDING_COMPLETION, json.toString()).apply()
    }

    @Synchronized
    fun consumeExternalCompletion(): FocusPendingCompletion? {
        val app = currentAppContext ?: return null
        val prefs = app.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PENDING_COMPLETION, null) ?: return null
        prefs.edit().remove(KEY_PENDING_COMPLETION).apply()
        return runCatching {
            val json = JSONObject(raw)
            FocusPendingCompletion(
                minutes = json.optInt("minutes", 25).coerceAtLeast(1),
                title = json.optString("title").takeIf { json.has("title") && !json.isNull("title") },
                taskId = json.optString("taskId").takeIf { json.has("taskId") && !json.isNull("taskId") },
                sessionId = json.optString("sessionId").takeIf { json.has("sessionId") && !json.isNull("sessionId") },
                focusMode = json.optString("focusMode").takeIf {
                    json.has("focusMode") && !json.isNull("focusMode") && it.isNotBlank()
                },
                kind = json.optString("kind", "complete").takeIf { it == "settle" } ?: "complete"
            )
        }.getOrNull()
    }

    // Application context is installed by ClassFlowApplication so BroadcastReceivers can persist
    // completion results even when no Activity/ViewModel exists in the process.
    @Volatile
    private var currentAppContext: Context? = null

    fun installContext(context: Context) {
        currentAppContext = context.applicationContext
    }

    fun sync(context: Context, state: FocusTimerState, taskTitle: String?, force: Boolean = false) {
        val app = context.applicationContext
        currentAppContext = app
        val now = System.currentTimeMillis()
        val prev = lastPersistedState
        val significantChange = force || prev == null ||
            state.mode != prev.mode || state.phase != prev.phase || state.isRunning != prev.isRunning ||
            state.durationMinutes != prev.durationMinutes || state.activeTaskId != prev.activeTaskId ||
            state.completedPomodoroCount != prev.completedPomodoroCount ||
            state.sessionId != prev.sessionId || taskTitle != lastPersistedTitle ||
            (!state.isRunning && state != prev)
        val duePeriodicPersist = prev != null && state.isRunning && now - lastPersistAt >= 15_000L
        // While running, unchanged states need no work between the 15s persistence/permission checks.
        if (!significantChange && !duePeriodicPersist) return
        if (significantChange || duePeriodicPersist) {
            saveSession(app, state, taskTitle)
            lastPersistedState = state
            lastPersistedTitle = taskTitle
            lastPersistAt = now
        }
        // Completion alarm is required for background/Doze completion regardless of whether the
        // ongoing focus notification card is enabled.
        val alarmKey = when {
            state.isRunning && state.phase == TimerPhase.FOCUSING && state.mode == StudyFocusMode.POMODORO ->
                "arm:${state.sessionId ?: state.durationMinutes}"
            state.isRunning && state.isBreakPhase ->
                "break:${state.sessionId ?: state.secondsRemaining}"
            else -> "off"
        }
        if (alarmKey != lastAlarmKey) {
            lastAlarmKey = alarmKey
            if (alarmKey == "off") cancelCompletionAlarm(app) else scheduleCompletionAlarm(app, state, taskTitle)
        }
        val enabled = runCatching { ReminderPreferences.read(app).focusNotification }.getOrDefault(false)
        val model = FocusNotificationPlan.build(state, taskTitle, now)
        if (!enabled || !model.isActive) {
            // Always clear stale ongoing cards (including ones left by a dead process).
            cancelOngoing(app)
            lastSignature = null
            return
        }
        val permissionEnabled = runCatching {
            androidx.core.app.NotificationManagerCompat.from(app).areNotificationsEnabled()
        }.getOrDefault(true)
        val signature = buildString {
            append(state.mode.name).append('|').append(state.phase.name).append('|')
            append(state.isRunning).append('|').append(state.durationMinutes).append('|')
            append(permissionEnabled).append('|').append(taskTitle.orEmpty()).append('|')
            if (!state.isRunning) {
                append(state.secondsRemaining).append('|').append(state.countUpSeconds)
            }
        }
        if (signature == lastSignature) return
        lastSignature = signature
        postOngoing(app, model)
    }

    fun refreshFromStore(context: Context) {
        val app = context.applicationContext
        installContext(app)
        val stored = loadSession(app) ?: return
        if (stored.completedMinutes > 0) {
            markExternalCompletion(
                stored.completedMinutes,
                stored.taskTitle,
                stored.state.activeTaskId,
                stored.state.sessionId,
                focusMode = "番茄钟"
            )
            actionListener?.invoke(CMD_COMPLETE)
        } else if (stored.completedBreak) {
            actionListener?.invoke(CMD_BREAK_FINISHED)
        }
        sync(app, stored.state, stored.taskTitle, force = true)
    }

    fun onSessionCompleted(context: Context, taskTitle: String?, minutes: Int) {
        val app = context.applicationContext
        lastAlarmKey = "off"
        cancelCompletionAlarm(app)
        val title = taskTitle?.trim()?.takeIf { it.isNotEmpty() } ?: "自由专注"
        ReminderScheduler.notifyImmediate(
            context = app,
            title = "专注完成：$title",
            text = "本次专注 $minutes 分钟",
            body = "起来活动一下，休息片刻吧。",
            targetTab = "study",
            tag = "focus_complete"
        )
    }

    internal fun handleCompletionAlarm(context: Context, intent: Intent) {
        val app = context.applicationContext
        installContext(app)
        if (intent.action != ACTION_COMPLETE) return
        val expectedSession = intent.getStringExtra(EXTRA_SESSION_ID)
        val snapshot = loadSession(app) ?: return
        val currentSession = snapshot.state.sessionId
        if (expectedSession != null && currentSession != null && expectedSession != currentSession) return
        val expectedAt = intent.getLongExtra(EXTRA_EXPECTED_AT, 0L)
        val earlyForRunning = snapshot.state.isRunning &&
            (snapshot.state.phase == TimerPhase.FOCUSING || snapshot.state.isBreakPhase) &&
            expectedAt > 0L && System.currentTimeMillis() < expectedAt - 2_000L
        if (earlyForRunning) {
            // Clock moved backwards: keep the session alive and re-arm the one-shot alarm.
            scheduleCompletionAlarmAt(app, snapshot.state, snapshot.taskTitle, expectedAt)
            return
        }
        if (snapshot.completedMinutes <= 0 && (snapshot.completedBreak ||
                (snapshot.state.isRunning && snapshot.state.isBreakPhase))
        ) {
            runCatching {
                app.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
            }
            clearSession(app)
            lastPersistedState = null
            lastAlarmKey = "off"
            actionListener?.invoke(CMD_BREAK_FINISHED)
            return
        }
        val minutes: Int
        val title: String?
        var taskIdFallback: String? = null
        when {
            snapshot.completedMinutes > 0 -> {
                minutes = snapshot.completedMinutes
                title = snapshot.taskTitle
            }
            snapshot.state.isRunning && snapshot.state.phase == TimerPhase.FOCUSING &&
                snapshot.state.mode == StudyFocusMode.POMODORO -> {
                minutes = intent.getIntExtra(EXTRA_MINUTES, snapshot.state.durationMinutes).coerceAtLeast(1)
                title = snapshot.taskTitle ?: intent.getStringExtra(EXTRA_TITLE)
                taskIdFallback = intent.getStringExtra(EXTRA_TASK_ID)
            }
            else -> return
        }
        markExternalCompletion(
            minutes, title, snapshot.state.activeTaskId ?: taskIdFallback, snapshot.state.sessionId,
            focusMode = "番茄钟"
        )
        onSessionCompleted(context, title, minutes)
        runCatching {
            app.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
        }
        clearSession(app)
        actionListener?.invoke(CMD_COMPLETE)
    }

    private fun postOngoing(context: Context, model: FocusNotificationModel) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL) == null) {
            val channel = NotificationChannel(
                CHANNEL, "专注计时", NotificationManager.IMPORTANCE_LOW
            ).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }
        val toggle = PendingIntent.getBroadcast(
            context,
            40964,
            Intent(context, FocusActionReceiver::class.java).setAction(ACTION_TOGGLE),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val settle = PendingIntent.getBroadcast(
            context,
            40965,
            Intent(context, FocusActionReceiver::class.java).setAction(ACTION_SETTLE),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val open = PendingIntent.getActivity(
            context,
            40966,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .setAction("org.classflow.FOCUS_OPEN")
                .putExtra("open_tab", "study"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(model.title)
            .setContentText(model.text)
            .setContentIntent(open)
            .setOngoing(model.ongoing)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_STOPWATCH)
            .addAction(
                if (model.toggleLabel == "暂停") android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                model.toggleLabel,
                toggle
            )
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, model.settleLabel, settle)
        if (!model.subText.isNullOrBlank()) builder.setSubText(model.subText)
        if (model.usesChronometer) {
            builder.setUsesChronometer(true)
                .setChronometerCountDown(model.countDown)
                .setWhen(model.chronometerBaseAt)
                .setShowWhen(true)
        } else {
            builder.setShowWhen(false)
        }
        runCatching { manager.notify(NOTIFICATION_ID, builder.build()) }
    }

    private fun cancelOngoing(context: Context) {
        runCatching {
            context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
        }
    }

    private fun completionIntent(
        context: Context,
        title: String?,
        minutes: Int,
        sessionId: String?,
        taskId: String?,
        expectedAt: Long
    ): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE,
            Intent(context, FocusCompletionReceiver::class.java)
                .setAction(ACTION_COMPLETE)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_MINUTES, minutes)
                .putExtra(EXTRA_SESSION_ID, sessionId)
                .putExtra(EXTRA_TASK_ID, taskId)
                .putExtra(EXTRA_EXPECTED_AT, expectedAt),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    private fun needsCompletionAlarm(state: FocusTimerState): Boolean =
        state.isRunning && (
            (state.phase == TimerPhase.FOCUSING && state.mode == StudyFocusMode.POMODORO) ||
                state.isBreakPhase
            )

    private fun scheduleCompletionAlarm(context: Context, state: FocusTimerState, taskTitle: String?) {
        val manager = context.getSystemService(AlarmManager::class.java)
        if (!needsCompletionAlarm(state)) {
            manager.cancel(completionIntent(context, null, 0, null, null, 0L))
            return
        }
        val expectedAt = System.currentTimeMillis() + state.secondsRemaining.coerceAtLeast(0) * 1000L
        scheduleCompletionAlarmAt(context, state, taskTitle, expectedAt)
    }

    private fun scheduleCompletionAlarmAt(
        context: Context,
        state: FocusTimerState,
        taskTitle: String?,
        expectedAt: Long
    ) {
        val manager = context.getSystemService(AlarmManager::class.java)
        val triggerAt = expectedAt + 2500L
        val pending = completionIntent(
            context, taskTitle, state.durationMinutes, state.sessionId, state.activeTaskId, expectedAt
        )
        try {
            if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
            } else {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
            }
        } catch (_: SecurityException) {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        }
    }

    /** Re-arms the one-shot completion alarm after reboot or a system clock/timezone change. */
    @Synchronized
    fun rescheduleAfterClockChange(context: Context) {
        val app = context.applicationContext
        installContext(app)
        val stored = loadSession(app)
        if (stored != null && stored.completedMinutes > 0) {
            markExternalCompletion(
                stored.completedMinutes,
                stored.taskTitle,
                stored.state.activeTaskId,
                stored.state.sessionId,
                focusMode = "番茄钟"
            )
            onSessionCompleted(app, stored.taskTitle, stored.completedMinutes)
            clearSession(app)
            lastAlarmKey = "off"
            lastPersistedState = null
            cancelCompletionAlarm(app)
            runCatching { app.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID) }
            return
        }
        if (stored != null && stored.completedBreak) {
            clearSession(app)
            lastAlarmKey = "off"
            lastPersistedState = null
            cancelCompletionAlarm(app)
            runCatching { app.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID) }
            actionListener?.invoke(CMD_BREAK_FINISHED)
            return
        }
        if (stored != null && needsCompletionAlarm(stored.state)) {
            val now = System.currentTimeMillis()
            saveSession(app, stored.state, stored.taskTitle)
            lastPersistedState = stored.state
            lastPersistedTitle = stored.taskTitle
            lastPersistAt = now
            lastAlarmKey = if (stored.state.isBreakPhase) {
                "break:${stored.state.sessionId ?: stored.state.secondsRemaining}"
            } else {
                "arm:${stored.state.sessionId ?: stored.state.durationMinutes}"
            }
            scheduleCompletionAlarm(app, stored.state, stored.taskTitle)
        } else {
            lastAlarmKey = "off"
            cancelCompletionAlarm(app)
        }
    }

    private fun cancelCompletionAlarm(context: Context) {
        val manager = context.getSystemService(AlarmManager::class.java)
        manager.cancel(completionIntent(context, null, 0, null, null, 0L))
    }

    internal fun saveSession(context: Context, state: FocusTimerState, taskTitle: String?) {
        val json = JSONObject().apply {
            put("mode", state.mode.name)
            put("phase", state.phase.name)
            put("durationMinutes", state.durationMinutes)
            put("secondsRemaining", state.secondsRemaining)
            put("countUpSeconds", state.countUpSeconds)
            put("isRunning", state.isRunning)
            put("completedPomodoroCount", state.completedPomodoroCount)
            put("savedAtEpochMs", System.currentTimeMillis())
            if (state.activeTaskId != null) put("activeTaskId", state.activeTaskId)
            if (state.sessionId != null) put("sessionId", state.sessionId)
            if (taskTitle != null) put("taskTitle", taskTitle)
        }
        context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_SESSION, json.toString()).apply()
    }

    internal fun loadSession(context: Context): FocusSessionSnapshot? = runCatching {
        val raw = context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
            .getString(KEY_SESSION, null) ?: return null
        val json = JSONObject(raw)
        val running = json.optBoolean("isRunning", false)
        val rawState = FocusTimerState(
            mode = runCatching { StudyFocusMode.valueOf(json.optString("mode", "POMODORO")) }
                .getOrDefault(StudyFocusMode.POMODORO),
            phase = runCatching { TimerPhase.valueOf(json.optString("phase", "IDLE")) }
                .getOrDefault(TimerPhase.IDLE),
            durationMinutes = json.optInt("durationMinutes", 25).coerceIn(1, 360),
            secondsRemaining = json.optInt("secondsRemaining", 25 * 60).coerceAtLeast(0),
            countUpSeconds = json.optInt("countUpSeconds", 0).coerceAtLeast(0),
            isRunning = running,
            completedPomodoroCount = json.optInt("completedPomodoroCount", 0),
            activeTaskId = json.optString("activeTaskId").takeIf {
                json.has("activeTaskId") && !json.isNull("activeTaskId")
            },
            sessionId = json.optString("sessionId").takeIf {
                json.has("sessionId") && !json.isNull("sessionId") && it.isNotBlank()
            } ?: if (running) java.util.UUID.randomUUID().toString() else null
        )
        val savedAt = json.optLong("savedAtEpochMs", 0L)
        val now = System.currentTimeMillis()
        val elapsedSeconds = if (running && savedAt > 0L && now > savedAt) {
            ((now - savedAt) / 1000L).coerceAtLeast(1L).coerceAtMost(60L * 24L * 3600L).toInt()
        } else 0
        val wasBreakRunning = running && rawState.isBreakPhase
        val advanced = if (elapsedSeconds > 0) rawState.advance(elapsedSeconds) else FocusTickResult(rawState)
        FocusSessionSnapshot(
            state = advanced.state,
            taskTitle = json.optString("taskTitle").takeIf { json.has("taskTitle") && !json.isNull("taskTitle") },
            completedMinutes = advanced.completedMinutes,
            completedBreak = wasBreakRunning && advanced.completedMinutes == 0 &&
                advanced.state.phase == TimerPhase.IDLE && !advanced.state.isRunning
        )
    }.getOrNull()

    internal fun clearSession(context: Context) {
        context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE).edit().remove(KEY_SESSION).apply()
    }

    /** Fallback when no ViewModel listener is attached (process restarted by notification action). */
    internal fun applyCommandFromStore(context: Context, command: String) {
        installContext(context.applicationContext)
        val stored = loadSession(context) ?: return
        if (stored.completedMinutes > 0) {
            markExternalCompletion(
                stored.completedMinutes,
                stored.taskTitle,
                stored.state.activeTaskId,
                stored.state.sessionId,
                focusMode = "番茄钟"
            )
            onSessionCompleted(context, stored.taskTitle, stored.completedMinutes)
            runCatching {
                context.applicationContext.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
            }
            clearSession(context)
            return
        }
        if (stored.completedBreak) {
            runCatching {
                context.applicationContext.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
            }
            clearSession(context)
            return
        }
        val state = stored.state
        if (state.isBreakPhase && command == CMD_SETTLE) {
            val next = state.settle().state
            sync(context, next, stored.taskTitle, force = true)
            return
        }
        if (command == CMD_SETTLE) {
            val result = state.settle()
            if (result.earnedMinutes > 0) {
                markExternalCompletion(
                    result.earnedMinutes,
                    stored.taskTitle,
                    state.activeTaskId,
                    state.sessionId,
                    focusMode = if (state.mode == StudyFocusMode.COUNT_UP) "正向计时" else "番茄钟",
                    kind = "settle"
                )
            }
            sync(context, result.state, stored.taskTitle, force = true)
            return
        }
        val next = when (command) {
            CMD_TOGGLE -> state.toggleRunning()
            else -> state
        }
        sync(context, next, stored.taskTitle, force = true)
    }
}

class FocusActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val command = when (intent.action) {
            FocusNotificationController.ACTION_TOGGLE -> FocusNotificationController.CMD_TOGGLE
            FocusNotificationController.ACTION_SETTLE -> FocusNotificationController.CMD_SETTLE
            else -> return
        }
        val listener = FocusNotificationController.actionListener
        if (listener != null) {
            listener(command)
        } else {
            FocusNotificationController.applyCommandFromStore(context, command)
        }
    }
}

class FocusCompletionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        FocusNotificationController.handleCompletionAlarm(context, intent)
    }
}
