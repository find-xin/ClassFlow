package org.classflow.ui.study

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.classflow.data.model.Course
import org.classflow.data.model.FocusRecord
import org.classflow.data.model.SectionTime
import org.classflow.data.model.StudyTask
import org.classflow.ui.timetable.ScheduleAddDialog
import org.classflow.ui.timetable.ScheduleFormLogic
import org.classflow.ui.timetable.ScheduleItemMode
import org.classflow.ui.MainActivity
import org.classflow.ui.components.ClassFlowFormDialog
import org.classflow.ui.components.sectionCardSegment
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.components.glassPill
import org.classflow.ui.components.MacPopoverPlacement
import org.classflow.ui.components.rememberMacPopoverPosition
import org.classflow.ui.state.FocusTimerState
import org.classflow.ui.state.FocusTimerSummary
import org.classflow.ui.state.StudyFocusMode
import org.classflow.ui.state.TimerPhase
import org.classflow.ui.state.summary
import org.classflow.ui.theme.ClassFlowTheme
import java.text.SimpleDateFormat
import java.util.*

private val STUDY_QUOTES = listOf(
    "自律给自由，专注致远方。",
    "星光不问赶路人，时光不负有心人。",
    "流水不争先，争的是滔滔不绝。",
    "保持热爱，奔赴山海。",
    "所有努力的痕迹，时间都看得见。"
)

enum class TaskFilter(val label: String) {
    IN_PROGRESS("进行中"),
    ALL("全部"),
    COMPLETED("已完成")
}

// -------------------------------------------------------------
// Shared macOS-aligned surface tokens for the Study screen
// -------------------------------------------------------------
@Composable
internal fun studyCardFill(): Color {
    val palette = ClassFlowTheme.colors
    return if (palette.isDark) Color(0xFF1E1E1E).copy(alpha = 0.84f) else Color.White.copy(alpha = 0.84f)
}

@Composable
internal fun studyCardBorder(): BorderStroke = BorderStroke(
    0.6.dp,
    MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
)

@Composable
private fun studyInnerRowFill(): Color {
    val isDark = ClassFlowTheme.colors.isDark
    return if (isDark) Color(0xFF1E1E1E).copy(alpha = 0.56f) else Color.White.copy(alpha = 0.56f)
}

@Composable
private fun studyInnerRowBorder(): BorderStroke = BorderStroke(
    0.6.dp,
    MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f)
)

@Composable
internal fun studyAccent(): Color = ClassFlowTheme.colors.accent

private fun formatCompactDuration(totalSeconds: Int): String {
    val clamped = totalSeconds.coerceAtLeast(0)
    val hours = clamped / 3600
    val mins = (clamped % 3600) / 60
    val secs = clamped % 60
    return when {
        hours > 0 -> if (mins > 0) "${hours}小时${mins}分" else "${hours}小时"
        mins > 0 -> if (secs > 0 && mins < 10) "${mins}分${secs}秒" else "${mins}分钟"
        else -> "${secs}秒"
    }
}

private fun formatClockDuration(totalSeconds: Int): String {
    val clamped = totalSeconds.coerceAtLeast(0)
    val hours = clamped / 3600
    val mins = (clamped % 3600) / 60
    val secs = clamped % 60
    return if (hours > 0) {
        String.format(Locale.US, "%d:%02d:%02d", hours, mins, secs)
    } else {
        String.format(Locale.US, "%02d:%02d", mins, secs)
    }
}

internal fun resolveCustomFocusTarget(
    tasks: List<StudyTask>,
    rawTitle: String,
    semesterId: String?,
    now: Long = System.currentTimeMillis()
): Pair<StudyTask, Boolean>? {
    val title = rawTitle.trim()
    if (title.isEmpty()) return null
    val existing = tasks.firstOrNull { !it.isCompleted && it.title == title }
    if (existing != null) return existing to false
    return StudyTask(
        title = title,
        semesterId = semesterId,
        estimatedPomodoros = 2,
        createdAt = now,
        updatedAt = now
    ) to true
}

private fun formatRecordTimeLabel(raw: String): String {
    val trimmed = raw.trim()
    val match = Regex("""(\d{1,2}:\d{2})""").findAll(trimmed).lastOrNull()
    return match?.groupValues?.get(1) ?: trimmed
}

@Composable
internal fun StudySegmentedControl(
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    compact: Boolean = false
) {
    val isDark = ClassFlowTheme.colors.isDark
    val trackColor = if (isDark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.05f)
    val selectedFill = if (isDark) Color.White.copy(alpha = 0.16f) else Color.White
    val outerShape = RoundedCornerShape(8.dp)
    val innerShape = RoundedCornerShape(6.dp)
    Box(
        modifier = modifier.height(48.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(32.dp)
                .clip(outerShape)
                .background(trackColor, outerShape)
                .padding(2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            options.forEachIndexed { index, _ ->
                val selected = index == selectedIndex
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(innerShape)
                        .background(if (selected) selectedFill else Color.Transparent, innerShape)
                )
            }
        }
        Row(
            modifier = Modifier.matchParentSize(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            options.forEachIndexed { index, label ->
                val selected = index == selectedIndex
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(innerShape)
                        .clickable { onSelect(index) },
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = label,
                        fontSize = if (compact) 11.5.sp else 11.5.sp,
                        fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                        color = if (selected) {
                            MaterialTheme.colorScheme.onSurface
                        } else {
                            MaterialTheme.colorScheme.onSurfaceVariant
                        },
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}

@Composable
fun StudyScreen(
    isWallpaperDark: Boolean = false,
    initialTaskTitle: String? = null,
    initialCourseName: String? = null,
    autoStart: Boolean = false,
    selectedSubTab: Int = 0,
    onSelectSubTab: (Int) -> Unit = {},
    onFocusConsumed: () -> Unit = {},
    timerState: FocusTimerState = FocusTimerState(),
    onToggleTimer: () -> Unit = {},
    onSetFocusMode: (StudyFocusMode) -> Unit = {},
    onSetDuration: (Int) -> Unit = {},
    onSettleTimer: () -> Unit = {},
    onResetTimer: () -> Unit = {},
    onSelectActiveTask: (String?) -> Unit = {},
    onStartFocusForTask: (String) -> Unit = {},
    onAutoStartFocus: (String, String?) -> Unit = { _, _ -> },
    tasks: List<StudyTask>? = null,
    onAddTask: ((StudyTask) -> Unit)? = null,
    onToggleTask: ((StudyTask) -> Unit)? = null,
    onDeleteTask: ((StudyTask) -> Unit)? = null,
    onEditTask: ((StudyTask) -> Unit)? = null,
    focusRecords: MutableList<FocusRecord>? = null,
    dailyMinutesMap: MutableMap<String, Int>? = null,
    semesterId: String? = null,
    semesterCourses: List<Course> = emptyList(),
    availableSections: List<SectionTime> = emptyList(),
    totalWeeks: Int = 20,
    onClearFocusHistory: (() -> Unit)? = null,
    timerStateProvider: (() -> FocusTimerState)? = null
) {
    // Focus engine state lives in ClassFlowViewModel so tab switches, rotation and
    // process recreation preserve the running session. Reading the full 1 Hz state only
    // inside FocusArenaCard / notification leaf avoids recomposing tasks, records and charts.
    val readTimerState: () -> FocusTimerState = timerStateProvider ?: { timerState }
    val timerSummary by remember(readTimerState) {
        derivedStateOf { readTimerState().summary() }
    }
    val timerPhase = timerSummary.phase
    val isRunning = timerSummary.isRunning
    val activeTaskId = timerSummary.activeTaskId

    var taskFilter by rememberSaveable { mutableStateOf(TaskFilter.IN_PROGRESS) }
    var showCreateTaskDialog by rememberSaveable { mutableStateOf(false) }
    var showGoalDropdown by rememberSaveable { mutableStateOf(false) }
    var showCustomTargetDialog by rememberSaveable { mutableStateOf(false) }
    var customTargetTitle by rememberSaveable { mutableStateOf("") }
    var goalPillRect by remember { mutableStateOf<Rect?>(null) }
    var pendingDeleteTask by remember { mutableStateOf<StudyTask?>(null) }
    var showClearHistoryConfirm by remember { mutableStateOf(false) }
    // Tasks list (uses hoisted tasks if provided, otherwise a local editable list)
    val localTasks = remember {
        mutableStateListOf<StudyTask>()
    }
    val effectiveTasks = tasks ?: localTasks

    val submitCustomTarget: () -> Unit = {
        val resolved = resolveCustomFocusTarget(
            tasks = effectiveTasks,
            rawTitle = customTargetTitle,
            semesterId = semesterId
        )
        if (resolved != null) {
            val (task, created) = resolved
            if (created) {
                onAddTask?.invoke(task) ?: localTasks.add(0, task)
            }
            onSelectActiveTask(task.id)
        }
        showCustomTargetDialog = false
        customTargetTitle = ""
    }

    // Auto-start focus linkage from Agenda or Course click
    LaunchedEffect(autoStart, initialTaskTitle) {
        if (autoStart && !initialTaskTitle.isNullOrBlank()) {
            onAutoStartFocus(initialTaskTitle, initialCourseName)
            onFocusConsumed()
        }
    }

    val activeTask = remember(effectiveTasks, activeTaskId) {
        effectiveTasks.firstOrNull { it.id == activeTaskId }
    }

    // Recent Focus Sessions Log (no synthetic demo data when history is empty)
    val fallbackFocusRecords = remember {
        mutableStateListOf<FocusRecord>()
    }
    val actualFocusRecords: MutableList<FocusRecord> = focusRecords ?: fallbackFocusRecords

    // Daily focus minutes history for heatmap & analytics
    val fallbackDailyMinutesMap = remember {
        mutableStateMapOf<String, Int>()
    }
    val actualDailyMinutesMap: MutableMap<String, Int> = dailyMinutesMap ?: fallbackDailyMinutesMap

    val quote = STUDY_QUOTES.first()
    val compactLayout = LocalAdaptiveLayout.current.isCompact
    val pageHorizontalPadding = if (compactLayout) 16.dp else 24.dp
    val sectionInnerPadding = if (compactLayout) 12.dp else 18.dp

    Column(modifier = Modifier.fillMaxSize()) {
        // 1. Left-aligned sub-tab segmented switch matching macOS StudyFocusView (56dp bar)
        val chromeDark = isWallpaperDark
        val segmentTrackColor = if (chromeDark) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.06f)
        val segmentSelectedFill = if (chromeDark) Color.White.copy(alpha = 0.20f) else Color.White
        val segmentSelectedText = if (chromeDark) Color.White else Color(0xFF1D1D1F)
        val segmentIdleText = if (chromeDark) Color.White.copy(alpha = 0.78f) else Color(0xFF6E6E73)
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(if (compactLayout) 52.dp else 56.dp)
                .padding(horizontal = pageHorizontalPadding),
            contentAlignment = if (compactLayout) Alignment.Center else Alignment.CenterStart
        ) {
            val selectorShape = RoundedCornerShape(8.dp)
            val selectorModifier = if (compactLayout) {
                Modifier.widthIn(min = 244.dp, max = 276.dp)
            } else {
                Modifier.widthIn(min = 240.dp, max = 320.dp)
            }
            Box(modifier = selectorModifier.height(if (compactLayout) 44.dp else 48.dp)) {
                Row(
                    modifier = Modifier
                        .align(Alignment.Center)
                        .fillMaxWidth()
                        .height(if (compactLayout) 38.dp else 40.dp)
                        .clip(selectorShape)
                        .background(segmentTrackColor, selectorShape)
                        .padding(2.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    val tabLabels = listOf("专注时钟", "统计与热力图")
                    tabLabels.forEachIndexed { index, label ->
                        val selected = selectedSubTab == index
                        val itemShape = RoundedCornerShape(6.dp)
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
                                .clip(itemShape)
                                .background(if (selected) segmentSelectedFill else Color.Transparent, itemShape),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = label,
                                fontSize = 13.sp,
                                fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                                color = if (selected) segmentSelectedText else segmentIdleText,
                                maxLines = 1
                            )
                        }
                    }
                }
                Row(modifier = Modifier.matchParentSize()) {
                    listOf("专注时钟", "统计与热力图").forEachIndexed { index, _ ->
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
                                .clip(selectorShape)
                                .clickable { onSelectSubTab(index) }
                        )
                    }
                }
            }
        }

        // 2. Single-column full-width scroll: Focus → Tasks → Recent records
        val floatingCapsuleNavigation = LocalAdaptiveLayout.current.usesFloatingCapsule
        val focusCard: @Composable () -> Unit = {
            FocusArenaCard(
                timerStateProvider = readTimerState,
                timerSummary = timerSummary,
                activeTask = activeTask,
                quote = quote,
                onModeChange = { mode -> onSetFocusMode(mode) },
                onOpenGoalSelector = { showGoalDropdown = true },
                onGoalBoundsChanged = { goalPillRect = it },
                onDurationSelect = { mins -> onSetDuration(mins) },
                onToggleRunning = { onToggleTimer() },
                onHarvest = { onSettleTimer() },
                onReset = { onResetTimer() }
            )
        }
        val filteredTasks = remember(effectiveTasks, taskFilter) {
            when (taskFilter) {
                TaskFilter.IN_PROGRESS -> effectiveTasks.filter { !it.isCompleted }
                TaskFilter.ALL -> effectiveTasks
                TaskFilter.COMPLETED -> effectiveTasks.filter { it.isCompleted }
            }
        }
        val recordsCard: @Composable () -> Unit = {
            if (actualFocusRecords.isNotEmpty()) {
                RecentFocusRecordsCard(
                    records = actualFocusRecords,
                    onClearRecords = { showClearHistoryConfirm = true }
                )
            }
        }
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(horizontal = pageHorizontalPadding),
            contentPadding = PaddingValues(
                top = 4.dp,
                bottom = if (floatingCapsuleNavigation) 96.dp else 12.dp
            )
        ) {
            if (selectedSubTab == 0) {
                item(key = "focus") { focusCard() }
                if (filteredTasks.isEmpty()) {
                    item(key = "task_card") {
                        Box(modifier = Modifier.padding(top = if (compactLayout) 12.dp else 20.dp)) {
                            FocusTaskListCard(
                                tasks = effectiveTasks,
                                taskFilter = taskFilter,
                                activeTaskId = activeTaskId,
                                isRunning = isRunning,
                                onFilterChange = { taskFilter = it },
                                onNewTaskClick = { showCreateTaskDialog = true },
                                onToggleTask = { task ->
                                    val updated = task.copy(isCompleted = !task.isCompleted)
                                    onToggleTask?.invoke(updated) ?: run {
                                        localTasks.indexOfFirst { it.id == task.id }.takeIf { it >= 0 }?.let { localTasks[it] = updated }
                                    }
                                },
                                sessionActive = timerPhase != TimerPhase.IDLE || isRunning,
                                onEditTask = { task -> onEditTask?.invoke(task) },
                                onStartTask = { task ->
                                    val sessionActiveHere = task.id == activeTaskId &&
                                        (timerPhase != TimerPhase.IDLE || isRunning)
                                    if (sessionActiveHere) onToggleTimer() else onStartFocusForTask(task.id)
                                },
                                onDeleteTask = { task -> pendingDeleteTask = task }
                            )
                        }
                    }
                } else {
                    item(key = "task_header") {
                        val fill = studyCardFill()
                        val border = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
                        FocusTaskListHeader(
                            taskFilter = taskFilter,
                            onFilterChange = { taskFilter = it },
                            onNewTaskClick = { showCreateTaskDialog = true },
                            modifier = Modifier
                                .padding(top = if (compactLayout) 12.dp else 20.dp)
                                .fillMaxWidth()
                                .sectionCardSegment(isFirst = true, isLast = false, fill = fill, border = border)
                                .padding(
                                    start = sectionInnerPadding,
                                    end = sectionInnerPadding,
                                    top = if (compactLayout) 10.dp else sectionInnerPadding,
                                    bottom = if (compactLayout) 4.dp else 12.dp
                                )
                        )
                    }
                    itemsIndexed(filteredTasks, key = { _, task -> task.id }) { index, task ->
                        val last = index == filteredTasks.lastIndex
                        val fill = studyCardFill()
                        val border = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .sectionCardSegment(isFirst = false, isLast = last, fill = fill, border = border)
                                .padding(
                                    start = sectionInnerPadding,
                                    end = sectionInnerPadding,
                                    bottom = if (last) sectionInnerPadding else if (compactLayout) 0.dp else 10.dp
                                )
                        ) {
                            androidx.compose.foundation.layout.Column {
                                StudyTaskRowItem(
                                    task = task,
                                    activeTaskId = activeTaskId,
                                    isRunning = isRunning,
                                    sessionActive = timerPhase != TimerPhase.IDLE || isRunning,
                                    onToggleTask = { t ->
                                        val updated = t.copy(isCompleted = !t.isCompleted)
                                        onToggleTask?.invoke(updated) ?: run {
                                            localTasks.indexOfFirst { it.id == t.id }.takeIf { it >= 0 }?.let { localTasks[it] = updated }
                                        }
                                    },
                                    onStartTask = { t ->
                                        val sessionActiveHere = t.id == activeTaskId &&
                                            (timerPhase != TimerPhase.IDLE || isRunning)
                                        if (sessionActiveHere) onToggleTimer() else onStartFocusForTask(t.id)
                                    },
                                    onDeleteTask = { t -> pendingDeleteTask = t },
                                    onEditTask = { t -> onEditTask?.invoke(t) }
                                )
                                if (!last && compactLayout) {
                                    HorizontalDivider(
                                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.07f),
                                        thickness = 0.5.dp,
                                        modifier = Modifier.padding(horizontal = 4.dp)
                                    )
                                }
                            }
                        }
                    }
                }
                if (actualFocusRecords.isNotEmpty()) {
                    item(key = "records") {
                        Box(modifier = Modifier.padding(top = if (compactLayout) 12.dp else 20.dp)) { recordsCard() }
                    }
                }
            } else {
                item(key = "statistics") {
                    PomodoroStatisticsCard(
                        dailyMinutesMap = actualDailyMinutesMap,
                        tasks = effectiveTasks,
                        focusRecords = actualFocusRecords
                    )
                }
            }
        }
    }

    // Goal Selector anchored menu (macOS StudyFocusView Menu parity)
    if (showGoalDropdown) {
        val goalAccent = MaterialTheme.colorScheme.primary
        val goalOnSurface = MaterialTheme.colorScheme.onSurface
        val goalSecondary = MaterialTheme.colorScheme.onSurfaceVariant
        val goalPosition = rememberMacPopoverPosition(
            placement = MacPopoverPlacement.BELOW_RECT_LEFT,
            marginDp = 12.dp,
            gapDp = 6.dp,
            anchorRect = goalPillRect
        )
        Popup(
            popupPositionProvider = goalPosition,
            onDismissRequest = { showGoalDropdown = false },
            properties = PopupProperties(
                focusable = true,
                dismissOnBackPress = true,
                dismissOnClickOutside = true
            )
        ) {
            Box(modifier = Modifier.padding(10.dp)) {
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = frostPopoverColor(ClassFlowTheme.colors.isDark),
                    border = BorderStroke(0.5.dp, frostPopoverBorder(ClassFlowTheme.colors.isDark)),
                    shadowElevation = 14.dp,
                    modifier = Modifier.width(250.dp)
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 6.dp)
                    ) {
                        val freeSelected = activeTaskId == null
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    onSelectActiveTask(null)
                                    showGoalDropdown = false
                                }
                                .padding(horizontal = 12.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Text(
                                text = "自由专注 (不绑定任务)",
                                fontSize = 13.sp,
                                fontWeight = if (freeSelected) FontWeight.SemiBold else FontWeight.Normal,
                                color = if (freeSelected) goalAccent else goalOnSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f)
                            )
                            if (freeSelected) {
                                Icon(
                                    Icons.Default.Check,
                                    contentDescription = null,
                                    tint = goalAccent,
                                    modifier = Modifier.size(14.dp)
                                )
                            }
                        }
                        HorizontalDivider(
                            color = goalOnSurface.copy(alpha = 0.08f),
                            modifier = Modifier.padding(vertical = 2.dp)
                        )
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    showGoalDropdown = false
                                    customTargetTitle = ""
                                    showCustomTargetDialog = true
                                }
                                .padding(horizontal = 12.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Text(
                                text = "自定义目标…",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                color = goalOnSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f)
                            )
                            Icon(
                                Icons.Default.Edit,
                                contentDescription = null,
                                tint = goalSecondary,
                                modifier = Modifier.size(14.dp)
                            )
                        }
                        HorizontalDivider(
                            color = goalOnSurface.copy(alpha = 0.08f),
                            modifier = Modifier.padding(vertical = 2.dp)
                        )
                        LazyColumn(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(max = 280.dp)
                        ) {
                            items(effectiveTasks.filter { !it.isCompleted }, key = { it.id }) { task ->
                                val isSelected = (task.id == activeTaskId)
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable {
                                            onSelectActiveTask(task.id)
                                            showGoalDropdown = false
                                        }
                                        .heightIn(min = 48.dp)
                                        .padding(horizontal = 12.dp, vertical = 10.dp),
                                    verticalArrangement = Arrangement.spacedBy(1.dp)
                                ) {
                                    Text(
                                        text = task.title,
                                        fontSize = 13.sp,
                                        fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                                        color = if (isSelected) goalAccent else goalOnSurface,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    task.courseName?.takeIf { it.isNotBlank() }?.let {
                                        Text(
                                            text = it,
                                            fontSize = 11.sp,
                                            color = goalSecondary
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

    if (showCustomTargetDialog) {
        val focusManager = LocalFocusManager.current
        val targetFocusRequester = remember { FocusRequester() }
        val inputBg = if (ClassFlowTheme.colors.isDark) {
            Color.White.copy(alpha = 0.08f)
        } else {
            Color(0xFFF2F2F7)
        }
        ClassFlowFormDialog(
            title = "自定义专注目标",
            onDismiss = { showCustomTargetDialog = false },
            confirmText = "确定",
            confirmEnabled = customTargetTitle.trim().isNotEmpty(),
            maxWidth = 360.dp,
            onConfirm = submitCustomTarget
        ) {
            Text(
                text = "输入目标名称；确认后会设为番茄钟 / 正向计时的当前目标，并保存为待办。",
                fontSize = 12.5.sp,
                lineHeight = 18.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(40.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(inputBg)
                    .border(
                        0.6.dp,
                        MaterialTheme.colorScheme.onSurface.copy(alpha = 0.14f),
                        RoundedCornerShape(8.dp)
                    )
                    .padding(horizontal = 10.dp),
                contentAlignment = Alignment.CenterStart
            ) {
                if (customTargetTitle.isEmpty()) {
                    Text(
                        text = "例如：高数复习、背单词",
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.6f)
                    )
                }
                BasicTextField(
                    value = customTargetTitle,
                    onValueChange = { customTargetTitle = it.take(80) },
                    singleLine = true,
                    textStyle = TextStyle(
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurface
                    ),
                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = {
                        if (customTargetTitle.trim().isNotEmpty()) submitCustomTarget()
                        focusManager.clearFocus()
                    }),
                    modifier = Modifier
                        .fillMaxWidth()
                        .focusRequester(targetFocusRequester)
                )
            }
            LaunchedEffect(Unit) { targetFocusRequester.requestFocus() }
        }
    }

    pendingDeleteTask?.let { target ->
        org.classflow.ui.components.ClassFlowConfirmDialog(
            title = "删除待办",
            message = "确定删除待办「${target.title}」吗？",
            confirmText = "删除",
            destructive = true,
            onConfirm = {
                pendingDeleteTask = null
                onDeleteTask?.invoke(target) ?: run {
                    localTasks.removeAll { it.id == target.id }
                }
                if (activeTaskId == target.id) onSelectActiveTask(null)
            },
            onDismiss = { pendingDeleteTask = null }
        )
    }

    if (showClearHistoryConfirm) {
        org.classflow.ui.components.ClassFlowConfirmDialog(
            title = "清空专注历史",
            message = "将清空全部 ${actualFocusRecords.size} 条专注记录并同步至云端，此操作无法撤销。",
            confirmText = "确认清空",
            destructive = true,
            onConfirm = {
                showClearHistoryConfirm = false
                onClearFocusHistory?.invoke() ?: run {
                    actualFocusRecords.clear()
                    actualDailyMinutesMap.clear()
                }
            },
            onDismiss = { showClearHistoryConfirm = false }
        )
    }

    // Create Task Dialog (shared macOS ScheduleTaskFormView parity, 480×560)
    if (showCreateTaskDialog) {
        ScheduleAddDialog(
            initialMode = ScheduleItemMode.TASK,
            isPomodoroCreateSheet = true,
            maxWeeks = maxOf(1, totalWeeks),
            availableSections = availableSections,
            courses = semesterCourses,
            semesterId = semesterId,
            isDark = ClassFlowTheme.colors.isDark,
            onDismiss = { showCreateTaskDialog = false },
            onSaveSchedule = {},
            onSaveTask = { created ->
                val stored = created.copy(semesterId = semesterId)
                onAddTask?.invoke(stored) ?: localTasks.add(0, stored)
                onSelectActiveTask(stored.id)
                showCreateTaskDialog = false
            }
        )
    }
}

// -------------------------------------------------------------
// Focus Arena Card (Radial Clock, Presets, Actions)
// -------------------------------------------------------------
@Composable
private fun FocusArenaCard(
    timerStateProvider: () -> FocusTimerState,
    timerSummary: FocusTimerSummary,
    activeTask: StudyTask?,
    quote: String,
    onModeChange: (StudyFocusMode) -> Unit,
    onOpenGoalSelector: () -> Unit,
    onGoalBoundsChanged: (Rect) -> Unit = {},
    onDurationSelect: (Int) -> Unit,
    onToggleRunning: () -> Unit,
    onHarvest: () -> Unit,
    onReset: () -> Unit
) {
    // Low-frequency summary only; the 1 Hz read lives in FocusClockLeaf (macOS FocusLiveClockView).
    val focusMode = timerSummary.mode
    val timerPhase = timerSummary.phase
    val isRunning = timerSummary.isRunning
    val focusDurationMinutes = timerSummary.durationMinutes
    val palette = ClassFlowTheme.colors
    val isDark = palette.isDark
    val accent = palette.accent
    val compact = LocalAdaptiveLayout.current.isCompact
    val hairline = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val onSurface = MaterialTheme.colorScheme.onSurface
    val modeTrackFill = if (isDark) Color.White.copy(alpha = 0.07f) else Color.White.copy(alpha = 0.60f)
    val goalMaxWidth = when {
        compact -> 110.dp
        LocalAdaptiveLayout.current.isExpanded -> 260.dp
        else -> 170.dp
    }
    val isBreakPhase = timerPhase == TimerPhase.SHORT_BREAK || timerPhase == TimerPhase.LONG_BREAK
    val isPausedPhase = timerPhase == TimerPhase.PAUSED
    val sessionActive = timerPhase != TimerPhase.IDLE || isRunning
    val phaseBadgeColor = when (timerPhase) {
        TimerPhase.FOCUSING -> accent
        TimerPhase.PAUSED -> Color(0xFFFF9F0A)
        TimerPhase.SHORT_BREAK -> if (isRunning) Color(0xFF56A3A6) else Color(0xFFFF9F0A)
        TimerPhase.LONG_BREAK -> if (isRunning) Color(0xFF8E7DBE) else Color(0xFFFF9F0A)
        TimerPhase.IDLE -> secondary
    }
    val phaseBadgeText = when {
        isBreakPhase && !isRunning -> "已暂停"
        else -> timerPhase.label
    }

    Surface(
        shape = RoundedCornerShape(16.dp),
        color = studyCardFill(),
        border = studyCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(if (compact) 14.dp else 22.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 18.dp)
        ) {
            // 1. Arena Top Controls (mode switch, goal pill, phase badge)
            val narrowHeader = compact || androidx.compose.ui.platform.LocalDensity.current.fontScale > 1.2f
            if (narrowHeader) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        FocusModeSwitcher(
                            focusMode = focusMode,
                            sessionActive = sessionActive,
                            compact = true,
                            accent = accent,
                            onSurface = onSurface,
                            modeTrackFill = modeTrackFill,
                            onModeChange = onModeChange
                        )
                        Spacer(Modifier.weight(1f))
                        FocusPhaseBadge(phaseBadgeText, phaseBadgeColor, compact = true)
                    }
                    Box(
                        modifier = Modifier.fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        FocusGoalPill(
                            modifier = Modifier.widthIn(max = 290.dp),
                            activeTask = activeTask,
                            compact = true,
                            accent = accent,
                            isDark = isDark,
                            onSurface = onSurface,
                            secondary = secondary,
                            sessionActive = sessionActive,
                            onGoalBoundsChanged = onGoalBoundsChanged,
                            onOpenGoalSelector = onOpenGoalSelector
                        )
                    }
                }
            } else {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    FocusModeSwitcher(
                        focusMode = focusMode,
                        sessionActive = sessionActive,
                        compact = false,
                        accent = accent,
                        onSurface = onSurface,
                        modeTrackFill = modeTrackFill,
                        onModeChange = onModeChange
                    )
                    Spacer(Modifier.weight(1f))
                    FocusGoalPill(
                        modifier = Modifier.widthIn(max = goalMaxWidth),
                        activeTask = activeTask,
                        compact = false,
                        accent = accent,
                        isDark = isDark,
                        onSurface = onSurface,
                        secondary = secondary,
                        sessionActive = sessionActive,
                        onGoalBoundsChanged = onGoalBoundsChanged,
                        onOpenGoalSelector = onOpenGoalSelector
                    )
                    FocusPhaseBadge(phaseBadgeText, phaseBadgeColor, compact = false)
                }
            }

            // 2. Radial Clock + Progress Detail (1 Hz leaf matching macOS FocusLiveClockView)
            FocusClockLeaf(
                timerStateProvider = timerStateProvider,
                activeTask = activeTask
            )

            // 3. Duration Presets Bar (Pills + inline custom input matching macOS)
            if (focusMode == StudyFocusMode.POMODORO && timerPhase == TimerPhase.IDLE && !isRunning) {
                val focusManager = LocalFocusManager.current
                var customInput by remember(focusDurationMinutes) { mutableStateOf(focusDurationMinutes.toString()) }
                val applyCustomDuration = {
                    val parsed = customInput.toIntOrNull()
                    if (parsed != null) {
                        val clamped = parsed.coerceIn(1, 360)
                        if (clamped != focusDurationMinutes) onDurationSelect(clamped)
                        customInput = clamped.toString()
                    } else {
                        customInput = focusDurationMinutes.toString()
                    }
                }
                Row(
                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    listOf(15, 25, 45, 60).forEach { mins ->
                        val isSelected = (focusDurationMinutes == mins)
                        Box(
                            modifier = Modifier
                                .heightIn(min = 40.dp)
                                .clip(CircleShape)
                                .clickable { onDurationSelect(mins) },
                            contentAlignment = Alignment.Center
                        ) {
                            Box(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(
                                        if (isSelected) accent.copy(alpha = 0.16f) else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f),
                                        CircleShape
                                    )
                                    .padding(horizontal = 12.dp, vertical = 7.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "${mins}m",
                                    fontSize = 12.5.sp,
                                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isSelected) accent else onSurface.copy(alpha = 0.86f),
                                    maxLines = 1
                                )
                            }
                        }
                    }

                    // Inline custom duration input: rounded field with trailing "m"
                    val customShape = RoundedCornerShape(8.dp)
                    Row(
                        modifier = Modifier
                            .height(40.dp)
                            .clip(customShape)
                            .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f), customShape)
                            .border(
                                0.6.dp,
                                MaterialTheme.colorScheme.onSurface.copy(alpha = 0.10f),
                                customShape
                            ),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.Center
                    ) {
                        BasicTextField(
                            value = customInput,
                            onValueChange = { raw ->
                                customInput = raw.filter { it.isDigit() }.take(3)
                            },
                            singleLine = true,
                            textStyle = TextStyle(
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                fontFamily = FontFamily.Monospace,
                                color = onSurface,
                                textAlign = TextAlign.Center
                            ),
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            keyboardActions = KeyboardActions(onDone = {
                                applyCustomDuration()
                                focusManager.clearFocus()
                            }),
                            modifier = Modifier
                                .width(38.dp)
                                .height(40.dp)
                                .onFocusChanged { state ->
                                    if (!state.isFocused) applyCustomDuration()
                                },
                            decorationBox = { innerTextField ->
                                Box(
                                    contentAlignment = Alignment.Center,
                                    modifier = Modifier.fillMaxSize()
                                ) {
                                    innerTextField()
                                }
                            }
                        )
                        Text(
                            text = "m",
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.Medium,
                            color = secondary,
                            modifier = Modifier.padding(end = 8.dp)
                        )
                    }
                }
            }

            // Slogan (desktop/tablet only; keeps the compact phone arena focused)
            if (!compact) {
                Text(
                    text = quote,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    fontFamily = FontFamily.Serif,
                    color = secondary.copy(alpha = 0.85f),
                    modifier = Modifier.padding(vertical = 2.dp)
                )
            }

            // 4. Action Buttons (gradient primary CTA + settlement / reset)
            Row(
                horizontalArrangement = Arrangement.spacedBy(if (compact) 12.dp else 16.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                // Start / Pause Primary Button
                Box(
                    modifier = Modifier
                        .shadow(6.dp, CircleShape)
                        .clip(CircleShape)
                        .background(
                            Brush.horizontalGradient(
                                colors = listOf(accent, accent.copy(alpha = 0.85f))
                            ),
                            CircleShape
                        )
                        .clickable { onToggleRunning() }
                        .heightIn(min = 48.dp)
                        .padding(horizontal = if (compact) 26.dp else 32.dp, vertical = if (compact) 10.dp else 12.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        val primaryLabel = when {
                            isBreakPhase -> if (isRunning) "暂停休息" else "继续休息"
                            isPausedPhase -> "继续专注"
                            isRunning -> "暂停专注"
                            else -> "开始专注"
                        }
                        Icon(
                            imageVector = if (isRunning) Icons.Default.Pause else Icons.Default.PlayArrow,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(14.dp)
                        )
                        Text(
                            text = primaryLabel,
                            fontSize = if (compact) 14.5.sp else 15.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                            maxLines = 1
                        )
                    }
                }

                // Break skip pill (replaces harvest/reset during breaks)
                if (isBreakPhase) {
                    Box(
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .clip(CircleShape)
                            .glassPill(CircleShape, isDark)
                            .clickable { onReset() }
                            .padding(horizontal = 16.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp)
                        ) {
                            Icon(
                                Icons.Default.SkipNext,
                                contentDescription = null,
                                tint = onSurface,
                                modifier = Modifier.size(14.dp)
                            )
                            Text(
                                text = "跳过休息",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = onSurface,
                                maxLines = 1
                            )
                        }
                    }
                } else if (isRunning || isPausedPhase) {
                    Box(
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .clip(CircleShape)
                            .glassPill(CircleShape, isDark)
                            .clickable { onHarvest() }
                            .padding(horizontal = 16.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp)
                        ) {
                            Icon(
                                Icons.Default.CheckCircle,
                                contentDescription = null,
                                tint = onSurface,
                                modifier = Modifier.size(14.dp)
                            )
                            Text(
                                text = "结算",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = onSurface,
                                maxLines = 1
                            )
                        }
                    }

                    // Reset Circle
                    Box(
                        modifier = Modifier
                            .size(48.dp)
                            .clip(CircleShape)
                            .glassPill(CircleShape, isDark)
                            .clickable { onReset() },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            Icons.Default.Refresh,
                            contentDescription = "重置",
                            tint = secondary,
                            modifier = Modifier.size(15.dp)
                        )
                    }
                }
            }
        }
    }
}

// -------------------------------------------------------------
// Focus Arena Top Controls (shared between wide and stacked headers)
// -------------------------------------------------------------
@Composable
private fun FocusModeSwitcher(
    focusMode: StudyFocusMode,
    sessionActive: Boolean,
    compact: Boolean,
    accent: Color,
    onSurface: Color,
    modeTrackFill: Color,
    onModeChange: (StudyFocusMode) -> Unit
) {
    Row(
        modifier = Modifier
            .clip(CircleShape)
            .background(modeTrackFill, CircleShape)
            .padding(3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        StudyFocusMode.values().forEach { mode ->
            val isSelected = (focusMode == mode)
            Row(
                modifier = Modifier
                    .alpha(if (sessionActive) 0.55f else 1f)
                    .clip(CircleShape)
                    .background(if (isSelected) accent.copy(alpha = 0.16f) else Color.Transparent, CircleShape)
                    .clickable(enabled = !sessionActive) { onModeChange(mode) }
                    .padding(horizontal = if (compact) 9.dp else 12.dp, vertical = if (compact) 8.dp else 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Icon(
                    imageVector = if (mode == StudyFocusMode.POMODORO) Icons.Outlined.Timer else Icons.Outlined.Timelapse,
                    contentDescription = null,
                    tint = if (isSelected) accent else onSurface.copy(alpha = 0.82f),
                    modifier = Modifier.size(11.dp)
                )
                Text(
                    text = mode.label,
                    fontSize = 12.5.sp,
                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                    color = if (isSelected) accent else onSurface.copy(alpha = 0.86f),
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
private fun FocusGoalPill(
    modifier: Modifier,
    activeTask: StudyTask?,
    compact: Boolean,
    accent: Color,
    isDark: Boolean,
    onSurface: Color,
    secondary: Color,
    sessionActive: Boolean,
    onGoalBoundsChanged: (Rect) -> Unit,
    onOpenGoalSelector: () -> Unit
) {
    Row(
        modifier = modifier
            .alpha(if (sessionActive) 0.55f else 1f)
            .clip(CircleShape)
            .background(
                if (isDark) Color.White.copy(alpha = 0.06f) else Color(0xFFF2F2F7).copy(alpha = 0.70f),
                CircleShape
            )
            .onGloballyPositioned { onGoalBoundsChanged(it.boundsInRoot()) }
            .clickable(enabled = !sessionActive) { onOpenGoalSelector() }
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Icon(
            Icons.Outlined.TrackChanges,
            contentDescription = null,
            tint = accent,
            modifier = Modifier.size(12.dp)
        )
        if (activeTask != null) {
            Text(
                text = "目标：${activeTask.title}",
                fontSize = 12.5.sp,
                fontWeight = FontWeight.SemiBold,
                color = onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false)
            )
            if (!compact) {
                activeTask.courseName?.takeIf { it.isNotBlank() }?.let { cName ->
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(accent.copy(alpha = 0.12f), CircleShape)
                            .padding(horizontal = 5.dp, vertical = 1.5.dp)
                    ) {
                        Text(
                            text = cName,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = accent,
                            maxLines = 1
                        )
                    }
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Icon(
                        Icons.Default.Schedule,
                        contentDescription = null,
                        tint = secondary,
                        modifier = Modifier.size(10.dp)
                    )
                    Text(
                        text = "${activeTask.completedMinutes}/${activeTask.effectiveTargetMinutes}m",
                        fontSize = 11.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Medium,
                        color = secondary,
                        maxLines = 1
                    )
                }
            }
        } else {
            Text(
                text = "点击关联目标待办...",
                fontSize = 12.5.sp,
                fontWeight = FontWeight.Medium,
                color = secondary.copy(alpha = 0.85f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Icon(
            Icons.Default.KeyboardArrowDown,
            contentDescription = null,
            tint = secondary,
            modifier = Modifier.size(9.dp)
        )
    }
}

@Composable
private fun FocusPhaseBadge(text: String, color: Color, compact: Boolean) {
    Box(
        modifier = Modifier
            .clip(CircleShape)
            .background(color.copy(alpha = 0.12f), CircleShape)
            .padding(horizontal = if (compact) 7.dp else 9.dp, vertical = 4.dp)
    ) {
        Text(
            text = text,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
            color = color,
            maxLines = 1
        )
    }
}

// -------------------------------------------------------------
// Focus Clock Leaf (isolated 1 Hz read, mirrors macOS FocusLiveClockView)
// -------------------------------------------------------------
@Composable
private fun FocusClockLeaf(
    timerStateProvider: () -> FocusTimerState,
    activeTask: StudyTask?
) {
    val timerState = timerStateProvider()
    val focusMode = timerState.mode
    val timerPhase = timerState.phase
    val isRunning = timerState.isRunning
    val focusDurationMinutes = timerState.durationMinutes
    val secondsRemaining = timerState.secondsRemaining
    val countUpSeconds = timerState.countUpSeconds
    val accent = studyAccent()
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val onSurface = MaterialTheme.colorScheme.onSurface
    val isBreakPhase = timerPhase == TimerPhase.SHORT_BREAK || timerPhase == TimerPhase.LONG_BREAK
    val isPausedPhase = timerPhase == TimerPhase.PAUSED
    val phaseTotalSeconds = when (timerPhase) {
        TimerPhase.SHORT_BREAK -> 5 * 60
        TimerPhase.LONG_BREAK -> 15 * 60
        else -> if (focusMode == StudyFocusMode.POMODORO) focusDurationMinutes * 60 else 1
    }
    val progress = if (focusMode == StudyFocusMode.COUNT_UP && !isBreakPhase) {
        1.0f
    } else {
        if (phaseTotalSeconds > 0) ((phaseTotalSeconds - secondsRemaining).toFloat() / phaseTotalSeconds).coerceIn(0f, 1f) else 0f
    }
    val displayTimeStr = if (focusMode == StudyFocusMode.POMODORO || isBreakPhase) {
        formatClockDuration(secondsRemaining)
    } else {
        formatClockDuration(countUpSeconds)
    }
    val trackColor = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f)
    val elapsedSeconds = (focusDurationMinutes * 60 - secondsRemaining).coerceAtLeast(0)
    val sessionHasProgress = timerPhase != TimerPhase.IDLE || isRunning ||
        (focusMode == StudyFocusMode.POMODORO && secondsRemaining < focusDurationMinutes * 60) ||
        (focusMode == StudyFocusMode.COUNT_UP && countUpSeconds > 0)
    val detailText = when {
        isBreakPhase -> "${timerPhase.label} · 放松一下"
        focusMode == StudyFocusMode.POMODORO && sessionHasProgress ->
            "已专注 ${formatCompactDuration(elapsedSeconds)} · 还剩 ${formatCompactDuration(secondsRemaining)}"
        focusMode == StudyFocusMode.COUNT_UP && sessionHasProgress -> {
            val task = activeTask
            val targetSeconds = task?.let { it.effectiveTargetMinutes * 60 }
            if (task != null && targetSeconds != null && targetSeconds > 0) {
                if (countUpSeconds < targetSeconds) {
                    "已专注 ${formatCompactDuration(countUpSeconds)} · 距目标还差 ${formatCompactDuration(targetSeconds - countUpSeconds)}"
                } else {
                    "已专注 ${formatCompactDuration(countUpSeconds)} · 已达成 ${task.effectiveTargetMinutes} 分钟目标"
                }
            } else {
                "已专注 ${formatCompactDuration(countUpSeconds)}"
            }
        }
        focusMode == StudyFocusMode.COUNT_UP ->
            if (activeTask != null) "目标 ${activeTask.effectiveTargetMinutes} 分钟 · 随时可结算"
            else "正向心流 · 实时记录专注时长"
        else -> "计划专注 $focusDurationMinutes 分钟"
    }

    val compactClock = LocalAdaptiveLayout.current.isCompact
    val fontScale = androidx.compose.ui.platform.LocalDensity.current.fontScale.coerceAtLeast(1f)
    val baseClockFont = if (compactClock) 32f else 46f
    val clockFontSize = (minOf(baseClockFont * fontScale, if (compactClock) 46f else 70f) / fontScale).sp
    val clockSize = if (compactClock) 144.dp else 220.dp
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (compactClock) 8.dp else 18.dp)
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(clockSize)
        ) {
            Canvas(modifier = Modifier.size(clockSize)) {
                val strokeWidth = (if (compactClock) 10.dp else 14.dp).toPx()
                val arcSize = size.width - strokeWidth
                val topLeft = Offset(strokeWidth / 2f, strokeWidth / 2f)
                val ringBrush = Brush.linearGradient(
                    colors = listOf(accent, accent.copy(alpha = 0.7f)),
                    start = Offset(0f, 0f),
                    end = Offset(size.width, size.height)
                )
                drawCircle(
                    color = trackColor,
                    radius = arcSize / 2f,
                    style = Stroke(width = strokeWidth)
                )
                if (progress > 0f) {
                    drawArc(
                        brush = ringBrush,
                        startAngle = -90f,
                        sweepAngle = progress * 360f,
                        useCenter = false,
                        topLeft = topLeft,
                        size = Size(arcSize, arcSize),
                        style = Stroke(width = strokeWidth, cap = StrokeCap.Round)
                    )
                }
            }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text(
                    text = displayTimeStr,
                    fontSize = clockFontSize,
                    fontFamily = FontFamily.Monospace,
                    fontWeight = FontWeight.Bold,
                    color = onSurface,
                    letterSpacing = 0.5.sp,
                    maxLines = 1,
                    softWrap = false
                )
                Text(
                    text = when {
                        isBreakPhase -> if (isRunning) "休息中" else "已暂停"
                        isPausedPhase -> "已暂停"
                        focusMode == StudyFocusMode.COUNT_UP -> if (isRunning) "已专注" else "正向计时"
                        isRunning -> "剩余时间"
                        else -> "准备就绪"
                    },
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Medium,
                    color = secondary
                )
            }
        }
        if (!compactClock || sessionHasProgress) {
            Text(
                text = detailText,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Medium,
                color = secondary,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.05f), CircleShape)
                    .padding(horizontal = 10.dp, vertical = 3.dp)
            )
        }
    }
}

// -------------------------------------------------------------
// Study ToDo Task Management Card
// -------------------------------------------------------------

@Composable
private fun FocusTaskListHeader(
    taskFilter: TaskFilter,
    onFilterChange: (TaskFilter) -> Unit,
    onNewTaskClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val compact = LocalAdaptiveLayout.current.isCompact
    val isDark = ClassFlowTheme.colors.isDark
    // Header: Title, Segmented Filter (190), + 新建待办
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically
    ) {
            Text(
                text = "待办清单",
                fontSize = if (compact) 15.sp else 16.sp,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.onSurface
            )

            Spacer(modifier = Modifier.weight(1f))

            StudySegmentedControl(
                options = TaskFilter.values().map { it.label },
                selectedIndex = TaskFilter.values().indexOf(taskFilter),
                onSelect = { index -> onFilterChange(TaskFilter.values()[index]) },
                modifier = Modifier.width(if (compact) 132.dp else 190.dp),
                compact = compact
            )

            Spacer(modifier = Modifier.width(8.dp))

            val pillShape = CircleShape
            val newAccent = MaterialTheme.colorScheme.primary
            Box(
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .clip(pillShape)
                    .clickable { onNewTaskClick() },
                contentAlignment = Alignment.Center
            ) {
                Row(
                    modifier = Modifier
                        .clip(pillShape)
                        .then(
                            if (compact) {
                                Modifier
                                    .background(newAccent.copy(alpha = 0.14f), pillShape)
                                    .border(0.5.dp, newAccent.copy(alpha = 0.22f), pillShape)
                            } else {
                                Modifier.glassPill(pillShape, isDark)
                            }
                        )
                        .padding(
                            horizontal = if (compact) 11.dp else 12.dp,
                            vertical = if (compact) 7.dp else 9.dp
                        ),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Icon(
                        Icons.Default.Add,
                        contentDescription = null,
                        tint = if (compact) newAccent else MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.size(13.dp)
                    )
                    Text(
                        text = if (compact) "新建" else "新建待办",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (compact) newAccent else MaterialTheme.colorScheme.onSurface,
                        maxLines = 1
                    )
                }
            }
        }
}

@Composable
private fun StudyTaskRowItem(
    task: StudyTask,
    activeTaskId: String?,
    isRunning: Boolean,
    sessionActive: Boolean,
    onToggleTask: (StudyTask) -> Unit,
    onStartTask: (StudyTask) -> Unit,
    onDeleteTask: (StudyTask) -> Unit,
    onEditTask: (StudyTask) -> Unit
) {
    val accent = studyAccent()
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val compact = LocalAdaptiveLayout.current.isCompact
    val isActive = (task.id == activeTaskId)
    val runningHere = isActive && isRunning
    val sessionActiveHere = isActive && sessionActive

    val titleText: @Composable (Int) -> Unit = { maxLines ->
        Text(
            text = task.title,
            fontSize = 14.sp,
            fontWeight = FontWeight.SemiBold,
            textDecoration = if (task.isCompleted) TextDecoration.LineThrough else TextDecoration.None,
            color = if (task.isCompleted) {
                secondary
            } else {
                MaterialTheme.colorScheme.onSurface
            },
            maxLines = maxLines,
            overflow = TextOverflow.Ellipsis
        )
    }

    val checkbox: @Composable () -> Unit = {
        Box(
            modifier = Modifier
                .size(48.dp)
                .clip(CircleShape)
                .clickable { onToggleTask(task) },
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .size(20.dp)
                    .clip(CircleShape)
                    .background(
                        if (task.isCompleted) Color(0xFF56A3A6) else Color.Transparent
                    )
                    .border(
                        width = if (task.isCompleted) 0.dp else 1.5.dp,
                        color = if (task.isCompleted) Color.Transparent else secondary.copy(alpha = 0.55f),
                        shape = CircleShape
                    ),
                contentAlignment = Alignment.Center
            ) {
                if (task.isCompleted) {
                    Icon(
                        Icons.Default.Check,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(12.dp)
                    )
                }
            }
        }
    }

    val durationCapsule: @Composable () -> Unit = {
        Row(
            modifier = if (compact) {
                Modifier
            } else {
                Modifier
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f), CircleShape)
                    .padding(horizontal = 8.dp, vertical = 4.dp)
            },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Icon(
                Icons.Default.Schedule,
                contentDescription = null,
                tint = secondary,
                modifier = Modifier.size(if (compact) 10.5.dp else 11.dp)
            )
            Text(
                text = "${task.completedMinutes}/${task.effectiveTargetMinutes}m",
                fontSize = if (compact) 11.sp else 11.5.sp,
                fontWeight = FontWeight.Medium,
                fontFamily = FontFamily.Monospace,
                color = secondary,
                maxLines = 1
            )
        }
    }

    val startButton: @Composable () -> Unit = {
        if (!task.isCompleted) {
            val actionShape = CircleShape
            val actionLabel = when {
                runningHere -> "计时中"
                sessionActiveHere -> "继续"
                else -> "开始"
            }
            Box(
                modifier = Modifier
                    .height(if (compact) 40.dp else 48.dp)
                    .clip(actionShape)
                    .clickable { onStartTask(task) },
                contentAlignment = Alignment.Center
            ) {
                Row(
                    modifier = Modifier
                        .clip(actionShape)
                        .background(
                            if (sessionActiveHere) accent else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f),
                            actionShape
                        )
                        .height(if (compact) 32.dp else 36.dp)
                        .padding(horizontal = if (compact) 10.dp else 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Icon(
                        imageVector = if (runningHere) Icons.Default.Timer else Icons.Default.PlayArrow,
                        contentDescription = null,
                        tint = if (sessionActiveHere) Color.White else MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.size(10.dp)
                    )
                    Text(
                        text = actionLabel,
                        fontSize = if (compact) 11.sp else 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = if (sessionActiveHere) Color.White else MaterialTheme.colorScheme.onSurface,
                        maxLines = 1
                    )
                }
            }
        }
    }

    val deleteButton: @Composable () -> Unit = {
        IconButton(
            onClick = { onDeleteTask(task) },
            modifier = Modifier.size(if (compact) 40.dp else 48.dp)
        ) {
            Icon(
                Icons.Default.Delete,
                contentDescription = "删除",
                tint = secondary.copy(alpha = 0.6f),
                modifier = Modifier.size(13.dp)
            )
        }
    }

    Surface(
        shape = if (compact) RoundedCornerShape(0.dp) else RoundedCornerShape(11.dp),
        color = if (compact) Color.Transparent else studyInnerRowFill(),
        border = if (compact) null else BorderStroke(
            0.6.dp,
            MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f)
        ),
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onEditTask(task) }
    ) {
        if (compact) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 2.dp, vertical = 7.dp),
                verticalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.Top,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    checkbox()
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .padding(top = 4.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        titleText(2)
                        StudyTaskTags(
                            task = task,
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState())
                        )
                        if (!task.notes.isNullOrBlank()) {
                            Text(
                                text = task.notes!!,
                                fontSize = 11.sp,
                                color = secondary.copy(alpha = 0.85f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    durationCapsule()
                    Spacer(modifier = Modifier.weight(1f))
                    startButton()
                    deleteButton()
                }
            }
        } else {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                checkbox()
                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Box(modifier = Modifier.weight(1f, fill = false)) {
                            titleText(1)
                        }
                        StudyTaskTags(task)
                    }
                    if (!task.notes.isNullOrBlank()) {
                        Text(
                            text = task.notes!!,
                            fontSize = 11.sp,
                            color = secondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
                durationCapsule()
                startButton()
                deleteButton()
            }
        }
    }
}

@Composable
private fun FocusTaskListCard(
    tasks: List<StudyTask>,
    taskFilter: TaskFilter,
    activeTaskId: String?,
    isRunning: Boolean,
    onFilterChange: (TaskFilter) -> Unit,
    onNewTaskClick: () -> Unit,
    onToggleTask: (StudyTask) -> Unit,
    onStartTask: (StudyTask) -> Unit,
    onDeleteTask: (StudyTask) -> Unit,
    sessionActive: Boolean = false,
    onEditTask: (StudyTask) -> Unit = {}
) {
    val filtered = remember(tasks, taskFilter) {
        when (taskFilter) {
            TaskFilter.IN_PROGRESS -> tasks.filter { !it.isCompleted }
            TaskFilter.ALL -> tasks
            TaskFilter.COMPLETED -> tasks.filter { it.isCompleted }
        }
    }
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = studyCardFill(),
        border = studyCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(if (LocalAdaptiveLayout.current.isCompact) 14.dp else 18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            FocusTaskListHeader(
                taskFilter = taskFilter,
                onFilterChange = onFilterChange,
                onNewTaskClick = onNewTaskClick,
                modifier = Modifier.fillMaxWidth()
            )
            if (filtered.isEmpty()) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = 28.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Icon(
                    Icons.Default.CheckCircle,
                    contentDescription = null,
                    tint = secondary.copy(alpha = 0.5f),
                    modifier = Modifier.size(32.dp)
                )
                Text(
                    text = if (taskFilter == TaskFilter.COMPLETED) {
                        "暂无已完成待办"
                    } else {
                        "暂无待办任务，点击上方新建添加"
                    },
                    fontSize = 13.sp,
                    color = secondary
                )
            }
            }
        }
    }
}

// -------------------------------------------------------------
// Study Task Inline Tags (course / priority / due / recurrence)
// -------------------------------------------------------------
@Composable
private fun StudyTaskTags(
    task: StudyTask,
    modifier: Modifier = Modifier
) {
    val accent = studyAccent()
    val isDark = ClassFlowTheme.colors.isDark
    val compactTags = LocalAdaptiveLayout.current.isCompact
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val priorityLabel = when (task.priority) {
        "high" -> "重要且紧急"
        "low" -> "普通备忘"
        else -> "日常重要"
    }
    val priorityColor = when (task.priority) {
        "high" -> if (isDark) Color(0xFFFF6961) else Color(0xFFFF5A5F)
        "low" -> Color(0xFF56A3A6)
        else -> if (isDark) Color(0xFFE8A87C) else Color(0xFFC47A45)
    }

    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        task.courseName?.takeIf { it.isNotBlank() }?.let { course ->
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(accent.copy(alpha = 0.12f), CircleShape)
                    .padding(horizontal = 6.dp, vertical = 2.dp)
            ) {
                Text(
                    text = course,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = accent,
                    maxLines = 1
                )
            }
        }

        if (task.priority.isNotBlank()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(5.dp)
                        .clip(CircleShape)
                        .background(priorityColor)
                )
                Text(
                    text = priorityLabel,
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Medium,
                    color = priorityColor,
                    maxLines = 1
                )
            }
        }

        if (!task.dueDate.isNullOrBlank()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Icon(
                    Icons.Default.DateRange,
                    contentDescription = null,
                    tint = secondary.copy(alpha = 0.8f),
                    modifier = Modifier.size(9.5.dp)
                )
                val dueRaw = task.dueDate!!.take(16)
                Text(
                    text = if (compactTags && dueRaw.length >= 16 && dueRaw[10] == ' ') {
                        dueRaw.substring(5, 16)
                    } else {
                        dueRaw
                    },
                    fontSize = 9.5.sp,
                    fontFamily = FontFamily.Monospace,
                    color = secondary,
                    maxLines = 1
                )
            }
        }

        val fLabel = ScheduleFormLogic.recurrenceDisplayLabel(task.frequency)
        if (fLabel != null) {
            Text(
                text = fLabel,
                fontSize = 9.5.sp,
                color = secondary,
                maxLines = 1
            )
        }
    }
}

// -------------------------------------------------------------
// Recent Focus Records Card
// -------------------------------------------------------------

@Composable
private fun FocusRecordIcon(tint: Color) {
    val plateColor = if (ClassFlowTheme.colors.isDark) Color(0xFF1E1E1E) else Color.White
    Canvas(modifier = Modifier.size(14.dp)) {
        // Mirror SF Symbol "clock.badge.checkmark.fill": solid clock disc with cut-out
        // hands plus a separated check badge at the lower-right.
        val radius = size.minDimension * 0.39f
        val center = Offset(size.width * 0.42f, size.height * 0.42f)
        val handStroke = 1.25.dp.toPx()
        drawCircle(color = tint, radius = radius, center = center)
        drawLine(
            color = plateColor,
            start = center,
            end = Offset(center.x, center.y - radius * 0.52f),
            strokeWidth = handStroke,
            cap = StrokeCap.Round
        )
        drawLine(
            color = plateColor,
            start = center,
            end = Offset(center.x + radius * 0.38f, center.y),
            strokeWidth = handStroke,
            cap = StrokeCap.Round
        )
        val badgeCenter = Offset(size.width * 0.75f, size.height * 0.75f)
        val badgeRadius = size.minDimension * 0.25f
        drawCircle(
            color = plateColor,
            radius = badgeRadius + 0.9.dp.toPx(),
            center = badgeCenter
        )
        drawCircle(color = tint, radius = badgeRadius, center = badgeCenter)
        val check = Path().apply {
            moveTo(badgeCenter.x - badgeRadius * 0.46f, badgeCenter.y + badgeRadius * 0.02f)
            lineTo(badgeCenter.x - badgeRadius * 0.1f, badgeCenter.y + badgeRadius * 0.34f)
            lineTo(badgeCenter.x + badgeRadius * 0.48f, badgeCenter.y - badgeRadius * 0.34f)
        }
        drawPath(
            path = check,
            color = Color.White,
            style = Stroke(width = 1.05.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        )
    }
}

@Composable
private fun RecentFocusRecordsCard(
    records: List<FocusRecord>,
    onClearRecords: (() -> Unit)? = null
) {
    val accent = studyAccent()
    val compact = LocalAdaptiveLayout.current.isCompact
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = studyCardFill(),
        border = studyCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(if (compact) 14.dp else 18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            if (compact) {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "最近专注记录",
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                            color = MaterialTheme.colorScheme.onSurface
                        )
                        if (onClearRecords != null) {
                            Box(
                                modifier = Modifier
                                    .heightIn(min = 48.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .clickable(onClick = onClearRecords)
                                    .padding(horizontal = 8.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "清空历史",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = MaterialTheme.colorScheme.error.copy(alpha = 0.9f)
                                )
                            }
                        }
                    }
                    Text(
                        text = "共记录 ${records.size} 次专注",
                        fontSize = 11.5.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            } else {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "最近专注记录",
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurface
                    )

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = "共记录 ${records.size} 次专注",
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        if (onClearRecords != null) {
                            Text(
                                text = "清空历史",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
                                color = MaterialTheme.colorScheme.error.copy(alpha = 0.85f),
                                modifier = Modifier
                                    .clip(RoundedCornerShape(6.dp))
                                    .clickable(onClick = onClearRecords)
                                    .padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                records.take(5).forEach { rec ->
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = studyInnerRowFill(),
                        border = studyInnerRowBorder(),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 12.dp, vertical = if (compact) 10.dp else 8.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            FocusRecordIcon(tint = accent)

                            Column(
                                modifier = Modifier.weight(1f),
                                verticalArrangement = Arrangement.spacedBy(2.dp)
                            ) {
                                Text(
                                    text = rec.taskTitle,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = MaterialTheme.colorScheme.onSurface,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                                rec.courseName?.takeIf { it.isNotBlank() }?.let {
                                    Text(
                                        text = it,
                                        fontSize = if (compact) 11.sp else 10.sp,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }

                            if (!compact) {
                                Surface(
                                    shape = CircleShape,
                                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f)
                                ) {
                                    Text(
                                        text = rec.focusMode.ifBlank { "番茄钟" },
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                }
                            }

                            Text(
                                text = "${rec.durationMinutes} 分钟",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                fontFamily = FontFamily.Monospace,
                                color = MaterialTheme.colorScheme.onSurface
                            )

                            Text(
                                text = formatRecordTimeLabel(rec.completedAt),
                                fontSize = if (compact) 12.sp else 11.sp,
                                fontFamily = FontFamily.Monospace,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }
            }
        }
    }
}
