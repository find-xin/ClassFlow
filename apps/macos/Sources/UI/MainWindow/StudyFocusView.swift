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
    @State var focusMode: FocusMode = .pomodoro
    @State var timerState: TimerPhase = .idle
    @State var focusDurationMinutes: Int = 25
    @State var isRunning: Bool = false
    @State var completedPomodoroCount: Int = 0
    @State var breakEndDate: Date? = nil
    @State var breakPausedRemainingSeconds: Int? = nil

    // 3. Task Management Filter & Sheet
    public enum TaskFilter: String, CaseIterable, Identifiable {
        case inProgress = "进行中"
        case all = "全部"
        case completed = "已完成"
        public var id: String { rawValue }
    }
    @State var taskFilter: TaskFilter = .inProgress
    @State var isShowingCreateTaskSheet: Bool = false
    @State var isShowingCustomTargetSheet: Bool = false
    @State var customTargetTitle: String = ""
    @State var isConfirmingClearHistory: Bool = false
    @State var pendingDeleteTask: PomodoroTask? = nil

    // 4. Timer Phases
    public enum TimerPhase: String {
        case idle = "准备就绪"
        case focusing = "专注中"
        case shortBreak = "短休息 (5分钟)"
        case longBreak = "长休息 (15分钟)"
    }

    // 5. Inspirational Quotes
    let quotes = [
        "自律给自由，专注致远方。",
        "星光不问赶路人，时光不负有心人。",
        "流水不争先，争的是滔滔不绝。",
        "保持热爱，奔赴山海。",
        "所有努力的痕迹，时间都看得见。"
    ]
    @State var quoteIndex: Int = 0

    // 6. Sub-Tab Switching (专注时钟 vs 统计与热力图)
    public enum StudySubTab: String, CaseIterable, Identifiable {
        case focusTimer = "专注时钟"
        case statistics = "统计与热力图"
        public var id: String { rawValue }
    }
    @State var selectedSubTab: StudySubTab = .focusTimer

    public init(appState: AppState, isTabActive: Bool = true, initialSubTab: StudySubTab = .focusTimer) {
        self.appState = appState
        self.isTabActive = isTabActive
        self._selectedSubTab = State(initialValue: initialSubTab)
    }

    // MARK: - Computed Properties

    var activeTask: PomodoroTask? {
        guard let id = appState.activePomodoroTaskId else { return nil }
        return appState.pomodoroTasks.first(where: { $0.id == id })
    }

    var filteredTasks: [PomodoroTask] {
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

    var activePomodoroExpirationTaskId: String {
        guard let session = appState.focusSession, session.mode != .countUp, session.pausedAt == nil else {
            return ""
        }
        return "\(session.id.uuidString)|\(session.startedAt.timeIntervalSinceReferenceDate)|\(session.durationMinutes)|\(session.accumulatedSeconds)"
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
        .sheet(isPresented: $isShowingCustomTargetSheet) {
            StudyCustomTargetSheet(
                title: $customTargetTitle,
                onCancel: {
                    isShowingCustomTargetSheet = false
                },
                onConfirm: {
                    if appState.setFocusTargetTitle(customTargetTitle) != nil {
                        isShowingCustomTargetSheet = false
                    }
                }
            )
        }
        .onAppear { restoreFocusSession() }
        .onChange(of: appState.focusSession) { oldSession, _ in restoreFocusSession(previousSession: oldSession) }
        .onChange(of: isTabActive) { _, active in
            if active {
                checkPendingTimerExpirations()
            }
        }
        .onChange(of: appState.isMainWindowVisible) { _, visible in
            if visible {
                checkPendingTimerExpirations()
            }
        }
        .task(id: breakEndDate) {
            guard let end = breakEndDate, isRunning, isInBreakPhase else { return }
            let remaining = end.timeIntervalSinceNow
            if remaining > 0 {
                try? await Task.sleep(for: .seconds(remaining))
            }
            guard !Task.isCancelled else { return }
            if breakEndDate == end && isRunning && isInBreakPhase {
                handleBreakCompletion()
            }
        }
        .task(id: activePomodoroExpirationTaskId) {
            guard let session = appState.focusSession,
                  session.mode != .countUp,
                  session.pausedAt == nil else { return }
            let remaining = TimeInterval(session.remainingSeconds(at: Date()))
            if remaining > 0 {
                try? await Task.sleep(for: .seconds(remaining))
            }
            guard !Task.isCancelled else { return }
            if let current = appState.focusSession,
               current.id == session.id,
               current.mode != .countUp,
               current.pausedAt == nil,
               current.isCompleted(at: Date()) {
                handleTimerCompletion()
            }
        }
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
}

private struct StudyCustomTargetSheet: View {
    @Binding var title: String
    let onCancel: () -> Void
    let onConfirm: () -> Void
    @FocusState private var isTitleFocused: Bool

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            ClassFlowFormHeader(
                title: "自定义专注目标",
                confirmTitle: "确定",
                confirmEnabled: !trimmedTitle.isEmpty,
                onCancel: onCancel,
                onConfirm: onConfirm
            )

            VStack(alignment: .leading, spacing: 10) {
                Text("输入目标名称；确认后会设为番茄钟 / 正向计时的当前目标，并保存为待办。")
                    .font(.system(size: 12.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                TextField("例如：高数复习、背单词", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(ClassFlowDesign.innerRowFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                            )
                    )
                    .focused($isTitleFocused)
                    .onChange(of: title) { _, newValue in
                        if newValue.count > 80 {
                            title = String(newValue.prefix(80))
                        }
                    }
                    .onSubmit {
                        if !trimmedTitle.isEmpty {
                            onConfirm()
                        }
                    }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(width: 360)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            isTitleFocused = true
        }
    }
}
