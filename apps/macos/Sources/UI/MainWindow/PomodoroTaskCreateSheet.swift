import SwiftUI
import ClassFlowCore

/// Card-based modal sheet for creating a new Pomodoro ToDo task,
/// reusing `ScheduleTaskFormView` to stay aligned with the unified Agenda/Study task form.
public struct PomodoroTaskCreateSheet: View {
    @Bindable public var appState: AppState
    public let onDismiss: () -> Void

    @State private var title: String = ""
    @State private var selectedCourseId: UUID? = nil
    @State private var targetMinutes: Int = 45
    @State private var priority: TaskPriority = .medium
    @State private var hasStartDate: Bool = false
    @State private var startDate: Date = Date()
    @State private var hasDueDate: Bool = false
    @State private var dueDate: Date = Calendar.current.date(byAdding: .hour, value: 4, to: Date()) ?? Date()
    @State private var frequency: ScheduleItemCreateSheet.EventFrequency = .none
    @State private var customDaysOfWeek: Set<Int> = [1, 2, 3, 4, 5]
    @State private var customWeeks: Set<Int>
    @State private var endRepeatType: String = "never"
    @State private var endRepeatUntil: Date = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
    @State private var endRepeatCount: Int = 10
    @State private var notes: String = ""

    public init(appState: AppState, onDismiss: @escaping () -> Void) {
        self.appState = appState
        self.onDismiss = onDismiss
        let maxW = max(1, appState.currentSemester?.totalWeeks ?? 20)
        self._customWeeks = State(initialValue: Set(1...maxW))
    }

    private var canCreate: Bool {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if frequency == .customWeeks && customWeeks.isEmpty { return false }
        if frequency == .customDays && customDaysOfWeek.isEmpty { return false }
        return true
    }

    private var currentSemesterCourses: [Course] {
        guard let currentSem = appState.currentSemester else { return appState.courses }
        return appState.courses.filter { $0.semesterId == currentSem.id }
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowFormHeader(
                title: "新建专注待办",
                confirmTitle: "创建",
                confirmEnabled: canCreate,
                onCancel: onDismiss,
                onConfirm: createTask
            )

            ScrollView {
                ScheduleTaskFormView(
                    taskTitle: $title,
                    selectedCourseId: $selectedCourseId,
                    hasStartDate: $hasStartDate,
                    taskStartDate: $startDate,
                    hasDueDate: $hasDueDate,
                    taskDueDate: $dueDate,
                    taskFrequency: $frequency,
                    customDaysOfWeek: $customDaysOfWeek,
                    customWeeks: $customWeeks,
                    endRepeatType: $endRepeatType,
                    endRepeatUntil: $endRepeatUntil,
                    endRepeatCount: $endRepeatCount,
                    taskPriority: $priority,
                    targetMinutes: $targetMinutes,
                    taskNotes: $notes,
                    courses: currentSemesterCourses,
                    maxSemesterWeeks: max(1, appState.currentSemester?.totalWeeks ?? 20),
                    showFocusEstimation: true
                )
                .padding(20)
            }
        }
        .frame(width: 480, height: 560)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func createTask() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let clampedMinutes = max(5, min(480, targetMinutes))
        let startStr = hasStartDate ? SharedFormatters.formatYYYYMMDD(startDate) : nil
        let effectiveDue = hasStartDate ? max(startDate, dueDate) : dueDate
        let dueStr = hasDueDate ? SharedFormatters.formatDateTime(effectiveDue) : nil
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let matchedCourse = currentSemesterCourses.first(where: { $0.id == selectedCourseId })
        let task = PomodoroTask(
            semesterId: appState.currentSemester?.id,
            title: trimmedTitle,
            courseId: selectedCourseId,
            courseName: matchedCourse?.name,
            estimatedPomodoros: max(1, (clampedMinutes + 24) / 25),
            targetMinutes: clampedMinutes,
            priority: priority,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
            startDate: startStr,
            dueDate: dueStr,
            frequency: frequency.internalCode,
            customDaysOfWeek: (frequency == .customDays) ? customDaysOfWeek : nil,
            customWeeks: (frequency == .customWeeks) ? customWeeks : nil,
            endRepeatType: (frequency != .none) ? endRepeatType : "never",
            endRepeatUntil: (frequency != .none && endRepeatType == "untilDate") ? SharedFormatters.formatYYYYMMDD(endRepeatUntil) : nil,
            endRepeatCount: (frequency != .none && endRepeatType == "count") ? max(1, endRepeatCount) : nil
        )
        appState.addPomodoroTask(task)
        appState.activePomodoroTaskId = task.id
        onDismiss()
    }
}
