package org.classflow.ui.study

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PieChart
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import org.classflow.data.model.FocusRecord
import org.classflow.data.model.StudyTask
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.rememberTodayLocalDate
import org.classflow.ui.theme.ClassFlowTheme
import java.text.SimpleDateFormat
import java.util.*

// -------------------------------------------------------------
// Statistics & Heatmap Card (macOS PomodoroStatisticsView Parity)
// -------------------------------------------------------------
enum class TrendPeriod(val label: String) {
    PAST_7_DAYS("近7天"),
    WEEKLY("按周趋势"),
    MONTHLY("按月趋势")
}

enum class DonutTimeRange(val label: String) {
    WEEK("7天"),
    MONTH("30天"),
    YEAR("按年"),
    ALL("全部")
}

data class DayHeatInfo(
    val dateKey: String,
    val minutes: Int,
    val count: Int
)

data class TrendPoint(
    val id: String,
    val label: String,
    val minutes: Int,
    val count: Int,
    val isCurrent: Boolean
)

data class DonutSliceData(
    val id: String,
    val name: String,
    val minutes: Int,
    val percentage: Double,
    val color: Color
)

// -------------------------------------------------------------
// Focus record date parsing & daily session counts
// -------------------------------------------------------------
private fun parseHourMinute(text: String): Pair<Int, Int>? {
    val parts = text.trim().split(":")
    if (parts.size < 2) return null
    val hour = parts[0].toIntOrNull() ?: return null
    val minute = parts[1].take(2).toIntOrNull() ?: return null
    if (hour !in 0..23 || minute !in 0..59) return null
    return hour to minute
}

private fun parseFocusRecordDate(raw: String?): Date? {
    val text = raw?.trim().orEmpty()
    if (text.isEmpty()) return null
    val cal = Calendar.getInstance()
    if (text.startsWith("今日")) {
        val hm = parseHourMinute(text.removePrefix("今日"))
        if (hm != null) {
            cal.set(Calendar.HOUR_OF_DAY, hm.first)
            cal.set(Calendar.MINUTE, hm.second)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            return cal.time
        }
    }
    if (text.startsWith("昨日")) {
        val hm = parseHourMinute(text.removePrefix("昨日"))
        if (hm != null) {
            cal.add(Calendar.DAY_OF_YEAR, -1)
            cal.set(Calendar.HOUR_OF_DAY, hm.first)
            cal.set(Calendar.MINUTE, hm.second)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            return cal.time
        }
    }
    val patterns = listOf(
        "yyyy-MM-dd HH:mm:ss",
        "yyyy-MM-dd HH:mm",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd'T'HH:mm",
        "yyyy-MM-dd",
        "yyyy/MM/dd HH:mm",
        "yyyy/M/d HH:mm",
        "yyyy/M/d"
    )
    for (pattern in patterns) {
        val parsed = runCatching {
            val sdf = SimpleDateFormat(pattern, Locale.getDefault())
            sdf.isLenient = false
            sdf.parse(text)
        }.getOrNull()
        if (parsed != null) return parsed
    }
    val shortPatterns = listOf("M/d HH:mm", "M/d", "M月d日 HH:mm", "M月d日")
    for (pattern in shortPatterns) {
        val parsed = runCatching {
            val sdf = SimpleDateFormat(pattern, Locale.CHINESE)
            sdf.isLenient = false
            sdf.parse(text)?.let { date ->
                val parsedCal = Calendar.getInstance().apply { time = date }
                val nowCal = Calendar.getInstance()
                parsedCal.set(Calendar.YEAR, nowCal.get(Calendar.YEAR))
                val tomorrow = (nowCal.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, 1) }
                if (parsedCal.after(tomorrow)) {
                    parsedCal.add(Calendar.YEAR, -1)
                }
                parsedCal.time
            }
        }.getOrNull()
        if (parsed != null) return parsed
    }
    return text.toLongOrNull()?.let { Date(it) }
}

private fun buildDailyFocusCounts(records: List<FocusRecord>): Map<String, Int> {
    val map = mutableMapOf<String, Int>()
    records.forEach { rec ->
        val date = parseFocusRecordDate(rec.completedAt) ?: return@forEach
        val key = StudyDateUtils.formatDay(date)
        map[key] = (map[key] ?: 0) + 1
    }
    return map
}

@Composable
internal fun PomodoroStatisticsCard(
    dailyMinutesMap: Map<String, Int>,
    tasks: List<StudyTask>,
    focusRecords: List<FocusRecord> = emptyList()
) {
    val todayLocal = rememberTodayLocalDate()
    val todayKey = remember(todayLocal) { todayLocal.toString() }
    val now = remember(todayKey) { Date() }
    val records = focusRecords.toList()
    val dailyCounts = remember(records) { buildDailyFocusCounts(records) }
    // SnapshotStateMap keeps the same identity while content changes; keying remember on the
    // converted map makes metric cards recompute when focus minutes are updated.
    val minutesSnapshot = dailyMinutesMap.toMap()

    // Streak calculation matching macOS
    val streakDays = remember(minutesSnapshot, todayKey) {
        var streak = 0
        val cal = Calendar.getInstance()
        val todayMins = minutesSnapshot[todayKey] ?: 0
        if (todayMins > 0) {
            streak++
            cal.add(Calendar.DAY_OF_YEAR, -1)
        } else {
            cal.add(Calendar.DAY_OF_YEAR, -1)
            val yKey = StudyDateUtils.formatDay(cal.time)
            if ((minutesSnapshot[yKey] ?: 0) > 0) {
                streak++
                cal.add(Calendar.DAY_OF_YEAR, -1)
            }
        }
        if (streak > 0) {
            while (true) {
                val key = StudyDateUtils.formatDay(cal.time)
                if ((minutesSnapshot[key] ?: 0) > 0) {
                    streak++
                    cal.add(Calendar.DAY_OF_YEAR, -1)
                } else break
            }
        }
        streak
    }

    val totalActiveDays = remember(minutesSnapshot) {
        minutesSnapshot.values.count { it > 0 }
    }
    val totalMinutes = remember(minutesSnapshot) {
        minutesSnapshot.values.sum()
    }
    val totalHours = remember(totalMinutes) {
        String.format(Locale.getDefault(), "%.1f", totalMinutes / 60.0)
    }
    val avgMinutes = remember(totalMinutes, totalActiveDays) {
        if (totalActiveDays > 0) kotlin.math.round(totalMinutes.toDouble() / totalActiveDays).toInt() else 0
    }
    val completedTasks = remember(tasks) {
        tasks.count { it.isCompleted }
    }
    val completionRate = remember(tasks, completedTasks) {
        if (tasks.isNotEmpty()) (completedTasks * 100) / tasks.size else 0
    }

    Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
        // 1. Metric Overview Section (2x2 or 4-up)
        MetricOverviewSection(
            streakDays = streakDays,
            totalActiveDays = totalActiveDays,
            avgMinutes = avgMinutes,
            totalHours = totalHours,
            totalPomodoros = records.size,
            completionRate = completionRate,
            completedTasks = completedTasks,
            totalTasks = tasks.size
        )

        // 2. Full-Width Heatmap Card
        HeatmapSection(
            dailyMinutesMap = minutesSnapshot,
            dailyCounts = dailyCounts,
            todayKey = todayKey,
            now = now
        )

        // 3. Trend & Donut side by side on wide layouts, stacked on narrow
        BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
            val sideBySide = LocalAdaptiveLayout.current.isExpanded || maxWidth >= 760.dp
            if (sideBySide) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                    verticalAlignment = Alignment.Top
                ) {
                    TrendInsightSection(
                        dailyMinutesMap = dailyMinutesMap,
                        dailyCounts = dailyCounts,
                        todayKey = todayKey,
                        modifier = Modifier.weight(1f)
                    )
                    SubjectDonutSection(
                        focusRecords = records,
                        modifier = Modifier.weight(1f)
                    )
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
                    TrendInsightSection(
                        dailyMinutesMap = dailyMinutesMap,
                        dailyCounts = dailyCounts,
                        todayKey = todayKey
                    )
                    SubjectDonutSection(focusRecords = records)
                }
            }
        }
    }
}

@Composable
private fun MetricOverviewSection(
    streakDays: Int,
    totalActiveDays: Int,
    avgMinutes: Int,
    totalHours: String,
    totalPomodoros: Int,
    completionRate: Int,
    completedTasks: Int,
    totalTasks: Int
) {
    val accent = studyAccent()
    val isDark = ClassFlowTheme.colors.isDark
    val streakBox: @Composable (Modifier) -> Unit = { modifier ->
        MacMetricBox(
            title = "连续专注",
            value = "$streakDays",
            unit = "天",
            subtitle = if (streakDays > 0) "心流保持中 🔥" else "今日待打卡",
            color = accent,
            modifier = modifier
        )
    }
    val activeDaysBox: @Composable (Modifier) -> Unit = { modifier ->
        MacMetricBox(
            title = "累计专注天数",
            value = "$totalActiveDays",
            unit = "天",
            subtitle = "日均 $avgMinutes 分钟",
            color = if (isDark) Color(0xFFE8A87C) else Color(0xFFC47A45),
            modifier = modifier
        )
    }
    val hoursBox: @Composable (Modifier) -> Unit = { modifier ->
        MacMetricBox(
            title = "累计专注时长",
            value = totalHours,
            unit = "小时",
            subtitle = "共 $totalPomodoros 个番茄钟",
            color = Color(0xFF5B7FB5),
            modifier = modifier
        )
    }
    val completionBox: @Composable (Modifier) -> Unit = { modifier ->
        MacMetricBox(
            title = "任务完成率",
            value = if (totalTasks > 0) "$completionRate%" else "—",
            unit = "",
            subtitle = if (totalTasks > 0) "已完成 $completedTasks/$totalTasks 项" else "暂无待办任务",
            color = Color(0xFF56A3A6),
            modifier = modifier
        )
    }

    if (LocalAdaptiveLayout.current.isExpanded) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            streakBox(Modifier.weight(1f))
            activeDaysBox(Modifier.weight(1f))
            hoursBox(Modifier.weight(1f))
            completionBox(Modifier.weight(1f))
        }
    } else {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                streakBox(Modifier.weight(1f))
                activeDaysBox(Modifier.weight(1f))
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                hoursBox(Modifier.weight(1f))
                completionBox(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun HeatmapSection(
    dailyMinutesMap: Map<String, Int>,
    dailyCounts: Map<String, Int>,
    todayKey: String,
    now: Date
) {
    var selectedDayInfo by remember(todayKey) {
        mutableStateOf<DayHeatInfo?>(null)
    }

    val weekDaysLabels = remember { listOf("一", "二", "三", "四", "五", "六", "日") }
    val totalWeeks = 24

    val heatmapWeeks = remember(dailyMinutesMap, dailyCounts, todayKey) {
        val currentDow = Calendar.getInstance().get(Calendar.DAY_OF_WEEK)
        val mondayOffset = if (currentDow == Calendar.SUNDAY) -6 else 2 - currentDow
        val thisMondayCal = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, mondayOffset)
        }
        // Step civil days with Calendar.add(DAY_OF_YEAR) instead of fixed 86_400_000 ms
        // so DST transitions never shift a heatmap cell to the previous/next date.
        (0 until totalWeeks).map { w ->
            val weekOffset = totalWeeks - 1 - w
            (0..6).map { d ->
                val cellCal = (thisMondayCal.clone() as Calendar).apply {
                    add(Calendar.DAY_OF_YEAR, -(weekOffset * 7) + d)
                }
                val dateKey = StudyDateUtils.formatDay(cellCal.time)
                val isToday = (dateKey == todayKey)
                val isFuture = !isToday && dateKey > todayKey
                val mins = if (isFuture) 0 else (dailyMinutesMap[dateKey] ?: 0)
                val count = if (isFuture) 0 else (dailyCounts[dateKey] ?: 0)

                val heatLevel = when {
                    mins == 0 -> 0
                    mins <= 25 -> 1
                    mins <= 50 -> 2
                    mins <= 100 -> 3
                    else -> 4
                }
                Triple(DayHeatInfo(dateKey, mins, count), heatLevel, isToday to isFuture)
            }
        }
    }

    val accent = studyAccent()
    val isDark = ClassFlowTheme.colors.isDark
    val onSurface = MaterialTheme.colorScheme.onSurface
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
                .padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(text = "🧱", fontSize = 15.sp)
                    Text(
                        text = "专注热力图谱",
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold,
                        color = onSurface
                    )
                }

                // Legend: 少 -> 多
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Text("少", fontSize = 10.sp, color = secondary)
                    (0..4).forEach { lvl ->
                        Box(
                            modifier = Modifier
                                .size(10.dp)
                                .clip(RoundedCornerShape(2.dp))
                                .background(heatColorForLevel(lvl, accent, onSurface))
                        )
                    }
                    Text("多", fontSize = 10.sp, color = secondary)
                }
            }

            // Grid with Y-Axis Weekday Labels
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.Top
            ) {
                Column(
                    verticalArrangement = Arrangement.spacedBy(5.dp),
                    modifier = Modifier.padding(top = 2.dp)
                ) {
                    weekDaysLabels.forEach { label ->
                        Box(
                            modifier = Modifier.size(width = 14.dp, height = 14.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = label,
                                fontSize = 9.5.sp,
                                fontWeight = FontWeight.Medium,
                                color = secondary.copy(alpha = 0.75f)
                            )
                        }
                    }
                }

                val borderDefaultColor = if (isDark) {
                    Color.White.copy(alpha = 0.08f)
                } else {
                    Color.Black.copy(alpha = 0.04f)
                }
                val cellWidthDp = 15.dp
                val cellHeightDp = 14.dp
                val spacingDp = 5.dp
                val cornerRadiusDp = 3.5.dp
                val heatmapScrollState = rememberScrollState()
                LaunchedEffect(totalWeeks, heatmapScrollState.maxValue) {
                    if (heatmapScrollState.maxValue > 0) {
                        heatmapScrollState.scrollTo(heatmapScrollState.maxValue)
                    }
                }

                Box(
                    modifier = Modifier
                        .weight(1f)
                        .horizontalScroll(heatmapScrollState)
                ) {
                    Canvas(
                        modifier = Modifier
                            .size(
                                width = (totalWeeks * 20 - 5).dp,
                                height = (7 * 19 - 5).dp
                            )
                            .pointerInput(heatmapWeeks) {
                                detectTapGestures { offset ->
                                    val colW = (cellWidthDp + spacingDp).toPx()
                                    val rowH = (cellHeightDp + spacingDp).toPx()
                                    val col = (offset.x / colW).toInt()
                                    val row = (offset.y / rowH).toInt()
                                    if (col in 0 until totalWeeks && row in 0..6) {
                                        val cell = heatmapWeeks.getOrNull(col)?.getOrNull(row)
                                        if (cell != null) {
                                            val (info, _, flags) = cell
                                            val (_, isFuture) = flags
                                            if (!isFuture) {
                                                selectedDayInfo = info
                                            }
                                        }
                                    }
                                }
                            }
                    ) {
                        val colW = cellWidthDp.toPx()
                        val rowH = cellHeightDp.toPx()
                        val spacePx = spacingDp.toPx()
                        val cr = CornerRadius(cornerRadiusDp.toPx(), cornerRadiusDp.toPx())
                        val todayStroke = 1.5.dp.toPx()
                        val regularStroke = 0.5.dp.toPx()

                        for (col in 0 until totalWeeks) {
                            val weekList = heatmapWeeks.getOrNull(col) ?: continue
                            val x = col * (colW + spacePx)
                            for (row in 0..6) {
                                val cell = weekList.getOrNull(row) ?: continue
                                val (_, heatLevel, flags) = cell
                                val (isToday, isFuture) = flags
                                val y = row * (rowH + spacePx)

                                if (!isFuture) {
                                    drawRoundRect(
                                        color = heatColorForLevel(heatLevel, accent, onSurface),
                                        topLeft = Offset(x, y),
                                        size = Size(colW, rowH),
                                        cornerRadius = cr
                                    )
                                }

                                if (isToday) {
                                    drawRoundRect(
                                        color = accent,
                                        topLeft = Offset(x, y),
                                        size = Size(colW, rowH),
                                        cornerRadius = cr,
                                        style = Stroke(width = todayStroke)
                                    )
                                } else if (!isFuture) {
                                    drawRoundRect(
                                        color = borderDefaultColor,
                                        topLeft = Offset(x, y),
                                        size = Size(colW, rowH),
                                        cornerRadius = cr,
                                        style = Stroke(width = regularStroke)
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // Selected Day Info Banner (fixed 28dp height, 8dp radius)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(28.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.04f), RoundedCornerShape(8.dp))
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                val info = selectedDayInfo
                if (info != null) {
                    val selectedLevel = heatLevelForMinutes(info.minutes)
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .clip(CircleShape)
                            .background(
                                if (selectedLevel == 0) {
                                    secondary.copy(alpha = 0.45f)
                                } else {
                                    heatColorForLevel(selectedLevel, accent, onSurface)
                                }
                            )
                    )
                    Text(
                        text = info.dateKey,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = onSurface,
                        maxLines = 1
                    )
                    Text(
                        text = "•",
                        fontSize = 12.sp,
                        color = secondary
                    )
                    Text(
                        text = "专注 ${info.minutes} 分钟（${info.count} 次专注）",
                        fontSize = 12.sp,
                        color = secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                } else {
                    Text(
                        text = "点击任意方格查看当日专注详情",
                        fontSize = 11.5.sp,
                        color = secondary.copy(alpha = 0.75f),
                        maxLines = 1
                    )
                }
            }
        }
    }
}

@Composable
private fun TrendInsightSection(
    dailyMinutesMap: Map<String, Int>,
    dailyCounts: Map<String, Int>,
    todayKey: String,
    modifier: Modifier = Modifier
) {
    var selectedTrendPeriod by remember { mutableStateOf(TrendPeriod.PAST_7_DAYS) }
    val accent = studyAccent()
    val isDark = ClassFlowTheme.colors.isDark
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val compact = LocalAdaptiveLayout.current.isCompact
    val trendAccent = if (isDark) Color(0xFFE8A87C) else Color(0xFFC47A45)

    Surface(
        shape = RoundedCornerShape(16.dp),
        color = studyCardFill(),
        border = studyCardBorder(),
        modifier = modifier
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Header with Period Toggle
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "专注趋势洞察",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.onSurface
                )

                StudySegmentedControl(
                    options = TrendPeriod.values().map { it.label },
                    selectedIndex = TrendPeriod.values().indexOf(selectedTrendPeriod),
                    onSelect = { index -> selectedTrendPeriod = TrendPeriod.values()[index] },
                    modifier = Modifier.width(if (compact) 152.dp else 196.dp),
                    compact = compact
                )
            }

            // Data Points (real session counts from FocusRecord)
            val dataPoints = remember(selectedTrendPeriod, dailyMinutesMap, dailyCounts, todayKey) {
                computeTrendPoints(selectedTrendPeriod, dailyMinutesMap, dailyCounts, todayKey)
            }
            val maxMinutes = remember(dataPoints) { (dataPoints.maxOfOrNull { it.minutes } ?: 60).coerceAtLeast(60) }
            val maxCount = remember(dataPoints) { (dataPoints.maxOfOrNull { it.count } ?: 4).coerceAtLeast(4) }

            val normalBarBrush = remember {
                Brush.verticalGradient(listOf(Color(0xFF5B7FB5), Color(0xFF7A9FD3)))
            }
            val currentBarBrush = remember(accent) {
                Brush.verticalGradient(listOf(accent, accent.copy(alpha = 0.75f)))
            }
            val barSpacing = if (selectedTrendPeriod == TrendPeriod.PAST_7_DAYS) 14.dp else 8.dp

            // Chart Canvas (Bars + Line Overlay)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(155.dp),
                contentAlignment = Alignment.BottomCenter
            ) {
                // Bars Row: equal-width columns, bars fill full column width
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(145.dp),
                    horizontalArrangement = Arrangement.spacedBy(barSpacing),
                    verticalAlignment = Alignment.Top
                ) {
                    dataPoints.forEach { point ->
                        val barRatio = (point.minutes.toFloat() / maxMinutes).coerceIn(0f, 1f)
                        Column(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Top
                        ) {
                            Text(
                                text = if (point.minutes > 0) "${point.minutes}m" else "",
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (point.isCurrent) accent else secondary,
                                maxLines = 1,
                                modifier = Modifier.height(13.dp)
                            )

                            Spacer(modifier = Modifier.height(4.dp))

                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(110.dp),
                                contentAlignment = Alignment.BottomCenter
                            ) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height((106.dp * barRatio).coerceAtLeast(4.dp))
                                        .clip(RoundedCornerShape(5.dp))
                                        .background(if (point.isCurrent) currentBarBrush else normalBarBrush)
                                )
                            }

                            Spacer(modifier = Modifier.height(5.dp))

                            Text(
                                text = point.label,
                                fontSize = 10.sp,
                                fontWeight = if (point.isCurrent) FontWeight.Bold else FontWeight.Medium,
                                color = if (point.isCurrent) accent else secondary,
                                maxLines = 1,
                                lineHeight = 13.sp
                            )
                        }
                    }
                }

                // Dashed Session Count Line Overlay
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val count = dataPoints.size
                    if (count > 1) {
                        val spacingPx = barSpacing.toPx()
                        val colWidth = ((size.width - spacingPx * (count - 1)) / count).coerceAtLeast(1f)
                        val topInset = 17.dp.toPx()
                        val bottomInset = 22.dp.toPx()
                        val plotHeight = (size.height - topInset - bottomInset).coerceAtLeast(1f)
                        val trendPath = androidx.compose.ui.graphics.Path()
                        val xAt = { idx: Int -> idx * (colWidth + spacingPx) + colWidth / 2f }
                        val yAt = { pt: TrendPoint ->
                            val ratio = (pt.count.toFloat() / maxCount).coerceIn(0f, 1f)
                            topInset + plotHeight * (1f - ratio)
                        }

                        dataPoints.forEachIndexed { idx, pt ->
                            val x = xAt(idx)
                            val y = yAt(pt)
                            if (idx == 0) trendPath.moveTo(x, y) else trendPath.lineTo(x, y)
                        }

                        drawPath(
                            path = trendPath,
                            color = trendAccent,
                            style = Stroke(
                                width = 2.2.dp.toPx(),
                                cap = StrokeCap.Round,
                                pathEffect = PathEffect.dashPathEffect(
                                    floatArrayOf(4.dp.toPx(), 3.dp.toPx()),
                                    0f
                                )
                            )
                        )

                        dataPoints.forEachIndexed { idx, pt ->
                            drawCircle(
                                color = trendAccent,
                                radius = 2.5.dp.toPx(),
                                center = Offset(xAt(idx), yAt(pt))
                            )
                        }
                    }
                }
            }

            // Legend Footer
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(10.dp)
                            .clip(RoundedCornerShape(2.dp))
                            .background(normalBarBrush)
                    )
                    Text(
                        text = "专注时长 (柱状)",
                        fontSize = 10.5.sp,
                        color = secondary
                    )
                }

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .border(2.dp, trendAccent, CircleShape)
                    )
                    Text(
                        text = "专注频次 (趋势折线)",
                        fontSize = 10.5.sp,
                        color = secondary
                    )
                }
            }
        }
    }
}

@Composable
private fun SubjectDonutSection(
    focusRecords: List<FocusRecord>,
    modifier: Modifier = Modifier
) {
    var selectedDonutRange by remember { mutableStateOf(DonutTimeRange.MONTH) }
    var selectedSliceIndex by remember { mutableStateOf<Int?>(null) }
    val palette = ClassFlowTheme.colors
    val isDark = palette.isDark
    val accent = palette.accent
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val compact = LocalAdaptiveLayout.current.isCompact

    Surface(
        shape = RoundedCornerShape(16.dp),
        color = studyCardFill(),
        border = studyCardBorder(),
        modifier = modifier
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Header with Time Range Toggle
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "学科投入环形分布",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.onSurface
                )

                StudySegmentedControl(
                    options = DonutTimeRange.values().map { it.label },
                    selectedIndex = DonutTimeRange.values().indexOf(selectedDonutRange),
                    onSelect = { index ->
                        selectedDonutRange = DonutTimeRange.values()[index]
                        selectedSliceIndex = null
                    },
                    modifier = Modifier.width(if (compact) 150.dp else 188.dp),
                    compact = compact
                )
            }

            // Slices calculation (filtered strictly by FocusRecord.completedAt)
            val donutPalette = remember(accent, isDark) {
                listOf(
                    accent,
                    Color(0xFF5B7FB5),
                    Color(0xFF56A3A6),
                    if (isDark) Color(0xFFE8A87C) else Color(0xFFC47A45),
                    Color(0xFF9B59B6),
                    Color(0xFF3498DB)
                )
            }

            val slices = remember(selectedDonutRange, focusRecords, donutPalette) {
                computeDonutSlices(selectedDonutRange, focusRecords, donutPalette)
            }
            val totalDonutMinutes = remember(slices) { slices.sumOf { it.minutes } }
            val totalDonutHours = remember(totalDonutMinutes) {
                String.format(Locale.getDefault(), "%.1f", totalDonutMinutes / 60.0)
            }

            if (slices.isEmpty()) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 180.dp)
                        .padding(vertical = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically)
                ) {
                    Icon(
                        Icons.Default.PieChart,
                        contentDescription = null,
                        tint = secondary.copy(alpha = 0.35f),
                        modifier = Modifier.size(32.dp)
                    )
                    Text(
                        text = "暂无学科专注数据",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = secondary
                    )
                    Text(
                        text = "在待办中关联课表课程即可生成环形投入图",
                        fontSize = 11.sp,
                        color = secondary.copy(alpha = 0.8f)
                    )
                }
            } else {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(18.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    // Donut Ring (Canvas + Center Text)
                    Box(
                        modifier = Modifier.size(140.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Canvas(modifier = Modifier.fillMaxSize()) {
                            val strokeWidth = 26.dp.toPx()
                            val arcRadius = (size.minDimension - strokeWidth) / 2
                            val arcTopLeft = Offset(
                                (size.width - arcRadius * 2) / 2,
                                (size.height - arcRadius * 2) / 2
                            )
                            val arcSize = Size(arcRadius * 2, arcRadius * 2)

                            var currentStartAngle = -90f
                            slices.forEachIndexed { idx, slice ->
                                val sweep = (slice.percentage.toFloat() * 360f).coerceAtLeast(1f)
                                val isHighlighted = (selectedSliceIndex == idx)
                                drawArc(
                                    color = slice.color,
                                    startAngle = currentStartAngle,
                                    sweepAngle = sweep,
                                    useCenter = false,
                                    topLeft = arcTopLeft,
                                    size = arcSize,
                                    style = Stroke(
                                        width = if (isHighlighted) strokeWidth + 3.dp.toPx() else strokeWidth,
                                        cap = StrokeCap.Butt
                                    )
                                )
                                currentStartAngle += sweep
                            }
                        }

                        // Center text
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                            modifier = Modifier.widthIn(max = 82.dp)
                        ) {
                            if (selectedSliceIndex != null && selectedSliceIndex!! < slices.size) {
                                val selectedSlice = slices[selectedSliceIndex!!]
                                Text(
                                    text = selectedSlice.name,
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = MaterialTheme.colorScheme.onSurface,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = "${selectedSlice.minutes}m",
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = selectedSlice.color
                                )
                                Text(
                                    text = "${Math.round(selectedSlice.percentage * 100)}%",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = secondary
                                )
                            } else {
                                Text(
                                    text = "总投入",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = secondary
                                )
                                Text(
                                    text = totalDonutHours,
                                    fontSize = 18.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = MaterialTheme.colorScheme.onSurface
                                )
                                Text(
                                    text = "小时",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = secondary
                                )
                            }
                        }
                    }

                    // Right: Subject breakdown list
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(7.dp)
                    ) {
                        slices.take(5).forEachIndexed { idx, slice ->
                            val isSelected = (selectedSliceIndex == idx)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(6.dp))
                                    .background(
                                        if (isSelected) MaterialTheme.colorScheme.primary.copy(alpha = 0.06f) else Color.Transparent
                                    )
                                    .clickable {
                                        selectedSliceIndex = if (isSelected) null else idx
                                    }
                                    .padding(horizontal = 4.dp, vertical = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(7.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(8.dp)
                                        .clip(CircleShape)
                                        .background(slice.color)
                                )
                                Text(
                                    text = slice.name,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = MaterialTheme.colorScheme.onSurface,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(
                                    text = "${Math.round(slice.percentage * 100)}%",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = secondary
                                )
                                Text(
                                    text = "${slice.minutes}m",
                                    fontSize = 10.5.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = secondary.copy(alpha = 0.8f)
                                )
                            }
                        }

                        if (slices.size > 5) {
                            val overflowCount = slices.size - 5
                            val overflowMinutes = slices.drop(5).sumOf { it.minutes }
                            val overflowPct = slices.drop(5).sumOf { it.percentage }
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 4.dp, vertical = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(7.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(8.dp)
                                        .clip(CircleShape)
                                        .background(secondary.copy(alpha = 0.4f))
                                )
                                Text(
                                    text = "+ 其余 $overflowCount 项",
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = secondary,
                                    maxLines = 1,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(
                                    text = "${Math.round(overflowPct * 100)}%",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = secondary
                                )
                                Text(
                                    text = "${overflowMinutes}m",
                                    fontSize = 10.5.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = secondary.copy(alpha = 0.8f)
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun heatLevelForMinutes(minutes: Int): Int = when {
    minutes <= 0 -> 0
    minutes <= 25 -> 1
    minutes <= 50 -> 2
    minutes <= 100 -> 3
    else -> 4
}

private fun heatColorForLevel(level: Int, accent: Color, onSurface: Color): Color = when (level) {
    0 -> onSurface.copy(alpha = 0.05f)
    1 -> accent.copy(alpha = 0.32f)
    2 -> accent.copy(alpha = 0.58f)
    3 -> accent.copy(alpha = 0.82f)
    else -> accent
}

private object StudyDateUtils {
    private val dfDayLocal = ThreadLocal.withInitial { SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()) }
    private val dfTimeLocal = ThreadLocal.withInitial { SimpleDateFormat("HH:mm", Locale.getDefault()) }
    private val dfMonthLocal = ThreadLocal.withInitial { SimpleDateFormat("M月", Locale.CHINESE) }
    private val dfYearMonthLocal = ThreadLocal.withInitial { SimpleDateFormat("yyyy-MM", Locale.getDefault()) }
    private val dfWeekdayLocal = ThreadLocal.withInitial { SimpleDateFormat("E", Locale.CHINESE) }

    fun formatDay(date: Date): String = dfDayLocal.get()!!.format(date)
    fun formatTime(date: Date): String = dfTimeLocal.get()!!.format(date)
    fun formatMonth(date: Date): String = dfMonthLocal.get()!!.format(date)
    fun formatYearMonth(date: Date): String = dfYearMonthLocal.get()!!.format(date)
    fun formatWeekday(date: Date): String = dfWeekdayLocal.get()!!.format(date)
}

private fun computeTrendPoints(
    period: TrendPeriod,
    dailyMinutes: Map<String, Int>,
    dailyCounts: Map<String, Int>,
    todayKey: String
): List<TrendPoint> {
    return when (period) {
        TrendPeriod.PAST_7_DAYS -> {
            (6 downTo 0).map { i ->
                val cal = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -i) }
                val key = StudyDateUtils.formatDay(cal.time)
                val mins = dailyMinutes[key] ?: 0
                val count = dailyCounts[key] ?: 0
                val label = StudyDateUtils.formatWeekday(cal.time).replace("周", "")
                TrendPoint(key, label, mins, count, key == todayKey)
            }
        }
        TrendPeriod.WEEKLY -> {
            val nowCal = Calendar.getInstance()
            val todayDow = nowCal.get(Calendar.DAY_OF_WEEK)
            val mondayOffset = if (todayDow == Calendar.SUNDAY) -6 else 2 - todayDow
            val thisMonday = Calendar.getInstance().apply {
                time = nowCal.time
                add(Calendar.DAY_OF_YEAR, mondayOffset)
            }
            (7 downTo 0).map { w ->
                val weekStart = Calendar.getInstance().apply {
                    time = thisMonday.time
                    add(Calendar.DAY_OF_YEAR, -w * 7)
                }
                val weekNum = weekStart.get(Calendar.WEEK_OF_YEAR)
                var totalMins = 0
                var totalCount = 0
                for (d in 0..6) {
                    val dayCal = Calendar.getInstance().apply {
                        time = weekStart.time
                        add(Calendar.DAY_OF_YEAR, d)
                    }
                    val key = StudyDateUtils.formatDay(dayCal.time)
                    totalMins += dailyMinutes[key] ?: 0
                    totalCount += dailyCounts[key] ?: 0
                }
                TrendPoint(
                    id = "w${weekNum}_$w",
                    label = "第${weekNum}周",
                    minutes = totalMins,
                    count = totalCount,
                    isCurrent = w == 0
                )
            }
        }
        TrendPeriod.MONTHLY -> {
            (5 downTo 0).map { m ->
                val cal = Calendar.getInstance().apply { add(Calendar.MONTH, -m) }
                val mLabel = StudyDateUtils.formatMonth(cal.time)
                val prefix = StudyDateUtils.formatYearMonth(cal.time)
                var totalMins = 0
                var totalCount = 0
                for (entry in dailyMinutes) {
                    if (entry.key.startsWith(prefix)) totalMins += entry.value
                }
                for (entry in dailyCounts) {
                    if (entry.key.startsWith(prefix)) totalCount += entry.value
                }
                TrendPoint(mLabel, mLabel, totalMins, totalCount, m == 0)
            }
        }
    }
}

private fun computeDonutSlices(
    range: DonutTimeRange,
    focusRecords: List<FocusRecord>,
    palette: List<Color>
): List<DonutSliceData> {
    val today = java.time.LocalDate.now()
    val zone = java.time.ZoneId.systemDefault()
    val filtered = focusRecords.filter { rec ->
        when (range) {
            DonutTimeRange.ALL -> true
            else -> {
                val date = parseFocusRecordDate(rec.completedAt) ?: return@filter false
                val localDay = date.toInstant().atZone(zone).toLocalDate()
                val elapsedDays = java.time.temporal.ChronoUnit.DAYS.between(localDay, today)
                when (range) {
                    DonutTimeRange.WEEK -> elapsedDays in 0..6
                    DonutTimeRange.MONTH -> elapsedDays in 0..29
                    DonutTimeRange.YEAR -> elapsedDays in 0..364
                    DonutTimeRange.ALL -> true
                }
            }
        }
    }
    val map = mutableMapOf<String, Int>()
    filtered.forEach { rec ->
        val name = rec.courseName?.takeIf { it.isNotBlank() } ?: rec.tag.ifBlank { "日常自习" }
        map[name] = (map[name] ?: 0) + rec.durationMinutes
    }
    if (map.isEmpty()) return emptyList()
    val total = map.values.sum().coerceAtLeast(1)
    return map.entries.sortedByDescending { it.value }.mapIndexed { idx, entry ->
        DonutSliceData(
            id = entry.key,
            name = entry.key,
            minutes = entry.value,
            percentage = entry.value.toDouble() / total.toDouble(),
            color = palette[idx % palette.size]
        )
    }
}

@Composable
private fun MacMetricBox(
    title: String,
    value: String,
    unit: String,
    subtitle: String,
    color: Color,
    modifier: Modifier = Modifier
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = studyCardFill(),
        border = studyCardBorder(),
        modifier = modifier
    ) {
        Column(
            modifier = Modifier.padding(15.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                text = title,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Medium,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Row(
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Text(
                    text = value,
                    fontSize = 26.sp,
                    fontWeight = FontWeight.Bold,
                    color = color
                )
                if (unit.isNotEmpty()) {
                    Text(
                        text = unit,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = color.copy(alpha = 0.8f),
                        modifier = Modifier.padding(bottom = 2.dp)
                    )
                }
            }
            Text(
                text = subtitle,
                fontSize = 10.5.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.85f)
            )
        }
    }
}
