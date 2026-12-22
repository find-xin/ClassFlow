package org.classflow.ui.timetable

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.model.Course
import org.classflow.data.model.EditingScope
import org.classflow.data.model.SectionTime
import org.classflow.data.model.TimelineItem
import org.classflow.data.local.WeekPatternRules
import org.classflow.data.model.WeekPatternType
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.parseHexColor

enum class CourseEditMode {
    FULL_COURSE,
    SINGLE_OCCURRENCE
}

/**
 * 1:1 Parity with macOS CourseEditSheet:
 * - Three-part header: 取消 | 编辑课程 | 保存
 * - Card-based editing for complete multi-schedule course updates (teachers, rooms, section ranges/custom times)
 * - Week range dropdowns + WeekMatrixPicker with quick toggles (全选, 单周, 双周, 前八周, 后八周, 清空)
 * - Optional single-occurrence rescheduling mode with compact scope radio group, weekday/sections and room overrides
 */
@Composable
fun CourseEditDialog(
    course: Course,
    totalWeeks: Int = 20,
    availableSections: List<SectionTime> = emptyList(),
    existingCourseNames: List<String> = emptyList(),
    existingTeachers: List<String> = emptyList(),
    existingClassrooms: List<String> = emptyList(),
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onSaveCourse: (Course) -> Unit,
    occurrence: TimelineItem? = null,
    initialMode: CourseEditMode = CourseEditMode.FULL_COURSE,
    onApplyMutation: ((EditingScope, Int, Int, Int, String?) -> Unit)? = null
) {
    var courseName by rememberSaveable { mutableStateOf(course.name) }
    var creditString by rememberSaveable { mutableStateOf(course.credit?.let { if (it % 1.0 == 0.0) it.toInt().toString() else it.toString() } ?: "") }
    var notes by rememberSaveable { mutableStateOf(course.notes ?: "") }
    var colorHex by rememberSaveable { mutableStateOf(course.color) }

    var editMode by rememberSaveable(occurrence?.id) {
        mutableStateOf(
            if (occurrence != null) initialMode else CourseEditMode.FULL_COURSE
        )
    }

    var mutationScope by rememberSaveable(occurrence?.id) { mutableStateOf(EditingScope.THIS_ONLY) }
    var mutationDayOfWeek by rememberSaveable(occurrence?.id) { mutableIntStateOf(occurrence?.dayOfWeek ?: 1) }
    var mutationStartSection by rememberSaveable(occurrence?.id) {
        mutableIntStateOf(maxOf(1, occurrence?.startSection ?: 1))
    }
    var mutationEndSection by rememberSaveable(occurrence?.id) {
        val start = maxOf(1, occurrence?.startSection ?: 1)
        mutableIntStateOf(maxOf(start, occurrence?.endSection ?: start))
    }
    var mutationClassroom by rememberSaveable(occurrence?.id) { mutableStateOf(occurrence?.location ?: "") }

    val schedules = rememberSaveable(saver = ScheduleDraftListSaver) {
        mutableStateListOf<ScheduleDraft>().apply {
            if (course.schedules.isEmpty()) {
                add(ScheduleDraft(customWeeks = (1..maxOf(1, totalWeeks)).toSet()))
            } else {
                course.schedules.forEach { s ->
                    val customSet = WeekPatternRules.expandedWeeks(
                        s.weekPattern, s.startWeek, s.endWeek, s.customWeeks, maxOf(1, totalWeeks)
                    )
                    add(
                        ScheduleDraft(
                            id = s.id,
                            dayOfWeek = s.dayOfWeek,
                            timeMode = if (s.customStartTime != null) "byCustomTime" else "bySection",
                            startSection = s.startSection,
                            endSection = s.endSection,
                            customStartTime = s.customStartTime ?: "08:00",
                            customEndTime = s.customEndTime ?: "09:35",
                            classroom = s.classroom ?: "",
                            teacher = s.teacher ?: "",
                            customWeeks = customSet,
                            originalPattern = s.weekPattern,
                            originalStartWeek = s.startWeek,
                            originalEndWeek = s.endWeek,
                            originalCustomWeeks = s.customWeeks
                        )
                    )
                }
            }
        }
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
    val isSingleOccurrenceMode = editMode == CourseEditMode.SINGLE_OCCURRENCE
    val canSave = if (isSingleOccurrenceMode) {
        onApplyMutation != null
    } else {
        courseName.trim().isNotBlank() &&
            schedules.isNotEmpty() &&
            schedules.all { it.customWeeks.isNotEmpty() }
    }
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
                    title = if (isSingleOccurrenceMode) "临时调课设置" else "编辑课程",
                    canSave = canSave,
                    isDark = isDark,
                    onCancel = onDismiss,
                    onSave = {
                        if (isSingleOccurrenceMode && occurrence != null) {
                            onApplyMutation?.invoke(
                                mutationScope,
                                mutationDayOfWeek,
                                mutationStartSection,
                                maxOf(mutationStartSection, mutationEndSection),
                                mutationClassroom.trim().ifEmpty { null }
                            )
                        } else {
                            val primaryTeacher = schedules.firstOrNull { it.teacher.isNotBlank() }?.teacher?.trim()?.ifEmpty { null } ?: course.teacher
                            val creditVal = creditString.trim().toDoubleOrNull()
                            val courseSchedules = schedules.map { draft ->
                                val pattern = resolveDraftWeekPattern(draft, totalWeeks)
                                val customStart = if (draft.timeMode == "byCustomTime") draft.customStartTime else null
                                val customEnd = if (draft.timeMode == "byCustomTime") draft.customEndTime else null

                                org.classflow.data.model.CourseSchedule(
                                    id = draft.id,
                                    courseId = course.id,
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

                            val updated = course.copy(
                                name = courseName.trim(),
                                teacher = primaryTeacher,
                                credit = creditVal,
                                color = colorHex,
                                notes = notes.trim().ifEmpty { null },
                                schedules = courseSchedules
                            )
                            onSaveCourse(updated)
                        }
                    }
                )

                HorizontalDivider(color = courseEditorDividerColor(isDark), thickness = 0.5.dp)

                if (occurrence != null) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 20.dp, vertical = 12.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        CourseEditModeSegmented(
                            selectedMode = editMode,
                            onModeChange = { editMode = it },
                            isDark = isDark,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }

                // Scrollable content body
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = bodyPadding, vertical = if (compact) 12.dp else 20.dp),
                    verticalArrangement = Arrangement.spacedBy(cardSpacing)
                ) {
                    if (isSingleOccurrenceMode && occurrence != null) {
                        SingleOccurrenceEditCard(
                            occurrence = occurrence,
                            isDark = isDark,
                            scope = mutationScope,
                            onScopeChange = { mutationScope = it },
                            dayOfWeek = mutationDayOfWeek,
                            onDayChange = { mutationDayOfWeek = it },
                            startSection = mutationStartSection,
                            onStartSectionChange = { newStart ->
                                mutationStartSection = newStart
                                if (mutationEndSection < newStart) mutationEndSection = newStart
                            },
                            endSection = mutationEndSection,
                            onEndSectionChange = { mutationEndSection = it },
                            classroom = mutationClassroom,
                            onClassroomChange = { mutationClassroom = it },
                            effectiveSections = effectiveSections,
                            dayNames = dayNames,
                            classroomSuggestions = existingClassrooms
                        )
                    } else {
                        // Card 1: Basic Info (Name, Credit, Notes, Color)
                        CourseEditorCard(isDark = isDark) {
                            CourseEditorInputRow(
                                label = "课程名称",
                                value = courseName,
                                onValueChange = { courseName = it },
                                placeholder = "课程名称",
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
                                placeholder = "课程备注 (选填)"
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

                        // Schedule arrangement cards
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
}

@Composable
private fun CourseEditModeSegmented(
    selectedMode: CourseEditMode,
    onModeChange: (CourseEditMode) -> Unit,
    isDark: Boolean,
    modifier: Modifier = Modifier
) {
    val trackColor = if (isDark) Color(0xFF3A3A3C) else Color(0xFFE9E9EB)
    val selectedBg = if (isDark) Color(0xFF636366) else Color.White
    Row(
        modifier = modifier
            .height(28.dp)
            .clip(RoundedCornerShape(7.dp))
            .background(trackColor)
            .padding(2.dp)
    ) {
        listOf(
            CourseEditMode.FULL_COURSE to "全课程与所有时段",
            CourseEditMode.SINGLE_OCCURRENCE to "仅临时调课本次"
        ).forEach { (mode, label) ->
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
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun SingleOccurrenceEditCard(
    occurrence: TimelineItem,
    isDark: Boolean,
    scope: EditingScope,
    onScopeChange: (EditingScope) -> Unit,
    dayOfWeek: Int,
    onDayChange: (Int) -> Unit,
    startSection: Int,
    onStartSectionChange: (Int) -> Unit,
    endSection: Int,
    onEndSectionChange: (Int) -> Unit,
    classroom: String,
    onClassroomChange: (String) -> Unit,
    effectiveSections: List<SectionTime>,
    dayNames: List<String>,
    classroomSuggestions: List<String> = emptyList()
) {
    var showDayMenu by remember(occurrence.id) { mutableStateOf(false) }
    var showStartSectionMenu by remember(occurrence.id) { mutableStateOf(false) }
    var showEndSectionMenu by remember(occurrence.id) { mutableStateOf(false) }
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant

    CourseEditorCard(isDark = isDark) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                text = "本次课时 (${occurrence.date} ${ScheduleFormLogic.sectionRangeLabel(occurrence.startSection, occurrence.endSection)})",
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.primary
            )

            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = "生效范围",
                    fontSize = 12.sp,
                    color = secondary,
                    modifier = Modifier.padding(start = 2.dp, bottom = 2.dp)
                )

                ScopeRadioOption(
                    label = "仅修改本次 (${occurrence.date})",
                    selected = scope == EditingScope.THIS_ONLY,
                    onSelect = { onScopeChange(EditingScope.THIS_ONLY) }
                )
                ScopeRadioOption(
                    label = "修改本次及后续周次",
                    selected = scope == EditingScope.THIS_AND_FUTURE,
                    onSelect = { onScopeChange(EditingScope.THIS_AND_FUTURE) }
                )
                ScopeRadioOption(
                    label = "修改整学期全部安排",
                    selected = scope == EditingScope.ALL,
                    onSelect = { onScopeChange(EditingScope.ALL) }
                )
            }

            HorizontalDivider(
                color = courseEditorDividerColor(isDark),
                thickness = 0.5.dp
            )

            // Weekday + section range
            BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                val singleRow = maxWidth >= 380.dp
                val dayPicker: @Composable (Modifier) -> Unit = { modifier ->
                    Box(modifier) {
                        CourseEditorDropdownChip(
                            text = dayNames.getOrElse(dayOfWeek - 1) { "周一" },
                            onClick = { showDayMenu = true },
                            isDark = isDark,
                            fillWidth = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                        DropdownMenu(
                            expanded = showDayMenu,
                            onDismissRequest = { showDayMenu = false }
                        ) {
                            dayNames.forEachIndexed { dIdx, dName ->
                                DropdownMenuItem(
                                    text = { Text(dName, fontSize = 13.sp) },
                                    onClick = {
                                        onDayChange(dIdx + 1)
                                        showDayMenu = false
                                    }
                                )
                            }
                        }
                    }
                }
                val startPicker: @Composable (Modifier) -> Unit = { modifier ->
                    Box(modifier) {
                        CourseEditorDropdownChip(
                            text = "第 $startSection 节",
                            onClick = { showStartSectionMenu = true },
                            isDark = isDark,
                            fillWidth = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                        DropdownMenu(
                            expanded = showStartSectionMenu,
                            onDismissRequest = { showStartSectionMenu = false }
                        ) {
                            effectiveSections.forEach { sec ->
                                DropdownMenuItem(
                                    text = { Text("第 ${sec.section} 节", fontSize = 13.sp) },
                                    onClick = {
                                        onStartSectionChange(sec.section)
                                        showStartSectionMenu = false
                                    }
                                )
                            }
                        }
                    }
                }
                val endPicker: @Composable (Modifier) -> Unit = { modifier ->
                    Box(modifier) {
                        CourseEditorDropdownChip(
                            text = "第 $endSection 节",
                            onClick = { showEndSectionMenu = true },
                            isDark = isDark,
                            fillWidth = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                        DropdownMenu(
                            expanded = showEndSectionMenu,
                            onDismissRequest = { showEndSectionMenu = false }
                        ) {
                            effectiveSections.filter { it.section >= startSection }.forEach { sec ->
                                DropdownMenuItem(
                                    text = { Text("第 ${sec.section} 节", fontSize = 13.sp) },
                                    onClick = {
                                        onEndSectionChange(sec.section)
                                        showEndSectionMenu = false
                                    }
                                )
                            }
                        }
                    }
                }

                if (singleRow) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = "调整至星期",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium,
                            color = secondary,
                            maxLines = 1
                        )
                        dayPicker(Modifier.width(132.dp))
                        startPicker(Modifier.weight(1f))
                        Text("至", fontSize = 12.sp, color = secondary)
                        endPicker(Modifier.weight(1f))
                    }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(
                                text = "调整至星期",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                color = secondary,
                                maxLines = 1,
                                modifier = Modifier.weight(1f)
                            )
                            dayPicker(Modifier.width(132.dp))
                        }
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(
                                text = "调整至节次",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                color = secondary,
                                maxLines = 1,
                                modifier = Modifier.width(72.dp)
                            )
                            startPicker(Modifier.weight(1f))
                            Text("至", fontSize = 12.sp, color = secondary)
                            endPicker(Modifier.weight(1f))
                        }
                    }
                }
            }

            HorizontalDivider(
                color = courseEditorDividerColor(isDark),
                thickness = 0.5.dp
            )

            // Adjusted classroom
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text(
                    text = "调整后教室",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = secondary,
                    maxLines = 1,
                    modifier = Modifier.width(72.dp)
                )
                ScheduleFieldCell(
                    icon = Icons.Default.LocationOn,
                    value = classroom,
                    onValueChange = onClassroomChange,
                    placeholder = "例如：新主楼 A205 (选填)",
                    isDark = isDark,
                    suggestions = classroomSuggestions,
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }
}

@Composable
private fun ScopeRadioOption(
    label: String,
    selected: Boolean,
    onSelect: () -> Unit
) {
    val primary = MaterialTheme.colorScheme.primary
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(34.dp)
            .clip(RoundedCornerShape(6.dp))
            .clickable(onClick = onSelect),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Box(
            modifier = Modifier
                .size(16.dp)
                .border(
                    width = 1.5.dp,
                    color = if (selected) primary else secondary.copy(alpha = 0.5f),
                    shape = CircleShape
                ),
            contentAlignment = Alignment.Center
        ) {
            if (selected) {
                Box(
                    modifier = Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(primary)
                )
            }
        }
        Text(
            text = label,
            fontSize = 13.5.sp,
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}
