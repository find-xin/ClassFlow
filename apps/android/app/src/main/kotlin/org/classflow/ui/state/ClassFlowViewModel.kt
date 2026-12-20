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
import org.classflow.notifications.ReminderScheduler
import org.classflow.ui.NavigationTab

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
    val focusRecords = mutableStateListOf<FocusRecord>()
    val dailyMinutesMap = mutableStateMapOf<String, Int>()
    val topCourseSelections = mutableStateMapOf<String, String>()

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
    }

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
    }
}
