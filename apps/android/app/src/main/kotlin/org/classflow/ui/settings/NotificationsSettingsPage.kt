package org.classflow.ui.settings

import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Help
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.classflow.R
import org.classflow.automation.ChatGPTConnection
import org.classflow.automation.ChatGPTService
import org.classflow.data.local.SettingsManager
import org.classflow.data.model.AppSettings
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.SectionTime
import org.classflow.data.model.Semester
import org.classflow.data.model.TimetableProfile
import org.classflow.notifications.FocusNotificationController
import org.classflow.notifications.ReminderCategory
import org.classflow.notifications.ReminderScheduler
import org.classflow.notifications.ReminderSounds
import org.classflow.sync.FullSyncManager
import org.classflow.sync.S3StorageProvider
import org.classflow.sync.WebDAVStorageProvider
import org.classflow.ui.theme.ClassFlowTheme
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.ui.timetable.ImportType
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
internal fun NotificationsSettingsView() {
    val context = LocalContext.current
    val palette = settingsPalette()
    val reminderPrefs = remember {
        context.getSharedPreferences("classflow_reminder_state", Context.MODE_PRIVATE)
    }

    var enableNotifications by remember { mutableStateOf(reminderPrefs.getBoolean("courses", true)) }
    var leadMinutes by remember { mutableStateOf(reminderPrefs.getInt("lead", 15)) }
    var courseStartAlert by remember { mutableStateOf(reminderPrefs.getBoolean("course_start_alert", true)) }
    var calendarAlerts by remember { mutableStateOf(reminderPrefs.getBoolean("calendar_alerts", true)) }
    var calendarDefaultLead by remember { mutableStateOf(reminderPrefs.getInt("calendar_default_lead", 15)) }
    var allDayHour by remember { mutableStateOf(reminderPrefs.getInt("all_day_hour", 8)) }
    var allDayMinute by remember { mutableStateOf(reminderPrefs.getInt("all_day_minute", 30)) }
    var taskAlerts by remember { mutableStateOf(reminderPrefs.getBoolean("task_alerts", true)) }
    var taskLead by remember { mutableStateOf(reminderPrefs.getInt("task_lead", 30)) }
    var dailyBriefing by remember { mutableStateOf(reminderPrefs.getBoolean("daily_briefing", true)) }
    var briefingHour by remember { mutableStateOf(reminderPrefs.getInt("briefing_hour", 7)) }
    var briefingMinute by remember { mutableStateOf(reminderPrefs.getInt("briefing_minute", 30)) }
    var soundId by remember {
        mutableStateOf(reminderPrefs.getString("sound_id", ReminderSounds.DEFAULT_ID) ?: ReminderSounds.DEFAULT_ID)
    }
    var showSoundPicker by remember { mutableStateOf(false) }
    var headsUpEnabled by remember { mutableStateOf(reminderPrefs.getBoolean("heads_up", false)) }
    var timeSensitiveEnabled by remember { mutableStateOf(reminderPrefs.getBoolean("time_sensitive", false)) }
    var countdownEnabled by remember { mutableStateOf(reminderPrefs.getBoolean("countdown", false)) }
    var focusNotificationEnabled by remember { mutableStateOf(reminderPrefs.getBoolean("focus_notification", false)) }
    var notificationsAllowed by remember { mutableStateOf(isNotificationPermissionAllowed(context)) }
    var notificationPermissionDenied by remember { mutableStateOf(isNotificationPermissionDenied(context)) }
    var exactAlarmsAllowed by remember { mutableStateOf(isExactAlarmAllowed(context)) }
    val initialChannel = remember {
        runCatching { ReminderScheduler.ensureChannel(context, headsUpEnabled, soundId) }.getOrNull()
    }
    var channelImportance by remember { mutableStateOf(initialChannel?.importance) }
    var channelHasSound by remember { mutableStateOf(initialChannel?.sound != null) }

    fun refreshChannelState() {
        val channel = runCatching { ReminderScheduler.ensureChannel(context, headsUpEnabled, soundId) }.getOrNull()
        channelImportance = channel?.importance
        channelHasSound = channel?.sound != null
    }
    var pendingRefreshKey by remember { mutableStateOf(0) }
    // Settings toggles re-arm alarms asynchronously; refresh the queue snapshot periodically
    // only while the app is in the foreground so a backgrounded settings page does not rebuild plans.
    val queueRefreshTick by produceState(
        initialValue = 0,
        key1 = pendingRefreshKey,
        key2 = org.classflow.ui.AppForeground.isForeground
    ) {
        value = pendingRefreshKey
        if (!org.classflow.ui.AppForeground.isForeground) return@produceState
        while (true) {
            kotlinx.coroutines.delay(3_000L)
            value++
        }
    }
    val allPending by produceState(
        initialValue = emptyList<ReminderScheduler.PendingAlert>(),
        key1 = pendingRefreshKey,
        key2 = queueRefreshTick
    ) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            ReminderScheduler.pendingAlerts(context)
        }
    }
    val pendingCount = allPending.size
    var queueNotice by remember { mutableStateOf<String?>(null) }

    val notificationPermission = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        val allowedNow = isNotificationPermissionAllowed(context)
        notificationsAllowed = allowedNow
        notificationPermissionDenied = !allowedNow
        reminderPrefs.edit().putBoolean("notification_permission_denied", !allowedNow).apply()
        refreshChannelState()
        if (granted) ReminderScheduler.requestRebuild(context)
    }
    val notificationSettingsLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) {
        val allowedNow = isNotificationPermissionAllowed(context)
        notificationsAllowed = allowedNow
        notificationPermissionDenied = isNotificationPermissionDenied(context)
        if (allowedNow) {
            reminderPrefs.edit().putBoolean("notification_permission_denied", false).apply()
        }
        refreshChannelState()
    }
    val exactAlarmSettingsLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) {
        exactAlarmsAllowed = isExactAlarmAllowed(context)
        ReminderScheduler.requestRebuild(context)
    }

    fun openNotificationSettings() {
        val intent = Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName)
        runCatching { notificationSettingsLauncher.launch(intent) }.onFailure {
            runCatching {
                notificationSettingsLauncher.launch(
                    Intent(
                        android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:${context.packageName}")
                    )
                )
            }
        }
    }

    fun openExactAlarmSettings() {
        if (android.os.Build.VERSION.SDK_INT < 31) return
        val intent = Intent(
            android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
            Uri.parse("package:${context.packageName}")
        )
        runCatching { exactAlarmSettingsLauncher.launch(intent) }.onFailure {
            runCatching {
                exactAlarmSettingsLauncher.launch(
                    Intent(
                        android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:${context.packageName}")
                    )
                )
            }
        }
    }

    val importance = channelImportance
    val styleInfo: Pair<String, SettingsStatusTone> = when {
        importance == null -> "未知" to SettingsStatusTone.Neutral
        importance >= NotificationManager.IMPORTANCE_HIGH -> "提醒（持续显示）" to SettingsStatusTone.Positive
        importance == NotificationManager.IMPORTANCE_DEFAULT -> "横幅（自动消失）" to SettingsStatusTone.Warning
        else -> "无弹窗" to SettingsStatusTone.Negative
    }
    val soundLabel = if (channelHasSound) "已开启" else "已关闭"
    val soundTone = if (channelHasSound) SettingsStatusTone.Neutral else SettingsStatusTone.Negative

    val leadOptions = buildList {
        add(5 to "提前 5 分钟")
        add(10 to "提前 10 分钟")
        add(15 to "提前 15 分钟")
        add(30 to "提前 30 分钟")
        add(60 to "提前 1 小时")
        if (leadMinutes !in listOf(5, 10, 15, 30, 60)) {
            add(leadMinutes to "提前 $leadMinutes 分钟")
        }
    }.sortedBy { it.first }

    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        SettingsSection("系统权限") {
            SettingsCard {
                SettingsStatusRow(
                    label = "通知授权",
                    value = if (notificationsAllowed) "已允许" else "未授权",
                    tone = if (notificationsAllowed) SettingsStatusTone.Positive else SettingsStatusTone.Warning
                )
                SettingsDivider()
                SettingsStatusRow(
                    label = "弹窗样式",
                    value = styleInfo.first,
                    tone = styleInfo.second,
                    showIcon = false
                )
                SettingsDivider()
                SettingsStatusRow(
                    label = "系统提示音",
                    value = soundLabel,
                    tone = soundTone,
                    showIcon = false
                )
                SettingsDivider()
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    if (
                        !notificationsAllowed &&
                        !notificationPermissionDenied &&
                        android.os.Build.VERSION.SDK_INT >= 33
                    ) {
                        SettingsPrimaryButton(
                            label = "请求权限",
                            onClick = {
                                notificationPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                            }
                        )
                    }
                    if (notificationPermissionDenied) {
                        SettingsPrimaryButton(
                            label = "打开系统通知设置",
                            onClick = { openNotificationSettings() }
                        )
                    } else {
                        SettingsSecondaryButton(
                            label = "打开系统通知设置",
                            onClick = { openNotificationSettings() }
                        )
                    }
                }
            }
        }

        SettingsSection("提醒方式与提示音") {
            SettingsCard {
                SettingsSwitchRow(
                    title = "通知横幅提醒",
                    checked = headsUpEnabled,
                    onCheckedChange = { enabled ->
                        headsUpEnabled = enabled
                        reminderPrefs.edit().putBoolean("heads_up", enabled).apply()
                        channelImportance = runCatching { ReminderScheduler.ensureChannel(context, enabled, soundId) }.getOrNull()?.importance
                        channelHasSound = runCatching { ReminderScheduler.ensureChannel(context, enabled, soundId) }.getOrNull()?.sound != null
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                SettingsDivider()
                SettingsSwitchRow(
                    title = "高优先级时效性通知",
                    checked = timeSensitiveEnabled,
                    onCheckedChange = { enabled ->
                        timeSensitiveEnabled = enabled
                        reminderPrefs.edit().putBoolean("time_sensitive", enabled).apply()
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                SettingsDivider()
                SettingsSwitchRow(
                    title = "状态栏实时倒计时",
                    checked = countdownEnabled,
                    onCheckedChange = { enabled ->
                        countdownEnabled = enabled
                        reminderPrefs.edit().putBoolean("countdown", enabled).apply()
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                SettingsDivider()
                SettingsSwitchRow(
                    title = "专注时显示常驻通知",
                    checked = focusNotificationEnabled,
                    onCheckedChange = { enabled ->
                        focusNotificationEnabled = enabled
                        reminderPrefs.edit().putBoolean("focus_notification", enabled).apply()
                        FocusNotificationController.refreshFromStore(context)
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                SettingsDivider()
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 40.dp)
                        .clickable { showSoundPicker = true }
                        .padding(horizontal = 16.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "提示音",
                        fontSize = 14.sp,
                        color = palette.textPrimary,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        text = ReminderSounds.label(context, soundId),
                        fontSize = 13.sp,
                        color = palette.textPrimary,
                        maxLines = 1
                    )
                    Icon(
                        imageVector = Icons.Outlined.UnfoldMore,
                        contentDescription = null,
                        tint = palette.textSecondary,
                        modifier = Modifier
                            .padding(start = 4.dp)
                            .size(14.dp)
                    )
                    Spacer(Modifier.width(10.dp))
                    SettingsSecondaryButton(
                        label = "试听",
                        enabled = soundId != ReminderSounds.SILENT_ID,
                        onClick = { ReminderSounds.playPreview(context, soundId) }
                    )
                }
            }
        }

        SettingsSection("课程提醒") {
            SettingsCard {
                SettingsSwitchRow(
                    title = "课前提醒",
                    checked = enableNotifications,
                    onCheckedChange = { enabled ->
                        enableNotifications = enabled
                        reminderPrefs.edit().putBoolean("courses", enabled).apply()
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                if (enableNotifications) {
                    SettingsDivider()
                    SettingsMenuRow(
                        label = "提前时间",
                        selected = leadMinutes,
                        options = leadOptions,
                        onSelect = { minutes ->
                            leadMinutes = minutes
                            reminderPrefs.edit().putInt("lead", minutes).apply()
                            ReminderScheduler.requestRebuild(context)
                        }
                    )
                }
                SettingsDivider()
                SettingsSwitchRow(
                    title = "上课准点二次提醒",
                    checked = courseStartAlert,
                    onCheckedChange = { enabled ->
                        courseStartAlert = enabled
                        reminderPrefs.edit().putBoolean("course_start_alert", enabled).apply()
                        ReminderScheduler.requestRebuild(context)
                    }
                )
            }
        }

        val calendarLeadOptions = listOf(
            0 to "开始时",
            5 to "提前 5 分钟",
            10 to "提前 10 分钟",
            15 to "提前 15 分钟",
            30 to "提前 30 分钟",
            60 to "提前 1 小时"
        )
        val taskLeadOptions = listOf(
            0 to "截止时",
            15 to "提前 15 分钟",
            30 to "提前 30 分钟",
            60 to "提前 1 小时"
        )
        val hourOptions = (5..12).map { it to "$it 时" }
        val minuteOptions = listOf(0, 15, 30, 45).map { it to String.format(Locale.US, "%02d 分", it) }
        SettingsSection("日程与待办") {
            SettingsCard {
                SettingsSwitchRow(
                    title = "日程提醒",
                    checked = calendarAlerts,
                    onCheckedChange = { enabled ->
                        calendarAlerts = enabled
                        reminderPrefs.edit().putBoolean("calendar_alerts", enabled).apply()
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                if (calendarAlerts) {
                    SettingsDivider()
                    SettingsMenuRow(
                        label = "默认提前时间",
                        selected = calendarDefaultLead,
                        options = calendarLeadOptions,
                        onSelect = { minutes ->
                            calendarDefaultLead = minutes
                            reminderPrefs.edit().putInt("calendar_default_lead", minutes).apply()
                            ReminderScheduler.requestRebuild(context)
                        }
                    )
                    SettingsDivider()
                    SettingsMenuRow(
                        label = "全天日程提醒（时）",
                        selected = allDayHour,
                        options = (6..12).map { it to "$it 时" },
                        onSelect = { hour ->
                            allDayHour = hour
                            reminderPrefs.edit().putInt("all_day_hour", hour).apply()
                            ReminderScheduler.requestRebuild(context)
                        }
                    )
                    SettingsDivider()
                    SettingsMenuRow(
                        label = "全天日程提醒（分）",
                        selected = allDayMinute,
                        options = minuteOptions,
                        onSelect = { minute ->
                            allDayMinute = minute
                            reminderPrefs.edit().putInt("all_day_minute", minute).apply()
                            ReminderScheduler.requestRebuild(context)
                        }
                    )
                }
                SettingsDivider()
                SettingsSwitchRow(
                    title = "待办截止提醒",
                    checked = taskAlerts,
                    onCheckedChange = { enabled ->
                        taskAlerts = enabled
                        reminderPrefs.edit().putBoolean("task_alerts", enabled).apply()
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                if (taskAlerts) {
                    SettingsDivider()
                    SettingsMenuRow(
                        label = "待办提前时间",
                        selected = taskLead,
                        options = taskLeadOptions,
                        onSelect = { minutes ->
                            taskLead = minutes
                            reminderPrefs.edit().putInt("task_lead", minutes).apply()
                            ReminderScheduler.requestRebuild(context)
                        }
                    )
                }
            }
        }

        SettingsSection("每日早间摘要") {
            SettingsCard {
                SettingsSwitchRow(
                    title = "推送每日行程摘要",
                    checked = dailyBriefing,
                    onCheckedChange = { enabled ->
                        dailyBriefing = enabled
                        reminderPrefs.edit().putBoolean("daily_briefing", enabled).apply()
                        ReminderScheduler.requestRebuild(context)
                    }
                )
                if (dailyBriefing) {
                    SettingsDivider()
                    SettingsMenuRow(
                        label = "推送时间（时）",
                        selected = briefingHour,
                        options = (5..11).map { it to "$it 时" },
                        onSelect = { hour ->
                            briefingHour = hour
                            reminderPrefs.edit().putInt("briefing_hour", hour).apply()
                            ReminderScheduler.requestRebuild(context)
                        }
                    )
                    SettingsDivider()
                    SettingsMenuRow(
                        label = "推送时间（分）",
                        selected = briefingMinute,
                        options = minuteOptions,
                        onSelect = { minute ->
                            briefingMinute = minute
                            reminderPrefs.edit().putInt("briefing_minute", minute).apply()
                            ReminderScheduler.requestRebuild(context)
                        }
                    )
                }
            }
        }

        SettingsSection("测试与队列") {
            SettingsCard {
                SettingsStatusRow(
                    label = "待发送提醒",
                    value = "$pendingCount 条",
                    tone = if (pendingCount > 0) SettingsStatusTone.Positive else SettingsStatusTone.Neutral,
                    showIcon = false
                )
                val pending = allPending.take(4)
                val courseCount = allPending.count { it.category == ReminderCategory.COURSE || it.category == ReminderCategory.COURSE_START }
                val eventCount = allPending.count { it.category == ReminderCategory.CALENDAR_EVENT }
                val taskCount = allPending.count { it.category == ReminderCategory.TASK }
                val briefingCount = allPending.count { it.category == ReminderCategory.DAILY_BRIEFING }
                SettingsDivider()
                SettingsStatusRow(
                    label = "分类统计",
                    value = "课程 $courseCount · 日程 $eventCount · 待办 $taskCount · 摘要 $briefingCount",
                    tone = SettingsStatusTone.Neutral,
                    showIcon = false
                )
                pending.forEach { alert ->
                    SettingsDivider()
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 30.dp)
                            .padding(horizontal = 16.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = SimpleDateFormat("MM-dd HH:mm", Locale.getDefault()).format(Date(alert.fireAt)),
                            fontSize = 11.sp,
                            fontFamily = FontFamily.Monospace,
                            color = palette.textSecondary
                        )
                        Spacer(Modifier.width(8.dp))
                        Text(
                            text = alert.title,
                            fontSize = 12.sp,
                            color = palette.textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                    }
                }
                SettingsDivider()
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(Modifier.weight(1f)) {
                                SettingsSecondaryButton(
                                    label = "测试通知",
                                    modifier = Modifier.fillMaxWidth(),
                                    onClick = {
                                        ReminderScheduler.sendTestNotification(context)
                                        queueNotice = if (notificationsAllowed) "将在 2 秒后发送测试通知" else "请先允许系统通知权限"
                                    }
                                )
                            }
                            Box(Modifier.weight(1f)) {
                                SettingsSecondaryButton(
                                    label = "预览提醒",
                                    modifier = Modifier.fillMaxWidth(),
                                    onClick = {
                                        ReminderScheduler.sendPreviewReminder(context)
                                        queueNotice = if (notificationsAllowed) "已发送带贪睡/查看动作的预览提醒" else "请先允许系统通知权限"
                                    }
                                )
                            }
                        }
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(Modifier.weight(1f)) {
                                SettingsSecondaryButton(
                                    label = "刷新排期",
                                    modifier = Modifier.fillMaxWidth(),
                                    onClick = {
                                        ReminderScheduler.requestRebuild(context, rearm = true)
                                        pendingRefreshKey++
                                        queueNotice = "已重新排期（含日程/待办/早间摘要）"
                                    }
                                )
                            }
                            Box(Modifier.weight(1f)) {
                                SettingsSecondaryButton(
                                    label = "取消全部",
                                    modifier = Modifier.fillMaxWidth(),
                                    onClick = {
                                        ReminderScheduler.cancelAllKnown(context)
                                        pendingRefreshKey++
                                        queueNotice = "已取消全部提醒"
                                    }
                                )
                            }
                        }
                    }
                    val status = queueNotice
                    if (status != null) {
                        Text(
                            text = status,
                            fontSize = 11.sp,
                            color = palette.textSecondary
                        )
                    }

                }
            }
        }

        SettingsSection("精确提醒（闹钟）") {
            SettingsCard {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 40.dp)
                        .padding(horizontal = 16.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "精确闹钟",
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Normal,
                        color = palette.textPrimary,
                        modifier = Modifier.weight(1f)
                    )
                    val statusColor = if (exactAlarmsAllowed) palette.green else palette.orange
                    Text(
                        text = if (exactAlarmsAllowed) "已开启" else "未开启",
                        fontSize = 13.sp,
                        color = statusColor,
                        maxLines = 1
                    )
                    if (android.os.Build.VERSION.SDK_INT >= 31) {
                        Spacer(Modifier.width(10.dp))
                        SettingsSecondaryButton(
                            label = "打开系统设置",
                            onClick = { openExactAlarmSettings() }
                        )
                    }
                }
                Text(
                    text = if (exactAlarmsAllowed) {
                        "精确闹钟已开启，课程提醒可按计划准时触发。"
                    } else {
                        "精确闹钟未开启时，系统省电策略可能延迟提醒。"
                    },
                    fontSize = 11.sp,
                    lineHeight = 15.sp,
                    color = palette.textSecondary,
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 10.dp)
                )
            }
        }
    }

    if (showSoundPicker) {
        val soundChoices = remember { ReminderSounds.catalog(context) }
        org.classflow.ui.components.ClassFlowDialogFrame(
            onDismissRequest = { showSoundPicker = false },
            maxWidth = 380.dp
        ) {
            org.classflow.ui.components.ClassFlowDialogHeader(
                title = "提示音",
                isDark = palette.isDark,
                trailing = {
                    org.classflow.ui.components.ClassFlowPillButton(
                        text = "完成",
                        onClick = { showSoundPicker = false },
                        style = org.classflow.ui.components.ClassFlowPillStyle.Primary
                    )
                }
            )
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f, fill = false)
                    .heightIn(max = 420.dp)
                    .verticalScroll(rememberScrollState())
            ) {
                soundChoices.forEach { choice ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                soundId = choice.id
                                reminderPrefs.edit().putString("sound_id", choice.id).apply()
                                refreshChannelState()
                                ReminderScheduler.requestRebuild(context)
                                showSoundPicker = false
                                if (choice.id != ReminderSounds.SILENT_ID) {
                                    ReminderSounds.playPreview(context, choice.id)
                                }
                            }
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = choice.label,
                            fontSize = 13.5.sp,
                            color = palette.textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                        if (choice.id == soundId) {
                            Icon(
                                imageVector = Icons.Default.CheckCircle,
                                contentDescription = null,
                                tint = palette.accent,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun isNotificationPermissionAllowed(context: Context): Boolean {
    val runtimeGranted = android.os.Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.POST_NOTIFICATIONS
        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
    return runtimeGranted &&
        androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()
}

private fun isNotificationPermissionDenied(context: Context): Boolean {
    if (isNotificationPermissionAllowed(context)) return false
    val runtimeGranted = android.os.Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.POST_NOTIFICATIONS
        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
    if (runtimeGranted) return true
    val prefs = context.getSharedPreferences("classflow_reminder_state", Context.MODE_PRIVATE)
    if (prefs.getBoolean("notification_permission_denied", false)) return true
    val activity = context.findActivity() ?: return false
    return ActivityCompat.shouldShowRequestPermissionRationale(
        activity,
        android.Manifest.permission.POST_NOTIFICATIONS
    )
}

private fun Context.findActivity(): Activity? {
    var current: Context = this
    while (true) {
        if (current is Activity) return current
        val wrapper = current as? ContextWrapper ?: return null
        current = wrapper.baseContext
    }
}

private fun isExactAlarmAllowed(context: Context): Boolean {
    if (android.os.Build.VERSION.SDK_INT < 31) return true
    return runCatching {
        context.getSystemService(android.app.AlarmManager::class.java).canScheduleExactAlarms()
    }.getOrDefault(false)
}
