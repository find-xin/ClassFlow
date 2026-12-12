import SwiftUI
import AppKit
import ClassFlowCore

/// Native macOS 15 menu bar companion popover offering a clean "Now & Next" glance
/// at today's timetable with instant collapsible drawers and one-click focus.
public struct MenuBarCompanionView: View {
    @Bindable public var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss

    @State private var showCompleted: Bool = false
    @State private var showLater: Bool = false
    @State private var isPopoverVisible: Bool = false

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        Group {
            if isPopoverVisible {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    content(now: context.date)
                }
            } else {
                content(now: Date())
            }
        }
        .frame(width: 300)
        .onAppear {
            isPopoverVisible = true
            appState.openMainWindowAction = { openWindow(id: "main") }
            appState.openSettingsAction = { openSettings() }
        }
        .onDisappear { isPopoverVisible = false }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let snapshot = appState.menuBarSnapshot(at: now)
        let nowMinutes = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)

        VStack(alignment: .leading, spacing: 8) {
            if let session = appState.focusSession {
                let targetMinutes = session.taskId.flatMap { id in
                    appState.pomodoroTasks.first(where: { $0.id == id })?.effectiveTargetMinutes
                }
                let pillActive = appState.settings.enableFloatingFocusPill && !appState.isFloatingPillHiddenForSession
                MenuBarFocusBannerView(
                    session: session,
                    targetMinutes: targetMinutes,
                    isPillVisible: pillActive,
                    isVisible: isPopoverVisible,
                    onTap: {
                        openMainWindow()
                        appState.settings.selectedTab = "study"
                        dismiss()
                    },
                    onTogglePause: {
                        appState.toggleFocusPause()
                    },
                    onFinish: {
                        appState.completeActiveFocusSessionAndNotify()
                    },
                    onTogglePill: {
                        appState.setFloatingFocusPillVisible(!pillActive)
                    }
                )
            }

            if !snapshot.allDayItems.isEmpty {
                allDayStrip(items: snapshot.allDayItems)
            }

            if !snapshot.completed.isEmpty {
                completedSection(entries: snapshot.completed)
            }

            if snapshot.ongoing == nil && snapshot.next == nil {
                emptyOrFinishedCard(completedCount: snapshot.completed.count)
            } else {
                if let ongoing = snapshot.ongoing {
                    ongoingHeroCard(
                        entry: ongoing,
                        concurrentCount: snapshot.concurrentOngoing.count,
                        nowMinutes: nowMinutes
                    )
                }

                if let next = snapshot.next {
                    nextUpCard(
                        entry: next,
                        isPrimaryHero: snapshot.ongoing == nil,
                        nowMinutes: nowMinutes
                    )
                }
            }

            if !snapshot.later.isEmpty {
                laterSection(entries: snapshot.later)
            }

            Divider()
                .opacity(0.4)
                .padding(.top, 2)

            footerView
        }
        .padding(10)
    }

    // MARK: - All-Day Strip

    private func allDayStrip(items: [TimelineItem]) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 10.5))
                .foregroundColor(.orange)
            Text("全天")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(.secondary)
            Text(items.map(\.title).joined(separator: "、"))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.primary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    // MARK: - Completed Collapsible Drawer

    private func completedSection(entries: [MenuBarScheduleSnapshot.Entry]) -> some View {
        let firstClock = entries.first?.item.startTime ?? ""
        let lastClock = entries.last?.item.endTime ?? ""
        let spanText = (!firstClock.isEmpty && !lastClock.isEmpty) ? "\(firstClock)–\(lastClock)" : ""

        return VStack(alignment: .leading, spacing: 4) {
            Button {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    showCompleted.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary.opacity(0.75))

                    Text("已结束 \(entries.count) 项")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.secondary)

                    Spacer()

                    if !spanText.isEmpty {
                        Text(spanText)
                            .font(.system(size: 10.5, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(.secondary.opacity(0.7))
                    }

                    Image(systemName: showCompleted ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.secondary.opacity(0.75))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.035))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCompleted {
                ScrollView(.vertical, showsIndicators: entries.count > 5) {
                    LazyVStack(spacing: 2) {
                        ForEach(entries) { entry in
                            MenuBarCompactRow(entry: entry, isCompleted: true) {
                                jumpToOccurrence(entry.item)
                            }
                        }
                    }
                }
                .frame(maxHeight: min(CGFloat(entries.count) * 32, 148))
            }
        }
    }

    // MARK: - Ongoing Hero Card

    private func ongoingHeroCard(
        entry: MenuBarScheduleSnapshot.Entry,
        concurrentCount: Int,
        nowMinutes: Int
    ) -> some View {
        let accent = Color(hex: entry.item.color)
        let remaining = entry.remainingMinutes(at: nowMinutes)
        let progress = entry.progress(at: nowMinutes)
        let detailLine: String = {
            if concurrentCount > 0 && !entry.subtitleText.isEmpty {
                return "\(entry.subtitleText) · +\(concurrentCount) 并行"
            } else if concurrentCount > 0 {
                return "+\(concurrentCount) 项并行"
            }
            return entry.subtitleText
        }()

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle()
                    .fill(accent)
                    .frame(width: 6, height: 6)

                Text("进行中 · 还剩 \(MenuBarTimelinePolicy.formatDuration(remaining))")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(accent)

                Spacer()

                if appState.settings.enableStudyModule {
                    Button {
                        openMainWindow()
                        appState.startFocusForCourse(entry.item)
                        dismiss()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("专注")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundColor(accent)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(accent.opacity(0.12))
                        )
                    }
                    .buttonStyle(.plain)
                    .help("针对该安排开启专注计时")
                }
            }

            Button {
                jumpToOccurrence(entry.item)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.item.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        if !detailLine.isEmpty {
                            Text(detailLine)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 6)

                    Text(entry.timeRangeText)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(.primary.opacity(0.8))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(accent.opacity(0.16))
                    Capsule(style: .continuous)
                        .fill(accent)
                        .frame(width: max(4, geo.size.width * progress))
                }
            }
            .frame(height: 2.5)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accent.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(accent.opacity(0.20), lineWidth: 0.75)
        )
    }

    // MARK: - Next Up Card

    private func nextUpCard(
        entry: MenuBarScheduleSnapshot.Entry,
        isPrimaryHero: Bool,
        nowMinutes: Int
    ) -> some View {
        let accent = Color(hex: entry.item.color)
        let minsUntil = entry.startsInMinutes(at: nowMinutes)
        let isSoon = minsUntil <= 20
        let statusPrefix = isSoon ? "即将开始" : "下一项"

        return Button {
            jumpToOccurrence(entry.item)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isSoon ? Color.orange : accent)
                        .frame(width: 6, height: 6)

                    Text("\(statusPrefix) · \(MenuBarTimelinePolicy.formatDuration(minsUntil))后")
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(isSoon ? .orange : .secondary)

                    Spacer()

                    Text(entry.timeRangeText)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(entry.item.title)
                        .font(.system(size: isPrimaryHero ? 13 : 12.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if !entry.subtitleText.isEmpty {
                        Text(entry.subtitleText)
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSoon ? Color.orange.opacity(0.08) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSoon ? Color.orange.opacity(0.24) : Color.clear, lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Later Section

    private func laterSection(entries: [MenuBarScheduleSnapshot.Entry]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if entries.count <= 2 {
                VStack(spacing: 2) {
                    ForEach(entries) { entry in
                        MenuBarCompactRow(entry: entry, isCompleted: false) {
                            jumpToOccurrence(entry.item)
                        }
                    }
                }
            } else {
                Button {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        showLater.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)

                        Text("稍后还有 \(entries.count) 项")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.primary.opacity(0.85))

                        Spacer()

                        Image(systemName: showLater ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.secondary.opacity(0.75))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.035))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showLater {
                    ScrollView(.vertical, showsIndicators: entries.count > 5) {
                        LazyVStack(spacing: 2) {
                            ForEach(entries) { entry in
                                MenuBarCompactRow(entry: entry, isCompleted: false) {
                                    jumpToOccurrence(entry.item)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: min(CGFloat(entries.count) * 32, 184))
                }
            }
        }
    }

    // MARK: - Empty / Finished State

    private func emptyOrFinishedCard(completedCount: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: completedCount > 0 ? "checkmark.seal.fill" : "cup.and.saucer.fill")
                .font(.system(size: 18))
                .foregroundColor(completedCount > 0 ? .green : .secondary)

            VStack(alignment: .leading, spacing: 2) {
                Text(completedCount > 0 ? "今日安排已全部完成" : "今日暂无安排")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.primary)
                Text(completedCount > 0 ? "已完成 \(completedCount) 项" : "点击下方 + 快速添加")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    // MARK: - Footer

    private var footerView: some View {
        HStack(spacing: 6) {
            Button("打开主课表") {
                openMainWindow()
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .font(.system(size: 11.5, weight: .medium))

            Spacer()

            MenuBarFooterIconButton(systemName: "plus", helpText: "新建日程或待办") {
                openMainWindow()
                appState.startAddingCalendarEvent()
                dismiss()
            }

            MenuBarFooterIconButton(systemName: "gearshape", helpText: "偏好设置") {
                openPreferencesWindow()
            }

            Button("退出") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundColor(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .help("退出 ClassFlow")
        }
    }

    // MARK: - Window & Selection Actions

    private func openPreferencesWindow() {
        appState.openSettingsAction = { openSettings() }
        let openNativeSettings = openSettings
        NSApp.activate(ignoringOtherApps: true)
        openNativeSettings()
        dismiss()

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            NSApp.activate(ignoringOtherApps: true)
            if let settingsWin = NSApp.windows.first(where: {
                ($0.isVisible || $0.isMiniaturized) && (
                    $0.identifier?.rawValue.localizedCaseInsensitiveContains("settings") == true ||
                    $0.title == "设置" ||
                    $0.title == "偏好设置" ||
                    $0.title == "Settings"
                )
            }) {
                if settingsWin.isMiniaturized { settingsWin.deminiaturize(nil) }
                settingsWin.makeKeyAndOrderFront(nil)
            } else {
                openMainWindow()
                appState.isShowingSettings = true
            }
        }
    }

    private func openMainWindow() {
        appState.openMainWindowAction = { openWindow(id: "main") }
        appState.openSettingsAction = { openSettings() }
        appState.bringMainWindowToFront()
    }

    private func jumpToOccurrence(_ item: TimelineItem) {
        appState.openMainWindowAction = { openWindow(id: "main") }
        appState.openSettingsAction = { openSettings() }
        appState.openOccurrenceInTimetable(item)
        dismiss()
    }
}

/// Isolated focus countdown banner with inline Pause/Resume, Finish, and Floating Pill controls.
private struct MenuBarFocusBannerView: View {
    let session: FocusSession
    let targetMinutes: Int?
    let isPillVisible: Bool
    let isVisible: Bool
    let onTap: () -> Void
    let onTogglePause: () -> Void
    let onFinish: () -> Void
    let onTogglePill: () -> Void

    var body: some View {
        if session.pausedAt == nil && isVisible {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                bannerCard(now: context.date)
            }
        } else {
            bannerCard(now: Date())
        }
    }

    private func bannerCard(now: Date) -> some View {
        let isPaused = session.pausedAt != nil
        let isCountUp = session.mode == .countUp
        let displaySeconds = isCountUp ? session.elapsedSeconds(at: now) : session.remainingSeconds(at: now)
        let clock = FocusSession.formatClock(displaySeconds)
        let progress = session.progress(at: now)
        let detail = session.detailedProgressText(at: now, targetMinutes: targetMinutes)

        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button(action: onTap) {
                    HStack(spacing: 7) {
                        Image(systemName: isPaused ? "pause.circle.fill" : (isCountUp ? "stopwatch.fill" : "timer"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(isPaused ? .orange : .accentColor)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(session.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)

                            Text(detail)
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Text(clock)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(isPaused ? .orange : .accentColor)
            }

            if !isCountUp {
                let clampedProgress = max(0.001, CGFloat(min(1.0, max(0.0, progress))))
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.primary.opacity(0.08))
                    Rectangle()
                        .fill(isPaused ? Color.orange : Color.accentColor)
                        .scaleEffect(x: clampedProgress, y: 1, anchor: .leading)
                }
                .clipShape(Capsule())
                .frame(height: 3)
            }

            HStack(spacing: 6) {
                Button(action: onTogglePause) {
                    Label(isPaused ? "继续" : "暂停", systemImage: isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button(action: onFinish) {
                    Label("结算", systemImage: "checkmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color.green.opacity(0.14)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: onTogglePill) {
                    Label(isPillVisible ? "隐藏浮窗" : "桌面浮窗", systemImage: isPillVisible ? "pip.fill" : "pip")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color.primary.opacity(0.05)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.accentColor.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.accentColor.opacity(0.22), lineWidth: 0.75)
        )
    }
}

/// Compact row with isolated hover state to prevent whole-popover invalidation on pointer movement.
private struct MenuBarCompactRow: View {
    let entry: MenuBarScheduleSnapshot.Entry
    let isCompleted: Bool
    let onTap: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.secondary.opacity(0.7))
                        .frame(width: 8)
                } else {
                    Circle()
                        .fill(Color(hex: entry.item.color))
                        .frame(width: 6.5, height: 6.5)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.item.title)
                        .font(.system(size: 11.5, weight: isCompleted ? .regular : .medium))
                        .foregroundColor(isCompleted ? .secondary : .primary)
                        .lineLimit(1)

                    if !entry.subtitleText.isEmpty && !isCompleted {
                        Text(entry.subtitleText)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                Text(entry.timeRangeText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered in
            isHovered = hovered
        }
    }
}

private struct MenuBarFooterIconButton: View {
    let systemName: String
    let helpText: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(isHovered ? .primary : .secondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(isHovered ? 0.10 : 0.05))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovered in
            isHovered = hovered
        }
    }
}
