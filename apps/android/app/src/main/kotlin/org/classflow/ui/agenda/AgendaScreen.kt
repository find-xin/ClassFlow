package org.classflow.ui.agenda

import org.classflow.ui.components.ClassFlowDropdownMenu
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.classflow.ui.AppForeground
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.SectionTime
import org.classflow.data.model.StudyTask
import org.classflow.data.model.TimelineItem
import org.classflow.data.local.TimelineProjection
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.rememberTodayLocalDate
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.components.glassPill
import org.classflow.ui.components.sectionCardSegment
import org.classflow.ui.components.MacPopoverPlacement
import org.classflow.ui.components.rememberMacPopoverPosition
import org.classflow.ui.theme.ClassFlowTheme
import org.classflow.ui.theme.preferredForeground
import org.classflow.ui.timetable.ScheduleAddDialog
import org.classflow.ui.timetable.ScheduleItemMode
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
    isWallpaperDark: Boolean = false,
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
    val todayLocal = rememberTodayLocalDate()
    val todayWeekday = todayLocal.dayOfWeek.value
    val selectedWeek = if (week in 1..totalWeeks) week else currentWeek.coerceIn(1, totalWeeks.coerceAtLeast(1))
    val selectedDayOfWeek = if (dayOfWeek in 1..7) dayOfWeek else todayWeekday
    var taskFilter by rememberSaveable { mutableStateOf(AgendaTaskFilter.IN_PROGRESS) }
    var showCreateDialog by rememberSaveable { mutableStateOf(false) }
    var createDialogMode by rememberSaveable { mutableStateOf(ScheduleItemMode.EVENT) }
    var showWeekPicker by rememberSaveable { mutableStateOf(false) }
    var weekPillRect by remember { mutableStateOf<Rect?>(null) }

    val availableCourses = remember(courses) { courses }
    val availableSections = remember(sectionTimes) { sectionTimes }

    val dayNames = listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")

    // Calculate dates for current view (Monday to Sunday)
    val agendaMonthDayFormat = remember { SimpleDateFormat("M/d", Locale.CHINESE) }
    val agendaTitleDateFormat = remember { SimpleDateFormat("M月d日", Locale.CHINESE) }
    val dayNamesFull = listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")

    val weekDayDateStrings = remember(selectedWeek, currentWeek, todayWeekday, semesterStartDate) {
        if (!semesterStartDate.isNullOrBlank()) {
            (1..7).map { TimelineProjection.calculateDateString(semesterStartDate, selectedWeek, it) }
        } else {
            val cal = Calendar.getInstance()
            val diff = todayWeekday - 1
            cal.add(Calendar.DAY_OF_YEAR, -diff + (selectedWeek - currentWeek) * 7)
            val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            (1..7).map {
                val dStr = fmt.format(cal.time)
                cal.add(Calendar.DAY_OF_YEAR, 1)
                dStr
            }
        }
    }
    val dayDates = remember(weekDayDateStrings) {
        weekDayDateStrings.map { date ->
            val parts = date.split("-")
            if (parts.size == 3) "${parts[1].toIntOrNull()}/${parts[2].toIntOrNull()}" else date
        }
    }

    // Selected date title ("M月d日 星期X")
    val formattedTitle = remember(weekDayDateStrings, selectedDayOfWeek) {
        val date = weekDayDateStrings.getOrNull(selectedDayOfWeek - 1).orEmpty()
        val parts = date.split("-")
        val label = if (parts.size == 3) {
            val m = parts[1].toIntOrNull()
            val d = parts[2].toIntOrNull()
            if (m != null && d != null) "${m}月${d}日" else date
        } else date
        "$label ${dayNamesFull[selectedDayOfWeek - 1]}"
    }
    val compactDateTitle = remember(formattedTitle) { formattedTitle.substringBefore(" ") }
    val compactPagerLabel = remember(weekDayDateStrings, selectedDayOfWeek) {
        val date = weekDayDateStrings.getOrNull(selectedDayOfWeek - 1).orEmpty()
        val parts = date.split("-")
        if (parts.size == 3) {
            "${parts[1].toIntOrNull()}/${parts[2].toIntOrNull()}"
        } else {
            compactDateTitle
        }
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
    // The 1-minute ticker lives inside the hero item so Agenda lists do not recompose every minute.
    val layout = LocalAdaptiveLayout.current
    val pageHorizontalPadding = if (layout.isCompact) 16.dp else 24.dp
    val sectionInnerPadding = if (layout.isCompact) 12.dp else 18.dp
    val isViewingToday = selectedDayOfWeek == todayWeekday && selectedWeek == currentWeek
    // Header ink/chrome follows the rendered wallpaper luminance (works for both
    // light-theme+dark-photo and dark-theme+light-photo combinations).
    val headerChromeDark = isWallpaperDark
    val headerOnSurface = if (headerChromeDark) Color.White else Color(0xFF1D1D1F)
    val headerOnSurfaceVariant = if (headerChromeDark) Color.White.copy(alpha = 0.78f) else Color(0xFF6E6E73)
    val headerAccent = if (headerChromeDark) Color(0xFF0A84FF) else Color(0xFF007AFF)

    val dateTitle: @Composable () -> Unit = {
        Text(
            text = formattedTitle,
            fontSize = 14.sp,
            fontWeight = FontWeight.Bold,
            color = headerOnSurface,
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
            val arrowColor = headerOnSurfaceVariant
            Box(
                modifier = Modifier
                    .size(48.dp)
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
                    .height(48.dp)
                    .clip(CircleShape)
                    .clickable { showWeekPicker = true },
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .heightIn(min = 36.dp)
                        .clip(pillShape)
                        .glassPill(pillShape, headerChromeDark)
                        .onGloballyPositioned { weekPillRect = it.boundsInRoot() }
                        .padding(horizontal = 9.dp, vertical = 7.dp),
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
                            color = headerOnSurface,
                            maxLines = 1
                        )
                        Icon(
                            Icons.Default.KeyboardArrowDown,
                            contentDescription = null,
                            tint = headerOnSurfaceVariant,
                            modifier = Modifier.size(9.dp)
                        )
                    }
                }
            }
            Box(
                modifier = Modifier
                    .size(48.dp)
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
                .height(48.dp)
                .clip(shape)
                .clickable {
                    onWeekChange(currentWeek)
                    onDayChange(todayWeekday)
                },
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .heightIn(min = 36.dp)
                    .clip(shape)
                    .background(headerAccent.copy(alpha = 0.16f), shape)
                    .border(0.5.dp, headerAccent.copy(alpha = 0.28f), shape)
                    .padding(horizontal = 10.dp, vertical = 7.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "回到今日",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    color = headerAccent,
                    maxLines = 1
                )
            }
        }
    }

    val newButton: @Composable () -> Unit = {
        val shape = CircleShape
        Box(
            modifier = Modifier
                .height(48.dp)
                .clip(shape)
                .clickable { createDialogMode = ScheduleItemMode.EVENT; showCreateDialog = true },
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .heightIn(min = 36.dp)
                    .clip(shape)
                    .glassPill(shape, headerChromeDark)
                    .padding(horizontal = 12.dp, vertical = 7.dp),
                contentAlignment = Alignment.Center
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Icon(
                        Icons.Default.Add,
                        contentDescription = null,
                        tint = headerOnSurface,
                        modifier = Modifier.size(11.dp)
                    )
                    Text(
                        text = "新建",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = headerOnSurface,
                        maxLines = 1
                    )
                }
            }
        }
    }

    val dayStrip: @Composable (Modifier) -> Unit = { modifier ->
        val containerShape = RoundedCornerShape(12.dp)
        Row(
            modifier = modifier
                .height(48.dp)
                .clip(containerShape)
                .glassPill(containerShape, headerChromeDark)
                .padding(2.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            (1..7).forEach { day ->
                val isSelected = (day == selectedDayOfWeek)
                val isToday = (day == todayWeekday && selectedWeek == currentWeek)
                val dateLabel = if (day - 1 in dayDates.indices) dayDates[day - 1] else ""
                val cellShape = RoundedCornerShape(9.dp)
                val cellBg = when {
                    isSelected -> headerAccent
                    isToday -> headerAccent.copy(alpha = 0.14f)
                    else -> Color.Transparent
                }
                val fg = when {
                    isSelected -> Color.White
                    isToday -> headerAccent
                    else -> headerOnSurfaceVariant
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
                        fontSize = 11.sp,
                        lineHeight = 12.sp,
                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                        color = fg,
                        maxLines = 1
                    )
                    if (dateLabel.isNotEmpty()) {
                        Text(
                            text = dateLabel,
                            fontSize = 10.sp,
                            lineHeight = 11.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (isSelected) Color.White.copy(alpha = 0.92f) else fg.copy(alpha = 0.68f),
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }

    val compactDayStrip: @Composable (Modifier) -> Unit = { modifier ->
        Row(
            modifier = modifier.height(40.dp),
            horizontalArrangement = Arrangement.spacedBy(1.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            (1..7).forEach { day ->
                val isSelected = (day == selectedDayOfWeek)
                val isToday = (day == todayWeekday && selectedWeek == currentWeek)
                val dateLabel = if (day - 1 in dayDates.indices) dayDates[day - 1] else ""
                val cellShape = RoundedCornerShape(9.dp)
                val cellBg = when {
                    isSelected -> headerAccent
                    isToday -> headerAccent.copy(alpha = 0.14f)
                    else -> Color.Transparent
                }
                val fg = when {
                    isSelected -> Color.White
                    isToday -> headerAccent
                    else -> headerOnSurfaceVariant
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
                        fontSize = 10.sp,
                        lineHeight = 11.sp,
                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                        color = fg,
                        maxLines = 1
                    )
                    if (dateLabel.isNotEmpty()) {
                        Text(
                            text = dateLabel,
                            fontSize = 9.sp,
                            lineHeight = 10.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (isSelected) Color.White.copy(alpha = 0.92f) else fg.copy(alpha = 0.68f),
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
                .padding(horizontal = if (layout.isCompact) 10.dp else pageHorizontalPadding)
                .padding(top = if (layout.isCompact) 6.dp else 10.dp, bottom = if (layout.isCompact) 4.dp else 8.dp)
        ) {
            val containerWidth = maxWidth
            val fontScale = androidx.compose.ui.platform.LocalDensity.current.fontScale
            val canUseWideHeader = (containerWidth / fontScale.coerceAtLeast(1f)) >= 720.dp
            if (canUseWideHeader) {
                // macOS TodayAgendaHeaderView order: date · week pager · flexible space · 回到今日 · 7-day strip · 新建
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    dateTitle()
                    weekSwitcher()
                    Spacer(modifier = Modifier.weight(1f))
                    if (!isViewingToday) {
                        backToToday()
                    }
                    dayStrip(Modifier.width(if (containerWidth >= 800.dp) 352.dp else 300.dp))
                    newButton()
                }
            } else if (containerWidth >= 600.dp) {
                // Short landscape phone / large-font window: two compact rows keep every control
                // at 48dp without turning the header into a tall stack.
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Box(modifier = Modifier.weight(1f)) { dateTitle() }
                        if (!isViewingToday) {
                            backToToday()
                        }
                        newButton()
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        weekSwitcher()
                        dayStrip(Modifier.weight(1f))
                    }
                }
            } else {
                // Phone: macOS-style single row — selected date + week pager capsule,
                // compact 7-day strip, and 新建 action all on one line.
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    val pagerShape = CircleShape
                    Row(
                        modifier = Modifier
                            .height(40.dp)
                            .clip(pagerShape)
                            .glassPill(pagerShape, headerChromeDark),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        val prevEnabled = selectedWeek > 1
                        val nextEnabled = selectedWeek < totalWeeks
                        Box(
                            modifier = Modifier
                                .width(20.dp)
                                .fillMaxHeight()
                                .clip(CircleShape)
                                .clickable(enabled = prevEnabled) {
                                    if (prevEnabled) onWeekChange(selectedWeek - 1)
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                Icons.Default.ChevronLeft,
                                contentDescription = "上一周",
                                tint = if (prevEnabled) headerOnSurfaceVariant else headerOnSurfaceVariant.copy(alpha = 0.35f),
                                modifier = Modifier.size(13.dp)
                            )
                        }
                        Box(
                            modifier = Modifier
                                .fillMaxHeight()
                                .clip(RoundedCornerShape(8.dp))
                                .clickable { showWeekPicker = true }
                                .onGloballyPositioned { weekPillRect = it.boundsInRoot() }
                                .padding(horizontal = 3.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(1.dp)
                            ) {
                                Text(
                                    text = compactPagerLabel,
                                    fontSize = 11.sp,
                                    lineHeight = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = headerOnSurface,
                                    maxLines = 1
                                )
                                Icon(
                                    Icons.Default.KeyboardArrowDown,
                                    contentDescription = null,
                                    tint = headerOnSurfaceVariant,
                                    modifier = Modifier.size(10.dp)
                                )
                            }
                        }
                        Box(
                            modifier = Modifier
                                .width(20.dp)
                                .fillMaxHeight()
                                .clip(CircleShape)
                                .clickable(enabled = nextEnabled) {
                                    if (nextEnabled) onWeekChange(selectedWeek + 1)
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                Icons.Default.ChevronRight,
                                contentDescription = "下一周",
                                tint = if (nextEnabled) headerOnSurfaceVariant else headerOnSurfaceVariant.copy(alpha = 0.35f),
                                modifier = Modifier.size(13.dp)
                            )
                        }
                    }
                    compactDayStrip(Modifier.weight(1f))
                    val newShape = CircleShape
                    Box(
                        modifier = Modifier
                            .height(40.dp)
                            .clip(newShape)
                            .clickable { createDialogMode = ScheduleItemMode.EVENT; showCreateDialog = true },
                        contentAlignment = Alignment.Center
                    ) {
                        Row(
                            modifier = Modifier
                                .clip(newShape)
                                .glassPill(newShape, headerChromeDark)
                                .padding(horizontal = 7.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(1.dp)
                        ) {
                            Icon(
                                Icons.Default.Add,
                                contentDescription = null,
                                tint = headerOnSurface,
                                modifier = Modifier.size(12.dp)
                            )
                            Text(
                                text = "新建",
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.Bold,
                                color = headerOnSurface,
                                maxLines = 1
                            )
                        }
                    }
                }
            }
        }

        val heroSection: @Composable () -> Unit = {
            val appForeground = AppForeground.isForeground
            val nowMinutes by produceState(
                initialValue = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) },
                appForeground
            ) {
                value = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }
                if (!appForeground) return@produceState
                while (true) {
                    val delayMs = 60_000L - (System.currentTimeMillis() % 60_000L)
                    kotlinx.coroutines.delay(if (delayMs <= 0L) 60_000L else delayMs)
                    value = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }
                }
            }
            val nextUpcomingCourse = remember(todayOccurrences, todayWeekday, currentWeek, nowMinutes) {
                AgendaTimelinePolicy.heroItem(todayOccurrences, todayWeekday, nowMinutes)
            }
            if (nextUpcomingCourse != null) {
                NextClassHeroCard(
                    item = nextUpcomingCourse,
                    showsSections = showsSectionsFor(nextUpcomingCourse),
                    onClick = { onCourseClick(nextUpcomingCourse) }
                )
            } else {
                NoUpcomingHeroCard(
                    onAddNew = { createDialogMode = ScheduleItemMode.EVENT; showCreateDialog = true }
                )
            }
        }
        val filteredTasks = remember(tasks, taskFilter) {
            when (taskFilter) {
                AgendaTaskFilter.IN_PROGRESS -> tasks.filter { !it.isCompleted }
                AgendaTaskFilter.COMPLETED -> tasks.filter { it.isCompleted }
                AgendaTaskFilter.ALL -> tasks
            }
        }

        val emitCoursesCard: LazyListScope.(Dp) -> Unit = { topPadding ->
            if (selectedDayCourses.isEmpty()) {
                item(key = "agenda_courses_empty") {
                    Box(modifier = Modifier.padding(top = topPadding)) {
                        DayCourseScheduleCard(
                            dayName = dayNames[selectedDayOfWeek - 1],
                            selectedDayCourses = selectedDayCourses,
                            sectionModeEventIds = sectionModeEventIds,
                            onCourseClick = onCourseClick,
                            onNavigateToTimetable = onNavigateToTimetable
                        )
                    }
                }
            } else {
                item(key = "agenda_courses_header") {
                    val fill = agendaCardFill()
                    val border = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
                    DayCourseHeader(
                        dayName = dayNames[selectedDayOfWeek - 1],
                        onNavigateToTimetable = onNavigateToTimetable,
                        modifier = Modifier
                            .padding(top = topPadding)
                            .fillMaxWidth()
                            .sectionCardSegment(isFirst = true, isLast = false, fill = fill, border = border)
                            .padding(
                                start = sectionInnerPadding,
                                end = sectionInnerPadding,
                                top = if (layout.isCompact) 10.dp else sectionInnerPadding,
                                bottom = if (layout.isCompact) 4.dp else 12.dp
                            )
                    )
                }
                itemsIndexed(selectedDayCourses, key = { _, item -> "agenda_course_${item.id}" }) { index, item ->
                    val last = index == selectedDayCourses.lastIndex
                    val fill = agendaCardFill()
                    val border = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .sectionCardSegment(isFirst = false, isLast = last, fill = fill, border = border)
                            .padding(
                                start = sectionInnerPadding,
                                end = sectionInnerPadding,
                                bottom = if (last) sectionInnerPadding else if (layout.isCompact) 0.dp else 10.dp
                            )
                    ) {
                        Column {
                            AgendaCourseCard(
                                item = item,
                                showsSections = showsSectionsFor(item),
                                onClick = { onCourseClick(item) }
                            )
                            if (!last && layout.isCompact) {
                                HorizontalDivider(
                                    color = agendaHairline().copy(alpha = 0.6f),
                                    thickness = 0.5.dp,
                                    modifier = Modifier.padding(horizontal = 4.dp)
                                )
                            }
                        }
                    }
                }
            }
        }

        val emitTasksCard: LazyListScope.(Dp) -> Unit = { topPadding ->
            if (filteredTasks.isEmpty()) {
                item(key = "agenda_tasks_empty") {
                    Box(modifier = Modifier.padding(top = topPadding)) {
                        DayTasksCard(
                            tasks = tasks,
                            taskFilter = taskFilter,
                            onFilterChange = { taskFilter = it },
                            onToggle = onToggleTask,
                            onDelete = onDeleteTask,
                            onEdit = onEditTask,
                            onStartFocus = { task -> onStartFocus(task.title, task.courseName) },
                            onNewTask = { createDialogMode = ScheduleItemMode.TASK; showCreateDialog = true },
                            showFocusActions = showFocusEstimation
                        )
                    }
                }
            } else {
                item(key = "agenda_tasks_header") {
                    val fill = agendaCardFill()
                    val border = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
                    DayTasksHeader(
                        taskFilter = taskFilter,
                        onFilterChange = { taskFilter = it },
                        modifier = Modifier
                            .padding(top = topPadding)
                            .fillMaxWidth()
                            .sectionCardSegment(isFirst = true, isLast = false, fill = fill, border = border)
                            .padding(
                                start = sectionInnerPadding,
                                end = sectionInnerPadding,
                                top = if (layout.isCompact) 10.dp else sectionInnerPadding,
                                bottom = if (layout.isCompact) 4.dp else 12.dp
                            )
                    )
                }
                itemsIndexed(filteredTasks, key = { _, task -> "agenda_task_${task.id}" }) { index, task ->
                    val last = index == filteredTasks.lastIndex
                    val fill = agendaCardFill()
                    val border = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f)
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .sectionCardSegment(isFirst = false, isLast = last, fill = fill, border = border)
                            .padding(
                                start = sectionInnerPadding,
                                end = sectionInnerPadding,
                                bottom = if (last) sectionInnerPadding else if (layout.isCompact) 0.dp else 9.dp
                            )
                    ) {
                        Column {
                            TaskChecklistItem(
                                task = task,
                                onToggle = { onToggleTask(task) },
                                onDelete = { onDeleteTask(task) },
                                onStartFocus = { onStartFocus(task.title, task.courseName) },
                                onEdit = { onEditTask(task) },
                                showFocusActions = showFocusEstimation
                            )
                            if (!last && layout.isCompact) {
                                HorizontalDivider(
                                    color = agendaHairline().copy(alpha = 0.6f),
                                    thickness = 0.5.dp,
                                    modifier = Modifier.padding(horizontal = 4.dp)
                                )
                            }
                        }
                    }
                }
            }
        }

        val bottomContentPadding = if (layout.usesFloatingCapsule) 98.dp else 12.dp
        if (layout.supportsTwoPane || layout.supportsWideTwoPane) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = pageHorizontalPadding)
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
                        contentPadding = PaddingValues(bottom = bottomContentPadding)
                    ) {
                        emitCoursesCard(0.dp)
                    }
                    LazyColumn(
                        modifier = Modifier.weight(1f).fillMaxHeight(),
                        contentPadding = PaddingValues(bottom = bottomContentPadding)
                    ) {
                        emitTasksCard(0.dp)
                    }
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = pageHorizontalPadding),
                contentPadding = PaddingValues(top = 4.dp, bottom = bottomContentPadding)
            ) {
                item(key = "agenda_hero") { heroSection() }
                val sectionGap = if (layout.isCompact) 10.dp else 20.dp
                emitCoursesCard(sectionGap)
                emitTasksCard(sectionGap)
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
            initialDate = weekDayDateStrings.getOrElse(selectedDayOfWeek - 1) {
                java.time.LocalDate.now().toString()
            },
            maxWeeks = totalWeeks,
            courses = availableCourses,
            availableSections = availableSections,
            initialMode = createDialogMode,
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
private fun DayCourseHeader(
    dayName: String,
    onNavigateToTimetable: () -> Unit,
    modifier: Modifier = Modifier
) {
    val compact = LocalAdaptiveLayout.current.isCompact
    Row(
        modifier = modifier,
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
                .heightIn(min = if (compact) 36.dp else 48.dp)
                .clip(CircleShape)
                .clickable { onNavigateToTimetable() }
                .padding(horizontal = 8.dp)
        ) {
            Text(
                text = "全周课表",
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.8f)
            )
            Icon(
                Icons.Default.ChevronRight,
                contentDescription = null,
                modifier = Modifier.size(13.dp),
                tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.8f)
            )
        }
    }
}

@Composable
private fun DayTasksHeader(
    taskFilter: AgendaTaskFilter,
    onFilterChange: (AgendaTaskFilter) -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier,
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
}

@Composable
private fun DayCourseScheduleCard(
    dayName: String,
    selectedDayCourses: List<TimelineItem>,
    sectionModeEventIds: Set<String> = emptySet(),
    onCourseClick: (TimelineItem) -> Unit,
    onNavigateToTimetable: () -> Unit
) {
    val compact = LocalAdaptiveLayout.current.isCompact
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = agendaCardFill(),
        border = agendaCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier.padding(if (compact) 14.dp else 18.dp),
            verticalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 14.dp)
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
                        .heightIn(min = if (compact) 36.dp else 48.dp)
                        .clip(CircleShape)
                        .clickable { onNavigateToTimetable() }
                        .padding(horizontal = 8.dp)
                ) {
                    Text(
                        text = "全周课表",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.8f)
                    )
                    Icon(
                        Icons.Default.ChevronRight,
                        contentDescription = null,
                        modifier = Modifier.size(13.dp),
                        tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.8f)
                    )
                }
            }

            if (selectedDayCourses.isEmpty()) {
                val isDark = ClassFlowTheme.colors.isDark
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = if (compact) 150.dp else 200.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(if (isDark) Color.White.copy(alpha = 0.03f) else Color.White.copy(alpha = 0.45f))
                        .padding(vertical = if (compact) 18.dp else 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(if (compact) 8.dp else 12.dp)
                ) {
                    Icon(
                        Icons.Default.LocalCafe,
                        contentDescription = null,
                        modifier = Modifier.size(if (compact) 30.dp else 36.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f)
                    )
                    Text(
                        text = "这一天没有课表课程安排",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Text(
                        text = if (compact) "享受自习与休息时光，或在下方安排待办" else "享受自习与休息时光，或在右侧安排待办",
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
    val innerShape = RoundedCornerShape(6.dp)
    Box(
        modifier = Modifier.width(170.dp).height(48.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(32.dp)
                .clip(shape)
                .background(trackColor, shape)
                .padding(2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            AgendaTaskFilter.values().forEach { filter ->
                val isSelected = taskFilter == filter
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(innerShape)
                        .background(if (isSelected) selectedFill else Color.Transparent, innerShape)
                )
            }
        }
        Row(
            modifier = Modifier.matchParentSize(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            AgendaTaskFilter.values().forEach { filter ->
                val isSelected = taskFilter == filter
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(innerShape)
                        .clickable { onFilterChange(filter) },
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
    val compact = LocalAdaptiveLayout.current.isCompact
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = agendaCardFill(),
        border = agendaCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier.padding(if (compact) 14.dp else 18.dp),
            verticalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 14.dp)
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
                        .heightIn(min = if (compact) 150.dp else 200.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(if (isDark) Color.White.copy(alpha = 0.03f) else Color.White.copy(alpha = 0.45f))
                        .padding(vertical = if (compact) 18.dp else 20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(if (compact) 8.dp else 12.dp)
                ) {
                    Icon(
                        Icons.Default.Checklist,
                        contentDescription = null,
                        modifier = Modifier.size(36.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f)
                    )
                    Text(
                        text = if (taskFilter == AgendaTaskFilter.COMPLETED) "暂无已完成的任务" else "当前学期暂无待办任务",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    val pillShape = CircleShape
                    Box(
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .clip(pillShape)
                            .glassPill(pillShape, ClassFlowTheme.colors.isDark)
                            .clickable { onNewTask() }
                            .padding(horizontal = 16.dp),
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
                        androidx.compose.runtime.key(task.id) {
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
    val heroFg = themeColor.preferredForeground()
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
                            popoverAnchorState?.updateBounds(heroId, coords.boundsInRoot())
                        }
                        .shadow(2.dp, buttonShape)
                        .clip(buttonShape)
                        .background(heroButtonBg, buttonShape)
                        .border(0.6.dp, MaterialTheme.colorScheme.onSurface.copy(alpha = 0.09f), buttonShape)
                        .clickable { openHero() }
                        .heightIn(min = 48.dp)
                        .padding(horizontal = 16.dp),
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
    val compact = LocalAdaptiveLayout.current.isCompact
    if (compact) {
        Surface(
            shape = RoundedCornerShape(14.dp),
            color = agendaCardFill(),
            border = agendaCardBorder(),
            modifier = Modifier.fillMaxWidth()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 12.dp, end = 6.dp, top = 4.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Icon(
                    Icons.Default.AutoAwesome,
                    contentDescription = null,
                    tint = Color(0xFF56A3A6),
                    modifier = Modifier.size(15.dp)
                )
                Text(
                    text = "今日暂无未结束的课程日程",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                Box(
                    modifier = Modifier
                        .heightIn(min = 40.dp)
                        .clip(CircleShape)
                        .clickable { onAddNew() }
                        .padding(horizontal = 10.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "添加安排",
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.primary,
                        maxLines = 1
                    )
                }
            }
        }
        return
    }
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = agendaCardFill(),
        border = agendaCardBorder(),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(if (compact) 14.dp else 18.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 16.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(if (compact) 42.dp else 48.dp)
                    .background(Color(0xFF56A3A6).copy(alpha = 0.15f), CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    Icons.Default.AutoAwesome,
                    contentDescription = null,
                    tint = Color(0xFF56A3A6),
                    modifier = Modifier.size(if (compact) 20.dp else 22.dp)
                )
            }
            Text(
                text = "今日暂无未结课表日程",
                fontSize = if (compact) 14.5.sp else 15.sp,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )

            val pillShape = CircleShape
            Box(
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .clip(pillShape)
                    .glassPill(pillShape, ClassFlowTheme.colors.isDark)
                    .clickable { onAddNew() }
                    .padding(horizontal = if (compact) 11.dp else 16.dp),
                contentAlignment = Alignment.Center
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(if (compact) 3.dp else 5.dp)
                ) {
                    Icon(
                        Icons.Default.Add,
                        contentDescription = null,
                        modifier = Modifier.size(if (compact) 12.dp else 11.dp),
                        tint = MaterialTheme.colorScheme.onSurface
                    )
                    Text(
                        text = if (compact) "添加安排" else "添加今日安排",
                        fontSize = if (compact) 12.sp else 12.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1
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
    val compact = LocalAdaptiveLayout.current.isCompact
    val priorityLabel = when (task.priority) {
        "high" -> "重要且紧急"
        "medium" -> "日常重要"
        "low" -> "普通备忘"
        else -> null
    }
    val pColor = priorityColor(task.priority)
    val dueText = task.dueDate?.takeIf { it.isNotBlank() }?.let {
        if (it.length >= 16 && it[10] == ' ') {
            if (compact) it.substring(5, 16) else it.take(16)
        } else it
    }
    var menuExpanded by remember { mutableStateOf(false) }
    val rowShape = RoundedCornerShape(10.dp)

    Box(modifier = Modifier.fillMaxWidth()) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(if (compact) RoundedCornerShape(0.dp) else rowShape)
                .then(
                    if (compact) Modifier else Modifier.background(agendaInnerFill(), rowShape).border(agendaInnerBorder(), rowShape)
                )
                .combinedClickable(
                    onClick = onEdit,
                    onLongClick = { menuExpanded = true }
                )
                .padding(horizontal = if (compact) 2.dp else 12.dp, vertical = if (compact) 7.dp else 9.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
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

                Spacer(modifier = Modifier.width(if (compact) 4.dp else 10.dp))

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(if (compact) 3.dp else 4.dp)
                ) {
                    Text(
                        text = task.title,
                        fontSize = 13.sp,
                        lineHeight = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        textDecoration = if (task.isCompleted) TextDecoration.LineThrough else TextDecoration.None,
                        color = if (task.isCompleted) secondary else MaterialTheme.colorScheme.onSurface,
                        maxLines = if (compact) 2 else 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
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
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(3.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(5.dp)
                                        .clip(CircleShape)
                                        .background(pColor)
                                )
                                Text(
                                    text = label,
                                    fontSize = 9.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = pColor,
                                    maxLines = 1
                                )
                            }
                        }
                        dueText?.let { due ->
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
                                Text(
                                    text = due,
                                    fontSize = 9.5.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = secondary,
                                    maxLines = 1
                                )
                            }
                        }
                    }
                    if (!task.notes.isNullOrBlank()) {
                        Text(
                            text = task.notes ?: "",
                            fontSize = 11.sp,
                            color = secondary.copy(alpha = 0.85f),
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

        ClassFlowDropdownMenu(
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
    val compact = LocalAdaptiveLayout.current.isCompact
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
        shape = if (compact) RoundedCornerShape(0.dp) else rowShape,
        color = if (compact) Color.Transparent else agendaInnerFill(),
        border = if (compact) null else agendaInnerBorder(),
        modifier = Modifier
            .fillMaxWidth()
            .onGloballyPositioned { coords ->
                popoverAnchorState?.updateBounds(cardId, coords.boundsInRoot())
            }
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(
                    horizontal = if (compact) 4.dp else 14.dp,
                    vertical = if (compact) 8.dp else 10.dp
                ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 12.dp)
        ) {
            Column(
                modifier = Modifier.width(if (compact) 44.dp else 48.dp),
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
                    .height(if (compact) 36.dp else 42.dp)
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
                modifier = Modifier.size(40.dp)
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
    val compact = LocalAdaptiveLayout.current.isCompact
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
        shape = if (compact) RoundedCornerShape(0.dp) else rowShape,
        color = if (compact) Color.Transparent else agendaInnerFill(),
        border = if (compact) null else agendaInnerBorder(),
        modifier = Modifier
            .fillMaxWidth()
            .onGloballyPositioned { coords ->
                popoverAnchorState?.updateBounds(cardId, coords.boundsInRoot())
            }
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(
                    horizontal = if (compact) 4.dp else 14.dp,
                    vertical = if (compact) 8.dp else 10.dp
                ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 12.dp)
        ) {
            Column(
                modifier = Modifier.width(if (compact) 44.dp else 48.dp),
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
                    .height(if (compact) 36.dp else 42.dp)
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
                    horizontalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (!item.location.isNullOrBlank()) {
                        Text(
                            text = "@${item.location}",
                            fontSize = if (compact) 10.5.sp else 11.sp,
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
    val compactPicker = LocalAdaptiveLayout.current.isCompact
    val configuration = LocalConfiguration.current
    val dialogWidth = if (compactPicker) {
        minOf(280, (configuration.screenWidthDp - 24).coerceAtLeast(220)).dp
    } else {
        minOf(320, (configuration.screenWidthDp - 24).coerceAtLeast(240)).dp
    }
    val maxListHeight = if (compactPicker) {
        190.dp
    } else {
        (configuration.screenHeightDp * 0.55f).dp.coerceAtLeast(180.dp)
    }
    Popup(
        popupPositionProvider = popoverPosition,
        onDismissRequest = onDismiss,
        properties = PopupProperties(
            focusable = true,
            dismissOnBackPress = true,
            dismissOnClickOutside = true
        )
    ) {
        Box(modifier = Modifier.padding(if (compactPicker) 6.dp else 10.dp)) {
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = frostPopoverColor(ClassFlowTheme.colors.isDark),
                border = BorderStroke(0.5.dp, frostPopoverBorder(ClassFlowTheme.colors.isDark)),
                shadowElevation = 14.dp,
                modifier = Modifier.width(dialogWidth)
            ) {
                Column(
                    modifier = Modifier
                        .padding(if (compactPicker) 12.dp else 14.dp),
                    verticalArrangement = Arrangement.spacedBy(if (compactPicker) 8.dp else 10.dp)
                ) {
                    Text(
                        text = "跳转至周次",
                        fontSize = if (compactPicker) 11.5.sp else 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(max = maxListHeight)
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        val rowCount = (total + 4) / 5
                        for (row in 0 until rowCount) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(if (compactPicker) 5.dp else 6.dp)
                            ) {
                                for (col in 0 until 5) {
                                    val week = row * 5 + col + 1
                                    if (week <= total) {
                                        val isSelected = week == selectedWeek
                                        val isCurrent = week == currentWeek
                                        Box(
                                            modifier = Modifier
                                                .weight(1f)
                                                .height(if (compactPicker) 36.dp else 48.dp)
                                                .clip(RoundedCornerShape(if (compactPicker) 6.dp else 8.dp))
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
                                                    fontSize = if (compactPicker) 12.sp else 13.sp,
                                                    lineHeight = if (compactPicker) 13.sp else 15.sp,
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
                                        Spacer(modifier = Modifier.weight(1f).height(if (compactPicker) 36.dp else 48.dp))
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
