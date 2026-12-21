package org.classflow.ui.import

import android.app.Activity
import android.content.Intent
import androidx.activity.enableEdgeToEdge
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.core.view.WindowCompat
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.ClassFlowImportMode
import org.classflow.data.local.ClassFlowImportPlanner
import org.classflow.data.local.ClassFlowImportResult
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.ScheduleMutationCoordinator
import org.classflow.data.local.TimelineProjection
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.windowsizeclass.ExperimentalMaterial3WindowSizeClassApi
import androidx.compose.material3.windowsizeclass.WindowWidthSizeClass
import androidx.compose.material3.windowsizeclass.calculateWindowSizeClass
import androidx.compose.runtime.*
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.saveable.rememberSaveable
import org.classflow.ui.components.AdaptiveLayoutProvider
import org.classflow.ui.navigation.AdaptiveAppShell
import org.classflow.ui.state.ClassFlowViewModel
import org.classflow.ui.theme.ClassFlowTheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.data.model.*
import org.classflow.sync.FullSyncBundle
import org.classflow.sync.FullSyncManager
import org.classflow.ui.agenda.AgendaScreen
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.MacPopoverAnchorState
import org.classflow.ui.components.WallpaperBackground
import org.classflow.ui.components.isWallpaperDark
import org.classflow.ui.detail.CourseDetailBottomSheet
import org.classflow.ui.import.ImportArchiveKind
import org.classflow.ui.import.ImportPreviewDialog
import org.classflow.ui.import.PendingImportPreview
import org.classflow.ui.settings.MacSettingsDialog
import org.classflow.ui.settings.TimetableAppearanceDialog
import org.classflow.ui.settings.TimetableProfilesDialog
import org.classflow.ui.study.StudyScreen
import org.classflow.ui.timetable.*
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*


/**
 * Generates RFC 5545 standard .ics calendar format from occurrences and schedules.
 */
fun generateICSCalendar(occurrences: List<TimelineItem>, schedules: List<CalendarEvent>): String {
    return ClassFlowBackupManager.generateICSCalendar(occurrences, schedules)
}

@Composable
fun PasteJSONImportDialog(
    isDark: Boolean = false,
    semesterId: String = "sem_main",
    initialText: String = "",
    onDismiss: () -> Unit,
    onImportSuccess: (List<Course>, List<TimelineItem>) -> Unit
) {
    var jsonText by remember { mutableStateOf(initialText) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    val clipboardManager = LocalClipboardManager.current
    val palette = ClassFlowTheme.colors
    val accent = palette.accent
    val textPrimary = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1D1D1F)
    val secondary = if (isDark) palette.textSecondary else Color(0xFF6E6E73)
    val errorColor = if (isDark) Color(0xFFFF453A) else Color(0xFFFF3B30)
    val borderColor = if (isDark) Color.White.copy(alpha = 0.12f) else Color(0xFFE5E5EA)
    val headerBg = if (isDark) Color(0xFF2C2C2E) else Color.White
    val pageBg = if (isDark) Color(0xFF1C1C1E) else Color(0xFFECECEC)
    val inputBg = if (isDark) Color(0xFF2C2C2E) else Color(0xFFFCFCFC)
    val canImport = jsonText.trim().isNotEmpty()

    val parseAndImport: () -> Unit = {
        val text = jsonText.trim()
        if (text.isEmpty()) {
            errorMessage = "请先粘贴 JSON 内容"
        } else {
            try {
                val parsedCourses = mutableListOf<Course>()
                val parsedOccurrences = mutableListOf<TimelineItem>()

                if (text.startsWith("{")) {
                    val root = JSONObject(text)
                    if (root.has("courses")) {
                        val bundle = FullSyncManager.deserializeBundle(text)
                        parsedCourses.addAll(bundle.courses)
                        bundle.courses.forEach { c ->
                            c.schedules.forEach { s ->
                                parsedOccurrences.add(
                                    TimelineItem(
                                        id = "occ_${System.currentTimeMillis()}_${s.id}",
                                        courseId = c.id,
                                        scheduleId = s.id,
                                        title = c.name,
                                        location = s.classroom,
                                        date = "2026-10-14",
                                        dayOfWeek = s.dayOfWeek,
                                        startSection = s.startSection,
                                        endSection = s.endSection,
                                        startTime = "08:00",
                                        endTime = "09:35",
                                        weekNumber = 1,
                                        color = c.color,
                                        teacher = c.teacher
                                    )
                                )
                            }
                        }
                    }
                } else if (text.startsWith("[")) {
                    val arr = JSONArray(text)
                    for (i in 0 until arr.length()) {
                        val obj = arr.getJSONObject(i)
                        val name = obj.optString("name", obj.optString("courseName", "课程 ${i + 1}"))
                        val teacher = obj.optString("teacher", obj.optString("teacherName", "")).ifEmpty { null }
                        val classroom = obj.optString("room", obj.optString("position", obj.optString("classroom", ""))).ifEmpty { null }
                        val day = obj.optInt("day", obj.optInt("dayOfWeek", 1))
                        val start = obj.optInt("startNode", obj.optInt("startSection", obj.optInt("start", 1)))
                        val step = obj.optInt("step", obj.optInt("nodeCount", 2))
                        val end = obj.optInt("endSection", obj.optInt("end", start + step - 1))
                        val color = obj.optString("color", "#3F51B5")

                        val courseId = "c_imported_${System.currentTimeMillis()}_$i"
                        val schedId = "s_imported_${System.currentTimeMillis()}_$i"
                        val course = Course(
                            id = courseId,
                            semesterId = semesterId,
                            name = name,
                            teacher = teacher,
                            color = color,
                            schedules = listOf(
                                CourseSchedule(
                                    id = schedId,
                                    dayOfWeek = day,
                                    startSection = start,
                                    endSection = end,
                                    classroom = classroom
                                )
                            )
                        )
                        parsedCourses.add(course)
                        parsedOccurrences.add(
                            TimelineItem(
                                id = "occ_${System.currentTimeMillis()}_$i",
                                courseId = courseId,
                                scheduleId = schedId,
                                title = name,
                                location = classroom,
                                date = "2026-10-14",
                                dayOfWeek = day,
                                startSection = start,
                                endSection = end,
                                startTime = "08:00",
                                endTime = "09:35",
                                weekNumber = 1,
                                color = color,
                                teacher = teacher
                            )
                        )
                    }
                }

                if (parsedCourses.isEmpty()) {
                    errorMessage = "未能识别出课程数据，请检查 JSON 格式"
                } else {
                    onImportSuccess(parsedCourses, parsedOccurrences)
                }
            } catch (e: Exception) {
                errorMessage = "解析失败: ${e.message}"
            }
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        Box(
            modifier = Modifier
                .fillMaxSize()
                .imePadding()
                .navigationBarsPadding()
                .padding(horizontal = 16.dp),
            contentAlignment = Alignment.Center
        ) {
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = pageBg,
                border = BorderStroke(0.5.dp, borderColor),
                shadowElevation = 18.dp,
                modifier = Modifier
                    .widthIn(max = 480.dp)
                    .fillMaxWidth()
                    .height(420.dp)
            ) {
                Column(modifier = Modifier.fillMaxSize()) {
                    // Header
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(headerBg)
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "粘贴导入教务脚本 JSON",
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary,
                            maxLines = 1,
                            modifier = Modifier.weight(1f)
                        )
                        Spacer(modifier = Modifier.width(12.dp))
                        Box(
                            modifier = Modifier
                                .height(30.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .clickable(onClick = onDismiss)
                                .padding(horizontal = 3.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Box(
                                modifier = Modifier
                                    .height(24.dp)
                                    .clip(CircleShape)
                                    .background(accent)
                                    .padding(horizontal = 13.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "取消",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = palette.onAccent
                                )
                            }
                        }
                    }
                    HorizontalDivider(color = borderColor)

                    // Body
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f)
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text(
                            text = "支持小爱课程表 (AISchedule) 开源适配规范与 WakeUp 课程表 JSON 格式。",
                            fontSize = 12.sp,
                            lineHeight = 17.sp,
                            color = secondary
                        )
                        BasicTextField(
                            value = jsonText,
                            onValueChange = {
                                jsonText = it
                                errorMessage = null
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                                .heightIn(min = 160.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(inputBg)
                                .border(0.6.dp, borderColor, RoundedCornerShape(8.dp))
                                .padding(10.dp),
                            textStyle = TextStyle(
                                color = textPrimary,
                                fontSize = 12.sp,
                                lineHeight = 18.sp,
                                fontFamily = FontFamily.Monospace
                            ),
                            cursorBrush = SolidColor(accent),
                            decorationBox = { innerTextField ->
                                Box(modifier = Modifier.fillMaxWidth()) {
                                    innerTextField()
                                }
                            }
                        )
                        errorMessage?.let { err ->
                            Text(
                                text = err,
                                fontSize = 12.sp,
                                lineHeight = 16.sp,
                                color = errorColor
                            )
                        }
                    }

                    // Bottom toolbar
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .height(36.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .clickable {
                                    clipboardManager.getText()?.text?.let {
                                        jsonText = it
                                        errorMessage = null
                                    }
                                }
                                .padding(vertical = 5.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxHeight()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (isDark) Color(0xFF2C2C2E) else Color.White)
                                    .border(0.75.dp, borderColor, RoundedCornerShape(8.dp))
                                    .padding(horizontal = 12.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "从剪贴板粘贴",
                                    fontSize = 12.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textPrimary
                                )
                            }
                        }

                        Box(
                            modifier = Modifier
                                .height(36.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .clickable(enabled = canImport, onClick = parseAndImport)
                                .padding(vertical = 5.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxHeight()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (canImport) accent else if (isDark) Color(0xFF2C2C2E) else Color.White)
                                    .border(
                                        0.75.dp,
                                        if (canImport) Color.Transparent else borderColor,
                                        RoundedCornerShape(8.dp)
                                    )
                                    .padding(horizontal = 14.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "解析并导入",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (canImport) palette.onAccent else textPrimary
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun FileImportDialog(
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onPickFile: () -> Unit = {},
    onImportDemo: () -> Unit
) {
    val textPrimary = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1D1D1F)

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = if (isDark) Color(0xFF1C1C1E) else Color.White,
        title = {
            Text("从文件导入", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = textPrimary)
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("ClassFlow 支持导入以下两类格式文件：", fontSize = 13.sp, color = textPrimary)
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp),
                    colors = CardDefaults.cardColors(containerColor = if (isDark) Color(0xFF2C2C2E) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
                ) {
                    Column(modifier = Modifier.padding(12.dp)) {
                        Text("1. .classflow 完整备份包", fontWeight = FontWeight.Bold, fontSize = 12.5.sp, color = textPrimary)
                        Text("包含所有课程、日程、待办清单、专注记录及配置，无损跨设备全量迁移。", fontSize = 11.sp, color = if (isDark) Color(0xFFA1A1A6) else MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp),
                    colors = CardDefaults.cardColors(containerColor = if (isDark) Color(0xFF2C2C2E) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
                ) {
                    Column(modifier = Modifier.padding(12.dp)) {
                        Text("2. .ics 通用日历文件", fontWeight = FontWeight.Bold, fontSize = 12.5.sp, color = textPrimary)
                        Text("兼容苹果日历、Google Calendar、Outlook 的日历行程与课程。", fontSize = 11.sp, color = if (isDark) Color(0xFFA1A1A6) else MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                OutlinedButton(
                    onClick = onImportDemo,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                ) {
                    Text("加载示例数据", fontSize = 12.sp)
                }
            }
        },
        confirmButton = {
            Button(
                onClick = onPickFile,
                shape = RoundedCornerShape(10.dp),
                colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary)
            ) {
                Icon(Icons.Default.FolderOpen, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(modifier = Modifier.width(4.dp))
                Text("选择系统文件", fontWeight = FontWeight.Bold, fontSize = 12.sp)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("关闭", color = if (isDark) Color(0xFFA1A1A6) else Color(0xFF6E6E73))
            }
        }
    )
}

@Composable
fun ExportContentDialog(
    title: String,
    content: String,
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onCopy: () -> Unit,
    onShare: () -> Unit
) {
    val textPrimary = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1D1D1F)

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = if (isDark) Color(0xFF1C1C1E) else Color.White,
        title = {
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = textPrimary)
        },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text("已成功生成导出数据，您可以复制至剪贴板或通过系统分享：", fontSize = 12.sp, color = if (isDark) Color(0xFFA1A1A6) else MaterialTheme.colorScheme.onSurfaceVariant)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(160.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (isDark) Color(0xFF2C2C2E) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f))
                        .padding(10.dp)
                        .verticalScroll(rememberScrollState())
                ) {
                    Text(
                        text = content,
                        fontSize = 11.sp,
                        fontFamily = FontFamily.Monospace,
                        color = textPrimary
                    )
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = onCopy,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Icon(Icons.Default.ContentCopy, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("复制内容", fontSize = 12.sp)
                    }
                    Button(
                        onClick = onShare,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Icon(Icons.Default.Share, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("系统分享", fontSize = 12.sp)
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text("完成")
            }
        }
    )
}
