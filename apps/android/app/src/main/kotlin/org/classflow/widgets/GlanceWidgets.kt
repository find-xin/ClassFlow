package org.classflow.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.*
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.*
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.WidgetData
import org.classflow.data.local.WidgetDataManager
import org.classflow.data.local.WidgetOccurrence
import org.classflow.ui.MainActivity
import java.time.Duration
import java.util.Calendar

fun extractTime(timeStr: String?): String {
    if (timeStr.isNullOrBlank()) return ""
    val trimmed = timeStr.trim()
    return when {
        trimmed.contains("T") -> trimmed.substringAfter("T").take(5)
        trimmed.contains(" ") -> trimmed.substringAfter(" ").take(5)
        trimmed.length >= 5 -> trimmed.take(5)
        else -> trimmed
    }
}

internal fun widgetHexColor(hex: String): Color =
    Color(WidgetCardStyle.rgb(hex) or 0xFF000000.toInt())

internal fun blendColor(foreground: Color, background: Color, alpha: Float): Color {
    val a = alpha.coerceIn(0f, 1f)
    return Color(
        red = foreground.red * a + background.red * (1f - a),
        green = foreground.green * a + background.green * (1f - a),
        blue = foreground.blue * a + background.blue * (1f - a),
        alpha = 1f
    )
}

internal fun weekdayFullName(index: Int): String =
    listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[index.coerceIn(0, 6)]

internal fun weekdayFullChineseName(index: Int): String =
    listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")[index.coerceIn(0, 6)]

internal fun formatMinute(minute: Int): String =
    "%02d:%02d".format(java.util.Locale.ROOT, minute / 60, minute % 60)

private fun sectionLabel(start: Int, end: Int): String =
    if (start == end) "第${start}节" else "第${start}-${end}节"

/**
 * 2x2 Glance widget: next/ongoing class card, matching the macOS small widget structure.
 */
class NextClassGlanceWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val initialRevision = NextClassWidgetRefresh.revision.value
        val initial = NextClassWidgetRefresh.load(context)
        provideContent {
            val snapshot by produceState(initial) {
                // updateAll does not restart a running Glance session; observe invalidations.
                NextClassWidgetRefresh.revision.collect { revision ->
                    if (revision != initialRevision) {
                        value = withContext(Dispatchers.IO) { NextClassWidgetRefresh.load(context) }
                    }
                }
            }
            val systemDark =
                (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            val isDark = when (snapshot.themeMode) {
                "dark" -> true
                "light" -> false
                else -> systemDark
            }
            val cardBg = WidgetPalette.container(isDark)
            val titleColor = WidgetPalette.primary(isDark)
            val subtextColor = WidgetPalette.secondary(isDark)
            val chipBg = WidgetPalette.chipBackground(isDark)
            val divider = WidgetPalette.divider(isDark)
            val widgetWidth = LocalSize.current.width.value
            val widgetHeight = LocalSize.current.height.value
            val scale = (widgetWidth / 235f).coerceIn(0.84f, 1.25f)
            val pad = (11f * scale).dp
            val headerFont = (12f * scale).sp
            val pillFont = (10f * scale).sp
            val titleFont = (17f * scale).sp
            val chipFont = (9.2f * scale).sp
            val footerFont = (11.2f * scale).sp
            val timeFont = (12.4f * scale).sp

            val nowInstant = snapshot.now.toInstant()
            val first = snapshot.plan.entries.firstOrNull()
            val active = first != null && !first.start.isAfter(nowInstant) && nowInstant.isBefore(first.end)
            val minutesUntil = if (first != null && first.start.isAfter(nowInstant)) {
                Duration.between(nowInstant, first.start).toMinutes().toInt().coerceAtLeast(1)
            } else null
            val firstIsCourse = first != null && first.item.calendarEventId == null && !first.item.isTask
            val upcomingCountdown = first != null && !active && minutesUntil != null && minutesUntil <= 120
            val statusText = when {
                first == null -> "已结束"
                active -> "进行中"
                upcomingCountdown -> "${minutesUntil}分后"
                !firstIsCourse -> "下个日程"
                else -> "下节课"
            }
            val statusInk = when {
                active -> WidgetPalette.ongoingInk(isDark)
                upcomingCountdown -> WidgetPalette.upcomingInk(isDark)
                else -> subtextColor
            }
            val statusBg = when {
                active -> WidgetPalette.SuccessGreen.copy(alpha = 0.18f)
                upcomingCountdown -> WidgetPalette.UpcomingOrange.copy(alpha = 0.18f)
                else -> chipBg
            }
            val weekdayName = weekdayFullName(snapshot.now.dayOfWeek.value - 1)
            val targetIntent = if (first != null) {
                widgetOccurrenceIntent(context, first.item.id, first.item.weekNumber)
            } else {
                Intent(context, MainActivity::class.java)
            }

            Box(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .appWidgetBackground()
                    .cornerRadius(20.dp)
                    .background(cardBg)
                    .clickable(actionStartActivity(targetIntent))
                    .padding(pad)
            ) {
                Column(
                    modifier = GlanceModifier.fillMaxSize(),
                    verticalAlignment = Alignment.Top,
                    horizontalAlignment = Alignment.Start
                ) {
                    Row(
                        modifier = GlanceModifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "第${snapshot.currentWeek}周 · $weekdayName",
                            style = TextStyle(
                                fontSize = headerFont,
                                fontWeight = FontWeight.Medium,
                                color = ColorProvider(subtextColor)
                            ),
                            maxLines = 1,
                            modifier = GlanceModifier.defaultWeight()
                        )
                        Spacer(GlanceModifier.width(3.dp))
                        Box(
                            modifier = GlanceModifier
                                .background(statusBg)
                                .cornerRadius(50.dp)
                                .padding(horizontal = (6f * scale).dp, vertical = (2.6f * scale).dp)
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (active) {
                                    Box(
                                        modifier = GlanceModifier
                                            .width((5f * scale).dp)
                                            .height((5f * scale).dp)
                                            .background(WidgetPalette.SuccessGreen)
                                            .cornerRadius(50.dp)
                                    ) {}
                                    Spacer(GlanceModifier.width((3f * scale).dp))
                                }
                                Text(
                                    text = statusText,
                                    style = TextStyle(
                                        fontSize = pillFont,
                                        fontWeight = FontWeight.Bold,
                                        color = ColorProvider(statusInk)
                                    ),
                                    maxLines = 1
                                )
                            }
                        }
                    }

                    if (first != null) {
                        Spacer(GlanceModifier.defaultWeight())
                        Column(modifier = GlanceModifier.fillMaxWidth()) {
                            Row(modifier = GlanceModifier.fillMaxWidth()) {
                                Box(
                                    modifier = GlanceModifier
                                        .width((3.5f * scale).dp)
                                        .height((18f * scale).dp)
                                        .cornerRadius(2.dp)
                                        .background(widgetHexColor(first.item.color))
                                ) {}
                                Spacer(GlanceModifier.width((6f * scale).dp))
                                Text(
                                    text = first.item.title,
                                    style = TextStyle(
                                        fontSize = titleFont,
                                        fontWeight = FontWeight.Bold,
                                        color = ColorProvider(titleColor)
                                    ),
                                    maxLines = 2,
                                    modifier = GlanceModifier.defaultWeight()
                                )
                            }
                            Spacer(GlanceModifier.height((5f * scale).dp))
                            val location = first.item.location?.takeIf { it.isNotBlank() }
                            val teacher = first.item.teacher?.takeIf { it.isNotBlank() }
                            if (location != null || teacher != null) {
                                Row(
                                    modifier = GlanceModifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    if (location != null) {
                                        Box(
                                            modifier = GlanceModifier
                                                .background(chipBg)
                                                .cornerRadius(5.dp)
                                                .padding(horizontal = (5.5f * scale).dp, vertical = (2.5f * scale).dp)
                                        ) {
                                            Text(
                                                text = if (snapshot.showAtPrefixForRoom) "@$location" else location,
                                                style = TextStyle(
                                                    fontSize = chipFont,
                                                    fontWeight = FontWeight.Medium,
                                                    color = ColorProvider(subtextColor)
                                                ),
                                                maxLines = 1
                                            )
                                        }
                                    }
                                    if (location != null && teacher != null) {
                                        Spacer(GlanceModifier.width((5f * scale).dp))
                                    }
                                    if (teacher != null) {
                                        Box(
                                            modifier = GlanceModifier
                                                .background(chipBg)
                                                .cornerRadius(5.dp)
                                                .padding(horizontal = (5.5f * scale).dp, vertical = (2.5f * scale).dp)
                                        ) {
                                            Text(
                                                text = teacher,
                                                style = TextStyle(
                                                    fontSize = chipFont,
                                                    fontWeight = FontWeight.Medium,
                                                    color = ColorProvider(subtextColor)
                                                ),
                                                maxLines = 1
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        Spacer(GlanceModifier.defaultWeight())
                        Box(
                            modifier = GlanceModifier
                                .fillMaxWidth()
                                .height(1.dp)
                                .background(divider.copy(alpha = 0.4f))
                        ) {}
                        Spacer(GlanceModifier.height(4.dp))
                        Row(
                            modifier = GlanceModifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            val footerLabel = if (firstIsCourse && first.item.startSection > 0) {
                                sectionLabel(first.item.startSection, first.item.endSection)
                            } else "日程"
                            Text(
                                text = footerLabel,
                                style = TextStyle(
                                    fontSize = footerFont,
                                    fontWeight = FontWeight.Medium,
                                    color = ColorProvider(subtextColor)
                                ),
                                maxLines = 1,
                                modifier = GlanceModifier.defaultWeight()
                            )
                            Text(
                                text = if (first.item.isAllDay) "全天" else
                                    "${extractTime(first.item.startTime)} - ${extractTime(first.item.endTime)}",
                                style = TextStyle(
                                    fontSize = timeFont,
                                    fontFamily = FontFamily.Monospace,
                                    fontWeight = FontWeight.Bold,
                                    color = ColorProvider(titleColor.copy(alpha = 0.92f))
                                ),
                                maxLines = 1
                            )
                        }
                    } else {
                        Spacer(GlanceModifier.defaultWeight())
                        Column(
                            modifier = GlanceModifier.fillMaxWidth(),
                            horizontalAlignment = Alignment.Start
                        ) {
                            Text(
                                text = "今日安排已结束",
                                style = TextStyle(
                                    fontSize = (13f * scale).sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ColorProvider(titleColor)
                                ),
                                maxLines = 1
                            )
                            Spacer(GlanceModifier.height(3.dp))
                            Text(
                                text = "享受美好的空闲时光吧 ✨",
                                style = TextStyle(
                                    fontSize = (10f * scale).sp,
                                    color = ColorProvider(subtextColor)
                                ),
                                maxLines = 1
                            )
                        }
                        Spacer(GlanceModifier.defaultWeight())
                    }
                }
            }
        }
    }
}

/**
 * 4x2 Glance widget: left date summary + right prioritized today cards.
 */
class TodayClassesGlanceWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            widgetRevision()
            val settings = SettingsManager.loadSettings(context)
            val widgetData = WidgetDataManager.loadWidgetData(context)
            val systemDark =
                (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            val isDark = when (settings.themeMode) {
                "dark" -> true
                "light" -> false
                else -> systemDark
            }
            val cardBg = WidgetPalette.container(isDark)
            val titleColor = WidgetPalette.primary(isDark)
            val subtextColor = WidgetPalette.secondary(isDark)
            val chipBg = WidgetPalette.chipBackground(isDark)
            val divider = WidgetPalette.divider(isDark)
            val sizeW = LocalSize.current.width.value
            val sizeH = LocalSize.current.height.value
            val scale = (sizeH / 175f).coerceIn(0.78f, 1.22f)
            val leftWidth = (sizeW * 0.24f).coerceIn(72f, 108f)
            val pad = (9f * scale).coerceAtMost(11f).dp

            val cal = Calendar.getInstance()
            val todayWeekday = when (cal.get(Calendar.DAY_OF_WEEK)) {
                Calendar.MONDAY -> 1
                Calendar.TUESDAY -> 2
                Calendar.WEDNESDAY -> 3
                Calendar.THURSDAY -> 4
                Calendar.FRIDAY -> 5
                Calendar.SATURDAY -> 6
                else -> 7
            }
            val todayDateStr = java.time.LocalDate.now().toString()
            val month = cal.get(Calendar.MONTH) + 1
            val dayOfMonth = cal.get(Calendar.DAY_OF_MONTH)
            val nowMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)

            val todayItems = WidgetDisplayMode.todayItems(widgetData, todayDateStr, todayWeekday)
            fun rangeOf(item: WidgetOccurrence): IntRange? =
                WidgetDisplayMode.resolveItemRange(item, widgetData.sectionTimes)

            // Mirrors macOS prioritizeTodayItems: suppress events overlapping courses, keep ongoing/upcoming.
            val activeItems = WidgetDisplayMode
                .suppressEventsOverlappingCourses(todayItems, widgetData.sectionTimes)
                .filter { item ->
                    val range = rangeOf(item)
                    range == null || range.last > nowMinutes
                }
            // Phone 4x2 widgets are much shorter than tablet ones; show only the rows that fit.
            val maxRows = when {
                sizeH >= 165f -> 3
                sizeH >= 122f -> 2
                else -> 1
            }
            val visible = activeItems.take(maxRows)
            val remaining = (activeItems.size - visible.size).coerceAtLeast(0)
            val allCourses = todayItems.isNotEmpty() && todayItems.all { !it.isSchedule }
            val showRemaining = remaining > 0 && sizeH >= 118f
            val rowRadius = minOf(8f, maxOf(5f, settings.cardCornerRadius + 1f))
            val showAtPrefix = settings.showAtPrefixForRoom

            Box(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .appWidgetBackground()
                    .cornerRadius(20.dp)
                    .background(cardBg)
                    .clickable(actionStartActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)))
                    .padding(pad)
            ) {
                Row(
                    modifier = GlanceModifier.fillMaxSize(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = GlanceModifier.width(leftWidth.dp).fillMaxHeight()) {
                        Box(
                            modifier = GlanceModifier
                                .background(chipBg)
                                .cornerRadius(6.dp)
                                .padding(horizontal = (5.5f * scale).dp, vertical = (2.2f * scale).dp)
                        ) {
                            Text(
                                text = "第${widgetData.currentWeek}周",
                                style = TextStyle(
                                    fontSize = (8.8f * scale).sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ColorProvider(titleColor)
                                ),
                                maxLines = 1
                            )
                        }
                        Spacer(GlanceModifier.defaultWeight())
                        Text(
                            text = dayOfMonth.toString(),
                            style = TextStyle(
                                fontSize = (35f * scale).sp,
                                fontWeight = FontWeight.Bold,
                                color = ColorProvider(titleColor)
                            ),
                            maxLines = 1
                        )
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = weekdayFullChineseName(todayWeekday - 1),
                                style = TextStyle(
                                    fontSize = (11.5f * scale).sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ColorProvider(titleColor.copy(alpha = 0.85f))
                                ),
                                maxLines = 1
                            )
                            Spacer(GlanceModifier.width((3f * scale).dp))
                            Text(
                                text = "${month}月",
                                style = TextStyle(
                                    fontSize = (10.5f * scale).sp,
                                    fontWeight = FontWeight.Medium,
                                    color = ColorProvider(subtextColor)
                                ),
                                maxLines = 1
                            )
                        }
                        Spacer(GlanceModifier.defaultWeight())
                        Box(
                            modifier = GlanceModifier
                                .background(chipBg)
                                .cornerRadius(50.dp)
                                .padding(horizontal = (5.5f * scale).dp, vertical = (2.2f * scale).dp)
                        ) {
                            Text(
                                text = if (allCourses) "今日${todayItems.size}节" else "今日${todayItems.size}项",
                                style = TextStyle(
                                    fontSize = (8.4f * scale).sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ColorProvider(subtextColor)
                                ),
                                maxLines = 1
                            )
                        }
                    }
                    Box(
                        modifier = GlanceModifier
                            .padding(horizontal = (8f * scale).dp, vertical = 3.dp)
                            .width(1.dp)
                            .fillMaxHeight()
                            .background(divider)
                    ) {}
                    Column(
                        modifier = GlanceModifier.defaultWeight().fillMaxHeight()
                    ) {
                        if (visible.isEmpty()) {
                            Spacer(GlanceModifier.defaultWeight())
                            Column(
                                modifier = GlanceModifier.fillMaxWidth(),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Text(
                                    text = "今日无安排",
                                    style = TextStyle(
                                        fontSize = (12f * scale).sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ColorProvider(titleColor)
                                    ),
                                    maxLines = 1
                                )
                                Spacer(GlanceModifier.height(2.dp))
                                Text(
                                    text = "去图书馆或尽情放松吧 ☕",
                                    style = TextStyle(
                                        fontSize = (8.8f * scale).sp,
                                        color = ColorProvider(subtextColor)
                                    ),
                                    maxLines = 1
                                )
                            }
                            Spacer(GlanceModifier.defaultWeight())
                        } else {
                            visible.forEachIndexed { index, occurrence ->
                                if (index > 0) Spacer(GlanceModifier.height((3.5f * scale).dp))
                                TodayGlanceCard(
                                    context = context,
                                    occurrence = occurrence,
                                    sectionTimes = widgetData.sectionTimes,
                                    nowMinutes = nowMinutes,
                                    isDark = isDark,
                                    cardBg = cardBg,
                                    titleColor = titleColor,
                                    subtextColor = subtextColor,
                                    scale = scale,
                                    cornerRadius = rowRadius,
                                    showAtPrefixForRoom = showAtPrefix
                                )
                            }
                            if (showRemaining) {
                                Spacer(GlanceModifier.height((2f * scale).dp))
                                Text(
                                    text = if (allCourses) "+ 后续还有 $remaining 节课" else "+ 后续还有 $remaining 项",
                                    style = TextStyle(
                                        fontSize = (8.2f * scale).sp,
                                        fontWeight = FontWeight.Medium,
                                        color = ColorProvider(subtextColor)
                                    ),
                                    maxLines = 1,
                                    modifier = GlanceModifier.padding(start = 3.dp)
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
private fun TodayGlanceCard(
    context: Context,
    occurrence: WidgetOccurrence,
    sectionTimes: List<Pair<String, String>>,
    nowMinutes: Int,
    isDark: Boolean,
    cardBg: Color,
    titleColor: Color,
    subtextColor: Color,
    scale: Float,
    cornerRadius: Float,
    showAtPrefixForRoom: Boolean
) {
    val baseColor = widgetHexColor(occurrence.colorHex)
    val hexRgb = WidgetCardStyle.rgb(occurrence.colorHex)
    val range = WidgetDisplayMode.resolveItemRange(occurrence, sectionTimes)
    val isOngoing = range != null && nowMinutes >= range.first && nowMinutes < range.last
    val minutesUntil = if (range != null && range.first > nowMinutes) range.first - nowMinutes else null
    val upcomingCountdown = !isOngoing && minutesUntil != null && minutesUntil in 1..180
    val statusText = when {
        isOngoing -> if (occurrence.isSchedule) "进行中" else "上课中"
        upcomingCountdown -> "${minutesUntil}分后"
        !occurrence.isSchedule -> "课程"
        else -> ""
    }
    val statusInk = when {
        isOngoing -> WidgetPalette.ongoingInk(isDark)
        upcomingCountdown -> WidgetPalette.upcomingInk(isDark)
        else -> if (isDark) {
            if (WidgetCardStyle.isLightColor(hexRgb)) baseColor else Color.White.copy(alpha = 0.92f)
        } else Color(WidgetCardStyle.deepShadeArgb(hexRgb))
    }
    val statusBg = when {
        isOngoing -> WidgetPalette.SuccessGreen.copy(alpha = 0.18f)
        upcomingCountdown -> WidgetPalette.UpcomingOrange.copy(alpha = 0.16f)
        else -> baseColor.copy(alpha = if (isDark) 0.30f else 0.18f)
    }
    val fillAlpha = when {
        isOngoing -> if (isDark) 0.28f else 0.16f
        !occurrence.isSchedule -> if (isDark) 0.22f else 0.12f
        else -> if (isDark) 0.16f else 0.08f
    }
    val fill = blendColor(baseColor, cardBg, fillAlpha)
    val borderColor = if (isOngoing) baseColor.copy(alpha = 0.35f) else {
        WidgetPalette.hairline(isDark)
    }
    val borderWidth = if (isOngoing) 0.75f else 0.5f
    val startText = extractTime(occurrence.startTime).ifBlank { if (occurrence.startSection > 0) "${occurrence.startSection}" else "--" }
    val endText = extractTime(occurrence.endTime).ifBlank { if (occurrence.endSection > 0) "${occurrence.endSection}" else "--" }
    val section = if (!occurrence.isSchedule && occurrence.startSection > 0) {
        sectionLabel(occurrence.startSection, occurrence.endSection)
    } else ""
    val room = occurrence.classroom?.takeIf { it.isNotBlank() }?.let {
        if (showAtPrefixForRoom) "@$it" else it
    }
    val meta = listOf(section, room.orEmpty()).filter { it.isNotBlank() }.joinToString(" · ")

    Box(
        modifier = GlanceModifier
            .fillMaxWidth()
            .background(borderColor)
            .cornerRadius(cornerRadius.dp)
    ) {
        Box(
            modifier = GlanceModifier
                .fillMaxWidth()
                .padding(borderWidth.dp)
                .background(fill)
                .cornerRadius((cornerRadius - borderWidth).coerceAtLeast(1f).dp)
                .clickable(actionStartActivity(widgetOccurrenceIntent(context, occurrence)))
                .padding(horizontal = (6f * scale).dp, vertical = (4f * scale).dp)
        ) {
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(
                    modifier = GlanceModifier.width((32f * scale).dp),
                    horizontalAlignment = Alignment.End
                ) {
                    Text(
                        text = startText,
                        style = TextStyle(
                            fontSize = (9.5f * scale).sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            color = ColorProvider(titleColor.copy(alpha = 0.90f))
                        ),
                        maxLines = 1
                    )
                    Text(
                        text = endText,
                        style = TextStyle(
                            fontSize = (8f * scale).sp,
                            fontFamily = FontFamily.Monospace,
                            color = ColorProvider(subtextColor)
                        ),
                        maxLines = 1
                    )
                }
                Spacer(GlanceModifier.width((6f * scale).dp))
                Box(
                    modifier = GlanceModifier
                        .width(3.dp)
                        .height((22f * scale).dp)
                        .cornerRadius(1.5.dp)
                        .background(baseColor)
                ) {}
                Spacer(GlanceModifier.width((6f * scale).dp))
                Column(modifier = GlanceModifier.defaultWeight()) {
                    Text(
                        text = occurrence.title,
                        style = TextStyle(
                            fontSize = (10.5f * scale).sp,
                            fontWeight = FontWeight.Bold,
                            color = ColorProvider(titleColor)
                        ),
                        maxLines = 1
                    )
                    if (meta.isNotBlank()) {
                        Spacer(GlanceModifier.height(1.dp))
                        Text(
                            text = meta,
                            style = TextStyle(
                                fontSize = (8.2f * scale).sp,
                                fontWeight = FontWeight.Medium,
                                color = ColorProvider(subtextColor)
                            ),
                            maxLines = 1
                        )
                    }
                }
                if (statusText.isNotBlank()) {
                    Spacer(GlanceModifier.width((3f * scale).dp))
                    Box(
                        modifier = GlanceModifier
                            .background(statusBg)
                            .cornerRadius(50.dp)
                            .padding(horizontal = (5f * scale).dp, vertical = (2f * scale).dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (isOngoing) {
                                Box(
                                    modifier = GlanceModifier
                                        .width((4.2f * scale).dp)
                                        .height((4.2f * scale).dp)
                                        .background(WidgetPalette.SuccessGreen)
                                        .cornerRadius(50.dp)
                                ) {}
                                Spacer(GlanceModifier.width((2.4f * scale).dp))
                            }
                            Text(
                                text = statusText,
                                style = TextStyle(
                                    fontSize = (8f * scale).sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ColorProvider(statusInk)
                                ),
                                maxLines = 1
                            )
                        }
                    }
                }
            }
        }
    }
}

/**
 * ExtraLarge (XL) Glance widget: smart dual-pane dashboard or full-width week grid.
 */
class ExtraLargeWeekTimetableGlanceWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            widgetRevision()
            val settings = SettingsManager.loadSettings(context)
            val widgetData = WidgetDataManager.loadWidgetData(context)
            val systemDark =
                (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            val isDark = when (settings.themeMode) {
                "dark" -> true
                "light" -> false
                else -> systemDark
            }
            val containerBg = WidgetPalette.container(isDark)
            val headerMonthColor = WidgetPalette.primary(isDark)
            val secNumColor = WidgetPalette.secondary(isDark).copy(alpha = 0.85f)
            val titleColor = WidgetPalette.primary(isDark)
            val subtextColor = WidgetPalette.secondary(isDark)
            val dividerColor = WidgetPalette.divider(isDark)
            val badgeColor = WidgetPalette.badge(isDark)
            val badgeInk = WidgetPalette.badgeInk(isDark)
            val todayTint = WidgetPalette.todayHeaderCellTint(isDark)
            val chipBg = WidgetPalette.chipBackground(isDark)

            val allSectionTimes = if (widgetData.sectionTimes.isNotEmpty()) {
                widgetData.sectionTimes
            } else {
                listOf(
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
            }
            val enrichedData = widgetData.copy(sectionTimes = allSectionTimes)

            val cal = Calendar.getInstance()
            cal.firstDayOfWeek = Calendar.MONDAY
            cal.set(Calendar.DAY_OF_WEEK, Calendar.MONDAY)
            val weekDates = mutableListOf<Pair<Int, Int>>()
            repeat(7) {
                weekDates.add((cal.get(Calendar.MONTH) + 1) to cal.get(Calendar.DAY_OF_MONTH))
                cal.add(Calendar.DAY_OF_MONTH, 1)
            }
            val monthStr = weekDates.first().first.toString()
            val dayDates = weekDates.map { it.second.toString() }
            val weekRange = "${weekDates.first().first}/${weekDates.first().second} – ${weekDates.last().first}/${weekDates.last().second}"

            val nowCal = Calendar.getInstance()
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
            val todayWeekday = todayIdx + 1
            val todayDateStr = java.time.LocalDate.now().toString()
            val todayMonth = nowCal.get(Calendar.MONTH) + 1
            val todayDay = nowCal.get(Calendar.DAY_OF_MONTH)
            val todayWeekdayName = weekdayFullName(todayIdx)
            val nowMinutes = nowCal.get(Calendar.HOUR_OF_DAY) * 60 + nowCal.get(Calendar.MINUTE)

            val availableWidth = LocalSize.current.width.value
            val availableHeight = LocalSize.current.height.value
            val displayMode = WidgetDisplayMode.normalize(settings.widgetExtraLargeDisplayMode)
            val timeRangeMode = WidgetDisplayMode.normalizeTimeRange(settings.widgetExtraLargeTimeRangeMode)
            val useDualPane = displayMode == WidgetDisplayMode.SMART

            val todayItems = WidgetDisplayMode.todayItems(enrichedData, todayDateStr, todayWeekday)
            // Mirrors macOS prioritizeTodayItems: suppress events overlapping courses, keep ongoing/upcoming.
            val todayActiveItems = WidgetDisplayMode
                .suppressEventsOverlappingCourses(todayItems, allSectionTimes)
                .filter { item ->
                    val range = WidgetDisplayMode.resolveItemRange(item, allSectionTimes)
                    range == null || range.last > nowMinutes
                }
            val rowRadius = minOf(8f, maxOf(5f, settings.cardCornerRadius + 1f))
            // Smart ExtraLarge dual-pane mirrors macOS: the right week grid shows courses only.
            val gridData = if (useDualPane) {
                WidgetDisplayMode.filterDataForMode(enrichedData, WidgetDisplayMode.COURSES_ONLY)
            } else {
                WidgetDisplayMode.filterDataForMode(enrichedData, displayMode, nowMinutes)
            }
            val minuteWindow = WidgetDisplayMode.gridMinuteWindow(
                items = gridData.items,
                mode = if (useDualPane) WidgetDisplayMode.COURSES_ONLY else displayMode,
                sectionTimes = allSectionTimes,
                timeRangeMode = timeRangeMode,
                nowMinutes = nowMinutes
            )
            val layout = androidx.compose.runtime.remember(gridData, minuteWindow) {
                WidgetWeekLayout.build(gridData, minuteWindow = minuteWindow, proportional = true)
            }
            val weekTitle = "第${widgetData.currentWeek}周 · $todayWeekdayName"
            val semesterLabel = widgetData.semesterName.ifEmpty { "ClassFlow" }
            val subtitle = "$weekRange · $semesterLabel"
            val courseCount = gridData.items.count { !it.isSchedule }
            val badgeText = when (displayMode) {
                WidgetDisplayMode.COURSES_ONLY -> "本周 $courseCount 节"
                WidgetDisplayMode.FOCUSED_GRID -> WidgetDisplayMode.focusedWindowLabel(nowMinutes)
                else -> "本周 ${gridData.items.size} 项"
            }

            Box(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .appWidgetBackground()
                    .cornerRadius(24.dp)
                    .background(containerBg)
                    .clickable(actionStartActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)))
                    .padding(8.dp)
            ) {
                if (useDualPane) {
                    val contentWidth = (availableWidth - 16f).coerceAtLeast(120f)
                    val contentHeight = (availableHeight - 16f).coerceAtLeast(60f)
                    val leftFraction = if (contentWidth >= 420f) 0.40f else 0.34f
                    val leftWidth = (contentWidth * leftFraction).coerceAtLeast(96f)
                    val rightWidth = (contentWidth - leftWidth - 1f).coerceAtLeast(100f)
                    val leftHeaderHeight = 24f
                    val rightGridHeight = (contentHeight - 33f).coerceAtLeast(20f)
                    val leftListHeight = (contentHeight - leftHeaderHeight).coerceAtLeast(20f)
                    val maxRows = when {
                        leftListHeight >= 300f -> 6
                        leftListHeight >= 245f -> 5
                        leftListHeight >= 190f -> 4
                        else -> 3
                    }
                    Row(modifier = GlanceModifier.fillMaxSize()) {
                        Column(
                            modifier = GlanceModifier
                                .width(leftWidth.dp)
                                .fillMaxHeight()
                                .padding(end = 4.dp)
                        ) {
                            Row(
                                modifier = GlanceModifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "${todayMonth}月${todayDay}日 $todayWeekdayName",
                                    style = TextStyle(
                                        fontSize = 10.2.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ColorProvider(headerMonthColor)
                                    ),
                                    maxLines = 1
                                )
                                Spacer(GlanceModifier.width(3.dp))
                                Box(
                                    modifier = GlanceModifier
                                        .background(badgeColor)
                                        .cornerRadius(6.dp)
                                        .padding(horizontal = 4.5.dp, vertical = 1.8.dp)
                                ) {
                                    Text(
                                        text = "第${widgetData.currentWeek}周",
                                        style = TextStyle(
                                            fontSize = 7.6.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ColorProvider(badgeInk)
                                        ),
                                        maxLines = 1
                                    )
                                }
                                Spacer(GlanceModifier.defaultWeight())
                                Text(
                                    text = "今日 ${todayItems.size}项",
                                    style = TextStyle(
                                        fontSize = 8.4.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = ColorProvider(subtextColor)
                                    ),
                                    maxLines = 1
                                )
                            }
                            Spacer(GlanceModifier.height(2.dp))
                            Box(
                                modifier = GlanceModifier
                                    .fillMaxWidth()
                                    .height(1.dp)
                                    .background(dividerColor.copy(alpha = 0.65f))
                            ) {}
                            Spacer(GlanceModifier.height(3.dp))
                            SmartTodayPane(
                                context = context,
                                todayItems = todayActiveItems,
                                sectionTimes = allSectionTimes,
                                nowMinutes = nowMinutes,
                                isDark = isDark,
                                titleColor = titleColor,
                                subtextColor = subtextColor,
                                containerBg = containerBg,
                                maxRows = maxRows,
                                cornerRadius = rowRadius,
                                showAtPrefixForRoom = settings.showAtPrefixForRoom,
                                modifier = GlanceModifier
                                    .fillMaxWidth()
                                    .defaultWeight()
                            )
                        }
                        Box(
                            modifier = GlanceModifier
                                .width(1.dp)
                                .fillMaxHeight()
                                .background(dividerColor)
                        ) {}
                        Column(
                            modifier = GlanceModifier
                                .width(rightWidth.dp)
                                .fillMaxHeight()
                                .padding(start = 4.dp)
                        ) {
                            WeekHeaderRow(
                                monthStr = monthStr,
                                dayDates = dayDates,
                                todayIdx = todayIdx,
                                isDark = isDark,
                                headerMonthColor = headerMonthColor,
                                subtextColor = subtextColor,
                                badgeColor = badgeColor,
                                badgeInk = badgeInk,
                                todayTint = todayTint,
                                compact = true,
                                highlightTodayCell = false
                            )
                            Spacer(GlanceModifier.height(3.dp))
                            if (gridData.items.isEmpty()) {
                                Box(
                                    modifier = GlanceModifier
                                        .width((rightWidth - 4f).coerceAtLeast(44f).dp)
                                        .height(rightGridHeight.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "本周暂无课程",
                                        style = TextStyle(
                                            fontSize = 9.5.sp,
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
                                    width = (rightWidth - 4f).coerceAtLeast(44f),
                                    height = rightGridHeight,
                                    axisColor = secNumColor,
                                    isDark = isDark,
                                    containerBg = containerBg,
                                    todayIdx = todayIdx,
                                    columnTint = WidgetPalette.columnTint(isDark),
                                    todayColumnTint = WidgetPalette.todayColumnTint(isDark),
                                    nowMinutes = nowMinutes,
                                    cardOpacity = settings.cardOpacity,
                                    cardCornerRadius = settings.cardCornerRadius,
                                    showAtPrefixForRoom = settings.showAtPrefixForRoom,
                                    dense = true
                                )
                            }
                        }
                    }
                } else {
                    val contentWidth = (availableWidth - 16f).coerceAtLeast(44f)
                    val contentHeight = (availableHeight - 16f).coerceAtLeast(40f)
                    val gridHeight = (contentHeight - 20f - 4f - 34f - 4f).coerceAtLeast(40f)
                    Column(modifier = GlanceModifier.fillMaxSize()) {
                        WeekTopHeader(
                            weekTitle = weekTitle,
                            subtitle = subtitle,
                            badge = badgeText,
                            titleColor = headerMonthColor,
                            subtextColor = subtextColor,
                            chipBg = chipBg,
                            compact = false
                        )
                        Spacer(GlanceModifier.height(4.dp))
                        WeekHeaderRow(
                            monthStr = monthStr,
                            dayDates = dayDates,
                            todayIdx = todayIdx,
                            isDark = isDark,
                            headerMonthColor = headerMonthColor,
                            subtextColor = subtextColor,
                            badgeColor = badgeColor,
                            badgeInk = badgeInk,
                            todayTint = todayTint,
                            compact = false,
                            highlightTodayCell = false
                        )
                        Spacer(GlanceModifier.height(4.dp))
                        if (gridData.items.isEmpty()) {
                            Box(
                                modifier = GlanceModifier
                                    .fillMaxWidth()
                                    .height(gridHeight.dp),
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
                                axisColor = secNumColor,
                                isDark = isDark,
                                containerBg = containerBg,
                                todayIdx = todayIdx,
                                columnTint = WidgetPalette.columnTint(isDark),
                                todayColumnTint = WidgetPalette.todayColumnTint(isDark),
                                nowMinutes = nowMinutes,
                                cardOpacity = settings.cardOpacity,
                                cardCornerRadius = settings.cardCornerRadius,
                                showAtPrefixForRoom = settings.showAtPrefixForRoom
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun WeekTopHeader(
    weekTitle: String,
    subtitle: String,
    badge: String,
    titleColor: Color,
    subtextColor: Color,
    chipBg: Color,
    compact: Boolean
) {
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .height(if (compact) 18.dp else 20.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = weekTitle,
            style = TextStyle(
                fontSize = if (compact) 10.sp else 11.5.sp,
                fontWeight = FontWeight.Bold,
                color = ColorProvider(titleColor)
            ),
            maxLines = 1
        )
        Spacer(GlanceModifier.width(5.dp))
        Text(
            text = subtitle,
            style = TextStyle(
                fontSize = if (compact) 7.sp else 8.sp,
                fontWeight = FontWeight.Medium,
                color = ColorProvider(subtextColor.copy(alpha = 0.85f))
            ),
            maxLines = 1,
            modifier = GlanceModifier.defaultWeight()
        )
        Spacer(GlanceModifier.width(4.dp))
        Box(
            modifier = GlanceModifier
                .background(chipBg)
                .cornerRadius(50.dp)
                .padding(horizontal = 5.dp, vertical = 1.5.dp)
        ) {
            Text(
                text = badge,
                style = TextStyle(
                    fontSize = if (compact) 7.sp else 7.5.sp,
                    fontWeight = FontWeight.Medium,
                    color = ColorProvider(subtextColor)
                ),
                maxLines = 1
            )
        }
    }
}

@Composable
internal fun WeekHeaderRow(
    monthStr: String,
    dayDates: List<String>,
    todayIdx: Int,
    isDark: Boolean,
    headerMonthColor: Color,
    subtextColor: Color,
    badgeColor: Color,
    badgeInk: Color,
    todayTint: Color,
    compact: Boolean,
    highlightTodayCell: Boolean = true
) {
    val dayNames = listOf("一", "二", "三", "四", "五", "六", "日")
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .height(if (compact) 30.dp else 34.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(
            modifier = GlanceModifier.width(if (compact) 25.dp else 27.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = monthStr,
                style = TextStyle(
                    fontSize = if (compact) 11.sp else 12.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = ColorProvider(headerMonthColor)
                )
            )
            Text(
                text = "月",
                style = TextStyle(
                    fontSize = if (compact) 8.sp else 9.sp,
                    fontWeight = FontWeight.Medium,
                    color = ColorProvider(subtextColor)
                )
            )
        }

        dayNames.forEachIndexed { idx, name ->
            val isToday = idx == todayIdx
            val cellBase = GlanceModifier.defaultWeight().fillMaxHeight()
            val cellModifier = if (isToday && highlightTodayCell) {
                cellBase.background(todayTint).cornerRadius(6.dp)
            } else cellBase
            Column(
                modifier = cellModifier,
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = name,
                    style = TextStyle(
                        fontSize = if (compact) 8.6.sp else 9.5.sp,
                        fontWeight = if (isToday) FontWeight.Bold else FontWeight.Medium,
                        color = ColorProvider(if (isToday) headerMonthColor else subtextColor)
                    ),
                    maxLines = 1
                )
                if (isToday) {
                    Box(
                        modifier = GlanceModifier
                            .width(if (compact) 18.dp else 19.dp)
                            .height(if (compact) 15.dp else 17.dp)
                            .background(badgeColor)
                            .cornerRadius(4.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = dayDates.getOrElse(idx) { "" },
                            style = TextStyle(
                                fontSize = if (compact) 9.sp else 9.8.sp,
                                fontWeight = FontWeight.Bold,
                                color = ColorProvider(badgeInk)
                            ),
                            maxLines = 1
                        )
                    }
                } else {
                    Text(
                        text = dayDates.getOrElse(idx) { "" },
                        style = TextStyle(
                            fontSize = if (compact) 8.sp else 9.sp,
                            fontWeight = FontWeight.Normal,
                            color = ColorProvider(subtextColor)
                        ),
                        maxLines = 1
                    )
                }
            }
        }
    }
}

@Composable
internal fun SmartTodayPane(
    context: Context,
    todayItems: List<WidgetOccurrence>,
    sectionTimes: List<Pair<String, String>>,
    nowMinutes: Int,
    isDark: Boolean,
    titleColor: Color,
    subtextColor: Color,
    containerBg: Color,
    maxRows: Int = 4,
    cornerRadius: Float = 7f,
    showAtPrefixForRoom: Boolean = true,
    compact: Boolean = true,
    emptyTitle: String = "今日无安排",
    emptySubtitle: String = "享受空闲或专注科研吧 ☕",
    showEmptySun: Boolean = false,
    remainingSuffix: String = "项",
    modifier: GlanceModifier = GlanceModifier
) {
    Column(modifier = modifier) {
        if (todayItems.isEmpty()) {
            Box(
                modifier = GlanceModifier.fillMaxSize(),
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    if (showEmptySun) {
                        Text(
                            text = "☀",
                            style = TextStyle(
                                fontSize = if (compact) 18.sp else 22.sp,
                                fontWeight = FontWeight.Bold,
                                color = ColorProvider(WidgetPalette.UpcomingOrange)
                            ),
                            maxLines = 1
                        )
                        Spacer(GlanceModifier.height(2.dp))
                    }
                    Text(
                        text = emptyTitle,
                        style = TextStyle(
                            fontSize = if (compact) 10.5.sp else 12.sp,
                            fontWeight = FontWeight.Bold,
                            color = ColorProvider(titleColor)
                        ),
                        maxLines = 1
                    )
                    Spacer(GlanceModifier.height(2.dp))
                    Text(
                        text = emptySubtitle,
                        style = TextStyle(
                            fontSize = if (compact) 8.sp else 9.5.sp,
                            color = ColorProvider(subtextColor)
                        ),
                        maxLines = 1
                    )
                }
            }
        } else {
            val visible = todayItems.take(maxRows)
            visible.chunked(3).forEachIndexed { chunkIndex, chunk ->
                if (chunkIndex > 0) Spacer(GlanceModifier.height(3.dp))
                Column(modifier = GlanceModifier.fillMaxWidth()) {
                    chunk.forEachIndexed { index, occurrence ->
                        if (index > 0) Spacer(GlanceModifier.height(3.dp))
                        SmartTodayRow(
                            context = context,
                            occurrence = occurrence,
                            sectionTimes = sectionTimes,
                            nowMinutes = nowMinutes,
                            isDark = isDark,
                            titleColor = titleColor,
                            subtextColor = subtextColor,
                            containerBg = containerBg,
                            cornerRadius = cornerRadius,
                            showAtPrefixForRoom = showAtPrefixForRoom,
                            compact = compact
                        )
                    }
                }
            }
            if (todayItems.size > visible.size) {
                Spacer(GlanceModifier.height(2.dp))
                Text(
                    text = "+ 后续还有 ${todayItems.size - visible.size} $remainingSuffix",
                    style = TextStyle(
                        fontSize = 8.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = ColorProvider(subtextColor)
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier.padding(start = 2.dp)
                )
            }
        }
    }
}

@Composable
internal fun SmartTodayRow(
    context: Context,
    occurrence: WidgetOccurrence,
    sectionTimes: List<Pair<String, String>>,
    nowMinutes: Int,
    isDark: Boolean,
    titleColor: Color,
    subtextColor: Color,
    containerBg: Color,
    cornerRadius: Float,
    showAtPrefixForRoom: Boolean,
    compact: Boolean = true
) {
    val timeFont = if (compact) 9.5f else 10f
    val endFont = if (compact) 8f else 8.5f
    val titleFont = if (compact) 10.5f else 11f
    val metaFont = if (compact) 8.5f else 9f
    val rowPadH = if (compact) 6.dp else 8.dp
    val rowPadV = if (compact) 4.dp else 5.dp
    val timeCol = if (compact) 32.dp else 35.dp
    val barHeight = if (compact) 22.dp else 25.dp
    val startText = extractTime(occurrence.startTime).ifBlank {
        if (occurrence.startSection > 0) "${occurrence.startSection}" else "--"
    }
    val endText = extractTime(occurrence.endTime).ifBlank {
        if (occurrence.endSection > 0) "${occurrence.endSection}" else "--"
    }
    val baseColor = widgetHexColor(occurrence.colorHex)
    val hexRgb = WidgetCardStyle.rgb(occurrence.colorHex)
    val range = WidgetDisplayMode.resolveItemRange(occurrence, sectionTimes)
    val isActive = range != null && nowMinutes >= range.first && nowMinutes < range.last
    val minutesUntil = if (range != null && range.first > nowMinutes) range.first - nowMinutes else null
    val upcomingCountdown = !isActive && minutesUntil != null && minutesUntil in 1..180
    val statusText = when {
        isActive -> if (occurrence.isSchedule) "进行中" else "上课中"
        upcomingCountdown -> "${minutesUntil}分后"
        !occurrence.isSchedule -> "课程"
        else -> ""
    }
    val statusInk = when {
        isActive -> WidgetPalette.ongoingInk(isDark)
        upcomingCountdown -> WidgetPalette.upcomingInk(isDark)
        else -> if (isDark) {
            if (WidgetCardStyle.isLightColor(hexRgb)) baseColor else Color.White.copy(alpha = 0.92f)
        } else Color(WidgetCardStyle.deepShadeArgb(hexRgb))
    }
    val statusBg = when {
        isActive -> WidgetPalette.SuccessGreen.copy(alpha = 0.18f)
        upcomingCountdown -> WidgetPalette.UpcomingOrange.copy(alpha = 0.16f)
        else -> baseColor.copy(alpha = if (isDark) 0.30f else 0.18f)
    }
    val fillAlpha = when {
        isActive -> if (isDark) 0.28f else 0.16f
        !occurrence.isSchedule -> if (isDark) 0.22f else 0.12f
        else -> if (isDark) 0.16f else 0.08f
    }
    val fill = blendColor(baseColor, containerBg, fillAlpha)
    val borderColor = if (isActive) baseColor.copy(alpha = 0.35f) else {
        WidgetPalette.hairline(isDark)
    }
    val borderWidth = if (isActive) 0.75f else 0.5f
    val section = if (!occurrence.isSchedule && occurrence.startSection > 0) {
        sectionLabel(occurrence.startSection, occurrence.endSection)
    } else ""
    val room = occurrence.classroom?.takeIf { it.isNotBlank() }?.let {
        if (showAtPrefixForRoom) "@$it" else it
    }
    val meta = listOf(section, room.orEmpty()).filter { it.isNotBlank() }.joinToString(" · ")

    Box(
        modifier = GlanceModifier
            .fillMaxWidth()
            .background(borderColor)
            .cornerRadius(cornerRadius.dp)
    ) {
        Box(
            modifier = GlanceModifier
                .fillMaxWidth()
                .padding(borderWidth.dp)
                .background(fill)
                .cornerRadius((cornerRadius - borderWidth).coerceAtLeast(1f).dp)
                .clickable(actionStartActivity(widgetOccurrenceIntent(context, occurrence)))
                .padding(horizontal = rowPadH, vertical = rowPadV)
        ) {
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(
                    modifier = GlanceModifier.width(timeCol),
                    horizontalAlignment = Alignment.End
                ) {
                    Text(
                        text = startText,
                        style = TextStyle(
                            fontSize = timeFont.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            color = ColorProvider(titleColor.copy(alpha = 0.90f))
                        ),
                        maxLines = 1
                    )
                    if (endText.isNotBlank()) {
                        Text(
                            text = endText,
                            style = TextStyle(
                                fontSize = endFont.sp,
                                fontFamily = FontFamily.Monospace,
                                color = ColorProvider(subtextColor)
                            ),
                            maxLines = 1
                        )
                    }
                }
                Spacer(GlanceModifier.width(6.dp))
                Box(
                    modifier = GlanceModifier
                        .width(3.dp)
                        .height(barHeight)
                        .cornerRadius(1.5.dp)
                        .background(baseColor)
                ) {}
                Spacer(GlanceModifier.width(6.dp))
                Column(modifier = GlanceModifier.defaultWeight()) {
                    Text(
                        text = occurrence.title,
                        style = TextStyle(
                            fontSize = titleFont.sp,
                            fontWeight = FontWeight.Bold,
                            color = ColorProvider(titleColor)
                        ),
                        maxLines = 1
                    )
                    if (meta.isNotBlank()) {
                        Spacer(GlanceModifier.height(1.dp))
                        Text(
                            text = meta,
                            style = TextStyle(
                                fontSize = metaFont.sp,
                                fontWeight = FontWeight.Medium,
                                color = ColorProvider(subtextColor)
                            ),
                            maxLines = 1
                        )
                    }
                }
                if (statusText.isNotBlank()) {
                    Spacer(GlanceModifier.width(3.dp))
                    Box(
                        modifier = GlanceModifier
                            .background(statusBg)
                            .cornerRadius(50.dp)
                            .padding(horizontal = 5.dp, vertical = 2.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (isActive) {
                                Box(
                                    modifier = GlanceModifier
                                        .width(4.2.dp)
                                        .height(4.2.dp)
                                        .background(WidgetPalette.SuccessGreen)
                                        .cornerRadius(50.dp)
                                ) {}
                                Spacer(GlanceModifier.width(2.4.dp))
                            }
                            Text(
                                text = statusText,
                                style = TextStyle(
                                    fontSize = 8.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ColorProvider(statusInk)
                                ),
                                maxLines = 1
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun WeekTimelineBoard(
    context: Context,
    layout: WidgetWeekLayout.Layout,
    width: Float,
    height: Float,
    axisColor: Color,
    isDark: Boolean,
    containerBg: Color,
    todayIdx: Int,
    columnTint: Color,
    todayColumnTint: Color,
    nowMinutes: Int,
    cardOpacity: Float,
    cardCornerRadius: Float,
    showAtPrefixForRoom: Boolean,
    dense: Boolean = false
) {
    val axisWidth = if (dense) 23f else 33f
    val dayWidth = ((width - axisWidth) / 7f).coerceAtLeast(1f)
    val bands = layout.bands
    if (bands.isEmpty()) return
    val layoutTop = layout.y(bands.first().start)
    val layoutBottom = layout.y(bands.last().end)
    val layoutHeight = (layoutBottom - layoutTop).coerceAtLeast(1f)
    // Scale the whole day window into the widget height so every band is visible without scrolling.
    val scale = height.coerceAtLeast(1f) / layoutHeight
    val firstMinute = bands.first().start
    val lastMinute = bands.last().end
    var firstTick = ((firstMinute + 59) / 60) * 60
    if (firstTick % 120 != 0) firstTick += 60
    val hourTicks = generateSequence(firstTick) { it + 120 }
        .takeWhile { it <= lastMinute }
        .toList()
    val bandHeights = bands.map { (layout.height(it) * scale).coerceAtLeast(0.4f) }
    val points = layout.offsets.keys.sorted()
    fun yForMinute(minute: Int): Float {
        if (minute <= firstMinute) return 0f
        if (minute >= lastMinute) return height
        var low = 0
        var high = points.size - 1
        while (low + 1 < high) {
            val mid = (low + high) / 2
            if (points[mid] <= minute) low = mid else high = mid
        }
        val p0 = points[low]
        val p1 = points[high]
        val y0 = (layout.y(p0) - layoutTop) * scale
        val y1 = (layout.y(p1) - layoutTop) * scale
        val fraction = if (p1 == p0) 0f else (minute - p0).toFloat() / (p1 - p0)
        return y0 + (y1 - y0) * fraction
    }
    val isDenseWidth = width < 420f

    Box(modifier = GlanceModifier.fillMaxWidth().height(height.coerceAtLeast(1f).dp)) {
        // Faint two-hour guide lines sit behind the course cards (chunked to Glance's 10-child limit).
        hourTicks.filter { minute ->
            val y = yForMinute(minute)
            y > 0.5f && y < height - 0.5f
        }.chunked(6).forEach { tickChunk ->
            Box(modifier = GlanceModifier.fillMaxSize()) {
                tickChunk.forEach { minute ->
                    val y = yForMinute(minute)
                    Box(
                        modifier = GlanceModifier
                            .fillMaxWidth()
                            .padding(top = y.dp)
                            .padding(start = axisWidth.dp)
                    ) {
                        Box(
                            modifier = GlanceModifier
                                .fillMaxWidth()
                                .height(1.dp)
                                .background(
                                    WidgetPalette.gridLine(
                                        isDark = isDark,
                                        edge = minute == hourTicks.first() || minute == hourTicks.last()
                                    )
                                )
                        ) {}
                    }
                }
            }
        }
        Column(modifier = GlanceModifier.fillMaxWidth()) {
            val bandChunkSize = when {
                bands.size <= 60 -> 6
                else -> ((bands.size + 99) / 100).coerceIn(1, 10)
            }
            bands.withIndex().chunked(bandChunkSize).chunked(10).forEach { chunkGroup ->
                Column(modifier = GlanceModifier.fillMaxWidth()) {
                    chunkGroup.forEach { bandChunk ->
                        Column(modifier = GlanceModifier.fillMaxWidth()) {
                            bandChunk.forEach { indexedBand ->
                                val index = indexedBand.index
                                val band = indexedBand.value
                                val bandHeight = bandHeights[index]
                                Row(modifier = GlanceModifier.fillMaxWidth().height(bandHeight.dp)) {
                                    Box(modifier = GlanceModifier.width(axisWidth.dp).fillMaxHeight()) {}
                                    for (day in 1..7) {
                                        val cellBase = GlanceModifier.defaultWeight().fillMaxHeight()
                                        val cellModifier = cellBase.background(
                                            if (day - 1 == todayIdx) todayColumnTint else columnTint
                                        )
                                        Box(modifier = cellModifier) {
                                            BoardCards(
                                                context = context,
                                                cards = band.cards.filter { it.occurrence.dayOfWeek == day },
                                                layout = layout,
                                                band = band,
                                                dayWidth = dayWidth,
                                                isDark = isDark,
                                                containerBg = containerBg,
                                                scale = scale,
                                                isDenseWidth = isDenseWidth,
                                                cardOpacity = cardOpacity,
                                                cardCornerRadius = cardCornerRadius,
                                                showAtPrefixForRoom = showAtPrefixForRoom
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
        // Time axis labels are positioned against the same piecewise time scale as the cards.
        Box(modifier = GlanceModifier.width(axisWidth.dp).height(height.coerceAtLeast(1f).dp)) {
            hourTicks.forEach { minute ->
                val y = yForMinute(minute).coerceIn(0f, height)
                val top = (y - 7f).coerceIn(0f, (height - 12f).coerceAtLeast(0f))
                Box(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .padding(top = top.dp),
                    contentAlignment = Alignment.CenterEnd
                ) {
                    Text(
                        text = if (dense) String.format(java.util.Locale.ROOT, "%02d", minute / 60) else formatMinute(minute),
                        style = TextStyle(
                            fontSize = if (dense) 8.sp else 8.5.sp,
                            fontWeight = FontWeight.Medium,
                            fontFamily = FontFamily.Monospace,
                            color = ColorProvider(axisColor)
                        ),
                        maxLines = 1
                    )
                }
            }
        }
        if (nowMinutes in firstMinute..lastMinute) {
            val y = yForMinute(nowMinutes).coerceIn(0f, (height - 1.5f).coerceAtLeast(0f))
            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .padding(top = y.dp)
                    .padding(
                        start = (axisWidth + dayWidth * todayIdx).dp,
                        end = (dayWidth * (6 - todayIdx)).dp
                    )
            ) {
                Box(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .height(1.5.dp)
                        .background(WidgetPalette.NowLine.copy(alpha = 0.85f))
                ) {}
            }
        }
    }
}

private data class GridCardTypography(
    val showsTitle: Boolean,
    val titleFontSize: Float,
    val titleLineLimit: Int,
    val showFooter: Boolean,
    val footerFontSize: Float,
    val paddingVertical: Float,
    val padLeading: Float,
    val padTrailing: Float
)

/** Mirrors macOS WidgetWeekLayoutEngine.gridCardTypography. */
private fun gridCardTypography(
    height: Float,
    width: Float,
    isDenseWidth: Boolean,
    isCourse: Boolean,
    hasFooter: Boolean,
    laneCount: Int
): GridCardTypography {
    val padLeading = if (isCourse) (if (isDenseWidth) 3.0f else 4.5f) else (if (isDenseWidth) 4.5f else 5.5f)
    val padTrailing = if (isDenseWidth) 2.5f else 4.0f
    // Android single week widget can be narrower than the macOS XL canvas: shrink text slightly on
    // narrow columns so titles keep the same line budget instead of clipping early.
    val widthScale = (width / 48f).coerceIn(0.82f, 1f)
    return when {
        height >= 30f -> {
            val padV = 2.5f
            val sizeTier = if (height >= 70f) 2 else if (height >= 52f) 1 else 0
            val fontSize = ((if (isDenseWidth) 8.0f else 8.5f) + sizeTier) * widthScale
            val footerFontSize = ((if (isDenseWidth) 6.5f else 7.0f) + if (sizeTier >= 1) 0.5f else 0f) * widthScale
            val estLineHeight = fontSize * 1.2f
            val footerReserve = if (hasFooter) footerFontSize + 3.5f else 0f
            val avail = (height - padV * 2f - footerReserve).coerceAtLeast(0f)
            val lines = maxOf(1, ((avail + 0.5f) / estLineHeight).toInt())
            GridCardTypography(true, fontSize, lines, hasFooter, footerFontSize, padV, padLeading, padTrailing)
        }
        height >= 19f -> {
            val padV = 1.5f
            val fontSize = (if (isDenseWidth) 7.5f else 8.0f) * widthScale
            val estLineHeight = (if (isDenseWidth) 9.0f else 9.6f) * widthScale
            val allowFooter = isCourse && hasFooter && height >= 26f && width >= 30f
            val footerReserve = if (allowFooter) 8.5f else 0f
            val avail = (height - padV * 2f - footerReserve).coerceAtLeast(0f)
            val lines = maxOf(1, ((avail + 0.5f) / estLineHeight).toInt())
            GridCardTypography(true, fontSize, lines, allowFooter, 6.5f, padV, padLeading, padTrailing)
        }
        height >= 10f || laneCount == 1 -> {
            GridCardTypography(
                true, (if (isDenseWidth) 6.8f else 7.2f) * widthScale, 1, false, 6.5f * widthScale, 0.5f, padLeading, padTrailing
            )
        }
        else -> GridCardTypography(false, 6.5f, 1, false, 6.5f, 0.5f, padLeading, padTrailing)
    }
}

@Composable
private fun BoardCards(
    context: Context,
    cards: List<WidgetWeekLayout.Card>,
    layout: WidgetWeekLayout.Layout,
    band: WidgetWeekLayout.Band,
    dayWidth: Float,
    isDark: Boolean,
    containerBg: Color,
    scale: Float,
    isDenseWidth: Boolean,
    cardOpacity: Float,
    cardCornerRadius: Float,
    showAtPrefixForRoom: Boolean
) {
    if (cards.size > 8) {
        cards.chunked((cards.size + 1) / 2).forEach { group ->
            Box(modifier = GlanceModifier.fillMaxSize()) {
                BoardCards(
                    context, group, layout, band, dayWidth, isDark, containerBg, scale,
                    isDenseWidth, cardOpacity, cardCornerRadius, showAtPrefixForRoom
                )
            }
        }
    } else {
        cards.forEach { card ->
            val item = card.occurrence
            val top = ((layout.y(card.start) - layout.y(band.start)) * scale).coerceAtLeast(0f)
            val bottom = ((layout.y(band.end) - layout.y(card.end)) * scale).coerceAtLeast(0f)
            val columnWidth = dayWidth / card.laneCount
            val left = columnWidth * card.lane
            val right = dayWidth - left - columnWidth
            val cardHeight = ((layout.y(card.end) - layout.y(card.start)) * scale).coerceAtLeast(2f)
            val cardWidth = (columnWidth - 2f).coerceAtLeast(4f)
            val isCourse = !item.isSchedule
            val baseColor = widgetHexColor(item.colorHex)
            val hexRgb = WidgetCardStyle.rgb(item.colorHex)
            val corner = minOf(if (isDenseWidth) 5.5f else 7.0f, maxOf(3.5f, cardCornerRadius))
            val courseOpacity = if (isDark) minOf(cardOpacity, 0.82f) else cardOpacity.coerceIn(0.75f, 0.92f)
            val fillColor = if (isCourse) {
                blendColor(baseColor, containerBg, courseOpacity)
            } else {
                blendColor(baseColor, containerBg, if (isDark) 0.30f else 0.16f)
            }
            val borderColor = if (isCourse) {
                baseColor.copy(alpha = if (isDark) 0.35f else 0.22f)
            } else {
                baseColor.copy(alpha = if (isDark) 0.28f else 0.16f)
            }
            val titleColor = if (isCourse) {
                if (WidgetCardStyle.useDarkText(hexRgb)) WidgetPalette.LightPrimary else Color.White.copy(alpha = 0.96f)
            } else if (isDark) Color.White.copy(alpha = 0.95f) else WidgetPalette.LightPrimary.copy(alpha = 0.90f)
            val metaColor = if (isCourse) titleColor.copy(alpha = 0.82f) else {
                WidgetPalette.secondary(isDark)
            }
            val displayTitle = if (cardWidth < 58f) {
                item.title.dropWhile { !it.isLetterOrDigit() }.ifBlank { item.title }
            } else item.title
            val roomLabel = item.classroom?.takeIf { it.isNotBlank() }?.let {
                if (showAtPrefixForRoom) "@$it" else it
            }
            val startTime = extractTime(item.startTime)
            val endTime = extractTime(item.endTime)
            val footerText: String? = when {
                roomLabel != null && cardWidth >= 24f -> roomLabel
                item.startTime.isNotBlank() && startTime.isNotBlank() && cardWidth >= 28f -> {
                    if (!isDenseWidth && cardWidth >= 66f && item.endTime.isNotBlank() && endTime.isNotBlank()) {
                        "$startTime-$endTime"
                    } else startTime
                }
                else -> null
            }
            val typo = gridCardTypography(
                height = cardHeight,
                width = cardWidth,
                isDenseWidth = isDenseWidth,
                isCourse = isCourse,
                hasFooter = footerText != null,
                laneCount = card.laneCount
            )
            val innerCorner = (corner - 0.5f).coerceAtLeast(1f)

            Box(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .padding(
                        start = (left + 1.5f).dp,
                        end = (right + 1.5f).dp,
                        top = (top + 1f).dp,
                        bottom = (bottom + 1f).dp
                    )
            ) {
                Box(
                    modifier = GlanceModifier
                        .fillMaxSize()
                        .background(borderColor)
                        .cornerRadius(corner.dp)
                        .padding(0.5.dp)
                        .background(fillColor)
                        .cornerRadius(innerCorner.dp)
                        .clickable(actionStartActivity(widgetOccurrenceIntent(context, item)))
                ) {
                    if (isCourse) {
                        // Glass reflection: top ~half fades from white 0.18/0.08 to transparent.
                        val bandHeight = (cardHeight * 0.16f).coerceAtMost(8f)
                        if (bandHeight > 0.4f) {
                            Column(modifier = GlanceModifier.fillMaxWidth()) {
                                Box(
                                    modifier = GlanceModifier
                                        .fillMaxWidth()
                                        .height(bandHeight.dp)
                                        .background(Color.White.copy(alpha = if (isDark) 0.07f else 0.16f))
                                ) {}
                                Box(
                                    modifier = GlanceModifier
                                        .fillMaxWidth()
                                        .height(bandHeight.dp)
                                        .background(Color.White.copy(alpha = if (isDark) 0.045f else 0.10f))
                                ) {}
                                Box(
                                    modifier = GlanceModifier
                                        .fillMaxWidth()
                                        .height(bandHeight.dp)
                                        .background(Color.White.copy(alpha = if (isDark) 0.015f else 0.04f))
                                ) {}
                            }
                        }
                    }
                    if (isCourse) {
                        if (typo.showsTitle) {
                            Column(
                                modifier = GlanceModifier
                                    .fillMaxSize()
                                    .padding(
                                        start = typo.padLeading.dp,
                                        end = typo.padTrailing.dp,
                                        top = typo.paddingVertical.dp,
                                        bottom = typo.paddingVertical.dp
                                    )
                            ) {
                                Text(
                                    text = displayTitle,
                                    style = TextStyle(
                                        fontSize = typo.titleFontSize.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ColorProvider(titleColor)
                                    ),
                                    maxLines = typo.titleLineLimit
                                )
                                if (typo.showFooter && footerText != null) {
                                    Spacer(GlanceModifier.defaultWeight())
                                    Text(
                                        text = footerText,
                                        style = TextStyle(
                                            fontSize = typo.footerFontSize.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = ColorProvider(metaColor)
                                        ),
                                        maxLines = 1
                                    )
                                }
                            }
                        }
                    } else {
                        Row(modifier = GlanceModifier.fillMaxSize()) {
                            Box(
                                modifier = GlanceModifier
                                    .padding(top = 1.dp, bottom = 1.dp)
                                    .width(2.5.dp)
                                    .fillMaxHeight()
                                    .background(baseColor)
                                    .cornerRadius(1.dp)
                            ) {}
                            Box(modifier = GlanceModifier.defaultWeight().fillMaxHeight()) {
                                if (typo.showsTitle) {
                                    Column(
                                        modifier = GlanceModifier
                                            .fillMaxSize()
                                            .padding(
                                                start = (typo.padLeading - 2.5f).coerceAtLeast(0.5f).dp,
                                                end = typo.padTrailing.dp,
                                                top = typo.paddingVertical.dp,
                                                bottom = typo.paddingVertical.dp
                                            )
                                    ) {
                                        Text(
                                            text = displayTitle,
                                            style = TextStyle(
                                                fontSize = typo.titleFontSize.sp,
                                                fontWeight = FontWeight.Medium,
                                                color = ColorProvider(titleColor)
                                            ),
                                            maxLines = typo.titleLineLimit
                                        )
                                        if (typo.showFooter && footerText != null) {
                                            Spacer(GlanceModifier.defaultWeight())
                                            Text(
                                                text = footerText,
                                                style = TextStyle(
                                                    fontSize = typo.footerFontSize.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = ColorProvider(metaColor)
                                                ),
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

internal fun widgetOccurrenceIntent(context: Context, occurrence: WidgetOccurrence): Intent =
    widgetOccurrenceIntent(context, occurrence.id, occurrence.weekNumber)

internal fun widgetOccurrenceIntent(context: Context, id: String, week: Int): Intent =
    Intent(context, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        .setAction("org.classflow.WIDGET_OCCURRENCE")
        .setData(android.net.Uri.parse("classflow://widget/" + android.net.Uri.encode(id)))
        .putExtra("widget_occurrence_id", id)
        .putExtra("widget_week", week)
        .putExtra("open_tab", "timetable")

// Glance Receivers
class NextClassWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NextClassGlanceWidget()
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val pending = goAsync()
        NextClassWidgetRefresh.request(context) { pending.finish() }
    }

    override fun onDisabled(context: Context) {
        NextClassWidgetRefresh.cancelIfNoWidgets(context)
        super.onDisabled(context)
    }
}

class TodayClassesWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TodayClassesGlanceWidget()
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val pending = goAsync()
        NextClassWidgetRefresh.request(context) { pending.finish() }
    }

    override fun onDisabled(context: Context) {
        NextClassWidgetRefresh.cancelIfNoWidgets(context)
        super.onDisabled(context)
    }
}

class WeekTimetableWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = LargeWeekTimetableGlanceWidget()
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val pending = goAsync()
        NextClassWidgetRefresh.request(context) { pending.finish() }
    }

    override fun onDisabled(context: Context) {
        NextClassWidgetRefresh.cancelIfNoWidgets(context)
        super.onDisabled(context)
    }
}

class ExtraLargeWeekTimetableWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ExtraLargeWeekTimetableGlanceWidget()
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val pending = goAsync()
        NextClassWidgetRefresh.request(context) { pending.finish() }
    }

    override fun onDisabled(context: Context) {
        NextClassWidgetRefresh.cancelIfNoWidgets(context)
        super.onDisabled(context)
    }
}
