package org.classflow.ui.timetable

import android.content.Context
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
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.WidgetDataManager
import org.classflow.data.local.WidgetOccurrence
import org.classflow.data.model.AppSettings
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.SectionTime
import org.classflow.ui.components.parseHexColor
import org.classflow.ui.theme.ClassFlowTheme
import org.classflow.widgets.WidgetCardStyle
import org.classflow.widgets.WidgetPalette
import org.classflow.widgets.WidgetDisplayMode
import org.classflow.widgets.WidgetWeekLayout

@Composable
fun AppearanceSettingsDialog(
    appSettings: AppSettings,
    onUpdateSettings: (AppSettings) -> Unit,
    onDismiss: () -> Unit
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text("课表外观与壁纸设置", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
        },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                // Theme Mode
                Text("外观模式", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    listOf("system" to "跟随系统", "light" to "浅色", "dark" to "深色").forEach { (mode, label) ->
                        FilterChip(
                            selected = appSettings.themeMode == mode,
                            onClick = { onUpdateSettings(appSettings.copy(themeMode = mode)) },
                            label = { Text(label) }
                        )
                    }
                }

                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.35f))

                // Wallpaper Preset Selection
                Text("壁纸背景风格", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val wallpapers = listOf(
                        "anime_blue" to "动漫暮光 (WakeUp 经典蓝紫)",
                        "default" to "极简黑曜 (精细磨砂玻璃)",
                        "forest_twilight" to "静谧幽林 (自然墨绿)"
                    )
                    wallpapers.forEach { (preset, label) ->
                        FilterChip(
                            selected = appSettings.wallpaperPreset == preset,
                            onClick = { onUpdateSettings(appSettings.copy(wallpaperPreset = preset)) },
                            label = { Text(label, fontSize = 12.sp) },
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }

                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.35f))

                // Card Opacity Slider
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("课表卡片不透明度", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                    Text(
                        text = "${(appSettings.cardOpacity * 100).toInt()}%",
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.primary
                    )
                }
                Slider(
                    value = appSettings.cardOpacity,
                    onValueChange = { onUpdateSettings(appSettings.copy(cardOpacity = it)) },
                    valueRange = 0.30f..1.0f,
                    steps = 14
                )
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text("完成")
            }
        }
    )
}

@Composable
private fun WidgetPreviewPill(
    text: String,
    background: Color,
    contentColor: Color,
    fontSize: androidx.compose.ui.unit.TextUnit = 8.5.sp,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(50))
            .background(background)
            .padding(horizontal = 5.dp, vertical = 2.dp)
    ) {
        Text(
            text = text,
            fontSize = fontSize,
            fontWeight = FontWeight.SemiBold,
            color = contentColor,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun WidgetPreviewCard(
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val palette = ClassFlowTheme.colors
    val cardBg = WidgetPalette.container(palette.isDark)
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(18.dp),
        color = cardBg,
        shadowElevation = 12.dp,
        border = BorderStroke(0.5.dp, Color.White.copy(alpha = 0.22f))
    ) {
        content()
    }
}

@Composable
private fun SampleNextClassWidgetPreview() {
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val chipBg = WidgetPalette.chipBackground(dark)
    val divider = WidgetPalette.divider(dark)
    val courseColor = Color(0xFF56A3A6)
    WidgetPreviewCard(
        modifier = Modifier
            .width(164.dp)
            .height(164.dp)
    ) {
        Column(modifier = Modifier.fillMaxSize().padding(11.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "第 8 周 · 周四",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = subColor,
                    maxLines = 1,
                    modifier = Modifier.weight(1f)
                )
                WidgetPreviewPill(
                    text = "● 进行中",
                    background = WidgetPalette.SuccessGreen.copy(alpha = 0.18f),
                    contentColor = WidgetPalette.ongoingInk(dark)
                )
            }
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.Top) {
                Box(
                    modifier = Modifier
                        .padding(top = 2.dp)
                        .width(3.5.dp)
                        .height(20.dp)
                        .clip(RoundedCornerShape(2.dp))
                        .background(courseColor)
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = "操作系统原理",
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = titleColor,
                    maxLines = 2,
                    lineHeight = 19.sp
                )
            }
            Spacer(Modifier.height(6.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                WidgetPreviewPill("@明德楼 108", chipBg, subColor, 8.sp)
                WidgetPreviewPill("林…", chipBg, subColor, 8.sp)
            }
            Spacer(Modifier.weight(1f))
            HorizontalDivider(color = divider.copy(alpha = 0.7f))
            Spacer(Modifier.height(4.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "第 3-4 节",
                    fontSize = 10.5.sp,
                    color = subColor,
                    maxLines = 1,
                    modifier = Modifier.weight(1f)
                )
                Text(
                    text = "10:35 - 12:20",
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace,
                    color = titleColor,
                    maxLines = 1
                )
            }
        }
    }
}

private data class PreviewTimelineItem(
    val start: String,
    val end: String,
    val title: String,
    val meta: String,
    val color: Color,
    val status: String,
    val statusColor: Color,
    val isOngoing: Boolean = false,
    val isSchedule: Boolean = false
)

@Composable
private fun PreviewTimelineRow(
    item: PreviewTimelineItem,
    compact: Boolean = false
) {
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val cardBg = WidgetPalette.container(dark)
    val fillAlpha = when {
        item.isOngoing -> if (dark) 0.28f else 0.16f
        !item.isSchedule -> if (dark) 0.22f else 0.12f
        else -> if (dark) 0.16f else 0.08f
    }
    val rowBg = Color(
        red = item.color.red * fillAlpha + cardBg.red * (1f - fillAlpha),
        green = item.color.green * fillAlpha + cardBg.green * (1f - fillAlpha),
        blue = item.color.blue * fillAlpha + cardBg.blue * (1f - fillAlpha),
        alpha = 1f
    )
    val isOngoing = item.isOngoing
    val isUpcoming = !isOngoing && item.status.contains("分后")
    val hexRgb = (item.color.toArgb() and 0xFFFFFF)
    val statusInk = when {
        isOngoing -> WidgetPalette.ongoingInk(dark)
        isUpcoming -> WidgetPalette.upcomingInk(dark)
        else -> if (dark) {
            if (WidgetCardStyle.isLightColor(hexRgb)) item.color else Color.White.copy(alpha = 0.92f)
        } else Color(WidgetCardStyle.deepShadeArgb(hexRgb))
    }
    val statusBg = when {
        isOngoing -> WidgetPalette.SuccessGreen.copy(alpha = 0.18f)
        isUpcoming -> WidgetPalette.UpcomingOrange.copy(alpha = 0.16f)
        else -> item.color.copy(alpha = if (dark) 0.30f else 0.18f)
    }
    val borderColor = if (isOngoing) item.color.copy(alpha = 0.35f) else {
        WidgetPalette.hairline(dark)
    }
    val borderWidth = if (isOngoing) 0.75.dp else 0.5.dp
    val radius = 7.dp
    val shape = RoundedCornerShape(radius)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(rowBg)
            .border(borderWidth, borderColor, shape)
            .padding(horizontal = 6.dp, vertical = if (compact) 4.dp else 5.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(
                modifier = Modifier.width(32.dp),
                horizontalAlignment = Alignment.End
            ) {
                Text(
                    text = item.start,
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace,
                    color = titleColor.copy(alpha = 0.9f),
                    maxLines = 1
                )
                Text(
                    text = item.end,
                    fontSize = 8.sp,
                    fontFamily = FontFamily.Monospace,
                    color = subColor,
                    maxLines = 1
                )
            }
            Spacer(Modifier.width(6.dp))
            Box(
                modifier = Modifier
                    .width(3.dp)
                    .height(22.dp)
                    .clip(RoundedCornerShape(1.5.dp))
                    .background(item.color)
            )
            Spacer(Modifier.width(6.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = item.title,
                    fontSize = if (compact) 10.5.sp else 11.sp,
                    fontWeight = FontWeight.Bold,
                    color = titleColor,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                if (item.meta.isNotBlank()) {
                    Spacer(Modifier.height(1.dp))
                    Text(
                        text = item.meta,
                        fontSize = if (compact) 8.5.sp else 9.sp,
                        fontWeight = FontWeight.Medium,
                        color = subColor,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
            if (item.status.isNotBlank()) {
                Spacer(Modifier.width(3.dp))
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(50))
                        .background(statusBg)
                        .padding(horizontal = 5.dp, vertical = 2.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (isOngoing) {
                            Box(
                                modifier = Modifier
                                    .size(4.2.dp)
                                    .clip(CircleShape)
                                    .background(WidgetPalette.SuccessGreen)
                            )
                            Spacer(Modifier.width(2.4.dp))
                        }
                        Text(
                            text = item.status,
                            fontSize = 8.sp,
                            fontWeight = FontWeight.Bold,
                            color = statusInk,
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

private fun previewClockText(value: String): String {
    val time = value.trim().substringAfterLast('T').substringAfterLast(' ').take(5)
    return if (Regex("\\d{2}:\\d{2}").matches(time)) time else ""
}

private fun previewMinuteText(minute: Int): String =
    String.format(java.util.Locale.ROOT, "%02d:%02d", minute / 60, minute % 60)

private fun previewWeekdayName(index: Int): String =
    listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[index.coerceIn(0, 6)]

private fun previewWeekdayFullName(index: Int): String =
    listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")[index.coerceIn(0, 6)]

private fun previewSectionLabel(start: Int, end: Int): String =
    if (start <= 0) "" else if (start == end) "第${start}节" else "第${start}-${end}节"

private fun previewMix(foreground: Color, background: Color, alpha: Float): Color {
    val a = alpha.coerceIn(0f, 1f)
    return Color(
        red = foreground.red * a + background.red * (1f - a),
        green = foreground.green * a + background.green * (1f - a),
        blue = foreground.blue * a + background.blue * (1f - a),
        alpha = 1f
    )
}

private data class PreviewOccurrence(
    val occurrence: WidgetOccurrence,
    val start: String,
    val end: String,
    val section: String,
    val classroomText: String?,
    val teacherText: String?,
    val locationText: String?,
    val range: IntRange?,
    val color: Color
)

private data class PreviewGridBlock(
    val start: Float,
    val span: Float,
    val title: String,
    val room: String,
    val color: Color,
    val lane: Int = 0,
    val laneCount: Int = 1,
    val isSchedule: Boolean = false
)

@Composable
private fun PreviewWeekGrid(
    days: List<List<PreviewGridBlock>>,
    todayIndex: Int,
    modifier: Modifier = Modifier,
    showAxis: Boolean = true,
    axisLabels: List<String> = listOf("08:00", "10:00", "12:00", "14:00", "16:00", "18:00", "20:00"),
    nowFraction: Float? = null
) {
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val subColor = WidgetPalette.secondary(dark)
    val titleColor = WidgetPalette.primary(dark)
    val containerBg = WidgetPalette.container(dark)
    BoxWithConstraints(modifier = modifier) {
        val gridHeight = maxHeight
        val dayAreaWidth = maxWidth - (if (showAxis) 24.dp else 0.dp)
        val colWidth = (dayAreaWidth - 3.dp * 6) / 7
        Row(modifier = Modifier.fillMaxSize()) {
            if (showAxis) {
                Column(
                    modifier = Modifier.width(24.dp).fillMaxHeight(),
                    verticalArrangement = Arrangement.SpaceBetween
                ) {
                    axisLabels.forEach { label ->
                        Text(
                            text = label,
                            fontSize = 6.sp,
                            fontFamily = FontFamily.Monospace,
                            color = subColor,
                            maxLines = 1
                        )
                    }
                }
            }
            val gap = 3.dp
            Box(modifier = Modifier.weight(1f).fillMaxHeight()) {
                for (lineIndex in 0..6) {
                    Box(
                        modifier = Modifier
                            .padding(top = gridHeight * (lineIndex / 6f))
                            .fillMaxWidth()
                            .height(0.5.dp)
                            .background(
                                WidgetPalette.gridLine(
                                    isDark = dark,
                                    edge = lineIndex == 0 || lineIndex == 6
                                )
                            )
                    )
                }
                if (nowFraction != null) {
                    Box(
                        modifier = Modifier
                            .padding(
                                start = colWidth * todayIndex + gap * todayIndex,
                                end = colWidth * (6 - todayIndex) + gap * (6 - todayIndex),
                                top = gridHeight * nowFraction.coerceIn(0f, 1f)
                            )
                            .fillMaxWidth()
                            .height(1.5.dp)
                            .background(WidgetPalette.NowLine.copy(alpha = 0.85f))
                    )
                }
                Row(
                    modifier = Modifier.fillMaxSize(),
                    horizontalArrangement = Arrangement.spacedBy(gap)
                ) {
                    days.forEachIndexed { idx, blocks ->
                        BoxWithConstraints(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
                                .clip(RoundedCornerShape(4.dp))
                                .background(
                                    if (idx == todayIndex) WidgetPalette.todayColumnTint(dark)
                                    else WidgetPalette.columnTint(dark)
                                )
                        ) {
                            val cellWidth = maxWidth
                            blocks.forEach { block ->
                                val laneCount = block.laneCount.coerceAtLeast(1)
                                val laneWidth = cellWidth / laneCount
                                val blockWidth = (laneWidth - 1.dp).coerceAtLeast(4.dp)
                                val blockHeight = (gridHeight * block.span).coerceAtLeast(6.dp)
                                val isCourse = !block.isSchedule
                                val shape = RoundedCornerShape(6.dp)
                                val fill = if (isCourse) {
                                    previewMix(block.color, containerBg, if (dark) 0.82f else 0.88f)
                                } else {
                                    previewMix(block.color, containerBg, if (dark) 0.30f else 0.16f)
                                }
                                val borderColor = if (isCourse) {
                                    block.color.copy(alpha = if (dark) 0.35f else 0.22f)
                                } else {
                                    block.color.copy(alpha = if (dark) 0.28f else 0.16f)
                                }
                                val hexRgb = block.color.toArgb() and 0xFFFFFF
                                val ink = if (isCourse) {
                                    Color(WidgetCardStyle.preferredForegroundArgb(hexRgb))
                                } else if (dark) {
                                    Color.White.copy(alpha = 0.95f)
                                } else {
                                    WidgetPalette.LightPrimary.copy(alpha = 0.90f)
                                }
                                val metaColor = if (isCourse) ink.copy(alpha = 0.82f) else {
                                    WidgetPalette.secondary(dark)
                                }
                                val widthScale = (blockWidth.value / 48f).coerceIn(0.82f, 1f)
                                val titleSize = (when {
                                    blockHeight >= 34.dp -> 7.6f
                                    blockHeight >= 20.dp -> 6.8f
                                    else -> 6.0f
                                } * widthScale).sp
                                val displayTitle = if (blockWidth < 58.dp) {
                                    block.title.dropWhile { !it.isLetterOrDigit() }.ifBlank { block.title }
                                } else block.title
                                Box(
                                    modifier = Modifier
                                        .offset(
                                            x = laneWidth * block.lane,
                                            y = gridHeight * block.start
                                        )
                                        .width(blockWidth)
                                        .height(blockHeight)
                                        .clip(shape)
                                        .background(fill)
                                        .border(0.5.dp, borderColor, shape)
                                ) {
                                    if (isCourse) {
                                        Box(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .fillMaxHeight(0.5f)
                                                .background(
                                                    Brush.verticalGradient(
                                                        listOf(
                                                            Color.White.copy(alpha = if (dark) 0.08f else 0.18f),
                                                            Color.Transparent
                                                        )
                                                    )
                                                )
                                        )
                                    } else {
                                        Box(
                                            modifier = Modifier
                                                .align(Alignment.CenterStart)
                                                .padding(vertical = 1.dp)
                                                .width(2.5.dp)
                                                .fillMaxHeight()
                                                .clip(RoundedCornerShape(1.dp))
                                                .background(block.color)
                                        )
                                    }
                                    Column(
                                        modifier = Modifier
                                            .fillMaxSize()
                                            .padding(
                                                start = if (isCourse) 3.dp else 5.dp,
                                                end = 2.5.dp,
                                                top = 1.5.dp,
                                                bottom = 1.5.dp
                                            )
                                    ) {
                                        Text(
                                            text = displayTitle,
                                            fontSize = titleSize,
                                            fontWeight = if (isCourse) FontWeight.Bold else FontWeight.Medium,
                                            color = ink,
                                            lineHeight = titleSize * 1.15f,
                                            maxLines = if (blockHeight < 14.dp) 1 else 2,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        if (block.room.isNotBlank() && blockHeight >= 20.dp && blockWidth >= 30.dp) {
                                            Spacer(Modifier.weight(1f))
                                            Text(
                                                text = block.room,
                                                fontSize = 5.8.sp,
                                                fontWeight = FontWeight.Medium,
                                                color = metaColor,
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
            }
        }
    }
}

@Composable
private fun PreviewWeekHeaderRow(
    monthStr: String,
    numbers: List<String>,
    todayIndex: Int,
    compact: Boolean = false,
    highlightToday: Boolean = true
) {
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val badgeColor = WidgetPalette.badge(dark)
    val badgeInk = WidgetPalette.badgeInk(dark)
    val dayNames = listOf("一", "二", "三", "四", "五", "六", "日")
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(
            modifier = Modifier.width(if (compact) 25.dp else 27.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(monthStr, fontSize = if (compact) 11.sp else 12.5.sp, fontWeight = FontWeight.Bold, color = titleColor, maxLines = 1)
            Text("月", fontSize = if (compact) 8.sp else 9.sp, fontWeight = FontWeight.Medium, color = subColor, maxLines = 1)
        }
        Row(
            modifier = Modifier.weight(1f),
            horizontalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            dayNames.forEachIndexed { idx, name ->
                val isToday = idx == todayIndex
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(5.dp))
                        .background(
                            if (isToday && highlightToday) WidgetPalette.todayHeaderCellTint(dark)
                            else Color.Transparent
                        )
                        .padding(vertical = 1.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(
                        text = name,
                        fontSize = if (compact) 8.6.sp else 9.5.sp,
                        fontWeight = if (isToday) FontWeight.Bold else FontWeight.Medium,
                        color = if (isToday) titleColor else subColor,
                        maxLines = 1
                    )
                    if (isToday) {
                        Box(
                            modifier = Modifier
                                .size(if (compact) 16.dp else 17.dp)
                                .clip(RoundedCornerShape(4.dp))
                                .background(badgeColor),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = numbers.getOrElse(idx) { "" },
                                fontSize = if (compact) 9.sp else 9.8.sp,
                                fontWeight = FontWeight.Bold,
                                color = badgeInk,
                                maxLines = 1
                            )
                        }
                    } else {
                        Text(
                            text = numbers.getOrElse(idx) { "" },
                            fontSize = if (compact) 9.sp else 9.8.sp,
                            color = subColor,
                            maxLines = 1,
                            modifier = Modifier.height(if (compact) 16.dp else 17.dp)
                        )
                    }
                }
            }
        }
    }
}

private fun samplePreviewDays(): List<List<PreviewGridBlock>> {
    val blue = Color(0xFF5B7FB5)
    val teal = Color(0xFF56A3A6)
    val purple = Color(0xFF8E7DBE)
    val red = Color(0xFFE37B75)
    val green = Color(0xFF7BB38E)
    val amber = Color(0xFFE8A87C)
    return listOf(
        listOf(
            PreviewGridBlock(0.02f, 0.15f, "数据结构与算法", "@一教 204", blue),
            PreviewGridBlock(0.33f, 0.30f, "人工智能安全", "@实验楼 C405", red)
        ),
        listOf(
            PreviewGridBlock(0.15f, 0.28f, "操作系统原理", "@明德楼 108", teal),
            PreviewGridBlock(0.33f, 0.26f, "机器学习导论", "@信息楼 B202", purple)
        ),
        listOf(
            PreviewGridBlock(0.15f, 0.28f, "数据结构与算法", "@计算机楼 A301", blue),
            PreviewGridBlock(0.33f, 0.34f, "人机交互设计", "", amber)
        ),
        listOf(
            PreviewGridBlock(0.02f, 0.15f, "操作系统原理", "@明德楼 108", teal),
            PreviewGridBlock(0.33f, 0.26f, "人工智能安全", "@实验楼 C405", red)
        ),
        listOf(
            PreviewGridBlock(0.15f, 0.18f, "机器学习导论", "@信息楼 B202", purple),
            PreviewGridBlock(0.50f, 0.20f, "学术英语写作", "@外语楼 312", green)
        ),
        emptyList(),
        emptyList()
    )
}

private fun samplePreviewModel(): WidgetPreviewModel {
    val blue = Color(0xFF5B7FB5)
    val teal = Color(0xFF56A3A6)
    val purple = Color(0xFF8E7DBE)
    val red = Color(0xFFE37B75)
    val green = Color(0xFF7BB38E)
    val amber = Color(0xFFE8A87C)
    val rows = listOf(
        PreviewTimelineItem("08:30", "10:15", "数据结构与算法", "第1-2节 · @一教 204", blue, "上课中", blue, isOngoing = true),
        PreviewTimelineItem("10:35", "12:20", "操作系统原理", "第3-4节 · @明德楼 108", teal, "25分后", teal),
        PreviewTimelineItem("14:00", "15:45", "机器学习导论", "第5-6节 · @信息楼 B202", purple, "课程", purple),
        PreviewTimelineItem("19:00", "20:30", "软件工程课程设计组会", "@创新工场 402", red, "", red, isSchedule = true)
    )
    val days = samplePreviewDays()
    val xlDays = days.map { day ->
        day.filter { it.color == blue || it.color == teal || it.color == purple }
    }
    return WidgetPreviewModel(
        weekNumber = 8,
        weekdayName = "周四",
        weekdayFullName = "星期四",
        month = 12,
        dayOfMonth = 17,
        monthLabel = "12月",
        weekRange = "12/14 – 12/20",
        semesterName = "2026-2027 第一学期",
        todayIndex = 3,
        monthStr = "12",
        dayNumbers = listOf("14", "15", "16", "17", "18", "19", "20"),
        todayRows = rows,
        todayOccurrences = emptyList(),
        totalToday = 4,
        todayCourseCount = 3,
        weekBlocks = days,
        weekItemCount = 10,
        weekCourseCount = 8,
        xlItemCount = 10,
        xlCourseCount = 8,
        axisLabels = listOf("08:00", "10:00", "12:00", "14:00", "16:00", "18:00", "20:00"),
        xlWeekBlocks = xlDays,
        xlAxisLabels = listOf("08:00", "10:00", "12:00", "14:00", "16:00", "18:00", "20:00"),
        weekNowFraction = 0.45f,
        xlNowFraction = 0.45f,
        weekDayDots = listOf(
            listOf(blue, red), listOf(teal, purple), listOf(blue, amber),
            listOf(teal, red), listOf(purple, green), emptyList(), emptyList()
        ),
        weekDayHasEvent = listOf(false, false, false, false, false, false, false),
        focusedLabel = "上午–午后",
        nowMinutes = 10 * 60
    )
}

private data class WidgetPreviewModel(
    val weekNumber: Int,
    val weekdayName: String,
    val weekdayFullName: String = weekdayName.replace("周", "星期"),
    val month: Int,
    val dayOfMonth: Int,
    val monthLabel: String,
    val weekRange: String,
    val semesterName: String,
    val todayIndex: Int,
    val monthStr: String,
    val dayNumbers: List<String>,
    val todayRows: List<PreviewTimelineItem>,
    val todayOccurrences: List<PreviewOccurrence>,
    val totalToday: Int,
    val todayCourseCount: Int,
    val weekBlocks: List<List<PreviewGridBlock>>,
    val weekItemCount: Int,
    val weekCourseCount: Int,
    val xlItemCount: Int,
    val xlCourseCount: Int,
    val axisLabels: List<String>,
    val xlWeekBlocks: List<List<PreviewGridBlock>>,
    val xlAxisLabels: List<String>,
    val weekNowFraction: Float?,
    val xlNowFraction: Float?,
    val weekDayDots: List<List<Color>>,
    val weekDayHasEvent: List<Boolean>,
    val focusedLabel: String,
    val nowMinutes: Int
)

private fun buildWidgetPreviewModel(context: Context, settings: AppSettings): WidgetPreviewModel? {
    val data = runCatching { WidgetDataManager.loadWidgetData(context) }.getOrNull() ?: return null
    if (data.items.isEmpty()) return null
    val today = java.time.LocalDate.now()
    val monday = today.with(java.time.temporal.TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY))
    val dates = (0..6).map { monday.plusDays(it.toLong()) }
    val todayIndex = today.dayOfWeek.value - 1
    val sectionTimes = data.sectionTimes
    val nowMinutes = java.time.LocalTime.now().let { it.hour * 60 + it.minute }

    fun toPreview(occ: WidgetOccurrence): PreviewOccurrence {
        val range = WidgetDisplayMode.resolveItemRange(occ, sectionTimes)
        val start = previewClockText(occ.startTime).ifBlank {
            range?.first?.let(::previewMinuteText) ?: if (occ.startSection > 0) occ.startSection.toString() else "--"
        }
        val end = previewClockText(occ.endTime).ifBlank {
            range?.last?.let(::previewMinuteText) ?: if (occ.endSection > 0) occ.endSection.toString() else "--"
        }
        val classroom = occ.classroom?.takeIf { it.isNotBlank() }?.let {
            if (settings.showAtPrefixForRoom) "@$it" else it
        }
        val teacher = occ.teacher?.takeIf { it.isNotBlank() }
        return PreviewOccurrence(
            occurrence = occ,
            start = start,
            end = end,
            section = previewSectionLabel(occ.startSection, occ.endSection),
            classroomText = classroom,
            teacherText = teacher,
            locationText = classroom ?: teacher ?: if (occ.isSchedule) "日程安排" else null,
            range = range,
            color = parseHexColor(occ.colorHex)
        )
    }

    val rawToday = WidgetDisplayMode.todayItems(data, today.toString(), today.dayOfWeek.value)
    val todayOccurrences = rawToday.map(::toPreview)
    val activeToday = WidgetDisplayMode
        .suppressEventsOverlappingCourses(rawToday, sectionTimes)
        .filter { occ ->
            val range = WidgetDisplayMode.resolveItemRange(occ, sectionTimes)
            range == null || range.last > nowMinutes
        }
    val todayRows = activeToday.map { occ ->
        val preview = toPreview(occ)
        val range = preview.range
        val ongoing = range != null && nowMinutes >= range.first && nowMinutes < range.last
        val minutesUntil = if (range != null && range.first > nowMinutes) range.first - nowMinutes else null
        val upcomingCountdown = !ongoing && minutesUntil != null && minutesUntil in 1..180
        val statusText = when {
            ongoing -> if (occ.isSchedule) "进行中" else "上课中"
            upcomingCountdown -> "${minutesUntil}分后"
            !occ.isSchedule -> "课程"
            else -> ""
        }
        val meta = listOf(
            if (!occ.isSchedule) preview.section else "",
            preview.classroomText.orEmpty()
        ).filter { it.isNotBlank() }.joinToString(" · ")
        PreviewTimelineItem(
            start = preview.start,
            end = preview.end,
            title = occ.title,
            meta = meta,
            color = preview.color,
            status = statusText,
            statusColor = preview.color,
            isOngoing = ongoing,
            isSchedule = occ.isSchedule
        )
    }

    val displayMode = WidgetDisplayMode.normalize(settings.widgetWeekDisplayMode)
    val timeRangeMode = WidgetDisplayMode.normalizeTimeRange(settings.widgetWeekTimeRangeMode)
    val xlDisplayMode = WidgetDisplayMode.normalize(settings.widgetExtraLargeDisplayMode)
    val xlTimeRangeMode = WidgetDisplayMode.normalizeTimeRange(settings.widgetExtraLargeTimeRangeMode)

    fun buildGrid(mode: String, rangeMode: String): Pair<List<List<PreviewGridBlock>>, List<String>> {
        val gridData = WidgetDisplayMode.filterDataForMode(data, mode, nowMinutes)
        val minuteWindow = WidgetDisplayMode.gridMinuteWindow(
            gridData.items, mode, sectionTimes, rangeMode, nowMinutes
        )
        val layout = WidgetWeekLayout.build(gridData, minuteWindow)
        val windowStart = minuteWindow?.first ?: layout.bands.firstOrNull()?.start ?: 480
        val windowEnd = minuteWindow?.last ?: layout.bands.lastOrNull()?.end ?: 1320
        val span = (windowEnd - windowStart).coerceAtLeast(1)
        val blocks = (1..7).map { day ->
            layout.bands.flatMap { it.cards }
                .filter { it.occurrence.dayOfWeek == day }
                .map { card ->
                    val room = card.occurrence.classroom?.takeIf { it.isNotBlank() }?.let {
                        if (settings.showAtPrefixForRoom) "@$it" else it
                    } ?: ""
                    PreviewGridBlock(
                        start = ((card.start - windowStart).toFloat() / span).coerceIn(0f, 0.96f),
                        span = ((card.end - card.start).toFloat() / span).coerceIn(0.04f, 1f),
                        title = card.occurrence.title,
                        room = room,
                        color = parseHexColor(card.occurrence.colorHex),
                        lane = card.lane,
                        laneCount = card.laneCount,
                        isSchedule = card.occurrence.isSchedule
                    )
                }
        }
        val labels = generateSequence(windowStart) { it + 120 }
            .takeWhile { it <= windowEnd }
            .map(::previewMinuteText)
            .toList()
            .ifEmpty { listOf(previewMinuteText(windowStart), previewMinuteText(windowEnd)) }
        return blocks to labels
    }

    fun nowFractionFor(start: Int, end: Int): Float? {
        if (nowMinutes < start || nowMinutes > end) return null
        return ((nowMinutes - start).toFloat() / (end - start).coerceAtLeast(1)).coerceIn(0f, 1f)
    }

    fun gridWindow(mode: String, rangeMode: String): IntRange {
        val gridData = WidgetDisplayMode.filterDataForMode(data, mode, nowMinutes)
        return WidgetDisplayMode.gridMinuteWindow(gridData.items, mode, sectionTimes, rangeMode, nowMinutes) ?: 480..1200
    }

    val (blocksByDay, axisLabels) = buildGrid(displayMode, timeRangeMode)
    val weekGridData = WidgetDisplayMode.filterDataForMode(data, displayMode, nowMinutes)
    val weekItemCount = weekGridData.items.size
    val weekWindow = gridWindow(displayMode, timeRangeMode)
    val xlGridMode = if (xlDisplayMode == WidgetDisplayMode.SMART) WidgetDisplayMode.COURSES_ONLY else xlDisplayMode
    val xlGrid = buildGrid(xlGridMode, xlTimeRangeMode)
    val xlWindow = gridWindow(xlGridMode, xlTimeRangeMode)
    val xlGridData = WidgetDisplayMode.filterDataForMode(data, xlDisplayMode, nowMinutes)
    val weekCourseCount = weekGridData.items.count { !it.isSchedule }
    val currentWeekItems = data.items.filter {
        it.dayOfWeek in 1..7 && (it.weekNumber == data.currentWeek || it.weekNumber == 0)
    }
    val weekDayDots = (1..7).map { day ->
        currentWeekItems.filter { !it.isSchedule && it.dayOfWeek == day }
            .map { parseHexColor(it.colorHex) }
            .distinct()
            .take(3)
    }
    val weekDayHasEvent = (1..7).map { day -> currentWeekItems.any { it.isSchedule && it.dayOfWeek == day } }
    val focusedLabel = WidgetDisplayMode.focusedWindowLabel(nowMinutes)
    return WidgetPreviewModel(
        weekNumber = data.currentWeek,
        weekdayName = previewWeekdayName(todayIndex),
        weekdayFullName = previewWeekdayFullName(todayIndex),
        month = today.monthValue,
        dayOfMonth = today.dayOfMonth,
        monthLabel = "${today.monthValue}月",
        weekRange = "${dates.first().monthValue}/${dates.first().dayOfMonth} – ${dates.last().monthValue}/${dates.last().dayOfMonth}",
        semesterName = data.semesterName.ifBlank { "ClassFlow" },
        todayIndex = todayIndex,
        monthStr = dates.first().monthValue.toString(),
        dayNumbers = dates.map { it.dayOfMonth.toString() },
        todayRows = todayRows,
        todayOccurrences = todayOccurrences,
        totalToday = todayOccurrences.size,
        todayCourseCount = todayOccurrences.count { !it.occurrence.isSchedule },
        weekBlocks = blocksByDay,
        weekItemCount = weekItemCount,
        weekCourseCount = weekCourseCount,
        xlItemCount = xlGridData.items.size,
        xlCourseCount = xlGridData.items.count { !it.isSchedule },
        axisLabels = axisLabels,
        xlWeekBlocks = xlGrid.first,
        xlAxisLabels = xlGrid.second,
        weekNowFraction = nowFractionFor(weekWindow.first, weekWindow.last),
        xlNowFraction = nowFractionFor(xlWindow.first, xlWindow.last),
        weekDayDots = weekDayDots,
        weekDayHasEvent = weekDayHasEvent,
        focusedLabel = focusedLabel,
        nowMinutes = nowMinutes
    )
}

@Composable
private fun SampleTodayWidgetPreview() {
    TodayWidgetPreview(samplePreviewModel())
}

@Composable
private fun SampleWeekTimetableWidgetPreview() {
    WeekTimetableWidgetPreview(samplePreviewModel(), WidgetDisplayMode.SMART)
}

@Composable
private fun SampleExtraLargeWidgetPreview() {
    ExtraLargeWidgetPreview(samplePreviewModel(), WidgetDisplayMode.SMART)
}

@Composable
private fun NextClassWidgetPreview(model: WidgetPreviewModel?) {
    if (model == null) {
        SampleNextClassWidgetPreview()
        return
    }
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val chipBg = WidgetPalette.chipBackground(dark)
    val divider = WidgetPalette.divider(dark)
    val active = model.todayOccurrences.firstOrNull {
        val range = it.range
        range != null && model.nowMinutes >= range.first && model.nowMinutes < range.last
    }
    val upcoming = model.todayOccurrences.firstOrNull {
        val range = it.range
        range == null || range.first > model.nowMinutes
    }
    val focus = active ?: upcoming
    val minutesUntil = upcoming?.range?.let { (it.first - model.nowMinutes).coerceAtLeast(1) }
    val upcomingCountdown = active == null && focus != null && minutesUntil != null && minutesUntil <= 120
    val statusText = when {
        focus == null -> "已结束"
        active != null -> "进行中"
        upcomingCountdown -> "${minutesUntil}分后"
        focus.occurrence.isSchedule -> "下个日程"
        else -> "下节课"
    }
    val statusInk = when {
        active != null -> WidgetPalette.ongoingInk(dark)
        upcomingCountdown -> WidgetPalette.upcomingInk(dark)
        else -> subColor
    }
    val statusBg = when {
        active != null -> WidgetPalette.SuccessGreen.copy(alpha = 0.18f)
        upcomingCountdown -> WidgetPalette.UpcomingOrange.copy(alpha = 0.18f)
        else -> chipBg
    }
    WidgetPreviewCard(
        modifier = Modifier
            .width(164.dp)
            .height(164.dp)
    ) {
        Column(modifier = Modifier.fillMaxSize().padding(11.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "第${model.weekNumber}周 · ${model.weekdayName}",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium,
                    color = subColor,
                    maxLines = 1,
                    modifier = Modifier.weight(1f)
                )
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(50))
                        .background(statusBg)
                        .padding(horizontal = 6.dp, vertical = 2.6.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (active != null) {
                            Box(
                                modifier = Modifier
                                    .size(5.dp)
                                    .clip(CircleShape)
                                    .background(WidgetPalette.SuccessGreen)
                            )
                            Spacer(Modifier.width(3.dp))
                        }
                        Text(
                            text = statusText,
                            fontSize = 9.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = statusInk,
                            maxLines = 1
                        )
                    }
                }
            }
            if (focus != null) {
                Spacer(Modifier.weight(1f))
                Column(modifier = Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.Top) {
                        Box(
                            modifier = Modifier
                                .padding(top = 2.dp)
                                .width(3.5.dp)
                                .height(18.dp)
                                .clip(RoundedCornerShape(2.dp))
                                .background(focus.color)
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = focus.occurrence.title,
                            fontSize = 15.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = titleColor,
                            maxLines = 2,
                            lineHeight = 19.sp
                        )
                    }
                    Spacer(Modifier.height(5.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        focus.classroomText?.let { WidgetPreviewPill(it, chipBg, subColor, 10.sp) }
                        focus.teacherText?.let { WidgetPreviewPill(it, chipBg, subColor, 10.sp) }
                    }
                }
                Spacer(Modifier.weight(1f))
                HorizontalDivider(color = divider.copy(alpha = 0.4f))
                Spacer(Modifier.height(4.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (!focus.occurrence.isSchedule) focus.section else "日程",
                        fontSize = 10.5.sp,
                        color = subColor,
                        maxLines = 1,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        text = "${focus.start} - ${focus.end}",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Bold,
                        fontFamily = FontFamily.Monospace,
                        color = titleColor.copy(alpha = 0.92f),
                        maxLines = 1
                    )
                }
            } else {
                Spacer(Modifier.weight(1f))
                Text(
                    text = "今日安排已结束",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = titleColor,
                    maxLines = 1
                )
                Spacer(Modifier.height(3.dp))
                Text(
                    text = "享受美好的空闲时光吧 ✨",
                    fontSize = 10.sp,
                    color = subColor,
                    maxLines = 1
                )
                Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun TodayWidgetPreview(model: WidgetPreviewModel?) {
    if (model == null) {
        SampleTodayWidgetPreview()
        return
    }
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val chipBg = WidgetPalette.chipBackground(dark)
    val divider = WidgetPalette.divider(dark)
    val allCourses = model.totalToday > 0 && model.todayCourseCount == model.totalToday
    WidgetPreviewCard(
        modifier = Modifier
            .widthIn(max = 344.dp)
            .fillMaxWidth()
            .height(164.dp)
    ) {
        Row(modifier = Modifier.fillMaxSize().padding(12.dp)) {
            Column(modifier = Modifier.width(86.dp).fillMaxHeight()) {
                WidgetPreviewPill("第 ${model.weekNumber} 周", chipBg, titleColor, 9.sp)
                Spacer(Modifier.weight(1f))
                Text(
                    text = model.dayOfMonth.toString(),
                    fontSize = 34.sp,
                    fontWeight = FontWeight.Bold,
                    color = titleColor,
                    lineHeight = 38.sp
                )
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Text(
                        text = model.weekdayFullName,
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = titleColor.copy(alpha = 0.85f),
                        maxLines = 1
                    )
                    Text(
                        text = model.monthLabel,
                        fontSize = 10.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = subColor,
                        maxLines = 1
                    )
                }
                Spacer(Modifier.weight(1f))
                WidgetPreviewPill(
                    text = if (allCourses) "今日 ${model.totalToday} 节" else "今日 ${model.totalToday} 项",
                    background = chipBg,
                    contentColor = subColor,
                    fontSize = 8.5.sp
                )
            }
            Box(
                modifier = Modifier
                    .padding(top = 4.dp, bottom = 4.dp, end = 10.dp)
                    .width(1.dp)
                    .fillMaxHeight()
                    .background(divider)
            )
            Column(
                modifier = Modifier.weight(1f).fillMaxHeight(),
                verticalArrangement = Arrangement.spacedBy(4.5.dp)
            ) {
                if (model.todayRows.isEmpty()) {
                    Column(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.Center,
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(
                            text = "今日无安排",
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = titleColor,
                            maxLines = 1
                        )
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = "去图书馆或尽情放松吧 ☕",
                            fontSize = 10.sp,
                            color = subColor,
                            maxLines = 1
                        )
                    }
                } else {
                    model.todayRows.take(3).forEach { item ->
                        PreviewTimelineRow(item = item, compact = true)
                    }
                    val remaining = (model.todayRows.size - 3).coerceAtLeast(0)
                    if (remaining > 0) {
                        Text(
                            text = "+ 后续还有 $remaining ${if (allCourses) "节课" else "项"}",
                            fontSize = 9.sp,
                            fontWeight = FontWeight.Medium,
                            color = subColor,
                            maxLines = 1,
                            modifier = Modifier.padding(start = 6.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun LargeWeekSmartPreview(model: WidgetPreviewModel) {
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val chipBg = WidgetPalette.chipBackground(dark)
    val badgeColor = WidgetPalette.badge(dark)
    val badgeInk = WidgetPalette.badgeInk(dark)
    val stripBg = WidgetPalette.stripBackground(dark)
    val allCourses = model.totalToday > 0 && model.todayCourseCount == model.totalToday
    val badgeText = if (allCourses) "今日 ${model.totalToday} 节" else "今日 ${model.totalToday} 项"
    val dayNames = listOf("一", "二", "三", "四", "五", "六", "日")
    WidgetPreviewCard(
        modifier = Modifier
            .widthIn(max = 344.dp)
            .fillMaxWidth()
            .height(344.dp)
    ) {
        Column(modifier = Modifier.fillMaxSize().padding(11.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text(
                    text = "第${model.weekNumber}周 · ${model.weekdayName}",
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = titleColor,
                    maxLines = 1
                )
                Text(
                    text = "${model.weekRange} · ${model.semesterName}",
                    fontSize = 8.5.sp,
                    color = subColor,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                WidgetPreviewPill(badgeText, chipBg, subColor, 8.5.sp)
            }
            Spacer(Modifier.height(6.dp))
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(9.dp))
                    .background(stripBg)
                    .padding(horizontal = 3.dp, vertical = 3.dp),
                horizontalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                dayNames.forEachIndexed { idx, name ->
                    val isToday = idx == model.todayIndex
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(7.dp))
                            .background(if (isToday) titleColor.copy(alpha = 0.05f) else Color.Transparent)
                            .padding(vertical = 2.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(
                            text = name,
                            fontSize = 8.sp,
                            fontWeight = if (isToday) FontWeight.Bold else FontWeight.Medium,
                            color = if (isToday) titleColor else subColor,
                            maxLines = 1
                        )
                        Spacer(Modifier.height(2.dp))
                        Box(
                            modifier = Modifier
                                .size(18.dp)
                                .clip(RoundedCornerShape(5.dp))
                                .background(if (isToday) badgeColor else Color.Transparent),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = model.dayNumbers.getOrElse(idx) { "" },
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (isToday) badgeInk else subColor,
                                maxLines = 1
                            )
                        }
                        Spacer(Modifier.height(2.dp))
                        Row(
                            modifier = Modifier.height(4.dp),
                            horizontalArrangement = Arrangement.spacedBy(2.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            val dots = model.weekDayDots.getOrElse(idx) { emptyList() }
                            if (dots.isNotEmpty()) {
                                dots.forEach { dot ->
                                    Box(Modifier.size(3.8.dp).clip(CircleShape).background(dot))
                                }
                            } else if (model.weekDayHasEvent.getOrElse(idx) { false }) {
                                Box(Modifier.size(3.4.dp).clip(CircleShape).background(subColor.copy(alpha = 0.4f)))
                            }
                        }
                    }
                }
            }
            Spacer(Modifier.height(6.dp))
            Column(
                modifier = Modifier.fillMaxWidth().weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                if (model.todayRows.isEmpty()) {
                    Column(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.Center,
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(
                            text = "今日暂无课程或日程",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = titleColor,
                            maxLines = 1
                        )
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = "上方周条可一览本周课程分布",
                            fontSize = 8.sp,
                            color = subColor,
                            maxLines = 1
                        )
                    }
                } else {
                    model.todayRows.take(4).forEach { item ->
                        PreviewTimelineRow(item = item, compact = false)
                    }
                    if (model.todayRows.size > 4) {
                        Text(
                            text = "+ 后续还有 ${model.todayRows.size - 4} ${if (allCourses) "节课" else "项日程"}",
                            fontSize = 9.5.sp,
                            fontWeight = FontWeight.Medium,
                            color = subColor,
                            maxLines = 1,
                            modifier = Modifier.padding(start = 3.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun FullWidthWeekGridPreview(
    model: WidgetPreviewModel,
    blocks: List<List<PreviewGridBlock>>,
    axisLabels: List<String>,
    nowFraction: Float?,
    badgeText: String,
    emptyText: String,
    cardHeight: Dp,
    maxWidth: Dp
) {
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val chipBg = WidgetPalette.chipBackground(dark)
    WidgetPreviewCard(
        modifier = Modifier
            .widthIn(max = maxWidth)
            .fillMaxWidth()
            .height(cardHeight)
    ) {
        Column(modifier = Modifier.fillMaxSize().padding(10.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text(
                    text = "第${model.weekNumber}周 · ${model.weekdayName}",
                    fontSize = 10.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = titleColor,
                    maxLines = 1
                )
                Text(
                    text = "${model.weekRange} · ${model.semesterName}",
                    fontSize = 7.sp,
                    color = subColor,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                WidgetPreviewPill(badgeText, chipBg, subColor, 7.sp)
            }
            Spacer(Modifier.height(5.dp))
            PreviewWeekHeaderRow(
                monthStr = model.monthStr,
                numbers = model.dayNumbers,
                todayIndex = model.todayIndex
            )
            Spacer(Modifier.height(3.dp))
            if (blocks.all { it.isEmpty() }) {
                Box(
                    modifier = Modifier.fillMaxWidth().weight(1f),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = emptyText,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = subColor,
                        maxLines = 1
                    )
                }
            } else {
                PreviewWeekGrid(
                    days = blocks,
                    todayIndex = model.todayIndex,
                    modifier = Modifier.fillMaxWidth().weight(1f),
                    axisLabels = axisLabels,
                    nowFraction = nowFraction
                )
            }
        }
    }
}

@Composable
private fun WeekTimetableWidgetPreview(model: WidgetPreviewModel?, mode: String) {
    if (model == null) {
        SampleWeekTimetableWidgetPreview()
        return
    }
    val normalized = WidgetDisplayMode.normalize(mode)
    if (normalized == WidgetDisplayMode.SMART) {
        LargeWeekSmartPreview(model)
        return
    }
    val badgeText = when (normalized) {
        WidgetDisplayMode.COURSES_ONLY -> "本周 ${model.weekCourseCount} 节"
        WidgetDisplayMode.FOCUSED_GRID -> model.focusedLabel
        else -> "本周 ${model.weekItemCount} 项"
    }
    val emptyText = when (normalized) {
        WidgetDisplayMode.COURSES_ONLY -> "本周暂无课程"
        WidgetDisplayMode.FOCUSED_GRID -> "当前时段暂无课程安排"
        else -> "本周暂无课程安排"
    }
    FullWidthWeekGridPreview(
        model = model,
        blocks = model.weekBlocks,
        axisLabels = model.axisLabels,
        nowFraction = model.weekNowFraction,
        badgeText = badgeText,
        emptyText = emptyText,
        cardHeight = 344.dp,
        maxWidth = 344.dp
    )
}

@Composable
private fun ExtraLargeWidgetPreview(model: WidgetPreviewModel?, mode: String) {
    if (model == null) {
        SampleExtraLargeWidgetPreview()
        return
    }
    val normalized = WidgetDisplayMode.normalize(mode)
    if (normalized != WidgetDisplayMode.SMART) {
        val badgeText = when (normalized) {
            WidgetDisplayMode.COURSES_ONLY -> "本周 ${model.xlCourseCount} 节"
            WidgetDisplayMode.FOCUSED_GRID -> model.focusedLabel
            else -> "本周 ${model.xlItemCount} 项"
        }
        val emptyText = when (normalized) {
            WidgetDisplayMode.COURSES_ONLY -> "本周暂无课程"
            WidgetDisplayMode.FOCUSED_GRID -> "当前时段暂无课程安排"
            else -> "本周暂无课程安排"
        }
        FullWidthWeekGridPreview(
            model = model,
            blocks = model.xlWeekBlocks,
            axisLabels = model.xlAxisLabels,
            nowFraction = model.xlNowFraction,
            badgeText = badgeText,
            emptyText = emptyText,
            cardHeight = 274.dp,
            maxWidth = 560.dp
        )
        return
    }
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val titleColor = WidgetPalette.primary(dark)
    val subColor = WidgetPalette.secondary(dark)
    val badgeColor = WidgetPalette.badge(dark)
    val badgeInk = WidgetPalette.badgeInk(dark)
    val divider = WidgetPalette.divider(dark)
    WidgetPreviewCard(
        modifier = Modifier
            .widthIn(max = 560.dp)
            .fillMaxWidth()
            .height(274.dp)
    ) {
        Row(modifier = Modifier.fillMaxSize().padding(10.dp)) {
            Column(
                modifier = Modifier
                    .weight(0.40f)
                    .fillMaxHeight()
                    .padding(end = 6.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "${model.month}月${model.dayOfMonth}日 ${model.weekdayName}",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = titleColor,
                        maxLines = 1
                    )
                    Spacer(Modifier.width(3.dp))
                    WidgetPreviewPill("第${model.weekNumber}周", badgeColor, badgeInk, 9.sp)
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = "今日 ${model.totalToday}项",
                        fontSize = 9.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = subColor,
                        maxLines = 1
                    )
                }
                Spacer(Modifier.height(2.dp))
                HorizontalDivider(color = divider.copy(alpha = 0.65f))
                Spacer(Modifier.height(3.dp))
                if (model.todayRows.isEmpty()) {
                    Box(
                        modifier = Modifier.fillMaxWidth().weight(1f),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("今日无安排", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = titleColor, maxLines = 1)
                    }
                } else {
                    Column(
                        modifier = Modifier.fillMaxWidth().weight(1f),
                        verticalArrangement = Arrangement.spacedBy(3.dp)
                    ) {
                        model.todayRows.take(4).forEach { item ->
                            PreviewTimelineRow(item = item, compact = true)
                        }
                        if (model.todayRows.size > 4) {
                            Text(
                                text = "+ 后续还有 ${model.todayRows.size - 4} 项",
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Medium,
                                color = subColor,
                                maxLines = 1,
                                modifier = Modifier.padding(start = 2.dp)
                            )
                        }
                    }
                }
            }
            Box(
                modifier = Modifier
                    .width(1.dp)
                    .fillMaxHeight()
                    .background(divider)
            )
            Column(
                modifier = Modifier
                    .weight(0.60f)
                    .fillMaxHeight()
                    .padding(start = 6.dp)
            ) {
                PreviewWeekHeaderRow(
                    monthStr = model.monthStr,
                    numbers = model.dayNumbers,
                    todayIndex = model.todayIndex,
                    compact = true,
                    highlightToday = false
                )
                Spacer(Modifier.height(3.dp))
                if (model.xlWeekBlocks.all { it.isEmpty() }) {
                    Box(
                        modifier = Modifier.fillMaxWidth().weight(1f),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("本周暂无课程", fontSize = 9.5.sp, fontWeight = FontWeight.Bold, color = subColor, maxLines = 1)
                    }
                } else {
                    PreviewWeekGrid(
                        days = model.xlWeekBlocks,
                        todayIndex = model.todayIndex,
                        modifier = Modifier.fillMaxWidth().weight(1f),
                        axisLabels = model.xlAxisLabels,
                        nowFraction = model.xlNowFraction
                    )
                }
            }
        }
    }
}

@Composable
private fun FloatingPreviewStage(
    tab: Int,
    model: WidgetPreviewModel?,
    mode: String,
    modifier: Modifier = Modifier
) {
    val accent = MaterialTheme.colorScheme.primary
    val tertiary = MaterialTheme.colorScheme.tertiary
    val warm = Color(0xFFFF9500)
    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(
                Brush.linearGradient(
                    colors = listOf(
                        Color(0xFF007AFF).copy(alpha = 0.18f),
                        Color(0xFFAF52DE).copy(alpha = 0.15f),
                        warm.copy(alpha = 0.10f)
                    )
                )
            )
            .padding(horizontal = 4.dp, vertical = 18.dp),
        contentAlignment = Alignment.Center
    ) {
        when (tab) {
            0 -> NextClassWidgetPreview(model)
            1 -> TodayWidgetPreview(model)
            2 -> WeekTimetableWidgetPreview(model, mode)
            else -> ExtraLargeWidgetPreview(model, mode)
        }
    }
}

@Composable
private fun WidgetCompactSegmented(
    options: List<Pair<String, String>>,
    selected: String,
    onSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
    fontSize: androidx.compose.ui.unit.TextUnit = 11.sp
) {
    val palette = ClassFlowTheme.colors
    val track = if (palette.isDark) Color.White.copy(alpha = 0.10f) else Color(0xFFD9D9DE)
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(7.dp),
        color = track
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(2.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            options.forEach { (value, label) ->
                val isSelected = value == selected
                Surface(
                    onClick = { onSelect(value) },
                    shape = RoundedCornerShape(6.dp),
                    color = if (isSelected) palette.cardElevated else Color.Transparent,
                    border = if (isSelected) {
                        BorderStroke(0.5.dp, palette.textPrimary.copy(alpha = 0.08f))
                    } else null,
                    modifier = Modifier
                        .weight(1f)
                        .height(26.dp)
                ) {
                    Box(
                        modifier = Modifier.fillMaxSize().padding(horizontal = 3.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = label,
                            fontSize = fontSize,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (isSelected) palette.textPrimary else palette.textSecondary,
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
private fun WidgetSettingRow(
    label: String,
    control: @Composable (Modifier) -> Unit
) {
    val palette = ClassFlowTheme.colors
    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        if (maxWidth < 430.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(label, fontSize = 13.sp, color = palette.textPrimary)
                control(Modifier.fillMaxWidth())
            }
        } else {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Text(
                    text = label,
                    fontSize = 13.sp,
                    color = palette.textPrimary,
                    maxLines = 1,
                    modifier = Modifier.weight(1f)
                )
                control(Modifier.width(300.dp))
            }
        }
    }
}

@Composable
private fun WidgetInfoCard(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    val palette = ClassFlowTheme.colors
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(14.dp),
        color = palette.card,
        border = BorderStroke(0.6.dp, palette.textPrimary.copy(alpha = 0.09f))
    ) {
        Column(
            modifier = Modifier.padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            content = content
        )
    }
}

@Composable
private fun WidgetGuideStep(index: Int, title: String, description: String) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    Row(
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Box(
            modifier = Modifier
                .size(22.dp)
                .clip(CircleShape)
                .background(accent),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = index.toString(),
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = palette.onAccent
            )
        }
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = title,
                fontSize = 12.5.sp,
                fontWeight = FontWeight.Bold,
                color = palette.textPrimary
            )
            Text(
                text = description,
                fontSize = 11.sp,
                lineHeight = 15.sp,
                color = palette.textSecondary
            )
        }
    }
}

/**
 * Widgets information and settings dialog.
 */
@Composable
fun WidgetsInfoDialog(
    onDismiss: () -> Unit,
    appSettings: AppSettings? = null,
    onUpdateSettings: ((AppSettings) -> Unit)? = null
) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    val context = LocalContext.current
    val initialSettings = remember { appSettings ?: SettingsManager.loadSettings(context) }
    var localSettings by remember { mutableStateOf<AppSettings?>(null) }
    val settings = localSettings ?: appSettings ?: initialSettings
    val currentMode = WidgetDisplayMode.normalize(settings.widgetWeekDisplayMode)
    val currentTimeRange = WidgetDisplayMode.normalizeTimeRange(settings.widgetWeekTimeRangeMode)
    val currentXlMode = WidgetDisplayMode.normalize(settings.widgetExtraLargeDisplayMode)
    val currentXlTimeRange = WidgetDisplayMode.normalizeTimeRange(settings.widgetExtraLargeTimeRangeMode)
    var previewTab by rememberSaveable { mutableIntStateOf(0) }
    var refreshStatus by remember { mutableStateOf<String?>(null) }
    var lastUpdated by remember { mutableStateOf(WidgetDataManager.lastUpdatedAt(context)) }
    val previewModel = remember(
        settings.widgetWeekDisplayMode,
        settings.widgetWeekTimeRangeMode,
        settings.widgetExtraLargeDisplayMode,
        settings.widgetExtraLargeTimeRangeMode,
        lastUpdated
    ) {
        buildWidgetPreviewModel(context, settings)
    }

    fun applySettings(raw: AppSettings) {
        val updated = raw.copy(
            widgetWeekDisplayMode = WidgetDisplayMode.normalize(raw.widgetWeekDisplayMode),
            widgetWeekTimeRangeMode = WidgetDisplayMode.normalizeTimeRange(raw.widgetWeekTimeRangeMode),
            widgetExtraLargeDisplayMode = WidgetDisplayMode.normalize(raw.widgetExtraLargeDisplayMode),
            widgetExtraLargeTimeRangeMode = WidgetDisplayMode.normalizeTimeRange(raw.widgetExtraLargeTimeRangeMode)
        )
        localSettings = updated
        if (onUpdateSettings != null) {
            onUpdateSettings(updated)
        } else {
            SettingsManager.saveSettings(context, updated)
        }
        WidgetDataManager.triggerWidgetUpdate(context)
    }

    val onSelectMode: (String) -> Unit = { mode ->
        applySettings(settings.copy(widgetWeekDisplayMode = mode))
    }
    val onSelectTimeRange: (String) -> Unit = { mode ->
        applySettings(settings.copy(widgetWeekTimeRangeMode = mode))
    }
    val onSelectXlMode: (String) -> Unit = { mode ->
        applySettings(settings.copy(widgetExtraLargeDisplayMode = mode))
    }
    val onSelectXlTimeRange: (String) -> Unit = { mode ->
        applySettings(settings.copy(widgetExtraLargeTimeRangeMode = mode))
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
            val sheetMaxHeight = minOf(640.dp, (maxHeight - 32.dp).coerceAtLeast(320.dp))
            val sheetModifier = if (isWide) {
                Modifier
                    .padding(horizontal = 16.dp, vertical = 16.dp)
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .height(sheetMaxHeight)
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
                        Text(
                            text = "桌面与通知中心小组件",
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = palette.textPrimary,
                            maxLines = 1,
                            modifier = Modifier.weight(1f)
                        )
                        ManagerHeaderCapsuleButton(
                            text = "完成",
                            onClick = onDismiss,
                            background = accent,
                            contentColor = palette.onAccent
                        )
                    }
                    HorizontalDivider(color = palette.separator)

                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .verticalScroll(rememberScrollState())
                            .padding(horizontal = if (isWide) 20.dp else 12.dp, vertical = 14.dp),
                        verticalArrangement = Arrangement.spacedBy(14.dp)
                    ) {
                        WidgetInfoCard {
                            BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                                if (maxWidth < 480.dp) {
                                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Text(
                                            text = "小组件实时效果预览",
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = palette.textPrimary
                                        )
                                        WidgetCompactSegmented(
                                            options = listOf(
                                                "next" to "下节 (S)",
                                                "today" to "今日 (M)",
                                                "week" to "周课表 (L)",
                                                "xl" to "巨幕周表 (XL)"
                                            ),
                                            selected = when (previewTab) {
                                                0 -> "next"
                                                1 -> "today"
                                                2 -> "week"
                                                else -> "xl"
                                            },
                                            onSelect = { value ->
                                                previewTab = when (value) {
                                                    "next" -> 0
                                                    "today" -> 1
                                                    "week" -> 2
                                                    else -> 3
                                                }
                                            },
                                            modifier = Modifier.fillMaxWidth()
                                        )
                                    }
                                } else {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                                    ) {
                                        Text(
                                            text = "小组件实时效果预览",
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = palette.textPrimary,
                                            maxLines = 1,
                                            modifier = Modifier.weight(1f)
                                        )
                                        WidgetCompactSegmented(
                                            options = listOf(
                                                "next" to "下节 (S)",
                                                "today" to "今日 (M)",
                                                "week" to "周课表 (L)",
                                                "xl" to "巨幕周表 (XL)"
                                            ),
                                            selected = when (previewTab) {
                                                0 -> "next"
                                                1 -> "today"
                                                2 -> "week"
                                                else -> "xl"
                                            },
                                            onSelect = { value ->
                                                previewTab = when (value) {
                                                    "next" -> 0
                                                    "today" -> 1
                                                    "week" -> 2
                                                    else -> 3
                                                }
                                            },
                                            modifier = Modifier.width(340.dp)
                                        )
                                    }
                                }
                            }
                            FloatingPreviewStage(
                                tab = previewTab,
                                model = previewModel,
                                mode = if (previewTab == 3) currentXlMode else currentMode,
                                modifier = Modifier.fillMaxWidth()
                            )
                        }

                        WidgetInfoCard {
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = "周课表 (L) 显示设置",
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = palette.textPrimary
                                )
                                Text(
                                    text = "仅控制「周课表 (L)」小组件，与巨幕周表互不影响。",
                                    fontSize = 11.sp,
                                    color = palette.textSecondary
                                )
                            }
                            WidgetSettingRow(label = "显示模式") { controlModifier ->
                                WidgetCompactSegmented(
                                    options = listOf(
                                        WidgetDisplayMode.SMART to "智能双视图",
                                        WidgetDisplayMode.COURSES_ONLY to "仅课程",
                                        WidgetDisplayMode.FOCUSED_GRID to "聚焦周表"
                                    ),
                                    selected = currentMode,
                                    onSelect = onSelectMode,
                                    modifier = controlModifier,
                                    fontSize = 11.5.sp
                                )
                            }
                            WidgetSettingRow(label = "时间轴范围") { controlModifier ->
                                WidgetCompactSegmented(
                                    options = listOf(
                                        WidgetDisplayMode.TIME_RANGE_AUTO to "智能适配",
                                        WidgetDisplayMode.TIME_RANGE_FULL_DAY to "全天 08:00-23:00"
                                    ),
                                    selected = currentTimeRange,
                                    onSelect = onSelectTimeRange,
                                    modifier = controlModifier,
                                    fontSize = 11.5.sp
                                )
                            }
                            Text(
                                text = "「智能双视图」将今日实时日程与周课表有机结合（推荐）；「仅课程」展示纯净七天课程网格；「聚焦周表」聚焦当前 8 小时活跃时段，防止全天密集日程重叠裁切。",
                                fontSize = 11.sp,
                                lineHeight = 15.sp,
                                color = palette.textSecondary
                            )
                        }

                        WidgetInfoCard {
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = "巨幕周表 (XL) 显示设置",
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = palette.textPrimary
                                )
                                Text(
                                    text = "仅控制「巨幕周表 (XL)」小组件，可单独选择智能双视图 / 仅课程 / 聚焦周表。",
                                    fontSize = 11.sp,
                                    color = palette.textSecondary
                                )
                            }
                            WidgetSettingRow(label = "显示模式") { controlModifier ->
                                WidgetCompactSegmented(
                                    options = listOf(
                                        WidgetDisplayMode.SMART to "智能双视图",
                                        WidgetDisplayMode.COURSES_ONLY to "仅课程",
                                        WidgetDisplayMode.FOCUSED_GRID to "聚焦周表"
                                    ),
                                    selected = currentXlMode,
                                    onSelect = onSelectXlMode,
                                    modifier = controlModifier,
                                    fontSize = 11.5.sp
                                )
                            }
                            WidgetSettingRow(label = "时间轴范围") { controlModifier ->
                                WidgetCompactSegmented(
                                    options = listOf(
                                        WidgetDisplayMode.TIME_RANGE_AUTO to "智能适配",
                                        WidgetDisplayMode.TIME_RANGE_FULL_DAY to "全天 08:00-23:00"
                                    ),
                                    selected = currentXlTimeRange,
                                    onSelect = onSelectXlTimeRange,
                                    modifier = controlModifier,
                                    fontSize = 11.5.sp
                                )
                            }
                        }

                        WidgetInfoCard {
                            Text(
                                text = "小组件数据状态",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                color = palette.textPrimary
                            )
                            BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                                val updatedText = lastUpdated?.let { timestamp ->
                                    java.text.SimpleDateFormat(
                                        "yyyy-MM-dd HH:mm:ss",
                                        java.util.Locale.getDefault()
                                    ).format(java.util.Date(timestamp))
                                } ?: "暂无"
                                if (maxWidth < 420.dp) {
                                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                            Text(
                                                text = "本地缓存位置：应用私有存储，由课程、日程与待办自动生成",
                                                fontSize = 11.sp,
                                                color = palette.textSecondary
                                            )
                                            Text(
                                                text = "最近更新时间：$updatedText",
                                                fontSize = 10.5.sp,
                                                color = palette.textSecondary
                                            )
                                        }
                                        Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) {
                                            ManagerHeaderCapsuleButton(
                                                text = "立即刷新小组件",
                                                onClick = {
                                                    WidgetDataManager.triggerWidgetUpdate(context)
                                                    lastUpdated = WidgetDataManager.lastUpdatedAt(context)
                                                    refreshStatus = "已发送刷新请求，小组件将立即更新"
                                                },
                                                background = accent,
                                                contentColor = palette.onAccent,
                                                leadingIcon = Icons.Default.Refresh
                                            )
                                        }
                                    }
                                } else {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                                    ) {
                                        Column(
                                            modifier = Modifier.weight(1f),
                                            verticalArrangement = Arrangement.spacedBy(3.dp)
                                        ) {
                                            Text(
                                                text = "本地缓存位置：应用私有存储，由课程、日程与待办自动生成",
                                                fontSize = 11.sp,
                                                color = palette.textSecondary
                                            )
                                            Text(
                                                text = "最近更新时间：$updatedText",
                                                fontSize = 10.5.sp,
                                                color = palette.textSecondary
                                            )
                                        }
                                        ManagerHeaderCapsuleButton(
                                            text = "立即刷新小组件",
                                            onClick = {
                                                WidgetDataManager.triggerWidgetUpdate(context)
                                                lastUpdated = WidgetDataManager.lastUpdatedAt(context)
                                                refreshStatus = "已发送刷新请求，小组件将立即更新"
                                            },
                                            background = accent,
                                            contentColor = palette.onAccent,
                                            leadingIcon = Icons.Default.Refresh
                                        )
                                    }
                                }
                            }
                            refreshStatus?.let { status ->
                                Text(
                                    text = status,
                                    fontSize = 11.sp,
                                    color = palette.green
                                )
                            }
                        }

                        WidgetInfoCard {
                            Text(
                                text = "如何将小组件添加到 Android 桌面",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                color = palette.textPrimary
                            )
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                WidgetGuideStep(
                                    index = 1,
                                    title = "长按桌面空白处",
                                    description = "在 Android 桌面空白处长按，点击「小部件」/「微件」打开小组件列表。"
                                )
                                WidgetGuideStep(
                                    index = 2,
                                    title = "找到 ClassFlow 课表",
                                    description = "在列表中搜索或找到「ClassFlow 课表」，可看到下节 (S)、今日 (M)、周课表 (L) 与巨幕周表 (XL) 四种小组件。"
                                )
                                WidgetGuideStep(
                                    index = 3,
                                    title = "拖到桌面并调整尺寸",
                                    description = "长按拖动到桌面：下节 2×2、今日 4×2、周课表 4×4、巨幕周表 6×4（均可缩放）；内容会跟随本地课表与深浅色主题自动刷新。"
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
