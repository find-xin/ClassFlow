package org.classflow.ui.state

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.viewModelScope
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.SettingsManager
import org.classflow.data.local.TimelineProjection
import org.classflow.data.local.WidgetDataManager
import org.classflow.data.model.AppSettings
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.FocusRecord
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.SectionTime
import org.classflow.data.model.Semester
import org.classflow.data.model.StudyTask
import org.classflow.data.model.TimetableProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.classflow.notifications.FocusNotificationController
import org.classflow.notifications.ReminderScheduler
import org.classflow.ui.NavigationTab
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Holds user data and navigation/selection state across configuration changes and
 * process recreation. Persistence remains the existing SharedPreferences JSON path.
 */
class ClassFlowViewModel(
    application: Application,
    private val savedStateHandle: SavedStateHandle
) : AndroidViewModel(application) {

    private val context get() = getApplication<Application>()

    var appSettings by mutableStateOf(SettingsManager.loadSettings(context))

    val semesters = mutableStateListOf<Semester>()
    val courses = mutableStateListOf<Course>()
    val schedules = mutableStateListOf<CalendarEvent>()
    val exceptions = mutableStateListOf<ScheduleException>()
    val sectionTimes = mutableStateListOf<SectionTime>()
    val studyTasks = mutableStateListOf<StudyTask>()
    val timetableProfiles = mutableStateListOf<TimetableProfile>()
    var activeProfileId by mutableStateOf("")
        private set
    val focusRecords = mutableStateListOf<FocusRecord>()
    val dailyMinutesMap = mutableStateMapOf<String, Int>()
    val topCourseSelections = mutableStateMapOf<String, String>()

    var focusTimer by mutableStateOf(restoreFocusTimer())
        private set
    private var focusTickerJob: Job? = null
    private var appInForeground = true
    private var lastFocusTickWall = 0L

    private var selectedTabState by mutableStateOf(
        savedStateHandle.get<String>(KEY_TAB)?.let { runCatching { NavigationTab.valueOf(it) }.getOrNull() }
            ?: NavigationTab.TIMETABLE
    )
    var selectedTab: NavigationTab
        get() = selectedTabState
        set(value) {
            selectedTabState = value
            savedStateHandle[KEY_TAB] = value.name
        }

    private var activeSemesterIdState by mutableStateOf(savedStateHandle.get<String>(KEY_SEMESTER) ?: "")
    var activeSemesterId: String
        get() = activeSemesterIdState
        set(value) {
            activeSemesterIdState = value
            savedStateHandle[KEY_SEMESTER] = value
        }

    private var selectedWeekState by mutableIntStateOf(savedStateHandle.get<Int>(KEY_WEEK) ?: 0)
    var selectedWeek: Int
        get() = selectedWeekState
        set(value) {
            selectedWeekState = value
            savedStateHandle[KEY_WEEK] = value
        }

    private var timetableModeState by mutableStateOf(savedStateHandle.get<String>(KEY_TIMETABLE_MODE) ?: "week")
    var timetableDisplayMode: String
        get() = timetableModeState
        set(value) {
            timetableModeState = value
            savedStateHandle[KEY_TIMETABLE_MODE] = value
        }

    private var agendaWeekState by mutableIntStateOf(savedStateHandle.get<Int>(KEY_AGENDA_WEEK) ?: 0)
    var agendaSelectedWeek: Int
        get() = agendaWeekState
        set(value) {
            agendaWeekState = value
            savedStateHandle[KEY_AGENDA_WEEK] = value
        }

    private var agendaDayState by mutableIntStateOf(savedStateHandle.get<Int>(KEY_AGENDA_DAY) ?: 0)
    var agendaSelectedDayOfWeek: Int
        get() = agendaDayState
        set(value) {
            agendaDayState = value
            savedStateHandle[KEY_AGENDA_DAY] = value
        }

    private var studySubTabState by mutableIntStateOf(savedStateHandle.get<Int>(KEY_STUDY_TAB) ?: 0)
    var studySubTab: Int
        get() = studySubTabState
        set(value) {
            studySubTabState = value
            savedStateHandle[KEY_STUDY_TAB] = value
        }

    private var selectedSettingsCategoryState by mutableStateOf(savedStateHandle.get<String>(KEY_SETTINGS_CATEGORY) ?: "general")
    var selectedSettingsCategory: String
        get() = selectedSettingsCategoryState
        set(value) {
            selectedSettingsCategoryState = value
            savedStateHandle[KEY_SETTINGS_CATEGORY] = value
        }

    init {
        reloadAll(selectDefaultSemester = true)
        syncFocusTicker()
        FocusNotificationController.actionListener = { command ->
            when (command) {
                FocusNotificationController.CMD_TOGGLE -> {
                    // The ViewModel can be alive while the app is backgrounded and its 1 Hz
                    // ticker is paused; advance by elapsed wall time before acting.
                    val wasRunning = focusTimer.isRunning
                    catchUpRunningFocusTimer()
                    if (!(wasRunning && !focusTimer.isRunning)) {
                        toggleFocusTimer()
                    }
                }
                FocusNotificationController.CMD_SETTLE -> {
                    catchUpRunningFocusTimer()
                    settleFocusTimer()
                }
                FocusNotificationController.CMD_COMPLETE -> consumeExternalCompletionIfNeeded()
                FocusNotificationController.CMD_BREAK_FINISHED -> {
                    if (focusTimer.isBreakPhase) updateFocusTimer(focusTimer.skipBreak())
                }
            }
        }
        consumeExternalCompletionIfNeeded()
        FocusNotificationController.sync(context, focusTimer, activeFocusTaskTitle())
    }

    /** Flushes debounced settings/drafts synchronously on app stop or ViewModel clear. */
    fun flushSettings() {
        settingsHandler.removeCallbacks(persistSettingsRunnable)
        runCatching { SettingsManager.saveSettings(context, appSettings) }
        runCatching { SettingsManager.flushCachedSyncCredentials(context) }
        runCatching { org.classflow.automation.ChatGPTConnection.persistCachedDraft(context) }
        WidgetDataManager.triggerWidgetUpdate(context)
    }

    override fun onCleared() {
        flushSettings()
        FocusNotificationController.actionListener = null
        super.onCleared()
    }

    private fun activeFocusTaskTitle(): String? =
        studyTasks.firstOrNull { it.id == focusTimer.activeTaskId }?.title

    val currentSemester: Semester
        get() = semesters.find { it.id == activeSemesterId }
            ?: semesters.find { it.isCurrent }
            ?: semesters.firstOrNull()
            ?: Semester(
                id = "sem_1",
                name = "2026-2027 秋季学期",
                startDate = "2026-09-01",
                endDate = "2027-01-20",
                totalWeeks = 16,
                isCurrent = true
            )

    val currentWeek: Int
        get() = TimelineProjection.calculateCurrentWeek(currentSemester.startDate, currentSemester.totalWeeks, timeZoneId = TimelineProjection.deviceTimeZoneId())

    private data class LocalSnapshot(
        val courses: List<Course>,
        val schedules: List<CalendarEvent>,
        val exceptions: List<ScheduleException>,
        val sectionTimes: List<SectionTime>,
        val studyTasks: List<StudyTask>,
        val focusRecords: List<FocusRecord>,
        val dailyMinutes: Map<String, Int>,
        val topCourseSelections: Map<String, String>,
        val semesters: List<Semester>,
        val timetableProfiles: List<TimetableProfile>,
        val activeProfileId: String
    )

    private var reloadJob: Job? = null

    /** Reads every persisted collection off the main thread so sync/import refreshes never block a frame. */
    private fun readSnapshot(): LocalSnapshot {
        val loadedCourses = CourseDataManager.loadCourses(context)
        val loadedSchedules = CourseDataManager.loadSchedules(context)
        val loadedExceptions = CourseDataManager.loadExceptions(context)
        val loadedSections = CourseDataManager.loadSectionTimes(context)
        val loadedTasks = CourseDataManager.loadStudyTasks(context)
        val loadedFocus = CourseDataManager.loadFocusRecords(context)
        val storedMinutes = CourseDataManager.loadDailyMinutes(context)
        val derivedMinutes = CourseDataManager.deriveDailyMinutes(loadedFocus)
        val mergedMinutes = LinkedHashMap<String, Int>()
        mergedMinutes.putAll(storedMinutes)
        derivedMinutes.forEach { (key, value) -> mergedMinutes[key] = value }
        if (mergedMinutes.isNotEmpty() && mergedMinutes != storedMinutes) {
            CourseDataManager.saveDailyMinutes(context, mergedMinutes)
        }
        val loadedProfiles = CourseDataManager.loadTimetableProfiles(context)
        val storedProfileId = CourseDataManager.loadActiveProfileId(context)
        return LocalSnapshot(
            courses = loadedCourses,
            schedules = loadedSchedules,
            exceptions = loadedExceptions,
            sectionTimes = loadedSections,
            studyTasks = loadedTasks,
            focusRecords = loadedFocus,
            dailyMinutes = mergedMinutes,
            topCourseSelections = CourseDataManager.loadTopCourseSelections(context),
            semesters = CourseDataManager.loadSemesters(context),
            timetableProfiles = loadedProfiles,
            activeProfileId = loadedProfiles.firstOrNull { it.id == storedProfileId }?.id
                ?: loadedProfiles.firstOrNull()?.id
                ?: ""
        )
    }

    private fun applySnapshot(snapshot: LocalSnapshot, selectDefaultSemester: Boolean) {
        courses.clear()
        courses.addAll(snapshot.courses)
        schedules.clear()
        schedules.addAll(snapshot.schedules)
        exceptions.clear()
        exceptions.addAll(snapshot.exceptions)
        sectionTimes.clear()
        sectionTimes.addAll(snapshot.sectionTimes)
        studyTasks.clear()
        studyTasks.addAll(snapshot.studyTasks)
        focusRecords.clear()
        focusRecords.addAll(snapshot.focusRecords)
        dailyMinutesMap.clear()
        dailyMinutesMap.putAll(snapshot.dailyMinutes)
        topCourseSelections.clear()
        topCourseSelections.putAll(snapshot.topCourseSelections)
        semesters.clear()
        semesters.addAll(snapshot.semesters)
        timetableProfiles.clear()
        timetableProfiles.addAll(snapshot.timetableProfiles)
        activeProfileId = snapshot.activeProfileId

        val existing = semesters.find { it.id == activeSemesterId }
        val active = existing ?: semesters.find { it.isCurrent } ?: semesters.firstOrNull()
        if (active != null && (selectDefaultSemester || active.id != activeSemesterId)) {
            activeSemesterId = active.id
        }
        syncSectionTimesFromActiveSemester()
        // SavedStateHandle may hold a restored week from before process death; preserve it
        // when still inside the semester instead of snapping back to the current week.
        if (selectedWeekState !in 1..currentSemester.totalWeeks.coerceAtLeast(1)) {
            selectedWeek = currentWeek
        }
        if (agendaWeekState !in 1..currentSemester.totalWeeks.coerceAtLeast(1)) {
            agendaSelectedWeek = currentWeek
        }
        if (agendaDayState !in 1..7) {
            agendaSelectedDayOfWeek = java.util.Calendar.getInstance().let {
                val w = it.get(java.util.Calendar.DAY_OF_WEEK)
                if (w == java.util.Calendar.SUNDAY) 7 else w - 1
            }
        }
    }

    fun reloadAll(selectDefaultSemester: Boolean = false) {
        applySnapshot(readSnapshot(), selectDefaultSemester)
    }

    fun reloadAllAsync(selectDefaultSemester: Boolean = false) {
        reloadJob?.cancel()
        reloadJob = viewModelScope.launch {
            val snapshot = withContext(Dispatchers.IO) { readSnapshot() }
            applySnapshot(snapshot, selectDefaultSemester)
        }
    }

    private val settingsHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private val persistSettingsRunnable = Runnable {
        SettingsManager.saveSettings(context, appSettings)
        // Widgets read SettingsManager directly (theme/palette/card style); refresh them even if
        // the user leaves the app immediately after changing a setting.
        WidgetDataManager.triggerWidgetUpdate(context)
    }

    fun updateSettings(updated: AppSettings) {
        appSettings = updated
        settingsHandler.removeCallbacks(persistSettingsRunnable)
        settingsHandler.postDelayed(persistSettingsRunnable, 250L)
    }

    private fun syncSectionTimesFromActiveSemester(persistSemester: Boolean = false) {
        val active = semesters.find { it.id == activeSemesterId }
            ?: semesters.find { it.isCurrent }
            ?: semesters.firstOrNull()
            ?: return
        val sorted = active.sections.sortedBy { it.section }
        if (sorted.isEmpty()) return
        if (sorted != sectionTimes) {
            sectionTimes.clear()
            sectionTimes.addAll(sorted)
            CourseDataManager.saveSectionTimes(context, sorted)
        }
        if (persistSemester) {
            val idx = semesters.indexOfFirst { it.id == active.id }
            if (idx >= 0 && semesters[idx].sections != sorted) {
                semesters[idx] = semesters[idx].copy(sections = sorted)
                CourseDataManager.saveSemesters(context, semesters.toList())
            }
        }
    }

    fun selectSemester(semester: Semester) {
        activeSemesterId = semester.id
        val current = TimelineProjection.calculateCurrentWeek(semester.startDate, semester.totalWeeks, timeZoneId = TimelineProjection.deviceTimeZoneId())
        selectedWeek = current
        agendaSelectedWeek = current
        for (i in semesters.indices) {
            semesters[i] = semesters[i].copy(isCurrent = semesters[i].id == semester.id)
        }
        val semesterSections = semester.sections.sortedBy { it.section }
        if (semesterSections.isNotEmpty()) {
            sectionTimes.clear()
            sectionTimes.addAll(semesterSections)
            CourseDataManager.saveSectionTimes(context, semesterSections)
        }
        CourseDataManager.saveSemesters(context, semesters.toList())
    }

    fun createSemester(newSemester: Semester) {
        for (i in semesters.indices) {
            semesters[i] = semesters[i].copy(isCurrent = false)
        }
        semesters.add(newSemester)
        activeSemesterId = newSemester.id
        selectedWeek = TimelineProjection.calculateCurrentWeek(newSemester.startDate, newSemester.totalWeeks, timeZoneId = TimelineProjection.deviceTimeZoneId())
        agendaSelectedWeek = selectedWeek
        val semesterSections = newSemester.sections.sortedBy { it.section }
        if (semesterSections.isNotEmpty()) {
            sectionTimes.clear()
            sectionTimes.addAll(semesterSections)
            CourseDataManager.saveSectionTimes(context, semesterSections)
        }
        CourseDataManager.saveSemesters(context, semesters.toList())
    }

    fun updateSemester(updated: Semester) {
        val idx = semesters.indexOfFirst { it.id == updated.id }
        if (idx >= 0) {
            semesters[idx] = updated
            CourseDataManager.saveSemesters(context, semesters.toList())
            if (updated.id == activeSemesterId) {
                val safeMax = maxOf(1, updated.totalWeeks)
                if (selectedWeek > safeMax) selectedWeek = safeMax
                if (agendaSelectedWeek > safeMax) agendaSelectedWeek = safeMax
                val current = TimelineProjection.calculateCurrentWeek(updated.startDate, safeMax, timeZoneId = TimelineProjection.deviceTimeZoneId())
                if (selectedWeek !in 1..safeMax) selectedWeek = current
            }
        }
    }

    fun deleteSemester(target: Semester) {
        if (semesters.size <= 1) return
        val defaultSemId = semesters.firstOrNull()?.id ?: "sem_1"
        val removedCourses = courses.filter { it.semesterId == target.id || (it.semesterId.isBlank() && target.id == defaultSemId) }
        val removedSchedules = schedules.filter { it.semesterId == target.id || (it.semesterId.isNullOrBlank() && target.id == defaultSemId) }
        val removedTasks = studyTasks.filter { it.semesterId == target.id || (it.semesterId.isNullOrBlank() && target.id == defaultSemId) }
        val removedScheduleIds = (removedCourses.flatMap { it.schedules }.map { it.id } + removedSchedules.map { it.id }).toSet()
        val removedScheduleKeys = removedScheduleIds.map { it.lowercase() }.toSet()
        val removedExceptions = exceptions.filter { it.scheduleId.lowercase() in removedScheduleKeys }

        semesters.removeAll { it.id == target.id }
        val tombstones = mutableListOf<Pair<String, String>>()
        tombstones.add(target.id to "semester")
        removedCourses.forEach { course ->
            tombstones.add(course.id to "course")
            course.schedules.forEach { tombstones.add(it.id to "schedule") }
        }
        removedSchedules.forEach { tombstones.add(it.id to "calendarEvent") }
        removedTasks.forEach { tombstones.add(it.id to "studyTask") }
        removedExceptions.forEach { tombstones.add(it.id to "exception") }
        CourseDataManager.addTombstones(context, tombstones)

        courses.removeAll { it.id in removedCourses.map { c -> c.id }.toSet() }
        schedules.removeAll { it.id in removedSchedules.map { s -> s.id }.toSet() }
        studyTasks.removeAll { it.id in removedTasks.map { t -> t.id }.toSet() }
        exceptions.removeAll { it.id in removedExceptions.map { e -> e.id }.toSet() || it.scheduleId.lowercase() in removedScheduleKeys }

        CourseDataManager.saveSemesters(context, semesters.toList())
        CourseDataManager.saveCourses(context, courses.toList())
        CourseDataManager.saveSchedules(context, schedules.toList())
        CourseDataManager.saveStudyTasks(context, studyTasks.toList())
        CourseDataManager.saveExceptions(context, exceptions.toList())
        val activeTaskId = focusTimer.activeTaskId
        if (activeTaskId != null && removedTasks.any { it.id == activeTaskId }) {
            updateFocusTimer(focusTimer.withActiveTask(null))
        }
        if (target.id == activeSemesterId) {
            val next = semesters.first()
            activeSemesterId = next.id
            for (i in semesters.indices) {
                semesters[i] = semesters[i].copy(isCurrent = semesters[i].id == next.id)
            }
            CourseDataManager.saveSemesters(context, semesters.toList())
            syncSectionTimesFromActiveSemester()
            selectedWeek = TimelineProjection.calculateCurrentWeek(next.startDate, next.totalWeeks, timeZoneId = TimelineProjection.deviceTimeZoneId())
            agendaSelectedWeek = selectedWeek
        }
    }

    fun selectTimetableProfile(profile: TimetableProfile) {
        if (timetableProfiles.none { it.id == profile.id }) return
        activeProfileId = profile.id
        CourseDataManager.saveActiveProfileId(context, profile.id)
        applyProfileSections(profile)
    }

    fun saveTimetableProfile(profile: TimetableProfile) {
        val idx = timetableProfiles.indexOfFirst { it.id == profile.id }
        if (idx >= 0) timetableProfiles[idx] = profile else timetableProfiles.add(profile)
        CourseDataManager.saveTimetableProfiles(context, timetableProfiles.toList())
        if (activeProfileId.isBlank() || activeProfileId == profile.id) {
            activeProfileId = profile.id
            CourseDataManager.saveActiveProfileId(context, profile.id)
            applyProfileSections(profile)
        }
    }

    fun deleteTimetableProfile(profile: TimetableProfile) {
        if (timetableProfiles.size <= 1) return
        val removed = timetableProfiles.removeAll { it.id == profile.id }
        if (!removed) return
        CourseDataManager.addTombstone(context, profile.id, "timetableProfile")
        CourseDataManager.saveTimetableProfiles(context, timetableProfiles.toList())
        if (activeProfileId == profile.id) {
            val next = timetableProfiles.firstOrNull()
            activeProfileId = next?.id ?: ""
            CourseDataManager.saveActiveProfileId(context, next?.id)
            if (next != null) applyProfileSections(next)
        }
    }

    private fun applyProfileSections(profile: TimetableProfile) {
        val sorted = profile.sections.sortedBy { it.section }
        if (sorted.isNotEmpty()) updateSectionTimes(sorted)
    }

    fun updateSectionTimes(updated: List<SectionTime>) {
        updateSectionTimesFor(activeSemesterId, updated)
    }

    /** Updates the target semester's own section times; the global copy mirrors the active semester. */
    fun updateSectionTimesFor(semesterId: String, updated: List<SectionTime>) {
        val sorted = updated.sortedBy { it.section }
        val targetIdx = semesters.indexOfFirst { it.id == semesterId }
            .takeIf { it >= 0 }
            ?: semesters.indexOfFirst { it.id == activeSemesterId }.takeIf { it >= 0 }
            ?: semesters.indexOfFirst { it.isCurrent }
        if (targetIdx >= 0) {
            val target = semesters[targetIdx]
            semesters[targetIdx] = target.copy(sections = sorted)
            CourseDataManager.saveSemesters(context, semesters.toList())
            if (target.id == activeSemesterId || targetIdx == semesters.indexOfFirst { it.isCurrent }) {
                sectionTimes.clear()
                sectionTimes.addAll(sorted)
                CourseDataManager.saveSectionTimes(context, sectionTimes.toList())
            }
        } else if (semesters.isNotEmpty()) {
            semesters[0] = semesters[0].copy(sections = sorted)
            CourseDataManager.saveSemesters(context, semesters.toList())
        }
    }

    fun saveSchedules() {
        CourseDataManager.saveSchedules(context, schedules.toList())
    }

    fun saveCourses() {
        CourseDataManager.saveCourses(context, courses.toList())
    }

    fun saveExceptions() {
        CourseDataManager.saveExceptions(context, exceptions.toList())
    }

    fun removeExceptionsWithTombstones(predicate: (ScheduleException) -> Boolean): Int {
        val removed = exceptions.filter(predicate)
        if (removed.isEmpty()) return 0
        CourseDataManager.addTombstones(context, removed.map { it.id to "exception" })
        exceptions.removeAll(predicate)
        saveExceptions()
        return removed.size
    }

    /** Replaces exceptions sharing scheduleId + originalDate and tombstones displaced IDs. */
    fun upsertExceptionsWithTombstones(newExceptions: List<ScheduleException>) {
        if (newExceptions.isEmpty()) return
        val keys = newExceptions.map { it.scheduleId.lowercase() to it.originalDate }.toSet()
        val newIds = newExceptions.map { it.id.lowercase() }.toSet()
        val replaced = exceptions.filter { ex ->
            (ex.scheduleId.lowercase() to ex.originalDate) in keys && ex.id.lowercase() !in newIds
        }
        CourseDataManager.addTombstones(context, replaced.map { it.id to "exception" })
        val replacedIds = replaced.map { it.id }.toSet()
        exceptions.removeAll { it.id in replacedIds || it.id.lowercase() in newIds }
        exceptions.addAll(newExceptions)
        saveExceptions()
    }

    fun saveStudyTasks() {
        CourseDataManager.saveStudyTasks(context, studyTasks.toList())
    }

    fun addStudyTask(task: StudyTask) {
        val now = System.currentTimeMillis()
        studyTasks.add(
            task.copy(
                semesterId = task.semesterId ?: activeSemesterId,
                createdAt = task.createdAt ?: now,
                updatedAt = task.updatedAt ?: now
            )
        )
        saveStudyTasks()
    }

    /**
     * Accepts either an original task (toggle completion) or an updated copy with
     * progress/completion state (Study timer settlement). Repeating tasks generate a
     * stable-ID successor strictly after the completed origin.
     */
    fun toggleOrUpdateTask(task: StudyTask) {
        val idx = studyTasks.indexOfFirst { it.id == task.id }
        if (idx < 0) return
        val current = studyTasks[idx]
        val now = System.currentTimeMillis()
        val toggled = if (task == current) current.copy(isCompleted = !current.isCompleted) else task
        val updated = toggled.copy(
            updatedAt = now,
            completedAt = when {
                !toggled.isCompleted -> null
                toggled.completedAt != null -> toggled.completedAt
                else -> now
            }
        )
        studyTasks[idx] = updated
        if (updated.isCompleted && !current.isCompleted) {
            buildTaskSuccessor(updated)?.let { successor ->
                if (studyTasks.none { it.id.equals(successor.id, ignoreCase = true) }) {
                    CourseDataManager.clearTombstonesForIds(context, listOf(successor.id))
                    studyTasks.add(0, successor.copy(createdAt = now, updatedAt = now))
                }
            }
        }
        saveStudyTasks()
    }

    fun upsertTask(task: StudyTask) {
        val now = System.currentTimeMillis()
        val idx = studyTasks.indexOfFirst { it.id == task.id }
        val existingCreatedAt = if (idx >= 0) studyTasks[idx].createdAt else null
        val stamped = task.copy(
            createdAt = existingCreatedAt ?: task.createdAt ?: now,
            updatedAt = now
        )
        if (idx >= 0) studyTasks[idx] = stamped else studyTasks.add(0, stamped)
        saveStudyTasks()
    }

    fun deleteStudyTask(task: StudyTask) {
        studyTasks.removeAll { it.id == task.id }
        if (focusTimer.activeTaskId == task.id) {
            updateFocusTimer(focusTimer.withActiveTask(null))
        }
        CourseDataManager.addTombstone(context, task.id, "studyTask")
        saveStudyTasks()
    }

    fun upsertScheduleFromEditor(schedule: CalendarEvent) {
        val withSemester = schedule.copy(semesterId = activeSemesterId)
        val idx = schedules.indexOfFirst { it.id == withSemester.id }
        if (idx >= 0) {
            val old = schedules[idx]
            val removed = old.excludedDates.filterNot { it in withSemester.excludedDates }
            if (removed.isNotEmpty()) {
                CourseDataManager.addTombstone(context, old.id, "calendarEvent")
                val nextId = java.util.UUID.randomUUID().toString()
                CourseDataManager.clearTombstonesForIds(context, listOf(nextId))
                var migrated = false
                for (i in exceptions.indices) {
                    if (exceptions[i].scheduleId.equals(old.id, ignoreCase = true)) {
                        exceptions[i] = exceptions[i].copy(scheduleId = nextId)
                        migrated = true
                    }
                }
                if (migrated) saveExceptions()
                schedules[idx] = withSemester.copy(id = nextId)
            } else {
                schedules[idx] = withSemester
            }
        } else {
            schedules.add(0, withSemester)
        }
        saveSchedules()
    }

    fun deleteSchedule(schedule: CalendarEvent) {
        schedules.removeAll { it.id.equals(schedule.id, ignoreCase = true) }
        removeExceptionsWithTombstones { it.scheduleId.equals(schedule.id, ignoreCase = true) }
        saveSchedules()
        CourseDataManager.addTombstone(context, schedule.id, "calendarEvent")
    }

    fun addCourse(course: Course) {
        courses.add(course.copy(semesterId = activeSemesterId))
        saveCourses()
    }

    fun updateCourse(updated: Course) {
        val idx = courses.indexOfFirst { it.id == updated.id }
        if (idx >= 0) {
            val old = courses[idx]
            val retained = updated.schedules.map { it.id.lowercase() }.toSet()
            val removed = old.schedules.filter { it.id.lowercase() !in retained }
            val removedScheduleIds = removed.map { it.id.lowercase() }.toSet()
            val removedExceptions = if (removedScheduleIds.isEmpty()) emptyList() else {
                exceptions.filter { it.scheduleId.lowercase() in removedScheduleIds }
            }
            val tombstones = removed.map { it.id to "schedule" } + removedExceptions.map { it.id to "exception" }
            CourseDataManager.addTombstones(context, tombstones)
            exceptions.removeAll { it.scheduleId.lowercase() in removedScheduleIds }
            if (removed.isNotEmpty()) saveExceptions()
            courses[idx] = updated
        } else {
            courses.add(updated)
        }
        saveCourses()
    }

    fun deleteCourse(course: Course) {
        courses.removeAll { it.id == course.id }
        val scheduleIds = course.schedules.map { it.id.lowercase() }.toSet()
        val removedExceptions = exceptions.filter { it.scheduleId.lowercase() in scheduleIds }
        CourseDataManager.addTombstones(
            context,
            listOf(course.id to "course") + course.schedules.map { it.id to "schedule" } +
                removedExceptions.map { it.id to "exception" }
        )
        exceptions.removeAll { it.scheduleId.lowercase() in scheduleIds }
        if (removedExceptions.isNotEmpty()) saveExceptions()
        saveCourses()
    }

    fun toggleFocusTimer() {
        updateFocusTimer(focusTimer.toggleRunning())
    }

    fun setFocusMode(mode: StudyFocusMode) {
        val next = focusTimer.setMode(mode)
        if (next != focusTimer) {
            SettingsManager.savePreferredFocusMode(
                context,
                if (mode == StudyFocusMode.COUNT_UP) "countUp" else "pomodoro"
            )
        }
        updateFocusTimer(next)
    }

    fun setFocusDuration(minutes: Int) {
        val next = focusTimer.setDuration(minutes)
        if (next != focusTimer) {
            SettingsManager.savePreferredFocusMinutes(context, next.durationMinutes)
        }
        updateFocusTimer(next)
    }

    fun resetFocusTimer() {
        updateFocusTimer(focusTimer.reset())
    }

    fun setActiveFocusTask(taskId: String?) {
        updateFocusTimer(focusTimer.withActiveTask(taskId))
    }

    fun startFocusForTask(taskId: String) {
        val next = when {
            focusTimer.isBreakPhase -> focusTimer.skipBreak()
                .startForTask(taskId, focusTimer.mode, focusTimer.durationMinutes)
            focusTimer.isRunning || focusTimer.phase == org.classflow.ui.state.TimerPhase.PAUSED ||
                focusTimer.phase == org.classflow.ui.state.TimerPhase.FOCUSING ->
                focusTimer.withActiveTask(taskId)
            else -> focusTimer.startForTask(taskId, focusTimer.mode, focusTimer.durationMinutes)
        }
        updateFocusTimer(next)
    }

    fun startFocusFromTitle(title: String, courseName: String?) {
        val defaultSemId = semesters.firstOrNull()?.id ?: "sem_1"
        val activeTasks = studyTasks.filter {
            it.semesterId == activeSemesterId ||
                (it.semesterId.isNullOrBlank() && activeSemesterId == defaultSemId)
        }
        val existing = activeTasks.firstOrNull { it.title == title }
        val now = System.currentTimeMillis()
        val target = existing ?: StudyTask(
            title = title,
            courseName = courseName,
            targetMinutes = focusTimer.durationMinutes.coerceIn(5, 480),
            semesterId = activeSemesterId,
            createdAt = now,
            updatedAt = now
        ).also {
            studyTasks.add(0, it)
            saveStudyTasks()
        }
        val base = if (focusTimer.isBreakPhase) focusTimer.skipBreak() else focusTimer
        val next = when {
            base.isRunning || base.phase == TimerPhase.PAUSED || base.phase == TimerPhase.FOCUSING ->
                base.withActiveTask(target.id)
            else -> base.startForTask(target.id, base.mode, base.durationMinutes)
        }
        updateFocusTimer(next)
    }

    fun settleFocusTimer() {
        val activeTask = studyTasks.firstOrNull { it.id == focusTimer.activeTaskId }
        val result = focusTimer.settle()
        if (result.earnedMinutes > 0) {
            recordFocusSession(result.earnedMinutes, activeTask)
            updateActiveTaskProgress(result.earnedMinutes, activeTask, pomodoroSession = focusTimer.mode == StudyFocusMode.POMODORO)
        }
        updateFocusTimer(result.state)
    }

    private fun consumeExternalCompletionIfNeeded(): Boolean {
        val pending = FocusNotificationController.consumeExternalCompletion() ?: return false
        val activeTask = pending.taskId?.let { id -> studyTasks.firstOrNull { it.id.equals(id, true) } }
            ?: pending.title?.let { title -> studyTasks.firstOrNull { it.title == title } }
            ?: studyTasks.firstOrNull { it.id == focusTimer.activeTaskId }
        val focusModeLabel = pending.focusMode ?: "番茄钟"
        recordFocusSession(
            pending.minutes,
            activeTask,
            fallbackTitle = pending.title,
            fallbackTaskId = pending.taskId,
            focusModeOverride = focusModeLabel
        )
        updateActiveTaskProgress(
            pending.minutes,
            activeTask,
            pomodoroSession = focusModeLabel != "正向计时"
        )
        // A manual "结算" from a notification records earned minutes but must not invent a
        // rest phase or bump the pomodoro count when the app next opens.
        if (pending.kind != "settle") {
            val sameSession = pending.sessionId != null && pending.sessionId == focusTimer.sessionId
            val alreadyCompleted = sameSession && focusTimer.isBreakPhase && !focusTimer.isRunning
            val belongsToCurrentTimer = pending.sessionId == null || focusTimer.sessionId == null || sameSession
            if (belongsToCurrentTimer && !alreadyCompleted) {
                if (focusTimer.isRunning && focusTimer.phase == TimerPhase.FOCUSING) {
                    updateFocusTimer(focusTimer.completePomodoroNow())
                } else if (focusTimer.phase == TimerPhase.PAUSED || focusTimer.phase == TimerPhase.FOCUSING ||
                    (focusTimer.mode == StudyFocusMode.POMODORO && !focusTimer.isBreakPhase)
                ) {
                    updateFocusTimer(focusTimer.completePomodoroNow())
                } else if (focusTimer.isRunning) {
                    updateFocusTimer(focusTimer.copy(isRunning = false))
                }
            }
        }
        return true
    }

    private fun tickFocusTimer(elapsedSeconds: Int = 1) {
        if (consumeExternalCompletionIfNeeded()) return
        val activeTask = studyTasks.firstOrNull { it.id == focusTimer.activeTaskId }
        val result = focusTimer.advance(elapsedSeconds)
        if (result.completedMinutes > 0) {
            FocusNotificationController.onSessionCompleted(context, activeTask?.title, result.completedMinutes)
            recordFocusSession(result.completedMinutes, activeTask)
            updateActiveTaskProgress(result.completedMinutes, activeTask)
        }
        updateFocusTimer(result.state)
    }

    private fun updateActiveTaskProgress(minutes: Int, activeTask: StudyTask?, pomodoroSession: Boolean = true) {
        if (activeTask == null) return
        val current = studyTasks.firstOrNull { it.id == activeTask.id } ?: return
        val newCompleted = current.completedMinutes + minutes
        val nowCompleted = newCompleted >= current.effectiveTargetMinutes
        toggleOrUpdateTask(
            current.copy(
                completedMinutes = newCompleted,
                completedPomodoros = current.completedPomodoros + if (pomodoroSession) 1 else 0,
                isCompleted = current.isCompleted || nowCompleted,
                completedAt = current.completedAt ?: if (nowCompleted) System.currentTimeMillis() else null
            )
        )
    }

    private fun recordFocusSession(
        minutes: Int,
        activeTask: StudyTask?,
        fallbackTitle: String? = null,
        fallbackTaskId: String? = null,
        focusModeOverride: String? = null
    ) {
        val now = Date()
        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(now)
        dailyMinutesMap[todayKey] = (dailyMinutesMap[todayKey] ?: 0) + minutes
        val completedAt = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.getDefault()).format(now)
        focusRecords.add(
            0,
            FocusRecord(
                taskTitle = activeTask?.title
                    ?: fallbackTitle?.trim()?.takeIf { it.isNotEmpty() }
                    ?: "自由专注",
                courseName = activeTask?.courseName,
                durationMinutes = minutes,
                completedAt = completedAt,
                taskId = activeTask?.id ?: fallbackTaskId,
                focusMode = focusModeOverride
                    ?: if (focusTimer.mode == StudyFocusMode.COUNT_UP) "正向计时" else "番茄钟",
                tag = "日常自习"
            )
        )
        CourseDataManager.saveFocusRecords(context, focusRecords.toList())
        CourseDataManager.saveDailyMinutes(context, dailyMinutesMap.toMap())
    }

    private fun updateFocusTimer(next: FocusTimerState) {
        val prev = focusTimer
        if (next == prev) return
        focusTimer = next
        FocusNotificationController.sync(
            context,
            next,
            studyTasks.firstOrNull { it.id == next.activeTaskId }?.title
        )
        if (prev.mode != next.mode) savedStateHandle[KEY_FOCUS_MODE] = next.mode.name
        if (prev.phase != next.phase) savedStateHandle[KEY_FOCUS_PHASE] = next.phase.name
        if (prev.durationMinutes != next.durationMinutes) {
            savedStateHandle[KEY_FOCUS_DURATION] = next.durationMinutes
        }
        if (prev.isRunning != next.isRunning) savedStateHandle[KEY_FOCUS_RUNNING] = next.isRunning
        if (prev.completedPomodoroCount != next.completedPomodoroCount) {
            savedStateHandle[KEY_FOCUS_COMPLETED] = next.completedPomodoroCount
        }
        if (prev.activeTaskId != next.activeTaskId) {
            savedStateHandle[KEY_FOCUS_ACTIVE_TASK] = next.activeTaskId
        }
        // Persist elapsed counters at transitions and every 15s instead of writing the
        // SavedStateHandle bundle 8 times per second during a running focus session.
        val transition = prev.phase != next.phase || prev.isRunning != next.isRunning
        val counterChanged = prev.secondsRemaining != next.secondsRemaining ||
            prev.countUpSeconds != next.countUpSeconds
        if (counterChanged && (!next.isRunning || transition ||
                next.secondsRemaining % 15 == 0 || next.countUpSeconds % 15 == 0)) {
            savedStateHandle[KEY_FOCUS_SECONDS] = next.secondsRemaining
            savedStateHandle[KEY_FOCUS_COUNT_UP] = next.countUpSeconds
        }
        syncFocusTicker()
    }

    private fun catchUpRunningFocusTimer() {
        if (!focusTimer.isRunning) return
        val now = android.os.SystemClock.elapsedRealtime()
        val last = lastFocusTickWall
        if (last <= 0L) {
            lastFocusTickWall = now
            return
        }
        val elapsedSeconds = ((now - last) / 1000L).toInt()
        lastFocusTickWall = now
        if (elapsedSeconds >= 1) {
            tickFocusTimer(elapsedSeconds.coerceAtMost(6 * 3600))
        }
    }

    fun setAppForeground(foreground: Boolean) {
        if (appInForeground == foreground) return
        appInForeground = foreground
        if (foreground) {
            catchUpRunningFocusTimer()
            syncFocusTicker()
        } else {
            focusTickerJob?.cancel()
            focusTickerJob = null
        }
    }

    private fun syncFocusTicker() {
        if (focusTimer.isRunning && appInForeground) {
            if (focusTickerJob?.isActive != true) {
                val startWall = lastFocusTickWall.takeIf { it > 0L }
                    ?: android.os.SystemClock.elapsedRealtime()
                lastFocusTickWall = startWall
                focusTickerJob = viewModelScope.launch {
                    var lastWall = startWall
                    while (isActive && focusTimer.isRunning && appInForeground) {
                        delay(1000L)
                        val nowWall = android.os.SystemClock.elapsedRealtime()
                        val elapsedSeconds = ((nowWall - lastWall) / 1000L).toInt().coerceAtLeast(1)
                        lastWall = nowWall
                        lastFocusTickWall = nowWall
                        if (isActive && focusTimer.isRunning) {
                            // Catch up in one step: Doze/freeze can skip hours and replaying
                            // ticks would block the main thread and spam persistence/notification IPC.
                            tickFocusTimer(elapsedSeconds.coerceAtMost(6 * 3600))
                        }
                    }
                }
            }
        } else {
            if (!focusTimer.isRunning) lastFocusTickWall = 0L
            focusTickerJob?.cancel()
            focusTickerJob = null
        }
    }

    private fun restoreFocusTimer(): FocusTimerState {
        FocusNotificationController.installContext(context)
        val savedPhaseName = savedStateHandle.get<String>(KEY_FOCUS_PHASE)
        val persisted = FocusNotificationController.loadSession(context)
        if (persisted != null) {
            if (persisted.completedMinutes > 0) {
                FocusNotificationController.markExternalCompletion(
                    persisted.completedMinutes,
                    persisted.taskTitle,
                    persisted.state.activeTaskId,
                    persisted.state.sessionId,
                    focusMode = "番茄钟"
                )
            }
            return persisted.state
        }
        if (savedPhaseName != null) {
            val savedPhase = runCatching { TimerPhase.valueOf(savedPhaseName) }.getOrDefault(TimerPhase.IDLE)
            val savedRunning = savedStateHandle.get<Boolean>(KEY_FOCUS_RUNNING) ?: false
            if (savedRunning || savedPhase != TimerPhase.IDLE) {
                // The completion receiver cleared the persisted session; do not resurrect stale saved instance state.
                val savedMode = savedStateHandle.get<String>(KEY_FOCUS_MODE)
                    ?.let { runCatching { StudyFocusMode.valueOf(it) }.getOrNull() }
                val preferredMode = if (SettingsManager.loadPreferredFocusMode(context) == "countUp") StudyFocusMode.COUNT_UP else StudyFocusMode.POMODORO
                val preferredMinutes = (savedStateHandle.get<Int>(KEY_FOCUS_DURATION)
                    ?: SettingsManager.loadPreferredFocusMinutes(context)).coerceIn(1, 360)
                return FocusTimerState(
                    mode = savedMode ?: preferredMode,
                    durationMinutes = preferredMinutes,
                    secondsRemaining = preferredMinutes * 60,
                    completedPomodoroCount = savedStateHandle.get<Int>(KEY_FOCUS_COMPLETED) ?: 0,
                    activeTaskId = savedStateHandle.get<String>(KEY_FOCUS_ACTIVE_TASK)
                )
            }
        }
        val preferenceMode = if (SettingsManager.loadPreferredFocusMode(context) == "countUp") {
            StudyFocusMode.COUNT_UP
        } else {
            StudyFocusMode.POMODORO
        }
        val mode = savedStateHandle.get<String>(KEY_FOCUS_MODE)
            ?.let { runCatching { StudyFocusMode.valueOf(it) }.getOrNull() }
            ?: preferenceMode
        val phase = savedStateHandle.get<String>(KEY_FOCUS_PHASE)
            ?.let { runCatching { TimerPhase.valueOf(it) }.getOrNull() }
            ?: TimerPhase.IDLE
        val duration = (savedStateHandle.get<Int>(KEY_FOCUS_DURATION)
            ?: SettingsManager.loadPreferredFocusMinutes(context)).coerceIn(1, 360)
        return FocusTimerState(
            mode = mode,
            phase = phase,
            durationMinutes = duration,
            secondsRemaining = savedStateHandle.get<Int>(KEY_FOCUS_SECONDS)
                ?: (if (mode == StudyFocusMode.POMODORO) duration * 60 else 0),
            countUpSeconds = savedStateHandle.get<Int>(KEY_FOCUS_COUNT_UP) ?: 0,
            isRunning = savedStateHandle.get<Boolean>(KEY_FOCUS_RUNNING) ?: false,
            completedPomodoroCount = savedStateHandle.get<Int>(KEY_FOCUS_COMPLETED) ?: 0,
            activeTaskId = savedStateHandle.get<String>(KEY_FOCUS_ACTIVE_TASK)
        )
    }

    fun clearFocusHistory() {
        val removedIds = focusRecords.map { it.id }
        CourseDataManager.addTombstones(context, removedIds.map { it to "pomodoroRecord" })
        focusRecords.clear()
        dailyMinutesMap.clear()
        CourseDataManager.saveFocusRecords(context, emptyList())
        CourseDataManager.saveDailyMinutes(context, emptyMap())
    }

    fun selectTopCourse(slotKey: String, courseId: String) {
        topCourseSelections[slotKey] = courseId
        CourseDataManager.saveTopCourseSelections(context, topCourseSelections.toMap())
    }

    private fun buildTaskSuccessor(task: StudyTask): StudyTask? =
        org.classflow.data.local.TaskRecurrence.nextTask(task, currentSemester)

    companion object {
        private const val KEY_TAB = "cf_tab"
        private const val KEY_SEMESTER = "cf_semester"
        private const val KEY_WEEK = "cf_week"
        private const val KEY_TIMETABLE_MODE = "cf_timetable_mode"
        private const val KEY_AGENDA_WEEK = "cf_agenda_week"
        private const val KEY_AGENDA_DAY = "cf_agenda_day"
        private const val KEY_STUDY_TAB = "cf_study_tab"
        private const val KEY_SETTINGS_CATEGORY = "cf_settings_category"
        private const val KEY_FOCUS_MODE = "cf_focus_mode"
        private const val KEY_FOCUS_PHASE = "cf_focus_phase"
        private const val KEY_FOCUS_DURATION = "cf_focus_duration"
        private const val KEY_FOCUS_SECONDS = "cf_focus_seconds"
        private const val KEY_FOCUS_COUNT_UP = "cf_focus_count_up"
        private const val KEY_FOCUS_RUNNING = "cf_focus_running"
        private const val KEY_FOCUS_COMPLETED = "cf_focus_completed"
        private const val KEY_FOCUS_ACTIVE_TASK = "cf_focus_active_task"
    }
}
