package org.classflow.ui

import android.app.Activity
import android.content.Intent
import androidx.activity.enableEdgeToEdge
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.core.view.WindowCompat
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.ClassFlowImportMode
import org.classflow.data.local.ClassFlowImportPlanner
import org.classflow.data.local.ClassFlowImportResult
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.ScheduleMutationCoordinator
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.TimelineProjection
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.windowsizeclass.ExperimentalMaterial3WindowSizeClassApi
import androidx.compose.material3.windowsizeclass.WindowWidthSizeClass
import androidx.compose.material3.windowsizeclass.calculateWindowSizeClass
import androidx.compose.runtime.*
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import org.classflow.ui.state.CourseDraftSaver
import org.classflow.ui.state.CalendarEventDraftSaver
import org.classflow.ui.state.StudyTaskDraftSaver
import org.classflow.ui.state.TimelineItemDraftSaver
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import org.classflow.ui.components.AdaptiveLayoutProvider
import org.classflow.ui.components.rememberTodayLocalDate
import org.classflow.ui.navigation.AdaptiveAppShell
import org.classflow.ui.state.ClassFlowViewModel
import org.classflow.ui.theme.ClassFlowTheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.data.model.*
import org.classflow.sync.FullSyncBundle
import org.classflow.sync.FullSyncManager
import org.classflow.ui.agenda.AgendaScreen
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.MacPopoverAnchorState
import org.classflow.ui.components.WallpaperBackground
import org.classflow.ui.components.isWallpaperDark
import org.classflow.ui.detail.CourseDetailBottomSheet
import org.classflow.ui.import.ImportArchiveKind
import org.classflow.ui.import.ImportPreviewDialog
import org.classflow.ui.import.PendingImportPreview
import org.classflow.ui.settings.MacSettingsDialog
import org.classflow.ui.settings.TimetableAppearanceDialog
import org.classflow.ui.settings.TimetableProfilesDialog
import org.classflow.ui.study.StudyScreen
import org.classflow.ui.timetable.*
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

import org.classflow.ui.import.ExportContentDialog
import org.classflow.ui.import.FileImportDialog
import org.classflow.ui.import.PasteJSONImportDialog

private sealed interface ImportScanOutcome {
    data class JsonReady(val raw: String) : ImportScanOutcome
    data class PreviewReady(val kind: ImportArchiveKind, val result: ClassFlowImportResult) : ImportScanOutcome
    data class Error(val message: String) : ImportScanOutcome
}

private const val MAX_JSON_IMPORT_BYTES = 16L * 1024 * 1024
private const val MAX_ICS_IMPORT_BYTES = 32L * 1024 * 1024
private const val MAX_ZIP_IMPORT_BYTES = 128L * 1024 * 1024

private fun readImportBytesBounded(context: android.content.Context, uri: Uri, maxBytes: Long): ByteArray {
    val declared = runCatching {
        context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length }
    }.getOrNull()
    if (declared != null && declared > maxBytes) {
        throw IllegalArgumentException("文件过大（超过 ${maxBytes / (1024 * 1024)}MB 限制）")
    }
    val out = java.io.ByteArrayOutputStream()
    context.contentResolver.openInputStream(uri)?.use { input ->
        val buffer = ByteArray(16 * 1024)
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            if (out.size().toLong() + read > maxBytes) {
                throw IllegalArgumentException("文件过大（超过 ${maxBytes / (1024 * 1024)}MB 限制）")
            }
            out.write(buffer, 0, read)
        }
    } ?: throw IllegalStateException("无法打开输入文件")
    return out.toByteArray()
}

private fun scanImportUri(
    context: android.content.Context,
    uri: Uri,
    semester: Semester,
    totalWeeks: Int,
    activeSemesterId: String,
    sections: List<SectionTime>,
    zoneId: java.time.ZoneId
): ImportScanOutcome {
    return try {
        val path = uri.path?.lowercase() ?: ""
        val uriText = uri.toString().lowercase()
        val mime = runCatching { context.contentResolver.getType(uri) }.getOrNull().orEmpty().lowercase()
        val displayName = runCatching {
            context.contentResolver.query(
                uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null
            )?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        }.getOrNull()?.lowercase().orEmpty()
        val isJson = path.endsWith(".json") || uriText.endsWith(".json") ||
            displayName.endsWith(".json") || mime.contains("json")
        val isIcs = path.endsWith(".ics") || uriText.endsWith(".ics") ||
            displayName.endsWith(".ics") || mime.contains("calendar")
        if (isJson) {
            val raw = readImportBytesBounded(context, uri, MAX_JSON_IMPORT_BYTES).toString(Charsets.UTF_8)
            if (raw.isBlank()) ImportScanOutcome.Error("JSON 文件为空")
            else ImportScanOutcome.JsonReady(raw)
        } else {
            val bytes = readImportBytesBounded(
                context, uri,
                if (isIcs) MAX_ICS_IMPORT_BYTES else MAX_ZIP_IMPORT_BYTES
            )
            if (isIcs) {
                val result = ClassFlowBackupManager.importICS(
                    java.io.ByteArrayInputStream(bytes), zoneId,
                    semesterStartDate = semester.startDate,
                    totalWeeks = totalWeeks,
                    semesterId = activeSemesterId,
                    semesterSections = sections
                )
                if (result.courses.isNotEmpty() || result.schedules.isNotEmpty()) {
                    ImportScanOutcome.PreviewReady(ImportArchiveKind.ICS, result)
                } else ImportScanOutcome.Error("日历文件中未找到有效事件")
            } else {
                try {
                    val result = ClassFlowBackupManager.importPackageZip(java.io.ByteArrayInputStream(bytes))
                    if (result.courses.isNotEmpty() || result.semesters.isNotEmpty() || result.exceptions.isNotEmpty() || result.schedules.isNotEmpty()) {
                        ImportScanOutcome.PreviewReady(ImportArchiveKind.CLASSFLOW, result)
                    } else ImportScanOutcome.Error("备份包中未发现有效数据")
                } catch (zipErr: Exception) {
                    val icsResult = ClassFlowBackupManager.importICS(
                        java.io.ByteArrayInputStream(bytes), zoneId,
                        semesterStartDate = semester.startDate,
                        totalWeeks = totalWeeks,
                        semesterId = activeSemesterId,
                        semesterSections = sections
                    )
                    if (icsResult.courses.isNotEmpty() || icsResult.schedules.isNotEmpty()) {
                        ImportScanOutcome.PreviewReady(ImportArchiveKind.ICS, icsResult)
                    } else ImportScanOutcome.Error("解析文件失败: ${zipErr.message}")
                }
            }
        }
    } catch (e: Exception) {
        ImportScanOutcome.Error("读取文件失败: ${e.message}")
    }
}

private suspend fun stagePendingExport(
    context: android.content.Context,
    extension: String,
    bytes: ByteArray
): String? = withContext(Dispatchers.IO) {
    runCatching {
        val dir = java.io.File(context.cacheDir, "pending_exports")
        if (!dir.exists() && !dir.mkdirs()) error("无法创建临时导出目录")
        val now = System.currentTimeMillis()
        dir.listFiles()?.forEach { file ->
            if (now - file.lastModified() > 24L * 60L * 60L * 1000L) file.delete()
        }
        val file = java.io.File(dir, "export_$now.$extension")
        file.writeBytes(bytes)
        file.absolutePath
    }.getOrNull()
}

private suspend fun deletePendingExport(path: String?) {
    if (path == null) return
    withContext(Dispatchers.IO) {
        runCatching { java.io.File(path).delete() }
    }
}

@Composable
fun MainScreenHost(
    vm: ClassFlowViewModel,
    isDark: Boolean,
    isWallpaperDark: Boolean,
    targetTab: NavigationTab? = null,
    widgetTarget: Pair<String, Int>? = null,
    reminderTarget: ReminderOpenTarget? = null,
    onWidgetTargetConsumed: () -> Unit = {},
    onReminderTargetConsumed: () -> Unit = {},
    onTargetTabConsumed: () -> Unit = {}
) {
    val context = LocalContext.current
    val clipboardManager = LocalClipboardManager.current
    val appSettings = vm.appSettings
    val onUpdateSettings: (AppSettings) -> Unit = { vm.updateSettings(it) }

    val selectedTab = vm.selectedTab
    val adaptiveLayout = LocalAdaptiveLayout.current
    LaunchedEffect(targetTab) {
        if (targetTab != null) {
            vm.selectedTab = targetTab
            onTargetTabConsumed()
        }
    }

    val semesters = vm.semesters
    val activeSemesterId = vm.activeSemesterId
    val currentSemester = vm.currentSemester
    val defaultSemId = semesters.firstOrNull()?.id ?: "sem_1"
    val totalWeeks = currentSemester.totalWeeks
    var semesterName by remember(currentSemester.id) { mutableStateOf(currentSemester.name) }
    val currentWeekForeground = AppForeground.isForeground
    val currentWeek by produceState(
        initialValue = TimelineProjection.calculateCurrentWeek(currentSemester.startDate, totalWeeks, timeZoneId = TimelineProjection.deviceTimeZoneId()),
        currentSemester.startDate, totalWeeks, java.util.TimeZone.getDefault().id, currentWeekForeground
    ) {
        value = TimelineProjection.calculateCurrentWeek(currentSemester.startDate, totalWeeks, timeZoneId = TimelineProjection.deviceTimeZoneId())
        if (!currentWeekForeground) return@produceState
        while (true) {
            val now = java.time.LocalDateTime.now()
            val nextMidnight = now.toLocalDate().plusDays(1).atStartOfDay()
            val waitMs = java.time.Duration.between(now, nextMidnight).toMillis().coerceAtLeast(1000L) + 500L
            delay(waitMs)
            value = TimelineProjection.calculateCurrentWeek(currentSemester.startDate, totalWeeks, timeZoneId = TimelineProjection.deviceTimeZoneId())
        }
    }
    val selectedWeek = vm.selectedWeek

    // Mirror macOS handlePotentialDayRollover: if the user was viewing "now",
    // advance the selected week/day when midnight/week rollover happens while open.
    val todayLocal = rememberTodayLocalDate()
    var observedWeek by remember { mutableIntStateOf(currentWeek) }
    var observedToday by remember { mutableStateOf(todayLocal) }
    LaunchedEffect(currentWeek, todayLocal) {
        val weekChanged = currentWeek != observedWeek
        if (weekChanged) {
            if (vm.selectedWeek == observedWeek) vm.selectedWeek = currentWeek
            if (vm.agendaSelectedWeek == observedWeek) vm.agendaSelectedWeek = currentWeek
        }
        if (todayLocal != observedToday) {
            val oldWeekday = observedToday.dayOfWeek.value
            val newWeekday = todayLocal.dayOfWeek.value
            if (vm.agendaSelectedDayOfWeek == oldWeekday) vm.agendaSelectedDayOfWeek = newWeekday
        }
        observedWeek = currentWeek
        observedToday = todayLocal
    }

    LaunchedEffect(activeSemesterId, currentSemester.name) {
        semesterName = currentSemester.name
    }

    val topCourseSelections = vm.topCourseSelections

    var focusTargetTitle by remember { mutableStateOf<String?>(null) }
    var focusTargetCourse by remember { mutableStateOf<String?>(null) }
    var autoStartFocus by remember { mutableStateOf(false) }

    var selectedOccurrence by remember { mutableStateOf<TimelineItem?>(null) }
    val popoverAnchorState = remember { MacPopoverAnchorState() }
    var selectedScheduleEvent by remember { mutableStateOf<CalendarEvent?>(null) }
    var showThreeDotsMenu by remember { mutableStateOf(false) }
    var showMacSettingsDialog by rememberSaveable { mutableStateOf(false) }
    var activeQuickActionSheet by remember { mutableStateOf(QuickActionSheetType.NONE) }
    var showTimetableProfilesDialog by rememberSaveable { mutableStateOf(false) }
    var pastedJsonPrefill by remember { mutableStateOf<String?>(null) }

    // Course Edit State (survives process recreation via savers)
    var courseToEdit by rememberSaveable(stateSaver = CourseDraftSaver) { mutableStateOf<Course?>(null) }
    var courseEditOccurrence by rememberSaveable(stateSaver = TimelineItemDraftSaver) { mutableStateOf<TimelineItem?>(null) }
    var courseEditInitialMode by rememberSaveable { mutableStateOf(CourseEditMode.FULL_COURSE) }
    var showCourseEditDialog by rememberSaveable { mutableStateOf(false) }

    // Schedule & Task Edit State
    var scheduleToEdit by rememberSaveable(stateSaver = CalendarEventDraftSaver) { mutableStateOf<CalendarEvent?>(null) }
    var taskToEdit by rememberSaveable(stateSaver = StudyTaskDraftSaver) { mutableStateOf<org.classflow.data.model.StudyTask?>(null) }

    val sectionTimes = vm.sectionTimes
    fun normalizeSectionForCreate(raw: Int): Int {
        val valid = sectionTimes.map { it.section }.filter { it in 1..60 }.distinct().sorted()
        if (valid.isEmpty()) return raw.coerceIn(1, 60)
        if (raw in valid) return raw
        return valid.minByOrNull { kotlin.math.abs(it - raw) } ?: 1
    }
    fun nextSectionForCreate(start: Int): Int =
        sectionTimes.map { it.section }.filter { it in 1..60 && it > start }.minOrNull() ?: start
    val sampleCourses = vm.courses
    val sampleSchedules = vm.schedules
    val sampleExceptions = vm.exceptions
    val importZoneId = runCatching { java.time.ZoneId.of(currentSemester.timeZone) }
        .getOrDefault(java.time.ZoneId.systemDefault())

    suspend fun applyImportedContent(result: ClassFlowImportResult, isIcs: Boolean, mode: ClassFlowImportMode) {
        if (isIcs) {
            val importedCourses = result.courses.map { it.copy(semesterId = activeSemesterId) }
            val importedSchedules = result.schedules.map { it.copy(semesterId = activeSemesterId) }
            val restoredIds = importedCourses.flatMap { c -> listOf(c.id) + c.schedules.map { it.id } } +
                importedSchedules.map { it.id }
            withContext(Dispatchers.IO) {
                CourseDataManager.clearTombstonesForIds(context, restoredIds)
            }
            if (importedCourses.isNotEmpty()) {
                sampleCourses.addAll(importedCourses)
                val coursesSnapshot = sampleCourses.toList()
                withContext(Dispatchers.IO) {
                    CourseDataManager.saveCourses(context, coursesSnapshot)
                }
            }
            if (importedSchedules.isNotEmpty()) {
                importedSchedules.forEach { imported ->
                    val index = sampleSchedules.indexOfFirst { it.id.equals(imported.id, true) }
                    if (index >= 0) {
                        sampleSchedules[index] = sampleSchedules[index].copy(
                            semesterId = activeSemesterId,
                            excludedDates = (sampleSchedules[index].excludedDates + imported.excludedDates).distinct().sorted()
                        )
                    } else {
                        sampleSchedules.add(imported)
                    }
                }
                val schedulesSnapshot = sampleSchedules.toList()
                withContext(Dispatchers.IO) {
                    CourseDataManager.saveSchedules(context, schedulesSnapshot)
                }
            }
        } else {
            val plan = withContext(Dispatchers.IO) {
                ClassFlowImportPlanner.plan(
                    currentSemesters = semesters.toList(),
                    currentCourses = sampleCourses.toList(),
                    currentSchedules = sampleSchedules.toList(),
                    currentExceptions = sampleExceptions.toList(),
                    result = result,
                    mode = mode,
                    currentStudyTasks = vm.studyTasks.toList(),
                    currentFocusRecords = vm.focusRecords.toList(),
                    currentTimetableProfiles = vm.timetableProfiles.toList(),
                    currentDailyMinutes = vm.dailyMinutesMap.toMap()
                )
            }
            val restoredIds = plan.semesters.map { it.id }.toSet() +
                plan.courses.flatMap { c -> listOf(c.id) + c.schedules.map { it.id } } +
                plan.schedules.map { it.id } + plan.exceptions.map { it.id } +
                plan.studyTasks.orEmpty().map { it.id } +
                plan.focusRecords.orEmpty().map { it.id } +
                plan.timetableProfiles.orEmpty().map { it.id }
            withContext(Dispatchers.IO) {
                CourseDataManager.addTombstones(
                    context,
                    plan.removedCourseIds.map { it to "course" } +
                        plan.removedScheduleIds.map { it to "schedule" } +
                        plan.removedSemesterIds.map { it to "semester" } +
                        plan.removedExceptionIds.map { it to "exception" } +
                        plan.removedEventIds.map { it to "calendarEvent" } +
                        plan.removedStudyTaskIds.map { it to "studyTask" } +
                        plan.removedFocusRecordIds.map { it to "pomodoroRecord" } +
                        plan.removedProfileIds.map { it to "timetableProfile" }
                )
                CourseDataManager.clearTombstonesForIds(context, restoredIds)
                CourseDataManager.saveSemesters(context, plan.semesters)
                CourseDataManager.saveCourses(context, plan.courses)
                CourseDataManager.saveSchedules(context, plan.schedules)
                CourseDataManager.saveExceptions(context, plan.exceptions)
                plan.studyTasks?.let { CourseDataManager.saveStudyTasks(context, it) }
                plan.focusRecords?.let { CourseDataManager.saveFocusRecords(context, it) }
                plan.dailyMinutes?.let { CourseDataManager.saveDailyMinutes(context, it) }
                plan.timetableProfiles?.let { CourseDataManager.saveTimetableProfiles(context, it) }
            }

            semesters.clear()
            semesters.addAll(plan.semesters)

            sampleCourses.clear()
            sampleCourses.addAll(plan.courses)

            sampleSchedules.clear()
            sampleSchedules.addAll(plan.schedules)

            sampleExceptions.clear()
            sampleExceptions.addAll(plan.exceptions)

            val active = semesters.find { it.isCurrent } ?: semesters.firstOrNull()
            if (active != null) {
                semesterName = active.name
            }
        }
        vm.reloadAllAsync()
        SettingsManager.parseImportedSettings(result.settings, base = appSettings)?.let { importedSettings ->
            vm.updateSettings(importedSettings)
        }
    }

    // Import / Export Dialogs & SAF Launchers
    var showPasteImportDialog by remember { mutableStateOf(false) }
    var showFileImportDialog by remember { mutableStateOf(false) }
    var pendingImportPreview by remember { mutableStateOf<PendingImportPreview?>(null) }
    var showExportDialog by remember { mutableStateOf(false) }
    var exportContent by remember { mutableStateOf("") }
    var exportTitle by remember { mutableStateOf("") }

    val ioScope = rememberCoroutineScope()
    // Stage exports on disk and persist only the temp path in saved state: survives Activity
    // recreation while SAF is in front and avoids holding large byte arrays in memory.
    var pendingExportZipPath by rememberSaveable { mutableStateOf<String?>(null) }
    val exportZipLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/zip")
    ) { uri: Uri? ->
        val stagedPath = pendingExportZipPath
        pendingExportZipPath = null
        if (uri != null && stagedPath != null) {
            val appContext = context.applicationContext
            ioScope.launch {
                val outcome = withContext(Dispatchers.IO) {
                    runCatching {
                        val file = java.io.File(stagedPath)
                        if (!file.exists()) error("导出临时文件已失效，请重新导出")
                        appContext.contentResolver.openOutputStream(uri)?.use { os ->
                            file.inputStream().use { it.copyTo(os) }
                        } ?: error("无法打开输出文件")
                    }.also { runCatching { java.io.File(stagedPath).delete() } }
                }
                if (outcome.isSuccess) {
                    Toast.makeText(context, "已成功导出 ClassFlow 完整备份包！", Toast.LENGTH_SHORT).show()
                } else {
                    Toast.makeText(context, "导出写入失败: ${outcome.exceptionOrNull()?.message}", Toast.LENGTH_SHORT).show()
                }
            }
        } else {
            ioScope.launch { deletePendingExport(stagedPath) }
            if (uri != null && stagedPath == null) {
                Toast.makeText(context, "导出内容已失效，请重新导出", Toast.LENGTH_SHORT).show()
            }
        }
    }

    var pendingExportIcsPath by rememberSaveable { mutableStateOf<String?>(null) }
    val exportIcsLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("text/calendar")
    ) { uri: Uri? ->
        val stagedPath = pendingExportIcsPath
        pendingExportIcsPath = null
        if (uri != null && stagedPath != null) {
            val appContext = context.applicationContext
            ioScope.launch {
                val outcome = withContext(Dispatchers.IO) {
                    runCatching {
                        val file = java.io.File(stagedPath)
                        if (!file.exists()) error("导出临时文件已失效，请重新导出")
                        appContext.contentResolver.openOutputStream(uri)?.use { os ->
                            file.inputStream().use { it.copyTo(os) }
                        } ?: error("无法打开输出文件")
                    }.also { runCatching { java.io.File(stagedPath).delete() } }
                }
                if (outcome.isSuccess) {
                    Toast.makeText(context, "已成功导出 .ics 日历文件！", Toast.LENGTH_SHORT).show()
                } else {
                    Toast.makeText(context, "导出写入失败: ${outcome.exceptionOrNull()?.message}", Toast.LENGTH_SHORT).show()
                }
            }
        } else {
            ioScope.launch { deletePendingExport(stagedPath) }
            if (uri != null && stagedPath == null) {
                Toast.makeText(context, "导出内容已失效，请重新导出", Toast.LENGTH_SHORT).show()
            }
        }
    }

    val importFileLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            val semesterSnapshot = currentSemester
            val totalWeeksSnapshot = totalWeeks
            val activeIdSnapshot = activeSemesterId
            val sectionSnapshot = sectionTimes.toList()
            val appContext = context.applicationContext
            ioScope.launch {
                val outcome = withContext(Dispatchers.IO) {
                    scanImportUri(appContext, uri, semesterSnapshot, totalWeeksSnapshot, activeIdSnapshot, sectionSnapshot, importZoneId)
                }
                when (outcome) {
                    is ImportScanOutcome.JsonReady -> {
                        pastedJsonPrefill = outcome.raw
                        showPasteImportDialog = true
                    }
                    is ImportScanOutcome.PreviewReady -> {
                        pendingImportPreview = PendingImportPreview(outcome.kind, outcome.result)
                    }
                    is ImportScanOutcome.Error -> {
                        Toast.makeText(context, outcome.message, Toast.LENGTH_SHORT).show()
                    }
                }
            }
        }
    }

    var showAddCourseDialog by rememberSaveable { mutableStateOf(false) }
    var addCourseSlotDay by rememberSaveable { mutableIntStateOf(1) }
    var addCourseSlotSection by rememberSaveable { mutableIntStateOf(1) }

    var showAddScheduleDialog by rememberSaveable { mutableStateOf(false) }
    var addScheduleInitialMode by rememberSaveable { mutableStateOf(ScheduleItemMode.EVENT) }
    var addScheduleSlotDay by rememberSaveable { mutableIntStateOf(todayLocal.dayOfWeek.value) }
    var addScheduleSlotSection by rememberSaveable { mutableIntStateOf(1) }

    androidx.compose.runtime.LaunchedEffect(showCourseEditDialog, courseToEdit) {
        if (showCourseEditDialog && courseToEdit == null) showCourseEditDialog = false
    }

    // Scoped active courses, schedules and tasks for current semester
    val activeCourses = remember(sampleCourses.toList(), activeSemesterId, defaultSemId) {
        sampleCourses.filter {
            it.semesterId == activeSemesterId || (it.semesterId.isBlank() && activeSemesterId == defaultSemId)
        }
    }
    val activeSchedules = remember(sampleSchedules.toList(), activeSemesterId, defaultSemId) {
        sampleSchedules.filter {
            it.semesterId == activeSemesterId || (it.semesterId.isNullOrBlank() && activeSemesterId == defaultSemId)
        }
    }

    val sampleStudyTasks = vm.studyTasks

    val activeStudyTasks = remember(sampleStudyTasks.toList(), activeSemesterId, defaultSemId) {
        sampleStudyTasks.filter {
            it.semesterId == activeSemesterId || (it.semesterId.isNullOrBlank() && activeSemesterId == defaultSemId)
        }
    }

    var bandPushStatus by rememberSaveable { mutableStateOf("") }
    var pendingBandPush by remember { mutableStateOf(false) }
    var bandPushInProgress by remember { mutableStateOf(false) }
    val bandPrefs = remember(context) {
        context.getSharedPreferences("classflow_band_prefs", android.content.Context.MODE_PRIVATE)
    }
    var lastAutoBandSignature by remember {
        mutableStateOf<Int?>(
            if (bandPrefs.contains("last_pushed_signature")) bandPrefs.getInt("last_pushed_signature", 0) else null
        )
    }
    var lastAttemptedAutoBandSignature by remember { mutableStateOf<Int?>(null) }
    val bandPushScope = rememberCoroutineScope()
    val bandBluetoothPermissions = if (android.os.Build.VERSION.SDK_INT >= 31) {
        arrayOf(android.Manifest.permission.BLUETOOTH_CONNECT, android.Manifest.permission.BLUETOOTH_SCAN)
    } else {
        arrayOf(android.Manifest.permission.ACCESS_FINE_LOCATION)
    }

    fun startBandPush(auto: Boolean = false, signatureToPersist: Int? = null) {
        if (bandPushInProgress) return
        bandPushInProgress = true
        if (!auto) bandPushStatus = "正在生成课表数据..."
        val coursesSnapshot = activeCourses.toList()
        val schedulesSnapshot = activeSchedules.toList()
        val exceptionsSnapshot = sampleExceptions.toList()
        val semesterSnapshot = currentSemester
        bandPushScope.launch {
            val payloadResult = withContext(Dispatchers.IO) {
                runCatching {
                    org.classflow.band.BandSyncManager(context).serializeScheduleData(
                        coursesSnapshot,
                        schedulesSnapshot,
                        semesterSnapshot,
                        exceptionsSnapshot
                    )
                }
            }
            val payload = payloadResult.getOrNull()
            if (payload == null) {
                bandPushInProgress = false
                bandPushStatus = "生成课表数据失败：${payloadResult.exceptionOrNull()?.message ?: "未知错误"}"
                if (!auto) Toast.makeText(context, bandPushStatus, Toast.LENGTH_LONG).show()
                return@launch
            }
            if (!auto) bandPushStatus = "正在连接手环并推送..."
            org.classflow.band.BandWearableBridge.push(context, payload) { ok, message ->
                bandPushInProgress = false
                if (ok && signatureToPersist != null) {
                    lastAutoBandSignature = signatureToPersist
                    bandPrefs.edit().putInt("last_pushed_signature", signatureToPersist).apply()
                }
                if (!auto || ok) bandPushStatus = message
                else bandPushStatus = "自动推送失败：$message"
                if (!auto || ok) {
                    Toast.makeText(context, message, if (ok) Toast.LENGTH_SHORT else Toast.LENGTH_LONG).show()
                }
            }
        }
    }

    val bandPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestMultiplePermissions()
    ) { grants ->
        if (!pendingBandPush) return@rememberLauncherForActivityResult
        pendingBandPush = false
        if (grants.isNotEmpty() && grants.values.all { it }) {
            startBandPush()
        } else {
            bandPushStatus = "未授予蓝牙权限，无法连接小米手环"
            Toast.makeText(context, bandPushStatus, Toast.LENGTH_LONG).show()
        }
    }

    fun requestBandPush() {
        val missing = bandBluetoothPermissions.filter { permission ->
            androidx.core.content.ContextCompat.checkSelfPermission(context, permission) !=
                android.content.pm.PackageManager.PERMISSION_GRANTED
        }
        if (missing.isNotEmpty()) {
            pendingBandPush = true
            bandPermissionLauncher.launch(bandBluetoothPermissions)
        } else {
            startBandPush(auto = false)
        }
    }

    val bandAutoSignature = remember(
        activeCourses,
        activeSchedules,
        sampleExceptions.toList(),
        currentSemester,
        semesters.toList(),
        sectionTimes.toList()
    ) {
        listOf(
            activeCourses,
            activeSchedules,
            sampleExceptions.toList(),
            currentSemester,
            semesters.toList(),
            sectionTimes.toList()
        ).hashCode()
    }
    LaunchedEffect(bandAutoSignature) {
        if (lastAutoBandSignature == bandAutoSignature || lastAttemptedAutoBandSignature == bandAutoSignature) return@LaunchedEffect
        val permissionsGranted = bandBluetoothPermissions.all { permission ->
            androidx.core.content.ContextCompat.checkSelfPermission(context, permission) ==
                android.content.pm.PackageManager.PERMISSION_GRANTED
        }
        if (!permissionsGranted) return@LaunchedEffect
        delay(1500L)
        lastAttemptedAutoBandSignature = bandAutoSignature
        startBandPush(auto = true, signatureToPersist = bandAutoSignature)
    }

    // Reactively project occurrences for the selected timetable week
    val currentOccurrences = remember(
        activeCourses,
        activeSchedules,
        sampleExceptions.toList(),
        selectedWeek,
        currentWeek,
        sectionTimes.toList(),
        appSettings.showNonCurrentWeekCourses,
        currentSemester.startDate,
        totalWeeks
    ) {
        TimelineProjection.projectOccurrences(
            courses = activeCourses,
            schedules = activeSchedules,
            selectedWeek = selectedWeek,
            currentWeek = currentWeek,
            sectionTimes = sectionTimes.toList(),
            totalWeeks = totalWeeks,
            showNonCurrentWeekCourses = appSettings.showNonCurrentWeekCourses,
            semesterStartDate = currentSemester.startDate,
            exceptions = sampleExceptions.toList()
        )
    }

    LaunchedEffect(selectedTab) {
        // macOS closes the occurrence popover when leaving the timetable/agenda tab.
        selectedOccurrence = null
        popoverAnchorState.bounds = null
        popoverAnchorState.point = null
        popoverAnchorState.preferBelow = false
        popoverAnchorState.preferAbove = false
        popoverAnchorState.forceSide = false
    }

    LaunchedEffect(widgetTarget, selectedTab, selectedWeek, currentOccurrences) {
        val target = widgetTarget ?: return@LaunchedEffect
        if (selectedTab != NavigationTab.TIMETABLE) return@LaunchedEffect
        val week = target.second.takeIf { it in 1..totalWeeks } ?: currentWeek
        if (vm.selectedWeek != week) {
            vm.selectedWeek = week
        } else {
            val item = currentOccurrences.firstOrNull { it.id == target.first }
            if (item == null) {
                onWidgetTargetConsumed()
            } else {
                // The card may not have reported its bounds yet on the first composition after a
                // week switch; wait briefly so the popover anchors to the card like a normal tap.
                var rect = popoverAnchorState.boundsById[target.first]
                var attempts = 0
                while (rect == null && attempts < 24) {
                    kotlinx.coroutines.delay(16)
                    rect = popoverAnchorState.boundsById[target.first]
                    attempts++
                }
                popoverAnchorState.let { st ->
                    rect?.let {
                        st.bounds = it
                        st.point = it.center
                    }
                    st.preferBelow = item.isAllDay
                    st.preferAbove = false
                    st.forceSide = !item.isAllDay
                }
                selectedOccurrence = item
                onWidgetTargetConsumed()
            }
        }
    }

    LaunchedEffect(reminderTarget, selectedTab, selectedWeek, currentOccurrences, currentSemester.id) {
        val target = reminderTarget ?: return@LaunchedEffect
        val key = target.key.orEmpty()
        if (key.startsWith("classflow_task_") || key.startsWith("classflow_daily_briefing_")) {
            onReminderTargetConsumed()
            return@LaunchedEffect
        }
        if (selectedTab != NavigationTab.TIMETABLE) return@LaunchedEffect
        val targetDate = target.eventDate?.take(10)?.takeIf { Regex("\\d{4}-\\d{2}-\\d{2}").matches(it) }
        val targetWeek = if (targetDate != null) {
            val zone = java.time.ZoneId.systemDefault()
            val millis = runCatching {
                java.time.LocalDate.parse(targetDate).atStartOfDay(zone).toInstant().toEpochMilli()
            }.getOrNull()
            if (millis != null) {
                TimelineProjection.calculateCurrentWeek(
                    currentSemester.startDate, totalWeeks, java.util.Date(millis), TimelineProjection.deviceTimeZoneId()
                )
            } else currentWeek
        } else currentWeek
        if (vm.selectedWeek != targetWeek) {
            vm.selectedWeek = targetWeek
            return@LaunchedEffect
        }
        val source = target.sourceId
        val occurrence = (target.occurrenceId?.let { id -> currentOccurrences.firstOrNull { it.id == id } })
            ?: currentOccurrences.firstOrNull { item ->
                val sameDate = targetDate == null || item.date == targetDate
                val sameSchedule = target.scheduleId == null ||
                    item.scheduleId.equals(target.scheduleId, true) ||
                    item.calendarEventId.equals(target.scheduleId, true) ||
                    item.id.equals(target.scheduleId, true)
                val sameSource = source == null ||
                    item.courseId.equals(source, true) ||
                    item.calendarEventId.equals(source, true) ||
                    item.scheduleId.equals(source, true) ||
                    item.id == source
                sameDate && sameSchedule && sameSource && item.status != OccurrenceStatus.CANCELLED
            }
        if (occurrence == null) {
            onReminderTargetConsumed()
            return@LaunchedEffect
        }
        var rect = popoverAnchorState.boundsById[occurrence.id]
        var attempts = 0
        while (rect == null && attempts < 24) {
            delay(16)
            rect = popoverAnchorState.boundsById[occurrence.id]
            attempts++
        }
        popoverAnchorState.let { st ->
            rect?.let { bound ->
                st.bounds = bound
                st.point = bound.center
            }
            st.preferBelow = occurrence.isAllDay
            st.preferAbove = false
            st.forceSide = !occurrence.isAllDay
        }
        selectedOccurrence = occurrence
        onReminderTargetConsumed()
    }

    // Reactively project occurrences for the current real-world week (for Agenda and Widgets).
    // Reuse the selected-week projection when viewing the current week with ghost courses enabled.
    val todayOccurrences = remember(
        activeCourses,
        activeSchedules,
        sampleExceptions.toList(),
        currentWeek,
        sectionTimes.toList(),
        currentSemester.startDate,
        totalWeeks,
        selectedWeek,
        appSettings.showNonCurrentWeekCourses,
        currentOccurrences
    ) {
        if (selectedWeek == currentWeek && appSettings.showNonCurrentWeekCourses) {
            currentOccurrences
        } else {
            TimelineProjection.projectOccurrences(
                courses = activeCourses,
                schedules = activeSchedules,
                selectedWeek = currentWeek,
                currentWeek = currentWeek,
                sectionTimes = sectionTimes.toList(),
                totalWeeks = totalWeeks,
                showNonCurrentWeekCourses = true,
                semesterStartDate = currentSemester.startDate,
                exceptions = sampleExceptions.toList()
            )
        }
    }

    val focusRecords = vm.focusRecords
    val dailyMinutesMap = vm.dailyMinutesMap
    val focusTimerProvider = remember(vm) { { vm.focusTimer } }

    // Reuse week projections for Agenda (current week / timetable selected week) to avoid duplicate work.
    val agendaWeekOccurrences = remember(
        vm.agendaSelectedWeek,
        selectedWeek,
        currentWeek,
        appSettings.showNonCurrentWeekCourses,
        activeCourses,
        activeSchedules,
        sampleExceptions.toList(),
        sectionTimes.toList(),
        currentSemester.startDate,
        totalWeeks,
        currentOccurrences,
        todayOccurrences
    ) {
        when {
            vm.agendaSelectedWeek == currentWeek -> todayOccurrences
            vm.agendaSelectedWeek == selectedWeek && appSettings.showNonCurrentWeekCourses -> currentOccurrences
            else -> TimelineProjection.projectOccurrences(
                courses = activeCourses,
                schedules = activeSchedules,
                selectedWeek = vm.agendaSelectedWeek,
                currentWeek = currentWeek,
                sectionTimes = sectionTimes.toList(),
                totalWeeks = totalWeeks,
                showNonCurrentWeekCourses = true,
                semesterStartDate = currentSemester.startDate,
                exceptions = sampleExceptions.toList()
            )
        }
    }

    // Study tasks / focus records / daily minutes are persisted by ClassFlowViewModel mutations
    // and sync reloads; no extra full-JSON writes on every composition.

    val reloadAllData = { vm.reloadAllAsync() }

    DisposableEffect(context) {
        val prefs = context.getSharedPreferences("classflow_courses_prefs", android.content.Context.MODE_PRIVATE)
        val listener = android.content.SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == "automation_receipts_json" || key == "automation_maintenance_change") {
                // Listener may fire on a background thread after commit(); reload Compose state on main.
                ioScope.launch { reloadAllData() }
            }
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        onDispose { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }

    // Step 1: Remote Save Sync on Startup
    LaunchedEffect(Unit) {
        if (appSettings.syncOnStartup) {
            val creds = withContext(Dispatchers.IO) {
                org.classflow.data.local.SettingsManager.loadSyncCredentials(context)
            }
            if (creds.providerType != "none") {
                val res = FullSyncManager.executeFullSync(context)
                if (res.isSuccess) {
                    reloadAllData()
                }
            }
        }
    }

    // Step 2: Remote Save Periodic Auto-sync based on interval.
    // Only runs while the app is in the foreground so a backgrounded process does not
    // keep waking the network every interval; the last attempt time is preserved so
    // returning to foreground resumes the remaining interval instead of restarting it.
    val lastAutoSyncAt = remember { longArrayOf(0L) }
    LaunchedEffect(appSettings.autoSyncEnabled, appSettings.syncInterval, AppForeground.isForeground) {
        if (!appSettings.autoSyncEnabled
            || appSettings.syncInterval == "manual"
            || appSettings.syncInterval == "off"
            || !AppForeground.isForeground
        ) {
            return@LaunchedEffect
        }
        val intervalMillis = when (appSettings.syncInterval) {
            "15m" -> 15 * 60 * 1000L
            "30m" -> 30 * 60 * 1000L
            "1h" -> 60 * 60 * 1000L
            "2h" -> 2 * 60 * 60 * 1000L
            "6h" -> 6 * 60 * 60 * 1000L
            else -> 30 * 60 * 1000L
        }
        while (isActive) {
            val last = lastAutoSyncAt[0]
            val waitMillis = if (last <= 0L) {
                intervalMillis
            } else {
                (last + intervalMillis - System.currentTimeMillis()).coerceAtLeast(0L)
            }
            if (waitMillis > 0L) delay(waitMillis)
            if (!isActive || !AppForeground.isForeground) break
            val creds = withContext(Dispatchers.IO) {
                org.classflow.data.local.SettingsManager.loadSyncCredentials(context)
            }
            if (creds.providerType != "none") {
                val res = FullSyncManager.executeFullSync(context)
                if (res.isSuccess) {
                    reloadAllData()
                }
            }
            lastAutoSyncAt[0] = System.currentTimeMillis()
        }
    }

    // Fallback if study tab is selected but module gets disabled
    LaunchedEffect(appSettings.enableStudyModule) {
        if (!appSettings.enableStudyModule && selectedTab == NavigationTab.STUDY) {
            vm.selectedTab = NavigationTab.TIMETABLE
        }
    }

    // Continuously sync live courses, schedules, week, and theme mode to Glance home screen widgets (offloaded to Dispatchers.IO)
    LaunchedEffect(
        activeCourses,
        activeSchedules,
        todayOccurrences,
        currentWeek,
        semesterName,
        isDark,
        appSettings.themeMode,
        currentSemester.startDate,
        totalWeeks
    ) {
        withContext(Dispatchers.IO) {
            org.classflow.data.local.WidgetDataManager.saveAndUpdate(
                context = context,
                semesterName = semesterName,
                currentWeek = currentWeek,
                isDark = isDark,
                themeMode = appSettings.themeMode,
                courses = activeCourses,
                occurrences = todayOccurrences,
                schedules = activeSchedules,
                sectionTimes = sectionTimes.toList(),
                semesterStartDate = currentSemester.startDate,
                totalWeeks = totalWeeks,
                exceptions = sampleExceptions.toList()
            )
        }
    }

    BackHandler(enabled = selectedTab != NavigationTab.TIMETABLE) {
        vm.selectedTab = NavigationTab.TIMETABLE
    }
    val tabSaveableStateHolder = rememberSaveableStateHolder()
    CompositionLocalProvider(LocalMacPopoverAnchor provides popoverAnchorState) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        val down = event.changes.firstOrNull { it.changedToDown() }
                        if (down != null) {
                            popoverAnchorState.point = down.position
                        }
                    }
                }
            }
    ) {
    AdaptiveAppShell(
        selectedTab = selectedTab,
        showStudyTab = appSettings.enableStudyModule,
        onTabSelected = { vm.selectedTab = it },
        onOpenSettings = { showMacSettingsDialog = true },
        isWallpaperDark = isWallpaperDark
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            org.classflow.ui.components.FocusTopBar(
                vm = vm,
                visible = selectedTab != NavigationTab.STUDY && adaptiveLayout.isExpanded,
                onOpenStudy = { vm.selectedTab = NavigationTab.STUDY }
            )
            Surface(
                color = Color.Transparent,
                modifier = Modifier.fillMaxWidth().weight(1f)
            ) {
            tabSaveableStateHolder.SaveableStateProvider(selectedTab.name) {
            when (selectedTab) {
                NavigationTab.AGENDA -> AgendaScreen(
                    todayOccurrences = todayOccurrences,
                    scheduleEvents = activeSchedules,
                    courses = activeCourses,
                    sectionTimes = sectionTimes,
                    exceptions = sampleExceptions,
                    semesterStartDate = currentSemester.startDate,
                    currentWeek = currentWeek,
                    totalWeeks = totalWeeks,
                    week = vm.agendaSelectedWeek,
                    dayOfWeek = vm.agendaSelectedDayOfWeek,
                    onWeekChange = { vm.agendaSelectedWeek = it },
                    onDayChange = { vm.agendaSelectedDayOfWeek = it },
                    isDark = isDark,
                    isWallpaperDark = isWallpaperDark,
                    showFocusEstimation = appSettings.enableStudyModule,
                    tasks = activeStudyTasks,
                    onToggleTask = { task -> vm.toggleOrUpdateTask(task) },
                    onDeleteTask = { task -> vm.deleteStudyTask(task) },
                    onEditTask = { task ->
                        taskToEdit = task
                        showAddScheduleDialog = true
                    },
                    onAddTask = { task -> vm.addStudyTask(task) },
                    onAddSchedule = { event -> vm.upsertScheduleFromEditor(event) },
                    onCourseClick = { selectedOccurrence = it },
                    onScheduleClick = { evt ->
                        val todayWeekday = java.util.Calendar.getInstance().let {
                            val w = it.get(java.util.Calendar.DAY_OF_WEEK)
                            if (w == java.util.Calendar.SUNDAY) 7 else w - 1
                        }
                        val defaultDate = TimelineProjection.calculateDateString(semesterStartDate = currentSemester.startDate, selectedWeek = currentWeek, dayOfWeek = todayWeekday)
                        val occurrenceDate = if (!evt.startDate.isNullOrBlank()) {
                            evt.startDate
                        } else if (evt.startTime.length >= 10 && evt.startTime.contains("-")) {
                            evt.startTime.substring(0, 10)
                        } else {
                            defaultDate
                        }
                        val rawStart = evt.startTime
                        val startT = when {
                            rawStart.contains("T") -> rawStart.substringAfter("T").take(5)
                            rawStart.contains(" ") -> rawStart.substringAfter(" ").take(5)
                            else -> rawStart
                        }
                        val rawEnd = evt.endTime
                        val endT = when {
                            rawEnd.contains("T") -> rawEnd.substringAfter("T").take(5)
                            rawEnd.contains(" ") -> rawEnd.substringAfter(" ").take(5)
                            else -> rawEnd
                        }
                        val normFreq = TimelineProjection.normalizeFrequency(evt.frequency)
                        selectedOccurrence = TimelineItem(
                            id = "event_${evt.id}",
                            calendarEventId = evt.id,
                            scheduleId = evt.id,
                            title = evt.title,
                            location = evt.location,
                            date = occurrenceDate,
                            dayOfWeek = todayWeekday,
                            startSection = evt.startSection ?: 1,
                            endSection = evt.endSection ?: (evt.startSection ?: 1),
                            startTime = startT,
                            endTime = endT,
                            weekNumber = currentWeek,
                            isCurrentWeek = true,
                            status = OccurrenceStatus.NORMAL,
                            color = evt.color,
                            notes = evt.description,
                            isAllDay = evt.isAllDay,
                            isRecurring = (normFreq != "none") || evt.customWeeks.isNotEmpty() || evt.customDaysOfWeek.size > 1
                        )
                    },
                    onNavigateToTimetable = { vm.selectedTab = NavigationTab.TIMETABLE },
                    onStartFocus = { title, course ->
                        focusTargetTitle = title
                        focusTargetCourse = course
                        autoStartFocus = true
                        vm.selectedTab = NavigationTab.STUDY
                    },
                    precomputedWeekOccurrences = agendaWeekOccurrences
                )

                NavigationTab.TIMETABLE -> TimetableScreen(
                    currentWeek = currentWeek,
                    selectedWeek = selectedWeek,
                    totalWeeks = totalWeeks,
                    semesterName = semesterName,
                    activeSemesterId = activeSemesterId,
                    semestersList = semesters.toList(),
                    semesterStartDate = currentSemester.startDate,
                    occurrences = currentOccurrences,
                    scheduleEvents = activeSchedules,
                    sectionTimes = sectionTimes,
                    cardOpacity = appSettings.cardOpacity,
                    isDark = isDark,
                    isWallpaperDark = isWallpaperDark,
                    appSettings = appSettings,
                    displayMode = vm.timetableDisplayMode,
                    onDisplayModeChange = { vm.timetableDisplayMode = it },
                    topCourseSelections = topCourseSelections.toMap(),
                    onSelectTopCourse = { slotKey, courseId -> vm.selectTopCourse(slotKey, courseId) },
                    onWeekChange = { vm.selectedWeek = it },
                    onSemesterChange = { semesterName = it },
                    onSelectSemester = { sem -> vm.selectSemester(sem) },
                    onCreateSemester = { newSem -> vm.createSemester(newSem) },
                    onUpdateSemester = { updated -> vm.updateSemester(updated) },
                    onDeleteSemester = { targetSem -> vm.deleteSemester(targetSem) },
                    onUpdateSections = { updated -> vm.updateSectionTimes(updated) },
                    onUpdateSectionsForSemester = { semesterId, updated -> vm.updateSectionTimesFor(semesterId, updated) },
                    onCourseClick = { selectedOccurrence = it },
                    onScheduleClick = { evt ->
                        val todayWeekday = java.util.Calendar.getInstance().let {
                            val w = it.get(java.util.Calendar.DAY_OF_WEEK)
                            if (w == java.util.Calendar.SUNDAY) 7 else w - 1
                        }
                        val defaultDate = TimelineProjection.calculateDateString(semesterStartDate = currentSemester.startDate, selectedWeek = selectedWeek, dayOfWeek = todayWeekday)
                        val occurrenceDate = if (!evt.startDate.isNullOrBlank()) {
                            evt.startDate
                        } else if (evt.startTime.length >= 10 && evt.startTime.contains("-")) {
                            evt.startTime.substring(0, 10)
                        } else {
                            defaultDate
                        }
                        val rawStart = evt.startTime
                        val startT = when {
                            rawStart.contains("T") -> rawStart.substringAfter("T").take(5)
                            rawStart.contains(" ") -> rawStart.substringAfter(" ").take(5)
                            else -> rawStart
                        }
                        val rawEnd = evt.endTime
                        val endT = when {
                            rawEnd.contains("T") -> rawEnd.substringAfter("T").take(5)
                            rawEnd.contains(" ") -> rawEnd.substringAfter(" ").take(5)
                            else -> rawEnd
                        }
                        val normFreq = TimelineProjection.normalizeFrequency(evt.frequency)
                        selectedOccurrence = TimelineItem(
                            id = "event_${evt.id}",
                            calendarEventId = evt.id,
                            scheduleId = evt.id,
                            title = evt.title,
                            location = evt.location,
                            date = occurrenceDate,
                            dayOfWeek = todayWeekday,
                            startSection = evt.startSection ?: 1,
                            endSection = evt.endSection ?: (evt.startSection ?: 1),
                            startTime = startT,
                            endTime = endT,
                            weekNumber = selectedWeek,
                            isCurrentWeek = true,
                            status = OccurrenceStatus.NORMAL,
                            color = evt.color,
                            notes = evt.description,
                            isAllDay = evt.isAllDay,
                            isRecurring = (normFreq != "none") || evt.customWeeks.isNotEmpty() || evt.customDaysOfWeek.size > 1
                        )
                    },
                    onAddCourseClick = {
                        addCourseSlotDay = 1
                        addCourseSlotSection = 1
                        showAddCourseDialog = true
                    },
                    onAddScheduleClick = {
                        scheduleToEdit = null
                        taskToEdit = null
                        addScheduleInitialMode = ScheduleItemMode.EVENT
                        addScheduleSlotDay = todayLocal.dayOfWeek.value
                        addScheduleSlotSection = 1
                        showAddScheduleDialog = true
                    },
                    onAddCourseAtSlot = { day, sec ->
                        addCourseSlotDay = day
                        addCourseSlotSection = normalizeSectionForCreate(sec)
                        showAddCourseDialog = true
                    },
                    onAddScheduleAtSlot = { day, sec ->
                        scheduleToEdit = null
                        taskToEdit = null
                        addScheduleInitialMode = ScheduleItemMode.EVENT
                        addScheduleSlotDay = day
                        addScheduleSlotSection = normalizeSectionForCreate(sec)
                        showAddScheduleDialog = true
                    },
                    onImportClick = { type ->
                        when (type) {
                            ImportType.JSON -> importFileLauncher.launch(arrayOf("application/json", "text/json", "*/*"))
                            ImportType.PASTE_JSON -> showPasteImportDialog = true
                            ImportType.CLASSFLOW -> importFileLauncher.launch(arrayOf("application/zip", "application/octet-stream", "*/*"))
                            ImportType.ICS -> importFileLauncher.launch(arrayOf("text/calendar", "text/*", "*/*"))
                        }
                    },
                    onExportClick = { type ->
                        when (type) {
                            ExportType.CLASSFLOW -> {
                                val semestersSnapshot = semesters.toList()
                                val coursesSnapshot = sampleCourses.toList()
                                val schedulesSnapshot = sampleSchedules.toList()
                                val exceptionsSnapshot = sampleExceptions.toList()
                                val settingsSnapshot = SettingsManager.exportSettingsBackupMap(appSettings)
                                ioScope.launch {
                                    val zipBytes = withContext(Dispatchers.IO) {
                                        ClassFlowBackupManager.exportPackageBytes(
                                            semesters = semestersSnapshot,
                                            courses = coursesSnapshot,
                                            exceptions = exceptionsSnapshot,
                                            schedules = schedulesSnapshot,
                                            settings = settingsSnapshot,
                                            studyTasks = vm.studyTasks.toList(),
                                            focusRecords = vm.focusRecords.toList(),
                                            dailyMinutes = vm.dailyMinutesMap.toMap(),
                                            timetableProfiles = vm.timetableProfiles.toList()
                                        )
                                    }
                                    val path = stagePendingExport(context, "classflow", zipBytes)
                                    if (path == null) {
                                        Toast.makeText(context, "生成备份包失败", Toast.LENGTH_SHORT).show()
                                    } else {
                                        deletePendingExport(pendingExportZipPath)
                                        pendingExportZipPath = path
                                        exportZipLauncher.launch("classflow_backup_${System.currentTimeMillis()}.classflow")
                                    }
                                }
                            }
                            ExportType.ICS -> {
                                val semesterSnapshot = currentSemester
                                val coursesSnapshot = activeCourses.toList()
                                val schedulesSnapshot = activeSchedules.toList()
                                val sectionsSnapshot = sectionTimes.toList()
                                val exceptionsSnapshot = sampleExceptions.toList()
                                val semesterNameSnapshot = semesterName
                                ioScope.launch {
                                    val icsText = withContext(Dispatchers.IO) {
                                        ClassFlowBackupManager.generateSemesterICSCalendar(
                                            semester = semesterSnapshot.copy(name = semesterNameSnapshot),
                                            courses = coursesSnapshot,
                                            schedules = schedulesSnapshot,
                                            sectionTimes = sectionsSnapshot,
                                            exceptions = exceptionsSnapshot
                                        )
                                    }
                                    val path = stagePendingExport(
                                        context,
                                        "ics",
                                        icsText.toByteArray(java.nio.charset.StandardCharsets.UTF_8)
                                    )
                                    if (path == null) {
                                        Toast.makeText(context, "生成 ICS 文件失败", Toast.LENGTH_SHORT).show()
                                    } else {
                                        deletePendingExport(pendingExportIcsPath)
                                        pendingExportIcsPath = path
                                        exportIcsLauncher.launch("classflow_schedule_${System.currentTimeMillis()}.ics")
                                    }
                                }
                            }
                        }
                    },
                    onOpenThreeDotsMenu = { showThreeDotsMenu = true }
                )

                NavigationTab.STUDY -> StudyScreen(
                    isWallpaperDark = isWallpaperDark,
                    initialTaskTitle = focusTargetTitle,
                    initialCourseName = focusTargetCourse,
                    autoStart = autoStartFocus,
                    selectedSubTab = vm.studySubTab,
                    onSelectSubTab = { vm.studySubTab = it },
                    onFocusConsumed = { autoStartFocus = false },
                    timerStateProvider = focusTimerProvider,
                    onToggleTimer = { vm.toggleFocusTimer() },
                    onSetFocusMode = { vm.setFocusMode(it) },
                    onSetDuration = { vm.setFocusDuration(it) },
                    onSettleTimer = { vm.settleFocusTimer() },
                    onResetTimer = { vm.resetFocusTimer() },
                    onSelectActiveTask = { vm.setActiveFocusTask(it) },
                    onStartFocusForTask = { vm.startFocusForTask(it) },
                    onAutoStartFocus = { title, courseName -> vm.startFocusFromTitle(title, courseName) },
                    tasks = activeStudyTasks,
                    onAddTask = { task -> vm.addStudyTask(task) },
                    onToggleTask = { task -> vm.toggleOrUpdateTask(task) },
                    onDeleteTask = { task -> vm.deleteStudyTask(task) },
                    onEditTask = { task ->
                        scheduleToEdit = null
                        taskToEdit = task
                        addScheduleInitialMode = ScheduleItemMode.TASK
                        showAddScheduleDialog = true
                    },
                    focusRecords = focusRecords,
                    dailyMinutesMap = dailyMinutesMap,
                    semesterId = activeSemesterId,
                    semesterCourses = activeCourses,
                    availableSections = sectionTimes,
                    totalWeeks = totalWeeks,
                    onClearFocusHistory = {
                        vm.clearFocusHistory()
                    }
                )
            }
            }
            }
        }
    }

        // 3-Dots Quick Actions Menu
        if (showThreeDotsMenu) {
            ThreeDotsMenuDialog(
                currentSettings = appSettings,
                isDark = isDark,
                onDismiss = { showThreeDotsMenu = false },
                onOpenAction = { action ->
                    showThreeDotsMenu = false
                    when (action) {
                        QuickActionSheetType.TIMETABLE_SETTINGS -> showMacSettingsDialog = true
                        QuickActionSheetType.SECTION_TIMES -> showTimetableProfilesDialog = true
                        else -> activeQuickActionSheet = action
                    }
                },
                onToggleTheme = {
                    val nextTheme = if (isDark) "light" else "dark"
                    onUpdateSettings(appSettings.copy(themeMode = nextTheme))
                    showThreeDotsMenu = false
                }
            )
        }

        if (showTimetableProfilesDialog) {
            TimetableProfilesDialog(
                profiles = vm.timetableProfiles,
                activeProfileId = vm.activeProfileId,
                currentSections = sectionTimes,
                onSelectProfile = { vm.selectTimetableProfile(it) },
                onSaveProfile = { vm.saveTimetableProfile(it) },
                onDeleteProfile = { vm.deleteTimetableProfile(it) },
                onDismiss = { showTimetableProfilesDialog = false }
            )
        }

        // Action Sheets opened from 3-dots
        when (activeQuickActionSheet) {
            QuickActionSheetType.SECTION_TIMES -> {
                SectionTimesDialog(
                    sections = sectionTimes,
                    semesterName = semesterName,
                    onUpdateSections = { updated -> vm.updateSectionTimes(updated) },
                    onDismiss = { activeQuickActionSheet = QuickActionSheetType.NONE }
                )
            }
            QuickActionSheetType.TIMETABLE_SETTINGS -> {
                TimetableSettingsDialog(
                    appSettings = appSettings,
                    onUpdateSettings = onUpdateSettings,
                    onSyncSuccess = {
                        reloadAllData()
                    },
                    onDismiss = { activeQuickActionSheet = QuickActionSheetType.NONE }
                )
            }
            QuickActionSheetType.COURSE_LIST -> {
                CourseListDialog(
                    courses = activeCourses,
                    schedules = activeSchedules,
                    tasks = activeStudyTasks,
                    onDeleteCourse = { course ->
                        vm.deleteCourse(course)
                        Toast.makeText(context, "已删除课程「${course.name}」", Toast.LENGTH_SHORT).show()
                    },
                    onDeleteSchedule = { schedule ->
                        vm.deleteSchedule(schedule)
                        Toast.makeText(context, "已删除日程「${schedule.title}」", Toast.LENGTH_SHORT).show()
                    },
                    onDeleteTask = { task ->
                        vm.deleteStudyTask(task)
                        Toast.makeText(context, "已删除待办「${task.title}」", Toast.LENGTH_SHORT).show()
                    },
                    onEditCourse = { course ->
                        courseToEdit = course
                        courseEditOccurrence = null
                        courseEditInitialMode = CourseEditMode.FULL_COURSE
                        showCourseEditDialog = true
                        activeQuickActionSheet = QuickActionSheetType.NONE
                    },
                    onEditSchedule = { schedule ->
                        scheduleToEdit = schedule
                        showAddScheduleDialog = true
                        activeQuickActionSheet = QuickActionSheetType.NONE
                    },
                    onEditTask = { task ->
                        taskToEdit = task
                        showAddScheduleDialog = true
                        activeQuickActionSheet = QuickActionSheetType.NONE
                    },
                    semesterName = currentSemester.name,
                    onAddCourse = {
                        activeQuickActionSheet = QuickActionSheetType.NONE
                        addCourseSlotDay = 1
                        addCourseSlotSection = 1
                        showAddCourseDialog = true
                    },
                    onAddSchedule = {
                        activeQuickActionSheet = QuickActionSheetType.NONE
                        scheduleToEdit = null
                        taskToEdit = null
                        addScheduleInitialMode = ScheduleItemMode.EVENT
                        addScheduleSlotDay = todayLocal.dayOfWeek.value
                        addScheduleSlotSection = 1
                        showAddScheduleDialog = true
                    },
                    onAddTask = {
                        activeQuickActionSheet = QuickActionSheetType.NONE
                        scheduleToEdit = null
                        taskToEdit = null
                        addScheduleInitialMode = ScheduleItemMode.TASK
                        addScheduleSlotDay = todayLocal.dayOfWeek.value
                        addScheduleSlotSection = 1
                        showAddScheduleDialog = true
                    },
                    onToggleTask = { task -> vm.toggleOrUpdateTask(task) },
                    onDismiss = { activeQuickActionSheet = QuickActionSheetType.NONE }
                )
            }
            QuickActionSheetType.APPEARANCE -> {
                TimetableAppearanceDialog(
                    settings = appSettings,
                    isDark = isDark,
                    onUpdateSettings = onUpdateSettings,
                    onDismiss = { activeQuickActionSheet = QuickActionSheetType.NONE }
                )
            }
            QuickActionSheetType.WIDGETS -> {
                WidgetsInfoDialog(
                    onDismiss = { activeQuickActionSheet = QuickActionSheetType.NONE },
                    appSettings = appSettings,
                    onUpdateSettings = onUpdateSettings
                )
            }
            else -> { /* No sheet */ }
        }

        // macOS-grade Preferences Hub
        if (showMacSettingsDialog) {
            MacSettingsDialog(
                appSettings = appSettings,
                sectionTimes = sectionTimes,
                courses = activeCourses,
                schedules = activeSchedules,
                exceptions = sampleExceptions,
                semesters = semesters,
                timetableProfiles = vm.timetableProfiles.toList(),
                activeProfileId = vm.activeProfileId,
                focusRecordCount = focusRecords.size,
                isDark = isDark,
                onUpdateSettings = onUpdateSettings,
                onSyncSuccess = {
                    reloadAllData()
                },
                bandPushStatus = bandPushStatus,
                onPushBand = { requestBandPush() },
                onUpdateSections = { updated -> vm.updateSectionTimes(updated) },
                onDeleteCourse = { course -> vm.deleteCourse(course) },
                onImportRequest = { type ->
                    showMacSettingsDialog = false
                    when (type) {
                        ImportType.JSON -> importFileLauncher.launch(arrayOf("application/json", "text/json", "*/*"))
                        ImportType.PASTE_JSON -> showPasteImportDialog = true
                        ImportType.CLASSFLOW -> importFileLauncher.launch(arrayOf("application/zip", "application/octet-stream", "*/*"))
                        ImportType.ICS -> importFileLauncher.launch(arrayOf("text/calendar", "text/*", "*/*"))
                    }
                },
                onExportRequest = { isClassFlow ->
                    showMacSettingsDialog = false
                    if (isClassFlow) {
                        val semestersSnapshot = semesters.toList()
                        val coursesSnapshot = sampleCourses.toList()
                        val exceptionsSnapshot = sampleExceptions.toList()
                        val schedulesSnapshot = sampleSchedules.toList()
                        val settingsSnapshot = SettingsManager.exportSettingsBackupMap(appSettings)
                        ioScope.launch {
                            val zipBytes = withContext(Dispatchers.IO) {
                                ClassFlowBackupManager.exportPackageBytes(
                                    semesters = semestersSnapshot,
                                    courses = coursesSnapshot,
                                    exceptions = exceptionsSnapshot,
                                    schedules = schedulesSnapshot,
                                    settings = settingsSnapshot,
                                    studyTasks = vm.studyTasks.toList(),
                                    focusRecords = vm.focusRecords.toList(),
                                    dailyMinutes = vm.dailyMinutesMap.toMap(),
                                    timetableProfiles = vm.timetableProfiles.toList()
                                )
                            }
                            val path = stagePendingExport(context, "classflow", zipBytes)
                            if (path == null) {
                                Toast.makeText(context, "生成备份包失败", Toast.LENGTH_SHORT).show()
                            } else {
                                deletePendingExport(pendingExportZipPath)
                                pendingExportZipPath = path
                                exportZipLauncher.launch("classflow_backup_${System.currentTimeMillis()}.classflow")
                            }
                        }
                    } else {
                        val semesterSnapshot = currentSemester
                        val coursesSnapshot = activeCourses.toList()
                        val schedulesSnapshot = activeSchedules.toList()
                        val sectionsSnapshot = sectionTimes.toList()
                        val exceptionsSnapshot = sampleExceptions.toList()
                        val semesterNameSnapshot = semesterName
                        ioScope.launch {
                            val icsText = withContext(Dispatchers.IO) {
                                ClassFlowBackupManager.generateSemesterICSCalendar(
                                    semester = semesterSnapshot.copy(name = semesterNameSnapshot),
                                    courses = coursesSnapshot,
                                    schedules = schedulesSnapshot,
                                    sectionTimes = sectionsSnapshot,
                                    exceptions = exceptionsSnapshot
                                )
                            }
                            val path = stagePendingExport(
                                context,
                                "ics",
                                icsText.toByteArray(java.nio.charset.StandardCharsets.UTF_8)
                            )
                            if (path == null) {
                                Toast.makeText(context, "生成 ICS 文件失败", Toast.LENGTH_SHORT).show()
                            } else {
                                deletePendingExport(pendingExportIcsPath)
                                pendingExportIcsPath = path
                                exportIcsLauncher.launch("classflow_schedule_${System.currentTimeMillis()}.ics")
                            }
                        }
                    }
                },
                onClearFocusHistory = {
                    vm.clearFocusHistory()
                },
                onSelectTimetableProfile = { profile -> vm.selectTimetableProfile(profile) },
                onSaveTimetableProfile = { profile -> vm.saveTimetableProfile(profile) },
                onDeleteTimetableProfile = { profile -> vm.deleteTimetableProfile(profile) },
                onRequestAppearance = {
                    showMacSettingsDialog = false
                    activeQuickActionSheet = QuickActionSheetType.APPEARANCE
                },
                onRequestProfiles = {
                    showMacSettingsDialog = false
                    showTimetableProfilesDialog = true
                },
                initialCategory = vm.selectedSettingsCategory,
                onCategoryChange = { vm.selectedSettingsCategory = it },
                onDismiss = { showMacSettingsDialog = false }
            )
        }

        // Add Course Dialog
        if (showAddCourseDialog) {
            val existingNames = activeCourses.map { it.name }.distinct()
            val existingTeachers = activeCourses.mapNotNull { it.teacher }.distinct()
            val existingClassrooms = activeCourses.flatMap { it.schedules }.mapNotNull { it.classroom }.distinct()

            CourseAddDialog(
                semesterId = activeSemesterId,
                initialDayOfWeek = addCourseSlotDay,
                initialStartSection = addCourseSlotSection,
                initialEndSection = nextSectionForCreate(addCourseSlotSection),
                totalWeeks = currentSemester?.totalWeeks ?: 20,
                availableSections = sectionTimes,
                existingCourseNames = existingNames,
                existingTeachers = existingTeachers,
                existingClassrooms = existingClassrooms,
                isDark = isDark,
                onDismiss = { showAddCourseDialog = false },
                onSaveCourse = { newCourse ->
                    vm.addCourse(newCourse)
                    showAddCourseDialog = false
                    Toast.makeText(context, "已成功添加课程「${newCourse.name}」", Toast.LENGTH_SHORT).show()
                }
            )
        }

        // Add / Edit Schedule & Task Dialog
        if (showAddScheduleDialog) {
            ScheduleAddDialog(
                initialDate = TimelineProjection.calculateDateString(
                    currentSemester.startDate, selectedWeek, addScheduleSlotDay
                ),
                initialDayOfWeek = addScheduleSlotDay,
                initialSection = addScheduleSlotSection,
                maxWeeks = currentSemester?.totalWeeks ?: 20,
                initialEvent = scheduleToEdit,
                initialTask = taskToEdit,
                initialMode = addScheduleInitialMode,
                showFocusEstimation = appSettings.enableStudyModule,
                availableSections = sectionTimes,
                courses = activeCourses,
                semesterId = activeSemesterId,
                isDark = isDark,
                onDismiss = {
                    showAddScheduleDialog = false
                    scheduleToEdit = null
                    taskToEdit = null
                    addScheduleInitialMode = ScheduleItemMode.EVENT
                },
                onSaveSchedule = { savedSchedule ->
                    vm.upsertScheduleFromEditor(savedSchedule)
                    showAddScheduleDialog = false
                    scheduleToEdit = null
                    addScheduleInitialMode = ScheduleItemMode.EVENT
                    Toast.makeText(context, "已保存日程「${savedSchedule.title}」", Toast.LENGTH_SHORT).show()
                },
                onSaveTask = { savedTask ->
                    vm.upsertTask(savedTask.copy(semesterId = activeSemesterId))
                    showAddScheduleDialog = false
                    taskToEdit = null
                    addScheduleInitialMode = ScheduleItemMode.EVENT
                    Toast.makeText(context, "已保存待办「${savedTask.title}」", Toast.LENGTH_SHORT).show()
                }
            )
        }

        // Course & Event Inspection Bottom Sheet
        selectedOccurrence?.let { occurrence ->
            CourseDetailBottomSheet(
                item = occurrence,
                isDark = isDark,
                enableStudyModule = appSettings.enableStudyModule,
                showsSections = occurrence.startSection > 0 && (
                    occurrence.calendarEventId == null ||
                        activeSchedules.firstOrNull { it.id == occurrence.calendarEventId }?.timeMode == "sections"
                    ),
                onDismiss = { selectedOccurrence = null },
                onEditCourse = {
                    if (occurrence.calendarEventId != null || occurrence.courseId == null) {
                        val eventId = occurrence.calendarEventId ?: occurrence.scheduleId
                        val event = sampleSchedules.find { it.id == eventId }
                        if (event != null) {
                            scheduleToEdit = event
                            showAddScheduleDialog = true
                        }
                    } else {
                        val found = sampleCourses.find { it.id == occurrence.courseId }
                        courseToEdit = found ?: Course(
                            id = occurrence.courseId ?: UUID.randomUUID().toString(),
                            semesterId = activeSemesterId,
                            name = occurrence.title,
                            teacher = occurrence.teacher,
                            color = occurrence.color,
                            notes = occurrence.notes,
                            schedules = listOf(
                                CourseSchedule(
                                    id = occurrence.scheduleId ?: UUID.randomUUID().toString(),
                                    courseId = occurrence.courseId,
                                    dayOfWeek = occurrence.dayOfWeek,
                                    startSection = occurrence.startSection,
                                    endSection = occurrence.endSection,
                                    classroom = occurrence.location,
                                    teacher = occurrence.teacher,
                                    customStartTime = occurrence.startTime,
                                    customEndTime = occurrence.endTime
                                )
                            )
                        )
                        courseEditOccurrence = occurrence
                        courseEditInitialMode = CourseEditMode.FULL_COURSE
                        showCourseEditDialog = true
                    }
                    selectedOccurrence = null
                },
                onStartFocus = { title, location ->
                    if (appSettings.enableStudyModule) {
                        focusTargetTitle = title
                        focusTargetCourse = title
                        autoStartFocus = true
                        vm.selectedTab = NavigationTab.STUDY
                    }
                },
                onRescheduleCourse = {
                    val found = sampleCourses.find { it.id == occurrence.courseId }
                    if (found != null) {
                        courseToEdit = found
                        courseEditOccurrence = occurrence
                        courseEditInitialMode = CourseEditMode.SINGLE_OCCURRENCE
                        showCourseEditDialog = true
                    }
                },
                anchorPoint = popoverAnchorState.point,
                anchorRect = popoverAnchorState.bounds,
                onDeleteCourse = { scope ->
                    val isEvent = occurrence.calendarEventId != null || occurrence.courseId == null
                    val schedId = occurrence.scheduleId ?: occurrence.calendarEventId

                    if (isEvent) {
                        val targetEventId = occurrence.calendarEventId ?: occurrence.scheduleId
                        when (scope) {
                            EditingScope.THIS_ONLY -> {
                                if (targetEventId != null) {
                                    val index = sampleSchedules.indexOfFirst { it.id == targetEventId }
                                    if (index >= 0) {
                                        val event = sampleSchedules[index]
                                        sampleSchedules[index] = event.copy(excludedDates = (event.excludedDates + (occurrence.recurrenceOriginDate ?: occurrence.date)).distinct().sorted())
                                        CourseDataManager.saveSchedules(context, sampleSchedules.toList())
                                    }
                                }
                            }
                            EditingScope.THIS_AND_FUTURE -> {
                                val event = sampleSchedules.find { targetEventId != null && it.id.equals(targetEventId, true) }
                                if (event != null && targetEventId != null) {
                                    val startDStr = event.startDate ?: event.startTime.split("T").firstOrNull() ?: occurrence.date
                                    fun removeWholeEvent() {
                                        sampleSchedules.removeAll { it.id.equals(targetEventId, true) }
                                        vm.removeExceptionsWithTombstones { it.scheduleId.equals(targetEventId, true) }
                                        org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                        org.classflow.data.local.CourseDataManager.addTombstone(context, targetEventId, "calendarEvent")
                                    }
                                    if (occurrence.date <= startDStr) {
                                        removeWholeEvent()
                                    } else {
                                        val curDate = try { java.time.LocalDate.parse(occurrence.date) } catch (e: Exception) { null }
                                        if (curDate != null) {
                                            val prevDateStr = curDate.minusDays(1).toString()
                                            val updatedWeeks = if (event.customWeeks.isNotEmpty()) {
                                                val curWeek = occurrence.weekNumber
                                                event.customWeeks.filter { it < curWeek }
                                            } else {
                                                event.customWeeks
                                            }
                                            if (event.customWeeks.isNotEmpty() && updatedWeeks.isEmpty()) {
                                                removeWholeEvent()
                                            } else {
                                                val updatedEvent = event.copy(
                                                    endDate = prevDateStr,
                                                    endRepeatType = "untilDate",
                                                    endRepeatUntil = prevDateStr,
                                                    customWeeks = updatedWeeks
                                                )
                                                val idx = sampleSchedules.indexOfFirst { it.id.equals(targetEventId, true) }
                                                if (idx >= 0) {
                                                    sampleSchedules[idx] = updatedEvent
                                                    org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                                }
                                                vm.removeExceptionsWithTombstones {
                                                    it.scheduleId.equals(targetEventId, true) && it.originalDate >= occurrence.date
                                                }
                                            }
                                        } else {
                                            removeWholeEvent()
                                        }
                                    }
                                }
                            }
                            EditingScope.ALL -> {
                                sampleSchedules.removeAll { targetEventId != null && it.id.equals(targetEventId, true) }
                                vm.removeExceptionsWithTombstones { targetEventId != null && it.scheduleId.equals(targetEventId, true) }
                                org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                if (targetEventId != null) {
                                    org.classflow.data.local.CourseDataManager.addTombstone(context, targetEventId, "calendarEvent")
                                }
                            }
                        }
                        selectedOccurrence = null
                        Toast.makeText(context, "已删除日程「${occurrence.title}」", Toast.LENGTH_SHORT).show()
                    } else {
                        // Course deletion
                        when (scope) {
                            EditingScope.THIS_ONLY -> {
                                if (schedId != null) {
                                    val ex = ScheduleException(
                                        id = UUID.randomUUID().toString(),
                                        scheduleId = schedId,
                                        originalDate = occurrence.date,
                                        type = ExceptionType.CANCEL,
                                        reason = "单次删除"
                                    )
                                    vm.upsertExceptionsWithTombstones(listOf(ex))
                                }
                                selectedOccurrence = null
                                Toast.makeText(context, "已删除第 ${occurrence.weekNumber} 周「${occurrence.title}」课时", Toast.LENGTH_SHORT).show()
                            }
                            EditingScope.THIS_AND_FUTURE -> {
                                val course = sampleCourses.find { it.id == occurrence.courseId }
                                if (course != null && schedId != null) {
                                    val currentWeekNum = occurrence.weekNumber.coerceAtLeast(1)
                                    val totalWeeks = currentSemester.totalWeeks.coerceAtLeast(1)
                                    val updatedSchedules = course.schedules.mapNotNull { s ->
                                        if (s.id.equals(schedId, true)) {
                                            ScheduleMutationCoordinator.truncateBefore(s, currentWeekNum, totalWeeks)
                                        } else {
                                            s
                                        }
                                    }
                                    val courseScheduleIds = course.schedules.map { it.id.lowercase() }.toSet()

                                    if (updatedSchedules.isEmpty()) {
                                        sampleCourses.removeAll { it.id == course.id }
                                        org.classflow.data.local.CourseDataManager.addTombstone(context, course.id, "course")
                                        course.schedules.forEach { s ->
                                            org.classflow.data.local.CourseDataManager.addTombstone(context, s.id, "schedule")
                                        }
                                        vm.removeExceptionsWithTombstones { it.scheduleId.lowercase() in courseScheduleIds }
                                    } else {
                                        val retainedIds = updatedSchedules.map { it.id.lowercase() }.toSet()
                                        val removedScheds = course.schedules.filter { it.id.lowercase() !in retainedIds }
                                        removedScheds.forEach { removed ->
                                            org.classflow.data.local.CourseDataManager.addTombstone(context, removed.id, "schedule")
                                            vm.removeExceptionsWithTombstones { it.scheduleId.equals(removed.id, true) }
                                        }
                                        // Retained schedules keep only weeks before the cutoff; drop future exceptions too.
                                        val weekStart = TimelineProjection.calculateDateString(
                                            currentSemester.startDate, currentWeekNum, 1
                                        )
                                        vm.removeExceptionsWithTombstones {
                                            it.scheduleId.equals(schedId, true) && it.originalDate >= weekStart
                                        }
                                        val updatedCourse = course.copy(schedules = updatedSchedules)
                                        val idx = sampleCourses.indexOfFirst { it.id == course.id }
                                        if (idx >= 0) {
                                            sampleCourses[idx] = updatedCourse
                                        }
                                    }
                                    org.classflow.data.local.CourseDataManager.saveCourses(context, sampleCourses)
                                }
                                selectedOccurrence = null
                                Toast.makeText(context, "已删除本次及随后所有「${occurrence.title}」课时", Toast.LENGTH_SHORT).show()
                            }
                            EditingScope.ALL -> {
                                val cId = occurrence.courseId
                                val targetCourse = sampleCourses.find { it.id == cId }
                                val courseScheduleIds = targetCourse?.schedules?.map { it.id.lowercase() }.orEmpty().toSet() +
                                    listOfNotNull(schedId?.lowercase())
                                sampleCourses.removeAll { it.id == cId }
                                org.classflow.data.local.CourseDataManager.addTombstone(context, cId, "course")
                                targetCourse?.schedules?.forEach { s ->
                                    org.classflow.data.local.CourseDataManager.addTombstone(context, s.id, "schedule")
                                }
                                vm.removeExceptionsWithTombstones { it.scheduleId.lowercase() in courseScheduleIds }
                                org.classflow.data.local.CourseDataManager.saveCourses(context, sampleCourses)
                                selectedOccurrence = null
                                Toast.makeText(context, "已彻底删除课程「${occurrence.title}」", Toast.LENGTH_SHORT).show()
                            }
                        }
                    }
                },
                onCancelCourse = { _ ->
                    val cancelScheduleId = occurrence.scheduleId ?: occurrence.calendarEventId
                    if (!cancelScheduleId.isNullOrBlank()) {
                        val isCancelled = occurrence.status == OccurrenceStatus.CANCELLED
                        if (isCancelled) {
                            vm.removeExceptionsWithTombstones {
                                it.scheduleId.equals(cancelScheduleId, true) &&
                                    it.originalDate == occurrence.date && it.type == ExceptionType.CANCEL
                            }
                            Toast.makeText(context, "已恢复正常上课/进行", Toast.LENGTH_SHORT).show()
                        } else {
                            val ex = ScheduleException(
                                id = UUID.randomUUID().toString(),
                                scheduleId = cancelScheduleId,
                                originalDate = occurrence.date,
                                type = ExceptionType.CANCEL,
                                reason = "停课"
                            )
                            vm.upsertExceptionsWithTombstones(listOf(ex))
                            Toast.makeText(context, "第 ${occurrence.weekNumber} 周已设为停课", Toast.LENGTH_SHORT).show()
                        }
                    }
                    selectedOccurrence = null
                }
            )
        }

        // Course Edit Dialog (1:1 macOS-grade parity)
        if (showCourseEditDialog && courseToEdit != null) {
            val existingNames = sampleCourses.map { it.name }.distinct()
            val existingTeachers = sampleCourses.mapNotNull { it.teacher }.distinct()
            val existingClassrooms = sampleCourses.flatMap { it.schedules }.mapNotNull { it.classroom }.distinct()

            CourseEditDialog(
                course = courseToEdit!!,
                totalWeeks = currentSemester?.totalWeeks ?: 20,
                availableSections = sectionTimes,
                existingCourseNames = existingNames,
                existingTeachers = existingTeachers,
                existingClassrooms = existingClassrooms,
                isDark = isDark,
                onDismiss = {
                    showCourseEditDialog = false
                    courseToEdit = null
                    courseEditOccurrence = null
                    courseEditInitialMode = CourseEditMode.FULL_COURSE
                },
                onSaveCourse = { updatedCourse ->
                    vm.updateCourse(updatedCourse)
                    showCourseEditDialog = false
                    courseToEdit = null
                    courseEditOccurrence = null
                    courseEditInitialMode = CourseEditMode.FULL_COURSE
                    Toast.makeText(context, "课程「${updatedCourse.name}」已更新！", Toast.LENGTH_SHORT).show()
                },
                occurrence = courseEditOccurrence,
                initialMode = courseEditInitialMode,
                onApplyMutation = { scope, day, start, end, room ->
                    val occ = courseEditOccurrence
                    val originalCourse = courseToEdit
                    if (occ != null && originalCourse != null) {
                        val scheduleId = occ.scheduleId
                        if (scheduleId != null) {
                            val result = ScheduleMutationCoordinator.applyMutation(
                                course = originalCourse,
                                scheduleId = scheduleId,
                                scope = scope,
                                currentWeek = occ.weekNumber.coerceAtLeast(1),
                                totalWeeks = currentSemester.totalWeeks,
                                occurrenceDate = occ.date,
                                updatedDayOfWeek = day,
                                updatedStartSection = start,
                                updatedEndSection = end,
                                updatedClassroom = room
                            )
                            if (result.updatedCourse != originalCourse) {
                                vm.updateCourse(result.updatedCourse)
                            }
                            if (result.newExceptions.isNotEmpty()) {
                                vm.upsertExceptionsWithTombstones(result.newExceptions)
                            }
                            val message = when (scope) {
                                EditingScope.THIS_ONLY -> "已调整本次课程安排"
                                EditingScope.THIS_AND_FUTURE -> "已更新本次及后续课程安排"
                                EditingScope.ALL -> "已更新整学期课程安排"
                            }
                            Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
                        }
                    }
                    showCourseEditDialog = false
                    courseToEdit = null
                    courseEditOccurrence = null
                    courseEditInitialMode = CourseEditMode.FULL_COURSE
                }
            )
        }

        // Paste JSON Import Dialog
        if (showPasteImportDialog) {
            PasteJSONImportDialog(
                isDark = isDark,
                semesterId = activeSemesterId,
                onDismiss = { showPasteImportDialog = false; pastedJsonPrefill = null },
                onImportSuccess = { importedCourses, _, parsedSections ->
                    val activeIdSnapshot = activeSemesterId
                    val existingCoursesSnapshot = vm.courses.toList()
                    val semestersSnapshot = vm.semesters.toList()
                    showPasteImportDialog = false
                    pastedJsonPrefill = null
                    ioScope.launch {
                        val outcome = withContext(Dispatchers.IO) {
                            runCatching {
                                val mapped = importedCourses.map { it.copy(semesterId = activeIdSnapshot) }
                                CourseDataManager.clearTombstonesForIds(
                                    context,
                                    mapped.flatMap { c -> listOf(c.id) + c.schedules.map { it.id } }
                                )
                                CourseDataManager.saveCourses(context, existingCoursesSnapshot + mapped)
                                if (!parsedSections.isNullOrEmpty()) {
                                    val idx = semestersSnapshot.indexOfFirst { it.id == activeIdSnapshot }
                                    if (idx >= 0) {
                                        val current = semestersSnapshot[idx]
                                        val sortedSections = parsedSections.sortedBy { it.section }
                                        val newEnd = runCatching {
                                            java.time.LocalDate.parse(current.startDate.take(10))
                                                .plusWeeks(maxOf(1, current.totalWeeks).toLong()).toString()
                                        }.getOrDefault(current.endDate)
                                        val updatedSemesters = semestersSnapshot.toMutableList().apply {
                                            this[idx] = current.copy(sections = sortedSections, endDate = newEnd)
                                        }
                                        CourseDataManager.saveSemesters(context, updatedSemesters)
                                        CourseDataManager.saveSectionTimes(context, sortedSections)
                                    }
                                }
                            }
                        }
                        if (outcome.isSuccess) {
                            vm.reloadAllAsync()
                            Toast.makeText(context, "成功导入 ${importedCourses.size} 门课程！", Toast.LENGTH_SHORT).show()
                        } else {
                            Toast.makeText(
                                context,
                                "导入失败：${outcome.exceptionOrNull()?.message ?: "写入失败"}",
                                Toast.LENGTH_LONG
                            ).show()
                        }
                    }
                },
                initialText = pastedJsonPrefill.orEmpty()
            )
        }

        // File Import Dialog
        if (showFileImportDialog) {
            FileImportDialog(
                isDark = isDark,
                onDismiss = { showFileImportDialog = false },
                onPickFile = {
                    showFileImportDialog = false
                    importFileLauncher.launch(arrayOf("*/*", "application/zip", "text/calendar"))
                },
                onImportDemo = {
                    val demoCourse = Course(
                        id = "c_phy_${System.currentTimeMillis()}",
                        semesterId = activeSemesterId,
                        name = "大学物理实验",
                        teacher = "赵教授",
                        color = "#EA4335",
                        schedules = listOf(
                            CourseSchedule(
                                dayOfWeek = 4,
                                startSection = 5,
                                endSection = 6,
                                classroom = "物理实验楼 204",
                                weekPattern = WeekPatternType.ALL,
                                customWeeks = (1..16).toList()
                            )
                        )
                    )
                    vm.addCourse(demoCourse)
                    showFileImportDialog = false
                    Toast.makeText(context, "已从备份恢复示例课程！", Toast.LENGTH_SHORT).show()
                }
            )
        }

        // Import Preview Dialog
        pendingImportPreview?.let { preview ->
            ImportPreviewDialog(
                preview = preview,
                existingCourseNames = activeCourses.map { it.name },
                isDark = isDark,
                onDismiss = { pendingImportPreview = null },
                onConfirm = { mode ->
                    val pending = pendingImportPreview
                    pendingImportPreview = null
                    if (pending != null) {
                        val isIcs = pending.kind == ImportArchiveKind.ICS
                        ioScope.launch {
                            val outcome = runCatching {
                                applyImportedContent(pending.result, isIcs, mode)
                            }
                            outcome.onSuccess {
                                val message = when {
                                    isIcs -> "已成功导入 ${pending.result.courses.size} 门课程与 ${pending.result.schedules.size} 项日程！"
                                    mode == ClassFlowImportMode.REPLACE ->
                                        "已覆盖导入 .classflow 备份包（包含 ${pending.result.courses.size} 门课程）！"
                                    else -> "成功合并导入 .classflow 备份包（包含 ${pending.result.courses.size} 门课程）！"
                                }
                                Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
                            }.onFailure {
                                Toast.makeText(context, "导入写入失败: ${it.message}", Toast.LENGTH_SHORT).show()
                            }
                        }
                    }
                }
            )
        }

        // Export Dialog
        if (showExportDialog) {
            ExportContentDialog(
                title = exportTitle,
                content = exportContent,
                isDark = isDark,
                onDismiss = { showExportDialog = false },
                onCopy = {
                    clipboardManager.setText(AnnotatedString(exportContent))
                    Toast.makeText(context, "已复制到剪贴板！", Toast.LENGTH_SHORT).show()
                },
                onShare = {
                    val sendIntent = Intent().apply {
                        action = Intent.ACTION_SEND
                        putExtra(Intent.EXTRA_TEXT, exportContent)
                        type = "text/plain"
                    }
                    val shareIntent = Intent.createChooser(sendIntent, exportTitle)
                    context.startActivity(shareIntent)
                }
            )
        }
    }
    }
}
