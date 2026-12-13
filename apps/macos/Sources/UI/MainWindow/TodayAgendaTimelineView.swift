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
            topAgendaHeader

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
    }

    // MARK: - Top Header (macOS Calendar-Style Single-Row Week & Date Switcher)

    private var topAgendaHeader: some View {
        HStack(alignment: .center, spacing: 5) {
            // Left: Selected Date Title
            Text(formattedDateTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            // Week Switcher with Popover
            HStack(spacing: 1) {
                Button(action: { appState.previousWeek() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(appState.selectedWeek > 1 ? .primary : .secondary.opacity(0.4))
                        .frame(width: 20, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(appState.selectedWeek <= 1)

                Button(action: { isShowingWeekPicker.toggle() }) {
                    HStack(spacing: 3) {
                        Text("第 \(appState.selectedWeek) 周")
                            .font(.system(size: 11.5, weight: .bold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .classFlowPill(.material, horizontalPadding: 7, verticalPadding: 4.5)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $isShowingWeekPicker) {
                    weekPickerPopover
                }

                Button(action: { appState.nextWeek() }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(appState.selectedWeek < (appState.currentSemester?.totalWeeks ?? 20) ? .primary : .secondary.opacity(0.4))
                        .frame(width: 20, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(appState.selectedWeek >= (appState.currentSemester?.totalWeeks ?? 20))
            }

            Spacer(minLength: 4)

            // Today Button (positioned immediately to the left of the weekday selector)
            if selectedDayOfWeek != todayWeekday || !appState.isViewingCurrentWeek {
                Button(action: {
                    appState.jumpToCurrentWeek()
                    selectedDayOfWeek = todayWeekday
                }) {
                    Text("回到今日")
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .classFlowPill(.tinted, horizontalPadding: 8, verticalPadding: 4.5)
                }
                .buttonStyle(.plain)
            }

            // Weekday Selector Strip (周一 ~ 周日 with Date badge) on the right of Week / "回到今日"
            HStack(spacing: 2) {
                ForEach(1...7, id: \.self) { day in
                    let isSelected = (day == selectedDayOfWeek)
                    let isToday = (day == todayWeekday && appState.isViewingCurrentWeek)
                    let dateLabel = dayDateLabel(day)

                    Button(action: {
                        selectedDayOfWeek = day
                    }) {
                        VStack(spacing: 1) {
                            Text(dayNames[day - 1])
                                .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                                .lineLimit(1)

                            if !dateLabel.isEmpty {
                                Text(dateLabel)
                                    .font(.system(size: 8.5, weight: isSelected ? .semibold : .regular, design: .monospaced))
                                    .lineLimit(1)
                                    .opacity(isSelected ? 0.92 : 0.65)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundColor(isSelected ? .white : (isToday ? .accentColor : .secondary))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? Color.accentColor : (isToday ? Color.accentColor.opacity(0.12) : Color.clear))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                    )
            )
            .fixedSize(horizontal: true, vertical: false)

            // Right: "+ 新建日程/待办" Button
            Button(action: {
                createSheetInitialMode = .event
                isShowingCreateTaskSheet = true
            }) {
                HStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .bold))
                    Text("新建日程/待办")
                        .font(.system(size: 11.5, weight: .bold))
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .classFlowPill(.material, horizontalPadding: 9, verticalPadding: 5.5)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, ClassFlowDesign.topBarLeading)
        .padding(.trailing, ClassFlowDesign.topBarTrailing)
        .padding(.top, ClassFlowDesign.topBarTop)
        .padding(.bottom, ClassFlowDesign.topBarBottom)
    }

    private var weekPickerPopover: some View {
        let total = max(1, appState.currentSemester?.totalWeeks ?? 20)
        return VStack(alignment: .leading, spacing: 10) {
            Text("跳转至周次")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.secondary)

            ScrollView(showsIndicators: total > 25) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                    ForEach(1...total, id: \.self) { w in
                        let isSelected = (w == appState.selectedWeek)
                        let isCurrent = (w == appState.calculatedCurrentWeek)

                        Button(action: {
                            appState.selectedWeek = w
                            isShowingWeekPicker = false
                        }) {
                            VStack(spacing: 1) {
                                Text("\(w)")
                                    .font(.system(size: 12, weight: isSelected ? .bold : .medium, design: .monospaced))
                                if isCurrent {
                                    Circle()
                                        .fill(isSelected ? Color.white : Color.accentColor)
                                        .frame(width: 3.5, height: 3.5)
                                }
                            }
                            .foregroundColor(isSelected ? .white : .primary)
                            .frame(width: 36, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 220)
        }
        .padding(14)
        .frame(width: 230)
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
                isPopoverPresented: appState.selectedOccurrence?.id == hero.id && popoverAnchorSource == "hero"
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
                            popoverAnchorSource: $popoverAnchorSource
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
                    Text(taskFilter == .completed ? "暂无已完成的任务" : "今日暂无待办任务")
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
