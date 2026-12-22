package org.classflow.ui.timetable

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccessTime
import androidx.compose.material.icons.filled.Book
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.rememberTodayLocalDate
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import org.classflow.ui.components.LocalMacPopoverAnchor
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.SectionTime
import org.classflow.data.model.Semester
import org.classflow.data.model.TimelineItem
import org.classflow.ui.components.parseHexColor
import java.text.SimpleDateFormat
import java.util.*

import androidx.compose.ui.graphics.Brush
import kotlinx.coroutines.delay
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.ui.input.pointer.pointerInput
import org.classflow.data.model.AppSettings
import org.classflow.ui.AppForeground
import org.classflow.ui.theme.preferredForeground

private fun Color.isLight(): Boolean {
    val luminance = 0.299f * red + 0.587f * green + 0.114f * blue
    return luminance > 0.62f
}

private fun Color.lighten(fraction: Float): Color = Color(
    red = red + (1f - red) * fraction,
    green = green + (1f - green) * fraction,
    blue = blue + (1f - blue) * fraction,
    alpha = alpha
)

private val timetableIsoDateFormat = ThreadLocal.withInitial {
    SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
}

@Composable
fun TimetableScreen(
    currentWeek: Int,
    selectedWeek: Int,
    totalWeeks: Int,
    semesterName: String,
    activeSemesterId: String = "",
    semestersList: List<Semester> = emptyList(),
    semesterStartDate: String? = null,
    occurrences: List<TimelineItem>,
    scheduleEvents: List<CalendarEvent> = emptyList(),
    sectionTimes: List<SectionTime> = emptyList(),
    cardOpacity: Float = 0.88f,
    isDark: Boolean = false,
    isWallpaperDark: Boolean = true,
    appSettings: AppSettings = AppSettings(),
    displayMode: String = "week",
    onDisplayModeChange: (String) -> Unit = {},
    onWeekChange: (Int) -> Unit,
    onSemesterChange: (String) -> Unit = {},
    onSelectSemester: (Semester) -> Unit = {},
    onCreateSemester: (Semester) -> Unit = {},
    onUpdateSemester: (Semester) -> Unit = {},
    onDeleteSemester: (Semester) -> Unit = {},
    onUpdateSections: ((List<SectionTime>) -> Unit)? = null,
    onUpdateSectionsForSemester: ((String, List<SectionTime>) -> Unit)? = null,
    onCourseClick: (TimelineItem) -> Unit,
    onScheduleClick: (CalendarEvent) -> Unit = {},
    onAddCourseClick: () -> Unit,
    onAddScheduleClick: () -> Unit,
    onAddCourseAtSlot: (dayOfWeek: Int, section: Int) -> Unit = { _, _ -> },
    onAddScheduleAtSlot: (dayOfWeek: Int, section: Int) -> Unit = { _, _ -> },
    onImportClick: (ImportType) -> Unit = {},
    onExportClick: (ExportType) -> Unit = {},
    topCourseSelections: Map<String, String> = emptyMap(),
    onSelectTopCourse: (clusterKey: String, courseId: String) -> Unit = { _, _ -> },
    onOpenThreeDotsMenu: () -> Unit
) {
    var activeSlotForAction by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    val adaptiveLayout = LocalAdaptiveLayout.current
    val density = LocalDensity.current
    val configuration = LocalConfiguration.current
    val weekGridScrollState = rememberScrollState()
    val dayHeaderScrollState = rememberScrollState()

    // Calculate dates for the 7 days of the selected week from the semester calendar.
    val weekDates = remember(selectedWeek, currentWeek, semesterStartDate) {
        if (!semesterStartDate.isNullOrBlank()) {
            (1..7).map { day -> TimelineProjection.calculateDateString(semesterStartDate, selectedWeek, day) }
        } else {
            val cal = Calendar.getInstance()
            cal.firstDayOfWeek = Calendar.MONDAY
            val weekDiff = selectedWeek - currentWeek
            cal.add(Calendar.WEEK_OF_YEAR, weekDiff)
            cal.set(Calendar.DAY_OF_WEEK, Calendar.MONDAY)
            val df = timetableIsoDateFormat.get()!!
            (0..6).map {
                val dateStr = df.format(cal.time)
                cal.add(Calendar.DAY_OF_YEAR, 1)
                dateStr
            }
        }
    }

    val todayLocal = rememberTodayLocalDate()
    val todayDateString = todayLocal.toString()
    val todayWeekday = todayLocal.dayOfWeek.value
    var dayViewDayOfWeek by rememberSaveable { mutableIntStateOf(todayWeekday) }
    var lastTodayWeekday by rememberSaveable { mutableIntStateOf(todayWeekday) }
    LaunchedEffect(todayWeekday) {
        if (dayViewDayOfWeek == lastTodayWeekday && todayWeekday != lastTodayWeekday) {
            dayViewDayOfWeek = todayWeekday
        }
        lastTodayWeekday = todayWeekday
    }

    val effectiveShowSaturday = appSettings.showWeekends && appSettings.showSaturday
    val effectiveShowSunday = appSettings.showWeekends && appSettings.showSunday
    val visibleWeekDayCount = 5 + (if (effectiveShowSaturday) 1 else 0) + (if (effectiveShowSunday) 1 else 0)
    var measuredRootWidthDp by remember { mutableFloatStateOf(0f) }
    val layoutWidthDp = if (measuredRootWidthDp > 0f) measuredRootWidthDp else configuration.screenWidthDp.toFloat()
    val gridFontScale = density.fontScale.coerceAtLeast(1f)
    val gridMinColumnWidthDp = if (adaptiveLayout.isCompact && gridFontScale <= 1.15f) {
        0f
    } else {
        88f * gridFontScale
    }
    val gridNeedsScroll = computeWeekGridColumns(
        availableWidthDp = layoutWidthDp - adaptiveLayout.gridPadding * 2f - adaptiveLayout.axisWidth - 4f,
        dayCount = visibleWeekDayCount,
        minColumnWidthDp = gridMinColumnWidthDp
    ).needsHorizontalScroll
    val weekGridScrolls = gridNeedsScroll
    val dayHeaderScrolls = gridNeedsScroll
    val allowWeekSwipe = if (displayMode == "day") {
        !dayHeaderScrolls
    } else {
        !weekGridScrolls
    }

    var totalDragOffset by remember { mutableFloatStateOf(0f) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .onGloballyPositioned { coordinates ->
                val widthDp = coordinates.size.width / density.density
                if (kotlin.math.abs(widthDp - measuredRootWidthDp) > 0.5f) {
                    measuredRootWidthDp = widthDp
                }
            }
            .then(
                if (allowWeekSwipe) {
                    Modifier.pointerInput(selectedWeek, totalWeeks) {
                        detectHorizontalDragGestures(
                            onDragStart = { totalDragOffset = 0f },
                            onDragEnd = {
                                val threshold = 60.dp.toPx()
                                if (totalDragOffset < -threshold && selectedWeek < totalWeeks) {
                                    onWeekChange(selectedWeek + 1)
                                } else if (totalDragOffset > threshold && selectedWeek > 1) {
                                    onWeekChange(selectedWeek - 1)
                                }
                                totalDragOffset = 0f
                            },
                            onDragCancel = { totalDragOffset = 0f },
                            onHorizontalDrag = { change, dragAmount ->
                                change.consume()
                                totalDragOffset += dragAmount
                            }
                        )
                    }
                } else {
                    Modifier
                }
            )
    ) {
        // 1. WakeUp Style Top Bar with Week / Day View Toggle
        WakeUpHeaderView(
            currentWeek = currentWeek,
            selectedWeek = selectedWeek,
            totalWeeks = totalWeeks,
            semesterName = semesterName,
            activeSemesterId = activeSemesterId,
            semestersList = semestersList,
            displayMode = displayMode,
            selectedDayOfWeek = if (displayMode == "day") dayViewDayOfWeek else null,
            initialSections = sectionTimes,
            isDark = isDark,
            isWallpaperDark = isWallpaperDark,
            onWeekChange = onWeekChange,
            onToggleDisplayMode = { onDisplayModeChange(it) },
            onSemesterChange = onSemesterChange,
            onSelectSemester = onSelectSemester,
            onCreateSemester = onCreateSemester,
            onUpdateSemester = onUpdateSemester,
            onDeleteSemester = onDeleteSemester,
            onUpdateSections = onUpdateSections,
            onUpdateSectionsForSemester = onUpdateSectionsForSemester,
            onAddCourseClick = onAddCourseClick,
            onAddScheduleClick = onAddScheduleClick,
            onImportClick = onImportClick,
            onExportClick = onExportClick,
            onOpenThreeDotsMenu = onOpenThreeDotsMenu,
            onJumpToToday = {
                if (selectedWeek != currentWeek) onWeekChange(currentWeek)
                dayViewDayOfWeek = todayWeekday
            }
        )

        if (displayMode == "day") {
            val dayIdx = dayViewDayOfWeek.coerceIn(1, 7)
            val dayOccurrences = occurrences.filter { it.weekNumber == selectedWeek && it.dayOfWeek == dayIdx }
            WakeUpDayHeaderRow(
                dateStrings = weekDates,
                todayDateString = todayDateString,
                highlightedDateString = weekDates.getOrNull(dayIdx - 1),
                showSaturday = effectiveShowSaturday,
                showSunday = effectiveShowSunday,
                isWallpaperDark = isWallpaperDark,
                isDark = isDark,
                headerColorHex = appSettings.headerColorHex,
                onDayClick = { dayViewDayOfWeek = it },
                horizontalScroll = dayHeaderScrollState
            )
            if (dayOccurrences.any { it.isAllDay }) {
                AllDayEventsRow(
                    items = dayOccurrences.filter { it.isAllDay },
                    visibleDays = listOf(dayIdx),
                    weekDates = weekDates,
                    isWallpaperDark = isWallpaperDark,
                    onCourseClick = onCourseClick
                )
            }
            TimetableCanvas(
                occurrences = dayOccurrences,
                scheduleEvents = scheduleEvents,
                sectionTimes = sectionTimes,
                todayDateString = todayDateString,
                weekDates = weekDates,
                selectedWeek = selectedWeek,
                appSettings = appSettings,
                isDark = isDark,
                isWallpaperDark = isWallpaperDark,
                visibleDaysOverride = listOf(dayIdx),
                activeSlotForAction = activeSlotForAction,
                onDismissSlotAction = { activeSlotForAction = null },
                onCourseClick = onCourseClick,
                onScheduleClick = onScheduleClick,
                onAddAtSlot = { day, sec -> activeSlotForAction = day to sec },
                onAddCourseAtSlot = { d, s ->
                    activeSlotForAction = null
                    onAddCourseAtSlot(d, s)
                },
                onAddScheduleAtSlot = { d, s ->
                    activeSlotForAction = null
                    onAddScheduleAtSlot(d, s)
                },
                topCourseSelections = topCourseSelections,
                onSelectTopCourse = onSelectTopCourse,
                currentWeek = currentWeek
            )
        } else {
            // 2. Day Header Row (Month + visible days matching WakeUp Image 1)
            WakeUpDayHeaderRow(
                dateStrings = weekDates,
                todayDateString = todayDateString,
                showSaturday = effectiveShowSaturday,
                showSunday = effectiveShowSunday,
                isWallpaperDark = isWallpaperDark,
                isDark = isDark,
                headerColorHex = appSettings.headerColorHex,
                horizontalScroll = weekGridScrollState
            )

            // 2b. All-day events row (macOS 01 all-day strip)
            if (occurrences.any { it.weekNumber == selectedWeek && it.isAllDay }) {
                val visibleDayList = buildList {
                    for (i in 1..5) add(i)
                    if (effectiveShowSaturday) add(6)
                    if (effectiveShowSunday) add(7)
                }
                AllDayEventsRow(
                    items = occurrences.filter { it.weekNumber == selectedWeek && it.isAllDay },
                    visibleDays = visibleDayList,
                    weekDates = weekDates,
                    isWallpaperDark = isWallpaperDark,
                    onCourseClick = onCourseClick,
                    horizontalScroll = weekGridScrollState
                )
            }

            // 3. Timetable Canvas (Section Axis + Day Columns)
            TimetableCanvas(
                occurrences = occurrences,
                scheduleEvents = scheduleEvents,
                sectionTimes = sectionTimes,
                todayDateString = todayDateString,
                weekDates = weekDates,
                selectedWeek = selectedWeek,
                appSettings = appSettings,
                isDark = isDark,
                isWallpaperDark = isWallpaperDark,
                horizontalScroll = weekGridScrollState,
                activeSlotForAction = activeSlotForAction,
                onDismissSlotAction = { activeSlotForAction = null },
                onCourseClick = onCourseClick,
                onScheduleClick = onScheduleClick,
                onAddAtSlot = { day, sec -> activeSlotForAction = day to sec },
                onAddCourseAtSlot = { d, s ->
                    activeSlotForAction = null
                    onAddCourseAtSlot(d, s)
                },
                onAddScheduleAtSlot = { d, s ->
                    activeSlotForAction = null
                    onAddScheduleAtSlot(d, s)
                },
                topCourseSelections = topCourseSelections,
                onSelectTopCourse = onSelectTopCourse,
                currentWeek = currentWeek
            )
        }
    }
}

/**
 * WakeUp style day header row with stacked month indicator and date numbers,
 * matching WakeUp Image 1.
 */
@Composable
fun WakeUpDayHeaderRow(
    dateStrings: List<String>,
    todayDateString: String,
    highlightedDateString: String? = null,
    showSaturday: Boolean = true,
    showSunday: Boolean = true,
    isWallpaperDark: Boolean = true,
    isDark: Boolean = false,
    headerColorHex: String = "#1F1F1F",
    onDayClick: ((Int) -> Unit)? = null,
    horizontalScroll: ScrollState? = null
) {
    val dayNames = listOf("一", "二", "三", "四", "五", "六", "日")
    val dayMode = highlightedDateString != null
    val layout = LocalAdaptiveLayout.current
    val textPrimary = if (isWallpaperDark) Color.White else Color(0xFF1D1D1F)
    val textSecondary = if (isWallpaperDark) Color.White.copy(alpha = 0.72f) else Color(0xFF6E6E73)
    val headerAppearance = remember(headerColorHex) { parseHexColor(headerColorHex) }
    val useDarkFallback = isDark && !headerAppearance.isLight()
    val badgeFill = if (useDarkFallback) Color(0xFFE86C62) else headerAppearance
    val badgeTextColor = badgeFill.preferredForeground()

    // Day view shows the month of the selected day; week view uses the first visible date.
    val monthNumber = remember(dateStrings, highlightedDateString) {
        val source = if (dayMode) highlightedDateString else dateStrings.firstOrNull()
        val parts = source?.split("-").orEmpty()
        if (parts.size >= 2) {
            parts[1].toIntOrNull()?.toString() ?: parts[1]
        } else {
            Calendar.getInstance().get(Calendar.MONTH).plus(1).toString()
        }
    }

    val visibleDays = remember(showSaturday, showSunday) {
        buildList {
            for (i in 1..5) add(i)
            if (showSaturday) add(6)
            if (showSunday) add(7)
        }
    }

    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val fontScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
        val dayAreaWidthDp = (maxWidth.value - layout.gridPadding * 2f - layout.axisWidth - 4f).coerceAtLeast(0f)
        val columns = computeWeekGridColumns(
            availableWidthDp = dayAreaWidthDp,
            dayCount = visibleDays.size,
            minColumnWidthDp = if (layout.isCompact && fontScale <= 1.15f) 0f else 88f * fontScale
        )
        val useScroll = horizontalScroll != null && columns.needsHorizontalScroll

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = layout.gridPadding.dp)
                .padding(top = 2.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Column(
                modifier = Modifier
                    .width(layout.axisWidth.dp)
                    .heightIn(min = 48.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                Text(
                    text = monthNumber,
                    fontSize = 13.sp,
                    lineHeight = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = textPrimary
                )
                Text(
                    text = "月",
                    fontSize = 11.sp,
                    lineHeight = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = textSecondary
                )
            }

            Box(modifier = Modifier.weight(1f).clipToBounds()) {
                Row(
                    modifier = if (useScroll) {
                        Modifier.horizontalScroll(horizontalScroll!!, enabled = dayMode)
                    } else {
                        Modifier
                    },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    for (dayIdx in visibleDays) {
                        val index = dayIdx - 1
                        val day = dayNames.getOrElse(index) { "" }
                        val dateStr = if (index < dateStrings.size) dateStrings[index] else ""
                        val isToday = dateStr == todayDateString
                        val isSelectedDay = highlightedDateString != null && dateStr == highlightedDateString
                        val isFilled = if (dayMode) isSelectedDay else isToday
                        val isOutlinedToday = dayMode && isToday && !isSelectedDay
                        val isEmphasized = isFilled || isOutlinedToday
                        val dayNumber = remember(dateStr) {
                            val parts = dateStr.split("-")
                            if (parts.size == 3) {
                                parts[2].toIntOrNull()?.toString() ?: parts[2]
                            } else dateStr
                        }

                        Column(
                            modifier = Modifier
                                .width(columns.columnWidthDp.dp)
                                .heightIn(min = 48.dp)
                                .then(
                                    if (onDayClick != null) {
                                        Modifier
                                            .clip(RoundedCornerShape(9.dp))
                                            .clickable { onDayClick(dayIdx) }
                                    } else Modifier
                                ),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center
                        ) {
                            Text(
                                text = day,
                                fontSize = 12.5.sp,
                                lineHeight = 15.sp,
                                fontWeight = if (isEmphasized) FontWeight.Bold else FontWeight.Medium,
                                color = if (isEmphasized) textPrimary else textSecondary.copy(alpha = 0.85f)
                            )
                            Spacer(modifier = Modifier.height(2.dp))

                            when {
                                isFilled -> {
                                    Box(
                                        modifier = Modifier
                                            .size(22.dp)
                                            .clip(RoundedCornerShape(6.dp))
                                            .background(badgeFill),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = dayNumber,
                                            fontSize = 11.5.sp,
                                            lineHeight = 13.5.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = badgeTextColor
                                        )
                                    }
                                }
                                isOutlinedToday -> {
                                    Box(
                                        modifier = Modifier
                                            .size(22.dp)
                                            .clip(RoundedCornerShape(6.dp))
                                            .border(
                                                width = 1.2.dp,
                                                color = if (isWallpaperDark) Color.White.copy(alpha = 0.65f) else Color(0xFF1F1F1F).copy(alpha = 0.65f),
                                                shape = RoundedCornerShape(6.dp)
                                            ),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = dayNumber,
                                            fontSize = 11.5.sp,
                                            lineHeight = 13.5.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                    }
                                }
                                else -> {
                                    Box(
                                        modifier = Modifier.size(22.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = dayNumber,
                                            fontSize = 11.5.sp,
                                            lineHeight = 13.5.sp,
                                            fontWeight = FontWeight.Normal,
                                            color = textSecondary.copy(alpha = 0.80f)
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

/**
 * Represents an overlapping cluster of courses occupying overlapping sections or time in a single day.
 */
data class CardLane(
    val item: TimelineItem,
    val laneIndex: Int,
    val laneCount: Int,
    val topOffset: Float,
    val cardHeight: Float
)

data class OverlapCluster(
    val key: String,
    val items: List<TimelineItem>,
    val minStartSection: Int,
    val maxEndSection: Int,
    val topOffset: Float = 0f,
    val cardHeight: Float = 0f,
    val lanes: List<CardLane> = emptyList()
)

/**
 * Parses time string formatted as "HH:mm", "HH:mm:ss", "yyyy-MM-ddTHH:mm:ss", or "yyyy-MM-dd HH:mm"
 * into minutes from midnight (0..1439).
 */
fun parseTimeToMinutes(timeStr: String?): Int? {
    if (timeStr.isNullOrBlank()) return null
    val len = timeStr.length
    var start = 0
    for (i in 0 until len) {
        val ch = timeStr[i]
        if (ch == 'T' || ch == ' ') {
            start = i + 1
            break
        }
    }
    if (start + 5 <= len && timeStr[start + 2] == ':') {
        val h0 = timeStr[start] - '0'
        val h1 = timeStr[start + 1] - '0'
        val m0 = timeStr[start + 3] - '0'
        val m1 = timeStr[start + 4] - '0'
        if (h0 in 0..9 && h1 in 0..9 && m0 in 0..9 && m1 in 0..9) {
            return (h0 * 10 + h1) * 60 + (m0 * 10 + m1)
        }
    }
    val t = timeStr.substring(start).take(5)
    val colonIdx = t.indexOf(':')
    if (colonIdx > 0) {
        val h = t.substring(0, colonIdx).toIntOrNull() ?: return null
        val m = t.substring(colonIdx + 1).toIntOrNull() ?: return null
        return h * 60 + m
    }
    return null
}

/**
 * Extracts or infers the minute interval (startMin, endMin) for a timeline item.
 * If explicit start/end times exist, parses them. If not, projects from matching sections.
 */
fun itemMinutesRange(item: TimelineItem, sections: List<SectionTime>): Pair<Int, Int>? {
    val sM = parseTimeToMinutes(item.startTime)
    val eM = parseTimeToMinutes(item.endTime)
    if (sM != null && eM != null && eM > sM) {
        return sM to eM
    }
    var firstMatch: SectionTime? = null
    var lastMatch: SectionTime? = null
    for (sec in sections) {
        if (sec.section in item.startSection..item.endSection) {
            if (firstMatch == null) firstMatch = sec
            lastMatch = sec
        }
    }
    if (firstMatch != null && lastMatch != null) {
        val firstSm = parseTimeToMinutes(firstMatch.startTime)
        val lastEm = parseTimeToMinutes(lastMatch.endTime)
        if (firstSm != null && lastEm != null && lastEm > firstSm) {
            return firstSm to lastEm
        }
    }
    if (sM != null) {
        return sM to (sM + 45)
    }
    return null
}

/**
 * Determines whether two timeline items overlap in time interval or section range.
 * Aligns with macOS TimetableGridView.itemsOverlap.
 */
fun itemsOverlap(a: TimelineItem, b: TimelineItem, sections: List<SectionTime> = emptyList()): Boolean {
    return itemsOverlapRanges(a, itemMinutesRange(a, sections), b, itemMinutesRange(b, sections))
}

private fun itemsOverlapRanges(
    a: TimelineItem,
    aRange: Pair<Int, Int>?,
    b: TimelineItem,
    bRange: Pair<Int, Int>?
): Boolean {
    if (aRange != null && bRange != null) {
        return aRange.first < bRange.second && bRange.first < aRange.second
    }

    val aMin = minOf(a.startSection, a.endSection)
    val aMax = maxOf(a.startSection, a.endSection)
    val bMin = minOf(b.startSection, b.endSection)
    val bMax = maxOf(b.startSection, b.endSection)
    return maxOf(aMin, bMin) <= minOf(aMax, bMax)
}

/**
 * Computes continuous Y pixel offset for a given minute of day, matching macOS yOffset.
 */
fun yOffsetForMinutes(
    minutes: Int,
    sections: List<SectionTime>,
    periodHeight: Float,
    periodSpacing: Float = 0f
): Float {
    val secTimes = sections.mapNotNull { s ->
        val sm = parseTimeToMinutes(s.startTime)
        val em = parseTimeToMinutes(s.endTime)
        if (sm != null && em != null) Triple(s.section, sm, em) else null
    }
    return yOffsetForPrecomputedMinutes(minutes, secTimes, periodHeight, periodSpacing)
}

private fun yOffsetForPrecomputedMinutes(
    minutes: Int,
    secTimes: List<Triple<Int, Int, Int>>,
    periodHeight: Float,
    periodSpacing: Float = 0f
): Float {
    if (secTimes.isEmpty()) return 0f

    val firstStart = secTimes.first().second
    val lastEnd = secTimes.last().third
    val totalSections = secTimes.size
    val stride = periodHeight + periodSpacing

    if (minutes <= firstStart) {
        return 0f
    }
    if (minutes >= lastEnd) {
        return (totalSections - 1) * stride + periodHeight
    }

    for (idx in secTimes.indices) {
        val yTop = idx * stride
        val yBottom = yTop + periodHeight
        val st = secTimes[idx]

        if (minutes in st.second..st.third) {
            val span = maxOf(1, st.third - st.second)
            val frac = (minutes - st.second).toFloat() / span
            return yTop + frac * periodHeight
        }

        if (idx + 1 < secTimes.size) {
            val nextSt = secTimes[idx + 1]
            if (minutes > st.third && minutes < nextSt.second) {
                val breakSpan = maxOf(1, nextSt.second - st.third)
                val frac = (minutes - st.third).toFloat() / breakSpan
                return yBottom + frac * periodSpacing
            }
        }
    }

    return (totalSections - 1) * stride + periodHeight
}

/**
 * Dynamically expands section list to accommodate early morning, late night events,
 * and custom section counts, aligning with macOS effectiveSections.
 */
fun buildEffectiveSectionTimes(
    sections: List<SectionTime>,
    occurrences: List<TimelineItem>
): List<SectionTime> {
    val base = if (sections.isNotEmpty()) {
        sections.sortedBy { it.section }
    } else {
        CourseDataManager.defaultSectionTimes()
    }
    val result = base.toMutableList()

    val baseFirstStart = parseTimeToMinutes(result.firstOrNull()?.startTime) ?: 480
    val baseLastEnd = parseTimeToMinutes(result.lastOrNull()?.endTime) ?: 1290
    var earliestStart = baseFirstStart
    var latestEnd = baseLastEnd

    for (item in occurrences) {
        if (item.isAllDay) continue
        val sm = parseTimeToMinutes(item.startTime)
        if (sm != null && sm < earliestStart) earliestStart = sm
        val em = parseTimeToMinutes(item.endTime)
        if (em != null && em > latestEnd) latestEnd = em
    }

    // Early morning section (section 0, "早")
    if (earliestStart < baseFirstStart) {
        val h = earliestStart / 60
        val m = earliestStart % 60
        val earlyStartStr = String.format(Locale.getDefault(), "%02d:%02d", h, m)
        result.add(0, SectionTime(0, earlyStartStr, result.first().startTime))
    }

    // Accommodate any course whose endSection is beyond the base section count (bounded).
    val maxOccurrenceSection = occurrences.filter { !it.isAllDay && it.endSection in 1..60 }
        .maxOfOrNull { it.endSection } ?: 0
    val lastRegularSec = result.filter { it.section in 1..89 }.lastOrNull()
    if (lastRegularSec != null && maxOccurrenceSection > lastRegularSec.section) {
        var currentSec = lastRegularSec.section
        var currentEnd = parseTimeToMinutes(lastRegularSec.endTime) ?: 1290
        val generatedCap = minOf(maxOccurrenceSection, 60, lastRegularSec.section + 24)
        while (currentSec < generatedCap) {
            currentSec += 1
            val nextStart = currentEnd + 10
            val nextEnd = nextStart + 45
            val sH = (nextStart / 60) % 24
            val sM = nextStart % 60
            val eH = (nextEnd / 60) % 24
            val eM = nextEnd % 60
            val sStr = String.format(Locale.getDefault(), "%02d:%02d", sH, sM)
            val eStr = String.format(Locale.getDefault(), "%02d:%02d", eH, eM)
            result.add(SectionTime(currentSec, sStr, eStr))
            currentEnd = nextEnd
        }
    }

    // Late night section (section 99, "晚")
    val updatedLastEnd = parseTimeToMinutes(result.lastOrNull()?.endTime) ?: 1290
    if (latestEnd > updatedLastEnd) {
        val lateEndStr = String.format(Locale.getDefault(), "%02d:%02d", latestEnd / 60, latestEnd % 60)
        result.add(SectionTime(99, result.last().endTime, lateEndStr))
    }

    return result
}

/**
 * Clusters courses of a day into groups of mutually overlapping courses.
 * Non-overlapping courses form 1-item clusters; overlapping courses form multi-item clusters.
 * Active current-week courses always take precedence. Non-current week courses are only
 * displayed if they do not overlap with any active course or schedule for the current week.
 */
fun clusterDayCourses(
    courses: List<TimelineItem>,
    dayOfWeek: Int,
    sectionTimes: List<SectionTime> = emptyList(),
    gridHeight: Float = 56f,
    periodSpacing: Float = 0f
): List<OverlapCluster> {
    if (courses.isEmpty()) return emptyList()

    val effectiveSections = if (sectionTimes.isNotEmpty()) {
        var sorted = true
        for (i in 1 until sectionTimes.size) {
            if (sectionTimes[i].section < sectionTimes[i - 1].section) {
                sorted = false
                break
            }
        }
        if (sorted) sectionTimes else sectionTimes.sortedBy { it.section }
    } else {
        CourseDataManager.defaultSectionTimes()
    }

    val secTimes = ArrayList<Triple<Int, Int, Int>>(effectiveSections.size)
    val sectionIndexByNumber = HashMap<Int, Int>(effectiveSections.size * 2)
    for (idx in effectiveSections.indices) {
        val sec = effectiveSections[idx]
        sectionIndexByNumber[sec.section] = idx
        val sm = parseTimeToMinutes(sec.startTime)
        val em = parseTimeToMinutes(sec.endTime)
        if (sm != null && em != null) {
            secTimes.add(Triple(sec.section, sm, em))
        }
    }

    val itemRangeMap = java.util.IdentityHashMap<TimelineItem, Pair<Int, Int>?>(courses.size * 2)
    fun cachedRange(item: TimelineItem): Pair<Int, Int>? {
        if (itemRangeMap.containsKey(item)) {
            return itemRangeMap[item]
        }
        val range = itemMinutesRange(item, effectiveSections)
        itemRangeMap[item] = range
        return range
    }

    // 1. Active courses (current-week, non-cancelled) suppress overlapping calendar events.
    //    If a course occupies a time slot, calendar events in that slot are hidden; if no course is present, they appear.
    val activeCourses = courses.filter { it.calendarEventId == null && it.isCurrentWeek && it.status != org.classflow.data.model.OccurrenceStatus.CANCELLED }
    val activeItems = courses.filter { item ->
        if (!item.isCurrentWeek) return@filter false
        if (item.calendarEventId != null) {
            val itemRange = cachedRange(item)
            if (activeCourses.any { course -> itemsOverlapRanges(item, itemRange, course, cachedRange(course)) }) {
                return@filter false
            }
        }
        true
    }
    val nonCurrentItems = courses.filter { !it.isCurrentWeek }

    // 2. Active items take absolute precedence for the current week view.
    // A non-current-week item is only displayed if it does NOT overlap with any active item this week.
    val displayableNonCurrent = mutableListOf<TimelineItem>()
    for (nonItem in nonCurrentItems) {
        val nonRange = cachedRange(nonItem)
        val overlapsActive = activeItems.any { active -> itemsOverlapRanges(nonItem, nonRange, active, cachedRange(active)) }
        if (!overlapsActive) {
            val overlapsExisting = displayableNonCurrent.any { existing -> itemsOverlapRanges(nonItem, nonRange, existing, cachedRange(existing)) }
            if (!overlapsExisting) {
                displayableNonCurrent.add(nonItem)
            }
        }
    }

    val displayCourses = (activeItems + displayableNonCurrent).sortedWith(
        compareBy(
            { cachedRange(it)?.first ?: (it.startSection * 60) },
            { cachedRange(it)?.second ?: (it.endSection * 60) }
        )
    )
    val clusters = mutableListOf<MutableList<TimelineItem>>()

    for (item in displayCourses) {
        val itemRange = cachedRange(item)
        var placed = false
        for (cluster in clusters) {
            val overlaps = cluster.any { other ->
                itemsOverlapRanges(item, itemRange, other, cachedRange(other))
            }
            if (overlaps) {
                cluster.add(item)
                placed = true
                break
            }
        }
        if (!placed) {
            clusters.add(mutableListOf(item))
        }
    }

    return clusters.map { list ->
        val sortedList = list.sortedWith(
            compareBy(
                { cachedRange(it)?.first ?: (it.startSection * 60) },
                { cachedRange(it)?.second ?: (it.endSection * 60) },
                { it.id }
            )
        )
        val minStart = sortedList.minOf { it.startSection }
        val maxEnd = sortedList.maxOf { it.endSection }

        fun itemVerticalRange(item: TimelineItem): Pair<Float, Float> {
            val r = cachedRange(item)
            if (r != null && r.second > r.first) {
                val yTop = yOffsetForPrecomputedMinutes(r.first, secTimes, gridHeight, periodSpacing)
                val yBottom = yOffsetForPrecomputedMinutes(r.second, secTimes, gridHeight, periodSpacing)
                return yTop to maxOf(yTop + 24f, yBottom)
            }
            val sIdx = sectionIndexByNumber[item.startSection]
                ?: maxOf(0, minOf(effectiveSections.size - 1, item.startSection - 1))
            val eIdx = sectionIndexByNumber[item.endSection]
                ?: maxOf(sIdx, minOf(effectiveSections.size - 1, item.endSection - 1))
            val yTop = sIdx * (gridHeight + periodSpacing)
            val span = maxOf(1, eIdx - sIdx + 1)
            val h = span * gridHeight + (span - 1) * periodSpacing
            return yTop to (yTop + maxOf(24f, h))
        }

        // Greedy interval colouring: courses that overlap get distinct side-by-side lanes.
        val laneEnds = mutableListOf<Int>()
        val laneByItemId = HashMap<String, Int>(sortedList.size * 2)
        for (item in sortedList) {
            val r = cachedRange(item)
            val startKey = r?.first ?: (item.startSection * 60)
            val endKey = r?.second ?: (item.endSection * 60)
            var lane = laneEnds.indexOfFirst { it <= startKey }
            if (lane < 0) {
                lane = laneEnds.size
                laneEnds.add(endKey)
            } else {
                laneEnds[lane] = endKey
            }
            laneByItemId[item.id] = lane
        }
        val laneCount = maxOf(1, laneEnds.size)

        val lanes = sortedList.map { item ->
            val (yTop, yBottom) = itemVerticalRange(item)
            CardLane(
                item = item,
                laneIndex = laneByItemId[item.id] ?: 0,
                laneCount = laneCount,
                topOffset = yTop,
                cardHeight = maxOf(24f, yBottom - yTop)
            )
        }
        val topOffset = lanes.minOfOrNull { it.topOffset } ?: 0f
        val bottomOffset = lanes.maxOfOrNull { it.topOffset + it.cardHeight } ?: topOffset
        val cardHeight = maxOf(24f, bottomOffset - topOffset)

        val stableKey = "day_${dayOfWeek}_sec_${minStart}_" + sortedList.map { it.courseId ?: it.id }.sorted().joinToString("_")
        OverlapCluster(
            key = stableKey,
            items = sortedList,
            minStartSection = minStart,
            maxEndSection = maxEnd,
            topOffset = topOffset,
            cardHeight = cardHeight,
            lanes = lanes
        )
    }
}

/**
 * Timetable grid canvas with accurate section axis, today column soft highlighting,
 * and slot click-to-add support, fully respecting user appearance settings.
 */
@Composable
fun TimetableCanvas(
    occurrences: List<TimelineItem>,
    scheduleEvents: List<CalendarEvent>,
    sectionTimes: List<SectionTime>,
    todayDateString: String,
    weekDates: List<String>,
    selectedWeek: Int,
    appSettings: AppSettings = AppSettings(),
    isDark: Boolean = false,
    isWallpaperDark: Boolean = true,
    activeSlotForAction: Pair<Int, Int>? = null,
    onDismissSlotAction: () -> Unit = {},
    onCourseClick: (TimelineItem) -> Unit,
    onScheduleClick: (CalendarEvent) -> Unit,
    onAddAtSlot: (dayOfWeek: Int, section: Int) -> Unit,
    onAddCourseAtSlot: (dayOfWeek: Int, section: Int) -> Unit = { _, _ -> },
    onAddScheduleAtSlot: (dayOfWeek: Int, section: Int) -> Unit = { _, _ -> },
    visibleDaysOverride: List<Int>? = null,
    horizontalScroll: ScrollState? = null,
    topCourseSelections: Map<String, String> = emptyMap(),
    onSelectTopCourse: (clusterKey: String, courseId: String) -> Unit = { _, _ -> },
    currentWeek: Int = selectedWeek
) {
    val layout = LocalAdaptiveLayout.current
    val accent = MaterialTheme.colorScheme.primary
    val effectiveSectionTimes = remember(sectionTimes, occurrences) {
        buildEffectiveSectionTimes(sectionTimes, occurrences)
    }
    val totalSections = effectiveSectionTimes.size
    val sectionHeight = appSettings.gridHeight.dp
    val rowSpacing = 4.dp
    val totalGridHeight = sectionHeight * totalSections.toFloat() + rowSpacing * maxOf(0, totalSections - 1).toFloat()

    val visibleDays = visibleDaysOverride ?: remember(appSettings.showWeekends, appSettings.showSaturday, appSettings.showSunday) {
        buildList {
            for (i in 1..5) add(i)
            if (appSettings.showWeekends && appSettings.showSaturday) add(6)
            if (appSettings.showWeekends && appSettings.showSunday) add(7)
        }
    }
    val isSingleDayView = visibleDaysOverride != null && visibleDaysOverride.size == 1

    val coursesByDay = remember(occurrences) { occurrences.groupBy { it.dayOfWeek } }

    val cardRadius = maxOf(6f, appSettings.cardCornerRadius).dp
    val todaySlotTint = if (isDark) Color.White.copy(alpha = 0.04f) else Color.Black.copy(alpha = 0.025f)
    val gridGuideColor = if (isDark) {
        Color.White.copy(alpha = 0.05f)
    } else {
        Color.Black.copy(alpha = if (appSettings.usePureColorBackground) 0.08f else 0.06f)
    }

    Row(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = layout.gridPadding.dp)
            .padding(top = 4.dp, bottom = if (layout.usesFloatingCapsule) 88.dp else 16.dp)
    ) {
        // 1. Left Section Axis with section numbers and start/end times aligned to grid rows
        Column(
            modifier = Modifier.width(layout.axisWidth.dp),
            verticalArrangement = Arrangement.spacedBy(rowSpacing)
        ) {
            for (secTime in effectiveSectionTimes) {
                Column(
                    modifier = Modifier
                        .height(sectionHeight)
                        .fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(1.dp, Alignment.CenterVertically)
                ) {
                    val numberColor = if (isWallpaperDark) Color.White.copy(alpha = 0.85f) else Color(0xFF1D1D1F).copy(alpha = 0.85f)
                    val startColor = if (isWallpaperDark) Color.White.copy(alpha = 0.85f) else Color(0xFF6E6E73).copy(alpha = 0.85f)
                    val endColor = if (isWallpaperDark) Color.White.copy(alpha = 0.65f) else Color(0xFF8E8E93).copy(alpha = 0.65f)
                    Text(
                        text = if (secTime.section <= 0) "早" else if (secTime.section >= 90) "晚" else secTime.section.toString(),
                        fontSize = 13.sp,
                        lineHeight = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = numberColor
                    )
                    if (appSettings.showSectionTimeInAxis) {
                        Text(
                            text = secTime.startTime,
                            fontSize = 8.5.sp,
                            lineHeight = 10.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Medium,
                            color = startColor
                        )
                        Text(
                            text = secTime.endTime,
                            fontSize = 8.5.sp,
                            lineHeight = 10.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Normal,
                            color = endColor
                        )
                    }
                }
            }
        }

        Spacer(modifier = Modifier.width(4.dp))

        // 2. Day Columns (weighted full width, lanes computed from actual column width)
        BoxWithConstraints(modifier = Modifier.weight(1f)) {
            val dayCount = visibleDays.size
            val columnGap = 4.dp
            val fontScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
            val columns = computeWeekGridColumns(
                availableWidthDp = maxWidth.value,
                dayCount = dayCount,
                minColumnWidthDp = if (layout.isCompact && fontScale <= 1.15f) 0f else 88f * fontScale,
                gapDp = columnGap.value
            )
            val columnWidth = columns.columnWidthDp.dp
            val useScroll = horizontalScroll != null && columns.needsHorizontalScroll
            Row(
                modifier = Modifier
                    .then(if (useScroll) Modifier.horizontalScroll(horizontalScroll!!) else Modifier)
                    .height(totalGridHeight),
                horizontalArrangement = Arrangement.spacedBy(columnGap)
            ) {
                for (dayIdx in visibleDays) {
                    val dateStr = if (dayIdx - 1 < weekDates.size) weekDates[dayIdx - 1] else ""
                    val isToday = dateStr == todayDateString
                    val dayCourses = coursesByDay[dayIdx] ?: emptyList()

                    Box(
                        modifier = Modifier
                            .width(columnWidth)
                            .height(totalGridHeight)
                    ) {
                        // Empty grid slot click targets, translucent slot base and guidelines
                        Column(
                            modifier = Modifier.fillMaxSize(),
                            verticalArrangement = Arrangement.spacedBy(rowSpacing)
                        ) {
                            for (secTime in effectiveSectionTimes) {
                                val sec = secTime.section
                                val isSlotActive = (activeSlotForAction == (dayIdx to sec))
                                val slotShape = RoundedCornerShape(cardRadius)
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(sectionHeight)
                                        .clip(slotShape)
                                        .background(if (isToday && !isSingleDayView) todaySlotTint else Color.Transparent)
                                        .then(
                                            if (appSettings.showGridGuideLines) {
                                                Modifier.border(0.5.dp, gridGuideColor, slotShape)
                                            } else Modifier
                                        )
                                        .clickable { onAddAtSlot(dayIdx, sec) }
                                ) {
                                    if (isSlotActive) {
                                        SlotActionMenu(
                                            expanded = true,
                                            dayOfWeek = dayIdx,
                                            section = sec,
                                            isDark = isDark,
                                            onDismiss = onDismissSlotAction,
                                            onAddCourse = onAddCourseAtSlot,
                                            onAddSchedule = onAddScheduleAtSlot
                                        )
                                    }
                                }
                            }
                        }

                        // Render side-by-side overlap lanes (macOS-identical lane geometry)
                        val clusters = remember(dayCourses, dayIdx, effectiveSectionTimes, appSettings.gridHeight) {
                            clusterDayCourses(dayCourses, dayIdx, effectiveSectionTimes, appSettings.gridHeight, 4f)
                        }
                        for (cluster in clusters) {
                            val lanes = if (cluster.lanes.isNotEmpty()) {
                                cluster.lanes
                            } else {
                                listOf(
                                    CardLane(
                                        item = cluster.items.first(),
                                        laneIndex = 0,
                                        laneCount = 1,
                                        topOffset = cluster.topOffset,
                                        cardHeight = cluster.cardHeight
                                    )
                                )
                            }
                            val laneGap = 2.dp
                            val anchorState = LocalMacPopoverAnchor.current
                            if (layout.isCompact && lanes.size > 1) {
                                // Phone columns are only ~45dp wide: cycling full-width cards keeps
                                // every overlapping item readable instead of side-by-side slivers.
                                var cycleIndex by remember(cluster.key) { mutableIntStateOf(0) }
                                val shownIndex = cycleIndex % lanes.size
                                val lane = lanes[shownIndex]
                                val itemKey = lane.item.id
                                CourseCard(
                                    item = lane.item,
                                    isActiveThisWeek = lane.item.isCurrentWeek,
                                    appSettings = appSettings,
                                    isDark = isDark,
                                    isSingleDayView = isSingleDayView,
                                    modifier = Modifier
                                        .offset(y = lane.topOffset.dp)
                                        .width(columnWidth)
                                        .height(lane.cardHeight.dp)
                                        .onGloballyPositioned { coords ->
                                            anchorState?.updateBounds(itemKey, coords.boundsInRoot())
                                        }
                                        .clickable {
                                            anchorState?.let { st ->
                                                st.boundsById[itemKey]?.let { st.bounds = it }
                                                st.preferBelow = false
                                            }
                                            onCourseClick(lane.item)
                                        }
                                )
                                Box(
                                    modifier = Modifier
                                        .offset(x = columnWidth - 21.dp, y = lane.topOffset.dp + 2.dp)
                                        .size(19.dp)
                                        .clip(CircleShape)
                                        .background(Color.Black.copy(alpha = 0.45f))
                                        .clickable { cycleIndex = (shownIndex + 1) % lanes.size },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "${shownIndex + 1}/${lanes.size}",
                                        fontSize = 7.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White,
                                        maxLines = 1
                                    )
                                }
                            } else {
                                for (lane in lanes) {
                                    val laneCount = maxOf(1, lane.laneCount)
                                    val cardWidth = (
                                        (columnWidth - laneGap * (laneCount - 1).toFloat()) / laneCount.toFloat()
                                    ).coerceAtLeast(20.dp)
                                    val xOffset = (cardWidth + laneGap) * lane.laneIndex.toFloat()
                                    val itemKey = lane.item.id
                                    CourseCard(
                                        item = lane.item,
                                        isActiveThisWeek = lane.item.isCurrentWeek,
                                        appSettings = appSettings,
                                        isDark = isDark,
                                        isSingleDayView = isSingleDayView,
                                        modifier = Modifier
                                            .offset(x = xOffset, y = lane.topOffset.dp)
                                            .width(cardWidth)
                                            .height(lane.cardHeight.dp)
                                            .onGloballyPositioned { coords ->
                                                anchorState?.updateBounds(itemKey, coords.boundsInRoot())
                                            }
                                            .clickable {
                                                anchorState?.let { st ->
                                                    st.boundsById[itemKey]?.let { st.bounds = it }
                                                    st.preferBelow = false
                                                }
                                                onCourseClick(lane.item)
                                            }
                                    )
                                }
                            }
                        }

                        // Current time indicator is its own 1 Hz leaf so the grid/cards do not
                        // recompose every minute.
                        if (isToday) {
                            CurrentTimeIndicator(
                                selectedWeek = selectedWeek,
                                currentWeek = currentWeek,
                                effectiveSectionTimes = effectiveSectionTimes,
                                gridHeight = appSettings.gridHeight,
                                accent = accent
                            )
                        }
                    }
                }
            }
        }
    }


}

@Composable
private fun CurrentTimeIndicator(
    selectedWeek: Int,
    currentWeek: Int,
    effectiveSectionTimes: List<SectionTime>,
    gridHeight: Float,
    accent: Color
) {
    if (selectedWeek != currentWeek) return
    val appForeground = AppForeground.isForeground
    val nowMinutes by produceState(
        initialValue = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) },
        appForeground
    ) {
        value = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }
        if (!appForeground) return@produceState
        while (true) {
            val waitMs = 60_000L - (System.currentTimeMillis() % 60_000L)
            delay(if (waitMs <= 0L) 60_000L else waitMs)
            value = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }
        }
    }
    val firstSectionStart = remember(effectiveSectionTimes) {
        effectiveSectionTimes.mapNotNull { parseTimeToMinutes(it.startTime) }.minOrNull() ?: 480
    }
    val lastSectionEnd = remember(effectiveSectionTimes) {
        effectiveSectionTimes.mapNotNull { parseTimeToMinutes(it.endTime) }.maxOrNull() ?: 1290
    }
    if (nowMinutes !in firstSectionStart..lastSectionEnd) return
    val nowY = yOffsetForMinutes(nowMinutes, effectiveSectionTimes, gridHeight, 4f)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .offset(y = (nowY - 3.5f).dp)
            .height(7.dp)
    ) {
        Box(
            modifier = Modifier
                .align(Alignment.CenterStart)
                .offset(x = (-3.5).dp)
                .size(7.dp)
                .clip(CircleShape)
                .background(accent)
        )
        Box(
            modifier = Modifier
                .align(Alignment.Center)
                .padding(start = 3.dp)
                .fillMaxWidth()
                .height(1.5.dp)
                .background(accent.copy(alpha = 0.85f))
        )
    }
}

/**
 * Dialog allowing users to select which course is displayed on top for overlapping slots.
 * Provides full control without relying on desktop swimlanes.
 */
@Composable
fun OverlapCoursePickerDialog(
    cluster: OverlapCluster,
    selectedCourseId: String?,
    isDark: Boolean,
    onDismiss: () -> Unit,
    onSelectTopCourse: (courseId: String) -> Unit,
    onCourseClick: (TimelineItem) -> Unit
) {
    val palette = org.classflow.ui.theme.ClassFlowTheme.colors
    val textPrimary = palette.textPrimary
    val textSecondary = palette.textSecondary
    val cardBg = palette.card

    org.classflow.ui.components.ClassFlowDialogFrame(
        onDismissRequest = onDismiss,
        maxWidth = 520.dp
    ) {
        org.classflow.ui.components.ClassFlowDialogHeader(
            title = "重叠安排选择 (${cluster.items.size} 项重叠)",
            subtitle = "第 ${cluster.minStartSection} - ${cluster.maxEndSection} 节存在时间重叠，点击选择置顶展示的安排：",
            isDark = palette.isDark,
            trailing = {
                org.classflow.ui.components.ClassFlowPillButton(
                    text = "完成",
                    onClick = onDismiss,
                    style = org.classflow.ui.components.ClassFlowPillStyle.Primary
                )
            }
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f, fill = false)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
                cluster.items.forEach { item ->
                    val itemId = item.courseId ?: item.id
                    val isTop = (itemId == selectedCourseId || item.id == selectedCourseId)
                    val itemColor = remember(item.color) { parseHexColor(item.color) }

                    Card(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .clickable { onSelectTopCourse(itemId) }
                            .border(
                                width = if (isTop) 1.5.dp else 0.5.dp,
                                color = if (isTop) MaterialTheme.colorScheme.primary else Color.Transparent,
                                shape = RoundedCornerShape(12.dp)
                            ),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(10.dp)
                                            .clip(androidx.compose.foundation.shape.CircleShape)
                                            .background(itemColor)
                                    )
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text(
                                        text = item.title,
                                        fontSize = 13.5.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }

                                if (item.isCurrentWeek) {
                                    Surface(
                                        shape = RoundedCornerShape(4.dp),
                                        color = MaterialTheme.colorScheme.tertiary.copy(alpha = 0.15f)
                                    ) {
                                        Text(
                                            text = "本周有课",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = MaterialTheme.colorScheme.tertiary,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                } else {
                                    Surface(
                                        shape = RoundedCornerShape(4.dp),
                                        color = Color.Gray.copy(alpha = 0.15f)
                                    ) {
                                        Text(
                                            text = "非本周",
                                            fontSize = 10.sp,
                                            color = textSecondary,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                }
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                item.location?.let {
                                    Text("@$it", fontSize = 11.5.sp, color = textSecondary)
                                }
                                item.teacher?.let {
                                    Text(it, fontSize = 11.5.sp, color = textSecondary)
                                }
                                Text(ScheduleFormLogic.sectionRangeLabel(item.startSection, item.endSection), fontSize = 11.5.sp, color = textSecondary)
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.End,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                TextButton(
                                    onClick = { onCourseClick(item) },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp)
                                ) {
                                    Text("查看详情", fontSize = 11.5.sp)
                                }

                                Spacer(modifier = Modifier.width(6.dp))

                                if (isTop) {
                                    Button(
                                        onClick = { /* already top */ },
                                        enabled = false,
                                        shape = RoundedCornerShape(8.dp),
                                        colors = ButtonDefaults.buttonColors(
                                            disabledContainerColor = MaterialTheme.colorScheme.primary.copy(alpha = 0.25f),
                                            disabledContentColor = MaterialTheme.colorScheme.primary
                                        ),
                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                    ) {
                                        Text("✓ 当前置顶", fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                                    }
                                } else {
                                    Button(
                                        onClick = { onSelectTopCourse(itemId) },
                                        shape = RoundedCornerShape(8.dp),
                                        colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary),
                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                    ) {
                                        Text("置顶此项", fontSize = 11.5.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                    }
                                }
                            }
                        }
                    }
                }
            }
    }
}

@Composable
private fun CourseCardStatusPill(text: String, color: Color) {
    Box(
        modifier = Modifier
            .clip(CircleShape)
            .background(color)
            .padding(horizontal = 4.dp, vertical = 1.5.dp)
    ) {
        Text(
            text = text,
            fontSize = 8.5.sp,
            lineHeight = 10.sp,
            fontWeight = FontWeight.Bold,
            color = Color.Black.copy(alpha = 0.88f),
            maxLines = 1
        )
    }
}

@Composable
private fun CourseConflictBadge() {
    Box(
        modifier = Modifier
            .size(13.dp)
            .clip(CircleShape)
            .background(Color(0xFFFF9500).copy(alpha = 0.92f))
            .border(0.75.dp, Color.White.copy(alpha = 0.75f), CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = "!",
            fontSize = 7.5.sp,
            lineHeight = 8.sp,
            fontWeight = FontWeight.Black,
            color = Color.White,
            maxLines = 1
        )
    }
}

/**
 * macOS parity course card:
 * - Flat card-color fill with a glass top highlight (no vertical card-color gradient).
 * - Respects border mode (default "none" draws no border), text alignment/centering,
 *   corner radius and font size settings.
 * - Calendar events render as pastel surfaces with a saturated leading bar.
 */
@Composable
fun CourseCard(
    item: TimelineItem,
    isActiveThisWeek: Boolean,
    appSettings: AppSettings = AppSettings(),
    isDark: Boolean = false,
    isSingleDayView: Boolean = false,
    modifier: Modifier = Modifier
) {
    val cardColor = remember(item.color) { parseHexColor(item.color) }
    val isCalendarEvent = item.calendarEventId != null && !item.isTask
    val baseOpacity = if (isActiveThisWeek) appSettings.cardOpacity else appSettings.cardOpacity * appSettings.nonCurrentWeekOpacityRatio
    val effectiveAlpha = if (isDark) minOf(baseOpacity, 0.82f) else baseOpacity

    val compactPhone = LocalAdaptiveLayout.current.isCompact && !isSingleDayView
    val compactTimeLayout = LocalAdaptiveLayout.current.isCompact
    val radius = maxOf(6f, appSettings.cardCornerRadius).dp
    val fontValue = appSettings.cardFontSize
    val effectiveFontValue = if (compactPhone) minOf(fontValue, 10.5f) else fontValue
    val fontSize = effectiveFontValue.sp
    val locationFontValue = if (compactPhone) {
        maxOf(8f, minOf(fontValue - 3.5f, 8.5f))
    } else {
        maxOf(9f, fontValue - 2.5f)
    }
    val locationFontSize = locationFontValue.sp
    val teacherFontSize = (if (compactPhone) maxOf(7.5f, minOf(fontValue - 4.5f, 8f)) else maxOf(8.5f, fontValue - 3.5f)).sp

    val horizontalCenter = appSettings.cardTextHorizontalCenter
    val verticalCenter = appSettings.cardTextVerticalCenter
    val textAlign = if (horizontalCenter) TextAlign.Center else TextAlign.Start
    val columnAlignment = if (horizontalCenter) Alignment.CenterHorizontally else Alignment.Start

    val isLight = remember(cardColor) { cardColor.isLight() }
    val preferredForeground = remember(cardColor) { cardColor.preferredForeground() }
    val effectiveTextColor = if (isCalendarEvent) {
        if (isDark) Color.White.copy(alpha = 0.95f) else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.90f)
    } else when {
        appSettings.cardTextBlendCardColor -> {
            if (isLight || (!isDark && effectiveAlpha < 0.55f)) preferredForeground else Color.White.copy(alpha = 0.95f)
        }
        appSettings.cardTextColorMode == "light" -> Color.White
        appSettings.cardTextColorMode == "dark" -> Color.Black.copy(alpha = 0.85f)
        else -> {
            if (!isDark && (isLight || effectiveAlpha < 0.55f)) {
                if (isActiveThisWeek) preferredForeground else preferredForeground.copy(alpha = 0.84f)
            } else if (isDark && isLight) {
                if (effectiveAlpha < 0.55f || !isActiveThisWeek) Color.White.copy(alpha = 0.90f) else preferredForeground
            } else {
                if (isActiveThisWeek) Color.White.copy(alpha = 0.96f) else Color.White.copy(alpha = 0.80f)
            }
        }
    }

    val secondaryTextColor = if (isCalendarEvent) {
        if (isDark) Color.White.copy(alpha = 0.72f) else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
    } else {
        effectiveTextColor.copy(alpha = 0.82f)
    }

    val borderColor = when (appSettings.cardBorderColorMode) {
        "cardColor" -> if (isDark) cardColor.copy(alpha = 0.70f) else cardColor
        "subtle" -> if (isDark) Color.White.copy(alpha = 0.20f) else Color.White.copy(alpha = 0.35f)
        else -> Color.Transparent
    }
    val eventBorderColor = cardColor.copy(alpha = if (isDark) 0.28f else 0.16f)
    val shape = RoundedCornerShape(radius)
    val cardFill = if (isCalendarEvent) {
        cardColor.copy(alpha = if (isDark) 0.30f else 0.16f)
    } else {
        cardColor.copy(alpha = effectiveAlpha)
    }
    val borderWidth = when {
        isCalendarEvent -> if (appSettings.cardUseDottedBorder) 1.2.dp else 0.5.dp
        appSettings.cardBorderColorMode == "none" -> 0.dp
        appSettings.cardUseDottedBorder -> 1.2.dp
        else -> 0.5.dp
    }
    val effectiveBorderColor = if (isCalendarEvent) eventBorderColor else borderColor

    Box(
        modifier = modifier
            .clip(shape)
            .background(cardFill)
            .then(
                if (borderWidth > 0.dp && (isCalendarEvent || appSettings.cardBorderColorMode != "none")) {
                    Modifier.border(borderWidth, effectiveBorderColor, shape)
                } else Modifier
            )
    ) {
        if (isCalendarEvent) {
            // Leading saturated color bar, inset by 1.5dp top/bottom
            Box(
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .padding(vertical = 1.5.dp)
                    .width(3.dp)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(1.5.dp))
                    .background(cardColor)
            )
        } else {
            // Soft glass top highlight spanning about half the card height
            Box(
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .fillMaxWidth()
                    .fillMaxHeight(0.5f)
                    .background(
                        Brush.verticalGradient(
                            colors = listOf(
                                Color.White.copy(alpha = if (isDark) 0.08f else 0.18f),
                                Color.Transparent
                            )
                        )
                    )
            )
        }

        BoxWithConstraints(
            modifier = Modifier.fillMaxSize(),
            contentAlignment = if (verticalCenter) Alignment.Center else Alignment.TopStart
        ) {
            val cardHeight = maxHeight
            val titleMaxLines = if (compactPhone) {
                when {
                    cardHeight < 56.dp -> 1
                    cardHeight < 90.dp -> if (appSettings.showTimeInCard) 2 else 3
                    else -> 6
                }
            } else if (isSingleDayView) {
                when {
                    cardHeight < 75.dp -> 1
                    cardHeight < 120.dp -> 2
                    else -> 4
                }
            } else {
                if (cardHeight < 55.dp) 1 else 4
            }
            val paddingStart = if (isCalendarEvent) {
                if (compactPhone) 5.dp else 10.dp
            } else {
                if (compactPhone) 2.dp else 7.dp
            }
            val paddingEnd = if (compactPhone) 2.dp else 7.dp
            val verticalPadding = if (compactPhone) 3.dp else if (isCalendarEvent) 5.dp else 6.dp
            val contentSpacing = if (compactPhone) 1.5.dp else if (isCalendarEvent) 2.dp else 3.dp

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(
                        start = paddingStart,
                        end = paddingEnd,
                        top = verticalPadding,
                        bottom = verticalPadding
                    ),
                horizontalAlignment = columnAlignment,
                verticalArrangement = Arrangement.spacedBy(contentSpacing)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.Top,
                    horizontalArrangement = if (horizontalCenter) {
                        Arrangement.Center
                    } else {
                        Arrangement.Start
                    }
                ) {
                    Text(
                        text = item.title,
                        fontSize = fontSize,
                        lineHeight = (effectiveFontValue + 2.2f).sp,
                        fontWeight = if (isCalendarEvent) FontWeight.SemiBold else FontWeight.Bold,
                        color = effectiveTextColor,
                        textAlign = textAlign,
                        textDecoration = if (item.status == org.classflow.data.model.OccurrenceStatus.CANCELLED) TextDecoration.LineThrough else TextDecoration.None,
                        maxLines = titleMaxLines,
                        overflow = TextOverflow.Ellipsis,
                        modifier = if (horizontalCenter) Modifier else Modifier.weight(1f)
                    )
                    if (item.hasConflict && !compactPhone) {
                        if (horizontalCenter) Spacer(modifier = Modifier.width(3.dp))
                        CourseConflictBadge()
                    }
                    when (item.status) {
                        org.classflow.data.model.OccurrenceStatus.CANCELLED ->
                            CourseCardStatusPill("已停", MaterialTheme.colorScheme.error.copy(alpha = 0.92f))
                        org.classflow.data.model.OccurrenceStatus.RESCHEDULED ->
                            CourseCardStatusPill("调课", Color(0xFFF59E0B).copy(alpha = 0.92f))
                        else -> Unit
                    }
                }

                if (appSettings.showLocationInCard && !item.location.isNullOrBlank()) {
                    val location = item.location ?: ""
                    val locText = if (appSettings.showAtPrefixForRoom) "@$location" else location
                    Text(
                        text = locText,
                        fontSize = locationFontSize,
                        lineHeight = (locationFontValue + 1.2f).sp,
                        fontWeight = FontWeight.Medium,
                        color = secondaryTextColor,
                        textAlign = textAlign,
                        maxLines = if (compactPhone && cardHeight >= 90.dp) 2 else 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.fillMaxWidth()
                    )
                }

                if ((if (compactPhone) cardHeight >= 90.dp else cardHeight >= 75.dp) && appSettings.showTeacherInCard && !item.teacher.isNullOrBlank()) {
                    Text(
                        text = item.teacher ?: "",
                        fontSize = teacherFontSize,
                        lineHeight = (teacherFontSize.value + 1.2f).sp,
                        fontWeight = FontWeight.Normal,
                        color = secondaryTextColor.copy(alpha = 0.90f),
                        textAlign = textAlign,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.fillMaxWidth()
                    )
                }

                if (isCalendarEvent) {
                    val eventTimeVisible = appSettings.showTimeInCard &&
                        cardHeight >= 44.dp &&
                        !item.startTime.isNullOrBlank() && !item.endTime.isNullOrBlank()
                    if (eventTimeVisible) {
                        Text(
                            text = if (compactPhone) item.startTime ?: "" else "${item.startTime}-${item.endTime}",
                            fontSize = if (compactPhone) 7.5.sp else 9.sp,
                            lineHeight = if (compactPhone) 9.sp else 11.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Medium,
                            color = secondaryTextColor,
                            textAlign = textAlign,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                } else {
                    val courseTimeVisible = appSettings.showTimeInCard &&
                        cardHeight >= (if (compactTimeLayout) 48.dp else 85.dp) &&
                        !item.startTime.isNullOrBlank() && !item.endTime.isNullOrBlank()
                    if (courseTimeVisible) {
                        Text(
                            text = if (compactPhone) item.startTime ?: "" else "${item.startTime}-${item.endTime}",
                            fontSize = if (compactPhone) 7.5.sp else 8.5.sp,
                            lineHeight = if (compactPhone) 9.5.sp else 10.5.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Medium,
                            color = secondaryTextColor.copy(alpha = 0.85f),
                            textAlign = textAlign,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }

                if (appSettings.showNotesInCard && cardHeight >= 95.dp && !item.notes.isNullOrBlank()) {
                    Text(
                        text = item.notes ?: "",
                        fontSize = 8.5.sp,
                        lineHeight = 10.5.sp,
                        color = secondaryTextColor.copy(alpha = 0.75f),
                        textAlign = textAlign,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }
        }
    }
}

@Composable
private fun AllDayEventsRow(
    items: List<TimelineItem>,
    visibleDays: List<Int>,
    weekDates: List<String>,
    isWallpaperDark: Boolean,
    onCourseClick: (TimelineItem) -> Unit,
    horizontalScroll: ScrollState? = null
) {
    if (items.isEmpty()) return
    val layout = LocalAdaptiveLayout.current
    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val fontScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
        val dayAreaWidthDp = (maxWidth.value - layout.gridPadding * 2f - layout.axisWidth - 4f).coerceAtLeast(0f)
        val columns = computeWeekGridColumns(
            availableWidthDp = dayAreaWidthDp,
            dayCount = visibleDays.size,
            minColumnWidthDp = if (layout.isCompact && fontScale <= 1.15f) 0f else 88f * fontScale
        )
        val useScroll = horizontalScroll != null && columns.needsHorizontalScroll
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = layout.gridPadding.dp)
                .padding(vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Box(
                modifier = Modifier
                    .width(layout.axisWidth.dp)
                    .heightIn(min = 20.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "全天",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (isWallpaperDark) Color.White.copy(alpha = 0.75f) else Color(0xFF6E6E73)
                )
            }
            Box(modifier = Modifier.weight(1f).clipToBounds()) {
                Row(
                    modifier = if (useScroll) {
                        Modifier.horizontalScroll(horizontalScroll!!)
                    } else {
                        Modifier
                    },
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    for (dayIdx in visibleDays) {
                        val dayItems = items.filter { it.dayOfWeek == dayIdx }
                        Column(
                            modifier = Modifier.width(columns.columnWidthDp.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            val anchorState = LocalMacPopoverAnchor.current
                            dayItems.forEach { item ->
                                val itemColor = remember(item.color) { parseHexColor(item.color) }
                                val textColor = itemColor.preferredForeground()
                                val itemId = item.id
                                Surface(
                                    onClick = {
                                        anchorState?.let { st ->
                                            st.boundsById[itemId]?.let { st.bounds = it }
                                            st.preferBelow = true
                                        }
                                        onCourseClick(item)
                                    },
                                    shape = RoundedCornerShape(5.dp),
                                    color = itemColor,
                                    tonalElevation = 0.dp,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .heightIn(min = 36.dp)
                                        .onGloballyPositioned { coords ->
                                            anchorState?.updateBounds(itemId, coords.boundsInRoot())
                                        }
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .heightIn(min = 36.dp),
                                        contentAlignment = Alignment.CenterStart
                                    ) {
                                        Text(
                                            text = item.title,
                                            fontSize = if (layout.isCompact) 9.sp else 10.5.sp,
                                            lineHeight = if (layout.isCompact) 10.sp else 12.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textColor,
                                            maxLines = if (layout.isCompact) 3 else 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.padding(horizontal = if (layout.isCompact) 2.dp else 8.dp)
                                        )
                                    }
                                }
                            }
                            if (dayItems.isEmpty()) {
                                Spacer(modifier = Modifier.height(14.dp))
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * Day View (日视图): Chronological linear timeline of courses and schedules.
 */
@Composable
fun DayViewTimeline(
    occurrences: List<TimelineItem>,
    scheduleEvents: List<CalendarEvent>,
    todayDateString: String,
    isDark: Boolean = false,
    isWallpaperDark: Boolean = false,
    onCourseClick: (TimelineItem) -> Unit,
    onScheduleClick: (CalendarEvent) -> Unit
) {
    val sortedItems = occurrences.sortedBy { it.startSection }
    val isHighContrastDark = isDark || isWallpaperDark
    val cardBg = if (isHighContrastDark) Color(0xFF1C1C1E).copy(alpha = 0.90f) else Color.White.copy(alpha = 0.94f)
    val cardBorder = androidx.compose.foundation.BorderStroke(1.dp, if (isHighContrastDark) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.08f))
    val titleColor = if (isHighContrastDark) Color(0xFFF5F5F7) else Color(0xFF1D1D1F)
    val subtextColor = if (isHighContrastDark) Color(0xFFA1A1A6) else Color(0xFF6E6E73)
    val headerColor = if (isHighContrastDark) Color.White else Color(0xFF1D1D1F)

    if (sortedItems.isEmpty() && scheduleEvents.isEmpty()) {
        Box(
            modifier = Modifier.fillMaxSize(),
            contentAlignment = Alignment.Center
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(
                    Icons.Default.Book,
                    contentDescription = null,
                    tint = subtextColor.copy(alpha = 0.5f),
                    modifier = Modifier.size(48.dp)
                )
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = "今日无课程或日程安排",
                    color = subtextColor,
                    fontSize = 14.sp
                )
            }
        }
    } else {
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(
                    start = 16.dp,
                    top = 16.dp,
                    end = 16.dp,
                    bottom = if (LocalAdaptiveLayout.current.usesFloatingCapsule) 88.dp else 16.dp
                ),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                Text(
                    text = "今日安排",
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold,
                    color = headerColor
                )
            }

            items(sortedItems, key = { it.id }) { item ->
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onCourseClick(item) },
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = cardBorder
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .width(4.dp)
                                .height(40.dp)
                                .clip(RoundedCornerShape(2.dp))
                                .background(parseHexColor(item.color))
                        )

                        Spacer(modifier = Modifier.width(14.dp))

                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = item.title,
                                fontWeight = FontWeight.Bold,
                                fontSize = 15.sp,
                                color = titleColor
                            )
                            Spacer(modifier = Modifier.height(4.dp))
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                item.location?.let { loc ->
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Icon(Icons.Default.LocationOn, contentDescription = null, modifier = Modifier.size(13.dp), tint = subtextColor)
                                        Spacer(modifier = Modifier.width(2.dp))
                                        Text(loc, fontSize = 12.sp, color = subtextColor)
                                    }
                                }
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.AccessTime, contentDescription = null, modifier = Modifier.size(13.dp), tint = subtextColor)
                                    Spacer(modifier = Modifier.width(2.dp))
                                    Text("${ScheduleFormLogic.sectionRangeLabel(item.startSection, item.endSection, spaced = true)} (${item.startTime})", fontSize = 12.sp, color = subtextColor)
                                }
                            }
                        }
                    }
                }
            }

            items(scheduleEvents, key = { it.id }) { evt ->
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onScheduleClick(evt) },
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = cardBorder
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .width(4.dp)
                                .height(40.dp)
                                .clip(RoundedCornerShape(2.dp))
                                .background(parseHexColor(evt.color))
                        )

                        Spacer(modifier = Modifier.width(14.dp))

                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = evt.title,
                                fontWeight = FontWeight.Bold,
                                fontSize = 15.sp,
                                color = titleColor
                            )
                            Spacer(modifier = Modifier.height(4.dp))
                            Text(
                                text = "${evt.startTime} ~ ${evt.endTime}${evt.location?.let { " · $it" } ?: ""}",
                                fontSize = 12.sp,
                                color = subtextColor
                            )
                        }
                    }
                }
            }
        }
    }
}
