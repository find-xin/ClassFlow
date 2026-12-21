import SwiftUI
import ClassFlowCore

/// Comprehensive creation modal for the Schedule tab, modeled after macOS native Calendar.
/// Supports both "日程 (Event)" (with exact start/end time or period range, recurrence, reminders, and tags)
/// and "待办 (Task)" (todos, priorities, and optional focus estimation).
public struct ScheduleItemCreateSheet: View {
    @Bindable public var appState: AppState
    public var onDismiss: () -> Void

    public let editingEvent: CalendarEvent?
    public let editingTask: PomodoroTask?

    @State var mode: ItemMode = .event

    // MARK: - Event Fields
    @State var eventTitle: String = ""
    @State var eventDate: Date = Date()
    @State var eventEndDate: Date = Date()
    @State var isAllDay: Bool = false
    @State var timeMode: EventTimeMode = .bySection
    @State var startSection: Int = 1
    @State var endSection: Int = 2
    @State var startTimeStr: String = "09:00"
    @State var endTimeStr: String = "10:30"
    @State var frequency: EventFrequency = .none
    @State var customDaysOfWeek: Set<Int> = [1, 2, 3, 4, 5]
    @State var customWeeks: Set<Int> = Set(1...16)
    @State var endRepeatType: String = "never"
    @State var endRepeatUntil: Date = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
    @State var endRepeatCount: Int = 10
    @State var excludedDates: [String] = []
    @State var location: String = ""
    @State var alertOption: AlertOption = .min15
    @State var eventColor: String = "#FF5A5F"
    @State var eventNotes: String = ""

    // MARK: - Task Fields
    @State var taskTitle: String = ""
    @State var selectedCourseId: UUID? = nil
    @State var hasStartDate: Bool = false
    @State var taskStartDate: Date = Date()
    @State var hasDueDate: Bool = true
    @State var taskDueDate: Date = Date()
    @State var taskFrequency: EventFrequency = .none
    @State var taskPriority: TaskPriority = .medium
    @State var targetMinutes: Int = 45
    @State var taskNotes: String = ""

    private let colors = [
        "#FF5A5F", "#5B7FB5", "#56A3A6", "#E37B75",
        "#8E7DBE", "#E8A87C", "#7BB38E", "#457B9D"
    ]

    var availableSections: [SectionTime] {
        let secs = appState.currentSemester?.sections ?? []
        return secs.isEmpty ? Semester.standardDefaultSections : secs
    }

    private var maxSemesterWeeks: Int {
        appState.currentSemester?.totalWeeks ?? 20
    }

    private var currentSemesterCourses: [Course] {
        guard let currentSem = appState.currentSemester else { return appState.courses }
        return appState.courses.filter { $0.semesterId == currentSem.id }
    }

    public init(
        appState: AppState,
        initialMode: ItemMode = .event,
        editingEvent: CalendarEvent? = nil,
        editingTask: PomodoroTask? = nil,
        prefilledDayOfWeek: Int? = nil,
        prefilledSection: Int? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.appState = appState
        self.editingEvent = editingEvent
        self.editingTask = editingTask
        self.onDismiss = onDismiss
        let maxWeeks = max(1, appState.currentSemester?.totalWeeks ?? 20)

        if let ev = editingEvent {
            self._mode = State(initialValue: .event)
            self._eventTitle = State(initialValue: ev.title)
            self._isAllDay = State(initialValue: ev.isAllDay)
            self._location = State(initialValue: ev.location ?? "")
            self._eventNotes = State(initialValue: ev.description ?? "")
            self._eventColor = State(initialValue: ev.color)
            self._frequency = State(initialValue: EventFrequency(internalCode: ev.frequency ?? "none"))
            self._customDaysOfWeek = State(initialValue: ev.customDaysOfWeek ?? [1, 2, 3, 4, 5])
            self._customWeeks = State(initialValue: ev.customWeeks ?? Set(1...maxWeeks))
            self._endRepeatType = State(initialValue: ev.endRepeatType ?? "never")
            self._endRepeatCount = State(initialValue: max(1, ev.endRepeatCount ?? 10))
            self._alertOption = State(initialValue: AlertOption(minutesBefore: ev.alertMinutesBefore))
            self._excludedDates = State(initialValue: ev.excludedDates)

            if let sDate = ev.startDate, let d = SharedFormatters.parseYYYYMMDD(sDate) {
                self._eventDate = State(initialValue: d)
                self._eventEndDate = State(initialValue: d)
            } else if let prefix10 = ev.startTime.split(separator: " ").first.map(String.init),
                      let d = SharedFormatters.parseYYYYMMDD(prefix10) {
                self._eventDate = State(initialValue: d)
                self._eventEndDate = State(initialValue: d)
            }

            if let eDate = ev.endDate, let d = SharedFormatters.parseYYYYMMDD(eDate) {
                self._eventEndDate = State(initialValue: d)
            }

            if let until = ev.endRepeatUntil, let d = SharedFormatters.parseYYYYMMDD(until) {
                self._endRepeatUntil = State(initialValue: d)
            }

            if ev.timeMode == "sections", let startSec = ev.startSection {
                self._timeMode = State(initialValue: .bySection)
                self._startSection = State(initialValue: startSec)
                self._endSection = State(initialValue: max(startSec, ev.endSection ?? startSec))
            } else {
                self._timeMode = State(initialValue: .byTime)
                if ev.startTime.count >= 16 { self._startTimeStr = State(initialValue: String(ev.startTime.dropFirst(11).prefix(5))) }
                if ev.endTime.count >= 16 { self._endTimeStr = State(initialValue: String(ev.endTime.dropFirst(11).prefix(5))) }
            }
        } else if let tk = editingTask {
            self._mode = State(initialValue: .task)
            self._taskTitle = State(initialValue: tk.title)
            self._selectedCourseId = State(initialValue: tk.courseId)
            self._taskNotes = State(initialValue: tk.notes ?? "")
            self._targetMinutes = State(initialValue: max(5, min(480, tk.targetMinutes ?? 45)))
            self._taskPriority = State(initialValue: tk.priority)
            self._taskFrequency = State(initialValue: EventFrequency(internalCode: tk.frequency ?? "none"))
            self._customDaysOfWeek = State(initialValue: tk.customDaysOfWeek ?? [1, 2, 3, 4, 5])
            let clampedWeeks = (tk.customWeeks ?? Set(1...max(1, maxWeeks))).filter { $0 >= 1 && $0 <= max(1, maxWeeks) }
            self._customWeeks = State(initialValue: clampedWeeks.isEmpty ? Set(1...max(1, maxWeeks)) : clampedWeeks)
            self._endRepeatType = State(initialValue: tk.endRepeatType ?? "never")
            self._endRepeatCount = State(initialValue: max(1, tk.endRepeatCount ?? 10))
            if let s = tk.startDate, let d = SharedFormatters.parseYYYYMMDD(s) {
                self._hasStartDate = State(initialValue: true)
                self._taskStartDate = State(initialValue: d)
            }
            if let until = tk.endRepeatUntil, let d = SharedFormatters.parseYYYYMMDD(until) {
                self._endRepeatUntil = State(initialValue: d)
            }
            if let due = tk.dueDate,
               let d = SharedFormatters.parseDateTime(due) ?? SharedFormatters.parseYYYYMMDD(String(due.prefix(10))) {
                self._hasDueDate = State(initialValue: true)
                self._taskDueDate = State(initialValue: d)
            } else {
                self._hasDueDate = State(initialValue: false)
            }
        } else {
            self._mode = State(initialValue: initialMode)
            self._customWeeks = State(initialValue: Set(1...max(1, maxWeeks)))

            if let sec = prefilledSection {
                self._startSection = State(initialValue: sec)
                self._endSection = State(initialValue: sec)
                self._timeMode = State(initialValue: .bySection)
            }

            if let sem = appState.currentSemester {
                let targetDay = prefilledDayOfWeek ?? appState.selectedDayOfWeek
                let weekDates = appState.timelineEngine.weekCalculator.dateStringsInWeek(
                    weekNumber: appState.selectedWeek,
                    semesterStartDate: sem.startDate
                )
                if targetDay - 1 < weekDates.count,
                   let targetDate = SharedFormatters.parseYYYYMMDD(weekDates[targetDay - 1]) {
                    self._eventDate = State(initialValue: targetDate)
                    self._eventEndDate = State(initialValue: targetDate)
                }
            }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: onDismiss) {
                    Text("取消")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Spacer()

                if editingEvent != nil || editingTask != nil {
                    Text(editingEvent != nil ? "编辑日程" : "编辑待办")
                        .font(.system(size: 15, weight: .bold))
                } else {
                    Picker("", selection: $mode) {
                        ForEach(ItemMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }

                Spacer()

                Button(action: handleSave) {
                    Text((editingEvent != nil || editingTask != nil) ? "保存" : "添加")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(canSave ? .accentColor : .secondary.opacity(0.4))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canSave)
                .keyboardShortcut("s", modifiers: .command)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.bar)

            Divider()

            ScrollView {
                VStack(spacing: 16) {
                    if mode == .event {
                        ScheduleEventFormView(
                            eventTitle: $eventTitle,
                            eventDate: $eventDate,
                            eventEndDate: $eventEndDate,
                            isAllDay: $isAllDay,
                            timeMode: $timeMode,
                            startSection: $startSection,
                            endSection: $endSection,
                            startTimeStr: $startTimeStr,
                            endTimeStr: $endTimeStr,
                            frequency: $frequency,
                            customDaysOfWeek: $customDaysOfWeek,
                            customWeeks: $customWeeks,
                            endRepeatType: $endRepeatType,
                            endRepeatUntil: $endRepeatUntil,
                            endRepeatCount: $endRepeatCount,
                            excludedDates: $excludedDates,
                            location: $location,
                            alertOption: $alertOption,
                            eventColor: $eventColor,
                            eventNotes: $eventNotes,
                            availableSections: availableSections,
                            maxSemesterWeeks: maxSemesterWeeks,
                            colors: colors,
                            editingEvent: editingEvent
                        )
                    } else {
                        ScheduleTaskFormView(
                            taskTitle: $taskTitle,
                            selectedCourseId: $selectedCourseId,
                            hasStartDate: $hasStartDate,
                            taskStartDate: $taskStartDate,
                            hasDueDate: $hasDueDate,
                            taskDueDate: $taskDueDate,
                            taskFrequency: $taskFrequency,
                            customDaysOfWeek: $customDaysOfWeek,
                            customWeeks: $customWeeks,
                            endRepeatType: $endRepeatType,
                            endRepeatUntil: $endRepeatUntil,
                            endRepeatCount: $endRepeatCount,
                            taskPriority: $taskPriority,
                            targetMinutes: $targetMinutes,
                            taskNotes: $taskNotes,
                            courses: currentSemesterCourses,
                            maxSemesterWeeks: maxSemesterWeeks,
                            showFocusEstimation: appState.settings.enableStudyModule
                        )
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 480, height: 580)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var canSave: Bool {
        if mode == .event {
            guard !eventTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            if frequency == .customWeeks && customWeeks.isEmpty { return false }
            if !isAllDay && timeMode == .byTime {
                guard let s = SharedFormatters.parseClockMinutes(startTimeStr.trimmingCharacters(in: .whitespacesAndNewlines)),
                      let e = SharedFormatters.parseClockMinutes(endTimeStr.trimmingCharacters(in: .whitespacesAndNewlines)),
                      e > s else { return false }
            }
            return true
        } else {
            guard !taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            if taskFrequency == .customWeeks && customWeeks.isEmpty { return false }
            return true
        }
    }
}
