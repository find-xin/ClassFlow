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
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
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
                FocusNotificationController.CMD_TOGGLE -> toggleFocusTimer()
                FocusNotificationController.CMD_SETTLE -> settleFocusTimer()
            }
        }
        FocusNotificationController.sync(context, focusTimer, activeFocusTaskTitle())
    }

    override fun onCleared() {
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
        get() = TimelineProjection.calculateCurrentWeek(currentSemester.startDate, currentSemester.totalWeeks)

    fun reloadAll(selectDefaultSemester: Boolean = false) {
        courses.clear()
        courses.addAll(CourseDataManager.loadCourses(context))
        schedules.clear()
        schedules.addAll(CourseDataManager.loadSchedules(context))
        exceptions.clear()
        exceptions.addAll(CourseDataManager.loadExceptions(context))
        sectionTimes.clear()
        sectionTimes.addAll(CourseDataManager.loadSectionTimes(context))
        studyTasks.clear()
        studyTasks.addAll(CourseDataManager.loadStudyTasks(context))
        focusRecords.clear()
        focusRecords.addAll(CourseDataManager.loadFocusRecords(context))
        dailyMinutesMap.clear()
        dailyMinutesMap.putAll(CourseDataManager.loadDailyMinutes(context))
        topCourseSelections.clear()
        topCourseSelections.putAll(CourseDataManager.loadTopCourseSelections(context))
        semesters.clear()
        semesters.addAll(CourseDataManager.loadSemesters(context))
        timetableProfiles.clear()
        timetableProfiles.addAll(CourseDataManager.loadTimetableProfiles(context))
        val storedProfileId = CourseDataManager.loadActiveProfileId(context)
        activeProfileId = timetableProfiles.firstOrNull { it.id == storedProfileId }?.id
            ?: timetableProfiles.firstOrNull()?.id
            ?: ""

        val existing = semesters.find { it.id == activeSemesterId }
        val active = existing ?: semesters.find { it.isCurrent } ?: semesters.firstOrNull()
        if (active != null && (selectDefaultSemester || active.id != activeSemesterId)) {
            activeSemesterId = active.id
        }
        if (selectDefaultSemester || selectedWeekState !in 1..currentSemester.totalWeeks.coerceAtLeast(1)) {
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

    fun updateSettings(updated: AppSettings) {
        appSettings = updated
        SettingsManager.saveSettings(context, updated)
        // Widgets read SettingsManager directly (theme/palette/card style); refresh them even if
        // the user leaves the app immediately after changing a setting.
        WidgetDataManager.triggerWidgetUpdate(context)
    }

    fun selectSemester(semester: Semester) {
        activeSemesterId = semester.id
        val current = TimelineProjection.calculateCurrentWeek(semester.startDate, semester.totalWeeks)
        selectedWeek = current
        agendaSelectedWeek = current
        for (i in semesters.indices) {
            semesters[i] = semesters[i].copy(isCurrent = semesters[i].id == semester.id)
        }
        CourseDataManager.saveSemesters(context, semesters.toList())
    }

    fun createSemester(newSemester: Semester) {
        for (i in semesters.indices) {
            semesters[i] = semesters[i].copy(isCurrent = false)
        }
        semesters.add(newSemester)
        activeSemesterId = newSemester.id
        selectedWeek = TimelineProjection.calculateCurrentWeek(newSemester.startDate, newSemester.totalWeeks)
        agendaSelectedWeek = selectedWeek
        CourseDataManager.saveSemesters(context, semesters.toList())
    }

    fun updateSemester(updated: Semester) {
        val idx = semesters.indexOfFirst { it.id == updated.id }
        if (idx >= 0) {
            semesters[idx] = updated
            CourseDataManager.saveSemesters(context, semesters.toList())
        }
    }

    fun deleteSemester(target: Semester) {
        if (semesters.size <= 1) return
        val defaultSemId = semesters.firstOrNull()?.id ?: "sem_1"
        semesters.removeAll { it.id == target.id }
        courses.removeAll { it.semesterId == target.id || (it.semesterId.isBlank() && target.id == defaultSemId) }
        schedules.removeAll { it.semesterId == target.id || (it.semesterId.isNullOrBlank() && target.id == defaultSemId) }
        studyTasks.removeAll { it.semesterId == target.id || (it.semesterId.isNullOrBlank() && target.id == defaultSemId) }
        CourseDataManager.addTombstone(context, target.id, "semester")
        CourseDataManager.saveSemesters(context, semesters.toList())
        CourseDataManager.saveCourses(context, courses.toList())
        CourseDataManager.saveSchedules(context, schedules.toList())
        CourseDataManager.saveStudyTasks(context, studyTasks.toList())
        if (target.id == activeSemesterId) {
            val next = semesters.first()
            activeSemesterId = next.id
            for (i in semesters.indices) {
                semesters[i] = semesters[i].copy(isCurrent = semesters[i].id == next.id)
            }
            CourseDataManager.saveSemesters(context, semesters.toList())
            selectedWeek = TimelineProjection.calculateCurrentWeek(next.startDate, next.totalWeeks)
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
        sectionTimes.clear()
        sectionTimes.addAll(updated)
        CourseDataManager.saveSectionTimes(context, sectionTimes.toList())
        val currentIdx = semesters.indexOfFirst { it.isCurrent }
        if (currentIdx >= 0) {
            semesters[currentIdx] = semesters[currentIdx].copy(sections = updated)
            CourseDataManager.saveSemesters(context, semesters.toList())
        } else if (semesters.isNotEmpty()) {
            semesters[0] = semesters[0].copy(sections = updated)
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

    fun saveStudyTasks() {
        CourseDataManager.saveStudyTasks(context, studyTasks.toList())
    }

    fun addStudyTask(task: StudyTask) {
        studyTasks.add(task.copy(semesterId = task.semesterId ?: activeSemesterId))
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
        val updated = if (task == current) current.copy(isCompleted = !current.isCompleted) else task
        studyTasks[idx] = updated
        if (updated.isCompleted && !current.isCompleted) {
            buildTaskSuccessor(updated)?.let { successor -> studyTasks.add(0, successor) }
        }
        saveStudyTasks()
    }

    fun upsertTask(task: StudyTask) {
        val idx = studyTasks.indexOfFirst { it.id == task.id }
        if (idx >= 0) studyTasks[idx] = task else studyTasks.add(0, task)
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
                schedules[idx] = withSemester.copy(id = java.util.UUID.randomUUID().toString())
            } else {
                schedules[idx] = withSemester
            }
        } else {
            schedules.add(0, withSemester)
        }
        saveSchedules()
    }

    fun deleteSchedule(schedule: CalendarEvent) {
        schedules.removeAll { it.id == schedule.id }
        exceptions.removeAll { it.scheduleId == schedule.id }
        saveSchedules()
        saveExceptions()
        CourseDataManager.addTombstone(context, schedule.id, "calendarEvent")
    }

    fun addCourse(course: Course) {
        courses.add(course.copy(semesterId = activeSemesterId))
        saveCourses()
        WidgetDataManager.triggerWidgetUpdate(context)
        ReminderScheduler.requestRebuild(context)
    }

    fun updateCourse(updated: Course) {
        val idx = courses.indexOfFirst { it.id == updated.id }
        if (idx >= 0) {
            val old = courses[idx]
            val retained = updated.schedules.map { it.id.lowercase() }.toSet()
            val removed = old.schedules.filter { it.id.lowercase() !in retained }
            removed.forEach { schedule ->
                CourseDataManager.addTombstone(context, schedule.id, "schedule")
                exceptions.filter { it.scheduleId.equals(schedule.id, true) }.forEach { ex ->
                    CourseDataManager.addTombstone(context, ex.id, "exception")
                }
                exceptions.removeAll { it.scheduleId.equals(schedule.id, true) }
            }
            if (removed.isNotEmpty()) saveExceptions()
            courses[idx] = updated
        } else {
            courses.add(updated)
        }
        saveCourses()
        WidgetDataManager.triggerWidgetUpdate(context)
        ReminderScheduler.requestRebuild(context)
    }

    fun deleteCourse(course: Course) {
        courses.removeAll { it.id == course.id }
        CourseDataManager.addTombstone(context, course.id, "course")
        course.schedules.forEach { schedule ->
            CourseDataManager.addTombstone(context, schedule.id, "schedule")
        }
        saveCourses()
        WidgetDataManager.triggerWidgetUpdate(context)
        ReminderScheduler.requestRebuild(context)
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
        val inSession = focusTimer.isRunning ||
            focusTimer.phase != org.classflow.ui.state.TimerPhase.IDLE ||
            (focusTimer.mode == org.classflow.ui.state.StudyFocusMode.POMODORO &&
                focusTimer.secondsRemaining < focusTimer.durationMinutes * 60) ||
            (focusTimer.mode == org.classflow.ui.state.StudyFocusMode.COUNT_UP && focusTimer.countUpSeconds > 0)
        val next = if (inSession) focusTimer.withActiveTask(taskId) else focusTimer.startForTask(taskId)
        updateFocusTimer(next)
    }

    fun startFocusFromTitle(title: String, courseName: String?) {
        val defaultSemId = semesters.firstOrNull()?.id ?: "sem_1"
        val activeTasks = studyTasks.filter {
            it.semesterId == activeSemesterId ||
                (it.semesterId.isNullOrBlank() && activeSemesterId == defaultSemId)
        }
        val existing = activeTasks.firstOrNull { it.title == title }
        val target = existing ?: StudyTask(
            title = title,
            courseName = courseName,
            targetMinutes = 25,
            semesterId = activeSemesterId
        ).also {
            studyTasks.add(0, it)
            saveStudyTasks()
        }
        updateFocusTimer(focusTimer.startForTask(target.id))
    }

    fun settleFocusTimer() {
        val activeTask = studyTasks.firstOrNull { it.id == focusTimer.activeTaskId }
        val result = focusTimer.settle()
        if (result.earnedMinutes > 0) {
            recordFocusSession(result.earnedMinutes, activeTask)
            updateActiveTaskProgress(result.earnedMinutes, activeTask)
        }
        updateFocusTimer(result.state)
    }

    private fun tickFocusTimer() {
        val activeTask = studyTasks.firstOrNull { it.id == focusTimer.activeTaskId }
        val result = focusTimer.tick()
        if (result.completedMinutes > 0) {
            FocusNotificationController.onSessionCompleted(context, activeTask?.title, result.completedMinutes)
            recordFocusSession(result.completedMinutes, activeTask)
            updateActiveTaskProgress(result.completedMinutes, activeTask)
        }
        updateFocusTimer(result.state)
    }

    private fun updateActiveTaskProgress(minutes: Int, activeTask: StudyTask?) {
        if (activeTask == null) return
        val current = studyTasks.firstOrNull { it.id == activeTask.id } ?: return
        val newCompleted = current.completedMinutes + minutes
        toggleOrUpdateTask(
            current.copy(
                completedMinutes = newCompleted,
                isCompleted = newCompleted >= current.targetMinutes
            )
        )
    }

    private fun recordFocusSession(minutes: Int, activeTask: StudyTask?) {
        val now = Date()
        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(now)
        dailyMinutesMap[todayKey] = (dailyMinutesMap[todayKey] ?: 0) + minutes
        val completedAt = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.getDefault()).format(now)
        focusRecords.add(
            0,
            FocusRecord(
                taskTitle = activeTask?.title ?: "自由专注",
                courseName = activeTask?.courseName,
                durationMinutes = minutes,
                completedAt = completedAt,
                taskId = activeTask?.id,
                focusMode = if (focusTimer.mode == StudyFocusMode.COUNT_UP) "正向计时" else "番茄钟",
                tag = "日常自习"
            )
        )
        CourseDataManager.saveFocusRecords(context, focusRecords.toList())
        CourseDataManager.saveDailyMinutes(context, dailyMinutesMap.toMap())
    }

    private fun updateFocusTimer(next: FocusTimerState) {
        if (next == focusTimer) return
        focusTimer = next
        FocusNotificationController.sync(
            context,
            next,
            studyTasks.firstOrNull { it.id == next.activeTaskId }?.title
        )
        savedStateHandle[KEY_FOCUS_MODE] = next.mode.name
        savedStateHandle[KEY_FOCUS_PHASE] = next.phase.name
        savedStateHandle[KEY_FOCUS_DURATION] = next.durationMinutes
        savedStateHandle[KEY_FOCUS_SECONDS] = next.secondsRemaining
        savedStateHandle[KEY_FOCUS_COUNT_UP] = next.countUpSeconds
        savedStateHandle[KEY_FOCUS_RUNNING] = next.isRunning
        savedStateHandle[KEY_FOCUS_COMPLETED] = next.completedPomodoroCount
        savedStateHandle[KEY_FOCUS_ACTIVE_TASK] = next.activeTaskId
        syncFocusTicker()
    }

    private fun syncFocusTicker() {
        if (focusTimer.isRunning) {
            if (focusTickerJob?.isActive != true) {
                focusTickerJob = viewModelScope.launch {
                    while (isActive && focusTimer.isRunning) {
                        delay(1000L)
                        tickFocusTimer()
                    }
                }
            }
        } else {
            focusTickerJob?.cancel()
            focusTickerJob = null
        }
    }

    private fun restoreFocusTimer(): FocusTimerState {
        if (savedStateHandle.get<String>(KEY_FOCUS_PHASE) == null) {
            FocusNotificationController.loadSession(context)?.let { return it.first }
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
            completedPomodoroCount = savedStateHandle.get<Int>(KEY_FOCUS_COMPLETED) ?: 3,
            activeTaskId = savedStateHandle.get<String>(KEY_FOCUS_ACTIVE_TASK)
        )
    }

    fun clearFocusHistory() {
        focusRecords.clear()
        dailyMinutesMap.clear()
        CourseDataManager.saveFocusRecords(context, emptyList())
        CourseDataManager.saveDailyMinutes(context, emptyMap())
    }

    fun selectTopCourse(slotKey: String, courseId: String) {
        topCourseSelections[slotKey] = courseId
        CourseDataManager.saveTopCourseSelections(context, topCourseSelections.toMap())
    }

    private fun buildTaskSuccessor(task: StudyTask): StudyTask? {
        val nextDate = org.classflow.data.local.TaskRecurrence.nextOccurrenceDate(task) ?: return null
        return task.copy(
            id = java.util.UUID.randomUUID().toString(),
            startDate = nextDate,
            dueDate = nextDate,
            completedMinutes = 0,
            isCompleted = false
        )
    }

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
