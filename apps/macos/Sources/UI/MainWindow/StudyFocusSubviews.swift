import SwiftUI
import AppKit
import ClassFlowCore

/// Isolated 1Hz clock leaf view so ticking updates only redraw the radial ring and digits,
/// never re-evaluating task lists, history rows, pickers, or statistics charts.
struct FocusLiveClockView: View {
    let session: FocusSession?
    let focusMode: FocusMode
    let focusDurationMinutes: Int
    let timerState: StudyFocusView.TimerPhase
    let isRunning: Bool
    let breakEndDate: Date?
    let breakPausedRemainingSeconds: Int?
    let activeTask: PomodoroTask?
    let isVisible: Bool
    let subtitleText: String
    let onPomodoroExpired: () -> Void
    let onBreakExpired: () -> Void

    @State private var expiredSessionId: UUID? = nil
    @State private var expiredBreakTarget: Date? = nil

    var body: some View {
        if isRunning && isVisible {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                clockBody(now: context.date)
            }
        } else {
            clockBody(now: Date())
        }
    }

    private func clockBody(now: Date) -> some View {
        let isBreak = (timerState == .shortBreak || timerState == .longBreak)
        let breakTotal = (timerState == .longBreak) ? 15 * 60 : 5 * 60

        let displaySeconds: Int
        let progressValue: Double
        let detailText: String

        if isBreak {
            let remaining = isRunning
                ? max(0, Int(ceil((breakEndDate ?? now).timeIntervalSince(now))))
                : max(0, breakPausedRemainingSeconds ?? breakTotal)
            displaySeconds = remaining
            progressValue = breakTotal > 0 ? Double(breakTotal - remaining) / Double(breakTotal) : 0
            detailText = "\(timerState.rawValue) · 放松一下"
            if isRunning, remaining == 0, let end = breakEndDate, expiredBreakTarget != end {
                Task { @MainActor in
                    guard expiredBreakTarget != end else { return }
                    expiredBreakTarget = end
                    onBreakExpired()
                }
            }
        } else if let session {
            displaySeconds = session.mode == .countUp ? session.elapsedSeconds(at: now) : session.remainingSeconds(at: now)
            progressValue = session.mode == .countUp ? 1.0 : session.progress(at: now)
            detailText = session.detailedProgressText(at: now, targetMinutes: activeTask?.effectiveTargetMinutes)
            if session.mode != .countUp && session.isCompleted(at: now) && expiredSessionId != session.id {
                let sId = session.id
                Task { @MainActor in
                    guard expiredSessionId != sId else { return }
                    expiredSessionId = sId
                    onPomodoroExpired()
                }
            }
        } else if focusMode == .countUp {
            displaySeconds = 0
            progressValue = 1.0
            if let task = activeTask {
                detailText = "目标 \(task.effectiveTargetMinutes) 分钟 · 随时可结算"
            } else {
                detailText = "正向心流 · 实时记录专注时长"
            }
        } else {
            displaySeconds = focusDurationMinutes * 60
            progressValue = 0.0
            detailText = "计划专注 \(focusDurationMinutes) 分钟"
        }

        return VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.06), lineWidth: 14)
                    .frame(width: 220, height: 220)

                Circle()
                    .trim(from: 0, to: CGFloat(min(1.0, max(0.0, progressValue))))
                    .stroke(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.7)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .frame(width: 220, height: 220)
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 4) {
                    Text(FocusSession.formatClock(displaySeconds))
                        .font(.system(size: 46, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(.primary)

                    Text(subtitleText)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }

            Text(detailText)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.primary.opacity(0.05)))
        }
        .padding(.vertical, 6)
    }
}

/// Isolated ToDo row view keeping hover state local so moving the pointer across tasks does not invalidate sibling rows.
struct StudyTaskRowView: View {
    let task: PomodoroTask
    let appState: AppState
    let isRunning: Bool
    let onToggleTimer: () -> Void
    let onRequestDelete: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            Button(action: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    appState.toggleTaskCompletion(id: task.id)
                }
            }) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundColor(task.isCompleted ? Color(hex: "#56A3A6") : .secondary.opacity(0.6))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(task.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(task.isCompleted ? .secondary : .primary)
                        .strikethrough(task.isCompleted, color: .secondary.opacity(0.6))

                    if let cName = task.courseName {
                        Text(cName)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    Text(task.priority.rawValue)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(hex: task.priority.colorHex))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color(hex: task.priority.colorHex).opacity(0.12))
                        .clipShape(Capsule())

                    if let d = task.dueDate, !d.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "calendar.badge.clock")
                                .font(.system(size: 9))
                            Text(d)
                                .font(.system(size: 9, design: .monospaced))
                        }
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(Capsule())
                    }

                    if let f = task.frequency, f != "none" {
                        let label: String = {
                            switch f {
                            case "daily": return "每天"
                            case "workdays": return "工作日"
                            case "weekly": return "每周"
                            case "monthly": return "每月"
                            default: return f
                            }
                        }()
                        Text(label)
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.05))
                            .clipShape(Capsule())
                    }
                }

                if let n = task.notes, !n.isEmpty {
                    Text(n)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 11))
                Text("\(task.totalFocusMinutes)/\(task.effectiveTargetMinutes)m")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(0.06))
            .clipShape(Capsule())

            if !task.isCompleted {
                let isCurrentSessionTask = (appState.focusSession?.taskId == task.id)
                Button(action: {
                    if appState.focusSession == nil {
                        appState.startFocusForTask(task)
                        onToggleTimer()
                    } else if isCurrentSessionTask {
                        onToggleTimer()
                    } else {
                        appState.activePomodoroTaskId = task.id
                        if var session = appState.focusSession {
                            session.taskId = task.id
                            session.title = task.title
                            session.courseId = task.courseId
                            session.courseName = task.courseName
                            appState.focusSession = session
                            appState.save()
                            appState.syncFloatingFocusPill()
                        }
                    }
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: isCurrentSessionTask && isRunning ? "timer" : "play.fill")
                            .font(.system(size: 9))
                        Text(isCurrentSessionTask && isRunning ? "计时中" : (isCurrentSessionTask ? "继续" : "开始"))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(isCurrentSessionTask ? .white : .primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(isCurrentSessionTask ? Color.accentColor : Color.primary.opacity(0.08))
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            Button(role: .destructive, action: onRequestDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary.opacity(0.6))
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("删除待办")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .classFlowInnerRow(isHovered: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            appState.startEditingPomodoroTask(task)
        }
    }
}

struct StudyDurationPresetsBar: View {
    @Binding var focusDurationMinutes: Int
    let onDurationChanged: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach([15, 25, 45, 60], id: \.self) { mins in
                Button(action: {
                    focusDurationMinutes = mins
                    onDurationChanged(mins)
                }) {
                    Text("\(mins)m")
                        .font(.system(size: 12, weight: focusDurationMinutes == mins ? .bold : .medium))
                        .foregroundColor(focusDurationMinutes == mins ? .white : .primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(focusDurationMinutes == mins ? Color.accentColor : Color.primary.opacity(0.06))
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 3) {
                TextField("45", value: $focusDurationMinutes, format: .number)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .frame(width: 38)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .onSubmit {
                        let clamped = max(1, min(360, focusDurationMinutes))
                        focusDurationMinutes = clamped
                        onDurationChanged(clamped)
                    }

                Text("m")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 4)
        }
    }
}

struct StudyRecentRecordsCard: View {
    let records: [PomodoroRecord]
    let onClearHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("最近专注记录")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                Text("共记录 \(records.count) 次专注")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                if !records.isEmpty {
                    Button(role: .destructive, action: onClearHistory) {
                        Text("清空历史")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.red.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 8) {
                ForEach(records.prefix(5)) { rec in
                    focusRecordRow(record: rec)
                }
            }
        }
        .classFlowCard()
    }

    private func focusRecordRow(record: PomodoroRecord) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.badge.checkmark.fill")
                .font(.system(size: 14))
                .foregroundColor(.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.taskTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                if let cName = record.courseName {
                    Text(cName)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Text(record.focusMode.rawValue)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.06))
                .clipShape(Capsule())

            Text("\(record.durationMinutes) 分钟")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(.primary)

            Text(SharedFormatters.formatHHMM(record.completedAt))
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .classFlowInnerRow(cornerRadius: 10)
    }
}
