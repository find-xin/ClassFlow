package org.classflow.widgets

import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.*
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.WidgetData
import org.classflow.data.local.WidgetDataManager
import org.classflow.data.local.WidgetOccurrence
import org.classflow.ui.MainActivity
import java.util.Calendar
import java.util.Locale

internal data class WeekWidgetFrame(
    val weekDates: List<Pair<Int, Int>>,
    val monthStr: String,
    val dayDates: List<String>,
    val weekRange: String,
    val todayIdx: Int,
    val todayWeekday: Int,
    val todayDateStr: String,
    val todayMonth: Int,
    val todayDay: Int,
    val todayWeekdayName: String,
    val nowMinutes: Int
)

internal fun weekWidgetFrame(nowCal: Calendar = Calendar.getInstance()): WeekWidgetFrame {
    val cal = Calendar.getInstance()
    cal.timeInMillis = nowCal.timeInMillis
    cal.firstDayOfWeek = Calendar.MONDAY
    cal.set(Calendar.DAY_OF_WEEK, Calendar.MONDAY)
    val weekDates = mutableListOf<Pair<Int, Int>>()
    repeat(7) {
        weekDates.add((cal.get(Calendar.MONTH) + 1) to cal.get(Calendar.DAY_OF_MONTH))
        cal.add(Calendar.DAY_OF_MONTH, 1)
    }
    val todayIdx = when (nowCal.get(Calendar.DAY_OF_WEEK)) {
        Calendar.MONDAY -> 0
        Calendar.TUESDAY -> 1
        Calendar.WEDNESDAY -> 2
        Calendar.THURSDAY -> 3
        Calendar.FRIDAY -> 4
        Calendar.SATURDAY -> 5
        Calendar.SUNDAY -> 6
        else -> 0
    }
    val todayMonth = nowCal.get(Calendar.MONTH) + 1
    val todayDay = nowCal.get(Calendar.DAY_OF_MONTH)
    return WeekWidgetFrame(
        weekDates = weekDates,
        monthStr = weekDates.first().first.toString(),
        dayDates = weekDates.map { it.second.toString() },
        weekRange = "${weekDates.first().first}/${weekDates.first().second} – ${weekDates.last().first}/${weekDates.last().second}",
        todayIdx = todayIdx,
        todayWeekday = todayIdx + 1,
        todayDateStr = java.time.LocalDate.now().toString(),
        todayMonth = todayMonth,
        todayDay = todayDay,
        todayWeekdayName = weekdayFullName(todayIdx),
        nowMinutes = nowCal.get(Calendar.HOUR_OF_DAY) * 60 + nowCal.get(Calendar.MINUTE)
    )
}

internal val DEFAULT_WIDGET_SECTION_TIMES: List<Pair<String, String>> = listOf(
    "1" to "08:30\n09:15",
    "2" to "09:20\n10:05",
    "3" to "10:15\n11:00",
    "4" to "11:05\n11:50",
    "5" to "14:30\n15:15",
    "6" to "15:20\n16:05",
    "7" to "16:20\n17:05",
    "8" to "17:10\n17:55",
    "9" to "19:00\n19:45",
    "10" to "19:55\n20:40",
    "11" to "20:45\n21:30",
    "12" to "21:35\n22:20"
)

internal fun widgetSectionTimes(widgetData: WidgetData): List<Pair<String, String>> =
    if (widgetData.sectionTimes.isNotEmpty()) widgetData.sectionTimes else DEFAULT_WIDGET_SECTION_TIMES

/** Observe the shared widget invalidation flow so an active Glance session reloads settings/data. */
@Composable
internal fun widgetRevision(): Long {
    val state = androidx.compose.runtime.produceState(NextClassWidgetRefresh.revision.value) {
        NextClassWidgetRefresh.revision.collect { value = it }
    }
    return state.value
}

internal fun widgetThemeIsDark(context: Context, themeMode: String): Boolean {
    val systemDark =
        (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    return when (themeMode) {
        "dark" -> true
        "light" -> false
        else -> systemDark
    }
}

/**
 * Large (4x4) Glance widget matching macOS Large:
 * smart mode shows the WakeUp-style week strip plus today list; coursesOnly/focusedGrid use a full-width grid.
 */
class LargeWeekTimetableGlanceWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            widgetRevision()
            val settings = SettingsManager.loadSettings(context)
            val widgetData = WidgetDataManager.loadWidgetData(context)
            val isDark = widgetThemeIsDark(context, settings.themeMode)
            val displayMode = WidgetDisplayMode.normalize(settings.widgetWeekDisplayMode)
            val timeRangeMode = WidgetDisplayMode.normalizeTimeRange(settings.widgetWeekTimeRangeMode)
            val allSectionTimes = widgetSectionTimes(widgetData)
            val enrichedData = widgetData.copy(sectionTimes = allSectionTimes)
            val frame = weekWidgetFrame()
            val availableWidth = LocalSize.current.width.value
            val availableHeight = LocalSize.current.height.value
            val contentWidth = (availableWidth - 20f).coerceAtLeast(44f)
            val contentHeight = (availableHeight - 20f).coerceAtLeast(40f)
            val compactWidth = availableWidth < 288f

            val containerBg = WidgetPalette.container(isDark)
            val titleColor = WidgetPalette.primary(isDark)
            val subtextColor = WidgetPalette.secondary(isDark)
            val badgeColor = WidgetPalette.badge(isDark)
            val badgeInk = WidgetPalette.badgeInk(isDark)
            val chipBg = WidgetPalette.chipBackground(isDark)

            val todayItems = WidgetDisplayMode.todayItems(enrichedData, frame.todayDateStr, frame.todayWeekday)
            val weekTitle = "第${widgetData.currentWeek}周 · ${frame.todayWeekdayName}"
            val subtitle = "${frame.weekRange} · ${widgetData.semesterName.ifEmpty { "ClassFlow" }}"

            Box(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .appWidgetBackground()
                    .cornerRadius(24.dp)
                    .background(containerBg)
                    .clickable(actionStartActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)))
                    .padding(10.dp)
            ) {
                if (displayMode == WidgetDisplayMode.SMART) {
                    val allCourses = todayItems.isNotEmpty() && todayItems.all { !it.isSchedule }
                    val badgeText = if (allCourses) "今日 ${todayItems.size} 节" else "今日 ${todayItems.size} 项"
                    val activeToday = WidgetDisplayMode
                        .suppressEventsOverlappingCourses(todayItems, allSectionTimes)
                        .filter { item ->
                            val range = WidgetDisplayMode.resolveItemRange(item, allSectionTimes)
                            range == null || range.last > frame.nowMinutes
                        }
                    val maxRows = when {
                        contentHeight >= 300f -> 5
                        contentHeight >= 245f -> 4
                        contentHeight >= 190f -> 3
                        else -> 2
                    }
                    val rowRadius = minOf(8f, maxOf(5f, settings.cardCornerRadius + 1f))

                    Column(modifier = GlanceModifier.fillMaxSize()) {
                        WeekTopHeader(
                            weekTitle = weekTitle,
                            subtitle = subtitle,
                            badge = badgeText,
                            titleColor = titleColor,
                            subtextColor = subtextColor,
                            chipBg = chipBg,
                            compact = compactWidth
                        )
                        Spacer(GlanceModifier.height(if (compactWidth) 3.dp else 5.dp))
                        LargeWeekStrip(
                            data = enrichedData,
                            frame = frame,
                            isDark = isDark,
                            titleColor = titleColor,
                            subtextColor = subtextColor,
                            badgeColor = badgeColor,
                            badgeInk = badgeInk,
                            compact = compactWidth
                        )
                        Spacer(GlanceModifier.height(5.dp))
                        SmartTodayPane(
                            context = context,
                            todayItems = activeToday,
                            sectionTimes = allSectionTimes,
                            nowMinutes = frame.nowMinutes,
                            isDark = isDark,
                            titleColor = titleColor,
                            subtextColor = subtextColor,
                            containerBg = containerBg,
                            maxRows = maxRows,
                            cornerRadius = rowRadius,
                            showAtPrefixForRoom = settings.showAtPrefixForRoom,
                            compact = compactWidth,
                            emptyTitle = "今日暂无课程或日程",
                            emptySubtitle = "上方周条可一览本周课程分布",
                            showEmptySun = true,
                            remainingSuffix = if (allCourses) "节课" else "项日程",
                            modifier = GlanceModifier.fillMaxWidth().defaultWeight()
                        )
                    }
                } else {
                    val gridData = WidgetDisplayMode.filterDataForMode(enrichedData, displayMode, frame.nowMinutes)
                    val minuteWindow = WidgetDisplayMode.gridMinuteWindow(
                        items = gridData.items,
                        mode = displayMode,
                        sectionTimes = allSectionTimes,
                        timeRangeMode = timeRangeMode,
                        nowMinutes = frame.nowMinutes
                    )
                    val layout = androidx.compose.runtime.remember(gridData, minuteWindow) {
                        WidgetWeekLayout.build(gridData, minuteWindow = minuteWindow, proportional = true)
                    }
                    val courseCount = gridData.items.count { !it.isSchedule }
                    val badgeText = when (displayMode) {
                        WidgetDisplayMode.COURSES_ONLY -> "本周 $courseCount 节"
                        WidgetDisplayMode.FOCUSED_GRID -> WidgetDisplayMode.focusedWindowLabel(frame.nowMinutes)
                        else -> "本周 ${gridData.items.size} 项"
                    }
                    val gridHeight = (contentHeight - 62f).coerceAtLeast(40f)

                    Column(modifier = GlanceModifier.fillMaxSize()) {
                        WeekTopHeader(
                            weekTitle = weekTitle,
                            subtitle = subtitle,
                            badge = badgeText,
                            titleColor = titleColor,
                            subtextColor = subtextColor,
                            chipBg = chipBg,
                            compact = false
                        )
                        Spacer(GlanceModifier.height(4.dp))
                        WeekHeaderRow(
                            monthStr = frame.monthStr,
                            dayDates = frame.dayDates,
                            todayIdx = frame.todayIdx,
                            isDark = isDark,
                            headerMonthColor = titleColor,
                            subtextColor = subtextColor,
                            badgeColor = badgeColor,
                            badgeInk = badgeInk,
                            todayTint = WidgetPalette.todayHeaderCellTint(isDark),
                            compact = false,
                            highlightTodayCell = false
                        )
                        Spacer(GlanceModifier.height(4.dp))
                        if (gridData.items.isEmpty()) {
                            Box(
                                modifier = GlanceModifier.fillMaxWidth().height(gridHeight.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = when (displayMode) {
                                        WidgetDisplayMode.COURSES_ONLY -> "本周暂无课程"
                                        WidgetDisplayMode.FOCUSED_GRID -> "当前时段暂无课程安排"
                                        else -> "本周暂无课程安排"
                                    },
                                    style = TextStyle(
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ColorProvider(subtextColor)
                                    ),
                                    maxLines = 1
                                )
                            }
                        } else {
                            WeekTimelineBoard(
                                context = context,
                                layout = layout,
                                width = contentWidth,
                                height = gridHeight,
                                axisColor = subtextColor.copy(alpha = 0.85f),
                                isDark = isDark,
                                containerBg = containerBg,
                                todayIdx = frame.todayIdx,
                                columnTint = WidgetPalette.columnTint(isDark),
                                todayColumnTint = WidgetPalette.todayColumnTint(isDark),
                                nowMinutes = frame.nowMinutes,
                                cardOpacity = settings.cardOpacity,
                                cardCornerRadius = settings.cardCornerRadius,
                                showAtPrefixForRoom = settings.showAtPrefixForRoom,
                                dense = true
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LargeWeekStrip(
    data: WidgetData,
    frame: WeekWidgetFrame,
    isDark: Boolean,
    titleColor: Color,
    subtextColor: Color,
    badgeColor: Color,
    badgeInk: Color,
    compact: Boolean = false
) {
    val dayNames = listOf("一", "二", "三", "四", "五", "六", "日")
    val weekItems = data.items
        .filter {
            it.isCurrentWeek &&
                it.dayOfWeek in 1..7 &&
                (it.weekNumber == data.currentWeek || it.weekNumber == 0)
        }
        .sortedWith(compareBy<WidgetOccurrence> { WidgetWeekLayout.minutes(it.startTime) ?: (it.startSection * 60) }.thenBy { it.id })
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .height(if (compact) 42.dp else 48.dp)
            .background(WidgetPalette.stripBackground(isDark))
            .cornerRadius(9.dp)
            .padding(horizontal = 3.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        dayNames.forEachIndexed { idx, name ->
            val isToday = idx == frame.todayIdx
            val dayItems = weekItems.filter { it.dayOfWeek == idx + 1 }
            val courseColors = dayItems.filter { !it.isSchedule }.map { it.colorHex }.distinct().take(3)
            val hasEvents = dayItems.any { it.isSchedule }
            val cellBase = GlanceModifier.defaultWeight().fillMaxHeight()
            val cellModifier = if (isToday) {
                cellBase.background(WidgetPalette.todayHeaderCellTint(isDark)).cornerRadius(7.dp)
            } else cellBase
            Column(
                modifier = cellModifier.padding(vertical = 2.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = name,
                    style = TextStyle(
                        fontSize = if (compact) 8f.sp else 8.6.sp,
                        fontWeight = if (isToday) FontWeight.Bold else FontWeight.Medium,
                        color = ColorProvider(if (isToday) titleColor else subtextColor.copy(alpha = 0.85f))
                    ),
                    maxLines = 1
                )
                Spacer(GlanceModifier.height(1.dp))
                if (isToday) {
                    Box(
                        modifier = GlanceModifier
                            .width(if (compact) 14.dp else 16.dp)
                            .height(if (compact) 14.dp else 16.dp)
                            .background(badgeColor)
                            .cornerRadius(5.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = frame.dayDates.getOrElse(idx) { "" },
                            style = TextStyle(
                                fontSize = if (compact) 8.2f.sp else 8.8.sp,
                                fontWeight = FontWeight.Bold,
                                color = ColorProvider(badgeInk)
                            ),
                            maxLines = 1
                        )
                    }
                } else {
                    Box(
                        modifier = GlanceModifier.height(if (compact) 14.dp else 16.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = frame.dayDates.getOrElse(idx) { "" },
                            style = TextStyle(
                                fontSize = if (compact) 8.2f.sp else 8.8.sp,
                                color = ColorProvider(subtextColor.copy(alpha = 0.82f))
                            ),
                            maxLines = 1
                        )
                    }
                }
                Spacer(GlanceModifier.height(2.dp))
                Row(
                    modifier = GlanceModifier.height(4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (courseColors.isNotEmpty()) {
                        courseColors.forEachIndexed { dotIndex, hex ->
                            if (dotIndex > 0) Spacer(GlanceModifier.width(2.dp))
                            Box(
                                modifier = GlanceModifier
                                    .width(4.dp)
                                    .height(4.dp)
                                    .background(widgetHexColor(hex))
                                    .cornerRadius(50.dp)
                            ) {}
                        }
                    } else if (hasEvents) {
                        Box(
                            modifier = GlanceModifier
                                .width(3.5.dp)
                                .height(3.5.dp)
                                .background(subtextColor.copy(alpha = 0.4f))
                                .cornerRadius(50.dp)
                        ) {}
                    } else {
                        Box(modifier = GlanceModifier.width(4.dp).height(4.dp)) {}
                    }
                }
            }
        }
    }
}
