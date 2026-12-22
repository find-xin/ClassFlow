package org.classflow.ui.settings

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.classflow.calendar.AndroidCalendarSyncService
import org.classflow.data.local.CalendarMappingStore
import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.AppSettings
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.SectionTime
import org.classflow.data.model.Semester
import org.classflow.data.model.TimelineItem
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun CalendarSettingsView(
    appSettings: AppSettings,
    courses: List<Course>,
    schedules: List<CalendarEvent>,
    exceptions: List<ScheduleException>,
    semesters: List<Semester>,
    sectionTimes: List<SectionTime>,
    isDark: Boolean,
    cardBg: Color,
    textPrimary: Color,
    textSecondary: Color,
    onUpdateSettings: (AppSettings) -> Unit,
    onSyncSuccess: () -> Unit = {}
) {
    val context = LocalContext.current
    val palette = settingsPalette()
    val service = remember { AndroidCalendarSyncService(context) }
    val scope = rememberCoroutineScope()
    val permissionPrefs = remember {
        context.getSharedPreferences("classflow_calendar_state", Context.MODE_PRIVATE)
    }

    var hasReadPermission by remember {
        mutableStateOf(checkCalendarPermission(context, Manifest.permission.READ_CALENDAR))
    }
    var hasWritePermission by remember {
        mutableStateOf(checkCalendarPermission(context, Manifest.permission.WRITE_CALENDAR))
    }
    var permissionDenied by remember {
        mutableStateOf(permissionPrefs.getBoolean("permission_denied", false))
    }
    var mappingCount by remember { mutableIntStateOf(CalendarMappingStore.loadMappings(context).size) }
    var lastSyncTime by remember { mutableStateOf(CalendarMappingStore.lastSyncTime(context)) }
    var isSyncing by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var showClearConfirm by remember { mutableStateOf(false) }

    val hasFullAccess = hasReadPermission && hasWritePermission
    val hasPartialAccess = hasReadPermission != hasWritePermission
    val statusLabel = when {
        hasFullAccess -> "已完整授权 (Full Access)"
        hasPartialAccess -> "权限受限"
        permissionDenied -> "已拒绝访问"
        else -> "未设置"
    }
    val statusTone = when {
        hasFullAccess -> SettingsStatusTone.Positive
        hasPartialAccess -> SettingsStatusTone.Warning
        permissionDenied -> SettingsStatusTone.Negative
        else -> SettingsStatusTone.Neutral
    }

    fun refreshPermissions() {
        hasReadPermission = checkCalendarPermission(context, Manifest.permission.READ_CALENDAR)
        hasWritePermission = checkCalendarPermission(context, Manifest.permission.WRITE_CALENDAR)
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestMultiplePermissions()
    ) {
        refreshPermissions()
        val grantedNow = checkCalendarPermission(context, Manifest.permission.READ_CALENDAR) &&
            checkCalendarPermission(context, Manifest.permission.WRITE_CALENDAR)
        permissionDenied = !grantedNow
        permissionPrefs.edit()
            .putBoolean("permission_requested", true)
            .putBoolean("permission_denied", !grantedNow)
            .apply()
        message = if (grantedNow) {
            "已成功获取系统日历权限！"
        } else {
            "未能获取系统日历权限，请前往系统设置手动授权。"
        }
    }

    val settingsLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.StartActivityForResult()
    ) {
        refreshPermissions()
        val grantedNow = checkCalendarPermission(context, Manifest.permission.READ_CALENDAR) &&
            checkCalendarPermission(context, Manifest.permission.WRITE_CALENDAR)
        if (grantedNow) {
            permissionDenied = false
            permissionPrefs.edit().putBoolean("permission_denied", false).apply()
        }
    }

    LaunchedEffect(Unit) {
        refreshPermissions()
        mappingCount = CalendarMappingStore.loadMappings(context).size
        lastSyncTime = CalendarMappingStore.lastSyncTime(context)
    }

    fun requestPermission() {
        permissionLauncher.launch(
            arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
        )
    }

    fun openCalendarSettings() {
        runCatching {
            settingsLauncher.launch(
                Intent(
                    android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${context.packageName}")
                )
            )
        }.onFailure {
            message = "无法打开系统设置，请手动前往系统设置 > 应用 > ClassFlow > 权限。"
        }
    }

    fun performSync() {
        if (isSyncing) return
        val semester = semesters.firstOrNull { it.isCurrent } ?: semesters.firstOrNull()
        if (semester == null) {
            message = "当前没有可用学期，请先创建学期。"
            return
        }
        scope.launch {
            isSyncing = true
            message = "正在同步课程到系统日历..."
            val outcome = runCatching {
                withContext(Dispatchers.IO) {
                    val defaultSemId = semesters.firstOrNull()?.id ?: "sem_1"
                    val semesterCourses = courses.filter {
                        it.semesterId == semester.id || (it.semesterId.isBlank() && semester.id == defaultSemId)
                    }
                    val semesterSchedules = schedules.filter {
                        it.semesterId == semester.id || (it.semesterId.isNullOrBlank() && semester.id == defaultSemId)
                    }
                    val totalWeeks = semester.totalWeeks.coerceAtLeast(1)
                    val occurrences = mutableListOf<TimelineItem>()
                    for (week in 1..totalWeeks) {
                        occurrences += TimelineProjection.projectOccurrences(
                            courses = semesterCourses,
                            schedules = semesterSchedules,
                            selectedWeek = week,
                            currentWeek = week,
                            sectionTimes = sectionTimes,
                            totalWeeks = totalWeeks,
                            showNonCurrentWeekCourses = false,
                            semesterStartDate = semester.startDate,
                            exceptions = exceptions
                        ).filter { it.isCurrentWeek }
                    }
                    val result = service.syncOccurrences(
                        occurrences = occurrences,
                        semesterId = semester.id,
                        existingMappings = CalendarMappingStore.loadMappings(context),
                        reminderMinutes = appSettings.calendarReminderMinutes ?: 15,
                        calendarName = appSettings.calendarName,
                        includeNotes = appSettings.calendarIncludeNotes,
                        timeZoneId = org.classflow.data.local.TimelineProjection.deviceTimeZoneId()
                    )
                    CalendarMappingStore.saveMappings(context, result.newMappings)
                    val now = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.getDefault()).format(Date())
                    CalendarMappingStore.saveLastSync(context, now)
                    result to now
                }
            }
            isSyncing = false
            outcome.onSuccess { (result, now) ->
                mappingCount = result.newMappings.size
                lastSyncTime = now
                val partial = result.partialFailure
                val successMessage = if (partial != null) {
                    "同步中断：$partial。已保存部分结果，可重试同步。"
                } else {
                    "同步成功：新增 ${result.createdCount} 个，更新 ${result.updatedCount} 个，删除 ${result.deletedCount} 个日程。"
                }
                message = successMessage
                onSyncSuccess()
                Toast.makeText(context, successMessage, Toast.LENGTH_SHORT).show()
            }.onFailure { err ->
                message = "同步失败：${err.message ?: "未知错误"}"
            }
        }
    }

    val currentReminderMinutes = appSettings.calendarReminderMinutes ?: 15
    val reminderOptions = buildList {
        add(0 to "不提醒")
        add(5 to "提前 5 分钟")
        add(10 to "提前 10 分钟")
        add(15 to "提前 15 分钟")
        add(30 to "提前 30 分钟")
        if (currentReminderMinutes !in listOf(0, 5, 10, 15, 30)) {
            add(currentReminderMinutes to "提前 $currentReminderMinutes 分钟")
        }
    }.sortedBy { it.first }

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        SettingsSection("系统日历授权状态") {
            SettingsCard {
                SettingsStatusRow(
                    label = "日历访问权限",
                    value = statusLabel,
                    tone = statusTone
                )
                if (!hasFullAccess) {
                    SettingsDivider()
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        if (permissionDenied || hasPartialAccess) {
                            SettingsSecondaryButton(
                                label = "打开系统日历隐私设置",
                                onClick = { openCalendarSettings() }
                            )
                        } else {
                            SettingsSecondaryButton(
                                label = "请求系统日历权限",
                                onClick = { requestPermission() }
                            )
                        }
                    }
                }
            }
        }

        SettingsSection("同步选项") {
            SettingsCard {
                SettingsInputRow(
                    label = "目标日历名称",
                    value = appSettings.calendarName,
                    onValueChange = { onUpdateSettings(appSettings.copy(calendarName = it)) },
                    placeholder = "ClassFlow 课程表",
                    textAlign = TextAlign.End,
                    framed = false
                )
                SettingsDivider()
                SettingsMenuRow(
                    label = "上课前提醒",
                    selected = currentReminderMinutes,
                    options = reminderOptions,
                    onSelect = { minutes ->
                        onUpdateSettings(appSettings.copy(calendarReminderMinutes = minutes))
                    }
                )
                SettingsDivider()
                SettingsSwitchRow(
                    title = "备注包含教师与节次",
                    checked = appSettings.calendarIncludeNotes,
                    onCheckedChange = { enabled ->
                        onUpdateSettings(appSettings.copy(calendarIncludeNotes = enabled))
                    }
                )
                if (!lastSyncTime.isNullOrBlank()) {
                    SettingsDivider()
                    SettingsValueRow(
                        label = "上次同步",
                        value = lastSyncTime ?: ""
                    )
                }
                SettingsDivider()
                SettingsValueRow(
                    label = "已同步日程",
                    value = "$mappingCount 个"
                )
            }
        }

        SettingsSection("同步操作") {
            SettingsCard {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        SettingsPrimaryButton(
                            label = if (isSyncing) "同步中..." else "同步到系统日历",
                            enabled = hasFullAccess && !isSyncing,
                            onClick = {
                                if (!hasFullAccess) {
                                    if (permissionDenied || hasPartialAccess) openCalendarSettings() else requestPermission()
                                } else {
                                    performSync()
                                }
                            }
                        )
                        SettingsCompactButton(
                            label = "清空已同步日程",
                            style = SettingsButtonStyle.Destructive,
                            enabled = hasFullAccess && !isSyncing && mappingCount > 0,
                            onClick = { showClearConfirm = true }
                        )
                    }
                    message?.let { msg ->
                        Text(
                            text = msg,
                            fontSize = 11.sp,
                            lineHeight = 15.sp,
                            color = if (msg.contains("失败") || msg.contains("未能") || msg.contains("无法") || msg.contains("没有")) {
                                palette.red
                            } else {
                                palette.textSecondary
                            }
                        )
                    }
                }
            }
        }

        CalendarCancellationMaintenanceView(onSaved = onSyncSuccess)
    }

    if (showClearConfirm) {
        AlertDialog(
            onDismissRequest = { showClearConfirm = false },
            containerColor = palette.card,
            shape = RoundedCornerShape(14.dp),
            title = {
                Text(
                    text = "确认清空已同步日历？",
                    fontWeight = FontWeight.Bold,
                    fontSize = 16.sp,
                    color = palette.textPrimary
                )
            },
            text = {
                Text(
                    text = "将从系统日历「${appSettings.calendarName}」中移除所有 ClassFlow 相关的课程日程。",
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = palette.textSecondary
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showClearConfirm = false
                    if (!hasFullAccess) {
                        message = "未获得日历权限，无法清理系统日历事件。"
                    } else {
                        scope.launch {
                            val deleted = withContext(Dispatchers.IO) {
                                val mappings = CalendarMappingStore.loadMappings(context)
                                val count = service.deleteEvents(mappings)
                                CalendarMappingStore.clear(context)
                                count
                            }
                            mappingCount = 0
                            lastSyncTime = null
                            message = "已成功移除 $deleted 个已同步的日程。"
                            onSyncSuccess()
                        }
                    }
                }) {
                    Text("确认清空", color = palette.red, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showClearConfirm = false }) {
                    Text("取消", color = palette.textSecondary)
                }
            }
        )
    }
}

private fun checkCalendarPermission(context: Context, permission: String): Boolean {
    return ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
}
