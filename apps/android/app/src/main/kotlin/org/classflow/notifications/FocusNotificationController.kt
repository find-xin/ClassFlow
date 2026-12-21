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

object FocusNotificationController {
    const val CHANNEL = "classflow_focus_timer"
    const val NOTIFICATION_ID = 40961
    const val ACTION_TOGGLE = "org.classflow.FOCUS_TOGGLE"
    const val ACTION_SETTLE = "org.classflow.FOCUS_SETTLE"
    const val CMD_TOGGLE = "toggle"
    const val CMD_SETTLE = "settle"

    private const val SESSION_PREFS = "classflow_focus_session"
    private const val KEY_SESSION = "session_json"
    private const val ALARM_REQUEST_CODE = 40963
    private const val ACTION_COMPLETE = "org.classflow.FOCUS_COMPLETE"

    @Volatile
    var actionListener: ((String) -> Unit)? = null

    private var lastSignature: String? = null

    fun sync(context: Context, state: FocusTimerState, taskTitle: String?) {
        val app = context.applicationContext
        saveSession(app, state, taskTitle)
        val enabled = ReminderPreferences.read(app).focusNotification
        val model = FocusNotificationPlan.build(state, taskTitle, System.currentTimeMillis())
        if (!enabled || !model.isActive) {
            cancelOngoing(app)
            cancelCompletionAlarm(app)
            lastSignature = null
            return
        }
        scheduleCompletionAlarm(app, state, taskTitle)
        val signature = buildString {
            append(state.mode.name).append('|').append(state.phase.name).append('|')
            append(state.isRunning).append('|').append(state.durationMinutes).append('|')
            append(taskTitle.orEmpty()).append('|')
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
        val stored = loadSession(app) ?: return
        sync(app, stored.first, stored.second)
    }

    fun onSessionCompleted(context: Context, taskTitle: String?, minutes: Int) {
        val app = context.applicationContext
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

    private fun completionIntent(context: Context, title: String?, minutes: Int): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE,
            Intent(context, FocusCompletionReceiver::class.java)
                .setAction(ACTION_COMPLETE)
                .putExtra("focus_title", title)
                .putExtra("focus_minutes", minutes),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    private fun scheduleCompletionAlarm(context: Context, state: FocusTimerState, taskTitle: String?) {
        val manager = context.getSystemService(AlarmManager::class.java)
        if (!(state.isRunning && state.phase == TimerPhase.FOCUSING && state.mode == StudyFocusMode.POMODORO)) {
            manager.cancel(completionIntent(context, taskTitle, state.durationMinutes))
            return
        }
        val triggerAt = System.currentTimeMillis() + state.secondsRemaining.coerceAtLeast(0) * 1000L + 2500L
        val pending = completionIntent(context, taskTitle, state.durationMinutes)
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

    private fun cancelCompletionAlarm(context: Context) {
        val manager = context.getSystemService(AlarmManager::class.java)
        manager.cancel(completionIntent(context, null, 0))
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
            if (state.activeTaskId != null) put("activeTaskId", state.activeTaskId)
            if (taskTitle != null) put("taskTitle", taskTitle)
        }
        context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_SESSION, json.toString()).apply()
    }

    internal fun loadSession(context: Context): Pair<FocusTimerState, String?>? = runCatching {
        val raw = context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
            .getString(KEY_SESSION, null) ?: return null
        val json = JSONObject(raw)
        val state = FocusTimerState(
            mode = runCatching { StudyFocusMode.valueOf(json.optString("mode", "POMODORO")) }
                .getOrDefault(StudyFocusMode.POMODORO),
            phase = runCatching { TimerPhase.valueOf(json.optString("phase", "IDLE")) }
                .getOrDefault(TimerPhase.IDLE),
            durationMinutes = json.optInt("durationMinutes", 25).coerceIn(1, 360),
            secondsRemaining = json.optInt("secondsRemaining", 25 * 60).coerceAtLeast(0),
            countUpSeconds = json.optInt("countUpSeconds", 0).coerceAtLeast(0),
            isRunning = json.optBoolean("isRunning", false),
            completedPomodoroCount = json.optInt("completedPomodoroCount", 0),
            activeTaskId = json.optString("activeTaskId").takeIf {
                json.has("activeTaskId") && !json.isNull("activeTaskId")
            }
        )
        state to json.optString("taskTitle").takeIf { json.has("taskTitle") && !json.isNull("taskTitle") }
    }.getOrNull()

    internal fun clearSession(context: Context) {
        context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE).edit().remove(KEY_SESSION).apply()
    }

    /** Fallback when no ViewModel listener is attached (process restarted by notification action). */
    internal fun applyCommandFromStore(context: Context, command: String) {
        val stored = loadSession(context) ?: return
        val (state, title) = stored
        val next = when (command) {
            CMD_TOGGLE -> state.toggleRunning()
            CMD_SETTLE -> if (state.isBreakPhase) state.skipBreak() else state.reset()
            else -> state
        }
        sync(context, next, title)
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
        if (intent.action != "org.classflow.FOCUS_COMPLETE") return
        val title = intent.getStringExtra("focus_title")
        val minutes = intent.getIntExtra("focus_minutes", 25).coerceAtLeast(1)
        FocusNotificationController.onSessionCompleted(context, title, minutes)
        runCatching {
            context.getSystemService(NotificationManager::class.java)
                .cancel(FocusNotificationController.NOTIFICATION_ID)
        }
        FocusNotificationController.clearSession(context)
    }
}
