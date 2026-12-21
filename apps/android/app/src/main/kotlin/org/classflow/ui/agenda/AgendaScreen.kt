package org.classflow.ui.agenda

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.SectionTime
import org.classflow.data.model.StudyTask
import org.classflow.data.model.TimelineItem
import org.classflow.data.local.TimelineProjection
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.components.glassPill
import org.classflow.ui.components.glassSheenBrush
import org.classflow.ui.components.MacPopoverPlacement
import org.classflow.ui.components.rememberMacPopoverPosition
import org.classflow.ui.theme.ClassFlowTheme
import org.classflow.ui.timetable.ScheduleAddDialog
import org.classflow.ui.timetable.ScheduleFormLogic
import java.text.SimpleDateFormat
import java.util.*

enum class AgendaTaskFilter(val label: String) {
    IN_PROGRESS("待办中"),
    ALL("全部"),
    COMPLETED("已完成")
}

// -------------------------------------------------------------
// macOS-aligned surface tokens for the Agenda screen
// -------------------------------------------------------------
private fun agendaColorIsLight(color: Color): Boolean {
    val luminance = 0.299f * color.red + 0.587f * color.green + 0.114f * color.blue
    return luminance > 0.62f
}

private fun agendaDeepShade(color: Color): Color {
    val factor = 0.45f
    return Color(color.red * factor, color.green * factor, color.blue * factor, 1f)
}

@Composable
private fun agendaCardFill(): Color {
    val isDark = ClassFlowTheme.colors.isDark
    return if (isDark) Color(0xFF1E1E1E).copy(alpha = 0.84f) else Color.White.copy(alpha = 0.84f)
}

@Composable
private fun agendaCardBorder(): BorderStroke = BorderStroke(
    0.6.dp,
    MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
)

@Composable
private fun agendaInnerFill(): Color {
    val isDark = ClassFlowTheme.colors.isDark
    return if (isDark) Color(0xFF1E1E1E).copy(alpha = 0.56f) else Color.White.copy(alpha = 0.56f)
}

@Composable
private fun agendaInnerBorder(): BorderStroke = BorderStroke(
    0.6.dp,
    MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f)
)

@Composable
private fun agendaHairline(): Color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)

@Composable
private fun priorityColor(priority: String): Color {
    val isDark = ClassFlowTheme.colors.isDark
    return when (priority) {
        "high" -> if (isDark) Color(0xFFFF6961) else Color(0xFFFF5A5F)
        "medium" -> if (isDark) Color(0xFFE8A87C) else Color(0xFFC47A45)
        else -> Color(0xFF56A3A6)
    }
}

@Composable
fun AgendaScreen(
    todayOccurrences: List<TimelineItem> = emptyList(),
    scheduleEvents: List<CalendarEvent> = emptyList(),
    courses: List<Course> = emptyList(),
    sectionTimes: List<SectionTime> = emptyList(),
    exceptions: List<ScheduleException> = emptyList(),
    semesterStartDate: String = "2026-09-01",
    currentWeek: Int = 1,
    totalWeeks: Int = 25,
    week: Int = currentWeek,
    dayOfWeek: Int = 0,
    onWeekChange: (Int) -> Unit = {},
    onDayChange: (Int) -> Unit = {},
    isDark: Boolean = false,
    tasks: List<StudyTask> = emptyList(),
    onToggleTask: (StudyTask) -> Unit = {},
    onDeleteTask: (StudyTask) -> Unit = {},
    onEditTask: (StudyTask) -> Unit = {},
    onAddTask: (StudyTask) -> Unit = {},
    onAddSchedule: (CalendarEvent) -> Unit = {},
    onCourseClick: (TimelineItem) -> Unit = {},
    onScheduleClick: (CalendarEvent) -> Unit = {},
    onNavigateToTimetable: () -> Unit = {},
    onStartFocus: (title: String, courseName: String?) -> Unit = { _, _ -> },
    showFocusEstimation: Boolean = true,
    precomputedWeekOccurrences: List<TimelineItem>? = null
) {
    val todayWeekday = remember {
        val cal = Calendar.getInstance()
        val w = cal.get(Calendar.DAY_OF_WEEK)
        if (w == Calendar.SUNDAY) 7 else w - 1
    }
    val selectedWeek = if (week in 1..totalWeeks) week else currentWeek.coerceIn(1, totalWeeks.coerceAtLeast(1))
    val selectedDayOfWeek = if (dayOfWeek in 1..7) dayOfWeek else todayWeekday
    var taskFilter by rememberSaveable { mutableStateOf(AgendaTaskFilter.IN_PROGRESS) }
    var showCreateDialog by rememberSaveable { mutableStateOf(false) }
    var showWeekPicker by rememberSaveable { mutableStateOf(false) }
    var weekPillRect by remember { mutableStateOf<Rect?>(null) }

    val availableCourses = remember(courses) {
        if (courses.isNotEmpty()) courses else listOf(
            Course(id = "c_math", semesterId = "sem_1", name = "高等数学", color = "#4F46E5"),
            Course(id = "c_cs", semesterId = "sem_1", name = "数据结构与算法", color = "#0B8043"),
            Course(id = "c_eng", semesterId = "sem_1", name = "大学英语", color = "#E07A5F"),
            Course(id = "c_net", semesterId = "sem_1", name = "计算机网络", color = "#9C27B0")
        )
    }

    val availableSections = remember(sectionTimes) {
        if (sectionTimes.isNotEmpty()) sectionTimes else (1..12).map { s ->
            SectionTime(s, String.format("%02d:00", 7 + s), String.format("%02d:45", 7 + s))
        }
    }

    val dayNames = listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")

    // Calculate dates for current view (Monday to Sunday)
    val agendaMonthDayFormat = remember { SimpleDateFormat("M/d", Locale.CHINESE) }
    val agendaTitleDateFormat = remember { SimpleDateFormat("M月d日", Locale.CHINESE) }
    val dayNamesFull = listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")

    val dayDates = remember(selectedWeek, currentWeek) {
        val cal = Calendar.getInstance()
        val diff = todayWeekday - 1
        cal.add(Calendar.DAY_OF_YEAR, -diff + (selectedWeek - currentWeek) * 7)
        (1..7).map {
            val dStr = agendaMonthDayFormat.format(cal.time)
            cal.add(Calendar.DAY_OF_YEAR, 1)
            dStr
        }
    }

    // Selected date title ("M月d日 星期X")
    val formattedTitle = remember(selectedWeek, selectedDayOfWeek, currentWeek) {
        val cal = Calendar.getInstance()
        val diff = todayWeekday - selectedDayOfWeek
        cal.add(Calendar.DAY_OF_YEAR, -diff + (selectedWeek - currentWeek) * 7)
        "${agendaTitleDateFormat.format(cal.time)} ${dayNamesFull[selectedDayOfWeek - 1]}"
    }

    // Dynamically project occurrences for the selectedWeek (reuse MainScreenHost projection when provided)
    val projectWeek: () -> List<TimelineItem> = {
        TimelineProjection.projectOccurrences(
            courses = courses,
            schedules = scheduleEvents,
            selectedWeek = selectedWeek,
            currentWeek = currentWeek,
            sectionTimes = sectionTimes,
            totalWeeks = totalWeeks,
            showNonCurrentWeekCourses = true,
            semesterStartDate = semesterStartDate,
            exceptions = exceptions
        )
    }
    val weekOccurrences = precomputedWeekOccurrences ?: remember(
        courses,
        scheduleEvents,
        exceptions,
        selectedWeek,
        currentWeek,
        sectionTimes,
        semesterStartDate
    ) { projectWeek() }

    // Courses & Schedules for selected day, ordered by concrete clocks like macOS AgendaTimelinePolicy.
    val selectedDayCourses = remember(weekOccurrences, selectedDayOfWeek) {
        AgendaTimelinePolicy.sorted(weekOccurrences.filter { it.dayOfWeek == selectedDayOfWeek })
    }

    val sectionModeEventIds = remember(scheduleEvents) {
        scheduleEvents.filter { it.timeMode == "sections" }.map { it.id }.toSet()
    }
    val showsSectionsFor: (TimelineItem) -> Boolean = { item ->
        item.startSection > 0 && (item.calendarEventId == null || item.calendarEventId in sectionModeEventIds)
    }

    // Hero selection mirrors macOS menuBarSnapshot: ongoing item first, then next upcoming item.
    val nowMinutes by produceState(
        initialValue = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }
    ) {
        while (true) {
            val delayMs = 60_000L - (System.currentTimeMillis() % 60_000L)
            kotlinx.coroutines.delay(if (delayMs <= 0L) 60_000L else delayMs)
            val cal = Calendar.getInstance()
            value = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        }
    }
    val nextUpcomingCourse = remember(todayOccurrences, todayWeekday, currentWeek, nowMinutes) {
        AgendaTimelinePolicy.heroItem(todayOccurrences, todayWeekday, nowMinutes)
    }

    val layout = LocalAdaptiveLayout.current
    val isViewingToday = selectedDayOfWeek == todayWeekday && selectedWeek == currentWeek

    val dateTitle: @Composable () -> Unit = {
        Text(
            text = formattedTitle,
            fontSize = 14.sp,
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }

    val weekSwitcher: @Composable () -> Unit = {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(1.dp)
        ) {
            val prevEnabled = selectedWeek > 1
            val nextEnabled = selectedWeek < totalWeeks
            val arrowColor = MaterialTheme.colorScheme.onSurfaceVariant
            Box(
                modifier = Modifier
                    .size(24.dp)
                    .clip(CircleShape)
                    .clickable(enabled = prevEnabled) { if (prevEnabled) onWeekChange(selectedWeek - 1) },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    Icons.Default.ChevronLeft,
                    contentDescription = "上一周",
                    tint = if (prevEnabled) arrowColor else arrowColor.copy(alpha = 0.4f),
                    modifier = Modifier.size(10.dp)
                )
            }
            val pillShape = RoundedCornerShape(12.dp)
            Box(
                modifier = Modifier
                    .heightIn(min = 24.dp)
                    .clip(pillShape)
                    .glassPill(pillShape, ClassFlowTheme.colors.isDark)
                    .onGloballyPositioned { weekPillRect = it.boundsInRoot() }
                    .clickable { showWeekPicker = true }
                    .padding(horizontal = 7.dp, vertical = 4.5.dp),
                contentAlignment = Alignment.Center
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Text(
                        text = "第 $selectedWeek 周",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1
                    )
                    Icon(
                        Icons.Default.KeyboardArrowDown,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(9.dp)
                    )
                }
            }
            Box(
                modifier = Modifier
                    .size(24.dp)
                    .clip(CircleShape)
                    .clickable(enabled = nextEnabled) { if (nextEnabled) onWeekChange(selectedWeek + 1) },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    Icons.Default.ChevronRight,
                    contentDescription = "下一周",
                    tint = if (nextEnabled) arrowColor else arrowColor.copy(alpha = 0.4f),
                    modifier = Modifier.size(10.dp)
                )
            }
        }
    }

    val backToToday: @Composable () -> Unit = {
        val shape = CircleShape
        Box(
            modifier = Modifier
                .clip(shape)
                .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.13f), shape)
                .border(0.5.dp, MaterialTheme.colorScheme.primary.copy(alpha = 0.22f), shape)
                .clickable {
                    onWeekChange(currentWeek)
                    onDayChange(todayWeekday)
                }
                .padding(horizontal = 7.dp, vertical = 4.5.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = "回到今日",
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.primary,
                maxLines = 1
            )
        }
    }

    val newButton: @Composable () -> Unit = {
        val shape = CircleShape
        Box(
            modifier = Modifier
                .clip(shape)
                .glassPill(shape, ClassFlowTheme.colors.isDark)
                .clickable { showCreateDialog = true }
                .padding(horizontal = 9.dp, vertical = 5.5.dp),
            contentAlignment = Alignment.Center
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Icon(
                    Icons.Default.Add,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.size(11.dp)
                )
                Text(
                    text = "新建",
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 1
                )
            }
        }
    }

    val dayStrip: @Composable (Modifier) -> Unit = { modifier ->
        val containerShape = RoundedCornerShape(10.dp)
        Row(
            modifier = modifier
                .height(34.dp)
                .clip(containerShape)
                .glassPill(containerShape, ClassFlowTheme.colors.isDark)
                .padding(2.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            (1..7).forEach { day ->
                val isSelected = (day == selectedDayOfWeek)
                val isToday = (day == todayWeekday && selectedWeek == currentWeek)
                val dateLabel = if (day - 1 in dayDates.indices) dayDates[day - 1] else ""
                val cellShape = RoundedCornerShape(7.dp)
                val cellBg = when {
                    isSelected -> MaterialTheme.colorScheme.primary
                    isToday -> MaterialTheme.colorScheme.primary.copy(alpha = 0.12f)
                    else -> Color.Transparent
                }
                val fg = when {
                    isSelected -> Color.White
                    isToday -> MaterialTheme.colorScheme.primary
                    else -> MaterialTheme.colorScheme.onSurfaceVariant
                }
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(cellShape)
                        .background(cellBg, cellShape)
                        .clickable { onDayChange(day) },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Text(
                        text = dayNames[day - 1],
                        fontSize = 10.5.sp,
                        lineHeight = 11.sp,
                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                        color = fg,
                        maxLines = 1
                    )
                    if (dateLabel.isNotEmpty()) {
                        Text(
                            text = dateLabel,
                            fontSize = 8.5.sp,
                            lineHeight = 9.5.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (isSelected) Color.White.copy(alpha = 0.92f) else fg.copy(alpha = 0.65f),
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp)
                .padding(top = 12.dp, bottom = 10.dp)
        ) {
            val containerWidth = maxWidth
            if (layout.isExpanded) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    dateTitle()
                    weekSwitcher()
                    Spacer(Modifier.weight(1f))
                    if (!isViewingToday) {
                        backToToday()
                    }
                    dayStrip(Modifier.width(if (containerWidth >= 1100.dp) 352.dp else 300.dp))
                    newButton()
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        dateTitle()
                        weekSwitcher()
                        Spacer(Modifier.weight(1f))
                        if (!isViewingToday) {
                            backToToday()
                        }
                        newButton()
                    }
                    dayStrip(Modifier.fillMaxWidth())
                }
            }
        }

        val heroSection: @Composable () -> Unit = {
            if (nextUpcomingCourse != null) {
                NextClassHeroCard(
                    item = nextUpcomingCourse,
                    showsSections = showsSectionsFor(nextUpcomingCourse),
                    onClick = { onCourseClick(nextUpcomingCourse) }
                )
            } else {
                NoUpcomingHeroCard(
                    onAddNew = { showCreateDialog = true }
                )
            }
        }
        val coursesSection: @Composable () -> Unit = {
            DayCourseScheduleCard(
                dayName = dayNames[selectedDayOfWeek - 1],
                selectedDayCourses = selectedDayCourses,
                sectionModeEventIds = sectionModeEventIds,
                onCourseClick = onCourseClick,
                onNavigateToTimetable = onNavigateToTimetable
            )
        }
        val tasksSection: @Composable () -> Unit = {
            DayTasksCard(
                tasks = tasks,
                taskFilter = taskFilter,
                onFilterChange = { taskFilter = it },
                onToggle = onToggleTask,
                onDelete = onDeleteTask,
                onEdit = onEditTask,
                onStartFocus = { task ->
                    onStartFocus(task.title, task.courseName)
                },
                onNewTask = { showCreateDialog = true },
                showFocusActions = showFocusEstimation
            )
        }

        val bottomContentPadding = if (layout.usesFloatingCapsule) 88.dp else 76.dp
        if (layout.supportsTwoPane) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = 24.dp)
                    .padding(top = 4.dp)
            ) {
                heroSection()
                Spacer(modifier = Modifier.height(20.dp))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    horizontalArrangement = Arrangement.spacedBy(18.dp)
                ) {
                    LazyColumn(
                        modifier = Modifier.weight(1f).fillMaxHeight(),
                        verticalArrangement = Arrangement.spacedBy(20.dp),
                        contentPadding = PaddingValues(bottom = bottomContentPadding)
                    ) {
                        item { coursesSection() }
                    }
                    LazyColumn(
                        modifier = Modifier.weight(1f).fillMaxHeight(),
                        verticalArrangement = Arrangement.spacedBy(20.dp),
                        contentPadding = PaddingValues(bottom = bottomContentPadding)
                    ) {
                        item { tasksSection() }
                    }
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = 24.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
                contentPadding = PaddingValues(top = 4.dp, bottom = bottomContentPadding)
            ) {
                item { heroSection() }
                item { coursesSection() }
                item { tasksSection() }
            }
        }
    }

    if (showWeekPicker) {
        WeekPickerDialog(
            currentWeek = currentWeek,
            selectedWeek = selectedWeek,
            totalWeeks = totalWeeks,
            anchorRect = weekPillRect,
            onWeekSelected = { onWeekChange(it) },
            onDismiss = { showWeekPicker = false }
        )
    }

    if (showCreateDialog) {
        ScheduleAddDialog(
            courses = availableCourses,
            availableSections = availableSections,
            showFocusEstimation = showFocusEstimation,
            isDark = isDark,
            onDismiss = { showCreateDialog = false },
            onSaveSchedule = { event ->
                onAddSchedule(event)
                showCreateDialog = false
            },
            onSaveTask = { task ->
                onAddTask(task)
                showCreateDialog = false
            }
        )
    }
}

@Composable
private fun DayCourseScheduleCard(
    dayName: String,
    selectedDayCourses: List<TimelineItem>,
    sectionModeEventIds: Set<String> = emptySet(),
    onCourseClick: (TimelineItem) -> Unit,
    onNavigateToTimetable: () -> Unit
) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = agendaCardFill(),
        border = agendaCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier.padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "$dayName 课程日程",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.onSurface
                )

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                    modifier = Modifier
                        .clip(CircleShape)
                        .clickable { onNavigateToTimetable() }
                        .padding(horizontal = 6.dp, vertical = 3.dp)
                ) {
                    Text(
                        text = "全周课表",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.8f)
                    )
                    Icon(
                        Icons.Default.ChevronRight,
                        contentDescription = null,
                        modifier = Modifier.size(12.dp),
                        tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.8f)
                    )
                }
            }

            if (selectedDayCourses.isEmpty()) {
                val isDark = ClassFlowTheme.colors.isDark
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 200.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(if (isDark) Color.White.copy(alpha = 0.03f) else Color.White.copy(alpha = 0.45f))
                        .padding(vertical = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Icon(
                        Icons.Default.LocalCafe,
                        contentDescription = null,
                        modifier = Modifier.size(36.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f)
                    )
                    Text(
                        text = "这一天没有课表课程安排",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Text(
                        text = "享受自习与休息时光，或在右侧安排待办",
                        fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.8f)
                    )
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    selectedDayCourses.forEach { item ->
                        AgendaCourseCard(
                            item = item,
                            showsSections = item.startSection > 0 &&
                                (item.calendarEventId == null || item.calendarEventId in sectionModeEventIds),
                            onClick = { onCourseClick(item) }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AgendaSegmentedFilter(
    taskFilter: AgendaTaskFilter,
    onFilterChange: (AgendaTaskFilter) -> Unit
) {
    val isDark = ClassFlowTheme.colors.isDark
    val trackColor = if (isDark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.05f)
    val selectedFill = if (isDark) Color.White.copy(alpha = 0.16f) else Color.White
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .width(170.dp)
            .clip(shape)
            .background(trackColor, shape)
            .padding(2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        AgendaTaskFilter.values().forEach { filter ->
            val isSelected = (taskFilter == filter)
            val itemShape = RoundedCornerShape(6.dp)
            Box(
                modifier = Modifier
                    .weight(1f)
                    .clip(itemShape)
                    .background(if (isSelected) selectedFill else Color.Transparent, itemShape)
                    .clickable { onFilterChange(filter) }
                    .padding(vertical = 4.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = filter.label,
                    fontSize = 11.sp,
                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                    color = if (isSelected) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
private fun DayTasksCard(
    tasks: List<StudyTask>,
    taskFilter: AgendaTaskFilter,
    onFilterChange: (AgendaTaskFilter) -> Unit,
    onToggle: (StudyTask) -> Unit,
    onDelete: (StudyTask) -> Unit,
    onEdit: (StudyTask) -> Unit = {},
    onStartFocus: (StudyTask) -> Unit,
    onNewTask: () -> Unit,
    showFocusActions: Boolean = true
) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = agendaCardFill(),
        border = agendaCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier.padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "学期待办",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.onSurface
                )
                AgendaSegmentedFilter(
                    taskFilter = taskFilter,
                    onFilterChange = onFilterChange
                )
            }

            val filteredTasks = remember(tasks, taskFilter) {
                when (taskFilter) {
                    AgendaTaskFilter.IN_PROGRESS -> tasks.filter { !it.isCompleted }
                    AgendaTaskFilter.COMPLETED -> tasks.filter { it.isCompleted }
                    AgendaTaskFilter.ALL -> tasks
                }
            }

            if (filteredTasks.isEmpty()) {
                val isDark = ClassFlowTheme.colors.isDark
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 200.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(if (isDark) Color.White.copy(alpha = 0.03f) else Color.White.copy(alpha = 0.45f))
                        .padding(vertical = 20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Icon(
                        Icons.Default.Checklist,
                        contentDescription = null,
                        modifier = Modifier.size(36.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f)
                    )
                    Text(
                        text = if (taskFilter == AgendaTaskFilter.COMPLETED) "暂无已完成的任务" else "今日暂无待办任务",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    val pillShape = CircleShape
                    Box(
                        modifier = Modifier
                            .clip(pillShape)
                            .glassPill(pillShape, ClassFlowTheme.colors.isDark)
                            .clickable { onNewTask() }
                            .padding(horizontal = 12.dp, vertical = 5.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Icon(
                                Icons.Default.Add,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.onSurface,
                                modifier = Modifier.size(12.dp)
                            )
                            Text(
                                text = "新建待办目标",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onSurface
                            )
                        }
                    }
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                    filteredTasks.forEach { task ->
                        TaskChecklistItem(
                            task = task,
                            onToggle = { onToggle(task) },
                            onDelete = { onDelete(task) },
                            onStartFocus = { onStartFocus(task) },
                            onEdit = { onEdit(task) },
                            showFocusActions = showFocusActions
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun NextClassHeroCard(
    item: TimelineItem,
    showsSections: Boolean,
    onClick: () -> Unit
) {
    val isDark = ClassFlowTheme.colors.isDark
    val themeColor = try {
        Color(android.graphics.Color.parseColor(item.color))
    } catch (e: Throwable) {
        Color(0xFF5B7FB5)
    }
    val isEvent = item.calendarEventId != null
    val heroFg = if (agendaColorIsLight(themeColor)) agendaDeepShade(themeColor) else Color.White
    val heroSubFg = heroFg.copy(alpha = 0.86f)
    val heroShape = RoundedCornerShape(18.dp)
    val buttonShape = CircleShape
    val heroButtonBg = if (isDark) Color(0xFF1C1C1E).copy(alpha = 0.92f) else Color.White.copy(alpha = 0.94f)
    val heroButtonFg = if (isDark) Color.White else Color(0xFF1D1D1F)
    val popoverAnchorState = LocalMacPopoverAnchor.current
    val heroId = "hero:${item.id}"
    val openHero: () -> Unit = {
        popoverAnchorState?.let { st ->
            st.boundsById[heroId]?.let { st.bounds = it }
            st.preferBelow = true
            st.preferAbove = false
            st.forceSide = false
        }
        onClick()
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(
                elevation = 10.dp,
                shape = heroShape,
                ambientColor = themeColor.copy(alpha = 0.35f),
                spotColor = themeColor.copy(alpha = 0.35f)
            )
            .clip(heroShape)
            .background(
                Brush.linearGradient(
                    colors = listOf(themeColor, themeColor.copy(alpha = 0.85f))
                )
            )
            .clickable { openHero() }
            .padding(18.dp)
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .background(heroFg, CircleShape)
                    )
                    Text(
                        text = "今日即将开始 / 正在进行",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = heroFg.copy(alpha = 0.92f)
                    )
                }
                if (!item.startTime.isNullOrBlank()) {
                    val timeLabel = if (isEvent) "开始时间" else "开课时间"
                    Text(
                        text = "$timeLabel: ${item.startTime}",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        fontFamily = FontFamily.Monospace,
                        color = heroSubFg,
                        maxLines = 1
                    )
                }
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Text(
                        text = item.title,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.Bold,
                        color = heroFg,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        if (!item.location.isNullOrBlank()) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                Icon(Icons.Default.LocationOn, contentDescription = null, tint = heroFg.copy(alpha = 0.92f), modifier = Modifier.size(13.dp))
                                Text(item.location ?: "", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = heroFg.copy(alpha = 0.92f))
                            }
                        }
                        if (!item.teacher.isNullOrBlank()) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                Icon(Icons.Default.Person, contentDescription = null, tint = heroSubFg, modifier = Modifier.size(13.dp))
                                Text(item.teacher ?: "", fontSize = 13.sp, color = heroSubFg)
                            }
                        }
                        if (showsSections) {
                            Text(
                                text = ScheduleFormLogic.sectionRangeLabel(item.startSection, item.endSection),
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                                fontFamily = FontFamily.Monospace,
                                color = heroSubFg
                            )
                        }
                    }
                }
                Box(
                    modifier = Modifier
                        .onGloballyPositioned { coords ->
                            popoverAnchorState?.boundsById?.set(heroId, coords.boundsInRoot())
                        }
                        .shadow(2.dp, buttonShape)
                        .clip(buttonShape)
                        .background(heroButtonBg, buttonShape)
                        .border(0.6.dp, MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f), buttonShape)
                        .clickable { openHero() }
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        Icon(
                            Icons.Default.Info,
                            contentDescription = null,
                            tint = heroButtonFg,
                            modifier = Modifier.size(14.dp)
                        )
                        Text(
                            text = "查看详情",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = heroButtonFg,
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun NoUpcomingHeroCard(
    onAddNew: () -> Unit = {}
) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = agendaCardFill(),
        border = agendaCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(18.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(48.dp)
                    .background(Color(0xFF56A3A6).copy(alpha = 0.15f), CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    Icons.Default.AutoAwesome,
                    contentDescription = null,
                    tint = Color(0xFF56A3A6),
                    modifier = Modifier.size(22.dp)
                )
            }
            Text(
                text = "今日暂无未结课表日程",
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.weight(1f)
            )

            val pillShape = CircleShape
            Box(
                modifier = Modifier
                    .clip(pillShape)
                    .glassPill(pillShape, ClassFlowTheme.colors.isDark)
                    .clickable { onAddNew() }
                    .padding(horizontal = 14.dp, vertical = 7.dp),
                contentAlignment = Alignment.Center
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Icon(
                        Icons.Default.Add,
                        contentDescription = null,
                        modifier = Modifier.size(11.dp),
                        tint = MaterialTheme.colorScheme.onSurface
                    )
                    Text(
                        text = "添加今日安排",
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurface
                    )
                }
            }
        }
    }
}

@Composable
private fun TagCapsule(
    text: String,
    color: Color,
    fill: Color = color.copy(alpha = 0.12f),
    fontSize: Float = 9f,
    padH: Dp = 5.dp,
    padV: Dp = 1.dp
) {
    Box(
        modifier = Modifier
            .clip(CircleShape)
            .background(fill, CircleShape)
            .padding(horizontal = padH, vertical = padV),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            fontSize = fontSize.sp,
            fontWeight = FontWeight.Bold,
            color = color,
            maxLines = 1
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun TaskChecklistItem(
    task: StudyTask,
    onToggle: () -> Unit,
    onDelete: () -> Unit,
    onStartFocus: () -> Unit = {},
    onEdit: () -> Unit = onToggle,
    showFocusActions: Boolean = true
) {
    val accent = MaterialTheme.colorScheme.primary
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val priorityLabel = when (task.priority) {
        "high" -> "重要且紧急"
        "medium" -> "日常重要"
        "low" -> "普通备忘"
        else -> null
    }
    val pColor = priorityColor(task.priority)
    val dueText = task.dueDate?.takeIf { it.isNotBlank() }?.let {
        if (it.length >= 16 && it[10] == ' ') it.take(16) else it
    }
    var menuExpanded by remember { mutableStateOf(false) }
    val rowShape = RoundedCornerShape(10.dp)

    Box(modifier = Modifier.fillMaxWidth()) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(rowShape)
                .background(agendaInnerFill(), rowShape)
                .border(agendaInnerBorder(), rowShape)
                .combinedClickable(
                    onClick = onEdit,
                    onLongClick = { menuExpanded = true }
                )
                .padding(horizontal = 12.dp, vertical = 9.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(24.dp)
                        .clip(CircleShape)
                        .clickable { onToggle() },
                    contentAlignment = Alignment.Center
                ) {
                    Box(
                        modifier = Modifier
                            .size(18.dp)
                            .clip(CircleShape)
                            .background(
                                if (task.isCompleted) Color(0xFF56A3A6) else Color.Transparent,
                                CircleShape
                            )
                            .border(
                                width = if (task.isCompleted) 0.dp else 1.5.dp,
                                color = if (task.isCompleted) Color.Transparent else secondary.copy(alpha = 0.6f),
                                shape = CircleShape
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        if (task.isCompleted) {
                            Icon(
                                Icons.Default.Check,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(11.dp)
                            )
                        }
                    }
                }

                Spacer(modifier = Modifier.width(10.dp))

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Text(
                        text = task.title,
                        fontSize = 13.sp,
                        lineHeight = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        textDecoration = if (task.isCompleted) TextDecoration.LineThrough else TextDecoration.None,
                        color = if (task.isCompleted) secondary else MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        task.courseName?.takeIf { it.isNotBlank() }?.let { cName ->
                            TagCapsule(
                                text = cName,
                                color = accent,
                                fill = accent.copy(alpha = 0.12f),
                                fontSize = 9.5f,
                                padH = 5.dp,
                                padV = 1.dp
                            )
                        }
                        priorityLabel?.let { label ->
                            TagCapsule(
                                text = label,
                                color = pColor,
                                fill = pColor.copy(alpha = 0.12f),
                                fontSize = 8.5f,
                                padH = 4.dp,
                                padV = 1.dp
                            )
                        }
                        dueText?.let { due ->
                            Box(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.05f), CircleShape)
                                    .padding(horizontal = 4.dp, vertical = 1.dp)
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                                ) {
                                    Icon(
                                        Icons.Default.DateRange,
                                        contentDescription = null,
                                        tint = secondary,
                                        modifier = Modifier.size(8.5.dp)
                                    )
                                    Text(
                                        text = due,
                                        fontSize = 8.5.sp,
                                        fontFamily = FontFamily.Monospace,
                                        color = secondary,
                                        maxLines = 1
                                    )
                                }
                            }
                        }
                    }
                    if (!task.notes.isNullOrBlank()) {
                        Text(
                            text = task.notes ?: "",
                            fontSize = 10.5.sp,
                            color = secondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }

                if (showFocusActions && task.completedMinutes > 0) {
                    Spacer(modifier = Modifier.width(8.dp))
                    val capsuleShape = CircleShape
                    Row(
                        modifier = Modifier
                            .clip(capsuleShape)
                            .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f), capsuleShape)
                            .padding(horizontal = 7.dp, vertical = 3.dp),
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
                            text = "${task.completedMinutes}m",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            fontFamily = FontFamily.Monospace,
                            color = secondary
                        )
                    }
                }
            }
        }

        DropdownMenu(
            expanded = menuExpanded,
            onDismissRequest = { menuExpanded = false }
        ) {
            DropdownMenuItem(
                text = { Text("编辑待办", fontSize = 13.sp) },
                leadingIcon = { Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(16.dp)) },
                onClick = {
                    menuExpanded = false
                    onEdit()
                }
            )
            DropdownMenuItem(
                text = { Text(if (task.isCompleted) "标为待办" else "标为已完成", fontSize = 13.sp) },
                leadingIcon = {
                    Icon(
                        if (task.isCompleted) Icons.Default.RadioButtonUnchecked else Icons.Default.CheckCircle,
                        contentDescription = null,
                        modifier = Modifier.size(16.dp)
                    )
                },
                onClick = {
                    menuExpanded = false
                    onToggle()
                }
            )
            if (!task.isCompleted && showFocusActions) {
                DropdownMenuItem(
                    text = { Text("开启专注", fontSize = 13.sp) },
                    leadingIcon = { Icon(Icons.Default.Timer, contentDescription = null, modifier = Modifier.size(16.dp)) },
                    onClick = {
                        menuExpanded = false
                        onStartFocus()
                    }
                )
            }
            DropdownMenuItem(
                text = {
                    Text(
                        "删除待办",
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.error
                    )
                },
                leadingIcon = {
                    Icon(
                        Icons.Default.Delete,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.error,
                        modifier = Modifier.size(16.dp)
                    )
                },
                onClick = {
                    menuExpanded = false
                    onDelete()
                }
            )
        }
    }
}

@Composable
fun AgendaEventCard(
    event: CalendarEvent,
    onClick: () -> Unit = {},
    onDelete: () -> Unit
) {
    val barColor = try {
        Color(android.graphics.Color.parseColor(event.color))
    } catch (e: Throwable) {
        Color(0xFF34C759)
    }
    val isDark = ClassFlowTheme.colors.isDark
    val green = if (isDark) Color(0xFF30D158) else Color(0xFF1E8E3E)
    val rowShape = RoundedCornerShape(12.dp)
    val popoverAnchorState = LocalMacPopoverAnchor.current
    val cardId = "event_${event.id}"

    Surface(
        onClick = {
            popoverAnchorState?.let { st ->
                st.boundsById[cardId]?.let { st.bounds = it }
                st.preferBelow = false
                st.preferAbove = false
                st.forceSide = true
            }
            onClick()
        },
        shape = rowShape,
        color = agendaInnerFill(),
        border = agendaInnerBorder(),
        modifier = Modifier
            .fillMaxWidth()
            .onGloballyPositioned { coords ->
                popoverAnchorState?.boundsById?.set(cardId, coords.boundsInRoot())
            }
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Column(
                modifier = Modifier.width(48.dp),
                horizontalAlignment = Alignment.End,
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                val s = if (event.isAllDay) "全天" else (event.startTime ?: "--:--")
                val e = if (event.isAllDay) "" else (event.endTime ?: "--:--")
                Text(
                    text = s,
                    fontSize = if (event.isAllDay) 12.sp else 12.5.sp,
                    fontFamily = if (event.isAllDay) FontFamily.Default else FontFamily.Monospace,
                    fontWeight = FontWeight.Bold,
                    color = if (event.isAllDay) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface
                )
                if (event.isAllDay) {
                    Text(
                        text = "日程",
                        fontSize = 9.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = green
                    )
                } else if (e.isNotEmpty()) {
                    Text(
                        text = e,
                        fontSize = 10.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }

            Box(
                modifier = Modifier
                    .width(4.dp)
                    .height(42.dp)
                    .clip(RoundedCornerShape(2.5.dp))
                    .background(barColor)
            )

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = event.title,
                        fontSize = 13.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    TagCapsule(text = "日程", color = green, fontSize = 9.5f, padH = 5.dp, padV = 1.5.dp)
                }
                if (!event.location.isNullOrBlank()) {
                    Text(
                        text = "@${event.location}",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }

            IconButton(
                onClick = onDelete,
                modifier = Modifier.size(24.dp)
            ) {
                Icon(
                    Icons.Default.Close,
                    contentDescription = "删除",
                    tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f),
                    modifier = Modifier.size(13.dp)
                )
            }
            Icon(
                Icons.Default.ChevronRight,
                contentDescription = null,
                modifier = Modifier.size(12.dp),
                tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f)
            )
        }
    }
}

@Composable
fun AgendaCourseCard(
    item: TimelineItem,
    showsSections: Boolean = item.startSection > 0,
    onClick: () -> Unit
) {
    val isCancelled = item.status == OccurrenceStatus.CANCELLED
    val isEvent = item.calendarEventId != null
    val isDark = ClassFlowTheme.colors.isDark
    val green = if (isDark) Color(0xFF30D158) else Color(0xFF1E8E3E)
    val rescheduleColor = ClassFlowTheme.colors.amber
    val errorColor = MaterialTheme.colorScheme.error
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val barColor = try {
        Color(android.graphics.Color.parseColor(item.color))
    } catch (e: Throwable) {
        Color(0xFF5B7FB5)
    }
    val rowShape = RoundedCornerShape(12.dp)
    val popoverAnchorState = LocalMacPopoverAnchor.current
    val cardId = item.id

    Surface(
        onClick = {
            popoverAnchorState?.let { st ->
                st.boundsById[cardId]?.let { st.bounds = it }
                st.preferBelow = false
                st.preferAbove = false
                st.forceSide = true
            }
            onClick()
        },
        shape = rowShape,
        color = agendaInnerFill(),
        border = agendaInnerBorder(),
        modifier = Modifier
            .fillMaxWidth()
            .onGloballyPositioned { coords ->
                popoverAnchorState?.boundsById?.set(cardId, coords.boundsInRoot())
            }
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Column(
                modifier = Modifier.width(48.dp),
                horizontalAlignment = Alignment.End,
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                if (item.isAllDay) {
                    Text(
                        text = "全天",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.primary,
                        maxLines = 1
                    )
                } else {
                    Text(
                        text = item.startTime ?: "--:--",
                        fontSize = 12.5.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1
                    )
                    Text(
                        text = item.endTime ?: "--:--",
                        fontSize = 10.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Medium,
                        color = secondary,
                        maxLines = 1
                    )
                }
            }

            Box(
                modifier = Modifier
                    .width(4.dp)
                    .height(42.dp)
                    .clip(RoundedCornerShape(2.5.dp))
                    .background(if (isCancelled) secondary.copy(alpha = 0.35f) else barColor)
            )

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = item.title,
                        fontSize = 13.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (isCancelled) secondary else MaterialTheme.colorScheme.onSurface,
                        textDecoration = if (isCancelled) TextDecoration.LineThrough else TextDecoration.None,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    when {
                        isCancelled -> TagCapsule(
                            text = "已停课",
                            color = errorColor,
                            fill = errorColor.copy(alpha = 0.12f),
                            fontSize = 9.5f,
                            padH = 5.dp,
                            padV = 1.5.dp
                        )
                        item.status == OccurrenceStatus.RESCHEDULED -> TagCapsule(
                            text = "调课",
                            color = rescheduleColor,
                            fill = rescheduleColor.copy(alpha = 0.12f),
                            fontSize = 9.5f,
                            padH = 5.dp,
                            padV = 1.5.dp
                        )
                        isEvent -> TagCapsule(
                            text = "日程",
                            color = green,
                            fill = green.copy(alpha = 0.12f),
                            fontSize = 9.5f,
                            padH = 5.dp,
                            padV = 1.5.dp
                        )
                        !item.isCurrentWeek -> TagCapsule(
                            text = "非本周",
                            color = secondary,
                            fill = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f),
                            fontSize = 9f,
                            padH = 4.dp,
                            padV = 1.dp
                        )
                    }
                }
                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (!item.location.isNullOrBlank()) {
                        Text(
                            text = "@${item.location}",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            color = secondary,
                            maxLines = 1
                        )
                    }
                    if (!item.teacher.isNullOrBlank()) {
                        Text(
                            text = item.teacher ?: "",
                            fontSize = 11.sp,
                            color = secondary.copy(alpha = 0.85f),
                            maxLines = 1
                        )
                    }
                    if (showsSections) {
                        Text(
                            text = ScheduleFormLogic.sectionRangeLabel(item.startSection, item.endSection),
                            fontSize = 10.5.sp,
                            fontFamily = FontFamily.Monospace,
                            color = secondary.copy(alpha = 0.7f),
                            maxLines = 1
                        )
                    }
                }
            }

            Icon(
                Icons.Default.ChevronRight,
                contentDescription = null,
                modifier = Modifier.size(12.dp),
                tint = secondary.copy(alpha = 0.45f)
            )
        }
    }
}

@Composable
fun WeekPickerDialog(
    currentWeek: Int,
    selectedWeek: Int,
    totalWeeks: Int = 25,
    anchorRect: Rect? = null,
    onWeekSelected: (Int) -> Unit,
    onDismiss: () -> Unit
) {
    val popoverPosition = rememberMacPopoverPosition(
        placement = MacPopoverPlacement.BELOW_RECT_CENTER,
        marginDp = 12.dp,
        gapDp = 8.dp,
        anchorRect = anchorRect
    )
    val total = totalWeeks.coerceAtLeast(1)
    Popup(
        popupPositionProvider = popoverPosition,
        onDismissRequest = onDismiss,
        properties = PopupProperties(
            focusable = true,
            dismissOnBackPress = true,
            dismissOnClickOutside = true
        )
    ) {
        Box(modifier = Modifier.padding(10.dp)) {
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = frostPopoverColor(ClassFlowTheme.colors.isDark),
                border = BorderStroke(0.5.dp, frostPopoverBorder(ClassFlowTheme.colors.isDark)),
                shadowElevation = 14.dp,
                modifier = Modifier.width(230.dp)
            ) {
                Column(
                    modifier = Modifier
                        .background(glassSheenBrush(ClassFlowTheme.colors.isDark))
                        .padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = "跳转至周次",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(max = 220.dp)
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        val rowCount = (total + 4) / 5
                        for (row in 0 until rowCount) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                for (col in 0 until 5) {
                                    val week = row * 5 + col + 1
                                    if (week <= total) {
                                        val isSelected = week == selectedWeek
                                        val isCurrent = week == currentWeek
                                        Box(
                                            modifier = Modifier
                                                .weight(1f)
                                                .height(32.dp)
                                                .clip(RoundedCornerShape(6.dp))
                                                .background(
                                                    if (isSelected) MaterialTheme.colorScheme.primary
                                                    else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f)
                                                )
                                                .clickable {
                                                    onWeekSelected(week)
                                                    onDismiss()
                                                },
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Column(
                                                horizontalAlignment = Alignment.CenterHorizontally,
                                                verticalArrangement = Arrangement.Center
                                            ) {
                                                Text(
                                                    text = "$week",
                                                    fontSize = 12.sp,
                                                    lineHeight = 13.sp,
                                                    fontFamily = FontFamily.Monospace,
                                                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                                    color = if (isSelected) Color.White else MaterialTheme.colorScheme.onSurface
                                                )
                                                if (isCurrent) {
                                                    Spacer(modifier = Modifier.height(1.dp))
                                                    Box(
                                                        modifier = Modifier
                                                            .size(3.5.dp)
                                                            .clip(CircleShape)
                                                            .background(
                                                                if (isSelected) Color.White else MaterialTheme.colorScheme.primary
                                                            )
                                                    )
                                                }
                                            }
                                        }
                                    } else {
                                        Spacer(modifier = Modifier.weight(1f).height(32.dp))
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

// -------------------------------------------------------------
// Create Agenda / Task Dialog (macOS ScheduleItemCreateSheet 1:1 Parity)
// -------------------------------------------------------------
@Composable
fun CreateAgendaItemDialog(
    courses: List<Course> = emptyList(),
    sectionTimes: List<SectionTime> = emptyList(),
    onDismiss: () -> Unit,
    onCreate: (CalendarEvent) -> Unit
) {
    ScheduleAddDialog(
        courses = courses,
        availableSections = sectionTimes,
        onDismiss = onDismiss,
        onSaveSchedule = onCreate
    )
}
