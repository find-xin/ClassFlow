import SwiftUI
import ClassFlowCore

extension StudyFocusView {
    // MARK: - Focus Arena Card

    var focusArenaCard: some View {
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

    var arenaTopControls: some View {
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
                Button {
                    customTargetTitle = ""
                    isShowingCustomTargetSheet = true
                } label: {
                    Label("自定义目标…", systemImage: "pencil")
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

    var isInBreakPhase: Bool {
        timerState == .shortBreak || timerState == .longBreak
    }

    var isFocusSessionPaused: Bool {
        appState.focusSession?.pausedAt != nil
    }

    var shouldShowSessionSecondaryActions: Bool {
        isRunning || appState.focusSession != nil || isInBreakPhase
    }

    var primaryActionTitle: String {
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

    var phaseBadgeTitle: String {
        if isFocusSessionPaused || (isInBreakPhase && !isRunning) {
            return "已暂停"
        }
        return timerState.rawValue
    }

    var clockSubtitleText: String {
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

    var actionButtonsBar: some View {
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

    var radialClockView: some View {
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
            subtitleText: clockSubtitleText
        )
    }

    // MARK: - Task List Card

    var focusTaskListCard: some View {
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

    var timerPhaseColor: Color {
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
}
