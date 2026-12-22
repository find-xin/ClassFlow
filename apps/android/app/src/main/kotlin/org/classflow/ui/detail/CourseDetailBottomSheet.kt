package org.classflow.ui.detail

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.classflow.data.model.EditingScope
import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.TimelineItem
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.components.MacPopoverPlacement
import org.classflow.ui.components.parseHexColor
import org.classflow.ui.components.rememberMacPopoverPosition
import org.classflow.ui.timetable.ScheduleFormLogic

/**
 * Course detail card aligned with the macOS course popover:
 * - Wide windows: non-modal popover anchored near the tapped card/row (no scrim).
 * - Compact windows: ModalBottomSheet preserving Android back/drag behavior.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CourseDetailBottomSheet(
    item: TimelineItem,
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onEditCourse: () -> Unit = {},
    onStartFocus: (title: String, location: String?) -> Unit = { _, _ -> },
    onRescheduleCourse: () -> Unit = {},
    onCancelCourse: (scope: EditingScope) -> Unit = {},
    onDeleteCourse: (scope: EditingScope) -> Unit = {},
    enableStudyModule: Boolean = true,
    showsSections: Boolean? = null,
    anchorPoint: Offset? = null,
    anchorRect: Rect? = null,
    preferBelow: Boolean = false
) {
    var showDeleteConfirm by remember { mutableStateOf(false) }
    var showCancelConfirm by remember { mutableStateOf(false) }

    val isEvent = item.calendarEventId != null
    val isCancelled = item.status == OccurrenceStatus.CANCELLED
    val adaptiveLayout = LocalAdaptiveLayout.current
    val screenWidthDp = LocalConfiguration.current.screenWidthDp
    val isWide = adaptiveLayout.supportsTwoPane || screenWidthDp >= 600

    val sheetBg = frostPopoverColor(isDark)
    val pillBg = if (isDark) Color(0xFF2C2C2E) else Color.White
    val pillBorder = if (isDark) Color.White.copy(alpha = 0.10f) else Color(0xFFE5E5EA)
    val dividerColor = if (isDark) Color.White.copy(alpha = 0.10f) else Color(0xFFE5E5EA)

    val content: @Composable (Modifier) -> Unit = { modifier ->
        CourseDetailContent(
            item = item,
            isDark = isDark,
            enableStudyModule = enableStudyModule,
            showsSections = showsSections ?: (item.calendarEventId.isNullOrEmpty() && item.startSection > 0),
            pillBg = pillBg,
            pillBorder = pillBorder,
            dividerColor = dividerColor,
            onEdit = {
                onEditCourse()
                onDismiss()
            },
            onStartFocus = {
                onStartFocus(item.title, item.location)
                onDismiss()
            },
            onReschedule = {
                onRescheduleCourse()
                onDismiss()
            },
            onRestore = {
                onCancelCourse(EditingScope.THIS_ONLY)
                onDismiss()
            },
            onRequestCancel = { showCancelConfirm = true },
            onRequestDelete = { showDeleteConfirm = true },
            modifier = modifier
        )
    }

    if (isWide) {
        val popupWidth = minOf(348, (screenWidthDp - 24).coerceAtLeast(260)).dp
        val anchorState = LocalMacPopoverAnchor.current
        val resolvedRect = anchorRect ?: anchorState?.boundsById?.get(item.id)
        val resolvedPoint = anchorPoint ?: anchorState?.point
        val useBelow = (preferBelow || anchorState?.preferBelow == true) && resolvedRect != null
        val useAbove = anchorState?.preferAbove == true && resolvedRect != null && !useBelow
        val useSide = anchorState?.forceSide == true && resolvedRect != null && !useBelow && !useAbove
        val placement = when {
            useBelow -> MacPopoverPlacement.BELOW_RECT_CENTER
            useAbove -> MacPopoverPlacement.ABOVE_RECT_CENTER
            useSide -> MacPopoverPlacement.NEAR_RECT_SIDE
            else -> MacPopoverPlacement.NEAR_POINT
        }
        val popoverPosition = rememberMacPopoverPosition(
            placement = placement,
            marginDp = 12.dp,
            gapDp = 12.dp,
            anchor = resolvedPoint,
            anchorRect = resolvedRect
        )
        val maxPopoverHeight = (LocalConfiguration.current.screenHeightDp.dp - 24.dp).coerceAtLeast(240.dp)
        Popup(
            popupPositionProvider = popoverPosition,
            onDismissRequest = onDismiss,
            properties = PopupProperties(
                focusable = true,
                dismissOnBackPress = true,
                dismissOnClickOutside = true
            )
        ) {
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = sheetBg,
                shadowElevation = 16.dp,
                border = BorderStroke(0.5.dp, frostPopoverBorder(isDark)),
                modifier = Modifier.width(popupWidth).heightIn(max = maxPopoverHeight)
            ) {
                content(
                    Modifier
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .padding(16.dp)
                )
            }
        }
    } else {
        val sheetMaxWidth = if (adaptiveLayout.supportsTwoPane) 560.dp else 720.dp
        ModalBottomSheet(
            onDismissRequest = onDismiss,
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = sheetBg,
            shape = RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp)
        ) {
            content(
                Modifier
                    .widthIn(max = sheetMaxWidth)
                    .fillMaxWidth()
                    .align(Alignment.CenterHorizontally)
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp)
                    .padding(top = 4.dp, bottom = 12.dp)
                    .navigationBarsPadding()
            )
        }
    }

    // Confirm Delete Dialog (Google Calendar style 3 options for recurring items)
    if (showDeleteConfirm) {
        if (item.isRecurring) {
            AlertDialog(
                onDismissRequest = { showDeleteConfirm = false },
                title = { Text(if (isEvent) "删除循环日程" else "删除循环课程", fontWeight = FontWeight.Bold, fontSize = 17.sp) },
                text = {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text(
                            text = if (isEvent) "该日程为周期性重复安排，请选择要删除的范围：" else "该课程在学期中多次上课，请选择要删除的课时范围：",
                            fontSize = 13.5.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        Spacer(modifier = Modifier.height(4.dp))

                        // Option 1: THIS_ONLY
                        OutlinedButton(
                            onClick = {
                                showDeleteConfirm = false
                                onDeleteCourse(EditingScope.THIS_ONLY)
                                onDismiss()
                            },
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Text(if (isEvent) "仅删除此日程" else "仅删除本次课时")
                        }

                        // Option 2: THIS_AND_FUTURE
                        OutlinedButton(
                            onClick = {
                                showDeleteConfirm = false
                                onDeleteCourse(EditingScope.THIS_AND_FUTURE)
                                onDismiss()
                            },
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Text(if (isEvent) "删除此日程及随后的所有日程" else "删除本次及随后所有课时")
                        }

                        // Option 3: ALL
                        Button(
                            onClick = {
                                showDeleteConfirm = false
                                onDeleteCourse(EditingScope.ALL)
                                onDismiss()
                            },
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Text(if (isEvent) "删除所有日程" else "彻底删除整个课程", color = Color.White)
                        }
                    }
                },
                confirmButton = {},
                dismissButton = {
                    TextButton(onClick = { showDeleteConfirm = false }) {
                        Text("取消")
                    }
                }
            )
        } else {
            AlertDialog(
                onDismissRequest = { showDeleteConfirm = false },
                title = { Text(if (isEvent) "删除日程" else "删除课程", fontWeight = FontWeight.Bold, fontSize = 16.sp) },
                text = { Text("确定要删除「${item.title}」吗？此操作无法撤销。") },
                confirmButton = {
                    Button(
                        onClick = {
                            showDeleteConfirm = false
                            onDeleteCourse(EditingScope.ALL)
                            onDismiss()
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Text("删除", color = Color.White)
                    }
                },
                dismissButton = {
                    TextButton(onClick = { showDeleteConfirm = false }) {
                        Text("取消")
                    }
                }
            )
        }
    }

    // Confirm Cancel Dialog
    if (showCancelConfirm) {
        AlertDialog(
            onDismissRequest = { showCancelConfirm = false },
            title = { Text(if (isEvent) "确定停掉本次日程吗？" else "确定停掉本次课程吗？", fontWeight = FontWeight.Bold, fontSize = 16.sp) },
            text = { Text("停课仅影响本次课时，您可以在详情卡片中随时点击「恢复本次上课」改回。") },
            confirmButton = {
                Button(
                    onClick = {
                        showCancelConfirm = false
                        onCancelCourse(EditingScope.THIS_ONLY)
                        onDismiss()
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary),
                    shape = RoundedCornerShape(8.dp)
                ) {
                    Text("确认停课 (可随时恢复)", color = Color.White)
                }
            },
            dismissButton = {
                TextButton(onClick = { showCancelConfirm = false }) {
                    Text("取消")
                }
            }
        )
    }
}

@Composable
private fun CourseDetailContent(
    item: TimelineItem,
    isDark: Boolean,
    enableStudyModule: Boolean,
    showsSections: Boolean,
    pillBg: Color,
    pillBorder: Color,
    dividerColor: Color,
    onEdit: () -> Unit,
    onStartFocus: () -> Unit,
    onReschedule: () -> Unit,
    onRestore: () -> Unit,
    onRequestCancel: () -> Unit,
    onRequestDelete: () -> Unit,
    modifier: Modifier = Modifier
) {
    val isEvent = item.calendarEventId != null
    val isCancelled = item.status == OccurrenceStatus.CANCELLED
    val iconTint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.85f)
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val onSurface = MaterialTheme.colorScheme.onSurface
    val primary = MaterialTheme.colorScheme.primary
    val adaptiveGreen = if (isDark) Color(0xFF30D158) else Color(0xFF1E8E3E)
    val warningOrange = Color(0xFFFF9500)

    Column(modifier = modifier) {
        // 1. Header: Title (+ event capsule) + Teacher/Type, right color indicator
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.Top
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = item.title,
                        fontWeight = FontWeight.Bold,
                        fontSize = 16.sp,
                        lineHeight = 22.sp,
                        color = onSurface
                    )
                    if (isEvent) {
                        Surface(
                            shape = CircleShape,
                            color = adaptiveGreen.copy(alpha = 0.12f)
                        ) {
                            Text(
                                text = "日程",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = adaptiveGreen,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                }
                val teacherText = item.teacher?.takeIf { it.isNotBlank() }
                if (teacherText != null) {
                    Spacer(modifier = Modifier.height(3.dp))
                    Text(
                        text = teacherText,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Medium,
                        lineHeight = 17.sp,
                        color = secondary
                    )
                }
            }

            Spacer(modifier = Modifier.width(12.dp))
            Box(
                modifier = Modifier
                    .width(8.dp)
                    .height(28.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(parseHexColor(item.color))
            )
        }

        HorizontalDivider(
            color = dividerColor,
            modifier = Modifier.padding(vertical = 10.dp)
        )

        // 2. Detail metadata rows
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            val timeStr = when {
                item.isAllDay -> "全天"
                showsSections && item.startSection > 0 && item.endSection > 0 -> {
                    val secLabel = ScheduleFormLogic.sectionRangeLabel(item.startSection, item.endSection, spaced = true)
                    if (!item.startTime.isNullOrBlank() && !item.endTime.isNullOrBlank()) {
                        "$secLabel (${item.startTime} ~ ${item.endTime})"
                    } else {
                        secLabel
                    }
                }
                !item.startTime.isNullOrBlank() && !item.endTime.isNullOrBlank() ->
                    "${item.startTime} ~ ${item.endTime}"
                !item.startTime.isNullOrBlank() -> item.startTime ?: "全天"
                else -> if (isEvent) "全天" else ScheduleFormLogic.sectionRangeLabel(item.startSection, item.endSection, spaced = true)
            }
            DetailInfoRow(
                icon = Icons.Default.AccessTime,
                label = "时间",
                value = timeStr,
                iconTint = iconTint,
                secondary = secondary,
                onSurface = onSurface
            )

            if (!item.location.isNullOrBlank()) {
                DetailInfoRow(
                    icon = Icons.Default.LocationOn,
                    label = if (isEvent) "地点" else "教室",
                    value = item.location ?: "",
                    iconTint = iconTint,
                    secondary = secondary,
                    onSurface = onSurface
                )
            }

            val credit = item.credit
            if (credit != null && credit > 0) {
                val creditText = if (credit % 1.0 == 0.0) "${credit.toInt()} 学分" else "$credit 学分"
                DetailInfoRow(
                    icon = Icons.Default.School,
                    label = "学分",
                    value = creditText,
                    iconTint = iconTint,
                    secondary = secondary,
                    onSurface = onSurface
                )
            }

            DetailInfoRow(
                icon = Icons.Default.CalendarMonth,
                label = "日期",
                value = if (item.weekNumber >= 1) "${item.date} (第 ${item.weekNumber} 周)" else item.date,
                iconTint = iconTint,
                secondary = secondary,
                onSurface = onSurface
            )

            if (!item.notes.isNullOrBlank()) {
                DetailInfoRow(
                    icon = Icons.Default.Description,
                    label = "备注",
                    value = item.notes,
                    iconTint = iconTint,
                    secondary = secondary,
                    onSurface = onSurface,
                    alignTop = true
                )
            }
        }

        // 3. Status banners
        if (isCancelled) {
            Spacer(modifier = Modifier.height(12.dp))
            StatusBanner(
                icon = Icons.Default.PauseCircle,
                text = "本次课程已停课",
                backgroundColor = warningOrange.copy(alpha = 0.12f),
                iconColor = warningOrange,
                textColor = onSurface,
                bold = true
            )
        }
        if (item.hasConflict) {
            Spacer(modifier = Modifier.height(if (isCancelled) 8.dp else 12.dp))
            StatusBanner(
                icon = Icons.Default.Warning,
                text = "该时间段与其他安排存在重叠",
                backgroundColor = warningOrange.copy(alpha = 0.12f),
                iconColor = warningOrange,
                textColor = onSurface,
                bold = false
            )
        }

        // 4. Focus button (courses only, not cancelled, study module enabled)
        if (!isEvent && !isCancelled && enableStudyModule) {
            Spacer(modifier = Modifier.height(14.dp))
            val focusShape = RoundedCornerShape(8.dp)
            val focusGradient = listOf(primary, primary.copy(alpha = 0.82f))
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clickable(onClick = onStartFocus),
                contentAlignment = Alignment.Center
            ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(30.dp)
                    .shadow(2.dp, focusShape, clip = false)
                    .clip(focusShape)
                    .background(Brush.linearGradient(colors = focusGradient))
                    .padding(horizontal = 12.dp),
                contentAlignment = Alignment.CenterStart
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(
                        imageVector = Icons.Default.Timer,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(12.dp)
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(
                        text = "开启课程专注",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Color.White
                    )
                    Spacer(modifier = Modifier.weight(1f))
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.20f))
                            .padding(horizontal = 6.dp, vertical = 1.5.dp)
                    ) {
                        Text(
                            text = "番茄钟",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            color = Color.White
                        )
                    }
                }
            }
            }
        }

        HorizontalDivider(
            color = dividerColor,
            modifier = Modifier.padding(vertical = 10.dp)
        )

        // 5. Bottom action bar: compact macOS visuals inside 48dp touch targets
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .height(48.dp)
                    .widthIn(min = 48.dp)
                    .clickable(onClick = onRequestDelete),
                contentAlignment = Alignment.Center
            ) {
                Surface(
                    shape = RoundedCornerShape(6.dp),
                    color = pillBg,
                    border = BorderStroke(0.75.dp, pillBorder),
                    shadowElevation = 1.dp,
                    modifier = Modifier.size(28.dp)
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(
                            imageVector = Icons.Default.Delete,
                            contentDescription = if (isEvent) "删除该日程" else "删除该课程",
                            tint = MaterialTheme.colorScheme.error,
                            modifier = Modifier.size(14.dp)
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.weight(1f))

            Row(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (!isEvent) {
                    if (isCancelled) {
                        Box(
                            modifier = Modifier.height(48.dp).clickable(onClick = onRestore),
                            contentAlignment = Alignment.Center
                        ) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = pillBg,
                                border = BorderStroke(0.75.dp, pillBorder),
                                shadowElevation = 1.dp,
                                modifier = Modifier.height(28.dp)
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxHeight().padding(horizontal = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.Restore,
                                        contentDescription = null,
                                        tint = primary,
                                        modifier = Modifier.size(12.dp)
                                    )
                                    Text(
                                        text = "恢复本次上课",
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = primary,
                                        maxLines = 1
                                    )
                                }
                            }
                        }
                    } else {
                        Box(
                            modifier = Modifier.height(48.dp).clickable(onClick = onReschedule),
                            contentAlignment = Alignment.Center
                        ) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = pillBg,
                                border = BorderStroke(0.75.dp, pillBorder),
                                shadowElevation = 1.dp,
                                modifier = Modifier.height(28.dp)
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxHeight().padding(horizontal = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.SwapHoriz,
                                        contentDescription = null,
                                        tint = onSurface,
                                        modifier = Modifier.size(12.dp)
                                    )
                                    Text(
                                        text = "临时调课",
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = onSurface,
                                        maxLines = 1
                                    )
                                }
                            }
                        }

                        Box(
                            modifier = Modifier.height(48.dp).clickable(onClick = onRequestCancel),
                            contentAlignment = Alignment.Center
                        ) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = pillBg,
                                border = BorderStroke(0.75.dp, pillBorder),
                                shadowElevation = 1.dp,
                                modifier = Modifier.height(28.dp)
                            ) {
                                Box(
                                    modifier = Modifier.fillMaxHeight().padding(horizontal = 13.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "本次停课",
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = onSurface,
                                        maxLines = 1
                                    )
                                }
                            }
                        }
                    }
                }

                Box(
                    modifier = Modifier.height(48.dp).clickable(onClick = onEdit),
                    contentAlignment = Alignment.Center
                ) {
                    Surface(
                        shape = RoundedCornerShape(6.dp),
                        color = primary,
                        shadowElevation = 2.dp,
                        modifier = Modifier.height(28.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxHeight().padding(horizontal = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.Edit,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(12.dp)
                            )
                            Text(
                                text = if (isEvent) "编辑日程" else "编辑",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Color.White,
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
private fun DetailInfoRow(
    icon: ImageVector,
    label: String,
    value: String,
    iconTint: Color,
    secondary: Color,
    onSurface: Color,
    alignTop: Boolean = false
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = if (alignTop) Alignment.Top else Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            modifier = Modifier
                .padding(top = if (alignTop) 1.dp else 0.dp)
                .size(14.dp),
            tint = iconTint
        )
        Text(
            text = label,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            color = secondary,
            modifier = Modifier
                .padding(top = if (alignTop) 1.dp else 0.dp)
                .width(32.dp)
        )
        Text(
            text = value,
            fontSize = 12.sp,
            lineHeight = 16.sp,
            color = onSurface
        )
    }
}

@Composable
private fun StatusBanner(
    icon: ImageVector,
    text: String,
    backgroundColor: Color,
    iconColor: Color,
    textColor: Color,
    bold: Boolean
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .background(backgroundColor)
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = iconColor,
            modifier = Modifier.size(14.dp)
        )
        Text(
            text = text,
            fontSize = 12.5.sp,
            fontWeight = if (bold) FontWeight.Bold else FontWeight.Medium,
            color = textColor
        )
    }
}
