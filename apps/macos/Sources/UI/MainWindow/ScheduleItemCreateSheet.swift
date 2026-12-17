import SwiftUI
import ClassFlowCore

/// Comprehensive creation modal for the Schedule tab, modeled after macOS native Calendar.
/// Supports both "日程 (Event)" (with exact start/end time or period range, recurrence, reminders, and tags)
/// and "待办 (Task)" (todos, priorities, and optional focus estimation).
public struct ScheduleItemCreateSheet: View {
    @Bindable public var appState: AppState
    public var onDismiss: () -> Void

    public enum ItemMode: String, CaseIterable, Identifiable {
        case event = "日程"
        case task = "待办"
        public var id: String { rawValue }
    }

    public enum EventTimeMode: String, CaseIterable, Identifiable {
        case bySection = "按作息节次"
        case byTime = "按具体时间"
        public var id: String { rawValue }
    }

    public enum EventFrequency: String, CaseIterable, Identifiable {
        case none = "不重复"
        case daily = "每天"
        case workdays = "工作日 (周一至周五)"
        case weekends = "周末 (周六周日)"
        case weekly = "每周"
        case biweekly = "每两周"
        case monthly = "每月"
        case customDays = "自定义每周某几天"
        case customWeeks = "按周次重复"
        public var id: String { rawValue }

        public var internalCode: String {
            switch self {
            case .none: return "none"
            case .daily: return "daily"
            case .workdays: return "workdays"
            case .weekends: return "weekends"
            case .weekly: return "weekly"
            case .biweekly: return "biweekly"
            case .monthly: return "monthly"
            case .customDays: return "customDays"
            case .customWeeks: return "customWeeks"
            }
        }

        public init(internalCode: String) {
            let norm = AppState.normalizeFrequency(internalCode)
            switch norm {
            case "daily": self = .daily
            case "workdays": self = .workdays
            case "weekends": self = .weekends
            case "weekly": self = .weekly
            case "biweekly": self = .biweekly
            case "monthly": self = .monthly
            case "customDays": self = .customDays
            case "customWeeks": self = .customWeeks
            default: self = .none
            }
        }
    }

    public enum AlertOption: String, CaseIterable, Identifiable {
        case none = "无提醒"
        case atTime = "日程开始时"
        case min5 = "提前 5 分钟"
        case min10 = "提前 10 分钟"
        case custom = "保留自定义提醒"
        case min15 = "提前 15 分钟"
        case min30 = "提前 30 分钟"
        case hour1 = "提前 1 小时"
        case day1 = "提前 1 天"
        public var id: String { rawValue }

        public var minutesBefore: Int? {
            switch self {
            case .none: return nil
            case .atTime: return 0
            case .min5: return 5
            case .min10: return 10
            case .custom: return nil
            case .min15: return 15
            case .min30: return 30
            case .hour1: return 60
            case .day1: return 1440
            }
        }

        public init(minutesBefore: Int?) {
            switch minutesBefore {
            case 0: self = .atTime
            case 5: self = .min5
            case 10: self = .min10
            case 15: self = .min15
            case 30: self = .min30
            case 60: self = .hour1
            case 1440: self = .day1
            case nil: self = .none
            default: self = .custom
            }
        }

        public func resolvedMinutes(preserving value: Int?) -> Int? {
            self == .custom ? value : minutesBefore
        }
    }

    public let editingEvent: CalendarEvent?
    public let editingTask: PomodoroTask?

    @State private var mode: ItemMode = .event

    // MARK: - Event Fields
    @State private var eventTitle: String = ""
    @State private var eventDate: Date = Date()
    @State private var eventEndDate: Date = Date()
    @State private var isAllDay: Bool = false
    @State private var timeMode: EventTimeMode = .bySection
    @State private var startSection: Int = 1
    @State private var endSection: Int = 2
    @State private var startTimeStr: String = "09:00"
    @State private var endTimeStr: String = "10:30"
    @State private var frequency: EventFrequency = .none
    @State private var customDaysOfWeek: Set<Int> = [1, 2, 3, 4, 5]
    @State private var customWeeks: Set<Int> = Set(1...16)
    @State private var endRepeatType: String = "never"
    @State private var endRepeatUntil: Date = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
    @State private var endRepeatCount: Int = 10
    @State private var excludedDates: [String] = []
    @State private var location: String = ""
    @State private var alertOption: AlertOption = .min15
    @State private var eventColor: String = "#FF5A5F"
    @State private var eventNotes: String = ""

    // MARK: - Task Fields
    @State private var taskTitle: String = ""
    @State private var selectedCourseId: UUID? = nil
    @State private var hasStartDate: Bool = false
    @State private var taskStartDate: Date = Date()
    @State private var hasDueDate: Bool = true
    @State private var taskDueDate: Date = Date()
    @State private var taskFrequency: EventFrequency = .none
    @State private var taskPriority: TaskPriority = .medium
    @State private var targetMinutes: Int = 45
    @State private var taskNotes: String = ""

    private let colors = [
        "#FF5A5F", "#5B7FB5", "#56A3A6", "#E37B75",
        "#8E7DBE", "#E8A87C", "#7BB38E", "#457B9D"
    ]

    private var availableSections: [SectionTime] {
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

    // MARK: - Save Handling

    private func handleSave() {
        if mode == .event {
            saveCalendarEvent()
        } else {
            saveTask()
        }
        onDismiss()
    }

    private func saveCalendarEvent() {
        let datePart = SharedFormatters.formatYYYYMMDD(eventDate)

        let resolvedStart: String
        let resolvedEnd: String
        var resolvedStartSec = startSection
        var resolvedEndSec = max(startSection, endSection)

        if isAllDay {
            resolvedStart = "\(datePart) 00:00"
            resolvedEnd = "\(datePart) 23:59"
            resolvedStartSec = 1
            resolvedEndSec = max(1, availableSections.count)
        } else if timeMode == .bySection {
            let sTime = availableSections.first(where: { $0.section == resolvedStartSec })?.startTime ?? "08:00"
            let eTime = availableSections.first(where: { $0.section == resolvedEndSec })?.endTime ?? "09:35"
            resolvedStart = "\(datePart) \(sTime)"
            resolvedEnd = "\(datePart) \(eTime)"
        } else {
            let normStart = SharedFormatters.parseClockMinutes(startTimeStr.trimmingCharacters(in: .whitespacesAndNewlines)).map(SharedFormatters.formatClock) ?? "09:00"
            let normEnd = SharedFormatters.parseClockMinutes(endTimeStr.trimmingCharacters(in: .whitespacesAndNewlines)).map(SharedFormatters.formatClock) ?? "10:30"
            resolvedStart = "\(datePart) \(normStart)"
            resolvedEnd = "\(datePart) \(normEnd)"
            let startMatch = availableSections.first(where: { $0.endTime >= normStart })?.section ?? 1
            let endMatch = availableSections.last(where: { $0.startTime <= normEnd })?.section ?? startMatch
            resolvedStartSec = min(startMatch, endMatch)
            resolvedEndSec = max(startMatch, endMatch)
        }

        let safeEndDate = max(eventDate, eventEndDate)
        let resolvedEndDate = (frequency == .none && isAllDay) ? SharedFormatters.formatYYYYMMDD(safeEndDate) : nil
        let trimmedLoc = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = eventNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedEndRepeatType = (frequency != .none) ? endRepeatType : "never"
        let resolvedEndRepeatUntil = (frequency != .none && endRepeatType == "untilDate") ? SharedFormatters.formatYYYYMMDD(max(eventDate, endRepeatUntil)) : nil
        let resolvedEndRepeatCount = (frequency != .none && endRepeatType == "count") ? max(1, endRepeatCount) : nil

        if let existing = editingEvent {
            var updated = existing
            updated.title = eventTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.startTime = resolvedStart
            updated.endTime = resolvedEnd
            updated.isAllDay = isAllDay
            updated.timeMode = timeMode == .bySection ? "sections" : "time"
            updated.location = trimmedLoc.isEmpty ? nil : trimmedLoc
            updated.description = trimmedNotes.isEmpty ? nil : trimmedNotes
            updated.color = eventColor
            updated.startSection = resolvedStartSec
            updated.endSection = resolvedEndSec
            updated.alertMinutesBefore = alertOption.resolvedMinutes(preserving: editingEvent?.alertMinutesBefore)
            updated.frequency = frequency.internalCode
            updated.customWeeks = (frequency == .customWeeks) ? customWeeks : nil
            updated.customDaysOfWeek = (frequency == .customDays) ? customDaysOfWeek : nil
            updated.startDate = datePart
            updated.endDate = resolvedEndDate
            updated.endRepeatType = resolvedEndRepeatType
            updated.endRepeatUntil = resolvedEndRepeatUntil
            updated.endRepeatCount = resolvedEndRepeatCount
            updated.excludedDates = excludedDates
            appState.updateCalendarEvent(
                CalendarEditorPreservation.apply(original: existing, draft: updated, preserveExclusions: false),
                preserveExclusions: false
            )
        } else {
            let newEvent = CalendarEvent(
                id: UUID(),
                calendarId: UUID(),
                semesterId: appState.currentSemester?.id,
                title: eventTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                startTime: resolvedStart,
                endTime: resolvedEnd,
                isAllDay: isAllDay,
                timeMode: timeMode == .bySection ? "sections" : "time",
                location: trimmedLoc.isEmpty ? nil : trimmedLoc,
                description: trimmedNotes.isEmpty ? nil : trimmedNotes,
                recurrenceRule: nil,
                color: eventColor,
                startSection: resolvedStartSec,
                endSection: resolvedEndSec,
                alertMinutesBefore: alertOption.resolvedMinutes(preserving: editingEvent?.alertMinutesBefore),
                frequency: frequency.internalCode,
                customWeeks: (frequency == .customWeeks) ? customWeeks : nil,
                customDaysOfWeek: (frequency == .customDays) ? customDaysOfWeek : nil,
                startDate: datePart,
                endDate: resolvedEndDate,
                intervalWeeks: nil,
                endRepeatType: resolvedEndRepeatType,
                endRepeatUntil: resolvedEndRepeatUntil,
                endRepeatCount: resolvedEndRepeatCount
            )
            appState.addCalendarEvent(newEvent)
        }
    }

    private func saveTask() {
        let clampedMinutes = max(5, min(480, targetMinutes))
        let startStr = hasStartDate ? SharedFormatters.formatYYYYMMDD(taskStartDate) : nil
        let effectiveDueDate = hasStartDate ? max(taskStartDate, taskDueDate) : taskDueDate
        let dueStr = hasDueDate ? SharedFormatters.formatDateTime(effectiveDueDate) : nil

        let matchedCourse = appState.courses.first(where: { $0.id == selectedCourseId })
        let trimmedNotes = taskNotes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = editingTask {
            var updated = existing
            updated.title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.courseId = selectedCourseId
            updated.courseName = matchedCourse?.name
            updated.estimatedPomodoros = max(1, (clampedMinutes + 24) / 25)
            updated.targetMinutes = clampedMinutes
            updated.priority = taskPriority
            updated.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
            updated.startDate = startStr
            updated.dueDate = dueStr
            updated.frequency = taskFrequency.internalCode
            updated.customDaysOfWeek = (taskFrequency == .customDays) ? customDaysOfWeek : nil
            updated.customWeeks = (taskFrequency == .customWeeks) ? customWeeks : nil
            updated.endRepeatType = (taskFrequency != .none) ? endRepeatType : "never"
            updated.endRepeatUntil = (taskFrequency != .none && endRepeatType == "untilDate") ? SharedFormatters.formatYYYYMMDD(endRepeatUntil) : nil
            updated.endRepeatCount = (taskFrequency != .none && endRepeatType == "count") ? max(1, endRepeatCount) : nil
            appState.updatePomodoroTask(updated)
        } else {
            let newTask = PomodoroTask(
                id: UUID(),
                semesterId: appState.currentSemester?.id,
                title: taskTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                courseId: selectedCourseId,
                courseName: matchedCourse?.name,
                estimatedPomodoros: max(1, (clampedMinutes + 24) / 25),
                targetMinutes: clampedMinutes,
                completedPomodoros: 0,
                totalFocusMinutes: 0,
                isCompleted: false,
                priority: taskPriority,
                notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                startDate: startStr,
                dueDate: dueStr,
                frequency: taskFrequency.internalCode,
                customDaysOfWeek: (taskFrequency == .customDays) ? customDaysOfWeek : nil,
                customWeeks: (taskFrequency == .customWeeks) ? customWeeks : nil,
                endRepeatType: (taskFrequency != .none) ? endRepeatType : "never",
                endRepeatUntil: (taskFrequency != .none && endRepeatType == "untilDate") ? SharedFormatters.formatYYYYMMDD(endRepeatUntil) : nil,
                endRepeatCount: (taskFrequency != .none && endRepeatType == "count") ? endRepeatCount : nil
            )
            appState.addPomodoroTask(newTask)
        }
    }
}
