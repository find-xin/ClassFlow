import SwiftUI
import ClassFlowCore

/// Dedicated agenda timeline view for the "日程" tab, designed after macOS native Calendar.
/// Showcases today's schedule, next class countdown hero card, integrated course timetable items,
/// and daily study tasks/todos with instant one-click focus linkage.
public struct TodayAgendaTimelineView: View {
    @Bindable public var appState: AppState
    public var isTabActive: Bool = true

    @State private var selectedDayOfWeek: Int = Calendar.current.component(.weekday, from: Date()) == 1 ? 7 : (Calendar.current.component(.weekday, from: Date()) - 1)
    @State private var isShowingCreateTaskSheet: Bool = false
    @State private var createSheetInitialMode: ScheduleItemCreateSheet.ItemMode = .event
    @State private var isShowingWeekPicker: Bool = false
    @State private var taskFilter: TaskFilter = .inProgress
    @State private var popoverAnchorSource: String = "list"

    public enum TaskFilter: String, CaseIterable, Identifiable {
        case inProgress = "待办中"
        case all = "全部"
        case completed = "已完成"
        public var id: String { rawValue }
    }

    private let dayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    public init(appState: AppState, isTabActive: Bool = true) {
        self.appState = appState
        self.isTabActive = isTabActive
    }

    // MARK: - Computed Properties

    private var weekDates: [String] {
        appState.currentWeekDates
    }

    private func dayDateLabel(_ day: Int) -> String {
        guard day >= 1 && day <= weekDates.count else { return "" }
        let dateStr = weekDates[day - 1]
        let parts = dateStr.split(separator: "-")
        guard parts.count == 3 else { return "" }
        return "\(parts[1])/\(parts[2])"
    }

    private var currentWeekItems: [TimelineItem] {
        appState.currentWeekOccurrences
    }

    private var selectedDayItems: [TimelineItem] {
        AgendaTimelinePolicy.sorted(currentWeekItems.filter { $0.dayOfWeek == selectedDayOfWeek })
    }

    private var todayWeekday: Int {
        let weekday = Calendar.current.component(.weekday, from: Date())
        return weekday == 1 ? 7 : (weekday - 1)
    }

    private static let titleDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.timeZone = .autoupdatingCurrent
        df.dateFormat = "M月d日 EEEE"
        return df
    }()

    private var formattedDateTitle: String {
        if selectedDayOfWeek >= 1 && selectedDayOfWeek <= weekDates.count,
           let parsed = SharedFormatters.parseYYYYMMDD(weekDates[selectedDayOfWeek - 1]) {
            return Self.titleDateFormatter.string(from: parsed)
        }
        return Self.titleDateFormatter.string(from: Date())
    }

    private var filteredTasks: [PomodoroTask] {
        let tasks = appState.currentSemesterPomodoroTasks
        switch taskFilter {
        case .inProgress:
            return tasks.filter { !$0.isCompleted }
        case .completed:
            return tasks.filter { $0.isCompleted }
        case .all:
            return tasks
        }
    }

    // MARK: - Body

    public var body: some View {
        let sectionModeEventIds = Set(appState.calendarEvents.filter { $0.timeMode == "sections" }.map(\.id))
        let dayItems = selectedDayItems
        let tasks = filteredTasks

        VStack(spacing: 0) {
            // 1. Top Bar: Date title, Day Pager & New Task Action (Window Controls Safe)
            TodayAgendaHeaderView(
                appState: appState,
                selectedDayOfWeek: $selectedDayOfWeek,
                isShowingWeekPicker: $isShowingWeekPicker,
                formattedDateTitle: formattedDateTitle,
                todayWeekday: todayWeekday,
                dayNames: dayNames,
                dayDateLabel: dayDateLabel,
                onCreateTapped: {
                    createSheetInitialMode = .event
                    isShowingCreateTaskSheet = true
                }
            )

            // 2. Scrollable Agenda Content
            ScrollView(showsIndicators: true) {
                VStack(alignment: .leading, spacing: 20) {
                    // Reuse AppState's per-minute cached menuBarSnapshot and stop 60s ticks when hidden/occluded.
                    if appState.isMainWindowVisible && isTabActive {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            heroSection(now: context.date, sectionModeEventIds: sectionModeEventIds)
                        }
                    } else {
                        heroSection(now: Date(), sectionModeEventIds: sectionModeEventIds)
                    }

                    // Integrated Sections: Schedule Courses & Tasks
                    HStack(alignment: .top, spacing: 18) {
                        dayCourseScheduleColumn(dayItems: dayItems, sectionModeEventIds: sectionModeEventIds)
                            .frame(maxWidth: .infinity)

                        dayTasksColumn(tasks: tasks)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 4)
                .padding(.bottom, 76)
            }
        }
        .sheet(isPresented: $isShowingCreateTaskSheet) {
            ScheduleItemCreateSheet(appState: appState, initialMode: createSheetInitialMode) {
                isShowingCreateTaskSheet = false
                createSheetInitialMode = .event
            }
        }
        .onAppear {
            if selectedDayOfWeek != appState.selectedDayOfWeek {
                selectedDayOfWeek = appState.selectedDayOfWeek
            }
        }
        .onChange(of: appState.selectedDayOfWeek) { _, newDay in
            if selectedDayOfWeek != newDay {
                selectedDayOfWeek = newDay
            }
        }
    }

    // MARK: - Upcoming Hero Card Helper

    @ViewBuilder
    private func heroSection(now: Date, sectionModeEventIds: Set<UUID>) -> some View {
        let snapshot = appState.menuBarSnapshot(at: now)
        if let hero = snapshot.ongoing?.item ?? snapshot.next?.item {
            let showsSections = hero.startSection > 0 && (hero.sourceType == .course || (hero.calendarEventId.map { sectionModeEventIds.contains($0) } ?? false))
            AgendaHeroCard(
                appState: appState,
                item: hero,
                showsSections: showsSections,
                popoverAnchorSource: $popoverAnchorSource,
                isPopoverPresented: appState.selectedOccurrence?.id == hero.id && popoverAnchorSource == "hero" && isTabActive,
                isTabActive: isTabActive
            )
            .equatable()
        } else {
            noUpcomingHeroCard
        }
    }

    private var noUpcomingHeroCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color(hex: "#56A3A6").opacity(0.15))
                    .frame(width: 48, height: 48)

                Image(systemName: "sparkles")
                    .font(.system(size: 22))
                    .foregroundColor(Color(hex: "#56A3A6"))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("今日暂无未结课表日程")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
            }

            Spacer()

            Button(action: {
                createSheetInitialMode = .event
                isShowingCreateTaskSheet = true
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                    Text("添加今日安排")
                        .font(.system(size: 12.5, weight: .bold))
                }
                .classFlowPill(.material, horizontalPadding: 14, verticalPadding: 7)
            }
            .buttonStyle(.plain)
        }
        .classFlowCard()
    }

    // MARK: - Left Column: Course Schedule for Day

    private func dayCourseScheduleColumn(dayItems: [TimelineItem], sectionModeEventIds: Set<UUID>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(dayNames[selectedDayOfWeek - 1]) 课程日程")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.primary)
                }

                Spacer()

                Button(action: {
                    appState.settings.selectedTab = "timetable"
                }) {
                    HStack(spacing: 3) {
                        Text("全周课表")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.primary.opacity(0.8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if dayItems.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "cup.and.saucer")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary.opacity(0.4))
                    Text("这一天没有课表课程安排")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    Text("享受自习与休息时光，或在右侧安排待办")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.8))
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.5))
                )
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(dayItems) { item in
                        AgendaClassRowView(
                            appState: appState,
                            item: item,
                            showsSections: item.startSection > 0 && (item.sourceType == .course || (item.calendarEventId.map { sectionModeEventIds.contains($0) } ?? false)),
                            popoverAnchorSource: $popoverAnchorSource,
                            isTabActive: isTabActive
                        )
                    }
                }
            }
        }
        .classFlowCard()
    }

    // MARK: - Right Column: Day Study ToDos & Tasks

    private func dayTasksColumn(tasks: [PomodoroTask]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("学期待办")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                Picker("", selection: $taskFilter) {
                    ForEach(TaskFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 170)
            }

            if tasks.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "checklist")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary.opacity(0.4))
                    Text(taskFilter == .completed ? "暂无已完成的任务" : "当前学期暂无待办任务")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)

                    Button(action: {
                        createSheetInitialMode = .task
                        isShowingCreateTaskSheet = true
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                            Text("新建待办目标")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .classFlowPill(.material, horizontalPadding: 12, verticalPadding: 5)
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.5))
                )
            } else {
                LazyVStack(spacing: 9) {
                    ForEach(tasks) { task in
                        AgendaTaskRowView(appState: appState, task: task)
                    }
                }
            }
        }
        .classFlowCard()
    }
}
