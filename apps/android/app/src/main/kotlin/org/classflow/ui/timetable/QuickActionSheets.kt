package org.classflow.ui.timetable

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.LocationOn
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.WidgetDataManager
import org.classflow.data.model.AppSettings
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.SectionTime
import org.classflow.ui.components.parseHexColor
import org.classflow.ui.theme.ClassFlowTheme
import org.classflow.widgets.WidgetDisplayMode

private val sectionTimePattern = Regex("^([01]\\d|2[0-3]):[0-5]\\d$")

private fun sectionTimeValidationError(sections: List<SectionTime>): String? {
    if (sections.isEmpty()) return "请至少添加一节课次"
    sections.forEachIndexed { index, section ->
        val start = section.startTime.trim()
        val end = section.endTime.trim()
        if (!sectionTimePattern.matches(start) || !sectionTimePattern.matches(end)) {
            return "第 ${index + 1} 节时间格式应为 HH:mm"
        }
        if (start >= end) return "第 ${index + 1} 节结束时间需晚于开始时间"
    }
    return null
}

/**
 * Section Times editor with inline text input for start and end times.
 */
@Composable
fun SectionTimesDialog(
    sections: List<SectionTime>,
    onUpdateSections: (List<SectionTime>) -> Unit = {},
    onDismiss: () -> Unit,
    semesterName: String = ""
) {
    val currentList = remember { mutableStateListOf<SectionTime>().apply { addAll(sections) } }
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary

    fun minutesOf(value: String): Int? {
        val parts = value.trim().split(":")
        if (parts.size != 2) return null
        val h = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        if (h !in 0..23 || m !in 0..59) return null
        return h * 60 + m
    }

    fun formatMinutes(total: Int): String =
        String.format(java.util.Locale.ROOT, "%02d:%02d", total / 60, total % 60)

    fun addSection() {
        val nextSecNum = currentList.size + 1
        val lastEnd = currentList.lastOrNull()?.endTime?.let { minutesOf(it) } ?: 480
        val startMinute = (lastEnd + 10).coerceIn(0, 23 * 60 + 49)
        val endMinute = (startMinute + 45).coerceIn(startMinute + 1, 23 * 60 + 59)
        currentList.add(SectionTime(nextSecNum, formatMinutes(startMinute), formatMinutes(endMinute)))
    }

    fun removeSection(sec: SectionTime) {
        if (currentList.size > 4) {
            currentList.remove(sec)
            val renumbered = currentList.mapIndexed { idx, item -> item.copy(section = idx + 1) }
            currentList.clear()
            currentList.addAll(renumbered)
        }
    }

    fun applyTemplate(template: List<SectionTime>) {
        currentList.clear()
        currentList.addAll(template)
    }

    val standardTemplate = remember {
        listOf(
            SectionTime(1, "08:30", "09:15"),
            SectionTime(2, "09:20", "10:05"),
            SectionTime(3, "10:15", "11:00"),
            SectionTime(4, "11:05", "11:50"),
            SectionTime(5, "14:30", "15:15"),
            SectionTime(6, "15:20", "16:05"),
            SectionTime(7, "16:15", "17:00"),
            SectionTime(8, "17:05", "17:50"),
            SectionTime(9, "18:30", "19:15"),
            SectionTime(10, "19:20", "20:05"),
            SectionTime(11, "20:15", "21:00"),
            SectionTime(12, "21:05", "21:50")
        )
    }
    val earlyEightTemplate = remember {
        listOf(
            SectionTime(1, "08:00", "08:45"),
            SectionTime(2, "08:50", "09:35"),
            SectionTime(3, "10:05", "10:50"),
            SectionTime(4, "10:55", "11:40"),
            SectionTime(5, "14:00", "14:45"),
            SectionTime(6, "14:50", "15:35"),
            SectionTime(7, "15:55", "16:40"),
            SectionTime(8, "16:45", "17:30"),
            SectionTime(9, "18:30", "19:15"),
            SectionTime(10, "19:20", "20:05"),
            SectionTime(11, "20:10", "20:55"),
            SectionTime(12, "21:00", "21:45")
        )
    }
    val validationError = sectionTimeValidationError(currentList)

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .imePadding()
                .navigationBarsPadding(),
            contentAlignment = Alignment.Center
        ) {
            val isWide = maxWidth >= 600.dp
            val sheetMaxHeight = minOf(480.dp, (maxHeight - 32.dp).coerceAtLeast(240.dp))
            val sheetModifier = if (isWide) {
                Modifier
                    .padding(horizontal = 16.dp, vertical = 16.dp)
                    .widthIn(max = 520.dp)
                    .fillMaxWidth()
                    .height(sheetMaxHeight)
            } else {
                Modifier
                    .padding(horizontal = 12.dp, vertical = 16.dp)
                    .fillMaxWidth(0.96f)
                    .heightIn(max = sheetMaxHeight)
            }
            val fieldWidth = when {
                maxWidth < 350.dp -> 46.dp
                maxWidth < 390.dp -> 62.dp
                else -> 75.dp
            }

            Surface(
                modifier = sheetModifier,
                shape = RoundedCornerShape(14.dp),
                color = palette.windowBg,
                tonalElevation = 0.dp,
                shadowElevation = 16.dp
            ) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(palette.card)
                            .padding(horizontal = 20.dp, vertical = 14.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Text(
                                text = "取消",
                                fontSize = 14.5.sp,
                                color = palette.textSecondary,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(6.dp))
                                    .clickable(onClick = onDismiss)
                                    .padding(horizontal = 4.dp, vertical = 4.dp)
                            )
                            Text(
                                text = "保存并应用",
                                fontSize = 14.5.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (validationError == null) accent else palette.textTertiary.copy(alpha = 0.45f),
                                modifier = Modifier
                                    .clip(RoundedCornerShape(6.dp))
                                    .clickable(enabled = validationError == null) {
                                        val cleaned = currentList.map {
                                            it.copy(startTime = it.startTime.trim(), endTime = it.endTime.trim())
                                        }
                                        onUpdateSections(cleaned)
                                        onDismiss()
                                    }
                                    .padding(horizontal = 4.dp, vertical = 4.dp)
                            )
                        }
                        Text(
                            text = "上课时间设置",
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = palette.textPrimary,
                            textAlign = TextAlign.Center,
                            maxLines = 1,
                            modifier = Modifier.align(Alignment.Center)
                        )
                    }
                    HorizontalDivider(color = palette.separator)

                    if (isWide) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(palette.textPrimary.copy(alpha = if (palette.isDark) 0.06f else 0.04f))
                                .padding(horizontal = 14.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(
                                text = "快捷模板:",
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.Bold,
                                color = palette.textPrimary
                            )
                            SectionTemplateButton(
                                label = "标准作息 (08:30起)",
                                onClick = { applyTemplate(standardTemplate) }
                            )
                            SectionTemplateButton(
                                label = "早八作息 (08:00起)",
                                onClick = { applyTemplate(earlyEightTemplate) }
                            )
                            Spacer(Modifier.weight(1f))
                            SectionAddButton(onClick = { addSection() })
                        }
                    } else {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(palette.textPrimary.copy(alpha = if (palette.isDark) 0.06f else 0.04f))
                                .padding(horizontal = 12.dp, vertical = 8.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(
                                    text = "快捷模板:",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = palette.textPrimary
                                )
                                SectionAddButton(onClick = { addSection() })
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                SectionTemplateButton(
                                    label = "标准作息 (08:30起)",
                                    onClick = { applyTemplate(standardTemplate) },
                                    modifier = Modifier.weight(1f)
                                )
                                SectionTemplateButton(
                                    label = "早八作息 (08:00起)",
                                    onClick = { applyTemplate(earlyEightTemplate) },
                                    modifier = Modifier.weight(1f)
                                )
                            }
                        }
                    }
                    HorizontalDivider(color = palette.separator)

                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f, fill = false)
                            .verticalScroll(rememberScrollState())
                            .padding(horizontal = 8.dp, vertical = 2.dp)
                    ) {
                        currentList.forEachIndexed { idx, sec ->
                            val rowShape = RoundedCornerShape(7.dp)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(32.dp)
                                    .clip(rowShape)
                                    .background(
                                        if (idx % 2 == 1) palette.textPrimary.copy(alpha = if (palette.isDark) 0.055f else 0.04f)
                                        else Color.Transparent
                                    )
                                    .padding(horizontal = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Text(
                                    text = "第 ${idx + 1} 节",
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = palette.textPrimary,
                                    maxLines = 1,
                                    modifier = Modifier.width(66.dp)
                                )
                                Row(
                                    modifier = Modifier.weight(1f),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    SectionInlineTimeField(
                                        label = "开始:",
                                        value = sec.startTime,
                                        fieldWidth = fieldWidth,
                                        palette = palette,
                                        accent = accent,
                                        onValueChange = { input ->
                                            currentList[idx] = currentList[idx].copy(startTime = input)
                                        },
                                        modifier = Modifier.weight(1f)
                                    )
                                    SectionInlineTimeField(
                                        label = "结束:",
                                        value = sec.endTime,
                                        fieldWidth = fieldWidth,
                                        palette = palette,
                                        accent = accent,
                                        onValueChange = { input ->
                                            currentList[idx] = currentList[idx].copy(endTime = input)
                                        },
                                        modifier = Modifier.weight(1f)
                                    )
                                }
                                val canDelete = currentList.size > 4
                                Box(
                                    modifier = Modifier
                                        .size(28.dp)
                                        .clip(CircleShape)
                                        .clickable(enabled = canDelete) { removeSection(sec) },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = Icons.Outlined.Delete,
                                        contentDescription = if (canDelete) "删除第 ${idx + 1} 节" else "至少保留 4 节",
                                        tint = if (canDelete) MaterialTheme.colorScheme.error
                                        else palette.textTertiary.copy(alpha = 0.3f),
                                        modifier = Modifier.size(16.dp)
                                    )
                                }
                            }
                        }
                    }
                    HorizontalDivider(color = palette.separator)

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(palette.card)
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = validationError ?: buildString {
                                append("当前课表")
                                if (semesterName.isNotBlank()) append("：$semesterName")
                                append(" (共 ${currentList.size} 节) · 24小时制 HH:mm，保存后即刻更新课表坐标轴")
                            },
                            fontSize = 11.5.sp,
                            lineHeight = 15.sp,
                            color = if (validationError != null) MaterialTheme.colorScheme.error else palette.textSecondary,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SectionTemplateButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = ClassFlowTheme.colors
    Surface(
        onClick = onClick,
        modifier = modifier.heightIn(min = 28.dp),
        shape = RoundedCornerShape(6.dp),
        color = palette.cardElevated,
        border = BorderStroke(0.5.dp, palette.separator.copy(alpha = 0.9f))
    ) {
        Box(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = label,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun SectionAddButton(onClick: () -> Unit) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    Surface(
        onClick = onClick,
        modifier = Modifier.heightIn(min = 28.dp),
        shape = RoundedCornerShape(6.dp),
        color = palette.cardElevated,
        border = BorderStroke(0.5.dp, palette.separator.copy(alpha = 0.9f))
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(3.dp)
        ) {
            Icon(
                imageVector = Icons.Outlined.AddCircleOutline,
                contentDescription = null,
                tint = palette.textPrimary,
                modifier = Modifier.size(14.dp)
            )
            Text(
                text = "添加节次",
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = palette.textPrimary,
                maxLines = 1
            )
        }
    }
}

@Composable
private fun SectionInlineTimeField(
    label: String,
    value: String,
    fieldWidth: androidx.compose.ui.unit.Dp,
    palette: org.classflow.ui.theme.ClassFlowPalette,
    accent: Color,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            fontSize = 11.5.sp,
            color = palette.textSecondary,
            maxLines = 1
        )
        Spacer(Modifier.width(4.dp))
        Box(
            modifier = Modifier
                .width(fieldWidth)
                .height(26.dp)
                .clip(RoundedCornerShape(6.dp))
                .background(palette.cardElevated)
                .border(0.5.dp, palette.separator.copy(alpha = 0.85f), RoundedCornerShape(6.dp))
                .padding(horizontal = 6.dp),
            contentAlignment = Alignment.CenterStart
        ) {
            BasicTextField(
                value = value,
                onValueChange = { input ->
                    val filtered = input.filter { it.isDigit() || it == ':' }.take(5)
                    onValueChange(filtered)
                },
                singleLine = true,
                textStyle = TextStyle(
                    fontFamily = FontFamily.Monospace,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = palette.textPrimary
                ),
                cursorBrush = SolidColor(accent),
                modifier = Modifier.fillMaxWidth()
            )
        }
    }
}

/**
 * Timetable settings dialog:
 * - Study module toggle
 * - BYOC Cloud Sync settings (integrated here; zero redundant standalone sync menu buttons)
 * - Week configuration
 */
@Composable
fun TimetableSettingsDialog(
    appSettings: AppSettings,
    onUpdateSettings: (AppSettings) -> Unit,
    onSyncSuccess: () -> Unit = {},
    onDismiss: () -> Unit
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    var isSyncing by remember { mutableStateOf(false) }
    var isForcePulling by remember { mutableStateOf(false) }
    var showForcePullDialog by remember { mutableStateOf(false) }
    var syncStatusText by remember { mutableStateOf(org.classflow.sync.FullSyncManager.lastSyncStatus) }
    var showWebDAVDialog by remember { mutableStateOf(false) }
    var showS3Dialog by remember { mutableStateOf(false) }

    if (showForcePullDialog) {
        AlertDialog(
            onDismissRequest = { showForcePullDialog = false },
            title = { Text("确认从云端全量覆盖本地？", fontWeight = FontWeight.Bold, fontSize = 15.sp) },
            text = {
                Text(
                    "此操作将清除本地的删除标记与死锁状态，直接从云端下载其他设备最新的完整快照并全量覆盖本地课程、日程与待办。\n\n若您在当前设备清空了课程后希望重新拉取其他设备的云端数据，请确认执行。",
                    fontSize = 12.5.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        showForcePullDialog = false
                        coroutineScope.launch {
                            isForcePulling = true
                            syncStatusText = "正在强制全量覆盖..."
                            val res = org.classflow.sync.FullSyncManager.executeForcePullFromCloud(context)
                            isForcePulling = false
                            syncStatusText = org.classflow.sync.FullSyncManager.lastSyncStatus
                            if (res.isSuccess) {
                                val summary = res.getOrThrow()
                                onSyncSuccess()
                                android.widget.Toast.makeText(context, "全量覆盖成功！已恢复 ${summary.activeCoursesCount} 门课程", android.widget.Toast.LENGTH_SHORT).show()
                            } else {
                                val err = res.exceptionOrNull()?.message ?: "强制覆盖失败"
                                android.widget.Toast.makeText(context, "全量覆盖失败: $err", android.widget.Toast.LENGTH_LONG).show()
                            }
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error)
                ) {
                    Text("确认全量覆盖", color = Color.White)
                }
            },
            dismissButton = {
                TextButton(onClick = { showForcePullDialog = false }) {
                    Text("取消")
                }
            }
        )
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text("课表与系统设置", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
        },
        text = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Study Module Toggle
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(12.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.4f)
                    )
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(14.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text("开启「学习」专注模块", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                            Text("关闭后底栏将隐藏学习时钟与统计页面", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Switch(
                            checked = appSettings.enableStudyModule,
                            onCheckedChange = {
                                onUpdateSettings(appSettings.copy(enableStudyModule = it))
                            }
                        )
                    }
                }

                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.35f))

                // Cloud Sync Section (BYOC: Full data synchronization across all domains)
                Text("全量云端数据同步 (BYOC)", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                Text(
                    text = "多端同步课程表、日历日程、待办清单、专注任务与打卡统计、系统外观配置。",
                    fontSize = 11.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )

                // Sync Status & Trigger Card
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(12.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f)
                    )
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("同步状态", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Text(
                                    text = syncStatusText,
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = MaterialTheme.colorScheme.primary
                                )
                            }
                        }

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Button(
                                onClick = {
                                    if (!isSyncing && !isForcePulling) {
                                        coroutineScope.launch {
                                            isSyncing = true
                                            syncStatusText = "正在全量同步..."
                                            val res = org.classflow.sync.FullSyncManager.executeFullSync(context)
                                            isSyncing = false
                                            syncStatusText = org.classflow.sync.FullSyncManager.lastSyncStatus
                                            if (res.isSuccess) {
                                                val s = res.getOrThrow()
                                                onSyncSuccess()
                                                android.widget.Toast.makeText(context, "全量数据同步完成！发现 ${s.peerDevicesCount} 台协同设备", android.widget.Toast.LENGTH_SHORT).show()
                                            } else {
                                                val err = res.exceptionOrNull()?.message ?: "同步失败"
                                                android.widget.Toast.makeText(context, "同步失败: $err", android.widget.Toast.LENGTH_LONG).show()
                                            }
                                        }
                                    }
                                },
                                enabled = !isSyncing && !isForcePulling,
                                shape = RoundedCornerShape(8.dp),
                                modifier = Modifier.weight(1f),
                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp)
                            ) {
                                Icon(Icons.Default.Sync, contentDescription = null, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(if (isSyncing) "同步中..." else "立即同步", fontSize = 12.sp)
                            }

                            OutlinedButton(
                                onClick = {
                                    if (!isSyncing && !isForcePulling) {
                                        showForcePullDialog = true
                                    }
                                },
                                enabled = !isSyncing && !isForcePulling,
                                shape = RoundedCornerShape(8.dp),
                                modifier = Modifier.weight(1f),
                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp)
                            ) {
                                Icon(Icons.Default.FileDownload, contentDescription = null, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(if (isForcePulling) "覆盖中..." else "从云端全量覆盖", fontSize = 12.sp)
                            }
                        }

                        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.25f))

                        // Step 1: Sync on Startup
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("第一步：启动时自动同步", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                                Text("应用打开时静默执行一次云同步", fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Switch(
                                checked = appSettings.syncOnStartup,
                                onCheckedChange = { onUpdateSettings(appSettings.copy(syncOnStartup = it)) }
                            )
                        }

                        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.25f))

                        // Step 2: Periodic Auto-Sync Interval
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("第二步：定时自动同步", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                                Text("运行期间按设定间隔自动同步", fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Switch(
                                checked = appSettings.autoSyncEnabled,
                                onCheckedChange = { onUpdateSettings(appSettings.copy(autoSyncEnabled = it)) }
                            )
                        }

                        // Sync Interval Selection
                        if (appSettings.autoSyncEnabled) {
                            Text("自动同步时间间隔", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                val intervals = listOf(
                                    "15m" to "15分钟",
                                    "30m" to "30分钟",
                                    "1h" to "1小时",
                                    "2h" to "2小时",
                                    "6h" to "6小时"
                                )
                                intervals.forEach { (code, label) ->
                                    FilterChip(
                                        selected = appSettings.syncInterval == code,
                                        onClick = { onUpdateSettings(appSettings.copy(syncInterval = code)) },
                                        label = { Text(label, fontSize = 11.sp) }
                                    )
                                }
                            }
                        }
                    }
                }

                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { showWebDAVDialog = true },
                    shape = RoundedCornerShape(12.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.4f)
                    )
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.CloudQueue, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                        Spacer(modifier = Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("WebDAV 云同步配置", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                            Text("支持坚果云、自建 Nextcloud、InfiniCLOUD 等", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Icon(Icons.Default.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }

                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { showS3Dialog = true },
                    shape = RoundedCornerShape(12.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.4f)
                    )
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.Storage, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                        Spacer(modifier = Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("S3 兼容对象存储同步", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                            Text("支持各类对象存储服务、Cloudflare R2、AWS S3 等", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Icon(Icons.Default.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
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

    if (showWebDAVDialog) {
        WebDAVSettingsDialog(onDismiss = { showWebDAVDialog = false })
    }

    if (showS3Dialog) {
        S3SettingsDialog(onDismiss = { showS3Dialog = false })
    }
}

@Composable
fun WebDAVSettingsDialog(onDismiss: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val creds = remember { org.classflow.data.local.SettingsManager.loadSyncCredentials(context) }
    var serverUrl by remember { mutableStateOf(creds.webdavUrl) }
    var username by remember { mutableStateOf(creds.webdavUsername) }
    var password by remember { mutableStateOf(creds.webdavPassword) }
    var isTesting by remember { mutableStateOf(false) }
    var testResult by remember { mutableStateOf<String?>(null) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text("配置 WebDAV 同步", fontWeight = FontWeight.Bold, fontSize = 16.sp)
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(
                    value = serverUrl,
                    onValueChange = { serverUrl = it; testResult = null },
                    label = { Text("服务器地址 (URL)") },
                    placeholder = { Text("https://dav.jianguoyun.com/dav/") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = username,
                    onValueChange = { username = it; testResult = null },
                    label = { Text("账号") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = password,
                    onValueChange = { password = it; testResult = null },
                    label = { Text("密码 / 应用授权码") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                testResult?.let { msg ->
                    Text(
                        text = msg,
                        fontSize = 11.5.sp,
                        color = if (msg.startsWith("✓")) MaterialTheme.colorScheme.tertiary else MaterialTheme.colorScheme.error
                    )
                }

                OutlinedButton(
                    onClick = {
                        coroutineScope.launch {
                            isTesting = true
                            testResult = "正在测试连接..."
                            val provider = org.classflow.sync.WebDAVStorageProvider(serverUrl, username, password)
                            val res = provider.testConnection()
                            isTesting = false
                            if (res.isSuccess) {
                                testResult = "✓ 连接成功！认证有效"
                            } else {
                                testResult = "连接失败: ${res.exceptionOrNull()?.message}"
                            }
                        }
                    },
                    enabled = !isTesting && username.isNotBlank(),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                ) {
                    Text(if (isTesting) "正在测试..." else "测试连接")
                }
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    val updated = creds.copy(
                        providerType = "webdav",
                        webdavUrl = serverUrl,
                        webdavUsername = username,
                        webdavPassword = password
                    )
                    org.classflow.data.local.SettingsManager.saveSyncCredentials(context, updated)
                    onDismiss()
                },
                shape = RoundedCornerShape(10.dp)
            ) {
                Text("保存")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("取消")
            }
        }
    )
}

@Composable
fun S3SettingsDialog(onDismiss: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val creds = remember { org.classflow.data.local.SettingsManager.loadSyncCredentials(context) }
    var endpoint by remember { mutableStateOf(creds.s3Endpoint) }
    var region by remember { mutableStateOf(creds.s3Region) }
    var bucket by remember { mutableStateOf(creds.s3Bucket) }
    var accessKey by remember { mutableStateOf(creds.s3AccessKey) }
    var secretKey by remember { mutableStateOf(creds.s3SecretKey) }
    var isTesting by remember { mutableStateOf(false) }
    var testResult by remember { mutableStateOf<String?>(null) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text("配置 S3 兼容对象存储同步", fontWeight = FontWeight.Bold, fontSize = 16.sp)
        },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                OutlinedTextField(
                    value = endpoint,
                    onValueChange = { endpoint = it; testResult = null },
                    label = { Text("Endpoint 地址") },
                    placeholder = { Text("https://s3.cn-east-1.qiniucs.com") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = region,
                    onValueChange = { region = it; testResult = null },
                    label = { Text("Region (区域)") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = bucket,
                    onValueChange = { bucket = it; testResult = null },
                    label = { Text("Bucket 存储桶名") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = accessKey,
                    onValueChange = { accessKey = it; testResult = null },
                    label = { Text("Access Key (AK)") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = secretKey,
                    onValueChange = { secretKey = it; testResult = null },
                    label = { Text("Secret Key (SK)") },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                )

                testResult?.let { msg ->
                    Text(
                        text = msg,
                        fontSize = 11.5.sp,
                        color = if (msg.startsWith("✓")) MaterialTheme.colorScheme.tertiary else MaterialTheme.colorScheme.error
                    )
                }

                OutlinedButton(
                    onClick = {
                        coroutineScope.launch {
                            isTesting = true
                            testResult = "正在测试连接..."
                            val provider = org.classflow.sync.S3StorageProvider(endpoint, region, bucket, accessKey, secretKey)
                            val res = provider.testConnection()
                            isTesting = false
                            if (res.isSuccess) {
                                testResult = "✓ 连接成功！存储桶可正常读写"
                            } else {
                                testResult = "连接失败: ${res.exceptionOrNull()?.message}"
                            }
                        }
                    },
                    enabled = !isTesting && bucket.isNotBlank() && accessKey.isNotBlank(),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                ) {
                    Text(if (isTesting) "正在测试..." else "测试连接")
                }
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    val updated = creds.copy(
                        providerType = "s3",
                        s3Endpoint = endpoint,
                        s3Region = region,
                        s3Bucket = bucket,
                        s3AccessKey = accessKey,
                        s3SecretKey = secretKey
                    )
                    org.classflow.data.local.SettingsManager.saveSyncCredentials(context, updated)
                    onDismiss()
                },
                shape = RoundedCornerShape(10.dp)
            ) {
                Text("保存")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("取消")
            }
        }
    )
}

@Composable
fun CourseListDialog(
    courses: List<Course>,
    schedules: List<CalendarEvent> = emptyList(),
    tasks: List<org.classflow.data.model.StudyTask> = emptyList(),
    onDeleteCourse: (Course) -> Unit = {},
    onDeleteSchedule: (CalendarEvent) -> Unit = {},
    onEditCourse: (Course) -> Unit = {},
    onEditSchedule: (CalendarEvent) -> Unit = {},
    onEditTask: (org.classflow.data.model.StudyTask) -> Unit = {},
    onDeleteTask: (org.classflow.data.model.StudyTask) -> Unit = {},
    onDismiss: () -> Unit,
    semesterName: String = "",
    onAddCourse: () -> Unit = {},
    onAddSchedule: (() -> Unit)? = null,
    onAddTask: (() -> Unit)? = null,
    onToggleTask: ((org.classflow.data.model.StudyTask) -> Unit)? = null
) {
    UnifiedItemManagerDialog(
        courses = courses,
        schedules = schedules,
        tasks = tasks,
        onDeleteCourse = onDeleteCourse,
        onDeleteSchedule = { event, _ -> onDeleteSchedule(event) },
        onDeleteTask = onDeleteTask,
        onEditCourse = onEditCourse,
        onEditSchedule = onEditSchedule,
        onEditTask = onEditTask,
        onDismiss = onDismiss,
        semesterName = semesterName,
        onAddCourse = onAddCourse,
        onAddSchedule = onAddSchedule,
        onAddTask = onAddTask,
        onToggleTask = onToggleTask
    )
}

/**
 * Appearance settings dialog.
 */
