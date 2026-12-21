import SwiftUI
import AppKit
import ClassFlowCore

/// Streamlined Pomodoro ToDo (番茄ToDo) companion view for the "学习" tab.
/// Integrates task-oriented study goals, course-linked ToDos, clean radial clock focus engine
/// (Pomodoro & Count-up), ambient white noise, and focus analytics without clutter.
public struct StudyFocusView: View {
    @Bindable public var appState: AppState
    public var isTabActive: Bool = true

    // 1. Focus Engine State (番茄钟 & 正向计时)
    @State private var focusMode: FocusMode = .pomodoro
    @State private var timerState: TimerPhase = .idle
    @State private var focusDurationMinutes: Int = 25
    @State private var isRunning: Bool = false
    @State private var completedPomodoroCount: Int = 0
    @State private var breakEndDate: Date? = nil
    @State private var breakPausedRemainingSeconds: Int? = nil

    // 3. Task Management Filter & Sheet
    public enum TaskFilter: String, CaseIterable, Identifiable {
        case inProgress = "进行中"
        case all = "全部"
        case completed = "已完成"
        public var id: String { rawValue }
    }
    @State private var taskFilter: TaskFilter = .inProgress
    @State private var isShowingCreateTaskSheet: Bool = false
    @State private var isConfirmingClearHistory: Bool = false
    @State private var pendingDeleteTask: PomodoroTask? = nil

    // 4. Timer Phases
    public enum TimerPhase: String {
        case idle = "准备就绪"
        case focusing = "专注中"
        case shortBreak = "短休息 (5分钟)"
        case longBreak = "长休息 (15分钟)"
    }

    // 5. Inspirational Quotes
    private let quotes = [
        "自律给自由，专注致远方。",
        "星光不问赶路人，时光不负有心人。",
        "流水不争先，争的是滔滔不绝。",
        "保持热爱，奔赴山海。",
        "所有努力的痕迹，时间都看得见。"
    ]
    @State private var quoteIndex: Int = 0

    // 6. Sub-Tab Switching (专注时钟 vs 统计与热力图)
    public enum StudySubTab: String, CaseIterable, Identifiable {
        case focusTimer = "专注时钟"
        case statistics = "统计与热力图"
        public var id: String { rawValue }
    }
    @State private var selectedSubTab: StudySubTab = .focusTimer

    public init(appState: AppState, isTabActive: Bool = true, initialSubTab: StudySubTab = .focusTimer) {
        self.appState = appState
        self.isTabActive = isTabActive
        self._selectedSubTab = State(initialValue: initialSubTab)
    }

    // MARK: - Computed Properties

    private var activeTask: PomodoroTask? {
        guard let id = appState.activePomodoroTaskId else { return nil }
        return appState.pomodoroTasks.first(where: { $0.id == id })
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
        VStack(spacing: 0) {
            // Clean Top Bar with Window Controls Spacing
            HStack(alignment: .center, spacing: 14) {
                Picker("", selection: $selectedSubTab) {
                    ForEach(StudySubTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 220)

                Spacer()
            }
            .padding(.leading, ClassFlowDesign.topBarLeading)
            .padding(.trailing, ClassFlowDesign.topBarTrailing)
            .padding(.top, ClassFlowDesign.topBarTop)
            .padding(.bottom, 12)

            // Content Area
            ScrollView(showsIndicators: true) {
                VStack(spacing: 20) {
                    if selectedSubTab == .statistics {
                        PomodoroStatisticsView(appState: appState)
                    } else {
                        // 1. Focus Arena Card
                        focusArenaCard

                        // 2. Study ToDo Task Management (待办任务清单 - 番茄ToDo核心)
                        focusTaskListCard

                        // 3. Recent Focus Sessions Log (专注记录时间轴)
                        if !appState.pomodoroRecords.isEmpty {
                            StudyRecentRecordsCard(
                                records: appState.pomodoroRecords,
                                onClearHistory: { isConfirmingClearHistory = true }
                            )
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 4)
                .padding(.bottom, 76)
            }
        }
        .sheet(isPresented: $isShowingCreateTaskSheet) {
            PomodoroTaskCreateSheet(appState: appState) {
                isShowingCreateTaskSheet = false
            }
        }
        .onAppear { restoreFocusSession() }
        .onChange(of: appState.focusSession) { oldSession, _ in restoreFocusSession(previousSession: oldSession) }
        .onChange(of: focusDurationMinutes) { _, newValue in
            guard appState.focusSession == nil && !isRunning else { return }
            let clamped = max(1, min(360, newValue))
            if clamped != newValue {
                focusDurationMinutes = clamped
            }
        }
        .alert("清空专注历史", isPresented: $isConfirmingClearHistory) {
            Button("取消", role: .cancel) {}
            Button("确认清空", role: .destructive) {
                appState.clearPomodoroRecords()
            }
        } message: {
            Text("将清空全部 \(appState.pomodoroRecords.count) 条专注记录并同步至云端，此操作无法撤销。")
        }
        .alert("删除待办", isPresented: Binding(
            get: { pendingDeleteTask != nil },
            set: { if !$0 { pendingDeleteTask = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteTask = nil }
            Button("删除", role: .destructive) {
                if let task = pendingDeleteTask {
                    appState.deletePomodoroTask(id: task.id)
                }
                pendingDeleteTask = nil
            }
        } message: {
            Text("确定删除待办「\(pendingDeleteTask?.title ?? "")」吗？")
        }
    }

    // MARK: - Focus Arena Card

    private var focusArenaCard: some View {
        VStack(spacing: 18) {
            arenaTopControls
            radialClockView
            if appState.focusSession == nil && !isRunning && focusMode == .pomodoro && timerState == .idle {
                StudyDurationPresetsBar(
                    focusDurationMinutes: $focusDurationMinutes,
                    onDurationChanged: { mins in
                        appState.settings.preferredFocusMinutes = mins
                        appState.save()
                    }
                )
            }
            Text(quotes[quoteIndex])
                .font(.system(size: 12, weight: .medium, design: .serif))
                .foregroundColor(.secondary.opacity(0.85))
                .padding(.vertical, 2)
            actionButtonsBar
        }
        .frame(maxWidth: .infinity)
        .classFlowCard(padding: 22)
    }

    private var arenaTopControls: some View {
        HStack(spacing: 12) {
            // Mode Switcher
            HStack(spacing: 2) {
                Button(action: {
                    guard appState.focusSession == nil && !isRunning else { return }
                    focusMode = .pomodoro
                    appState.settings.preferredFocusMode = "pomodoro"
                    appState.save()
                    resetTimerState()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "timer")
                            .font(.system(size: 11))
                        Text("番茄钟")
                            .font(.system(size: 12.5, weight: focusMode == .pomodoro ? .bold : .medium))
                    }
                    .foregroundColor(focusMode == .pomodoro ? .white : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(focusMode == .pomodoro ? Color.accentColor : Color.clear)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(appState.focusSession != nil || isRunning)

                Button(action: {
                    guard appState.focusSession == nil && !isRunning else { return }
                    focusMode = .countUp
                    appState.settings.preferredFocusMode = "countUp"
                    appState.save()
                    resetTimerState()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "stopwatch")
                            .font(.system(size: 11))
                        Text("正向计时")
                            .font(.system(size: 12.5, weight: focusMode == .countUp ? .bold : .medium))
                    }
                    .foregroundColor(focusMode == .countUp ? .white : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(focusMode == .countUp ? Color.accentColor : Color.clear)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(appState.focusSession != nil || isRunning)
            }
            .padding(3)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.6))
            .clipShape(Capsule())

            Spacer()

            // Active Goal Pill Selector
            Menu {
                Button("自由专注 (不绑定任务)") {
                    appState.activePomodoroTaskId = nil
                }
                Divider()
                ForEach(appState.currentSemesterPomodoroTasks.filter { !$0.isCompleted }) { task in
                    Button(task.title) {
                        appState.activePomodoroTaskId = task.id
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "target")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.accentColor)

                    if let task = activeTask {
                        Text("目标：\(task.title)")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)

                        if let cName = task.courseName {
                            Text(cName)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.accentColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Color.accentColor.opacity(0.12))
                                .clipShape(Capsule())
                        }

                        HStack(spacing: 3) {
                            Image(systemName: "clock")
                                .font(.system(size: 10))
                            Text("\(task.totalFocusMinutes)/\(task.effectiveTargetMinutes)m")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                        }
                        .foregroundColor(.secondary)
                    } else {
                        Text("点击关联目标待办...")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                    }

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .frame(maxWidth: 260, alignment: .leading)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.7))
                .clipShape(Capsule())
            }
            .menuStyle(.borderlessButton)
            .disabled(appState.focusSession != nil)

            // Floating Pill Toggle (reflects effective visibility & remembers user preference)
            let pillActive = appState.settings.enableFloatingFocusPill && !appState.isFloatingPillHiddenForSession
            Button(action: {
                appState.setFloatingFocusPillVisible(!pillActive)
            }) {
                HStack(spacing: 4) {
                    Image(systemName: pillActive ? "pip.fill" : "pip")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("悬浮计时")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(pillActive ? .accentColor : .secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    Capsule()
                        .fill(pillActive ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06))
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("专注时在桌面显示迷你悬浮计时胶囊（记住选择）")

            // Phase Badge
            Text(phaseBadgeTitle)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(timerPhaseColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(timerPhaseColor.opacity(0.12))
                .clipShape(Capsule())
        }
    }

    private var isInBreakPhase: Bool {
        timerState == .shortBreak || timerState == .longBreak
    }

    private var isFocusSessionPaused: Bool {
        appState.focusSession?.pausedAt != nil
    }

    private var shouldShowSessionSecondaryActions: Bool {
        isRunning || appState.focusSession != nil || isInBreakPhase
    }

    private var primaryActionTitle: String {
        if isInBreakPhase {
            return isRunning ? "暂停休息" : "继续休息"
        }
        if isRunning {
            return "暂停专注"
        }
        if isFocusSessionPaused {
            return "继续专注"
        }
        return "开始专注"
    }

    private var phaseBadgeTitle: String {
        if isFocusSessionPaused || (isInBreakPhase && !isRunning) {
            return "已暂停"
        }
        return timerState.rawValue
    }

    private var clockSubtitleText: String {
        if isInBreakPhase {
            return isRunning ? "休息中" : "已暂停"
        }
        if isFocusSessionPaused {
            return "已暂停"
        }
        if focusMode == .countUp {
            return isRunning ? "已专注" : "正向计时"
        }
        return isRunning ? "剩余时间" : "准备就绪"
    }

    private var actionButtonsBar: some View {
        HStack(spacing: 16) {
            // Start / Pause / Resume
            Button(action: toggleTimer) {
                HStack(spacing: 8) {
                    Image(systemName: isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 14))
                    Text(primaryActionTitle)
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 32)
                .padding(.vertical, 11)
                .background(
                    LinearGradient(
                        colors: [Color.accentColor, Color.accentColor.opacity(0.85)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(0.12), radius: 6, y: 3)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            // Secondary Session Controls: Harvest & Reset (or Skip Break during break phase)
            if shouldShowSessionSecondaryActions {
                if isInBreakPhase {
                    Button(action: skipBreakPhase) {
                        HStack(spacing: 5) {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 12))
                            Text("跳过休息")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .classFlowPill(.material, horizontalPadding: 16, verticalPadding: 9)
                    }
                    .buttonStyle(.plain)
                    .help("结束休息，返回准备专注状态")
                } else {
                    Button(action: harvestPomodoro) {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13))
                            Text("结算")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .classFlowPill(.material, horizontalPadding: 16, verticalPadding: 9)
                    }
                    .buttonStyle(.plain)
                    .help("结束并结算当前专注（满 1 分钟计入统计）")
                }

                // Reset
                Button(action: resetTimerState) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 36, height: 36)
                        .background(Color(nsColor: .textBackgroundColor).opacity(0.6))
                        .clipShape(Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("重置当前专注")
                .accessibilityLabel("重置当前专注")
            }
        }
    }

    // MARK: - Clock Subview (Isolated 1Hz Leaf View)

    private var radialClockView: some View {
        FocusLiveClockView(
            session: appState.focusSession,
            focusMode: focusMode,
            focusDurationMinutes: focusDurationMinutes,
            timerState: timerState,
            isRunning: isRunning,
            breakEndDate: breakEndDate,
            breakPausedRemainingSeconds: breakPausedRemainingSeconds,
            activeTask: activeTask,
            isVisible: selectedSubTab == .focusTimer && appState.isMainWindowVisible && isTabActive,
            subtitleText: clockSubtitleText,
            onPomodoroExpired: { handleTimerCompletion() },
            onBreakExpired: { handleBreakCompletion() }
        )
    }

    // MARK: - Task List Card

    private var focusTaskListCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("待办清单")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.primary)
                }

                Spacer()

                // Filter Segment
                Picker("", selection: $taskFilter) {
                    ForEach(TaskFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 190)

                // Add Task Button (+)
                Button(action: {
                    isShowingCreateTaskSheet = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("新建待办")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .classFlowPill(.material, horizontalPadding: 12, verticalPadding: 6)
                }
                .buttonStyle(.plain)
            }

            let tasks = filteredTasks
            if tasks.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text(taskFilter == .completed ? "暂无已完成待办" : "暂无待办任务，点击上方新建添加")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(tasks) { task in
                        StudyTaskRowView(
                            task: task,
                            appState: appState,
                            isRunning: isRunning,
                            onToggleTimer: { toggleTimer() },
                            onStartFreshTimer: { startFocusFromTaskRow() },
                            onRequestDelete: { pendingDeleteTask = task }
                        )
                    }
                }
            }
        }
        .classFlowCard()
    }

    private var timerPhaseColor: Color {
        if isFocusSessionPaused || (isInBreakPhase && !isRunning) {
            return .orange
        }
        switch timerState {
        case .focusing: return .accentColor
        case .shortBreak: return Color(hex: "#56A3A6")
        case .longBreak: return Color(hex: "#8E7DBE")
        case .idle: return .secondary
        }
    }

    // MARK: - Timer Logic

    private func restoreFocusSession(previousSession: FocusSession? = nil) {
        guard let session = appState.focusSession else {
            // Preserve active/paused break phases across tab switches unless already expired.
            if isInBreakPhase {
                if let end = breakEndDate, end <= Date() {
                    handleBreakCompletion()
                }
                return
            }
            if let previousSession,
               previousSession.mode == .pomodoro,
               previousSession.pausedAt == nil,
               previousSession.remainingSeconds(at: Date()) <= 1,
               timerState == .focusing {
                enterBreakPhaseAfterPomodoro()
                return
            }
            focusMode = (appState.settings.preferredFocusMode == "countUp") ? .countUp : .pomodoro
            focusDurationMinutes = max(1, min(360, appState.settings.preferredFocusMinutes))
            isRunning = false
            timerState = .idle
            breakEndDate = nil
            breakPausedRemainingSeconds = nil
            return
        }
        focusMode = session.mode
        focusDurationMinutes = max(1, min(360, session.durationMinutes))
        isRunning = (session.pausedAt == nil)
        timerState = .focusing
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
    }

    /// Starting a task from its row must always start a focus session, even while a break
    /// countdown is paused/running after a completed pomodoro.
    private func startFocusFromTaskRow() {
        if isInBreakPhase {
            skipBreakPhase()
        }
        toggleTimer()
    }

    private func toggleTimer() {
        if isInBreakPhase {
            let defaultBreakSecs = (timerState == .longBreak) ? 15 * 60 : 5 * 60
            if isRunning {
                let remaining = max(1, Int(ceil((breakEndDate ?? Date()).timeIntervalSinceNow)))
                breakPausedRemainingSeconds = remaining
                breakEndDate = nil
                isRunning = false
            } else {
                let remaining = max(1, breakPausedRemainingSeconds ?? defaultBreakSecs)
                breakEndDate = Date().addingTimeInterval(TimeInterval(remaining))
                breakPausedRemainingSeconds = nil
                isRunning = true
            }
            return
        }
        let safeDuration = max(1, min(360, focusDurationMinutes))
        focusDurationMinutes = safeDuration
        if appState.focusSession != nil {
            appState.toggleFocusPause()
        } else {
            appState.settings.preferredFocusMode = (focusMode == .countUp) ? "countUp" : "pomodoro"
            appState.settings.preferredFocusMinutes = safeDuration
            appState.startFocusSession(
                taskId: activeTask?.id,
                title: activeTask?.title ?? "自由心流专注",
                mode: focusMode,
                durationMinutes: safeDuration,
                courseId: activeTask?.courseId,
                courseName: activeTask?.courseName
            )
        }
        restoreFocusSession()
    }

    private func skipBreakPhase() {
        isRunning = false
        timerState = .idle
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
        focusMode = (appState.settings.preferredFocusMode == "countUp") ? .countUp : .pomodoro
        focusDurationMinutes = max(1, min(360, appState.settings.preferredFocusMinutes))
    }

    private func resetTimerState() {
        appState.cancelActiveFocusSession()
        isRunning = false
        timerState = .idle
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
    }

    private func handleTimerCompletion() {
        guard timerState == .focusing else { return }
        appState.completeActiveFocusSessionAndNotify()
        quoteIndex = (quoteIndex + 1) % quotes.count
        enterBreakPhaseAfterPomodoro()
    }

    private func enterBreakPhaseAfterPomodoro() {
        completedPomodoroCount += 1

        let breakMins = (completedPomodoroCount % 4 == 0) ? 15 : 5
        timerState = (breakMins == 15) ? .longBreak : .shortBreak
        breakEndDate = nil
        breakPausedRemainingSeconds = breakMins * 60
        isRunning = false
    }

    private func handleBreakCompletion() {
        guard isInBreakPhase else { return }
        ReminderSoundOption.resolved(from: appState.settings.notificationSoundName).playPreview()
        timerState = .idle
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
        isRunning = false
    }

    private func harvestPomodoro() {
        if appState.focusSession != nil {
            do {
                try appState.finishFocusSession()
                appState.syncFloatingFocusPill()
                appState.reminderCoordinator.restartMenuBarTicker()
            } catch {
                appState.importErrorMessage = "保存专注记录失败：\(error.localizedDescription)"
                return
            }
        }
        breakEndDate = nil
        breakPausedRemainingSeconds = nil
        isRunning = false
        timerState = .idle
    }
}
