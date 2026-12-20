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
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.TimelineProjection
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.windowsizeclass.ExperimentalMaterial3WindowSizeClassApi
import androidx.compose.material3.windowsizeclass.WindowWidthSizeClass
import androidx.compose.material3.windowsizeclass.calculateWindowSizeClass
import androidx.compose.runtime.*
import androidx.compose.runtime.SideEffect
import org.classflow.ui.components.AdaptiveLayoutProvider
import org.classflow.ui.navigation.AdaptiveAppShell
import org.classflow.ui.state.ClassFlowViewModel
import org.classflow.ui.theme.ClassFlowTheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.classflow.data.model.*
import org.classflow.sync.FullSyncBundle
import org.classflow.sync.FullSyncManager
import org.classflow.ui.agenda.AgendaScreen
import org.classflow.ui.components.WallpaperBackground
import org.classflow.ui.components.isWallpaperDark
import org.classflow.ui.detail.CourseDetailBottomSheet
import org.classflow.ui.settings.MacSettingsDialog
import org.classflow.ui.settings.TimetableAppearanceDialog
import org.classflow.ui.study.StudyScreen
import org.classflow.ui.timetable.*
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

class MainActivity : ComponentActivity() {
    private val targetTabState = mutableStateOf<NavigationTab?>(null)
    private val widgetTargetState = mutableStateOf<Pair<String, Int>?>(null)

    @OptIn(ExperimentalMaterial3WindowSizeClassApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) {
            handleIntent(intent)
            // A user launch also repairs alarms that Android cleared during force-stop.
            org.classflow.notifications.ReminderScheduler.requestRebuild(this, rearm = true)
        }
        setContent {
            val windowSizeClass = calculateWindowSizeClass(this@MainActivity)
            MainApp(
                widthSizeClass = windowSizeClass.widthSizeClass,
                targetTab = targetTabState.value,
                widgetTarget = widgetTargetState.value,
                onWidgetTargetConsumed = { widgetTargetState.value = null },
                onTargetTabConsumed = { targetTabState.value = null }
            )
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        // Any launch from widgets or external actions directly opens the timetable tab
        targetTabState.value = NavigationTab.TIMETABLE
        widgetTargetState.value = intent?.getStringExtra("widget_occurrence_id")?.let {
            it to intent.getIntExtra("widget_week", 0)
        }
    }
}

enum class NavigationTab {
    AGENDA,
    TIMETABLE,
    STUDY
}

@Composable
fun MainApp(
    widthSizeClass: WindowWidthSizeClass? = null,
    targetTab: NavigationTab? = null,
    widgetTarget: Pair<String, Int>? = null,
    onWidgetTargetConsumed: () -> Unit = {},
    onTargetTabConsumed: () -> Unit = {}
) {
    val vm: ClassFlowViewModel = viewModel()
    val appSettings = vm.appSettings
    val isDark = when (appSettings.themeMode) {
        "dark" -> true
        "light" -> false
        else -> isSystemInDarkTheme()
    }
    val isWallpaperDark = isWallpaperDark(
        preset = appSettings.wallpaperPreset,
        isSystemDark = isDark,
        usePureColor = appSettings.usePureColorBackground,
        customWallpaperUri = appSettings.customWallpaperUri
    )
    val view = LocalView.current
    SideEffect {
        (view.context as? Activity)?.window?.let { window ->
            WindowCompat.getInsetsController(window, view).apply {
                isAppearanceLightStatusBars = !isDark
                isAppearanceLightNavigationBars = !isDark
            }
        }
    }

    ClassFlowTheme(darkTheme = isDark) {
        WallpaperBackground(
            isDark = isDark,
            wallpaperPreset = appSettings.wallpaperPreset,
            customWallpaperUri = appSettings.customWallpaperUri,
            usePureColorBackground = appSettings.usePureColorBackground
        ) {
            AdaptiveLayoutProvider(widthSizeClass = widthSizeClass) {
                MainScreenHost(
                    vm = vm,
                    isDark = isDark,
                    isWallpaperDark = isWallpaperDark,
                    targetTab = targetTab,
                    widgetTarget = widgetTarget,
                    onWidgetTargetConsumed = onWidgetTargetConsumed,
                    onTargetTabConsumed = onTargetTabConsumed
                )
            }
        }
    }
}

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
    var selectedScheduleEvent by remember { mutableStateOf<CalendarEvent?>(null) }
    var showThreeDotsMenu by remember { mutableStateOf(false) }
    var showMacSettingsDialog by remember { mutableStateOf(false) }
    var activeQuickActionSheet by remember { mutableStateOf(QuickActionSheetType.NONE) }

    // Course Edit State
    var courseToEdit by remember { mutableStateOf<Course?>(null) }
    var showCourseEditDialog by remember { mutableStateOf(false) }

    // Schedule & Task Edit State
    var scheduleToEdit by remember { mutableStateOf<CalendarEvent?>(null) }
    var taskToEdit by remember { mutableStateOf<org.classflow.data.model.StudyTask?>(null) }

    val sectionTimes = vm.sectionTimes
    val sampleCourses = vm.courses
    val sampleSchedules = vm.schedules
    val sampleExceptions = vm.exceptions

    // Import / Export Dialogs & SAF Launchers
    var showPasteImportDialog by remember { mutableStateOf(false) }
    var showFileImportDialog by remember { mutableStateOf(false) }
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
                val isIcs = path.endsWith(".ics") || uri.toString().lowercase().endsWith(".ics")
                context.contentResolver.openInputStream(uri)?.use { stream ->
                    if (isIcs) {
                        val result = ClassFlowBackupManager.importICS(stream)
                        if (result.courses.isNotEmpty() || result.schedules.isNotEmpty()) {
                            sampleCourses.addAll(result.courses)
                            result.schedules.forEach { imported ->
                                val index = sampleSchedules.indexOfFirst { it.id.equals(imported.id, true) }
                                if (index >= 0) sampleSchedules[index] = sampleSchedules[index].copy(excludedDates = (sampleSchedules[index].excludedDates + imported.excludedDates).distinct().sorted())
                                else sampleSchedules.add(imported)
                            }
                            CourseDataManager.saveCourses(context, sampleCourses)
                            CourseDataManager.saveSchedules(context, sampleSchedules)
                            Toast.makeText(context, "已成功导入 ${result.courses.size} 门课程与 ${result.schedules.size} 项日程！", Toast.LENGTH_SHORT).show()
                        } else {
                            Toast.makeText(context, "日历文件中未找到有效事件", Toast.LENGTH_SHORT).show()
                        }
                    } else {
                        try {
                            val result = ClassFlowBackupManager.importPackageZip(stream)
                            if (result.courses.isNotEmpty() || result.semesters.isNotEmpty() || result.exceptions.isNotEmpty() || result.schedules.isNotEmpty()) {
                                if (result.courses.isNotEmpty()) {
                                    sampleCourses.clear()
                                    sampleCourses.addAll(result.courses)
                                    CourseDataManager.saveCourses(context, sampleCourses)
                                }
                                if (result.schedules.isNotEmpty()) {
                                    val imported = result.schedules.associateBy { it.id.lowercase() }
                                    val retained = sampleSchedules.map { event -> imported[event.id.lowercase()]?.let { incoming ->
                                        incoming.copy(excludedDates = (event.excludedDates + incoming.excludedDates).distinct().sorted())
                                    } ?: event }
                                    val existing = retained.map { it.id.lowercase() }.toSet()
                                    sampleSchedules.clear()
                                    sampleSchedules.addAll(retained + result.schedules.filterNot { it.id.lowercase() in existing })
                                    CourseDataManager.saveSchedules(context, sampleSchedules)
                                }
                                if (result.exceptions.isNotEmpty()) {
                                    sampleExceptions.clear()
                                    sampleExceptions.addAll(result.exceptions)
                                    CourseDataManager.saveExceptions(context, sampleExceptions)
                                }
                                if (result.semesters.isNotEmpty()) {
                                    semesters.clear()
                                    semesters.addAll(result.semesters)
                                    CourseDataManager.saveSemesters(context, semesters)
                                    val active = semesters.find { it.isCurrent } ?: semesters.firstOrNull()
                                    if (active != null) {
                                        semesterName = active.name
                                    }
                                }
                                Toast.makeText(context, "成功导入 .classflow 备份包（包含 ${result.courses.size} 门课程）！", Toast.LENGTH_SHORT).show()
                            } else {
                                Toast.makeText(context, "备份包中未发现有效数据", Toast.LENGTH_SHORT).show()
                            }
                        } catch (zipErr: Exception) {
                            context.contentResolver.openInputStream(uri)?.use { fallbackStream ->
                                val icsResult = ClassFlowBackupManager.importICS(fallbackStream)
                                if (icsResult.courses.isNotEmpty() || icsResult.schedules.isNotEmpty()) {
                                    sampleCourses.addAll(icsResult.courses)
                                    icsResult.schedules.forEach { imported ->
                                        val index = sampleSchedules.indexOfFirst { it.id.equals(imported.id, true) }
                                        if (index >= 0) sampleSchedules[index] = sampleSchedules[index].copy(excludedDates = (sampleSchedules[index].excludedDates + imported.excludedDates).distinct().sorted())
                                        else sampleSchedules.add(imported)
                                    }
                                    CourseDataManager.saveCourses(context, sampleCourses)
                                    CourseDataManager.saveSchedules(context, sampleSchedules)
                                    Toast.makeText(context, "已从日历文件导入 ${icsResult.courses.size} 门课程！", Toast.LENGTH_SHORT).show()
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

    LaunchedEffect(widgetTarget, selectedWeek, currentOccurrences) {
        val target = widgetTarget ?: return@LaunchedEffect
        val week = target.second.takeIf { it in 1..totalWeeks } ?: currentWeek
        if (vm.selectedWeek != week) {
            vm.selectedWeek = week
        } else {
            selectedOccurrence = currentOccurrences.firstOrNull { it.id == target.first }
            onWidgetTargetConsumed()
        }
    }

    // Reactively project occurrences for the current real-world week (for Agenda and Widgets)
    val todayOccurrences = remember(
        activeCourses,
        activeSchedules,
        sampleExceptions.toList(),
        currentWeek,
        sectionTimes.toList(),
        currentSemester.startDate,
        totalWeeks
    ) {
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

    val focusRecords = vm.focusRecords
    val dailyMinutesMap = vm.dailyMinutesMap

    // Auto-save sampleStudyTasks whenever modified (offloaded to Dispatchers.IO)
    LaunchedEffect(sampleStudyTasks.toList()) {
        withContext(Dispatchers.IO) {
            org.classflow.data.local.CourseDataManager.saveStudyTasks(context, sampleStudyTasks.toList())
        }
    }

    // Auto-save focusRecords whenever modified (offloaded to Dispatchers.IO)
    LaunchedEffect(focusRecords.toList()) {
        withContext(Dispatchers.IO) {
            org.classflow.data.local.CourseDataManager.saveFocusRecords(context, focusRecords.toList())
        }
    }

    // Auto-save dailyMinutesMap whenever modified (offloaded to Dispatchers.IO)
    LaunchedEffect(dailyMinutesMap.toMap()) {
        withContext(Dispatchers.IO) {
            org.classflow.data.local.CourseDataManager.saveDailyMinutes(context, dailyMinutesMap.toMap())
        }
    }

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
                    tasks = activeStudyTasks,
                    onToggleTask = { task -> vm.toggleOrUpdateTask(task) },
                    onDeleteTask = { task -> vm.deleteStudyTask(task) },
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
                    }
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
                        addScheduleSlotDay = day
                        addScheduleSlotSection = sec
                        showAddScheduleDialog = true
                    },
                    onImportClick = { type ->
                        when (type) {
                            ImportType.PASTE_JSON -> showPasteImportDialog = true
                            ImportType.CLASSFLOW, ImportType.ICS -> showFileImportDialog = true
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
                    tasks = activeStudyTasks,
                    onAddTask = { task -> vm.addStudyTask(task) },
                    onToggleTask = { task -> vm.toggleOrUpdateTask(task) },
                    onDeleteTask = { task -> vm.deleteStudyTask(task) },
                    focusRecords = focusRecords,
                    dailyMinutesMap = dailyMinutesMap,
                    onClearFocusHistory = {
                        vm.clearFocusHistory()
                        Toast.makeText(context, "已成功清空所有历史专注数据与热力图记录", Toast.LENGTH_SHORT).show()
                    }
                )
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
                    if (action == QuickActionSheetType.TIMETABLE_SETTINGS) {
                        showMacSettingsDialog = true
                    } else {
                        activeQuickActionSheet = action
                    }
                },
                onToggleTheme = {
                    val nextTheme = when (appSettings.themeMode) {
                        "system" -> "dark"
                        "dark" -> "light"
                        else -> "system"
                    }
                    onUpdateSettings(appSettings.copy(themeMode = nextTheme))
                    showThreeDotsMenu = false
                }
            )
        }

        // Action Sheets opened from 3-dots
        when (activeQuickActionSheet) {
            QuickActionSheetType.SECTION_TIMES -> {
                SectionTimesDialog(
                    sections = sectionTimes,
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
                    onDismiss = { activeQuickActionSheet = QuickActionSheetType.NONE }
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
                        ImportType.PASTE_JSON -> showPasteImportDialog = true
                        ImportType.CLASSFLOW, ImportType.ICS -> showFileImportDialog = true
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
                    Toast.makeText(context, "已成功清空所有历史专注数据与热力图记录", Toast.LENGTH_SHORT).show()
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
                availableSections = sectionTimes,
                courses = activeCourses,
                semesterId = activeSemesterId,
                isDark = isDark,
                onDismiss = {
                    showAddScheduleDialog = false
                    scheduleToEdit = null
                    taskToEdit = null
                },
                onSaveSchedule = { savedSchedule ->
                    vm.upsertScheduleFromEditor(savedSchedule)
                    showAddScheduleDialog = false
                    scheduleToEdit = null
                    Toast.makeText(context, "已保存日程「${savedSchedule.title}」", Toast.LENGTH_SHORT).show()
                },
                onSaveTask = { savedTask ->
                    vm.upsertTask(savedTask.copy(semesterId = activeSemesterId))
                    showAddScheduleDialog = false
                    taskToEdit = null
                    Toast.makeText(context, "已保存待办「${savedTask.title}」", Toast.LENGTH_SHORT).show()
                }
            )
        }

        // Course & Event Inspection Bottom Sheet
        selectedOccurrence?.let { occurrence ->
            CourseDetailBottomSheet(
                item = occurrence,
                isDark = isDark,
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
                onApplyMutation = { _, newRoom ->
                    val schedId = occurrence.scheduleId ?: occurrence.calendarEventId
                    if (!schedId.isNullOrBlank()) {
                        val ex = ScheduleException(
                            id = UUID.randomUUID().toString(),
                            scheduleId = schedId,
                            originalDate = occurrence.date,
                            type = ExceptionType.ROOM_CHANGE,
                            targetClassroom = newRoom,
                            reason = "教室调整为 $newRoom"
                        )
                        sampleExceptions.add(ex)
                        org.classflow.data.local.CourseDataManager.saveExceptions(context, sampleExceptions.toList())
                    }
                    selectedOccurrence = null
                    Toast.makeText(context, "已调整地点为「$newRoom」", Toast.LENGTH_SHORT).show()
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
                },
                onSaveCourse = { updatedCourse ->
                    vm.updateCourse(updatedCourse)
                    showCourseEditDialog = false
                    courseToEdit = null
                    Toast.makeText(context, "课程「${updatedCourse.name}」已更新！", Toast.LENGTH_SHORT).show()
                }
            )
        }

        // Paste JSON Import Dialog
        if (showPasteImportDialog) {
            PasteJSONImportDialog(
                isDark = isDark,
                onDismiss = { showPasteImportDialog = false },
                onImportSuccess = { importedCourses, _ ->
                    sampleCourses.addAll(importedCourses)
                    vm.saveCourses()
                    showPasteImportDialog = false
                    Toast.makeText(context, "成功导入 ${importedCourses.size} 门课程！", Toast.LENGTH_SHORT).show()
                }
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
                        semesterId = "sem_1",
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

/**
 * Generates RFC 5545 standard .ics calendar format from occurrences and schedules.
 */
fun generateICSCalendar(occurrences: List<TimelineItem>, schedules: List<CalendarEvent>): String {
    return ClassFlowBackupManager.generateICSCalendar(occurrences, schedules)
}

@Composable
fun PasteJSONImportDialog(
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onImportSuccess: (List<Course>, List<TimelineItem>) -> Unit
) {
    var jsonText by remember { mutableStateOf("") }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    val clipboardManager = LocalClipboardManager.current
    val textPrimary = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1F2937)

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = if (isDark) Color(0xFF1E202B) else Color.White,
        title = {
            Text("粘贴 JSON 导入课表", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = textPrimary)
        },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text(
                    text = "支持直接粘贴教务解析脚本、WakeUp 课程表导出 JSON 或 ClassFlow 数据包：",
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )

                OutlinedTextField(
                    value = jsonText,
                    onValueChange = {
                        jsonText = it
                        errorMessage = null
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(180.dp),
                    placeholder = { Text("在此粘贴 JSON 数据...", fontSize = 12.sp) },
                    shape = RoundedCornerShape(10.dp)
                )

                errorMessage?.let { err ->
                    Text(err, color = MaterialTheme.colorScheme.error, fontSize = 11.5.sp)
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = {
                            clipboardManager.getText()?.text?.let { jsonText = it }
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Text("粘贴剪贴板", fontSize = 12.sp)
                    }

                    OutlinedButton(
                        onClick = {
                            jsonText = """
                            [
                              {
                                "name": "计算机网络",
                                "teacher": "孙教授",
                                "room": "网络楼 401",
                                "day": 2,
                                "startNode": 1,
                                "step": 2,
                                "color": "#FBBC04"
                              },
                              {
                                "name": "操作系统原理",
                                "teacher": "周教授",
                                "room": "计算机大楼 208",
                                "day": 4,
                                "startNode": 3,
                                "step": 2,
                                "color": "#4285F4"
                              }
                            ]
                            """.trimIndent()
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Text("填入示例", fontSize = 12.sp)
                    }
                }
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    try {
                        val text = jsonText.trim()
                        if (text.isEmpty()) {
                            errorMessage = "请先粘贴 JSON 内容"
                            return@Button
                        }

                        val parsedCourses = mutableListOf<Course>()
                        val parsedOccurrences = mutableListOf<TimelineItem>()

                        if (text.startsWith("{")) {
                            val root = JSONObject(text)
                            if (root.has("courses")) {
                                val bundle = FullSyncManager.deserializeBundle(text)
                                parsedCourses.addAll(bundle.courses)
                                bundle.courses.forEach { c ->
                                    c.schedules.forEach { s ->
                                        parsedOccurrences.add(
                                            TimelineItem(
                                                id = "occ_${System.currentTimeMillis()}_${s.id}",
                                                courseId = c.id,
                                                scheduleId = s.id,
                                                title = c.name,
                                                location = s.classroom,
                                                date = "2026-10-14",
                                                dayOfWeek = s.dayOfWeek,
                                                startSection = s.startSection,
                                                endSection = s.endSection,
                                                startTime = "08:00",
                                                endTime = "09:35",
                                                weekNumber = 1,
                                                color = c.color,
                                                teacher = c.teacher
                                            )
                                        )
                                    }
                                }
                            }
                        } else if (text.startsWith("[")) {
                            val arr = JSONArray(text)
                            for (i in 0 until arr.length()) {
                                val obj = arr.getJSONObject(i)
                                val name = obj.optString("name", obj.optString("courseName", "课程 ${i + 1}"))
                                val teacher = obj.optString("teacher", obj.optString("teacherName", "")).ifEmpty { null }
                                val classroom = obj.optString("room", obj.optString("position", obj.optString("classroom", ""))).ifEmpty { null }
                                val day = obj.optInt("day", obj.optInt("dayOfWeek", 1))
                                val start = obj.optInt("startNode", obj.optInt("startSection", obj.optInt("start", 1)))
                                val step = obj.optInt("step", obj.optInt("nodeCount", 2))
                                val end = obj.optInt("endSection", obj.optInt("end", start + step - 1))
                                val color = obj.optString("color", "#3F51B5")

                                val courseId = "c_imported_${System.currentTimeMillis()}_$i"
                                val schedId = "s_imported_${System.currentTimeMillis()}_$i"
                                val course = Course(
                                    id = courseId,
                                    semesterId = "sem_1",
                                    name = name,
                                    teacher = teacher,
                                    color = color,
                                    schedules = listOf(
                                        CourseSchedule(
                                            id = schedId,
                                            dayOfWeek = day,
                                            startSection = start,
                                            endSection = end,
                                            classroom = classroom
                                        )
                                    )
                                )
                                parsedCourses.add(course)
                                parsedOccurrences.add(
                                    TimelineItem(
                                        id = "occ_${System.currentTimeMillis()}_$i",
                                        courseId = courseId,
                                        scheduleId = schedId,
                                        title = name,
                                        location = classroom,
                                        date = "2026-10-14",
                                        dayOfWeek = day,
                                        startSection = start,
                                        endSection = end,
                                        startTime = "08:00",
                                        endTime = "09:35",
                                        weekNumber = 1,
                                        color = color,
                                        teacher = teacher
                                    )
                                )
                            }
                        }

                        if (parsedCourses.isEmpty()) {
                            errorMessage = "未能识别出课程数据，请检查 JSON 格式"
                        } else {
                            onImportSuccess(parsedCourses, parsedOccurrences)
                        }
                    } catch (e: Exception) {
                        errorMessage = "解析失败: ${e.message}"
                    }
                },
                shape = RoundedCornerShape(10.dp)
            ) {
                Text("解析并导入")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("取消")
            }
        }
    )
}

@Composable
fun FileImportDialog(
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onPickFile: () -> Unit = {},
    onImportDemo: () -> Unit
) {
    val textPrimary = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1F2937)

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = if (isDark) Color(0xFF1E202B) else Color.White,
        title = {
            Text("从文件导入", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = textPrimary)
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("ClassFlow 支持导入以下两类格式文件：", fontSize = 13.sp, color = textPrimary)
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp),
                    colors = CardDefaults.cardColors(containerColor = if (isDark) Color(0xFF262838) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
                ) {
                    Column(modifier = Modifier.padding(12.dp)) {
                        Text("1. .classflow 完整备份包", fontWeight = FontWeight.Bold, fontSize = 12.5.sp, color = textPrimary)
                        Text("包含所有课程、日程、待办清单、专注记录及配置，无损跨设备全量迁移。", fontSize = 11.sp, color = if (isDark) Color(0xFFA1A3AC) else MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp),
                    colors = CardDefaults.cardColors(containerColor = if (isDark) Color(0xFF262838) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
                ) {
                    Column(modifier = Modifier.padding(12.dp)) {
                        Text("2. .ics 通用日历文件", fontWeight = FontWeight.Bold, fontSize = 12.5.sp, color = textPrimary)
                        Text("兼容苹果日历、Google Calendar、Outlook 的日历行程与课程。", fontSize = 11.sp, color = if (isDark) Color(0xFFA1A3AC) else MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                OutlinedButton(
                    onClick = onImportDemo,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                ) {
                    Text("加载示例数据", fontSize = 12.sp)
                }
            }
        },
        confirmButton = {
            Button(
                onClick = onPickFile,
                shape = RoundedCornerShape(10.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF4F46E5))
            ) {
                Icon(Icons.Default.FolderOpen, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(modifier = Modifier.width(4.dp))
                Text("选择系统文件", fontWeight = FontWeight.Bold, fontSize = 12.sp)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("关闭", color = if (isDark) Color(0xFFA1A3AC) else Color(0xFF6B7280))
            }
        }
    )
}

@Composable
fun ExportContentDialog(
    title: String,
    content: String,
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onCopy: () -> Unit,
    onShare: () -> Unit
) {
    val textPrimary = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1F2937)

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = if (isDark) Color(0xFF1E202B) else Color.White,
        title = {
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = textPrimary)
        },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text("已成功生成导出数据，您可以复制至剪贴板或通过系统分享：", fontSize = 12.sp, color = if (isDark) Color(0xFFA1A3AC) else MaterialTheme.colorScheme.onSurfaceVariant)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(160.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (isDark) Color(0xFF262838) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f))
                        .padding(10.dp)
                        .verticalScroll(rememberScrollState())
                ) {
                    Text(
                        text = content,
                        fontSize = 11.sp,
                        fontFamily = FontFamily.Monospace,
                        color = textPrimary
                    )
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = onCopy,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Icon(Icons.Default.ContentCopy, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("复制内容", fontSize = 12.sp)
                    }
                    Button(
                        onClick = onShare,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Icon(Icons.Default.Share, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("系统分享", fontSize = 12.sp)
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text("完成")
            }
        }
    )
}
