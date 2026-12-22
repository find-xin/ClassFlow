package org.classflow.ui.timetable

import org.classflow.ui.components.ClassFlowDropdownMenu
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.local.CourseDataManager
import org.classflow.data.model.SectionTime
import org.classflow.data.model.Semester
import org.classflow.data.model.TimetableProfile
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.rememberTodayLocalDate
import org.classflow.ui.components.MacPopoverPlacement
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.components.rememberMacPopoverPosition
import org.classflow.ui.components.showDatePicker
import org.classflow.ui.theme.ClassFlowTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.*
import kotlin.math.roundToInt


/** macOS/CachyOS-style segmented week/day switch with an animated thumb and no ripple. */
@Composable
private fun WeekDayViewSwitch(
    displayMode: String,
    phone: Boolean,
    isWallpaperDark: Boolean,
    onToggleDisplayMode: (String) -> Unit
) {
    val trackWidth = if (phone) 64.dp else 88.dp
    val trackHeight = if (phone) 26.dp else 28.dp
    val trackCorner = if (phone) 7.dp else 8.dp
    val segmentCorner = if (phone) 4.dp else 5.dp
    val marginX = 3.dp
    val marginY = 4.dp
    val segmentWidth = trackWidth / 2
    val thumbWidth = segmentWidth - marginX * 2
    val thumbHeight = trackHeight - marginY * 2
    val trackBg = if (isWallpaperDark) Color(0xFF2C2C2E) else Color(0xFFE9E9EE)
    val trackBorder = if (isWallpaperDark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f)
    val selectedBg = if (isWallpaperDark) Color.White.copy(alpha = 0.20f) else Color.White
    val selectedBorder = if (isWallpaperDark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.08f)
    val unselectedText = if (isWallpaperDark) Color.White.copy(alpha = 0.72f) else Color.Black.copy(alpha = 0.68f)
    val selectedText = if (isWallpaperDark) Color.White else Color(0xFF1D1D1F)
    val thumbX by animateDpAsState(
        targetValue = if (displayMode == "day") marginX + segmentWidth else marginX,
        animationSpec = tween(durationMillis = 180),
        label = "weekDayThumb"
    )
    val interactionSource = remember { MutableInteractionSource() }

    Box(
        modifier = Modifier
            .width(trackWidth)
            .height(48.dp),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .width(trackWidth)
                .height(trackHeight)
                .clip(RoundedCornerShape(trackCorner))
                .background(trackBg)
                .border(0.5.dp, trackBorder, RoundedCornerShape(trackCorner))
        )
        Box(
            modifier = Modifier
                .align(Alignment.TopStart)
                .offset(x = thumbX, y = (48.dp - trackHeight) / 2 + marginY)
                .size(thumbWidth, thumbHeight)
                .clip(RoundedCornerShape(segmentCorner))
                .background(selectedBg)
                .border(0.5.dp, selectedBorder, RoundedCornerShape(segmentCorner))
        )
        Row(
            modifier = Modifier
                .width(trackWidth)
                .height(48.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            listOf("week" to "周", "day" to "日").forEach { (mode, label) ->
                val selected = displayMode == mode
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clickable(
                            interactionSource = interactionSource,
                            indication = null
                        ) { onToggleDisplayMode(mode) },
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = label,
                        fontSize = if (phone) 11.sp else 12.5.sp,
                        lineHeight = if (phone) 13.sp else 14.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                        color = if (selected) selectedText else unselectedText
                    )
                }
            }
        }
    }
}

/**
 * WakeUp / macOS parity top bar:
 * - Left: clickable "第N周 · 周X" title and date range subtitle (opens week drawer)
 * - Right: optional jump pill, week/day segmented control, ghost action icons
 */
@Composable
fun WakeUpHeaderView(
    currentWeek: Int,
    selectedWeek: Int,
    totalWeeks: Int,
    semesterName: String,
    activeSemesterId: String = "",
    semestersList: List<Semester> = emptyList(),
    displayMode: String = "week", // "week" or "day"
    selectedDayOfWeek: Int? = null,
    isDark: Boolean = false,
    isWallpaperDark: Boolean = true,
    onWeekChange: (Int) -> Unit,
    onToggleDisplayMode: (String) -> Unit = {},
    onSemesterChange: (String) -> Unit = {},
    onSelectSemester: (Semester) -> Unit = {},
    onCreateSemester: (Semester) -> Unit = {},
    onUpdateSemester: (Semester) -> Unit = {},
    onDeleteSemester: (Semester) -> Unit = {},
    onUpdateSections: ((List<SectionTime>) -> Unit)? = null,
    onUpdateSectionsForSemester: ((String, List<SectionTime>) -> Unit)? = null,
    onAddCourseClick: () -> Unit,
    onAddScheduleClick: () -> Unit,
    onImportClick: (ImportType) -> Unit,
    onExportClick: (ExportType) -> Unit,
    onOpenThreeDotsMenu: () -> Unit,
    initialSections: List<SectionTime> = emptyList(),
    onJumpToToday: (() -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    var showWeekDrawer by remember { mutableStateOf(false) }
    var weekTitleRect by remember { mutableStateOf<Rect?>(null) }
    var moreButtonRect by remember { mutableStateOf<Rect?>(null) }
    val popoverAnchorState = LocalMacPopoverAnchor.current
    var showAddMenu by remember { mutableStateOf(false) }
    var showImportMenu by remember { mutableStateOf(false) }
    var showExportMenu by remember { mutableStateOf(false) }
    var showCreateSemesterDialog by remember { mutableStateOf(false) }
    var showManageSemestersDialog by remember { mutableStateOf(false) }
    var showSectionTimesDialog by remember { mutableStateOf(false) }
    var sectionTargetSemester by remember { mutableStateOf<Semester?>(null) }
    var editingSemester by remember { mutableStateOf<Semester?>(null) }
    var semesterToDelete by remember { mutableStateOf<Semester?>(null) }
    var showDeleteSemesterConfirm by remember { mutableStateOf(false) }

    val context = LocalContext.current
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    val fallbackSemesters = remember { mutableStateListOf<Semester>() }
    LaunchedEffect(semestersList.isEmpty()) {
        if (semestersList.isEmpty() && fallbackSemesters.isEmpty()) {
            val loaded = withContext(Dispatchers.IO) { CourseDataManager.loadSemesters(context) }
            fallbackSemesters.addAll(loaded)
        }
    }
    val semesters = if (semestersList.isNotEmpty()) semestersList else fallbackSemesters
    val effectiveActiveSemId = if (activeSemesterId.isNotBlank()) activeSemesterId else (semesters.firstOrNull()?.id ?: "sem_main")

    // Header ink follows the rendered wallpaper luminance, not the app theme palette, so
    // dark-theme + light custom photos and light-theme + dark photos both stay readable.
    val textPrimary = if (isWallpaperDark) Color.White else Color(0xFF1D1D1F)
    val textSecondary = if (isWallpaperDark) Color.White.copy(alpha = 0.75f) else Color(0xFF6E6E73)
    val iconTint = if (isWallpaperDark) Color.White.copy(alpha = 0.92f) else Color(0xFF1D1D1F).copy(alpha = 0.85f)
    val headerAccent = if (isWallpaperDark) Color(0xFF0A84FF) else Color(0xFF007AFF)
    val menuBg = frostPopoverColor(isDark)

    val todayWeekday = rememberTodayLocalDate().dayOfWeek.value
    val weekdayNames = listOf("一", "二", "三", "四", "五", "六", "日")
    val todayWeekdayShort = weekdayNames.getOrElse(todayWeekday - 1) { "一" }
    val displayedWeekdayShort = selectedDayOfWeek?.let { weekdayNames.getOrNull(it - 1) } ?: todayWeekdayShort

    val selectedSemesterStartDate = semesters.firstOrNull { it.id == effectiveActiveSemId }?.startDate
        ?: semesters.firstOrNull { it.isCurrent }?.startDate
    val selectedWeekRange = remember(selectedWeek, selectedSemesterStartDate) {
        fun monthDay(dateStr: String): String {
            val parts = dateStr.split("-")
            return if (parts.size == 3) {
                val month = parts[1].toIntOrNull()
                val day = parts[2].toIntOrNull()
                if (month != null && day != null) "$month/$day" else "${parts[1]}/${parts[2]}"
            } else {
                SimpleDateFormat("MM/dd", Locale.getDefault()).format(Date())
            }
        }
        val monday = org.classflow.data.local.TimelineProjection.calculateDateString(
            semesterStartDate = selectedSemesterStartDate,
            selectedWeek = selectedWeek,
            dayOfWeek = 1
        )
        val sunday = org.classflow.data.local.TimelineProjection.calculateDateString(
            semesterStartDate = selectedSemesterStartDate,
            selectedWeek = selectedWeek,
            dayOfWeek = 7
        )
        "${monthDay(monday)} – ${monthDay(sunday)}"
    }

    val layout = LocalAdaptiveLayout.current
    val screenWidthDp = LocalConfiguration.current.screenWidthDp
    // A rotated phone is short, so the window class may demote to Medium even though
    // its width is tablet-sized. Keep the single-row tablet header whenever width allows.
    val phoneCompact = layout.isCompact && screenWidthDp < 600
    val wideHeaderLayout = screenWidthDp >= 840
    val stackedHeader = layout.isMedium && !wideHeaderLayout
    val compactHeader = phoneCompact || stackedHeader
    val isDayMode = displayMode == "day"
    val showJumpPill = selectedWeek != currentWeek ||
        (isDayMode && selectedDayOfWeek != null && selectedDayOfWeek != todayWeekday)

    val jumpPill: @Composable () -> Unit = {
        if (showJumpPill) {
            Box(
                modifier = Modifier
                    .height(48.dp)
                    .widthIn(min = 48.dp)
                    .clip(CircleShape)
                    .clickable {
                        if (isDayMode) {
                            onJumpToToday?.invoke() ?: onWeekChange(currentWeek)
                        } else {
                            onWeekChange(currentWeek)
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                Surface(
                    shape = RoundedCornerShape(50),
                    color = headerAccent.copy(alpha = 0.13f),
                    tonalElevation = 0.dp,
                    border = BorderStroke(0.5.dp, headerAccent.copy(alpha = 0.22f))
                ) {
                    Text(
                        text = if (isDayMode) "今天" else "本周",
                        fontSize = 12.sp,
                        lineHeight = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = headerAccent,
                        maxLines = 1,
                        modifier = Modifier.padding(horizontal = 11.dp, vertical = 6.dp)
                    )
                }
            }
        }
    }

    val headerControls: @Composable () -> Unit = {
        // Landscape phones switch to the tablet-style header via phoneCompact=false, so
        // their controls must use the same tablet sizing instead of compact short-window sizes.
        val phone = phoneCompact
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (phone) 2.dp else 6.dp)
        ) {
            // Medium-only inline week stepper (phone keeps the compact single-row header).
            if (!phone && LocalAdaptiveLayout.current.isMedium && !wideHeaderLayout) {
                IconButton(
                    onClick = { onWeekChange(selectedWeek - 1) },
                    enabled = selectedWeek > 1,
                    modifier = Modifier.size(48.dp)
                ) {
                    Icon(Icons.Default.ChevronLeft, contentDescription = "上一周", tint = iconTint, modifier = Modifier.size(20.dp))
                }
                TextButton(
                    onClick = { onWeekChange(currentWeek) },
                    enabled = selectedWeek != currentWeek,
                    contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp),
                    modifier = Modifier.height(48.dp).widthIn(min = 48.dp)
                ) {
                    Text(
                        "本周",
                        color = if (selectedWeek != currentWeek) textPrimary else textPrimary.copy(alpha = 0.45f),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium
                    )
                }
                IconButton(
                    onClick = { onWeekChange(selectedWeek + 1) },
                    enabled = selectedWeek < totalWeeks,
                    modifier = Modifier.size(48.dp)
                ) {
                    Icon(Icons.Default.ChevronRight, contentDescription = "下一周", tint = iconTint, modifier = Modifier.size(20.dp))
                }
            }

            WeekDayViewSwitch(
                displayMode = displayMode,
                phone = phone,
                isWallpaperDark = isWallpaperDark,
                onToggleDisplayMode = onToggleDisplayMode
            )

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(if (phone) 1.dp else 4.dp)
            ) {
                // (+) Add Action (popover menu anchored to button)
                Box {
                    IconButton(
                        onClick = { showAddMenu = true },
                        modifier = Modifier.size(if (phone) 36.dp else 48.dp)
                    ) {
                        Icon(Icons.Outlined.Add, contentDescription = "添加", tint = iconTint, modifier = Modifier.size(if (phone) 17.dp else 19.dp))
                    }

                    SlotActionMenu(
                        expanded = showAddMenu,
                        dayOfWeek = 1,
                        section = 1,
                        isDark = isDark,
                        forHeader = true,
                        onDismiss = { showAddMenu = false },
                        onAddCourse = { _, _ ->
                            showAddMenu = false
                            onAddCourseClick()
                        },
                        onAddSchedule = { _, _ ->
                            showAddMenu = false
                            onAddScheduleClick()
                        }
                    )
                }

                // (↓) Import Menu
                Box {
                    IconButton(
                        onClick = { showImportMenu = true },
                        modifier = Modifier.size(if (phone) 36.dp else 48.dp)
                    ) {
                        Icon(Icons.Outlined.FileDownload, contentDescription = "导入", tint = iconTint, modifier = Modifier.size(if (phone) 17.dp else 19.dp))
                    }

                    ClassFlowDropdownMenu(
                        expanded = showImportMenu,
                        onDismissRequest = { showImportMenu = false }
                    ) {
                        DropdownMenuItem(
                            text = { Text("从 .classflow 备份包导入...", fontSize = 13.5.sp) },
                            leadingIcon = { Icon(Icons.Default.FolderOpen, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                showImportMenu = false
                                onImportClick(ImportType.CLASSFLOW)
                            }
                        )
                        DropdownMenuItem(
                            text = { Text("从 .ics 日历文件导入...", fontSize = 13.5.sp) },
                            leadingIcon = { Icon(Icons.Default.CalendarToday, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                showImportMenu = false
                                onImportClick(ImportType.ICS)
                            }
                        )
                        DropdownMenuItem(
                            text = { Text("从 AISchedule / WakeUp JSON 导入...", fontSize = 13.5.sp) },
                            leadingIcon = { Icon(Icons.Outlined.Description, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                showImportMenu = false
                                onImportClick(ImportType.JSON)
                            }
                        )
                        HorizontalDivider(color = if (isDark) Color.White.copy(alpha = 0.08f) else Color(0xFFF0F0F2))
                        DropdownMenuItem(
                            text = { Text("粘贴教务脚本 JSON 快速导入...", fontSize = 13.5.sp) },
                            leadingIcon = { Icon(Icons.Outlined.ContentPaste, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                showImportMenu = false
                                onImportClick(ImportType.PASTE_JSON)
                            }
                        )
                    }
                }

                // (⤴) Export Menu
                Box {
                    IconButton(
                        onClick = { showExportMenu = true },
                        modifier = Modifier.size(if (phone) 36.dp else 48.dp)
                    ) {
                        Icon(Icons.Outlined.IosShare, contentDescription = "导出", tint = iconTint, modifier = Modifier.size(if (phone) 17.dp else 19.dp))
                    }

                    ClassFlowDropdownMenu(
                        expanded = showExportMenu,
                        onDismissRequest = { showExportMenu = false }
                    ) {
                        DropdownMenuItem(
                            text = { Text("导出当前课表为日历 (.ics)...", fontSize = 13.5.sp) },
                            leadingIcon = { Icon(Icons.Default.Event, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                showExportMenu = false
                                onExportClick(ExportType.ICS)
                            }
                        )
                        DropdownMenuItem(
                            text = { Text("导出完整备份包 (.classflow)...", fontSize = 13.5.sp) },
                            leadingIcon = { Icon(Icons.Default.Archive, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            onClick = {
                                showExportMenu = false
                                onExportClick(ExportType.CLASSFLOW)
                            }
                        )
                    }
                }

                // (⋮) More / Settings Menu
                IconButton(
                    onClick = {
                        moreButtonRect?.let { rect ->
                            popoverAnchorState?.updateBounds("header_quick_menu", rect)
                        }
                        onOpenThreeDotsMenu()
                    },
                    modifier = Modifier
                        .size(if (phone) 36.dp else 48.dp)
                        .onGloballyPositioned { moreButtonRect = it.boundsInRoot() }
                ) {
                    Icon(Icons.Default.MoreHoriz, contentDescription = "设置与快捷功能", tint = iconTint, modifier = Modifier.size(if (phone) 18.dp else 20.dp))
                }
            }
        }
    }

    if (phoneCompact) {
        // Phone: keep the macOS header order in one compact row (title/week pager left,
        // week-day toggle + ghost actions right) so the week grid keeps its vertical space.
        Row(
            modifier = modifier
                .fillMaxWidth()
                .padding(start = 12.dp, end = 6.dp, top = 6.dp, bottom = 2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 42.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .clickable { showWeekDrawer = true }
                    .padding(vertical = 2.dp),
                verticalArrangement = Arrangement.spacedBy(1.dp)
            ) {
                Row(
                    modifier = Modifier.onGloballyPositioned { weekTitleRect = it.boundsInRoot() },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Text(
                        text = if (selectedWeek == currentWeek) "第${selectedWeek}周 · 周$displayedWeekdayShort" else "第${selectedWeek}周",
                        fontSize = 18.sp,
                        lineHeight = 21.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary
                    )
                    Icon(
                        imageVector = if (showWeekDrawer) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                        contentDescription = null,
                        tint = textSecondary.copy(alpha = 0.70f),
                        modifier = Modifier.size(12.dp)
                    )
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Text(
                        text = selectedWeekRange,
                        fontSize = 10.5.sp,
                        lineHeight = 13.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Medium,
                        color = textSecondary.copy(alpha = 0.85f),
                        maxLines = 1
                    )
                    if (showJumpPill) {
                        Text(
                            text = if (isDayMode) "今天" else "本周",
                            fontSize = 10.5.sp,
                            lineHeight = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = headerAccent,
                            maxLines = 1,
                            modifier = Modifier
                                .clip(CircleShape)
                                .clickable {
                                    if (isDayMode) {
                                        onJumpToToday?.invoke() ?: onWeekChange(currentWeek)
                                    } else {
                                        onWeekChange(currentWeek)
                                    }
                                }
                                .padding(horizontal = 5.dp)
                        )
                    }
                }
            }
            headerControls()
        }
    } else {
        Column(
            modifier = modifier
                .fillMaxWidth()
                .padding(start = 20.dp, end = 18.dp, top = 14.dp, bottom = 6.dp),
            verticalArrangement = Arrangement.spacedBy(if (stackedHeader) 4.dp else 0.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                // 1. Left: Clickable Week Title & Date Range Subtitle (floats directly over wallpaper)
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 48.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .clickable { showWeekDrawer = true }
                        .padding(vertical = 2.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    Row(
                        modifier = Modifier.onGloballyPositioned { weekTitleRect = it.boundsInRoot() },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text(
                            text = if (selectedWeek == currentWeek) "第${selectedWeek}周 · 周$displayedWeekdayShort" else "第${selectedWeek}周",
                            fontSize = 20.sp,
                            lineHeight = 24.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                        Icon(
                            imageVector = if (showWeekDrawer) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                            contentDescription = null,
                            tint = textSecondary.copy(alpha = 0.70f),
                            modifier = Modifier.size(14.dp)
                        )
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text(
                            text = selectedWeekRange,
                            fontSize = 11.5.sp,
                            lineHeight = 14.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Medium,
                            color = textSecondary.copy(alpha = 0.85f),
                            maxLines = 1
                        )
                        if (semesterName.isNotBlank()) {
                            Text(
                                text = "·",
                                fontSize = 11.5.sp,
                                lineHeight = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = textSecondary.copy(alpha = 0.50f)
                            )
                            Text(
                                text = semesterName,
                                fontSize = 11.5.sp,
                                lineHeight = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = textSecondary.copy(alpha = 0.75f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }

                jumpPill()
                if (!stackedHeader) { headerControls() }
            }
            if (stackedHeader) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically
                ) { headerControls() }
            }
        }
    }

    // Week slider + timetable switcher popover anchored under the title (macOS .popover parity)
    if (showWeekDrawer) {
        val dialogTextPrimary = palette.textPrimary
        val dialogTextSecondary = palette.textSecondary
        val configuration = LocalConfiguration.current
        val screenWidthDp = configuration.screenWidthDp
        val screenHeightDp = configuration.screenHeightDp
        val drawerPhoneCompact = phoneCompact
        val dialogWidth = if (drawerPhoneCompact) {
            minOf(280, (screenWidthDp - 24).coerceAtLeast(220)).dp
        } else {
            minOf(360, (screenWidthDp - 24).coerceAtLeast(240)).dp
        }
        val titleAnchor = weekTitleRect
        val weekPopoverPosition = if (titleAnchor != null) {
            rememberMacPopoverPosition(
                placement = MacPopoverPlacement.BELOW_RECT_LEFT,
                marginDp = 12.dp,
                gapDp = 8.dp,
                anchorRect = titleAnchor
            )
        } else {
            rememberMacPopoverPosition(
                placement = MacPopoverPlacement.TOP_LEFT_UNDER_HEADER,
                headerHeightDp = 62.dp,
                marginDp = 20.dp
            )
        }
        Popup(
            popupPositionProvider = weekPopoverPosition,
            onDismissRequest = { showWeekDrawer = false },
            properties = PopupProperties(
                focusable = true,
                dismissOnBackPress = true,
                dismissOnClickOutside = true
            )
        ) {
            Box(modifier = Modifier.padding(if (drawerPhoneCompact) 6.dp else 12.dp)) {
                Surface(
                    shape = RoundedCornerShape(14.dp),
                    color = frostPopoverColor(isDark),
                    shadowElevation = 16.dp,
                    tonalElevation = 0.dp,
                    border = BorderStroke(0.5.dp, frostPopoverBorder(isDark)),
                    modifier = Modifier
                        .width(dialogWidth)
                        .heightIn(max = (screenHeightDp * 0.72f).dp.coerceAtLeast(240.dp))
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .verticalScroll(rememberScrollState())
                            .padding(if (drawerPhoneCompact) 12.dp else 16.dp),
                        verticalArrangement = Arrangement.spacedBy(if (drawerPhoneCompact) 8.dp else 14.dp)
                    ) {
                        // 1. Header: "周次选择" & "回到本周" / "当前正是本周"
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = if (drawerPhoneCompact) 32.dp else 48.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "周次选择",
                                fontWeight = FontWeight.Bold,
                                fontSize = if (drawerPhoneCompact) 13.sp else 14.sp,
                                color = dialogTextPrimary
                            )

                            if (selectedWeek != currentWeek) {
                                Row(
                                    modifier = Modifier
                                        .heightIn(min = if (drawerPhoneCompact) 32.dp else 48.dp)
                                        .clip(RoundedCornerShape(8.dp))
                                        .clickable { onWeekChange(currentWeek) }
                                        .padding(horizontal = if (drawerPhoneCompact) 4.dp else 8.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Icon(
                                        Icons.AutoMirrored.Filled.ArrowBack,
                                        contentDescription = null,
                                        tint = accent,
                                        modifier = Modifier.size(if (drawerPhoneCompact) 11.dp else 13.dp)
                                    )
                                    Text(
                                        text = "回到本周",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = if (drawerPhoneCompact) 11.sp else 12.sp,
                                        color = accent
                                    )
                                }
                            } else {
                                Text(
                                    text = "当前正是本周",
                                    fontSize = 11.sp,
                                    color = dialogTextSecondary
                                )
                            }
                        }

                        // 2. Week Scrubber Slider
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            val totalWeeksSafe = totalWeeks.coerceAtLeast(1)
                            BoxWithConstraints(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(28.dp)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(if (isDark) Color(0xFF3A3A3C) else Color.Black.copy(alpha = 0.06f))
                                    .pointerInput(totalWeeksSafe) {
                                        detectTapGestures { offset ->
                                            val trackWidth = size.width - 44.dp.toPx()
                                            if (trackWidth > 0) {
                                                val progress = ((offset.x - 22.dp.toPx()) / trackWidth).coerceIn(0f, 1f)
                                                val targetWeek = (progress * (totalWeeksSafe - 1)).roundToInt() + 1
                                                onWeekChange(targetWeek.coerceIn(1, totalWeeksSafe))
                                            }
                                        }
                                    }
                                    .pointerInput(totalWeeksSafe) {
                                        detectDragGestures { change, _ ->
                                            val trackWidth = size.width - 44.dp.toPx()
                                            if (trackWidth > 0) {
                                                val progress = ((change.position.x - 22.dp.toPx()) / trackWidth).coerceIn(0f, 1f)
                                                val targetWeek = (progress * (totalWeeksSafe - 1)).roundToInt() + 1
                                                onWeekChange(targetWeek.coerceIn(1, totalWeeksSafe))
                                            }
                                        }
                                    }
                            ) {
                                val trackWidthDp = maxWidth - 44.dp
                                val fraction = if (totalWeeksSafe > 1) (selectedWeek - 1).toFloat() / (totalWeeksSafe - 1) else 0f
                                val thumbOffsetDp = trackWidthDp * fraction.coerceIn(0f, 1f)

                                Box(
                                    modifier = Modifier
                                        .offset(x = thumbOffsetDp)
                                        .size(width = 44.dp, height = 26.dp)
                                        .align(Alignment.CenterStart)
                                        .shadow(elevation = 3.dp, shape = RoundedCornerShape(12.dp))
                                        .background(if (isDark) Color(0xFF4A4B57) else Color.White, RoundedCornerShape(12.dp)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "$selectedWeek",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 13.sp,
                                        color = dialogTextPrimary
                                    )
                                }
                            }

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 2.dp),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(
                                    text = "第1周",
                                    fontSize = 10.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = dialogTextSecondary
                                )
                                Text(
                                    text = "第${totalWeeksSafe}周",
                                    fontSize = 10.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = dialogTextSecondary
                                )
                            }
                        }

                        // 3. Quick Week Jump Grid: only 1..totalWeeks (capped at 25)
                        val totalWeeksSafe = totalWeeks.coerceAtLeast(1)
                        val maxDisplayWeeks = minOf(totalWeeksSafe, 25)
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            (1..maxDisplayWeeks).chunked(5).forEach { rowWeeks ->
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    rowWeeks.forEach { w ->
                                        val isSel = (w == selectedWeek)
                                        val isCur = (w == currentWeek)
                                        Box(
                                            modifier = Modifier
                                                .weight(1f)
                                                .height(if (drawerPhoneCompact) 36.dp else 48.dp)
                                                .clip(RoundedCornerShape(if (drawerPhoneCompact) 6.dp else 8.dp))
                                                .background(
                                                    if (isSel) accent
                                                    else if (isDark) Color.White.copy(alpha = 0.08f)
                                                    else Color.Black.copy(alpha = 0.05f)
                                                )
                                                .clickable { onWeekChange(w) },
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = "$w",
                                                fontSize = if (drawerPhoneCompact) 11.sp else 12.sp,
                                                fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                                color = if (isSel) Color.White else dialogTextPrimary
                                            )
                                            if (isCur && !isSel) {
                                                Box(
                                                    modifier = Modifier
                                                        .align(Alignment.TopEnd)
                                                        .padding(4.dp)
                                                        .size(5.dp)
                                                        .clip(CircleShape)
                                                        .background(accent)
                                                )
                                            }
                                        }
                                    }
                                    if (rowWeeks.size < 5) {
                                        repeat(5 - rowWeeks.size) {
                                            Spacer(modifier = Modifier.weight(1f))
                                        }
                                    }
                                }
                            }
                        }

                        HorizontalDivider(
                            color = if (isDark) Color.White.copy(alpha = 0.1f) else Color.Black.copy(alpha = 0.08f),
                            thickness = 1.dp
                        )

                        // 4. "切换课表" Header & Action Buttons
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "切换课表",
                                fontWeight = FontWeight.Bold,
                                fontSize = if (drawerPhoneCompact) 12.sp else 13.sp,
                                color = dialogTextPrimary
                            )

                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Text(
                                    text = "新建课表",
                                    fontWeight = FontWeight.SemiBold,
                                    fontSize = 11.5.sp,
                                    color = accent,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(4.dp))
                                        .clickable {
                                            showWeekDrawer = false
                                            showCreateSemesterDialog = true
                                        }
                                        .padding(horizontal = 4.dp, vertical = 2.dp)
                                )

                                Text(
                                    text = "管理",
                                    fontWeight = FontWeight.Medium,
                                    fontSize = 11.5.sp,
                                    color = dialogTextSecondary,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(4.dp))
                                        .clickable {
                                            showWeekDrawer = false
                                            showManageSemestersDialog = true
                                        }
                                        .padding(horizontal = 4.dp, vertical = 2.dp)
                                )
                            }
                        }

                        // 5. Horizontal Scroll of Semester Cards (78x54, radius 10, 2-line names)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            semesters.forEach { sem ->
                                val isSelected = (sem.id == effectiveActiveSemId)
                                val tileWidth = if (drawerPhoneCompact) 64.dp else 78.dp
                                val tileHeight = if (drawerPhoneCompact) 42.dp else 52.dp
                                Column(
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    modifier = Modifier
                                        .width(tileWidth)
                                        .clickable {
                                            onSelectSemester(sem)
                                            onSemesterChange(sem.name)
                                        }
                                ) {
                                    val tileShape = RoundedCornerShape(if (drawerPhoneCompact) 8.dp else 10.dp)
                                    Box(
                                        modifier = Modifier
                                            .size(width = tileWidth, height = tileHeight)
                                            .clip(tileShape)
                                            .then(
                                                if (isSelected) {
                                                    Modifier.background(Color(0xFF2C2C2E))
                                                } else {
                                                    Modifier.background(
                                                        Brush.linearGradient(
                                                            listOf(Color(0xFF5B7FB5), Color(0xFF7A68A5))
                                                        )
                                                    )
                                                }
                                            )
                                            .then(
                                                if (isSelected) {
                                                    Modifier.border(1.5.dp, accent, tileShape)
                                                } else {
                                                    Modifier.border(
                                                        0.6.dp,
                                                        if (isDark) Color.White.copy(alpha = 0.16f) else Color.White.copy(alpha = 0.45f),
                                                        tileShape
                                                    )
                                                }
                                            ),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        if (isSelected) {
                                            Icon(
                                                Icons.Default.Check,
                                                contentDescription = "已选择",
                                                tint = Color.White,
                                                modifier = Modifier.size(18.dp)
                                            )
                                        } else {
                                            Icon(
                                                Icons.Default.CalendarMonth,
                                                contentDescription = null,
                                                tint = Color.White.copy(alpha = 0.9f),
                                                modifier = Modifier.size(17.dp)
                                            )
                                        }
                                    }

                                    Spacer(modifier = Modifier.height(5.dp))

                                    Text(
                                        text = sem.name,
                                        fontSize = if (drawerPhoneCompact) 10.sp else 11.sp,
                                        lineHeight = if (drawerPhoneCompact) 12.sp else 13.sp,
                                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isSelected) dialogTextPrimary else dialogTextSecondary,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                        textAlign = TextAlign.Center,
                                        modifier = Modifier.fillMaxWidth()
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Create Semester Dialog (macOS 40 parity)
    if (showCreateSemesterDialog) {
        CreateSemesterDialog(
            existingCount = semesters.size,
            initialSections = initialSections,
            onDismiss = { showCreateSemesterDialog = false },
            onCreate = { newSem ->
                onCreateSemester(newSem)
                onSelectSemester(newSem)
                onSemesterChange(newSem.name)
                showCreateSemesterDialog = false
            }
        )
    }

    // Manage Semesters Dialog (macOS 39 parity)
    if (showManageSemestersDialog) {
        ManageSemestersDialog(
            semesters = semesters,
            activeSemesterId = effectiveActiveSemId,
            onDismiss = { showManageSemestersDialog = false },
            onCreateClick = {
                showManageSemestersDialog = false
                showCreateSemesterDialog = true
            },
            onSelectSemester = onSelectSemester,
            onSemesterChange = onSemesterChange,
            onEditSemester = { editingSemester = it },
            onRequestDelete = { sem ->
                if (semesters.size > 1) {
                    semesterToDelete = sem
                    showDeleteSemesterConfirm = true
                }
            },
            onEditSections = { sem ->
                showManageSemestersDialog = false
                sectionTargetSemester = sem
                showSectionTimesDialog = true
            }
        )
    }

    // Section times editor launched from "上课时间" action
    if (showSectionTimesDialog) {
        val targetSemester = sectionTargetSemester
        val targetSections = targetSemester?.sections
        val sectionsForEditor = remember(targetSemester?.id, targetSections, initialSections) {
            when {
                !targetSections.isNullOrEmpty() -> targetSections
                targetSemester == null || targetSemester.id == activeSemesterId ->
                    if (initialSections.isNotEmpty()) initialSections else CourseDataManager.loadSectionTimes(context)
                else -> CourseDataManager.defaultSectionTimes()
            }
        }
        SectionTimesDialog(
            sections = sectionsForEditor,
            onUpdateSections = { updated ->
                val target = sectionTargetSemester
                if (target != null && target.id != activeSemesterId && onUpdateSectionsForSemester != null) {
                    onUpdateSectionsForSemester(target.id, updated)
                } else if (onUpdateSections != null) {
                    onUpdateSections(updated)
                } else {
                    CourseDataManager.saveSectionTimes(context, updated)
                }
            },
            onDismiss = {
                showSectionTimesDialog = false
                sectionTargetSemester = null
            }
        )
    }

    // Edit Semester Dialog (macOS 440x270 inline sheet parity)
    editingSemester?.let { sem ->
        EditSemesterDialog(
            semester = sem,
            onDismiss = { editingSemester = null },
            onSave = { updated ->
                onUpdateSemester(updated)
                if (updated.id == effectiveActiveSemId) {
                    onSemesterChange(updated.name)
                }
                editingSemester = null
            }
        )
    }

    // Delete Semester Confirmation Dialog
    if (showDeleteSemesterConfirm && semesterToDelete != null) {
        val targetSem = semesterToDelete!!
        DeleteSemesterConfirmDialog(
            semester = targetSem,
            onDismiss = {
                showDeleteSemesterConfirm = false
                semesterToDelete = null
            },
            onConfirm = {
                onDeleteSemester(targetSem)
                showDeleteSemesterConfirm = false
                semesterToDelete = null
            }
        )
    }
}

@Composable
private fun SemesterDialogFrame(
    onDismissRequest: () -> Unit,
    dialogMaxWidth: Dp = 600.dp,
    dialogMaxHeight: Dp = 440.dp,
    fixedHeight: Boolean = true,
    content: @Composable ColumnScope.() -> Unit
) {
    org.classflow.ui.components.ClassFlowDialogFrame(
        onDismissRequest = onDismissRequest,
        maxWidth = dialogMaxWidth,
        fixedHeight = if (fixedHeight) dialogMaxHeight else null,
        maxHeight = dialogMaxHeight,
        content = content
    )
}

@Composable
private fun ManageSemestersDialog(
    semesters: List<Semester>,
    activeSemesterId: String,
    onDismiss: () -> Unit,
    onCreateClick: () -> Unit,
    onSelectSemester: (Semester) -> Unit,
    onSemesterChange: (String) -> Unit,
    onEditSemester: (Semester) -> Unit,
    onRequestDelete: (Semester) -> Unit,
    onEditSections: (Semester) -> Unit = {}
) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    val textPrimary = palette.textPrimary
    val textSecondary = palette.textSecondary
    val compact = LocalAdaptiveLayout.current.isCompact
    val context = LocalContext.current
    val courseCounts by produceState<Map<String, Int>>(initialValue = emptyMap(), key1 = semesters) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                CourseDataManager.loadCourses(context).groupingBy { it.semesterId }.eachCount()
            }.getOrDefault(emptyMap())
        }
    }

    SemesterDialogFrame(
        onDismissRequest = onDismiss,
        dialogMaxWidth = 600.dp,
        dialogMaxHeight = 440.dp
    ) {
        org.classflow.ui.components.ClassFlowDialogHeader(
            title = "课表管理",
            isDark = palette.isDark,
            trailing = {
                org.classflow.ui.components.ClassFlowPillButton(
                    text = "新建课表",
                    onClick = onCreateClick,
                    style = org.classflow.ui.components.ClassFlowPillStyle.Tinted,
                    leadingIcon = Icons.Default.Add
                )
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
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(0.dp)
        ) {
            if (semesters.isEmpty()) {
                Text(
                    text = "还没有课表，点击右上角「新建课表」开始。",
                    fontSize = 13.sp,
                    color = textSecondary,
                    modifier = Modifier.padding(vertical = 20.dp)
                )
            }
            semesters.forEachIndexed { index, sem ->
                val isCurrent = sem.id == activeSemesterId
                SemesterManageRow(
                    semester = sem,
                    courseCount = courseCounts[sem.id] ?: 0,
                    isCurrent = isCurrent,
                    canDelete = semesters.size > 1,
                    compact = compact,
                    alternate = index % 2 == 1,
                    onSelect = {
                        if (!isCurrent) {
                            onSelectSemester(sem)
                            onSemesterChange(sem.name)
                        }
                    },
                    onEdit = { onEditSemester(sem) },
                    onEditSections = { onEditSections(sem) },
                    onDelete = { onRequestDelete(sem) }
                )
            }
        }

        HorizontalDivider(color = palette.separator)

        Text(
            text = "共 ${semesters.size} 个课表。点击「设为主课表」即可在主视图显示对应学期课程。",
            fontSize = 11.sp,
            color = textSecondary,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 11.dp)
        )
    }
}

@Composable
private fun BorderedMiniButton(
    text: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    contentColor: Color,
    borderColor: Color
) {
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(6.dp),
        color = Color.Transparent,
        tonalElevation = 0.dp,
        border = BorderStroke(0.8.dp, borderColor)
    ) {
        Box(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = text,
                fontSize = 11.sp,
                lineHeight = 13.sp,
                fontWeight = FontWeight.Medium,
                color = contentColor,
                maxLines = 1
            )
        }
    }
}

@Composable
private fun BorderedMiniIconButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    tint: Color,
    borderColor: Color
) {
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(6.dp),
        color = Color.Transparent,
        tonalElevation = 0.dp,
        border = BorderStroke(0.8.dp, borderColor),
        modifier = Modifier.size(36.dp)
    ) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Icon(
                imageVector = icon,
                contentDescription = contentDescription,
                tint = tint,
                modifier = Modifier.size(13.dp)
            )
        }
    }
}

@Composable
private fun SemesterManageRow(
    semester: Semester,
    courseCount: Int,
    isCurrent: Boolean,
    canDelete: Boolean,
    compact: Boolean,
    alternate: Boolean = false,
    onSelect: () -> Unit,
    onEdit: () -> Unit,
    onEditSections: () -> Unit,
    onDelete: () -> Unit
) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    val rowBg = if (palette.isDark) Color.White.copy(alpha = 0.06f) else Color.White
    val textPrimary = palette.textPrimary
    val textSecondary = palette.textSecondary
    val borderColor = palette.separator.copy(alpha = 0.85f)

    val metaText = buildString {
        append("开学: ${semester.startDate}")
        append(" · 共 ${semester.totalWeeks} 周")
        append(" · $courseCount 门课程")
        if (semester.sections.isNotEmpty()) {
            append(" · ${semester.sections.size} 节/天")
        }
    }

    val selectIndicator: @Composable () -> Unit = {
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .clickable(enabled = !isCurrent, onClick = onSelect),
            contentAlignment = Alignment.Center
        ) {
            if (isCurrent) {
                Icon(
                    Icons.Default.CheckCircle,
                    contentDescription = "当前主课表",
                    tint = accent,
                    modifier = Modifier.size(18.dp)
                )
            } else {
                Box(
                    modifier = Modifier
                        .size(18.dp)
                        .border(1.5.dp, palette.textTertiary.copy(alpha = 0.55f), CircleShape)
                )
            }
        }
    }

    val infoBlock: @Composable RowScope.() -> Unit = {
        Column(modifier = Modifier.weight(1f)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text(
                    text = semester.name,
                    fontSize = 14.sp,
                    fontWeight = if (isCurrent) FontWeight.Bold else FontWeight.SemiBold,
                    color = textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (isCurrent) {
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(accent.copy(alpha = 0.12f))
                            .padding(horizontal = 6.dp, vertical = 2.dp)
                    ) {
                        Text(
                            text = "当前主课表",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = accent,
                            maxLines = 1
                        )
                    }
                }
            }
            Spacer(modifier = Modifier.height(3.dp))
            Text(
                text = metaText,
                fontSize = 11.sp,
                color = textSecondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }

    val actionRow: @Composable () -> Unit = {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            if (!isCurrent) {
                BorderedMiniButton(
                    text = "设为主课表",
                    onClick = onSelect,
                    contentColor = textPrimary,
                    borderColor = borderColor
                )
            }
            BorderedMiniButton(
                text = "上课时间",
                onClick = onEditSections,
                contentColor = textPrimary,
                borderColor = borderColor
            )
            BorderedMiniIconButton(
                icon = Icons.Default.Edit,
                contentDescription = "编辑",
                onClick = onEdit,
                tint = textSecondary,
                borderColor = borderColor
            )
            BorderedMiniIconButton(
                icon = Icons.Default.DeleteOutline,
                contentDescription = "删除",
                onClick = onDelete,
                enabled = canDelete,
                tint = if (canDelete) MaterialTheme.colorScheme.error else palette.textTertiary.copy(alpha = 0.35f),
                borderColor = borderColor
            )
        }
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(
                if (alternate) palette.textPrimary.copy(alpha = if (palette.isDark) 0.05f else 0.035f)
                else if (palette.isDark) Color.Transparent else Color.White
            )
    ) {
        if (compact) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    selectIndicator()
                    infoBlock()
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    actionRow()
                }
            }
        } else {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                selectIndicator()
                infoBlock()
                actionRow()
            }
        }
    }
}

@Composable
private fun FormHeader(
    title: String,
    cancelText: String,
    confirmText: String,
    confirmEnabled: Boolean,
    onCancel: () -> Unit,
    onConfirm: () -> Unit,
    confirmFontSize: Float = 14f
) {
    org.classflow.ui.components.ClassFlowEditorHeader(
        title = title,
        canSave = confirmEnabled,
        onCancel = onCancel,
        onSave = onConfirm,
        confirmTitle = confirmText,
        cancelTitle = cancelText
    )
}

@Composable
private fun PlainInput(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    fontSize: Int = 14
) {
    val palette = ClassFlowTheme.colors
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        textStyle = TextStyle(
            fontSize = fontSize.sp,
            fontWeight = FontWeight.Medium,
            color = palette.textPrimary
        ),
        cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
        modifier = modifier,
        decorationBox = { innerTextField ->
            Box(contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty() && placeholder.isNotEmpty()) {
                    Text(
                        text = placeholder,
                        fontSize = fontSize.sp,
                        color = palette.textTertiary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                innerTextField()
            }
        }
    )
}

@Composable
private fun FormFieldRow(
    label: String,
    labelWidth: Dp,
    verticalPadding: Dp = 11.dp,
    content: @Composable BoxScope.() -> Unit
) {
    val palette = ClassFlowTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = verticalPadding),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = palette.textPrimary,
            maxLines = 1,
            modifier = Modifier.width(labelWidth)
        )
        Box(
            modifier = Modifier.weight(1f),
            contentAlignment = Alignment.CenterStart,
            content = content
        )
    }
}

@Composable
private fun EditSemesterDialog(
    semester: Semester,
    onDismiss: () -> Unit,
    onSave: (Semester) -> Unit
) {
    val palette = ClassFlowTheme.colors
    val context = LocalContext.current
    var editName by remember(semester.id) { mutableStateOf(semester.name) }
    var editWeeks by remember(semester.id) { mutableIntStateOf(semester.totalWeeks.coerceIn(1, 35)) }
    var editStart by remember(semester.id) { mutableStateOf(semester.startDate) }
    val cardBg = if (palette.isDark) Color(0xFF2C2C2E) else Color.White
    val cardShape = RoundedCornerShape(14.dp)
    val canSave = editName.isNotBlank()

    SemesterDialogFrame(
        onDismissRequest = onDismiss,
        dialogMaxWidth = 440.dp,
        dialogMaxHeight = 360.dp,
        fixedHeight = false
    ) {
        FormHeader(
            title = "编辑课表信息",
            cancelText = "取消",
            confirmText = "保存修改",
            confirmEnabled = canSave,
            onCancel = onDismiss,
            onConfirm = {
                val trimmedName = editName.trim().ifEmpty { semester.name }
                val weeks = editWeeks.coerceIn(1, 35)
                onSave(
                    semester.copy(
                        name = trimmedName,
                        totalWeeks = weeks,
                        startDate = editStart.trim().ifEmpty { semester.startDate }
                    )
                )
            },
            confirmFontSize = 14f
        )

        Surface(
            shape = cardShape,
            color = cardBg,
            border = BorderStroke(0.5.dp, palette.separator),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 14.dp)
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                FormFieldRow(label = "课表名称", labelWidth = 110.dp) {
                    PlainInput(
                        value = editName,
                        onValueChange = { editName = it },
                        placeholder = "课表名称",
                        modifier = Modifier.fillMaxWidth()
                    )
                }
                HorizontalDivider(
                    color = palette.separator,
                    modifier = Modifier.padding(start = 16.dp)
                )
                FormFieldRow(label = "开学日期", labelWidth = 110.dp, verticalPadding = 9.dp) {
                        Row(
                            modifier = Modifier
                                .heightIn(min = 28.dp)
                                .clip(RoundedCornerShape(7.dp))
                                .background(if (palette.isDark) Color.White.copy(alpha = 0.08f) else Color.White)
                                .border(
                                    0.6.dp,
                                    palette.separator.copy(alpha = 0.9f),
                                    RoundedCornerShape(7.dp)
                                )
                                .clickable {
                                    showDatePicker(context, editStart) { picked -> editStart = picked }
                                }
                                .padding(horizontal = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Text(
                                text = displaySlashDate(editStart),
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = palette.textPrimary
                            )
                            Icon(
                                Icons.Outlined.UnfoldMore,
                                contentDescription = "选择日期",
                                tint = palette.textTertiary,
                                modifier = Modifier.size(15.dp)
                            )
                        }
                    }
                HorizontalDivider(
                    color = palette.separator,
                    modifier = Modifier.padding(start = 16.dp)
                )
                FormFieldRow(label = "总教学周数", labelWidth = 110.dp, verticalPadding = 9.dp) {
                    WeekStepper(
                        value = editWeeks,
                        onValueChange = { editWeeks = it.coerceIn(1, 35) },
                        palette = palette
                    )
                }
            }
        }
        Spacer(Modifier.weight(1f, fill = false))
    }
}

@Composable
private fun DeleteSemesterConfirmDialog(
    semester: Semester,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit
) {
    org.classflow.ui.components.ClassFlowConfirmDialog(
        title = "确定要删除课表「${semester.name}」吗？",
        message = "该课表下的所有课程安排与调课记录都将被移除，此操作不可撤销。",
        confirmText = "删除课表及其全部课程",
        destructive = true,
        onConfirm = onConfirm,
        onDismiss = onDismiss
    )
}

@Composable
private fun CreateSemesterDialog(
    existingCount: Int,
    initialSections: List<SectionTime>,
    onDismiss: () -> Unit,
    onCreate: (Semester) -> Unit
) {
    val palette = ClassFlowTheme.colors
    val context = LocalContext.current
    val accent = MaterialTheme.colorScheme.primary
    val cardBg = if (palette.isDark) Color(0xFF2C2C2E) else Color.White
    val textPrimary = palette.textPrimary
    val textSecondary = palette.textSecondary

    val standardSections = remember { TimetableProfile.standardDefault().sections }
    val earlySections = remember { TimetableProfile.earlyDefault().sections }
    val templateOptions = remember(initialSections) {
        buildList {
            add("高校标准作息 (08:30开始)" to standardSections)
            add("早八作息 (08:00开始)" to earlySections)
            if (initialSections.isNotEmpty()) {
                add("当前作息 (${initialSections.size} 节)" to initialSections)
            }
        }
    }
    var selectedTemplateIndex by remember { mutableIntStateOf(0) }
    var nameInput by remember { mutableStateOf("新学期课表 ${existingCount + 1}") }
    var startDateInput by remember {
        mutableStateOf(SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date()))
    }
    var weeksValue by remember { mutableIntStateOf(20) }
    var showTemplateMenu by remember { mutableStateOf(false) }

    val canCreate = nameInput.isNotBlank()
    val selectedSections = templateOptions.getOrNull(selectedTemplateIndex)?.second ?: standardSections
    val cardShape = RoundedCornerShape(14.dp)

    fun submit() {
        val trimmedName = nameInput.trim()
        if (trimmedName.isEmpty()) return
        val weeks = weeksValue.coerceIn(1, 35)
        val fallbackDate = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val startDate = startDateInput.trim().ifEmpty { fallbackDate }
        val newSem = Semester(
            id = UUID.randomUUID().toString(),
            name = trimmedName,
            startDate = startDate,
            endDate = computeSemesterEndDate(startDate, weeks),
            totalWeeks = weeks,
            isCurrent = true,
            sections = selectedSections
        )
        onCreate(newSem)
    }

    SemesterDialogFrame(
        onDismissRequest = onDismiss,
        dialogMaxWidth = 440.dp,
        dialogMaxHeight = 340.dp
    ) {
        FormHeader(
            title = "新建课表",
            cancelText = "取消",
            confirmText = "创建并使用",
            confirmEnabled = canCreate,
            onCancel = onDismiss,
            onConfirm = { submit() },
            confirmFontSize = 14.5f
        )

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f, fill = false)
                .verticalScroll(rememberScrollState())
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Surface(
                shape = cardShape,
                color = cardBg,
                border = BorderStroke(0.5.dp, palette.separator),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    FormFieldRow(label = "课表名称", labelWidth = 80.dp) {
                        PlainInput(
                            value = nameInput,
                            onValueChange = { nameInput = it },
                            placeholder = "例如：大三上课表",
                            modifier = Modifier.fillMaxWidth()
                        )
                    }

                    HorizontalDivider(
                        color = palette.separator,
                        modifier = Modifier.padding(start = 16.dp)
                    )

                    FormFieldRow(label = "开学日期", labelWidth = 80.dp, verticalPadding = 9.dp) {
                        Row(
                            modifier = Modifier
                                .heightIn(min = 28.dp)
                                .clip(RoundedCornerShape(7.dp))
                                .background(if (palette.isDark) Color.White.copy(alpha = 0.08f) else Color.White)
                                .border(
                                    0.6.dp,
                                    palette.separator.copy(alpha = 0.9f),
                                    RoundedCornerShape(7.dp)
                                )
                                .clickable {
                                    showDatePicker(context, startDateInput) { picked -> startDateInput = picked }
                                }
                                .padding(horizontal = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Text(
                                text = displaySlashDate(startDateInput),
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = palette.textPrimary
                            )
                            Icon(
                                Icons.Outlined.UnfoldMore,
                                contentDescription = "选择日期",
                                tint = palette.textTertiary,
                                modifier = Modifier.size(15.dp)
                            )
                        }
                    }

                    HorizontalDivider(
                        color = palette.separator,
                        modifier = Modifier.padding(start = 16.dp)
                    )

                    FormFieldRow(label = "总周数", labelWidth = 80.dp, verticalPadding = 9.dp) {
                        WeekStepper(
                            value = weeksValue,
                            onValueChange = { weeksValue = it.coerceIn(1, 35) },
                            palette = palette
                        )
                    }

                    HorizontalDivider(
                        color = palette.separator,
                        modifier = Modifier.padding(start = 16.dp)
                    )

                    FormFieldRow(label = "作息模板", labelWidth = 80.dp, verticalPadding = 9.dp) {
                        Box(modifier = Modifier.fillMaxWidth()) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(6.dp))
                                    .background(if (palette.isDark) Color.White.copy(alpha = 0.08f) else Color.White)
                                    .border(
                                        0.6.dp,
                                        palette.separator.copy(alpha = 0.9f),
                                        RoundedCornerShape(6.dp)
                                    )
                                    .clickable { showTemplateMenu = true }
                                    .padding(horizontal = 8.dp, vertical = 5.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(
                                    text = templateOptions.getOrNull(selectedTemplateIndex)?.first.orEmpty(),
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textPrimary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                                Icon(
                                    Icons.Outlined.UnfoldMore,
                                    contentDescription = "选择作息模板",
                                    tint = palette.textTertiary,
                                    modifier = Modifier.size(14.dp)
                                )
                            }

                            ClassFlowDropdownMenu(
                                expanded = showTemplateMenu,
                                onDismissRequest = { showTemplateMenu = false }
                            ) {
                                templateOptions.forEachIndexed { index, option ->
                                    DropdownMenuItem(
                                        text = { Text(option.first, fontSize = 13.5.sp) },
                                        trailingIcon = {
                                            if (index == selectedTemplateIndex) {
                                                Icon(
                                                    Icons.Default.Check,
                                                    contentDescription = "已选择",
                                                    tint = accent,
                                                    modifier = Modifier.size(16.dp)
                                                )
                                            }
                                        },
                                        onClick = {
                                            selectedTemplateIndex = index
                                            showTemplateMenu = false
                                        }
                                    )
                                }
                            }
                        }
                    }
                }
            }

            Text(
                text = "创建后可随时通过「上课时间」进一步自定义每节课的起始与结束时间。",
                fontSize = 11.5.sp,
                color = textSecondary,
                lineHeight = 15.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 4.dp)
            )
        }
    }
}

@Composable
private fun WeekStepper(
    value: Int,
    onValueChange: (Int) -> Unit,
    palette: org.classflow.ui.theme.ClassFlowPalette
) {
    val cardBg = if (palette.isDark) Color.White.copy(alpha = 0.08f) else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = "$value 周",
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = palette.textPrimary
        )
        Column(
            modifier = Modifier
                .width(28.dp)
                .height(44.dp)
                .clip(RoundedCornerShape(6.dp))
                .background(cardBg)
                .border(0.6.dp, palette.separator.copy(alpha = 0.9f), RoundedCornerShape(5.dp))
        ) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clickable(enabled = value < 35) { onValueChange((value + 1).coerceAtMost(35)) },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Filled.KeyboardArrowUp,
                    contentDescription = "增加周数",
                    tint = if (value < 35) palette.textPrimary else palette.textTertiary.copy(alpha = 0.35f),
                    modifier = Modifier.size(13.dp)
                )
            }
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clickable(enabled = value > 1) { onValueChange((value - 1).coerceAtLeast(1)) },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Filled.KeyboardArrowDown,
                    contentDescription = "减少周数",
                    tint = if (value > 1) palette.textPrimary else palette.textTertiary.copy(alpha = 0.35f),
                    modifier = Modifier.size(13.dp)
                )
            }
        }
    }
}

private fun displaySlashDate(value: String): String = value.replace('-', '/')

private fun computeSemesterEndDate(startDate: String, totalWeeks: Int): String {
    return try {
        val format = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        format.isLenient = false
        val parsed = format.parse(startDate) ?: return "2027-01-20"
        val calendar = Calendar.getInstance()
        calendar.time = parsed
        calendar.add(Calendar.DAY_OF_YEAR, totalWeeks.coerceAtLeast(1) * 7 - 1)
        format.format(calendar.time)
    } catch (_: Exception) {
        "2027-01-20"
    }
}

enum class ImportType {
    CLASSFLOW,
    ICS,
    JSON,
    PASTE_JSON
}

enum class ExportType {
    ICS,
    CLASSFLOW
}
