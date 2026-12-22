package org.classflow.ui.timetable

import org.classflow.ui.components.ClassFlowDropdownMenu
import org.classflow.ui.components.ClassFlowDialogFrame
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Notes
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material.icons.outlined.LocationOn
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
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
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.local.TaskRecurrence
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.SectionTime
import org.classflow.ui.components.GoogleCalendarColorPicker
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.WeekMatrixPicker
import org.classflow.ui.components.parseHexColor
import org.classflow.ui.components.showDatePicker
import org.classflow.ui.components.showDateTimePicker
import org.classflow.ui.components.showTimePicker
import java.text.SimpleDateFormat
import java.util.*

enum class ScheduleItemMode {
    EVENT,
    TASK
}

private val scheduleEventColorPresets: List<String> = listOf(
    "#FF5A5F",
    "#5B7FB5",
    "#56A3A6",
    "#E37B75",
    "#8E7DBE",
    "#E8A87C",
    "#7BB38E",
    "#457B9D"
)

private fun slashDate(raw: String): String {
    val parts = raw.trim().split(" ")
    val datePart = parts.firstOrNull()?.replace("-", "/") ?: raw
    return if (parts.size > 1) "$datePart ${parts.drop(1).joinToString(" ")}" else datePart
}

/** Accepts HH:mm, yyyy-MM-dd HH:mm and yyyy-MM-ddTHH:mm(:ss), mirroring macOS parser tolerance. */
private fun extractEditorClock(raw: String?): String? {
    val text = raw?.trim().orEmpty()
    if (text.isEmpty()) return null
    val timePart = when {
        text.contains(' ') -> text.substringAfter(' ').trim()
        text.contains('T') -> text.substringAfter('T').trim()
        else -> text
    }.take(5)
    return ScheduleFormLogic.normalizeClock(timePart)
}

private fun extractEditorDate(raw: String?): String? {
    val text = raw?.trim().orEmpty()
    if (text.length < 10) return null
    val prefix = text.substring(0, 10).replace('/', '-')
    return runCatching { java.time.LocalDate.parse(prefix).toString() }.getOrNull()
}

/**
 * Unified Schedule & Task Creation Dialog matching macOS ScheduleItemCreateSheet:
 * - Three-part header: 取消 | [日程|待办] segmented | 添加
 * - White inset cards (rounded 14, hairline border)
 * - Compact lightweight menu pickers, rectangular segmented controls, native-like checkbox
 * - BasicTextField with placeholder (no outlined boxes)
 * - Clickable date & time fields with native DatePickerDialog / TimePickerDialog
 * - Complete macOS Calendar Recurrence & Task Parity
 */
@Composable
fun ScheduleAddDialog(
    initialDate: String = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(Date()),
    initialDayOfWeek: Int = 1,
    initialSection: Int = 1,
    maxWeeks: Int = 20,
    initialEvent: CalendarEvent? = null,
    initialTask: org.classflow.data.model.StudyTask? = null,
    initialMode: ScheduleItemMode = ScheduleItemMode.EVENT,
    isPomodoroCreateSheet: Boolean = false,
    showFocusEstimation: Boolean = true,
    availableSections: List<SectionTime> = emptyList(),
    courses: List<Course> = emptyList(),
    semesterId: String? = null,
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onSaveSchedule: (CalendarEvent) -> Unit,
    onSaveTask: ((org.classflow.data.model.StudyTask) -> Unit)? = null
) {
    val context = LocalContext.current
    val isEditing = initialEvent != null || initialTask != null
    val maxSemesterWeeks = maxOf(1, maxWeeks)
    val nowMillis = remember { System.currentTimeMillis() }
    var mode by rememberSaveable {
        mutableStateOf(
            when {
                isPomodoroCreateSheet -> ScheduleItemMode.TASK
                initialTask != null -> ScheduleItemMode.TASK
                initialEvent != null -> ScheduleItemMode.EVENT
                else -> initialMode
            }
        )
    }

    val sectionNumbers = remember(availableSections) {
        availableSections.map { it.section }.filter { it in 1..60 }.distinct().sorted()
            .ifEmpty { (1..12).toList() }
    }
    val safeInitialSection = remember(initialSection, sectionNumbers) {
        if (initialSection in sectionNumbers) initialSection
        else sectionNumbers.minByOrNull { kotlin.math.abs(it - initialSection) } ?: 1
    }
    fun nextSectionAfter(section: Int): Int =
        sectionNumbers.firstOrNull { it > section } ?: section

    // MARK: - Event States
    var eventTitle by rememberSaveable { mutableStateOf(initialEvent?.title ?: "") }
    val initialStartDateStr = extractEditorDate(initialEvent?.startDate)
        ?: extractEditorDate(initialEvent?.startTime)
        ?: initialDate
    var startDateStr by rememberSaveable { mutableStateOf(initialStartDateStr) }
    val initialEndDateStr = extractEditorDate(initialEvent?.endDate) ?: initialStartDateStr
    var endDateStr by rememberSaveable { mutableStateOf(initialEndDateStr) }
    var endDateManuallyEdited by rememberSaveable { mutableStateOf(initialEndDateStr != initialStartDateStr) }
    var isAllDay by rememberSaveable { mutableStateOf(initialEvent?.isAllDay ?: false) }
    var timeMode by rememberSaveable {
        val sectionsMode = when {
            initialEvent == null -> true
            initialEvent.timeMode == "sections" -> true
            !initialEvent.timeMode.isNullOrBlank() -> false
            else -> initialEvent.startSection != null
        }
        mutableStateOf(if (sectionsMode) "bySection" else "byTime")
    }
    val initialStart = initialEvent?.startSection?.takeIf { it in 1..60 } ?: safeInitialSection
    var startSection by rememberSaveable { mutableIntStateOf(initialStart) }
    var endSection by rememberSaveable {
        mutableIntStateOf(
            initialEvent?.endSection?.takeIf { it in 1..60 && it >= initialStart }
                ?: nextSectionAfter(initialStart)
        )
    }
    var startTimeStr by rememberSaveable {
        mutableStateOf(extractEditorClock(initialEvent?.startTime) ?: "09:00")
    }
    var endTimeStr by rememberSaveable {
        mutableStateOf(extractEditorClock(initialEvent?.endTime) ?: "10:30")
    }

    // Recurrence states (shared by event/task forms, mirroring ScheduleItemCreateSheet)
    var frequency by rememberSaveable { mutableStateOf(ScheduleFormLogic.frequencyLabel(initialEvent?.frequency)) }
    val initialCustomDays = initialEvent?.customDaysOfWeek?.takeIf { it.isNotEmpty() }
        ?: initialTask?.customDaysOfWeek?.takeIf { it.isNotEmpty() }
    val initialCustomWeeks = (initialEvent?.customWeeks?.takeIf { it.isNotEmpty() }
        ?: initialTask?.customWeeks?.takeIf { it.isNotEmpty() })
        ?.filter { it in 1..maxSemesterWeeks }
        ?.toSet()
        ?.takeIf { it.isNotEmpty() }
    val initialEndRepeatType = initialEvent?.endRepeatType ?: initialTask?.endRepeatType
    val initialEndRepeatUntil = initialEvent?.endRepeatUntil ?: initialTask?.endRepeatUntil
    val initialEndRepeatCount = initialEvent?.endRepeatCount ?: initialTask?.endRepeatCount
    var customDaysOfWeek by rememberSaveable {
        mutableStateOf(initialCustomDays?.toSet() ?: setOf(1, 2, 3, 4, 5))
    }
    var customWeeks by rememberSaveable {
        mutableStateOf(initialCustomWeeks ?: (1..maxSemesterWeeks).toSet())
    }
    var endRepeatType by rememberSaveable {
        mutableStateOf(TaskRecurrence.normalizeEndRepeatType(initialEndRepeatType ?: "never"))
    }
    var endRepeatUntil by rememberSaveable {
        mutableStateOf(initialEndRepeatUntil ?: ScheduleFormLogic.defaultEndRepeatUntil(nowMillis))
    }
    var endRepeatCount by rememberSaveable { mutableIntStateOf(initialEndRepeatCount ?: 10) }
    var excludedDates by rememberSaveable { mutableStateOf(initialEvent?.excludedDates ?: emptyList()) }

    val customAlertMinutes = initialEvent?.alertMinutes
    var alertCode by rememberSaveable {
        mutableStateOf(
            if (initialEvent == null) "15"
            else ScheduleFormLogic.alertCodeForMinutes(initialEvent.alertMinutes)
        )
    }
    var eventColor by rememberSaveable { mutableStateOf(initialEvent?.color ?: "#FF5A5F") }
    var location by rememberSaveable { mutableStateOf(initialEvent?.location ?: "") }
    var eventNotes by rememberSaveable { mutableStateOf(initialEvent?.description ?: "") }

    // MARK: - Task States (Google Tasks Parity)
    var taskTitle by rememberSaveable { mutableStateOf(initialTask?.title ?: "") }
    var selectedCourseId by rememberSaveable {
        mutableStateOf(
            initialTask?.courseId
                ?: initialTask?.courseName?.let { cName -> courses.find { it.name == cName }?.id }
        )
    }
    var taskPriority by rememberSaveable { mutableStateOf(initialTask?.priority ?: "medium") }
    var hasStartDate by rememberSaveable { mutableStateOf(initialTask?.startDate != null) }
    var taskStartDateStr by rememberSaveable {
        mutableStateOf(initialTask?.startDate?.take(10) ?: initialDate)
    }
    var hasDueDate by rememberSaveable {
        mutableStateOf(
            when {
                initialTask != null -> initialTask.dueDate != null
                isPomodoroCreateSheet -> false
                else -> true
            }
        )
    }
    var taskDueDateTimeStr by rememberSaveable {
        mutableStateOf(
            initialTask?.dueDate
                ?: if (isPomodoroCreateSheet) ScheduleFormLogic.defaultDueDateTime(nowMillis, 4)
                else ScheduleFormLogic.defaultDueDateTime(nowMillis, 0)
        )
    }
    var taskFrequency by rememberSaveable { mutableStateOf(ScheduleFormLogic.frequencyLabel(initialTask?.frequency)) }
    var targetMinutes by rememberSaveable { mutableIntStateOf((initialTask?.targetMinutes ?: 45).coerceIn(5, 480)) }
    var targetMinutesText by rememberSaveable { mutableStateOf((initialTask?.targetMinutes ?: 45).coerceIn(5, 480).toString()) }
    var taskNotes by rememberSaveable { mutableStateOf(initialTask?.notes ?: "") }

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

    val frequencies = ScheduleFormLogic.frequencyLabels
    val taskFrequencies = ScheduleFormLogic.frequencyLabels
    val alertChoices = ScheduleFormLogic.alertOptions(customAlertMinutes)
    val effectiveShowFocusEstimation = if (isPomodoroCreateSheet) true else showFocusEstimation

    val canSave = if (mode == ScheduleItemMode.EVENT) {
        ScheduleFormLogic.canSaveEvent(
            title = eventTitle,
            frequencyLabel = frequency,
            customWeeks = customWeeks,
            isAllDay = isAllDay,
            timeMode = timeMode,
            startTime = startTimeStr,
            endTime = endTimeStr
        )
    } else {
        ScheduleFormLogic.canSaveTask(
            title = taskTitle,
            frequencyLabel = taskFrequency,
            customWeeks = customWeeks
        )
    }

    // Dropdown toggles
    var showFreqMenu by remember { mutableStateOf(false) }
    var showTaskFreqMenu by remember { mutableStateOf(false) }
    var showAlertMenu by remember { mutableStateOf(false) }
    var showStartSecMenu by remember { mutableStateOf(false) }
    var showEndSecMenu by remember { mutableStateOf(false) }
    var showCourseMenu by remember { mutableStateOf(false) }

    val layout = LocalAdaptiveLayout.current
    val compact = layout.isCompact
    val desiredHeight = if (isPomodoroCreateSheet) 560.dp else 580.dp
    val bodyPadding = if (compact) 12.dp else 20.dp
    val cardSpacing = if (compact) 10.dp else 16.dp
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val onSurface = MaterialTheme.colorScheme.onSurface
    val headerTitle = when {
        isPomodoroCreateSheet -> "新建专注待办"
        initialTask != null -> "编辑待办"
        initialEvent != null -> "编辑日程"
        else -> "添加日程"
    }
    val confirmTitle = when {
        isPomodoroCreateSheet -> "创建"
        isEditing -> "保存"
        else -> "添加"
    }
    val headerCenter: (@Composable () -> Unit)? = if (isEditing || isPomodoroCreateSheet) {
        null
    } else {
        { HeaderModeSegmented(mode) { mode = it } }
    }

    ClassFlowDialogFrame(
        onDismissRequest = onDismiss,
        maxWidth = 520.dp,
        fixedHeight = desiredHeight
    ) {
                // 1. Navigation Header Bar matching macOS: [ 取消 | (日程/待办) | 添加 ]
                CourseEditorHeader(
                    title = headerTitle,
                    canSave = canSave,
                    isDark = isDark,
                    onCancel = onDismiss,
                    confirmTitle = confirmTitle,
                    centerContent = headerCenter,
                    onSave = {
                    if (mode == ScheduleItemMode.EVENT) {
                        val allDay = isAllDay
                        val resolvedStartSec: Int
                        val resolvedEndSec: Int
                        val resolvedStartT: String
                        val resolvedEndT: String
                        if (allDay) {
                            resolvedStartSec = 1
                            resolvedEndSec = maxOf(1, effectiveSections.size)
                            resolvedStartT = "00:00"
                            resolvedEndT = "23:59"
                        } else if (timeMode == "bySection") {
                            resolvedStartSec = startSection.coerceIn(1, 60)
                            resolvedEndSec = maxOf(resolvedStartSec, endSection.coerceIn(resolvedStartSec, 60))
                            resolvedStartT = effectiveSections.find { it.section == resolvedStartSec }?.startTime ?: "08:00"
                            resolvedEndT = effectiveSections.find { it.section == resolvedEndSec }?.endTime ?: "09:35"
                        } else {
                            val normStart = ScheduleFormLogic.normalizeClock(startTimeStr) ?: "09:00"
                            val normEnd = ScheduleFormLogic.normalizeClock(endTimeStr) ?: "10:30"
                            resolvedStartT = normStart
                            resolvedEndT = normEnd
                            val startMatch = effectiveSections.firstOrNull { it.endTime >= normStart }?.section ?: 1
                            val endMatch = effectiveSections.lastOrNull { it.startTime <= normEnd }?.section ?: startMatch
                            resolvedStartSec = minOf(startMatch, endMatch)
                            resolvedEndSec = maxOf(startMatch, endMatch)
                        }

                        val isRecurring = frequency != "不重复" && frequency.isNotBlank()
                        val resolvedEndDate = if (!isRecurring && allDay) {
                            ScheduleFormLogic.maxDate(startDateStr, endDateStr)
                        } else null
                        val eventFreqCode = ScheduleFormLogic.frequencyCode(frequency)
                        val alertMins = ScheduleFormLogic.resolveAlertMinutes(alertCode, customAlertMinutes)
                        val resolvedEndRepeatType = if (isRecurring) endRepeatType else "never"
                        val resolvedEndRepeatUntil = if (isRecurring && endRepeatType == "untilDate") {
                            ScheduleFormLogic.maxDate(startDateStr, endRepeatUntil)
                        } else null
                        val resolvedEndRepeatCount = if (isRecurring && endRepeatType == "count") {
                            endRepeatCount.coerceAtLeast(1)
                        } else null
                        val resolvedEndTime = "$startDateStr $resolvedEndT"

                        val baseEvent = initialEvent ?: CalendarEvent(
                            id = UUID.randomUUID().toString(),
                            semesterId = semesterId,
                            title = eventTitle.trim(),
                            startTime = "$startDateStr $resolvedStartT",
                            endTime = resolvedEndTime,
                            startDate = startDateStr,
                            endDate = resolvedEndDate,
                            isAllDay = allDay,
                            location = location.trim().ifEmpty { null },
                            description = eventNotes.trim().ifEmpty { null },
                            color = eventColor,
                            startSection = resolvedStartSec,
                            endSection = resolvedEndSec,
                            frequency = eventFreqCode,
                            intervalWeeks = initialEvent?.intervalWeeks?.coerceAtLeast(1) ?: 1,
                            customDaysOfWeek = if (frequency == "自定义每周某几天") customDaysOfWeek.toList() else emptyList(),
                            customWeeks = if (frequency == "按周次重复") customWeeks.toList() else emptyList(),
                            endRepeatType = resolvedEndRepeatType,
                            endRepeatUntil = resolvedEndRepeatUntil,
                            endRepeatCount = resolvedEndRepeatCount,
                            excludedDates = excludedDates,
                            alertMinutes = alertMins,
                            reminderConfigured = if (initialEvent != null && initialEvent.alertMinutes == alertMins) initialEvent.reminderConfigured else true,
                            isTask = false
                        )
                        val updatedEvent = baseEvent.copy(
                            title = eventTitle.trim(),
                            startTime = "$startDateStr $resolvedStartT",
                            endTime = resolvedEndTime,
                            startDate = startDateStr,
                            endDate = resolvedEndDate,
                            isAllDay = allDay,
                            timeMode = if (timeMode == "bySection") "sections" else "time",
                            location = location.trim().ifEmpty { null },
                            description = eventNotes.trim().ifEmpty { null },
                            color = eventColor,
                            startSection = resolvedStartSec,
                            endSection = resolvedEndSec,
                            frequency = eventFreqCode,
                            intervalWeeks = initialEvent?.intervalWeeks?.coerceAtLeast(1) ?: 1,
                            customDaysOfWeek = if (frequency == "自定义每周某几天") customDaysOfWeek.toList() else emptyList(),
                            customWeeks = if (frequency == "按周次重复") customWeeks.toList() else emptyList(),
                            endRepeatType = resolvedEndRepeatType,
                            endRepeatUntil = resolvedEndRepeatUntil,
                            endRepeatCount = resolvedEndRepeatCount,
                            excludedDates = excludedDates,
                            alertMinutes = alertMins,
                            reminderConfigured = if (initialEvent != null && initialEvent.alertMinutes == alertMins) initialEvent.reminderConfigured else true,
                            isTask = false
                        )
                        onSaveSchedule(updatedEvent)
                    } else {
                        val matchedCourse = courses.find { it.id == selectedCourseId }
                        val taskFreqCode = ScheduleFormLogic.frequencyCode(taskFrequency)
                        val isTaskRecurring = taskFrequency != "不重复" && taskFrequency.isNotBlank()
                        val clampedMinutes = targetMinutes.coerceIn(5, 480)
                        val startDateValue = if (hasStartDate) taskStartDateStr.trim() else null
                        val dueDateValue = if (hasDueDate) {
                            if (startDateValue != null) {
                                ScheduleFormLogic.effectiveDueDateTime(startDateValue, taskDueDateTimeStr)
                            } else {
                                taskDueDateTimeStr.trim()
                            }
                        } else null
                        val resolvedTaskEndType = if (isTaskRecurring) endRepeatType else "never"
                        val resolvedTaskEndUntil = if (isTaskRecurring && endRepeatType == "untilDate") endRepeatUntil else null
                        val resolvedTaskEndCount = if (isTaskRecurring && endRepeatType == "count") {
                            endRepeatCount.coerceAtLeast(1)
                        } else null
                        val taskDays = if (taskFrequency == "自定义每周某几天") customDaysOfWeek.toList() else emptyList()
                        val taskWeeks = if (taskFrequency == "按周次重复") customWeeks.toList() else emptyList()

                        val baseTask = initialTask ?: org.classflow.data.model.StudyTask(
                            id = UUID.randomUUID().toString(),
                            semesterId = semesterId,
                            title = taskTitle.trim(),
                            courseId = matchedCourse?.id,
                            courseName = matchedCourse?.name,
                            targetMinutes = clampedMinutes,
                            estimatedPomodoros = maxOf(1, (clampedMinutes + 24) / 25),
                            completedMinutes = 0,
                            isCompleted = false,
                            startDate = startDateValue,
                            dueDate = dueDateValue,
                            frequency = taskFreqCode,
                            customDaysOfWeek = taskDays,
                            customWeeks = taskWeeks,
                            endRepeatType = resolvedTaskEndType,
                            endRepeatUntil = resolvedTaskEndUntil,
                            endRepeatCount = resolvedTaskEndCount,
                            priority = taskPriority,
                            notes = taskNotes.trim().ifEmpty { null },
                            createdAt = System.currentTimeMillis()
                        )
                        val updatedTask = baseTask.copy(
                            title = taskTitle.trim(),
                            courseId = matchedCourse?.id,
                            courseName = matchedCourse?.name,
                            targetMinutes = clampedMinutes,
                            estimatedPomodoros = maxOf(1, (clampedMinutes + 24) / 25),
                            startDate = startDateValue,
                            dueDate = dueDateValue,
                            frequency = taskFreqCode,
                            customDaysOfWeek = taskDays,
                            customWeeks = taskWeeks,
                            endRepeatType = resolvedTaskEndType,
                            endRepeatUntil = resolvedTaskEndUntil,
                            endRepeatCount = resolvedTaskEndCount,
                            priority = taskPriority,
                            notes = taskNotes.trim().ifEmpty { null },
                            createdAt = baseTask.createdAt ?: System.currentTimeMillis()
                        )
                        if (onSaveTask != null) {
                            onSaveTask(updatedTask)
                        } else {
                            val taskEvent = CalendarEvent(
                                semesterId = semesterId,
                                title = taskTitle.trim(),
                                startTime = dueDateValue ?: "$initialDate 09:00",
                                endTime = dueDateValue ?: "$initialDate 10:00",
                                startDate = startDateValue ?: (dueDateValue?.substringBefore(" ") ?: initialDate),
                                endDate = dueDateValue?.substringBefore(" "),
                                isAllDay = false,
                                color = "#3F51B5",
                                isTask = true,
                                isCompleted = false,
                                courseId = matchedCourse?.id,
                                courseName = matchedCourse?.name,
                                priority = taskPriority,
                                dueDate = dueDateValue,
                                frequency = taskFreqCode,
                                customDaysOfWeek = taskDays,
                                customWeeks = taskWeeks,
                                endRepeatType = resolvedTaskEndType,
                                endRepeatUntil = resolvedTaskEndUntil,
                                endRepeatCount = resolvedTaskEndCount,
                                targetMinutes = clampedMinutes,
                                description = taskNotes.trim().ifEmpty { null }
                            )
                            onSaveSchedule(taskEvent)
                        }
                    }
                    }
                )

                // 2. Scrollable Body
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = true)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = bodyPadding, vertical = if (compact) 10.dp else 20.dp),
                    verticalArrangement = Arrangement.spacedBy(cardSpacing)
                ) {
                    if (mode == ScheduleItemMode.EVENT) {
                        // ==================== EVENT MODE ====================
                        val startSectionPicker: @Composable (Modifier) -> Unit = { modifier ->
                            val startSecTime = effectiveSections.find { it.section == startSection }?.startTime
                            Box(modifier) {
                                SheetControlBox(
                                    modifier = Modifier.fillMaxWidth(),
                                    onClick = { showStartSecMenu = true }
                                ) {
                                    Text(
                                        text = "第 $startSection 节" + if (startSecTime == null) "" else " ($startSecTime)",
                                        fontSize = 12.5.sp,
                                        color = onSurface,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f)
                                    )
                                    Icon(
                                        imageVector = Icons.Default.UnfoldMore,
                                        contentDescription = null,
                                        tint = secondary,
                                        modifier = Modifier.size(15.dp)
                                    )
                                }
                                ClassFlowDropdownMenu(
                                    expanded = showStartSecMenu,
                                    onDismissRequest = { showStartSecMenu = false }
                                ) {
                                    effectiveSections.forEach { sec ->
                                        DropdownMenuItem(
                                            text = { Text("第 ${sec.section} 节 (${sec.startTime})", fontSize = 13.sp) },
                                            onClick = {
                                                startSection = sec.section
                                                if (endSection < sec.section) endSection = sec.section
                                                showStartSecMenu = false
                                            }
                                        )
                                    }
                                }
                            }
                        }
                        val endSectionPicker: @Composable (Modifier) -> Unit = { modifier ->
                            val endSecTime = effectiveSections.find { it.section == endSection }?.endTime
                            Box(modifier) {
                                SheetControlBox(
                                    modifier = Modifier.fillMaxWidth(),
                                    onClick = { showEndSecMenu = true }
                                ) {
                                    Text(
                                        text = "第 $endSection 节" + if (endSecTime == null) "" else " ($endSecTime)",
                                        fontSize = 12.5.sp,
                                        color = onSurface,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f)
                                    )
                                    Icon(
                                        imageVector = Icons.Default.UnfoldMore,
                                        contentDescription = null,
                                        tint = secondary,
                                        modifier = Modifier.size(15.dp)
                                    )
                                }
                                ClassFlowDropdownMenu(
                                    expanded = showEndSecMenu,
                                    onDismissRequest = { showEndSecMenu = false }
                                ) {
                                    effectiveSections.filter { it.section >= startSection }.forEach { sec ->
                                        DropdownMenuItem(
                                            text = { Text("第 ${sec.section} 节 (${sec.endTime})", fontSize = 13.sp) },
                                            onClick = {
                                                endSection = sec.section
                                                showEndSecMenu = false
                                            }
                                        )
                                    }
                                }
                            }
                        }

                        // Card 1: Title and Color
                        SheetCard {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 10.dp else 14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                BasicTextField(
                                    value = eventTitle,
                                    onValueChange = { eventTitle = it },
                                    singleLine = true,
                                    textStyle = TextStyle(
                                        fontSize = if (LocalAdaptiveLayout.current.isCompact) 14.sp else 15.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = onSurface
                                    ),
                                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                    decorationBox = { innerTextField ->
                                        if (eventTitle.isEmpty()) {
                                            Text(
                                                text = "日程标题 (如：学院例会 / 期中考试)",
                                                fontSize = 15.sp,
                                                color = MaterialTheme.colorScheme.outline,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                        innerTextField()
                                    },
                                    modifier = Modifier.weight(1f)
                                )

                                Box(
                                    modifier = Modifier
                                        .size(18.dp)
                                        .clip(CircleShape)
                                        .background(parseHexColor(eventColor))
                                )
                            }

                            SheetDivider()

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = "标记颜色",
                                    fontSize = 12.sp,
                                    color = secondary
                                )
                                GoogleCalendarColorPicker(
                                    selectedHex = eventColor,
                                    onColorSelected = { eventColor = it },
                                    presets = scheduleEventColorPresets,
                                    swatchSize = 22.dp,
                                    alignEnd = true,
                                    modifier = Modifier.weight(1f)
                                )
                            }
                        }

                        // Card 2: Date / All-day / Time Mode / Sections
                        SheetCard {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = if (frequency == "不重复") "日期" else "起始日期",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = onSurface
                                )
                                SheetControlBox(
                                    onClick = {
                                        showDatePicker(context, startDateStr) { picked ->
                                            startDateStr = picked
                                            if (!endDateManuallyEdited || endDateStr < picked) {
                                                endDateStr = picked
                                            }
                                        }
                                    }
                                ) {
                                    Text(
                                        text = slashDate(startDateStr),
                                        fontSize = 12.5.sp,
                                        fontFamily = FontFamily.Monospace,
                                        fontWeight = FontWeight.Medium,
                                        color = onSurface
                                    )
                                    Icon(
                                        imageVector = Icons.Default.UnfoldMore,
                                        contentDescription = null,
                                        tint = secondary,
                                        modifier = Modifier.size(15.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.weight(1f))
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .clickable { isAllDay = !isAllDay }
                                        .padding(vertical = 4.dp)
                                ) {
                                    SheetCheckbox(
                                        checked = isAllDay,
                                        onCheckedChange = { isAllDay = it }
                                    )
                                    Text(
                                        text = "全天日程",
                                        fontSize = 13.sp,
                                        color = onSurface
                                    )
                                }
                            }

                            if (frequency == "不重复" && isAllDay) {
                                SheetDivider()
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Text(
                                        text = "结束日期",
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = onSurface
                                    )
                                    SheetControlBox(
                                        onClick = {
                                            showDatePicker(context, endDateStr) { picked ->
                                                endDateStr = if (picked < startDateStr) startDateStr else picked
                                                endDateManuallyEdited = true
                                            }
                                        }
                                    ) {
                                        Text(
                                            text = slashDate(endDateStr),
                                            fontSize = 12.5.sp,
                                            fontFamily = FontFamily.Monospace,
                                            fontWeight = FontWeight.Medium,
                                            color = onSurface
                                        )
                                        Icon(
                                            imageVector = Icons.Default.UnfoldMore,
                                            contentDescription = null,
                                            tint = secondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }
                                    Spacer(modifier = Modifier.weight(1f))
                                }
                            }

                            if (!isAllDay) {
                                SheetDivider()

                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Text(
                                        text = "时间模式",
                                        fontSize = 13.sp,
                                        color = secondary
                                    )
                                    Spacer(modifier = Modifier.weight(1f))
                                    SheetSegmentedCapsule(
                                        options = listOf("bySection" to "按作息节次", "byTime" to "按具体时间"),
                                        selected = timeMode,
                                        onSelect = { timeMode = it },
                                        modifier = Modifier.width(if (compact) 150.dp else 170.dp),
                                        compact = true,
                                        equalWidth = true
                                    )
                                }

                                SheetDivider()

                                if (timeMode == "bySection") {
                                    BoxWithConstraints(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp)
                                    ) {
                                        if (maxWidth >= 340.dp) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                                            ) {
                                                Text(
                                                    text = "节次范围",
                                                    fontSize = 13.sp,
                                                    color = onSurface
                                                )
                                                startSectionPicker(Modifier.weight(1f))
                                                Text("至", fontSize = 12.sp, color = secondary)
                                                endSectionPicker(Modifier.weight(1f))
                                            }
                                        } else {
                                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                                Text(
                                                    text = "节次范围",
                                                    fontSize = 13.sp,
                                                    color = onSurface
                                                )
                                                Row(
                                                    modifier = Modifier.fillMaxWidth(),
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    startSectionPicker(Modifier.weight(1f))
                                                    Text("至", fontSize = 12.sp, color = secondary)
                                                    endSectionPicker(Modifier.weight(1f))
                                                }
                                            }
                                        }
                                    }
                                } else {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Text(
                                            text = "单次起止时间",
                                            fontSize = 13.sp,
                                            color = onSurface
                                        )
                                        Spacer(modifier = Modifier.weight(1f))

                                        SheetControlBox(
                                            modifier = Modifier.width(72.dp),
                                            contentPadding = PaddingValues(horizontal = 4.dp, vertical = 4.dp),
                                            onClick = {
                                                showTimePicker(context, startTimeStr) { picked ->
                                                    startTimeStr = picked
                                                }
                                            }
                                        ) {
                                            Text(
                                                text = startTimeStr,
                                                fontSize = 12.5.sp,
                                                fontFamily = FontFamily.Monospace,
                                                fontWeight = FontWeight.Medium,
                                                color = onSurface,
                                                textAlign = TextAlign.Center,
                                                modifier = Modifier.weight(1f)
                                            )
                                        }

                                        Text("至", fontSize = 12.sp, color = secondary)

                                        SheetControlBox(
                                            modifier = Modifier.width(72.dp),
                                            contentPadding = PaddingValues(horizontal = 4.dp, vertical = 4.dp),
                                            onClick = {
                                                showTimePicker(context, endTimeStr) { picked ->
                                                    endTimeStr = picked
                                                }
                                            }
                                        ) {
                                            Text(
                                                text = endTimeStr,
                                                fontSize = 12.5.sp,
                                                fontFamily = FontFamily.Monospace,
                                                fontWeight = FontWeight.Medium,
                                                color = onSurface,
                                                textAlign = TextAlign.Center,
                                                modifier = Modifier.weight(1f)
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        // Card 3: Recurrence & Reminder
                        SheetCard {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = "重复频次",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = onSurface
                                )
                                Box(modifier = Modifier.weight(1f)) {
                                    SheetControlBox(
                                        modifier = Modifier.fillMaxWidth(),
                                        onClick = { showFreqMenu = true }
                                    ) {
                                        Text(
                                            text = frequency,
                                            fontSize = 13.sp,
                                            color = onSurface,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f)
                                        )
                                        Icon(
                                            imageVector = Icons.Default.UnfoldMore,
                                            contentDescription = null,
                                            tint = secondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }
                                    ClassFlowDropdownMenu(
                                        expanded = showFreqMenu,
                                        onDismissRequest = { showFreqMenu = false }
                                    ) {
                                        frequencies.forEach { f ->
                                            DropdownMenuItem(
                                                text = { Text(f, fontSize = 13.sp) },
                                                onClick = {
                                                    frequency = f
                                                    showFreqMenu = false
                                                }
                                            )
                                        }
                                    }
                                }
                            }

                            if (frequency == "自定义每周某几天") {
                                SheetDivider()
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 8.dp else 12.dp),
                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Text("生效星期", fontSize = 11.sp, color = secondary)
                                    SheetWeekdayToggleRow(
                                        selected = customDaysOfWeek,
                                        onSelectedChange = { customDaysOfWeek = it }
                                    )
                                }
                            } else if (frequency == "按周次重复") {
                                SheetDivider()
                                SheetCustomWeeksBlock(
                                    selectedWeeks = customWeeks,
                                    onWeeksChange = { customWeeks = it },
                                    maxWeeks = maxWeeks,
                                    accentColor = parseHexColor(eventColor),
                                    isDark = isDark
                                )
                            }

                            if (frequency != "不重复") {
                                SheetDivider()
                                SheetEndRepeatControls(
                                    endRepeatType = endRepeatType,
                                    onEndRepeatTypeChange = { endRepeatType = it },
                                    endRepeatUntil = endRepeatUntil,
                                    onEndRepeatUntilChange = { endRepeatUntil = it },
                                    endRepeatCount = endRepeatCount,
                                    onEndRepeatCountChange = { endRepeatCount = it }
                                )
                            }

                            if (initialEvent != null && excludedDates.isNotEmpty()) {
                                SheetDivider()

                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = "已单独跳过 ${excludedDates.size} 个日期",
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = onSurface
                                        )
                                        val preview = excludedDates.take(3).joinToString("、")
                                        val suffix = if (excludedDates.size > 3) " 等" else ""
                                        Text(
                                            text = preview + suffix,
                                            fontSize = 11.sp,
                                            color = secondary,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                    SheetControlBox(onClick = { excludedDates = emptyList() }) {
                                        Text(
                                            text = "恢复全部",
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = MaterialTheme.colorScheme.primary
                                        )
                                    }
                                }
                            }

                            SheetDivider()

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = "提醒通知",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = onSurface
                                )
                                Box(modifier = Modifier.weight(1f)) {
                                    SheetControlBox(
                                        modifier = Modifier.fillMaxWidth(),
                                        onClick = { showAlertMenu = true }
                                    ) {
                                        Text(
                                            text = alertChoices.firstOrNull { it.code == alertCode }?.label ?: "无提醒",
                                            fontSize = 13.sp,
                                            color = onSurface,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f)
                                        )
                                        Icon(
                                            imageVector = Icons.Default.UnfoldMore,
                                            contentDescription = null,
                                            tint = secondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }
                                    ClassFlowDropdownMenu(
                                        expanded = showAlertMenu,
                                        onDismissRequest = { showAlertMenu = false }
                                    ) {
                                        alertChoices.forEach { opt ->
                                            DropdownMenuItem(
                                                text = { Text(opt.label, fontSize = 13.sp) },
                                                onClick = {
                                                    alertCode = opt.code
                                                    showAlertMenu = false
                                                }
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        // Card 4: Location & Notes
                        SheetCard {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Outlined.LocationOn,
                                    contentDescription = null,
                                    tint = secondary,
                                    modifier = Modifier.size(14.dp)
                                )
                                BasicTextField(
                                    value = location,
                                    onValueChange = { location = it },
                                    singleLine = true,
                                    textStyle = TextStyle(fontSize = 13.sp, color = onSurface),
                                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                    decorationBox = { inner ->
                                        if (location.isEmpty()) {
                                            Text(
                                                text = "地点 / 线上会议房间号 (选填)",
                                                fontSize = 13.sp,
                                                color = MaterialTheme.colorScheme.outline,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                        inner()
                                    },
                                    modifier = Modifier.weight(1f)
                                )
                            }

                            SheetDivider()

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.Top,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.AutoMirrored.Outlined.Notes,
                                    contentDescription = null,
                                    tint = secondary,
                                    modifier = Modifier
                                        .padding(top = 2.dp)
                                        .size(14.dp)
                                )
                                BasicTextField(
                                    value = eventNotes,
                                    onValueChange = { eventNotes = it },
                                    singleLine = false,
                                    minLines = 3,
                                    maxLines = 8,
                                    textStyle = TextStyle(fontSize = 13.sp, color = onSurface),
                                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                    decorationBox = { inner ->
                                        if (eventNotes.isEmpty()) {
                                            Text(
                                                text = "备注说明 (选填)",
                                                fontSize = 13.sp,
                                                color = MaterialTheme.colorScheme.outline
                                            )
                                        }
                                        inner()
                                    },
                                    modifier = Modifier.weight(1f)
                                )
                            }
                        }
                    } else {
                        // ==================== TASK MODE ====================
                        // Card 1: Task Name
                        SheetCard {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 10.dp else 14.dp)
                            ) {
                                BasicTextField(
                                    value = taskTitle,
                                    onValueChange = { taskTitle = it },
                                    singleLine = true,
                                    textStyle = TextStyle(
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = onSurface
                                    ),
                                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                    decorationBox = { innerTextField ->
                                        if (taskTitle.isEmpty()) {
                                            Text(
                                                text = "待办事项名称 (如：完成编译原理大作业)",
                                                fontSize = if (LocalAdaptiveLayout.current.isCompact) 14.sp else 15.sp,
                                                color = MaterialTheme.colorScheme.outline,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                        innerTextField()
                                    },
                                    modifier = Modifier.fillMaxWidth()
                                )
                            }
                        }

                        // Card 2: Course Linkage, Priority, Dates & Recurrence
                        SheetCard {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = "关联课程",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = onSurface
                                )
                                Box(modifier = Modifier.weight(1f)) {
                                    SheetControlBox(
                                        modifier = Modifier.fillMaxWidth(),
                                        onClick = { showCourseMenu = true }
                                    ) {
                                        val selCourse = courses.find { it.id == selectedCourseId }
                                        selCourse?.let { c ->
                                            Box(
                                                modifier = Modifier
                                                    .size(8.dp)
                                                    .clip(CircleShape)
                                                    .background(parseHexColor(c.color))
                                            )
                                        }
                                        Text(
                                            text = selCourse?.name ?: "无关联课程",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = if (selCourse != null) onSurface else secondary,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f)
                                        )
                                        Icon(
                                            imageVector = Icons.Default.UnfoldMore,
                                            contentDescription = null,
                                            tint = secondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }

                                    ClassFlowDropdownMenu(
                                        expanded = showCourseMenu,
                                        onDismissRequest = { showCourseMenu = false }
                                    ) {
                                        DropdownMenuItem(
                                            text = { Text("无关联课程", fontSize = 13.sp) },
                                            onClick = {
                                                selectedCourseId = null
                                                showCourseMenu = false
                                            }
                                        )
                                        courses.forEach { c ->
                                            DropdownMenuItem(
                                                text = {
                                                    Row(
                                                        verticalAlignment = Alignment.CenterVertically,
                                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                                    ) {
                                                        Box(
                                                            modifier = Modifier
                                                                .size(8.dp)
                                                                .clip(CircleShape)
                                                                .background(parseHexColor(c.color))
                                                        )
                                                        Text(c.name, fontSize = 13.sp)
                                                    }
                                                },
                                                onClick = {
                                                    selectedCourseId = c.id
                                                    showCourseMenu = false
                                                }
                                            )
                                        }
                                    }
                                }
                            }

                            SheetDivider()

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = "优先级",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = onSurface
                                )
                                Spacer(modifier = Modifier.weight(1f))
                                SheetSegmentedCapsule(
                                    options = listOf(
                                        "high" to "重要且紧急",
                                        "medium" to "日常重要",
                                        "low" to "普通备忘"
                                    ),
                                    selected = taskPriority,
                                    onSelect = { taskPriority = it },
                                    modifier = Modifier.width(if (compact) 196.dp else 220.dp),
                                    compact = true,
                                    equalWidth = true
                                )
                            }

                            SheetDivider()

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Row(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .clickable { hasStartDate = !hasStartDate }
                                        .padding(vertical = 3.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    SheetCheckbox(
                                        checked = hasStartDate,
                                        onCheckedChange = { hasStartDate = it }
                                    )
                                    Text(
                                        text = "设置开始日期",
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = onSurface
                                    )
                                }
                                Spacer(modifier = Modifier.weight(1f))
                                if (hasStartDate) {
                                    SheetControlBox(
                                        onClick = {
                                            showDatePicker(context, taskStartDateStr) { picked ->
                                                taskStartDateStr = picked
                                            }
                                        }
                                    ) {
                                        Text(
                                            text = slashDate(taskStartDateStr),
                                            fontSize = 12.5.sp,
                                            fontFamily = FontFamily.Monospace,
                                            fontWeight = FontWeight.Medium,
                                            color = onSurface
                                        )
                                        Icon(
                                            imageVector = Icons.Default.UnfoldMore,
                                            contentDescription = null,
                                            tint = secondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }
                                }
                            }

                            SheetDivider()

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Row(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .clickable { hasDueDate = !hasDueDate }
                                        .padding(vertical = 3.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    SheetCheckbox(
                                        checked = hasDueDate,
                                        onCheckedChange = { hasDueDate = it }
                                    )
                                    Text(
                                        text = "设置截止时间",
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = onSurface
                                    )
                                }
                                Spacer(modifier = Modifier.weight(1f))
                                if (hasDueDate) {
                                    SheetControlBox(
                                        onClick = {
                                            showDateTimePicker(context, taskDueDateTimeStr) { picked ->
                                                taskDueDateTimeStr = picked
                                            }
                                        }
                                    ) {
                                        Text(
                                            text = slashDate(taskDueDateTimeStr),
                                            fontSize = 12.5.sp,
                                            fontFamily = FontFamily.Monospace,
                                            fontWeight = FontWeight.Medium,
                                            color = onSurface
                                        )
                                        Icon(
                                            imageVector = Icons.Default.UnfoldMore,
                                            contentDescription = null,
                                            tint = secondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }
                                }
                            }

                            SheetDivider()

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 6.dp else 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = "重复频次",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = onSurface
                                )
                                Box(modifier = Modifier.weight(1f)) {
                                    SheetControlBox(
                                        modifier = Modifier.fillMaxWidth(),
                                        onClick = { showTaskFreqMenu = true }
                                    ) {
                                        Text(
                                            text = taskFrequency,
                                            fontSize = 13.sp,
                                            color = onSurface,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f)
                                        )
                                        Icon(
                                            imageVector = Icons.Default.UnfoldMore,
                                            contentDescription = null,
                                            tint = secondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }

                                    ClassFlowDropdownMenu(
                                        expanded = showTaskFreqMenu,
                                        onDismissRequest = { showTaskFreqMenu = false }
                                    ) {
                                        taskFrequencies.forEach { freq ->
                                            DropdownMenuItem(
                                                text = { Text(freq, fontSize = 13.sp) },
                                                onClick = {
                                                    taskFrequency = freq
                                                    showTaskFreqMenu = false
                                                }
                                            )
                                        }
                                    }
                                }
                            }

                            if (taskFrequency == "自定义每周某几天") {
                                SheetDivider()
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 8.dp else 12.dp),
                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Text("生效星期", fontSize = 11.sp, color = secondary)
                                    SheetWeekdayToggleRow(
                                        selected = customDaysOfWeek,
                                        onSelectedChange = { customDaysOfWeek = it }
                                    )
                                }
                            } else if (taskFrequency == "按周次重复") {
                                SheetDivider()
                                SheetCustomWeeksBlock(
                                    selectedWeeks = customWeeks,
                                    onWeeksChange = { customWeeks = it },
                                    maxWeeks = maxWeeks,
                                    accentColor = MaterialTheme.colorScheme.primary,
                                    isDark = isDark
                                )
                            }

                            if (taskFrequency != "不重复") {
                                SheetDivider()
                                SheetEndRepeatControls(
                                    endRepeatType = endRepeatType,
                                    onEndRepeatTypeChange = { endRepeatType = it },
                                    endRepeatUntil = endRepeatUntil,
                                    onEndRepeatUntilChange = { endRepeatUntil = it },
                                    endRepeatCount = endRepeatCount,
                                    onEndRepeatCountChange = { endRepeatCount = it }
                                )
                            }
                        }

                        // Card 3: Target Focus Duration
                        if (effectiveShowFocusEstimation) {
                            SheetCard {
                                val presetMinutes = listOf(15, 30, 45, 60, 90, 120)
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 10.dp else 14.dp),
                                    verticalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            text = "预计专注时长",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = onSurface
                                        )
                                        Spacer(modifier = Modifier.weight(1f))
                                        BasicTextField(
                                            value = targetMinutesText,
                                            onValueChange = { raw ->
                                                val filtered = raw.filter { ch -> ch.isDigit() }.take(3)
                                                targetMinutesText = filtered
                                                filtered.toIntOrNull()?.let { parsed ->
                                                    targetMinutes = parsed.coerceIn(5, 480)
                                                }
                                            },
                                            singleLine = true,
                                            textStyle = TextStyle(
                                                fontSize = 12.sp,
                                                fontFamily = FontFamily.Monospace,
                                                fontWeight = FontWeight.SemiBold,
                                                color = onSurface,
                                                textAlign = TextAlign.Center
                                            ),
                                            cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                            modifier = Modifier
                                                .width(52.dp)
                                                .height(26.dp)
                                                .clip(RoundedCornerShape(6.dp))
                                                .background(
                                                    if (sheetIsDarkSurface()) Color(0xFF2C2C2E) else Color.White,
                                                    RoundedCornerShape(6.dp)
                                                )
                                                .border(
                                                    0.6.dp,
                                                    if (sheetIsDarkSurface()) Color.White.copy(alpha = 0.14f) else Color(0xFFD1D1D6),
                                                    RoundedCornerShape(6.dp)
                                                ),
                                            decorationBox = { innerTextField ->
                                                Box(
                                                    contentAlignment = Alignment.Center,
                                                    modifier = Modifier.fillMaxSize()
                                                ) {
                                                    innerTextField()
                                                }
                                            }
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text("分钟", fontSize = 12.5.sp, color = secondary)
                                        Spacer(modifier = Modifier.width(6.dp))
                                        SheetVerticalStepper(
                                            canIncrement = targetMinutes < 480,
                                            canDecrement = targetMinutes > 5,
                                            onIncrement = {
                                                val next = (targetMinutes + 15).coerceIn(5, 480)
                                                targetMinutes = next
                                                targetMinutesText = next.toString()
                                            },
                                            onDecrement = {
                                                val next = (targetMinutes - 15).coerceIn(5, 480)
                                                targetMinutes = next
                                                targetMinutesText = next.toString()
                                            }
                                        )
                                    }

                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .horizontalScroll(rememberScrollState()),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        presetMinutes.forEach { mins ->
                                            val isSel = (targetMinutes == mins)
                                            Box(
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(50))
                                                    .background(
                                                        if (isSel) MaterialTheme.colorScheme.primary
                                                        else onSurface.copy(alpha = 0.06f)
                                                    )
                                                    .clickable {
                                                        targetMinutes = mins
                                                        targetMinutesText = mins.toString()
                                                    }
                                                    .padding(horizontal = 10.dp, vertical = 4.dp),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Text(
                                                    text = "${mins}m",
                                                    fontSize = 11.5.sp,
                                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                                    color = if (isSel) MaterialTheme.colorScheme.onPrimary else onSurface
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Card 4: Task Notes
                        SheetCard {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 10.dp else 14.dp),
                                verticalAlignment = Alignment.Top,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.AutoMirrored.Outlined.Notes,
                                    contentDescription = null,
                                    tint = secondary,
                                    modifier = Modifier
                                        .padding(top = 2.dp)
                                        .size(14.dp)
                                )
                                BasicTextField(
                                    value = taskNotes,
                                    onValueChange = { taskNotes = it },
                                    singleLine = false,
                                    minLines = 3,
                                    maxLines = 8,
                                    textStyle = TextStyle(fontSize = 13.sp, color = onSurface),
                                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                    decorationBox = { inner ->
                                        if (taskNotes.isEmpty()) {
                                            Text(
                                                text = "待办详情与备忘说明 (选填)",
                                                fontSize = 13.sp,
                                                color = MaterialTheme.colorScheme.outline
                                            )
                                        }
                                        inner()
                                    },
                                    modifier = Modifier.weight(1f)
                                )
                            }
                        }
                    }
                }
    }
}

@Composable
private fun HeaderModeSegmented(
    mode: ScheduleItemMode,
    onModeChange: (ScheduleItemMode) -> Unit
) {
    val dark = sheetIsDarkSurface()
    SheetSegmentedCapsule(
        options = listOf(ScheduleItemMode.EVENT to "日程", ScheduleItemMode.TASK to "待办"),
        selected = mode,
        onSelect = onModeChange,
        modifier = Modifier.width(140.dp),
        compact = true,
        equalWidth = true,
        trackColorOverride = if (dark) Color(0xFF3A3A3C) else Color(0xFFF2F2F2),
        selectedBgOverride = if (dark) Color(0xFF636366) else Color(0xFFB2B2B2),
        selectedTextOverride = Color.White
    )
}

@Composable
private fun sheetIsDarkSurface(): Boolean =
    MaterialTheme.colorScheme.surface.luminance() < 0.5f

@Composable
private fun SheetCard(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.surface,
        border = BorderStroke(
            0.6.dp,
            MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.7f)
        ),
        modifier = modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.fillMaxWidth(), content = content)
    }
}

@Composable
private fun SheetDivider() {
    HorizontalDivider(
        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
        thickness = 0.5.dp
    )
}

@Composable
private fun SheetCheckbox(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier
) {
    val dark = sheetIsDarkSurface()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    val primary = MaterialTheme.colorScheme.primary
    val shape = RoundedCornerShape(4.dp)
    val fill = if (dark) {
        if (checked) primary else Color.Transparent
    } else {
        if (checked) Color.White else Color.Transparent
    }
    val borderColor = when {
        dark && checked -> primary
        dark -> MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f)
        else -> Color(0xFFC7C7CC)
    }
    val checkTint = if (dark) MaterialTheme.colorScheme.onPrimary else Color(0xFF1C1C1E)
    Box(
        modifier = modifier
            .size(if (phoneCompact) 20.dp else 16.dp)
            .clip(shape)
            .background(fill)
            .border(width = 1.dp, color = borderColor, shape = shape)
            .clickable { onCheckedChange(!checked) },
        contentAlignment = Alignment.Center
    ) {
        if (checked) {
            Icon(
                imageVector = Icons.Default.Check,
                contentDescription = null,
                tint = checkTint,
                modifier = Modifier.size(if (phoneCompact) 13.dp else 12.dp)
            )
        }
    }
}

@Composable
private fun SheetControlBox(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    contentPadding: PaddingValues = PaddingValues(horizontal = 8.dp, vertical = 5.dp),
    content: @Composable RowScope.() -> Unit
) {
    val shape = RoundedCornerShape(7.dp)
    val dark = sheetIsDarkSurface()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    val fill = if (dark) Color(0xFF2C2C2E) else Color.White
    val borderColor = if (dark) Color.White.copy(alpha = 0.14f) else Color(0xFFE2E2E6)
    Row(
        modifier = modifier
            .clip(shape)
            .background(fill, shape)
            .border(0.6.dp, borderColor, shape)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .heightIn(min = if (phoneCompact) 34.dp else 28.dp)
            .padding(contentPadding),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        content = content
    )
}

@Composable
private fun SheetVerticalStepper(
    canIncrement: Boolean,
    canDecrement: Boolean,
    onIncrement: () -> Unit,
    onDecrement: () -> Unit
) {
    val dark = sheetIsDarkSurface()
    val shape = RoundedCornerShape(6.dp)
    val fill = if (dark) Color(0xFF2C2C2E) else Color.White
    val borderColor = if (dark) Color.White.copy(alpha = 0.14f) else Color(0xFFE2E2E6)
    val iconColor = MaterialTheme.colorScheme.onSurface
    val disabledColor = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.35f)
    Column(
        modifier = Modifier
            .width(22.dp)
            .height(28.dp)
            .clip(shape)
            .background(fill, shape)
            .border(0.6.dp, borderColor, shape)
    ) {
        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .clickable(enabled = canIncrement) { onIncrement() },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Default.KeyboardArrowUp,
                contentDescription = "增加",
                tint = if (canIncrement) iconColor else disabledColor,
                modifier = Modifier.size(14.dp)
            )
        }
        HorizontalDivider(color = borderColor, thickness = 0.5.dp)
        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .clickable(enabled = canDecrement) { onDecrement() },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Default.KeyboardArrowDown,
                contentDescription = "减少",
                tint = if (canDecrement) iconColor else disabledColor,
                modifier = Modifier.size(14.dp)
            )
        }
    }
}

@Composable
private fun <T> SheetSegmentedCapsule(
    options: List<Pair<T, String>>,
    selected: T,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    compact: Boolean = false,
    equalWidth: Boolean = false,
    trackColorOverride: Color? = null,
    selectedBgOverride: Color? = null,
    selectedTextOverride: Color? = null
) {
    val dark = sheetIsDarkSurface()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    val trackColor = trackColorOverride ?: if (dark) Color(0xFF3A3A3C) else Color(0xFFE9E9EB)
    val selectedBg = selectedBgOverride ?: if (dark) Color(0xFF636366) else Color.White
    Row(
        modifier = modifier
            .height(if (phoneCompact) 34.dp else if (compact) 28.dp else 30.dp)
            .clip(RoundedCornerShape(if (phoneCompact) 8.dp else 7.dp))
            .background(trackColor)
            .padding(2.dp)
    ) {
        options.forEach { (value, label) ->
            val isSelected = (value == selected)
            Box(
                modifier = Modifier
                    .then(if (equalWidth) Modifier.weight(1f) else Modifier)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(if (phoneCompact) 7.dp else 5.dp))
                    .background(if (isSelected) selectedBg else Color.Transparent)
                    .clickable { onSelect(value) }
                    .padding(
                        horizontal = if (equalWidth) {
                            if (phoneCompact) 0.dp else 2.dp
                        } else if (compact) {
                            9.dp
                        } else {
                            12.dp
                        }
                    ),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = label,
                    fontSize = if (phoneCompact) 12.sp else if (compact) 12.sp else 12.5.sp,
                    fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (isSelected) {
                        selectedTextOverride ?: MaterialTheme.colorScheme.onSurface
                    } else {
                        MaterialTheme.colorScheme.onSurfaceVariant
                    },
                    maxLines = 1,
                    softWrap = false
                )
            }
        }
    }
}

@Composable
private fun SheetWeekdayToggleRow(
    selected: Set<Int>,
    onSelectedChange: (Set<Int>) -> Unit
) {
    val weekDays = listOf(
        7 to "日", 1 to "一", 2 to "二", 3 to "三",
        4 to "四", 5 to "五", 6 to "六"
    )
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    val primary = MaterialTheme.colorScheme.primary
    val onSurface = MaterialTheme.colorScheme.onSurface
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(if (phoneCompact) 3.dp else 4.dp)
    ) {
        weekDays.forEach { (dVal, dName) ->
            val isSel = selected.contains(dVal)
            Box(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = if (phoneCompact) 36.dp else 0.dp)
                    .clip(RoundedCornerShape(if (phoneCompact) 8.dp else 6.dp))
                    .background(if (isSel) primary else onSurface.copy(alpha = 0.06f))
                    .clickable {
                        val next = selected.toMutableSet()
                        if (isSel) {
                            if (next.size > 1) next.remove(dVal)
                        } else {
                            next.add(dVal)
                        }
                        onSelectedChange(next)
                    }
                    .padding(vertical = if (phoneCompact) 8.dp else 6.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = dName,
                    fontSize = if (phoneCompact) 12.5.sp else 12.sp,
                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                    color = if (isSel) Color.White else onSurface
                )
            }
        }
    }
}

@Composable
private fun SheetCustomWeeksBlock(
    selectedWeeks: Set<Int>,
    onWeeksChange: (Set<Int>) -> Unit,
    maxWeeks: Int,
    accentColor: Color,
    isDark: Boolean
) {
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 8.dp else 12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("学期生效周次 (共 $maxWeeks 周)", fontSize = 11.sp, color = secondary)
            Text(
                "已选 ${selectedWeeks.size} 周",
                fontSize = 11.sp,
                fontFamily = FontFamily.Monospace,
                color = secondary.copy(alpha = 0.8f)
            )
        }
        WeekMatrixPicker(
            selectedWeeks = selectedWeeks,
            onWeeksChange = onWeeksChange,
            maxWeeks = maxWeeks,
            accentColor = accentColor,
            isDark = isDark
        )
    }
}

@Composable
private fun SheetEndRepeatControls(
    endRepeatType: String,
    onEndRepeatTypeChange: (String) -> Unit,
    endRepeatUntil: String,
    onEndRepeatUntilChange: (String) -> Unit,
    endRepeatCount: Int,
    onEndRepeatCountChange: (Int) -> Unit
) {
    val context = LocalContext.current
    val onSurface = MaterialTheme.colorScheme.onSurface
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    var showEndRepeatMenu by remember { mutableStateOf(false) }
    val label = when (endRepeatType) {
        "untilDate" -> "按日期终止 (指定最后一天)"
        "count" -> "按次数终止 (达到次数后)"
        else -> "从不终止 (一直重复)"
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = if (LocalAdaptiveLayout.current.isCompact) 12.dp else 14.dp, vertical = if (LocalAdaptiveLayout.current.isCompact) 8.dp else 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "重复终止条件",
                fontSize = 12.sp,
                color = secondary
            )
            Box(modifier = Modifier.weight(1f)) {
                SheetControlBox(
                    modifier = Modifier.fillMaxWidth(),
                    onClick = { showEndRepeatMenu = true }
                ) {
                    Text(
                        text = label,
                        fontSize = 12.5.sp,
                        color = onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    Icon(
                        imageVector = Icons.Default.UnfoldMore,
                        contentDescription = null,
                        tint = secondary,
                        modifier = Modifier.size(15.dp)
                    )
                }
                ClassFlowDropdownMenu(
                    expanded = showEndRepeatMenu,
                    onDismissRequest = { showEndRepeatMenu = false }
                ) {
                    DropdownMenuItem(
                        text = { Text("从不终止 (一直重复)", fontSize = 13.sp) },
                        onClick = {
                            onEndRepeatTypeChange("never")
                            showEndRepeatMenu = false
                        }
                    )
                    DropdownMenuItem(
                        text = { Text("按日期终止 (指定最后一天)", fontSize = 13.sp) },
                        onClick = {
                            onEndRepeatTypeChange("untilDate")
                            showEndRepeatMenu = false
                        }
                    )
                    DropdownMenuItem(
                        text = { Text("按次数终止 (达到次数后)", fontSize = 13.sp) },
                        onClick = {
                            onEndRepeatTypeChange("count")
                            showEndRepeatMenu = false
                        }
                    )
                }
            }
        }

        if (endRepeatType == "untilDate") {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("最后重复日期:", fontSize = 12.sp, color = secondary)
                SheetControlBox(
                    onClick = {
                        showDatePicker(context, endRepeatUntil) { picked ->
                            onEndRepeatUntilChange(picked)
                        }
                    }
                ) {
                    Text(
                        text = slashDate(endRepeatUntil),
                        fontSize = 12.5.sp,
                        fontFamily = FontFamily.Monospace,
                        color = onSurface
                    )
                    Icon(
                        imageVector = Icons.Default.UnfoldMore,
                        contentDescription = null,
                        tint = secondary,
                        modifier = Modifier.size(15.dp)
                    )
                }
            }
        } else if (endRepeatType == "count") {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("发生次数:", fontSize = 12.sp, color = secondary)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = "共重复 $endRepeatCount 次后停止",
                        fontSize = 12.sp,
                        color = onSurface,
                        maxLines = 1
                    )
                    SheetVerticalStepper(
                        canIncrement = endRepeatCount < 100,
                        canDecrement = endRepeatCount > 1,
                        onIncrement = { onEndRepeatCountChange((endRepeatCount + 1).coerceIn(1, 100)) },
                        onDecrement = { onEndRepeatCountChange((endRepeatCount - 1).coerceIn(1, 100)) }
                    )
                }
            }
        }
    }
}
