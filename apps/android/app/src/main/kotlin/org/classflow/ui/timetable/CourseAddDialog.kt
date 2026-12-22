package org.classflow.ui.timetable

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material.icons.outlined.LocationOn
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.SectionTime
import org.classflow.data.local.WeekPatternRules
import org.classflow.data.model.WeekPatternType
import org.classflow.ui.components.GoogleCalendarColorPicker
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.WeekMatrixPicker
import org.classflow.ui.components.parseHexColor
import org.classflow.ui.components.showTimePicker
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

internal val courseColorPresets: List<String> = listOf(
    "#5B7FB5",
    "#56A3A6",
    "#E37B75",
    "#8E7DBE",
    "#E8A87C",
    "#7BB38E",
    "#C38D9E",
    "#457B9D"
)

class ScheduleDraft(
    val id: String = UUID.randomUUID().toString(),
    dayOfWeek: Int = 1,
    timeMode: String = "bySection", // "bySection" or "byCustomTime"
    startSection: Int = 1,
    endSection: Int = 2,
    customStartTime: String = "08:00",
    customEndTime: String = "09:35",
    classroom: String = "",
    teacher: String = "",
    customWeeks: Set<Int> = (1..20).toSet(),
    val originalPattern: WeekPatternType? = null,
    val originalStartWeek: Int = 1,
    val originalEndWeek: Int = 30,
    val originalCustomWeeks: List<Int> = emptyList()
) {
    var dayOfWeek by mutableIntStateOf(dayOfWeek)
    var timeMode by mutableStateOf(timeMode)
    var startSection by mutableIntStateOf(startSection)
    var endSection by mutableIntStateOf(endSection)
    var customStartTime by mutableStateOf(customStartTime)
    var customEndTime by mutableStateOf(customEndTime)
    var classroom by mutableStateOf(classroom)
    var teacher by mutableStateOf(teacher)
    var customWeeks by mutableStateOf(customWeeks)
}

private fun encodeScheduleDraft(d: ScheduleDraft): JSONObject = JSONObject().apply {
    put("id", d.id)
    put("dayOfWeek", d.dayOfWeek)
    put("timeMode", d.timeMode)
    put("startSection", d.startSection)
    put("endSection", d.endSection)
    put("customStartTime", d.customStartTime)
    put("customEndTime", d.customEndTime)
    put("classroom", d.classroom)
    put("teacher", d.teacher)
    put("customWeeks", JSONArray(d.customWeeks.sorted()))
    d.originalPattern?.let { put("originalPattern", it.name) }
    put("originalStartWeek", d.originalStartWeek)
    put("originalEndWeek", d.originalEndWeek)
    put("originalCustomWeeks", JSONArray(d.originalCustomWeeks))
}

private fun decodeScheduleDraft(o: JSONObject): ScheduleDraft {
    val weeks = o.optJSONArray("customWeeks")?.let { arr ->
        (0 until arr.length()).map { arr.optInt(it) }.filter { it >= 1 }.toSet()
    } ?: emptySet()
    val origWeeks = o.optJSONArray("originalCustomWeeks")?.let { arr ->
        (0 until arr.length()).map { arr.optInt(it) }
    } ?: emptyList()
    val pattern = o.optString("originalPattern", "").takeIf { it.isNotBlank() }
        ?.let { runCatching { WeekPatternType.valueOf(it) }.getOrNull() }
    return ScheduleDraft(
        id = o.optString("id", UUID.randomUUID().toString()),
        dayOfWeek = o.optInt("dayOfWeek", 1),
        timeMode = o.optString("timeMode", "bySection"),
        startSection = o.optInt("startSection", 1),
        endSection = o.optInt("endSection", 2),
        customStartTime = o.optString("customStartTime", "08:00"),
        customEndTime = o.optString("customEndTime", "09:35"),
        classroom = o.optString("classroom", ""),
        teacher = o.optString("teacher", ""),
        customWeeks = weeks,
        originalPattern = pattern,
        originalStartWeek = o.optInt("originalStartWeek", 1),
        originalEndWeek = o.optInt("originalEndWeek", 30),
        originalCustomWeeks = origWeeks
    )
}

internal val ScheduleDraftListSaver: Saver<SnapshotStateList<ScheduleDraft>, String> = Saver(
    save = { list ->
        JSONArray().apply { list.forEach { put(encodeScheduleDraft(it)) } }.toString()
    },
    restore = { raw ->
        runCatching {
            val arr = JSONArray(raw)
            mutableStateListOf<ScheduleDraft>().apply {
                for (i in 0 until arr.length()) add(decodeScheduleDraft(arr.getJSONObject(i)))
            }
        }.getOrElse { mutableStateListOf() }
    }
)

/** Preserves an existing pattern when the week selection is untouched; canonicalizes edits. */
internal fun resolveDraftWeekPattern(draft: ScheduleDraft, totalWeeks: Int): WeekPatternRules.CanonicalWeekPattern {
    val safeTotal = maxOf(1, totalWeeks)
    val weeks = draft.customWeeks.filter { it in 1..safeTotal }.toSet()
    val original = draft.originalPattern
    if (original != null) {
        val originalExpanded = WeekPatternRules.expandedWeeks(
            original, draft.originalStartWeek, draft.originalEndWeek, draft.originalCustomWeeks, safeTotal
        )
        if (weeks == originalExpanded) {
            return WeekPatternRules.CanonicalWeekPattern(
                original, draft.originalStartWeek, draft.originalEndWeek, draft.originalCustomWeeks
            )
        }
    }
    return WeekPatternRules.canonicalize(weeks)
}

internal fun courseEditorPageColor(isDark: Boolean): Color =
    if (isDark) Color(0xFF1C1C1E) else Color(0xFFECECEC)

internal fun courseEditorCardColor(isDark: Boolean): Color =
    if (isDark) Color(0xFF2C2C2E) else Color(0xFFFCFCFC)

internal fun courseEditorFieldColor(isDark: Boolean): Color =
    if (isDark) Color.Black.copy(alpha = 0.20f) else Color.White

internal fun courseEditorDividerColor(isDark: Boolean): Color =
    if (isDark) Color.White.copy(alpha = 0.10f) else Color(0xFFE5E5EA)

internal fun courseEditorBorderColor(isDark: Boolean): Color =
    if (isDark) Color.White.copy(alpha = 0.16f) else Color(0xFFE2E2E7)

internal fun courseEditorHairlineColor(isDark: Boolean): Color =
    if (isDark) Color.White.copy(alpha = 0.09f) else Color.Black.copy(alpha = 0.09f)

@Composable
internal fun CourseEditorHeader(
    title: String,
    canSave: Boolean,
    isDark: Boolean,
    onCancel: () -> Unit,
    onSave: () -> Unit,
    confirmTitle: String = "保存",
    cancelTitle: String = "取消",
    centerContent: (@Composable () -> Unit)? = null
) {
    val primary = MaterialTheme.colorScheme.primary
    val textPrimary = MaterialTheme.colorScheme.onSurface
    val textSecondary = MaterialTheme.colorScheme.onSurfaceVariant
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(if (isDark) Color(0xFF2C2C2E) else Color.White)
            .height(52.dp)
            .padding(horizontal = 20.dp)
    ) {
        Box(
            modifier = Modifier
                .align(Alignment.CenterStart)
                .fillMaxHeight()
                .clip(RoundedCornerShape(6.dp))
                .clickable(onClick = onCancel)
                .padding(end = 12.dp),
            contentAlignment = Alignment.CenterStart
        ) {
            Text(
                text = cancelTitle,
                fontSize = 14.5.sp,
                fontWeight = FontWeight.Normal,
                color = textSecondary
            )
        }

        if (centerContent != null) {
            Box(
                modifier = Modifier.align(Alignment.Center),
                contentAlignment = Alignment.Center
            ) {
                centerContent()
            }
        } else {
            Text(
                text = title,
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
                color = textPrimary,
                maxLines = 1,
                modifier = Modifier.align(Alignment.Center)
            )
        }

        Box(
            modifier = Modifier
                .align(Alignment.CenterEnd)
                .fillMaxHeight()
                .clip(RoundedCornerShape(6.dp))
                .clickable(enabled = canSave, onClick = onSave)
                .padding(start = 12.dp),
            contentAlignment = Alignment.CenterEnd
        ) {
            Text(
                text = confirmTitle,
                fontSize = 14.5.sp,
                fontWeight = FontWeight.Bold,
                color = if (canSave) primary else textSecondary.copy(alpha = 0.45f)
            )
        }
    }
}

@Composable
internal fun CourseEditorCard(
    isDark: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = courseEditorCardColor(isDark),
        border = BorderStroke(0.6.dp, courseEditorHairlineColor(isDark)),
        modifier = modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.fillMaxWidth(), content = content)
    }
}

@Composable
internal fun CourseEditorDivider(
    isDark: Boolean,
    inset: Dp = 16.dp
) {
    HorizontalDivider(
        color = courseEditorDividerColor(isDark),
        thickness = 0.5.dp,
        modifier = Modifier.padding(start = inset)
    )
}

@Composable
internal fun CourseEditorLabel(
    text: String,
    modifier: Modifier = Modifier,
    width: Dp = 72.dp,
    bold: Boolean = true,
    color: Color = MaterialTheme.colorScheme.onSurface
) {
    Text(
        text = text,
        fontSize = 14.sp,
        fontWeight = if (bold) FontWeight.Medium else FontWeight.Normal,
        color = color,
        maxLines = 1,
        modifier = modifier.width(width)
    )
}

@Composable
internal fun CourseEditorSuggestionField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    suggestions: List<String> = emptyList(),
    textSize: TextUnit = 14.5.sp,
    textColor: Color = MaterialTheme.colorScheme.onSurface,
    placeholderSize: TextUnit = 14.sp,
    compactIcons: Boolean = false,
    allowClear: Boolean = false
) {
    var expanded by remember { mutableStateOf(false) }
    val filtered = remember(value, suggestions) {
        val unique = suggestions.filter { it.isNotBlank() }.distinct()
        val trimmed = value.trim()
        if (trimmed.isEmpty()) unique
        else unique.filter { it.contains(trimmed, ignoreCase = true) && !it.equals(trimmed, ignoreCase = true) }
    }
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant

    Box(modifier) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            BasicTextField(
                value = value,
                onValueChange = {
                    onValueChange(it)
                    if (suggestions.isNotEmpty()) expanded = true
                },
                singleLine = true,
                textStyle = TextStyle(fontSize = textSize, color = textColor),
                cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                decorationBox = { inner ->
                    Box(
                        modifier = Modifier.fillMaxWidth(),
                        contentAlignment = Alignment.CenterStart
                    ) {
                        if (value.isEmpty()) {
                            Text(
                                text = placeholder,
                                fontSize = placeholderSize,
                                color = MaterialTheme.colorScheme.outline,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        inner()
                    }
                },
                modifier = Modifier
                    .weight(1f)
                    .onFocusChanged { state ->
                        if (state.isFocused && filtered.isNotEmpty()) expanded = true
                    }
            )

            if (value.isNotEmpty() && allowClear) {
                Box(
                    modifier = Modifier
                        .size(22.dp)
                        .clip(CircleShape)
                        .clickable {
                            onValueChange("")
                            expanded = suggestions.isNotEmpty()
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.Cancel,
                        contentDescription = "清空",
                        tint = secondary.copy(alpha = 0.65f),
                        modifier = Modifier.size(if (compactIcons) 14.dp else 15.dp)
                    )
                }
            }

            if (suggestions.isNotEmpty()) {
                Box(
                    modifier = Modifier
                        .size(22.dp)
                        .clip(CircleShape)
                        .clickable { expanded = !expanded },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.KeyboardArrowDown,
                        contentDescription = "已有记录",
                        tint = secondary.copy(alpha = 0.6f),
                        modifier = Modifier.size(if (compactIcons) 16.dp else 17.dp)
                    )
                }
            }
        }

        DropdownMenu(
            expanded = expanded && filtered.isNotEmpty(),
            onDismissRequest = { expanded = false },
            modifier = Modifier.heightIn(max = 220.dp)
        ) {
            filtered.forEach { item ->
                DropdownMenuItem(
                    text = {
                        Text(
                            text = item,
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    },
                    onClick = {
                        onValueChange(item)
                        expanded = false
                    }
                )
            }
        }
    }
}

@Composable
internal fun CourseEditorInputRow(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    labelWidth: Dp = 72.dp,
    boldLabel: Boolean = true,
    labelColor: Color = MaterialTheme.colorScheme.onSurface,
    modifier: Modifier = Modifier,
    suggestions: List<String> = emptyList()
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 40.dp)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        CourseEditorLabel(
            text = label,
            width = labelWidth,
            bold = boldLabel,
            color = labelColor
        )
        CourseEditorSuggestionField(
            value = value,
            onValueChange = onValueChange,
            placeholder = placeholder,
            suggestions = suggestions,
            allowClear = suggestions.isNotEmpty(),
            modifier = Modifier
                .weight(1f)
                .padding(start = 8.dp)
        )
    }
}

@Composable
internal fun CourseEditorColorRow(
    colorHex: String,
    onColorSelected: (String) -> Unit,
    isDark: Boolean,
    modifier: Modifier = Modifier
) {
    val swatch = if (LocalAdaptiveLayout.current.isExpanded) 24.dp else 22.dp
    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 8.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        CourseEditorLabel(text = "卡片颜色")
        GoogleCalendarColorPicker(
            selectedHex = colorHex,
            onColorSelected = onColorSelected,
            presets = courseColorPresets,
            swatchSize = swatch,
            alignEnd = true,
            modifier = Modifier
                .weight(1f)
                .padding(start = 8.dp)
        )
    }
}

@Composable
internal fun CourseEditorSectionHeader(
    title: String,
    addLabel: String = "添加时段",
    onAdd: (() -> Unit)? = null
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 4.dp)
            .heightIn(min = 28.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = title,
            fontSize = 13.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )

        if (onAdd != null) {
            Row(
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .clickable(onClick = onAdd)
                    .padding(horizontal = 4.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Icon(
                    imageVector = Icons.Default.Add,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(14.dp)
                )
                Text(
                    text = addLabel,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.primary
                )
            }
        }
    }
}

@Composable
internal fun CourseEditorDropdownChip(
    text: String,
    onClick: () -> Unit,
    isDark: Boolean,
    modifier: Modifier = Modifier,
    textColor: Color = MaterialTheme.colorScheme.onSurface,
    fillWidth: Boolean = false,
    height: Dp = 28.dp,
    fontSize: TextUnit = 12.5.sp,
    horizontalPadding: Dp = 8.dp
) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(7.dp),
        color = courseEditorCardColor(isDark),
        border = BorderStroke(0.6.dp, courseEditorBorderColor(isDark)),
        modifier = modifier
    ) {
        Row(
            modifier = (if (fillWidth) Modifier.fillMaxWidth() else Modifier)
                .height(height)
                .padding(horizontal = horizontalPadding),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = if (fillWidth) Arrangement.SpaceBetween else Arrangement.Center
        ) {
            Text(
                text = text,
                fontSize = fontSize,
                fontWeight = FontWeight.Medium,
                color = textColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = !fillWidth)
            )
            Spacer(modifier = Modifier.width(2.dp))
            Icon(
                imageVector = Icons.Default.UnfoldMore,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.65f),
                modifier = Modifier.size(15.dp)
            )
        }
    }
}

@Composable
private fun CourseEditorTimeModeSegmented(
    selectedMode: String,
    onModeChange: (String) -> Unit,
    isDark: Boolean,
    modifier: Modifier = Modifier
) {
    val trackColor = if (isDark) Color(0xFF3A3A3C) else Color(0xFFE9E9EB)
    val selectedBg = if (isDark) Color(0xFF636366) else Color.White
    Row(
        modifier = modifier
            .height(26.dp)
            .clip(RoundedCornerShape(7.dp))
            .background(trackColor)
            .padding(2.dp)
    ) {
        listOf("bySection" to "按节次", "byCustomTime" to "具体时间").forEach { (mode, label) ->
            val selected = selectedMode == mode
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(5.dp))
                    .background(if (selected) selectedBg else Color.Transparent)
                    .clickable { onModeChange(mode) },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = label,
                    fontSize = 12.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (selected) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.85f),
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
internal fun ScheduleFieldCell(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    isDark: Boolean,
    modifier: Modifier = Modifier,
    suggestions: List<String> = emptyList()
) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(8.dp))
            .background(courseEditorFieldColor(isDark))
            .heightIn(min = 30.dp)
            .padding(
                start = 10.dp,
                end = if (suggestions.isEmpty() && value.isEmpty()) 10.dp else 4.dp,
                top = 4.dp,
                bottom = 4.dp
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.8f),
            modifier = Modifier.size(15.dp)
        )
        CourseEditorSuggestionField(
            value = value,
            onValueChange = onValueChange,
            placeholder = placeholder,
            suggestions = suggestions,
            textSize = 13.sp,
            placeholderSize = 12.5.sp,
            compactIcons = true,
            allowClear = true,
            modifier = Modifier.weight(1f)
        )
    }
}

@Composable
internal fun ScheduleDraftCard(
    index: Int,
    draft: ScheduleDraft,
    totalWeeks: Int,
    effectiveSections: List<SectionTime>,
    dayNames: List<String>,
    isDark: Boolean,
    accentColor: Color,
    canDelete: Boolean,
    onDelete: () -> Unit,
    classroomPlaceholder: String,
    teacherPlaceholder: String,
    classroomSuggestions: List<String> = emptyList(),
    teacherSuggestions: List<String> = emptyList()
) {
    val context = LocalContext.current
    var showDayMenu by remember { mutableStateOf(false) }
    var showStartSecMenu by remember { mutableStateOf(false) }
    var showEndSecMenu by remember { mutableStateOf(false) }
    var showStartWeekMenu by remember { mutableStateOf(false) }
    var showEndWeekMenu by remember { mutableStateOf(false) }

    val weeks = draft.customWeeks
    val rangeStart = weeks.minOrNull() ?: 1
    val rangeEnd = weeks.maxOrNull() ?: rangeStart
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant

    CourseEditorCard(isDark = isDark) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // Slot header: badge + optional delete action
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Surface(
                    shape = CircleShape,
                    color = accentColor.copy(alpha = 0.22f)
                ) {
                    Text(
                        text = "时段 ${index + 1}",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold,
                        color = accentColor,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                }

                if (canDelete) {
                    Box(
                        modifier = Modifier
                            .size(28.dp)
                            .clip(CircleShape)
                            .clickable(onClick = onDelete),
                        contentAlignment = Alignment.Center
                    ) {
                        Box(
                            modifier = Modifier
                                .size(24.dp)
                                .clip(CircleShape)
                                .background(MaterialTheme.colorScheme.error.copy(alpha = 0.08f)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                imageVector = Icons.Default.DeleteOutline,
                                contentDescription = "删除时段",
                                tint = MaterialTheme.colorScheme.error.copy(alpha = 0.85f),
                                modifier = Modifier.size(12.dp)
                            )
                        }
                    }
                }
            }

            // Weekday + time mode segmented control
            BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                val segmentedWidth = (maxWidth - 158.dp).coerceAtMost(150.dp).coerceAtLeast(96.dp)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "星期",
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onSurface
                    )

                    Spacer(modifier = Modifier.width(8.dp))

                    Box {
                        CourseEditorDropdownChip(
                            text = dayNames.getOrElse(draft.dayOfWeek - 1) { "周一" },
                            onClick = { showDayMenu = true },
                            isDark = isDark,
                            fillWidth = true,
                            modifier = Modifier.width(112.dp)
                        )
                        DropdownMenu(
                            expanded = showDayMenu,
                            onDismissRequest = { showDayMenu = false }
                        ) {
                            dayNames.forEachIndexed { dIdx, dName ->
                                DropdownMenuItem(
                                    text = { Text(dName, fontSize = 13.sp) },
                                    onClick = {
                                        draft.dayOfWeek = dIdx + 1
                                        showDayMenu = false
                                    }
                                )
                            }
                        }
                    }

                    Spacer(modifier = Modifier.width(10.dp))

                    CourseEditorTimeModeSegmented(
                        selectedMode = draft.timeMode,
                        onModeChange = { draft.timeMode = it },
                        isDark = isDark,
                        modifier = Modifier.width(segmentedWidth)
                    )
                }
            }

            // Time range: sections or custom times
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = if (draft.timeMode == "bySection") "时段:" else "时间:",
                    fontSize = 12.sp,
                    color = secondary,
                    modifier = Modifier.width(30.dp)
                )

                if (draft.timeMode == "bySection") {
                    val startSectionTime = effectiveSections.find { it.section == draft.startSection }
                    val endSectionTime = effectiveSections.find { it.section == draft.endSection }
                    val startLabel = if (startSectionTime != null) {
                        "第 ${startSectionTime.section} 节 (${startSectionTime.startTime})"
                    } else {
                        "第 ${draft.startSection} 节"
                    }
                    val endLabel = if (endSectionTime != null) {
                        "第 ${endSectionTime.section} 节 (${endSectionTime.endTime})"
                    } else {
                        "第 ${draft.endSection} 节"
                    }

                    Box(modifier = Modifier.weight(1f)) {
                        CourseEditorDropdownChip(
                            text = startLabel,
                            onClick = { showStartSecMenu = true },
                            isDark = isDark,
                            fillWidth = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                        DropdownMenu(
                            expanded = showStartSecMenu,
                            onDismissRequest = { showStartSecMenu = false }
                        ) {
                            effectiveSections.forEach { sec ->
                                DropdownMenuItem(
                                    text = { Text("第 ${sec.section} 节 (${sec.startTime})", fontSize = 13.sp) },
                                    onClick = {
                                        draft.startSection = sec.section
                                        if (draft.endSection < sec.section) draft.endSection = sec.section
                                        showStartSecMenu = false
                                    }
                                )
                            }
                        }
                    }

                    Text("至", fontSize = 12.sp, color = secondary)

                    Box(modifier = Modifier.weight(1f)) {
                        CourseEditorDropdownChip(
                            text = endLabel,
                            onClick = { showEndSecMenu = true },
                            isDark = isDark,
                            fillWidth = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                        DropdownMenu(
                            expanded = showEndSecMenu,
                            onDismissRequest = { showEndSecMenu = false }
                        ) {
                            effectiveSections.filter { it.section >= draft.startSection }.forEach { sec ->
                                DropdownMenuItem(
                                    text = { Text("第 ${sec.section} 节 (${sec.endTime})", fontSize = 13.sp) },
                                    onClick = {
                                        draft.endSection = sec.section
                                        showEndSecMenu = false
                                    }
                                )
                            }
                        }
                    }
                } else {
                    Surface(
                        onClick = {
                            showTimePicker(context, draft.customStartTime) { picked ->
                                draft.customStartTime = picked
                            }
                        },
                        shape = RoundedCornerShape(7.dp),
                        color = courseEditorCardColor(isDark),
                        border = BorderStroke(0.6.dp, courseEditorBorderColor(isDark)),
                        modifier = Modifier
                            .weight(1f)
                            .height(28.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .padding(horizontal = 8.dp),
                            contentAlignment = Alignment.CenterStart
                        ) {
                            Text(
                                text = draft.customStartTime,
                                fontSize = 12.5.sp,
                                fontFamily = FontFamily.Monospace,
                                fontWeight = FontWeight.Medium,
                                color = MaterialTheme.colorScheme.onSurface,
                                maxLines = 1
                            )
                        }
                    }

                    Text("至", fontSize = 12.sp, color = secondary)

                    Surface(
                        onClick = {
                            showTimePicker(context, draft.customEndTime) { picked ->
                                draft.customEndTime = picked
                            }
                        },
                        shape = RoundedCornerShape(7.dp),
                        color = courseEditorCardColor(isDark),
                        border = BorderStroke(0.6.dp, courseEditorBorderColor(isDark)),
                        modifier = Modifier
                            .weight(1f)
                            .height(28.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .padding(horizontal = 8.dp),
                            contentAlignment = Alignment.CenterStart
                        ) {
                            Text(
                                text = draft.customEndTime,
                                fontSize = 12.5.sp,
                                fontFamily = FontFamily.Monospace,
                                fontWeight = FontWeight.Medium,
                                color = MaterialTheme.colorScheme.onSurface,
                                maxLines = 1
                            )
                        }
                    }
                }
            }

            // Classroom & teacher inline cells
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                ScheduleFieldCell(
                    icon = Icons.Outlined.LocationOn,
                    value = draft.classroom,
                    onValueChange = { draft.classroom = it },
                    placeholder = classroomPlaceholder,
                    isDark = isDark,
                    suggestions = classroomSuggestions,
                    modifier = Modifier.weight(1f)
                )
                ScheduleFieldCell(
                    icon = Icons.Outlined.Person,
                    value = draft.teacher,
                    onValueChange = { draft.teacher = it },
                    placeholder = teacherPlaceholder,
                    isDark = isDark,
                    suggestions = teacherSuggestions,
                    modifier = Modifier.weight(1f)
                )
            }

            // Week range dropdowns
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = "周次范围:",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = secondary
                )

                Box(modifier = Modifier.weight(1f, fill = false).width(96.dp)) {
                    CourseEditorDropdownChip(
                        text = "第 $rangeStart 周",
                        onClick = { showStartWeekMenu = true },
                        isDark = isDark,
                        fillWidth = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    DropdownMenu(
                        expanded = showStartWeekMenu,
                        onDismissRequest = { showStartWeekMenu = false }
                    ) {
                        (1..maxOf(1, totalWeeks)).forEach { week ->
                            DropdownMenuItem(
                                text = { Text("第 $week 周", fontSize = 13.sp) },
                                onClick = {
                                    val newEnd = maxOf(week, rangeEnd)
                                    draft.customWeeks = (week..newEnd).toSet()
                                    showStartWeekMenu = false
                                }
                            )
                        }
                    }
                }

                Text("至", fontSize = 12.sp, color = secondary)

                Box(modifier = Modifier.weight(1f, fill = false).width(96.dp)) {
                    CourseEditorDropdownChip(
                        text = "第 $rangeEnd 周",
                        onClick = { showEndWeekMenu = true },
                        isDark = isDark,
                        fillWidth = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    DropdownMenu(
                        expanded = showEndWeekMenu,
                        onDismissRequest = { showEndWeekMenu = false }
                    ) {
                        (1..maxOf(1, totalWeeks)).forEach { week ->
                            DropdownMenuItem(
                                text = { Text("第 $week 周", fontSize = 13.sp) },
                                onClick = {
                                    val newStart = minOf(rangeStart, week)
                                    draft.customWeeks = (newStart..week).toSet()
                                    showEndWeekMenu = false
                                }
                            )
                        }
                    }
                }
            }

            // Week matrix with quick presets (全选/单周/双周/前八周/后八周/清空)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
            ) {
                WeekMatrixPicker(
                    selectedWeeks = draft.customWeeks,
                    onWeeksChange = { draft.customWeeks = it },
                    maxWeeks = totalWeeks,
                    accentColor = accentColor,
                    isDark = isDark
                )
            }
        }
    }
}

/**
 * Unified Course Creation Dialog matching macOS CourseAddSheet:
 * - Three-part header: 取消 | 添加课程 | 保存
 * - White inset cards (rounded 14, hairline border) with compact label/input rows
 * - Search suggestions for course name / teacher / classroom
 * - Multi-slot arrangements with weekday + time mode row, week range, and WeekMatrixPicker
 */
@Composable
fun CourseAddDialog(
    semesterId: String,
    initialDayOfWeek: Int = 1,
    initialStartSection: Int = 1,
    initialEndSection: Int = 2,
    totalWeeks: Int = 20,
    availableSections: List<SectionTime> = emptyList(),
    existingCourseNames: List<String> = emptyList(),
    existingTeachers: List<String> = emptyList(),
    existingClassrooms: List<String> = emptyList(),
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onSaveCourse: (Course) -> Unit
) {
    var courseName by rememberSaveable { mutableStateOf("") }
    var creditString by rememberSaveable { mutableStateOf("") }
    var notes by rememberSaveable { mutableStateOf("") }
    var colorHex by rememberSaveable { mutableStateOf("#5B7FB5") }

    val schedules = rememberSaveable(saver = ScheduleDraftListSaver) {
        mutableStateListOf(
            ScheduleDraft(
                dayOfWeek = initialDayOfWeek,
                startSection = initialStartSection.coerceIn(1, 60),
                endSection = initialEndSection.coerceIn(initialStartSection.coerceIn(1, 60), 60),
                customWeeks = (1..maxOf(1, totalWeeks)).toSet()
            )
        )
    }

    val effectiveSections = remember(availableSections) {
        if (availableSections.isNotEmpty()) availableSections
        else (1..12).map { s ->
            SectionTime(
                section = s,
                startTime = String.format("%02d:00", 7 + s),
                endTime = String.format("%02d:45", 7 + s)
            )
        }
    }

    val dayNames = listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")
    val canSave = courseName.trim().isNotBlank() &&
        schedules.isNotEmpty() &&
        schedules.all { it.customWeeks.isNotEmpty() }
    val layout = LocalAdaptiveLayout.current
    val compact = layout.isCompact
    val targetWidth = 532.dp
    val maxHeight = 600.dp
    val bodyPadding = if (compact) 14.dp else 20.dp
    val cardSpacing = 16.dp

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        Surface(
            shape = RoundedCornerShape(14.dp),
            color = courseEditorPageColor(isDark),
            border = BorderStroke(0.6.dp, courseEditorHairlineColor(isDark)),
            shadowElevation = 8.dp,
            modifier = Modifier
                .widthIn(max = targetWidth)
                .fillMaxWidth(0.94f)
                .heightIn(max = maxHeight)
                .imePadding()
                .navigationBarsPadding()
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                CourseEditorHeader(
                    title = "添加课程",
                    canSave = canSave,
                    isDark = isDark,
                    onCancel = onDismiss,
                    onSave = {
                        val courseId = UUID.randomUUID().toString()
                        val primaryTeacher = schedules.firstOrNull { it.teacher.isNotBlank() }?.teacher?.trim()?.ifEmpty { null }
                        val creditVal = creditString.trim().toDoubleOrNull()
                        val courseSchedules = schedules.map { draft ->
                            val pattern = resolveDraftWeekPattern(draft, totalWeeks)
                            val customStart = if (draft.timeMode == "byCustomTime") draft.customStartTime else null
                            val customEnd = if (draft.timeMode == "byCustomTime") draft.customEndTime else null

                            CourseSchedule(
                                id = UUID.randomUUID().toString(),
                                courseId = courseId,
                                dayOfWeek = draft.dayOfWeek,
                                startSection = draft.startSection.coerceIn(1, 60),
                                endSection = draft.endSection.coerceIn(draft.startSection.coerceIn(1, 60), 60),
                                classroom = draft.classroom.trim().ifEmpty { null },
                                teacher = draft.teacher.trim().ifEmpty { null },
                                weekPattern = pattern.type,
                                customWeeks = pattern.customWeeks,
                                customStartTime = customStart,
                                customEndTime = customEnd,
                                startWeek = pattern.startWeek,
                                endWeek = pattern.endWeek
                            )
                        }

                        val newCourse = Course(
                            id = courseId,
                            semesterId = semesterId,
                            name = courseName.trim(),
                            teacher = primaryTeacher,
                            credit = creditVal,
                            color = colorHex,
                            notes = notes.trim().ifEmpty { null },
                            schedules = courseSchedules
                        )
                        onSaveCourse(newCourse)
                    }
                )

                HorizontalDivider(color = courseEditorDividerColor(isDark), thickness = 0.5.dp)

                // Scrollable content body
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = bodyPadding, vertical = if (compact) 12.dp else 20.dp),
                    verticalArrangement = Arrangement.spacedBy(cardSpacing)
                ) {
                    // Card 1: Basic Info (Name, Credit, Notes, Color)
                    CourseEditorCard(isDark = isDark) {
                        CourseEditorInputRow(
                            label = "课程名称",
                            value = courseName,
                            onValueChange = { courseName = it },
                            placeholder = "例如：高等数学",
                            suggestions = existingCourseNames
                        )

                        CourseEditorDivider(isDark)

                        CourseEditorInputRow(
                            label = "课程学分",
                            value = creditString,
                            onValueChange = { creditString = it },
                            placeholder = "例如：3.0 (选填)"
                        )

                        CourseEditorDivider(isDark)

                        CourseEditorInputRow(
                            label = "课程备注",
                            value = notes,
                            onValueChange = { notes = it },
                            placeholder = "例如：期末闭卷考 / 需带实验手册"
                        )

                        CourseEditorDivider(isDark)

                        CourseEditorColorRow(
                            colorHex = colorHex,
                            onColorSelected = { colorHex = it },
                            isDark = isDark
                        )
                    }

                    // Schedule arrangements header
                    CourseEditorSectionHeader(
                        title = "上课安排 (${schedules.size} 个时段)",
                        onAdd = {
                            val last = schedules.lastOrNull()
                            val nextDay = if (last != null) (last.dayOfWeek % 7) + 1 else 1
                            schedules.add(
                                ScheduleDraft(
                                    dayOfWeek = nextDay,
                                    startSection = last?.startSection ?: 1,
                                    endSection = last?.endSection ?: 2,
                                    classroom = last?.classroom ?: "",
                                    teacher = last?.teacher ?: "",
                                    customWeeks = last?.customWeeks ?: (1..maxOf(1, totalWeeks)).toSet()
                                )
                            )
                        }
                    )

                    // Multi-draft schedule cards
                    schedules.forEachIndexed { index, draft ->
                        key(draft.id) {
                            ScheduleDraftCard(
                                index = index,
                                draft = draft,
                                totalWeeks = totalWeeks,
                                effectiveSections = effectiveSections,
                                dayNames = dayNames,
                                isDark = isDark,
                                accentColor = parseHexColor(colorHex),
                                canDelete = schedules.size > 1,
                                onDelete = { schedules.removeAt(index) },
                                classroomPlaceholder = "教室 (如：理学楼 302)",
                                teacherPlaceholder = "任课教师 (可选)",
                                classroomSuggestions = existingClassrooms,
                                teacherSuggestions = existingTeachers
                            )
                        }
                    }
                }
            }
        }
    }
}
