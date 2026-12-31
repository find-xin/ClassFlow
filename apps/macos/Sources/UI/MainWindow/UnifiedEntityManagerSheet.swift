import SwiftUI
import ClassFlowCore

/// Unified management sheet for all courses, schedules (calendar events), and study tasks (todos)
/// belonging to the active semester. Provides centralized viewing, searching, editing, and deletion.
public struct UnifiedEntityManagerSheet: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    public enum Tab: String, CaseIterable, Identifiable {
        case courses = "课程"
        case schedules = "日程"
        case tasks = "待办"
        public var id: String { rawValue }
    }

    @State private var selectedTab: Tab = .courses
    @State private var searchText: String = ""

    @State private var courseToDelete: Course? = nil
    @State private var isShowingDeleteCourseConfirm: Bool = false

    @State private var eventToDelete: CalendarEvent? = nil
    @State private var isShowingDeleteEventConfirm: Bool = false

    @State private var taskToDelete: PomodoroTask? = nil
    @State private var isShowingDeleteTaskConfirm: Bool = false

    public init(appState: AppState, initialTab: Tab = .courses) {
        self.appState = appState
        self._selectedTab = State(initialValue: initialTab)
    }

    private var currentSemId: UUID? {
        appState.currentSemester?.id
    }

    private func filteredCourses(query: String) -> [Course] {
        guard let semId = currentSemId else { return [] }
        let all = appState.courses.filter { $0.semesterId == semId }
        guard !query.isEmpty else { return all }
        return all.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            ($0.teacher?.localizedCaseInsensitiveContains(query) ?? false) ||
            $0.schedules.contains { ($0.classroom?.localizedCaseInsensitiveContains(query) ?? false) }
        }
    }

    private func filteredSchedules(query: String) -> [CalendarEvent] {
        let defaultSemId = appState.semesters.first?.id
        let all = appState.calendarEvents.filter {
            $0.semesterId == currentSemId || ($0.semesterId == nil && currentSemId == defaultSemId)
        }
        guard !query.isEmpty else { return all }
        return all.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            ($0.location?.localizedCaseInsensitiveContains(query) ?? false) ||
            ($0.description?.localizedCaseInsensitiveContains(query) ?? false) ||
            ($0.frequency?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private func filteredTasks(query: String) -> [PomodoroTask] {
        let all = appState.currentSemesterPomodoroTasks
        guard !query.isEmpty else { return all }
        return all.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            ($0.courseName?.localizedCaseInsensitiveContains(query) ?? false) ||
            ($0.notes?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private let dayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    public var body: some View {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let courses = filteredCourses(query: query)
        let schedules = filteredSchedules(query: query)
        let tasks = filteredTasks(query: query)

        VStack(spacing: 0) {
            // 1. Unified Navigation Header
            ClassFlowSheetHeader(
                title: "事项管理",
                subtitle: "当前学期：\(appState.currentSemester?.name ?? "未指定")",
                onDismiss: { dismiss() }
            ) {
                Button(action: handleAddNew) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text(addBtnTitle)
                    }
                    .font(.system(size: 13, weight: .bold))
                    .classFlowPill(.tinted, horizontalPadding: 12, verticalPadding: 5.5)
                }
                .buttonStyle(.plain)
            }

            // 2. Tab Segmented Control
            HStack {
                Picker("", selection: $selectedTab) {
                    Text("课程 (\(courses.count))").tag(Tab.courses)
                    Text("日程 (\(schedules.count))").tag(Tab.schedules)
                    Text("待办 (\(tasks.count))").tag(Tab.tasks)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 6)

            // 3. Search Bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 13))

                TextField(searchPlaceholder, text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))

                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清除搜索")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(ClassFlowDesign.innerRowFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                    )
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            Divider()

            // 4. Content Views
            Group {
                switch selectedTab {
                case .courses:
                    coursesListView(courses)
                case .schedules:
                    schedulesListView(schedules)
                case .tasks:
                    tasksListView(tasks)
                }
            }
        }
        .frame(width: 560)
        .frame(minHeight: 480, idealHeight: 580, maxHeight: 660)
        .background(Color(nsColor: .windowBackgroundColor))
        // Confirmation dialogs
        .confirmationDialog(
            "确定要删除这门课程吗？",
            isPresented: $isShowingDeleteCourseConfirm,
            presenting: courseToDelete
        ) { target in
            Button("删除 \(target.name)", role: .destructive) {
                appState.deleteCourse(id: target.id)
                courseToDelete = nil
            }
            Button("取消", role: .cancel) { courseToDelete = nil }
        } message: { _ in
            Text("删除后将移除该课程及其所有上课时段。此操作无法撤销。")
        }
        .confirmationDialog(
            "确定要删除此日程吗？",
            isPresented: $isShowingDeleteEventConfirm,
            presenting: eventToDelete
        ) { target in
            let isRec = CalendarEventProjector.normalizedFrequency(target.frequency) != "none"
            Button(isRec ? "删除此日程及其所有重复" : "删除日程", role: .destructive) {
                appState.deleteCalendarEvent(id: target.id)
                eventToDelete = nil
            }
            Button("取消", role: .cancel) { eventToDelete = nil }
        } message: { target in
            let isRec = CalendarEventProjector.normalizedFrequency(target.frequency) != "none"
            Text(isRec ? "删除后将彻底移除重复日程「\(target.title)」及其所有重复实例（如需仅删除单次，请在课表或日程中点击具体日期卡片）。" : "删除后将彻底移除日程「\(target.title)」。")
        }
        .confirmationDialog(
            "确定要删除此待办吗？",
            isPresented: $isShowingDeleteTaskConfirm,
            presenting: taskToDelete
        ) { target in
            Button("删除待办", role: .destructive) {
                appState.deletePomodoroTask(id: target.id)
                taskToDelete = nil
            }
            Button("取消", role: .cancel) { taskToDelete = nil }
        } message: { target in
            Text("确定要删除待办任务「\(target.title)」吗？")
        }
    }

    private var addBtnTitle: String {
        switch selectedTab {
        case .courses: return "添加课程"
        case .schedules: return "添加日程"
        case .tasks: return "添加待办"
        }
    }

    private var searchPlaceholder: String {
        switch selectedTab {
        case .courses: return "搜索课程名称、授课教师、教室..."
        case .schedules: return "搜索日程标题、地点、频次、备注..."
        case .tasks: return "搜索待办标题、关联课程、备注..."
        }
    }

    private func handleAddNew() {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            switch selectedTab {
            case .courses:
                appState.startAddingCourse()
            case .schedules:
                appState.startAddingCalendarEvent()
            case .tasks:
                appState.startAddingPomodoroTask()
            }
        }
    }

    // MARK: - 1. Courses List View

    @ViewBuilder
    private func coursesListView(_ courses: [Course]) -> some View {
        if courses.isEmpty {
            emptyStateView(
                icon: "books.vertical",
                title: searchText.isEmpty ? "当前学期尚未添加任何课程" : "未找到匹配的课程",
                actionTitle: searchText.isEmpty ? "立即添加第一门课程" : nil,
                action: { handleAddNew() }
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(courses) { c in
                        CourseEntityCardRow(
                            course: c,
                            dayNames: dayNames,
                            onEdit: {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    appState.editingCourseInitialMode = .fullCourse
                                    appState.editingOccurrence = nil
                                    appState.editingCourse = c
                                }
                            },
                            onDelete: {
                                courseToDelete = c
                                isShowingDeleteCourseConfirm = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }

    // MARK: - 2. Schedules List View

    @ViewBuilder
    private func schedulesListView(_ schedules: [CalendarEvent]) -> some View {
        if schedules.isEmpty {
            emptyStateView(
                icon: "calendar",
                title: searchText.isEmpty ? "当前学期尚未添加任何日程" : "未找到匹配的日程",
                actionTitle: searchText.isEmpty ? "立即添加第一个日程" : nil,
                action: { handleAddNew() }
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(schedules) { ev in
                        ScheduleEntityCardRow(
                            event: ev,
                            frequencyLabel: frequencyName(ev.frequency),
                            timePart: timePart,
                            onEdit: {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    appState.startEditingCalendarEvent(ev)
                                }
                            },
                            onDelete: {
                                eventToDelete = ev
                                isShowingDeleteEventConfirm = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }

    // MARK: - 3. Tasks List View

    @ViewBuilder
    private func tasksListView(_ tasks: [PomodoroTask]) -> some View {
        if tasks.isEmpty {
            emptyStateView(
                icon: "checklist",
                title: searchText.isEmpty ? "当前学期尚未添加任何待办" : "未找到匹配的待办",
                actionTitle: searchText.isEmpty ? "立即添加第一个待办" : nil,
                action: { handleAddNew() }
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(tasks) { t in
                        TaskEntityCardRow(
                            task: t,
                            onToggleComplete: {
                                appState.toggleTaskCompletion(id: t.id)
                            },
                            onEdit: {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    appState.startEditingPomodoroTask(t)
                                }
                            },
                            onDelete: {
                                taskToDelete = t
                                isShowingDeleteTaskConfirm = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }

    // MARK: - Helpers

    private func emptyStateView(icon: String, title: String, actionTitle: String?, action: @escaping () -> Void) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundColor(.secondary.opacity(0.6))
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
            if let actTitle = actionTitle {
                Button(action: action) {
                    Text(actTitle)
                        .font(.system(size: 13, weight: .bold))
                        .classFlowPill(.primary, horizontalPadding: 16, verticalPadding: 8)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func frequencyName(_ code: String?) -> String {
        let normalized = CalendarEventProjector.normalizedFrequency(code)
        return ScheduleDisplayFormatters.frequencyLabel(normalized) ?? "仅一次"
    }

    private func timePart(_ dt: String) -> String {
        if dt.contains(" ") {
            return String(dt.split(separator: " ").last?.prefix(5) ?? "")
        }
        if dt.contains("T") {
            return String(dt.split(separator: "T").last?.prefix(5) ?? "")
        }
        return String(dt.prefix(5))
    }
}
