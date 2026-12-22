package org.classflow.ui.timetable

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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

fun formatWeeksSummary(weeks: List<Int>): String {
    if (weeks.isEmpty()) return ""
    val sorted = weeks.distinct().sorted()
    val ranges = mutableListOf<String>()
    var start = sorted[0]
    var prev = sorted[0]
    for (i in 1 until sorted.size) {
        val curr = sorted[i]
        if (curr == prev + 1) {
            prev = curr
        } else {
            ranges.add(if (start == prev) "${start}周" else "$start-${prev}周")
            start = curr
            prev = curr
        }
    }
    ranges.add(if (start == prev) "${start}周" else "$start-${prev}周")
    return ranges.joinToString(", ")
}

private fun itemDayName(dayOfWeek: Int): String = when (dayOfWeek) {
    1 -> "周一"
    2 -> "周二"
    3 -> "周三"
    4 -> "周四"
    5 -> "周五"
    6 -> "周六"
    7 -> "周日"
    else -> "周$dayOfWeek"
}

private fun itemFrequencyLabel(frequency: String?): String {
    val raw = frequency?.trim().orEmpty()
    if (raw.isEmpty()) return "仅一次"
    return when (raw.lowercase()) {
        "none", "once", "不重复", "仅一次" -> "仅一次"
        "daily", "day", "每天" -> "每天"
        "weekly", "week", "每周" -> "每周"
        "biweekly", "每两周" -> "每两周"
        "monthly", "month", "每月" -> "每月"
        "yearly", "year", "每年" -> "每年"
        "workday", "workdays", "工作日" -> "工作日"
        "weekends", "周末" -> "周末"
        "customdays", "自定义日期" -> "自定义日期"
        "customweeks", "自定义周次" -> "自定义周次"
        "custom", "自定义" -> "自定义"
        else -> raw
    }
}

private fun itemIsRecurring(frequency: String?): Boolean {
    val raw = frequency?.trim()?.lowercase().orEmpty()
    return raw.isNotEmpty() && raw !in setOf("none", "once", "不重复", "仅一次")
}

@Composable
private fun ManagerPill(
    text: String,
    background: Color,
    contentColor: Color,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(50))
            .background(background)
            .padding(horizontal = 6.dp, vertical = 2.dp)
    ) {
        Text(
            text = text,
            fontSize = 10.sp,
            fontWeight = FontWeight.SemiBold,
            color = contentColor,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
internal fun ManagerHeaderCapsuleButton(
    text: String,
    onClick: () -> Unit,
    background: Color,
    contentColor: Color,
    border: BorderStroke? = null,
    leadingIcon: ImageVector? = null
) {
    Box(
        modifier = Modifier
            .heightIn(min = 40.dp)
            .clip(RoundedCornerShape(50))
            .clickable(onClick = onClick)
            .padding(vertical = 7.dp),
        contentAlignment = Alignment.Center
    ) {
        Surface(
            shape = RoundedCornerShape(50),
            color = background,
            border = border
        ) {
            Row(
                modifier = Modifier
                    .height(26.dp)
                    .padding(horizontal = if (leadingIcon != null) 12.dp else 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                if (leadingIcon != null) {
                    Icon(
                        imageVector = leadingIcon,
                        contentDescription = null,
                        tint = contentColor,
                        modifier = Modifier.size(13.dp)
                    )
                }
                Text(
                    text = text,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = contentColor,
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
private fun ManagerCircleAction(
    icon: ImageVector,
    contentDescription: String,
    tint: Color,
    background: Color,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .size(44.dp)
            .clip(CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .clip(CircleShape)
                .background(background),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = contentDescription,
                tint = tint,
                modifier = Modifier.size(14.dp)
            )
        }
    }
}

@Composable
private fun ManagerCardShell(
    accentColor: Color,
    trailing: @Composable () -> Unit,
    leading: (@Composable () -> Unit)? = null,
    verticalAlignment: Alignment.Vertical = Alignment.Top,
    content: @Composable () -> Unit
) {
    val palette = ClassFlowTheme.colors
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(14.dp),
        color = palette.card,
        border = BorderStroke(0.6.dp, palette.textPrimary.copy(alpha = 0.09f))
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(14.dp),
            verticalAlignment = verticalAlignment
        ) {
            if (leading != null) {
                Box(modifier = if (verticalAlignment == Alignment.Top) Modifier.padding(top = 2.dp) else Modifier) {
                    leading()
                }
                Spacer(Modifier.width(6.dp))
            } else {
                Box(
                    modifier = Modifier
                        .padding(top = 2.dp)
                        .width(5.dp)
                        .height(50.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(accentColor)
                )
                Spacer(Modifier.width(12.dp))
            }
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                content()
            }
            Spacer(Modifier.width(6.dp))
            Row(
                verticalAlignment = if (verticalAlignment == Alignment.Top) Alignment.Top else Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                trailing()
            }
        }
    }
}

@Composable
private fun ManagerEmptyState(
    icon: ImageVector,
    text: String,
    actionTitle: String? = null,
    onAction: (() -> Unit)? = null
) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = palette.textSecondary.copy(alpha = 0.6f),
            modifier = Modifier.size(44.dp)
        )
        Text(
            text = text,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = palette.textSecondary,
            textAlign = TextAlign.Center
        )
        if (actionTitle != null && onAction != null) {
            Surface(
                onClick = onAction,
                shape = RoundedCornerShape(50),
                color = accent
            ) {
                Text(
                    text = actionTitle,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = palette.onAccent,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
            }
        }
    }
}

@Composable
private fun ManagerSearchField(
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String
) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    Surface(
        shape = RoundedCornerShape(10.dp),
        color = palette.card,
        modifier = Modifier
            .fillMaxWidth()
            .height(40.dp)
    ) {
        Row(
            modifier = Modifier
                .fillMaxSize()
                .padding(start = 10.dp, end = 4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                imageVector = Icons.Default.Search,
                contentDescription = null,
                tint = palette.textSecondary,
                modifier = Modifier.size(16.dp)
            )
            Spacer(Modifier.width(7.dp))
            Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                if (query.isEmpty()) {
                    Text(
                        text = placeholder,
                        fontSize = 13.sp,
                        color = palette.textTertiary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                BasicTextField(
                    value = query,
                    onValueChange = onQueryChange,
                    singleLine = true,
                    textStyle = TextStyle(color = palette.textPrimary, fontSize = 13.sp),
                    cursorBrush = SolidColor(accent),
                    modifier = Modifier.fillMaxWidth()
                )
            }
            if (query.isNotEmpty()) {
                Box(
                    modifier = Modifier
                        .size(28.dp)
                        .clip(CircleShape)
                        .clickable { onQueryChange("") },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.Cancel,
                        contentDescription = "清除搜索",
                        tint = palette.textSecondary.copy(alpha = 0.75f),
                        modifier = Modifier.size(15.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun ManagerSegmentedTabs(
    labels: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = ClassFlowTheme.colors
    val track = if (palette.isDark) Color.White.copy(alpha = 0.10f) else Color(0xFFD9D9DE)
    Surface(
        shape = RoundedCornerShape(7.dp),
        color = track,
        modifier = modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(2.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            labels.forEachIndexed { idx, label ->
                val selected = idx == selectedIndex
                Surface(
                    onClick = { onSelect(idx) },
                    shape = RoundedCornerShape(6.dp),
                    color = if (selected) palette.cardElevated else Color.Transparent,
                    border = if (selected) {
                        BorderStroke(0.5.dp, palette.textPrimary.copy(alpha = 0.08f))
                    } else null,
                    modifier = Modifier
                        .weight(1f)
                        .height(36.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 4.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = label,
                            fontSize = 13.sp,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (selected) palette.textPrimary else palette.textPrimary.copy(alpha = 0.82f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ManagerTaskToggle(
    completed: Boolean,
    onToggle: () -> Unit
) {
    val palette = ClassFlowTheme.colors
    Box(
        modifier = Modifier
            .size(44.dp)
            .clip(CircleShape)
            .clickable(onClick = onToggle),
        contentAlignment = Alignment.Center
    ) {
        if (completed) {
            Box(
                modifier = Modifier
                    .size(21.dp)
                    .clip(CircleShape)
                    .background(palette.green),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Default.Check,
                    contentDescription = "标记为未完成",
                    tint = Color.White,
                    modifier = Modifier.size(13.dp)
                )
            }
        } else {
            Box(
                modifier = Modifier
                    .size(20.dp)
                    .clip(CircleShape)
                    .border(1.5.dp, palette.textSecondary.copy(alpha = 0.85f), CircleShape)
            )
        }
    }
}

@Composable
private fun ManagerDeleteScheduleDialog(
    event: CalendarEvent,
    onDeleteScope: (org.classflow.data.model.EditingScope) -> Unit,
    onDismiss: () -> Unit
) {
    val recurring = itemIsRecurring(event.frequency)
    ManagerSimpleDeleteDialog(
        title = "确定要删除此日程吗？",
        message = if (recurring) {
            "删除后将彻底移除重复日程「${event.title}」及其所有重复实例（如需仅删除单次，请在课表或日程中点击具体日期卡片）。"
        } else {
            "删除后将彻底移除日程「${event.title}」。"
        },
        confirmLabel = if (recurring) "删除此日程及其所有重复" else "删除日程",
        onConfirm = { onDeleteScope(org.classflow.data.model.EditingScope.ALL) },
        onDismiss = onDismiss
    )
}

@Composable
private fun ManagerSimpleDeleteDialog(
    title: String,
    message: String,
    confirmLabel: String = "删除",
    onConfirm: () -> Unit,
    onDismiss: () -> Unit
) {
    val palette = ClassFlowTheme.colors
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(24.dp),
            contentAlignment = Alignment.Center
        ) {
            Surface(
                modifier = Modifier
                    .widthIn(max = 340.dp)
                    .fillMaxWidth(),
                shape = RoundedCornerShape(14.dp),
                color = palette.cardElevated,
                shadowElevation = 18.dp,
                border = BorderStroke(0.6.dp, palette.textPrimary.copy(alpha = 0.09f))
            ) {
                Column(
                    modifier = Modifier.padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Text(
                        text = title,
                        fontSize = 14.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = palette.textPrimary
                    )
                    Text(
                        text = message,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        color = palette.textSecondary
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "取消",
                            fontSize = 12.5.sp,
                            color = palette.textSecondary,
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .clickable(onClick = onDismiss)
                                .padding(horizontal = 10.dp, vertical = 8.dp)
                        )
                        ManagerDialogButton(
                            label = confirmLabel,
                            background = Color(0xFFFF5A5F),
                            contentColor = Color.White,
                            onClick = onConfirm
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ManagerDialogButton(
    label: String,
    background: Color,
    contentColor: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    border: BorderStroke? = null
) {
    Surface(
        onClick = onClick,
        modifier = modifier.heightIn(min = 32.dp),
        shape = RoundedCornerShape(8.dp),
        color = background,
        border = border
    ) {
        Box(
            modifier = Modifier
                .heightIn(min = 32.dp)
                .padding(horizontal = 12.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = label,
                fontSize = 12.5.sp,
                fontWeight = FontWeight.SemiBold,
                color = contentColor,
                maxLines = 1
            )
        }
    }
}

private fun managerClockTime(raw: String?): String {
    val value = raw?.trim().orEmpty()
    if (value.isEmpty()) return ""
    return when {
        value.contains("T") -> value.substringAfter("T").take(5)
        value.contains(" ") -> value.substringAfterLast(" ").take(5)
        else -> value.take(5)
    }
}

/**
 * Unified manager dialog for courses, calendar schedules and study tasks.
 */
@Composable
fun UnifiedItemManagerDialog(
    courses: List<Course>,
    schedules: List<CalendarEvent> = emptyList(),
    tasks: List<org.classflow.data.model.StudyTask> = emptyList(),
    onDeleteCourse: (Course) -> Unit = {},
    onDeleteSchedule: (CalendarEvent, org.classflow.data.model.EditingScope) -> Unit = { _, _ -> },
    onDeleteTask: (org.classflow.data.model.StudyTask) -> Unit = {},
    onEditCourse: (Course) -> Unit = {},
    onEditSchedule: (CalendarEvent) -> Unit = {},
    onEditTask: (org.classflow.data.model.StudyTask) -> Unit = {},
    onDismiss: () -> Unit,
    semesterName: String = "",
    onAddCourse: () -> Unit = {},
    onAddSchedule: (() -> Unit)? = null,
    onAddTask: (() -> Unit)? = null,
    onToggleTask: ((org.classflow.data.model.StudyTask) -> Unit)? = null
) {
    var selectedTab by remember { mutableIntStateOf(0) }
    var searchQuery by remember { mutableStateOf("") }
    var scheduleToDelete by remember { mutableStateOf<CalendarEvent?>(null) }
    var showDeleteScheduleConfirm by remember { mutableStateOf(false) }
    var courseToDelete by remember { mutableStateOf<Course?>(null) }
    var taskToDelete by remember { mutableStateOf<org.classflow.data.model.StudyTask?>(null) }

    val query = searchQuery.trim().lowercase()

    val filteredCourses = remember(courses, query) {
        if (query.isEmpty()) courses
        else courses.filter {
            it.name.lowercase().contains(query) ||
            (it.teacher?.lowercase()?.contains(query) == true) ||
            (it.notes?.lowercase()?.contains(query) == true) ||
            it.schedules.any { schedule ->
                (schedule.classroom?.lowercase()?.contains(query) == true) ||
                    (schedule.teacher?.lowercase()?.contains(query) == true)
            }
        }
    }

    val filteredSchedules = remember(schedules, query) {
        if (query.isEmpty()) schedules
        else schedules.filter {
            it.title.lowercase().contains(query) ||
            (it.location?.lowercase()?.contains(query) == true) ||
            (it.description?.lowercase()?.contains(query) == true) ||
            (it.frequency?.lowercase()?.contains(query) == true)
        }
    }

    val filteredTasks = remember(tasks, query) {
        if (query.isEmpty()) tasks
        else tasks.filter {
            it.title.lowercase().contains(query) ||
            (it.courseName?.lowercase()?.contains(query) == true) ||
            (it.notes?.lowercase()?.contains(query) == true)
        }
    }

    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    val errorColor = MaterialTheme.colorScheme.error
    val editTint = palette.textSecondary
    val editBg = palette.textPrimary.copy(alpha = 0.05f)
    val deleteTint = errorColor.copy(alpha = 0.85f)
    val deleteBg = errorColor.copy(alpha = 0.08f)
    val addLabel = when (selectedTab) {
        0 -> "添加课程"
        1 -> "添加日程"
        else -> "添加待办"
    }
    val handleAdd = {
        when (selectedTab) {
            0 -> onAddCourse()
            1 -> (onAddSchedule ?: onAddCourse)()
            else -> (onAddTask ?: onAddCourse)()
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
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .imePadding()
                .navigationBarsPadding()
                .statusBarsPadding(),
            contentAlignment = Alignment.Center
        ) {
            val isWide = maxWidth >= 720.dp
            val sheetMaxHeight = (maxHeight - 32.dp).coerceAtLeast(320.dp)
            val sheetModifier = if (isWide) {
                Modifier
                    .padding(horizontal = 16.dp, vertical = 16.dp)
                    .widthIn(max = 560.dp)
                    .fillMaxWidth()
                    .height(minOf(600.dp, sheetMaxHeight))
            } else {
                Modifier
                    .padding(horizontal = 8.dp, vertical = 16.dp)
                    .fillMaxWidth(0.94f)
                    .heightIn(max = sheetMaxHeight)
            }

            Surface(
                modifier = sheetModifier,
                shape = RoundedCornerShape(14.dp),
                color = palette.windowBg,
                tonalElevation = 0.dp,
                shadowElevation = 16.dp
            ) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(palette.card)
                            .padding(start = 20.dp, end = 12.dp, top = 14.dp, bottom = 12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "事项管理",
                                fontSize = 16.5.sp,
                                fontWeight = FontWeight.Bold,
                                color = palette.textPrimary,
                                maxLines = 1
                            )
                            Spacer(Modifier.height(2.dp))
                            Text(
                                text = if (semesterName.isNotBlank()) "当前学期：$semesterName" else "课程、日程与待办统一管理",
                                fontSize = 11.sp,
                                color = palette.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        Spacer(Modifier.width(8.dp))
                        ManagerHeaderCapsuleButton(
                            text = addLabel,
                            onClick = handleAdd,
                            background = accent.copy(alpha = 0.13f),
                            contentColor = accent,
                            border = BorderStroke(0.5.dp, accent.copy(alpha = 0.22f)),
                            leadingIcon = Icons.Default.Add
                        )
                        Spacer(Modifier.width(2.dp))
                        ManagerHeaderCapsuleButton(
                            text = "完成",
                            onClick = onDismiss,
                            background = accent,
                            contentColor = palette.onAccent
                        )
                    }
                    HorizontalDivider(color = palette.separator)

                    ManagerSegmentedTabs(
                        labels = listOf(
                            "课程 (${filteredCourses.size})",
                            "日程 (${filteredSchedules.size})",
                            "待办 (${filteredTasks.size})"
                        ),
                        selectedIndex = selectedTab,
                        onSelect = { selectedTab = it },
                        modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 0.dp)
                    )
                    Spacer(Modifier.height(6.dp))
                    Column(modifier = Modifier.padding(horizontal = 20.dp)) {
                        ManagerSearchField(
                            query = searchQuery,
                            onQueryChange = { searchQuery = it },
                            placeholder = when (selectedTab) {
                                0 -> "搜索课程名称、授课教师、教室..."
                                1 -> "搜索日程标题、地点、频次、备注..."
                                else -> "搜索待办标题、关联课程、备注..."
                            }
                        )
                    }
                    Spacer(Modifier.height(10.dp))
                    HorizontalDivider(color = palette.separator.copy(alpha = 0.8f))

                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f, fill = false)
                    ) {
                        when (selectedTab) {
                            0 -> {
                                if (filteredCourses.isEmpty()) {
                                    Box(modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp)) {
                                    ManagerEmptyState(
                                        icon = Icons.Default.School,
                                        text = if (query.isEmpty()) "当前学期尚未添加任何课程" else "未找到匹配的课程",
                                        actionTitle = if (query.isEmpty()) "立即添加第一门课程" else null,
                                        onAction = if (query.isEmpty()) handleAdd else null
                                    )
                                    }
                                } else {
                                    LazyColumn(
                                        modifier = Modifier.fillMaxWidth(),
                                        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
                                        verticalArrangement = Arrangement.spacedBy(10.dp)
                                    ) {
                                        items(filteredCourses, key = { it.id }) { course ->
                                            val courseColor = parseHexColor(course.color)
                                            val credit = course.credit ?: 0.0
                                            ManagerCardShell(
                                                accentColor = courseColor,
                                                trailing = {
                                                    ManagerCircleAction(
                                                        icon = Icons.Default.Edit,
                                                        contentDescription = "编辑课程",
                                                        tint = editTint,
                                                        background = editBg,
                                                        onClick = { onEditCourse(course) }
                                                    )
                                                    ManagerCircleAction(
                                                        icon = Icons.Default.Delete,
                                                        contentDescription = "删除课程",
                                                        tint = deleteTint,
                                                        background = deleteBg,
                                                        onClick = { courseToDelete = course }
                                                    )
                                                }
                                            ) {
                                                Row(
                                                    modifier = Modifier.fillMaxWidth(),
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Text(
                                                        text = course.name,
                                                        fontSize = 15.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = palette.textPrimary,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis,
                                                        modifier = Modifier.weight(1f, fill = false)
                                                    )
                                                    if (credit > 0.0) {
                                                        val creditText = if (credit % 1.0 == 0.0) credit.toInt().toString() else credit.toString()
                                                        ManagerPill(
                                                            text = "$creditText 学分",
                                                            background = accent.copy(alpha = 0.12f),
                                                            contentColor = accent
                                                        )
                                                    }
                                                    if (!course.notes.isNullOrBlank()) {
                                                        ManagerPill(
                                                            text = course.notes.trim(),
                                                            background = palette.textPrimary.copy(alpha = 0.06f),
                                                            contentColor = palette.textSecondary,
                                                            modifier = Modifier.widthIn(max = 240.dp)
                                                        )
                                                    }
                                                }
                                                val teacherName = course.teacher?.takeIf { it.isNotBlank() }
                                                if (teacherName != null || course.schedules.isNotEmpty()) {
                                                    Row(
                                                        verticalAlignment = Alignment.CenterVertically,
                                                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                                                    ) {
                                                        if (teacherName != null) {
                                                            Row(
                                                                verticalAlignment = Alignment.CenterVertically,
                                                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                                                            ) {
                                                                Icon(
                                                                    imageVector = Icons.Default.Person,
                                                                    contentDescription = null,
                                                                    tint = palette.textTertiary,
                                                                    modifier = Modifier.size(13.dp)
                                                                )
                                                                Text(
                                                                    text = teacherName,
                                                                    fontSize = 11.5.sp,
                                                                    color = palette.textSecondary,
                                                                    maxLines = 1,
                                                                    overflow = TextOverflow.Ellipsis
                                                                )
                                                            }
                                                        }
                                                        if (course.schedules.isNotEmpty()) {
                                                            Text(
                                                                text = "${course.schedules.size} 个上课时段",
                                                                fontSize = 11.5.sp,
                                                                color = palette.textSecondary.copy(alpha = 0.85f),
                                                                maxLines = 1
                                                            )
                                                        }
                                                    }
                                                }
                                                course.schedules.forEach { schedule ->
                                                    val weekText = when (schedule.weekPattern) {
                                                        org.classflow.data.model.WeekPatternType.ODD ->
                                                            "${schedule.startWeek}-${schedule.endWeek}周 (单周)"
                                                        org.classflow.data.model.WeekPatternType.EVEN ->
                                                            "${schedule.startWeek}-${schedule.endWeek}周 (双周)"
                                                        org.classflow.data.model.WeekPatternType.CUSTOM ->
                                                            if (schedule.customWeeks.isNotEmpty()) {
                                                                formatWeeksSummary(schedule.customWeeks)
                                                            } else {
                                                                "${schedule.startWeek}-${schedule.endWeek}周"
                                                            }
                                                        else -> "${schedule.startWeek}-${schedule.endWeek}周"
                                                    }
                                                    val slot = if (!schedule.customStartTime.isNullOrBlank() && !schedule.customEndTime.isNullOrBlank()) {
                                                        "${schedule.customStartTime}-${schedule.customEndTime}"
                                                    } else {
                                                        ScheduleFormLogic.sectionRangeLabel(schedule.startSection, schedule.endSection)
                                                    }
                                                    val room = schedule.classroom?.takeIf { it.isNotBlank() }?.let { "@$it" } ?: "未指定教室"
                                                    Row(
                                                        modifier = Modifier.fillMaxWidth(),
                                                        verticalAlignment = Alignment.CenterVertically,
                                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                    ) {
                                                        Text(
                                                            text = "${itemDayName(schedule.dayOfWeek)} $slot ($weekText)",
                                                            fontSize = 11.sp,
                                                            fontWeight = FontWeight.Medium,
                                                            fontFamily = FontFamily.Monospace,
                                                            color = palette.textPrimary.copy(alpha = 0.82f),
                                                            maxLines = 1,
                                                            overflow = TextOverflow.Ellipsis,
                                                            modifier = Modifier.weight(1f, fill = false)
                                                        )
                                                        Text(
                                                            text = "•",
                                                            fontSize = 10.sp,
                                                            color = palette.textSecondary
                                                        )
                                                        Text(
                                                            text = room,
                                                            fontSize = 11.sp,
                                                            color = palette.textSecondary,
                                                            maxLines = 1,
                                                            overflow = TextOverflow.Ellipsis
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            1 -> {
                                if (filteredSchedules.isEmpty()) {
                                    Box(modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp)) {
                                    ManagerEmptyState(
                                        icon = Icons.Default.Event,
                                        text = if (query.isEmpty()) "当前学期尚未添加任何日程" else "未找到匹配的日程",
                                        actionTitle = if (query.isEmpty()) "立即添加第一个日程" else null,
                                        onAction = if (query.isEmpty()) handleAdd else null
                                    )
                                    }
                                } else {
                                    LazyColumn(
                                        modifier = Modifier.fillMaxWidth(),
                                        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
                                        verticalArrangement = Arrangement.spacedBy(10.dp)
                                    ) {
                                        items(filteredSchedules, key = { it.id }) { event ->
                                            val eventColor = parseHexColor(event.color)
                                            val recurring = itemIsRecurring(event.frequency)
                                            val startDate = event.startDate?.takeIf { it.isNotBlank() }
                                            val endDate = event.endDate?.takeIf { it.isNotBlank() }
                                            val repeatUntil = event.endRepeatUntil?.takeIf { it.isNotBlank() }
                                            val effectiveEnd = if (recurring && event.endRepeatType == "untilDate") {
                                                repeatUntil ?: endDate
                                            } else endDate
                                            val dateText = buildList {
                                                when {
                                                    startDate != null && effectiveEnd != null && effectiveEnd != startDate ->
                                                        add("日期范围：$startDate ~ $effectiveEnd")
                                                    startDate != null -> add("起始日期：$startDate")
                                                    effectiveEnd != null -> add("截止日期：$effectiveEnd")
                                                }
                                                if (event.customWeeks.isNotEmpty()) {
                                                    add("指定周次：${formatWeeksSummary(event.customWeeks)}")
                                                }
                                            }.joinToString(" • ")
                                            val location = event.location?.takeIf { it.isNotBlank() }
                                            val startClock = managerClockTime(event.startTime)
                                            val endClock = managerClockTime(event.endTime)
                                            val timeText = when {
                                                event.isAllDay -> "全天日程"
                                                event.startSection != null && event.endSection != null ->
                                                    "${ScheduleFormLogic.sectionRangeLabel(event.startSection, event.endSection)} ($startClock ~ $endClock)"
                                                else -> "$startClock ~ $endClock"
                                            }
                                            ManagerCardShell(
                                                accentColor = eventColor,
                                                trailing = {
                                                    ManagerCircleAction(
                                                        icon = Icons.Default.Edit,
                                                        contentDescription = "编辑日程",
                                                        tint = editTint,
                                                        background = editBg,
                                                        onClick = { onEditSchedule(event) }
                                                    )
                                                    ManagerCircleAction(
                                                        icon = Icons.Default.Delete,
                                                        contentDescription = "删除日程",
                                                        tint = deleteTint,
                                                        background = deleteBg,
                                                        onClick = {
                                                            scheduleToDelete = event
                                                            showDeleteScheduleConfirm = true
                                                        }
                                                    )
                                                }
                                            ) {
                                                Row(
                                                    modifier = Modifier.fillMaxWidth(),
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Text(
                                                        text = event.title,
                                                        fontSize = 15.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = palette.textPrimary,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis,
                                                        modifier = Modifier.weight(1f, fill = false)
                                                    )
                                                    ManagerPill(
                                                        text = itemFrequencyLabel(event.frequency),
                                                        background = palette.green.copy(alpha = 0.12f),
                                                        contentColor = palette.green
                                                    )
                                                }
                                                if (!event.description.isNullOrBlank()) {
                                                    Text(
                                                        text = event.description.trim(),
                                                        fontSize = 12.sp,
                                                        color = palette.textSecondary,
                                                        maxLines = 4,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                }
                                                Row(
                                                    modifier = Modifier.fillMaxWidth(),
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                                ) {
                                                    Row(
                                                        modifier = Modifier.weight(1f, fill = false),
                                                        verticalAlignment = Alignment.CenterVertically,
                                                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                                                    ) {
                                                        Icon(
                                                            imageVector = Icons.Outlined.Schedule,
                                                            contentDescription = null,
                                                            tint = palette.textTertiary,
                                                            modifier = Modifier.size(13.dp)
                                                        )
                                                        Text(
                                                            text = timeText,
                                                            fontSize = 11.5.sp,
                                                            fontFamily = FontFamily.Monospace,
                                                            color = palette.textSecondary,
                                                            maxLines = 1,
                                                            overflow = TextOverflow.Ellipsis
                                                        )
                                                    }
                                                    if (location != null) {
                                                        Row(
                                                            verticalAlignment = Alignment.CenterVertically,
                                                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                                                        ) {
                                                            Icon(
                                                                imageVector = Icons.Outlined.LocationOn,
                                                                contentDescription = null,
                                                                tint = palette.textTertiary,
                                                                modifier = Modifier.size(13.dp)
                                                            )
                                                            Text(
                                                                text = location,
                                                                fontSize = 11.5.sp,
                                                                color = palette.textSecondary,
                                                                maxLines = 1,
                                                                overflow = TextOverflow.Ellipsis
                                                            )
                                                        }
                                                    }
                                                }
                                                if (dateText.isNotBlank()) {
                                                    Text(
                                                        text = dateText,
                                                        fontSize = 10.5.sp,
                                                        color = palette.textSecondary.copy(alpha = 0.85f),
                                                        maxLines = 2,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            else -> {
                                if (filteredTasks.isEmpty()) {
                                    Box(modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp)) {
                                    ManagerEmptyState(
                                        icon = Icons.Default.Checklist,
                                        text = if (query.isEmpty()) "当前学期尚未添加任何待办" else "未找到匹配的待办",
                                        actionTitle = if (query.isEmpty()) "立即添加第一个待办" else null,
                                        onAction = if (query.isEmpty()) handleAdd else null
                                    )
                                    }
                                } else {
                                    LazyColumn(
                                        modifier = Modifier.fillMaxWidth(),
                                        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
                                        verticalArrangement = Arrangement.spacedBy(10.dp)
                                    ) {
                                        items(filteredTasks, key = { it.id }) { task ->
                                            val dueDate = task.dueDate?.takeIf { it.isNotBlank() }
                                            ManagerCardShell(
                                                accentColor = if (task.isCompleted) palette.green else palette.textTertiary,
                                                verticalAlignment = Alignment.CenterVertically,
                                                leading = {
                                                    ManagerTaskToggle(
                                                        completed = task.isCompleted,
                                                        onToggle = {
                                                            val updated = task.copy(isCompleted = !task.isCompleted)
                                                            if (onToggleTask != null) onToggleTask(updated) else onEditTask(updated)
                                                        }
                                                    )
                                                },
                                                trailing = {
                                                    ManagerCircleAction(
                                                        icon = Icons.Default.Edit,
                                                        contentDescription = "编辑待办",
                                                        tint = editTint,
                                                        background = editBg,
                                                        onClick = { onEditTask(task) }
                                                    )
                                                    ManagerCircleAction(
                                                        icon = Icons.Default.Delete,
                                                        contentDescription = "删除待办",
                                                        tint = deleteTint,
                                                        background = deleteBg,
                                                        onClick = { taskToDelete = task }
                                                    )
                                                }
                                            ) {
                                                Row(
                                                    modifier = Modifier.fillMaxWidth(),
                                                    verticalAlignment = Alignment.Top,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Text(
                                                        text = task.title,
                                                        fontSize = 14.5.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = if (task.isCompleted) palette.textSecondary else palette.textPrimary,
                                                        textDecoration = if (task.isCompleted) TextDecoration.LineThrough else null,
                                                        maxLines = 2,
                                                        overflow = TextOverflow.Ellipsis,
                                                        modifier = Modifier.weight(1f, fill = false)
                                                    )
                                                    if (!task.courseName.isNullOrBlank()) {
                                                        ManagerPill(
                                                            text = task.courseName.trim(),
                                                            background = palette.textPrimary.copy(alpha = 0.06f),
                                                            contentColor = palette.textSecondary,
                                                            modifier = Modifier.widthIn(max = 240.dp)
                                                        )
                                                    }
                                                }
                                                Row(
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                                ) {
                                                    if (dueDate != null) {
                                                        Row(
                                                            modifier = Modifier.weight(1f, fill = false),
                                                            verticalAlignment = Alignment.CenterVertically,
                                                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                                                        ) {
                                                            Icon(
                                                                imageVector = Icons.Outlined.Schedule,
                                                                contentDescription = null,
                                                                tint = palette.textTertiary,
                                                                modifier = Modifier.size(13.dp)
                                                            )
                                                            Text(
                                                                text = "截止: $dueDate",
                                                                fontSize = 11.sp,
                                                                fontFamily = FontFamily.Monospace,
                                                                color = palette.textSecondary,
                                                                maxLines = 1,
                                                                overflow = TextOverflow.Ellipsis
                                                            )
                                                        }
                                                    }
                                                    Row(
                                                        verticalAlignment = Alignment.CenterVertically,
                                                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                                                    ) {
                                                        Icon(
                                                            imageVector = Icons.Outlined.Timer,
                                                            contentDescription = null,
                                                            tint = palette.textTertiary,
                                                            modifier = Modifier.size(13.dp)
                                                        )
                                                        Text(
                                                            text = "${task.effectiveTargetMinutes} 分钟 (${maxOf(1, (task.effectiveTargetMinutes + 24) / 25)} 番茄)",
                                                            fontSize = 11.sp,
                                                            color = palette.textSecondary,
                                                            maxLines = 1
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showDeleteScheduleConfirm && scheduleToDelete != null) {
        val ev = scheduleToDelete!!
        ManagerDeleteScheduleDialog(
            event = ev,
            onDeleteScope = { scope ->
                onDeleteSchedule(ev, scope)
                showDeleteScheduleConfirm = false
                scheduleToDelete = null
            },
            onDismiss = {
                showDeleteScheduleConfirm = false
                scheduleToDelete = null
            }
        )
    }

    courseToDelete?.let { target ->
        ManagerSimpleDeleteDialog(
            title = "确定要删除这门课程吗？",
            message = "删除后将移除该课程及其所有上课时段。此操作无法撤销。",
            confirmLabel = "删除 ${target.name}",
            onConfirm = {
                onDeleteCourse(target)
                courseToDelete = null
            },
            onDismiss = { courseToDelete = null }
        )
    }

    taskToDelete?.let { target ->
        ManagerSimpleDeleteDialog(
            title = "确定要删除此待办吗？",
            message = "确定要删除待办任务「${target.title}」吗？",
            confirmLabel = "删除待办",
            onConfirm = {
                onDeleteTask(target)
                taskToDelete = null
            },
            onDismiss = { taskToDelete = null }
        )
    }
}
