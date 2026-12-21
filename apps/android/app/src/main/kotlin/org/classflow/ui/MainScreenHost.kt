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
import kotlinx.coroutines.withContext
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.ClassFlowImportMode
import org.classflow.data.local.ClassFlowImportPlanner
import org.classflow.data.local.ClassFlowImportResult
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.ScheduleMutationCoordinator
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
import androidx.compose.runtime.saveable.rememberSaveable
import org.classflow.ui.components.AdaptiveLayoutProvider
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

@Composable
fun MainScreenHost(
    vm: ClassFlowViewModel,
    isDark: Boolean,
    isWallpaperDark: Boolean,
    targetTab: NavigationTab? = null,
    widgetTarget: Pair<String, Int>? = null,
    onWidgetTargetConsumed: () -> Unit = {},
    onTargetTabConsumed: () -> Unit = {}
) {
    val context = LocalContext.current
    val clipboardManager = LocalClipboardManager.current
    val appSettings = vm.appSettings
    val onUpdateSettings: (AppSettings) -> Unit = { vm.updateSettings(it) }

    val selectedTab = vm.selectedTab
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
    val currentWeek = remember(currentSemester.startDate, totalWeeks) {
        TimelineProjection.calculateCurrentWeek(currentSemester.startDate, totalWeeks)
    }
    val selectedWeek = vm.selectedWeek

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
    var showTimetableProfilesDialog by remember { mutableStateOf(false) }
    var pastedJsonPrefill by remember { mutableStateOf<String?>(null) }

    // Course Edit State
    var courseToEdit by remember { mutableStateOf<Course?>(null) }
    var courseEditOccurrence by remember { mutableStateOf<TimelineItem?>(null) }
    var courseEditInitialMode by remember { mutableStateOf(CourseEditMode.FULL_COURSE) }
    var showCourseEditDialog by remember { mutableStateOf(false) }

    // Schedule & Task Edit State
    var scheduleToEdit by remember { mutableStateOf<CalendarEvent?>(null) }
    var taskToEdit by remember { mutableStateOf<org.classflow.data.model.StudyTask?>(null) }

    val sectionTimes = vm.sectionTimes
    val sampleCourses = vm.courses
    val sampleSchedules = vm.schedules
    val sampleExceptions = vm.exceptions
    val importZoneId = runCatching { java.time.ZoneId.of(currentSemester.timeZone) }
        .getOrDefault(java.time.ZoneId.systemDefault())

    fun applyImportedContent(result: ClassFlowImportResult, isIcs: Boolean, mode: ClassFlowImportMode) {
        if (isIcs) {
            if (result.courses.isNotEmpty()) {
                sampleCourses.addAll(result.courses.map { it.copy(semesterId = activeSemesterId) })
                CourseDataManager.saveCourses(context, sampleCourses)
            }
            if (result.schedules.isNotEmpty()) {
                result.schedules.forEach { imported ->
                    val index = sampleSchedules.indexOfFirst { it.id.equals(imported.id, true) }
                    if (index >= 0) {
                        sampleSchedules[index] = sampleSchedules[index].copy(
                            excludedDates = (sampleSchedules[index].excludedDates + imported.excludedDates).distinct().sorted()
                        )
                    } else {
                        sampleSchedules.add(imported)
                    }
                }
                CourseDataManager.saveSchedules(context, sampleSchedules)
            }
        } else {
            val plan = ClassFlowImportPlanner.plan(
                currentSemesters = semesters.toList(),
                currentCourses = sampleCourses.toList(),
                currentSchedules = sampleSchedules.toList(),
                currentExceptions = sampleExceptions.toList(),
                result = result,
                mode = mode
            )
            plan.removedCourseIds.forEach { CourseDataManager.addTombstone(context, it, "course") }
            plan.removedScheduleIds.forEach { CourseDataManager.addTombstone(context, it, "schedule") }
            plan.removedSemesterIds.forEach { CourseDataManager.addTombstone(context, it, "semester") }
            plan.removedExceptionIds.forEach { CourseDataManager.addTombstone(context, it, "exception") }
            plan.removedEventIds.forEach { CourseDataManager.addTombstone(context, it, "calendarEvent") }

            semesters.clear()
            semesters.addAll(plan.semesters)
            CourseDataManager.saveSemesters(context, semesters)

            sampleCourses.clear()
            sampleCourses.addAll(plan.courses)
            CourseDataManager.saveCourses(context, sampleCourses)

            sampleSchedules.clear()
            sampleSchedules.addAll(plan.schedules)
            CourseDataManager.saveSchedules(context, sampleSchedules)

            sampleExceptions.clear()
            sampleExceptions.addAll(plan.exceptions)
            CourseDataManager.saveExceptions(context, sampleExceptions)

            val active = semesters.find { it.isCurrent } ?: semesters.firstOrNull()
            if (active != null) {
                semesterName = active.name
            }
        }
        vm.reloadAll()
    }

    // Import / Export Dialogs & SAF Launchers
    var showPasteImportDialog by remember { mutableStateOf(false) }
    var showFileImportDialog by remember { mutableStateOf(false) }
    var pendingImportPreview by remember { mutableStateOf<PendingImportPreview?>(null) }
    var showExportDialog by remember { mutableStateOf(false) }
    var exportContent by remember { mutableStateOf("") }
    var exportTitle by remember { mutableStateOf("") }

    var pendingExportBytes by remember { mutableStateOf<ByteArray?>(null) }
    val exportZipLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/zip")
    ) { uri: Uri? ->
        if (uri != null && pendingExportBytes != null) {
            try {
                context.contentResolver.openOutputStream(uri)?.use { os ->
                    os.write(pendingExportBytes!!)
                }
                Toast.makeText(context, "已成功导出 ClassFlow 完整备份包！", Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                Toast.makeText(context, "导出写入失败: ${e.message}", Toast.LENGTH_SHORT).show()
            } finally {
                pendingExportBytes = null
            }
        }
    }

    var pendingExportIcs by remember { mutableStateOf<String?>(null) }
    val exportIcsLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("text/calendar")
    ) { uri: Uri? ->
        if (uri != null && pendingExportIcs != null) {
            try {
                context.contentResolver.openOutputStream(uri)?.use { os ->
                    os.write(pendingExportIcs!!.toByteArray(java.nio.charset.StandardCharsets.UTF_8))
                }
                Toast.makeText(context, "已成功导出 .ics 日历文件！", Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                Toast.makeText(context, "导出写入失败: ${e.message}", Toast.LENGTH_SHORT).show()
            } finally {
                pendingExportIcs = null
            }
        }
    }

    val importFileLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            try {
                val path = uri.path?.lowercase() ?: ""
                val uriText = uri.toString().lowercase()
                val mime = runCatching { context.contentResolver.getType(uri) }.getOrNull().orEmpty().lowercase()
                val displayName = runCatching {
                    context.contentResolver.query(
                        uri,
                        arrayOf(android.provider.OpenableColumns.DISPLAY_NAME),
                        null, null, null
                    )?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
                }.getOrNull()?.lowercase().orEmpty()
                val isJson = path.endsWith(".json") || uriText.endsWith(".json") ||
                    displayName.endsWith(".json") || mime.contains("json")
                val isIcs = path.endsWith(".ics") || uriText.endsWith(".ics") ||
                    displayName.endsWith(".ics") || mime.contains("calendar")
                if (isJson) {
                    val raw = context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                    if (!raw.isNullOrBlank()) {
                        pastedJsonPrefill = raw
                        showPasteImportDialog = true
                    } else {
                        Toast.makeText(context, "JSON 文件为空", Toast.LENGTH_SHORT).show()
                    }
                } else context.contentResolver.openInputStream(uri)?.use { stream ->
                    if (isIcs) {
                        val result = ClassFlowBackupManager.importICS(stream, importZoneId)
                        if (result.courses.isNotEmpty() || result.schedules.isNotEmpty()) {
                            pendingImportPreview = PendingImportPreview(ImportArchiveKind.ICS, result)
                        } else {
                            Toast.makeText(context, "日历文件中未找到有效事件", Toast.LENGTH_SHORT).show()
                        }
                    } else {
                        try {
                            val result = ClassFlowBackupManager.importPackageZip(stream)
                            if (result.courses.isNotEmpty() || result.semesters.isNotEmpty() || result.exceptions.isNotEmpty() || result.schedules.isNotEmpty()) {
                                pendingImportPreview = PendingImportPreview(ImportArchiveKind.CLASSFLOW, result)
                            } else {
                                Toast.makeText(context, "备份包中未发现有效数据", Toast.LENGTH_SHORT).show()
                            }
                        } catch (zipErr: Exception) {
                            context.contentResolver.openInputStream(uri)?.use { fallbackStream ->
                                val icsResult = ClassFlowBackupManager.importICS(fallbackStream, importZoneId)
                                if (icsResult.courses.isNotEmpty() || icsResult.schedules.isNotEmpty()) {
                                    pendingImportPreview = PendingImportPreview(ImportArchiveKind.ICS, icsResult)
                                } else {
                                    Toast.makeText(context, "解析文件失败: ${zipErr.message}", Toast.LENGTH_SHORT).show()
                                }
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                Toast.makeText(context, "读取文件失败: ${e.message}", Toast.LENGTH_SHORT).show()
            }
        }
    }

    var showAddCourseDialog by remember { mutableStateOf(false) }
    var addCourseSlotDay by remember { mutableIntStateOf(1) }
    var addCourseSlotSection by remember { mutableIntStateOf(1) }

    var showAddScheduleDialog by remember { mutableStateOf(false) }
    var addScheduleInitialMode by remember { mutableStateOf(ScheduleItemMode.EVENT) }
    var addScheduleSlotDay by remember { mutableIntStateOf(1) }
    var addScheduleSlotSection by remember { mutableIntStateOf(1) }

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

    val reloadAllData = { vm.reloadAll() }

    DisposableEffect(context) {
        val prefs = context.getSharedPreferences("classflow_courses_prefs", android.content.Context.MODE_PRIVATE)
        val listener = android.content.SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == "automation_receipts_json" || key == "automation_maintenance_change") reloadAllData()
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        onDispose { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }

    // Step 1: Remote Save Sync on Startup
    LaunchedEffect(Unit) {
        if (appSettings.syncOnStartup) {
            val creds = org.classflow.data.local.SettingsManager.loadSyncCredentials(context)
            if (creds.providerType != "none") {
                val res = FullSyncManager.executeFullSync(context)
                if (res.isSuccess) {
                    reloadAllData()
                }
            }
        }
    }

    // Step 2: Remote Save Periodic Auto-sync based on interval
    LaunchedEffect(appSettings.autoSyncEnabled, appSettings.syncInterval) {
        if (!appSettings.autoSyncEnabled || appSettings.syncInterval == "manual" || appSettings.syncInterval == "off") {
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
            delay(intervalMillis)
            val creds = org.classflow.data.local.SettingsManager.loadSyncCredentials(context)
            if (creds.providerType != "none") {
                val res = FullSyncManager.executeFullSync(context)
                if (res.isSuccess) {
                    reloadAllData()
                }
            }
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
        onOpenSettings = { showMacSettingsDialog = true }
    ) {
        Surface(
            color = Color.Transparent,
            modifier = Modifier.fillMaxSize()
        ) {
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
                        addScheduleSlotDay = 1
                        addScheduleSlotSection = 1
                        showAddScheduleDialog = true
                    },
                    onAddCourseAtSlot = { day, sec ->
                        addCourseSlotDay = day
                        addCourseSlotSection = sec
                        showAddCourseDialog = true
                    },
                    onAddScheduleAtSlot = { day, sec ->
                        scheduleToEdit = null
                        taskToEdit = null
                        addScheduleInitialMode = ScheduleItemMode.EVENT
                        addScheduleSlotDay = day
                        addScheduleSlotSection = sec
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
                                val zipBytes = ClassFlowBackupManager.exportPackageBytes(
                                    semesters = semesters.toList(),
                                    courses = sampleCourses.toList(),
                                    exceptions = sampleExceptions.toList(),
                                    settings = mapOf(
                                        "themeMode" to appSettings.themeMode,
                                        "showWeekends" to appSettings.showWeekends.toString(),
                                        "showNonCurrentWeekCourses" to appSettings.showNonCurrentWeekCourses.toString()
                                    )
                                )
                                pendingExportBytes = zipBytes
                                exportZipLauncher.launch("classflow_backup_${System.currentTimeMillis()}.classflow")
                            }
                            ExportType.ICS -> {
                                val icsText = ClassFlowBackupManager.generateSemesterICSCalendar(
                                    semester = currentSemester,
                                    courses = activeCourses,
                                    schedules = activeSchedules,
                                    sectionTimes = sectionTimes.toList(),
                                    exceptions = sampleExceptions.toList()
                                )
                                pendingExportIcs = icsText
                                exportIcsLauncher.launch("classflow_schedule_${System.currentTimeMillis()}.ics")
                            }
                        }
                    },
                    onOpenThreeDotsMenu = { showThreeDotsMenu = true }
                )

                NavigationTab.STUDY -> StudyScreen(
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

        org.classflow.ui.components.FocusTopBar(
            vm = vm,
            visible = selectedTab != NavigationTab.STUDY,
            onOpenStudy = { vm.selectedTab = NavigationTab.STUDY }
        )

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
                        addScheduleSlotDay = 1
                        addScheduleSlotSection = 1
                        showAddScheduleDialog = true
                    },
                    onAddTask = {
                        activeQuickActionSheet = QuickActionSheetType.NONE
                        scheduleToEdit = null
                        taskToEdit = null
                        addScheduleInitialMode = ScheduleItemMode.TASK
                        addScheduleSlotDay = 1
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
                        val zipBytes = ClassFlowBackupManager.exportPackageBytes(
                            semesters = semesters.toList(),
                            courses = sampleCourses.toList(),
                            exceptions = sampleExceptions.toList(),
                            schedules = sampleSchedules.toList(),
                            settings = mapOf(
                                "themeMode" to appSettings.themeMode,
                                "showWeekends" to appSettings.showWeekends.toString(),
                                "showNonCurrentWeekCourses" to appSettings.showNonCurrentWeekCourses.toString()
                            )
                        )
                        pendingExportBytes = zipBytes
                        exportZipLauncher.launch("classflow_backup_${System.currentTimeMillis()}.classflow")
                    } else {
                        val icsText = ClassFlowBackupManager.generateSemesterICSCalendar(
                            semester = currentSemester,
                            courses = activeCourses,
                            schedules = activeSchedules,
                            sectionTimes = sectionTimes.toList(),
                            exceptions = sampleExceptions.toList()
                        )
                        pendingExportIcs = icsText
                        exportIcsLauncher.launch("classflow_schedule_${System.currentTimeMillis()}.ics")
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
                initialEndSection = maxOf(addCourseSlotSection + 1, 2),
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
                    focusTargetTitle = title
                    focusTargetCourse = title
                    autoStartFocus = true
                    vm.selectedTab = NavigationTab.STUDY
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
                                val event = sampleSchedules.find { it.id == targetEventId }
                                if (event != null) {
                                    val startDStr = event.startDate ?: event.startTime.split("T").firstOrNull() ?: occurrence.date
                                    if (occurrence.date <= startDStr) {
                                        sampleSchedules.removeAll { it.id == targetEventId }
                                        sampleExceptions.removeAll { it.scheduleId == targetEventId }
                                        org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                        org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
                                        if (targetEventId != null) {
                                            org.classflow.data.local.CourseDataManager.addTombstone(context, targetEventId, "calendarEvent")
                                        }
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
                                                sampleSchedules.removeAll { it.id == targetEventId }
                                                sampleExceptions.removeAll { it.scheduleId == targetEventId }
                                                org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                                org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
                                                if (targetEventId != null) {
                                                    org.classflow.data.local.CourseDataManager.addTombstone(context, targetEventId, "calendarEvent")
                                                }
                                            } else {
                                                val updatedEvent = event.copy(
                                                    endDate = prevDateStr,
                                                    endRepeatType = "untilDate",
                                                    endRepeatUntil = prevDateStr,
                                                    customWeeks = updatedWeeks
                                                )
                                                val idx = sampleSchedules.indexOfFirst { it.id == targetEventId }
                                                if (idx >= 0) {
                                                    sampleSchedules[idx] = updatedEvent
                                                    org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                                }
                                            }
                                        } else {
                                            sampleSchedules.removeAll { it.id == targetEventId }
                                            sampleExceptions.removeAll { it.scheduleId == targetEventId }
                                            org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                            org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
                                            if (targetEventId != null) {
                                                org.classflow.data.local.CourseDataManager.addTombstone(context, targetEventId, "calendarEvent")
                                            }
                                        }
                                    }
                                }
                            }
                            EditingScope.ALL -> {
                                sampleSchedules.removeAll { it.id == targetEventId }
                                sampleExceptions.removeAll { it.scheduleId == targetEventId }
                                org.classflow.data.local.CourseDataManager.saveSchedules(context, sampleSchedules)
                                org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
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
                                    sampleExceptions.add(ex)
                                    org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
                                }
                                selectedOccurrence = null
                                Toast.makeText(context, "已删除第 ${occurrence.weekNumber} 周「${occurrence.title}」课时", Toast.LENGTH_SHORT).show()
                            }
                            EditingScope.THIS_AND_FUTURE -> {
                                val course = sampleCourses.find { it.id == occurrence.courseId }
                                if (course != null && schedId != null) {
                                    val currentWeekNum = occurrence.weekNumber
                                    val updatedSchedules = course.schedules.mapNotNull { s ->
                                        if (s.id == schedId) {
                                            val existingWeeks = if (s.customWeeks.isNotEmpty()) s.customWeeks else (s.startWeek..s.endWeek).toList()
                                            val newWeeks = existingWeeks.filter { it < currentWeekNum }
                                            if (newWeeks.isEmpty()) null
                                            else s.copy(customWeeks = newWeeks, startWeek = newWeeks.first(), endWeek = newWeeks.last())
                                        } else {
                                            s
                                        }
                                    }

                                    if (updatedSchedules.isEmpty()) {
                                        sampleCourses.removeAll { it.id == course.id }
                                        org.classflow.data.local.CourseDataManager.addTombstone(context, course.id, "course")
                                        course.schedules.forEach { s ->
                                            org.classflow.data.local.CourseDataManager.addTombstone(context, s.id, "schedule")
                                        }
                                    } else {
                                        val retainedIds = updatedSchedules.map { it.id.lowercase() }.toSet()
                                        val removedScheds = course.schedules.filter { it.id.lowercase() !in retainedIds }
                                        removedScheds.forEach { removed ->
                                            org.classflow.data.local.CourseDataManager.addTombstone(context, removed.id, "schedule")
                                            sampleExceptions.filter { it.scheduleId.equals(removed.id, true) }.forEach { ex ->
                                                org.classflow.data.local.CourseDataManager.addTombstone(context, ex.id, "exception")
                                            }
                                            sampleExceptions.removeAll { it.scheduleId.equals(removed.id, true) }
                                        }
                                        if (removedScheds.isNotEmpty()) {
                                            org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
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
                                sampleCourses.removeAll { it.id == cId }
                                org.classflow.data.local.CourseDataManager.addTombstone(context, cId, "course")
                                targetCourse?.schedules?.forEach { s ->
                                    org.classflow.data.local.CourseDataManager.addTombstone(context, s.id, "schedule")
                                }
                                if (schedId != null) {
                                    sampleExceptions.removeAll { it.scheduleId == schedId }
                                    org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
                                }
                                org.classflow.data.local.CourseDataManager.saveCourses(context, sampleCourses)
                                selectedOccurrence = null
                                Toast.makeText(context, "已彻底删除课程「${occurrence.title}」", Toast.LENGTH_SHORT).show()
                            }
                        }
                    }
                },
                onCancelCourse = { _ ->
                    val schedId = occurrence.scheduleId ?: occurrence.calendarEventId
                    if (!schedId.isNullOrBlank()) {
                        val isCancelled = occurrence.status == OccurrenceStatus.CANCELLED
                        if (isCancelled) {
                            sampleExceptions.removeAll { it.scheduleId == schedId && it.originalDate == occurrence.date && it.type == ExceptionType.CANCEL }
                            org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
                            Toast.makeText(context, "已恢复正常上课/进行", Toast.LENGTH_SHORT).show()
                        } else {
                            val ex = ScheduleException(
                                id = UUID.randomUUID().toString(),
                                scheduleId = schedId,
                                originalDate = occurrence.date,
                                type = ExceptionType.CANCEL,
                                reason = "停课"
                            )
                            sampleExceptions.add(ex)
                            org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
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
                                vm.exceptions.addAll(result.newExceptions)
                                vm.saveExceptions()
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
                onImportSuccess = { importedCourses, _ ->
                    sampleCourses.addAll(importedCourses.map { it.copy(semesterId = activeSemesterId) })
                    vm.saveCourses()
                    showPasteImportDialog = false
                    pastedJsonPrefill = null
                    Toast.makeText(context, "成功导入 ${importedCourses.size} 门课程！", Toast.LENGTH_SHORT).show()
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
                        applyImportedContent(pending.result, isIcs, mode)
                        val message = when {
                            isIcs -> "已成功导入 ${pending.result.courses.size} 门课程与 ${pending.result.schedules.size} 项日程！"
                            mode == ClassFlowImportMode.REPLACE ->
                                "已覆盖导入 .classflow 备份包（包含 ${pending.result.courses.size} 门课程）！"
                            else -> "成功合并导入 .classflow 备份包（包含 ${pending.result.courses.size} 门课程）！"
                        }
                        Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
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
