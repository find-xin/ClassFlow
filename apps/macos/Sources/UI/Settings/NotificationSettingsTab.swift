import SwiftUI
import AppKit
import UserNotifications
import ClassFlowCore

/// Native macOS Settings tab for managing notifications, chimes, floating HUD reminders,
/// course/event/task alert rules, and system health diagnostics.
public struct NotificationSettingsTab: View {
    @Bindable public var appState: AppState

    @State private var isAuthorized: Bool = false
    @State private var runtimeStatus: NotificationRuntimeStatus? = nil
    @State private var statusMessage: String? = nil
    @State private var isTestingNotification: Bool = false
    @State private var statusRefreshTask: Task<Void, Never>? = nil

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        Form {
            // 1. Permission & Diagnostics
            Section("系统权限") {
                HStack {
                    Text("通知授权")
                    Spacer()
                    if isAuthorized {
                        Label("已允许", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("未授权", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                if let status = runtimeStatus {
                    HStack {
                        Text("弹窗样式")
                        Spacer()
                        Text(alertStyleLabel(status.alertStyle))
                            .foregroundStyle(alertStyleColor(status.alertStyle))
                    }

                    HStack {
                        Text("系统提示音")
                        Spacer()
                        Text(settingLabel(status.soundSetting))
                            .foregroundStyle(status.soundSetting == UNNotificationSetting.disabled.rawValue ? .red : .secondary)
                    }
                }

                HStack(spacing: 10) {
                    if !isAuthorized && runtimeStatus?.authorization != UNAuthorizationStatus.denied.rawValue {
                        Button("请求权限") {
                            Task {
                                let granted = (try? await appState.notificationService.requestAccess()) ?? false
                                if granted {
                                    await appState.scheduleNotifications()
                                    statusMessage = "已获取通知权限"
                                } else {
                                    statusMessage = "请在系统设置中允许 ClassFlow 通知"
                                }
                                await refreshStatus()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    if runtimeStatus?.authorization == UNAuthorizationStatus.denied.rawValue {
                        Button("打开系统通知设置") {
                            openSystemNotificationSettings()
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("打开系统通知设置") {
                            openSystemNotificationSettings()
                        }
                    }
                }
            }

            // 2. High-Visibility Alerts & Chime Sound
            Section("提醒方式与提示音") {
                Toggle("桌面悬浮提醒卡片", isOn: $appState.settings.enableFloatingReminderHUD)
                    .onChange(of: appState.settings.enableFloatingReminderHUD) { _, _ in
                        persistAndRefresh()
                    }

                Toggle("高优先级时效性通知", isOn: $appState.settings.enableTimeSensitiveAlerts)
                    .onChange(of: appState.settings.enableTimeSensitiveAlerts) { _, _ in
                        persistAndRefresh()
                    }

                Toggle("菜单栏实时倒计时", isOn: $appState.settings.showMenuBarCountdown)
                    .onChange(of: appState.settings.showMenuBarCountdown) { _, _ in
                        appState.save()
                        appState.reminderCoordinator.restartMenuBarTicker()
                    }

                Toggle("专注时显示桌面悬浮胶囊", isOn: Binding(
                    get: { appState.settings.enableFloatingFocusPill },
                    set: { appState.setFloatingFocusPillVisible($0) }
                ))

                HStack {
                    Picker("提示音", selection: $appState.settings.notificationSoundName) {
                        ForEach(ReminderSoundOption.allCases) { sound in
                            Text(sound.displayName).tag(sound.rawValue)
                        }
                    }
                    .onChange(of: appState.settings.notificationSoundName) { _, newValue in
                        persistAndRefresh()
                        ReminderSoundOption.resolved(from: newValue).playPreview()
                    }

                    Button("试听") {
                        ReminderSoundOption.resolved(from: appState.settings.notificationSoundName).playPreview()
                    }
                    .disabled(appState.settings.notificationSoundName == ReminderSoundOption.silent.rawValue)
                }
            }

            // 3. Course Alerts
            Section("课程提醒") {
                Toggle("课前提醒", isOn: $appState.settings.enableClassAlerts)
                    .onChange(of: appState.settings.enableClassAlerts) { _, _ in
                        persistAndRefresh()
                    }

                if appState.settings.enableClassAlerts {
                    Picker("提前时间", selection: $appState.settings.classAlertMinutes) {
                        Text("提前 5 分钟").tag(5)
                        Text("提前 10 分钟").tag(10)
                        Text("提前 15 分钟").tag(15)
                        Text("提前 30 分钟").tag(30)
                        Text("提前 1 小时").tag(60)
                    }
                    .onChange(of: appState.settings.classAlertMinutes) { _, _ in
                        persistAndRefresh()
                    }

                    Toggle("上课准点二次提醒", isOn: $appState.settings.enableClassStartAlert)
                        .onChange(of: appState.settings.enableClassStartAlert) { _, _ in
                            persistAndRefresh()
                        }
                }
            }

            // 4. Calendar Events & Tasks Alerts
            Section("日程与待办") {
                Toggle("日程提醒", isOn: $appState.settings.enableCalendarAlerts)
                    .onChange(of: appState.settings.enableCalendarAlerts) { _, _ in
                        persistAndRefresh()
                    }

                if appState.settings.enableCalendarAlerts {
                    Picker("默认提前时间", selection: $appState.settings.defaultCalendarAlertMinutes) {
                        Text("日程开始时").tag(0)
                        Text("提前 5 分钟").tag(5)
                        Text("提前 10 分钟").tag(10)
                        Text("提前 15 分钟").tag(15)
                        Text("提前 30 分钟").tag(30)
                        Text("提前 1 小时").tag(60)
                    }
                    .onChange(of: appState.settings.defaultCalendarAlertMinutes) { _, _ in
                        persistAndRefresh()
                    }

                    HStack {
                        Text("全天日程提醒")
                        Spacer()
                        Picker("小时", selection: $appState.settings.allDayAlertHour) {
                            ForEach(6...12, id: \.self) { h in
                                Text(String(format: "%02d 点", h)).tag(h)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 80)
                        .onChange(of: appState.settings.allDayAlertHour) { _, _ in
                            persistAndRefresh()
                        }

                        Text(":")

                        Picker("分钟", selection: $appState.settings.allDayAlertMinute) {
                            ForEach([0, 15, 30, 45], id: \.self) { m in
                                Text(String(format: "%02d 分", m)).tag(m)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 80)
                        .onChange(of: appState.settings.allDayAlertMinute) { _, _ in
                            persistAndRefresh()
                        }
                    }
                }

                Toggle("待办截止提醒", isOn: $appState.settings.enableTaskDueAlerts)
                    .onChange(of: appState.settings.enableTaskDueAlerts) { _, _ in
                        persistAndRefresh()
                    }

                if appState.settings.enableTaskDueAlerts {
                    Picker("待办提前时间", selection: $appState.settings.taskAlertMinutes) {
                        Text("截止时").tag(0)
                        Text("提前 15 分钟").tag(15)
                        Text("提前 30 分钟").tag(30)
                        Text("提前 1 小时").tag(60)
                    }
                    .onChange(of: appState.settings.taskAlertMinutes) { _, _ in
                        persistAndRefresh()
                    }
                }
            }

            // 5. Unified Morning Briefing
            Section("每日早间摘要") {
                Toggle("推送每日行程摘要", isOn: $appState.settings.enableDailyBriefing)
                    .onChange(of: appState.settings.enableDailyBriefing) { _, _ in
                        persistAndRefresh()
                    }

                if appState.settings.enableDailyBriefing {
                    HStack {
                        Text("推送时间")
                        Spacer()
                        Picker("小时", selection: $appState.settings.dailyBriefingHour) {
                            ForEach(5...11, id: \.self) { h in
                                Text(String(format: "%02d 点", h)).tag(h)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 80)
                        .onChange(of: appState.settings.dailyBriefingHour) { _, _ in
                            persistAndRefresh()
                        }

                        Text(":")

                        Picker("分钟", selection: $appState.settings.dailyBriefingMinute) {
                            ForEach([0, 15, 30, 45], id: \.self) { m in
                                Text(String(format: "%02d 分", m)).tag(m)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 80)
                        .onChange(of: appState.settings.dailyBriefingMinute) { _, _ in
                            persistAndRefresh()
                        }
                    }
                }
            }

            // 6. Testing & Queue Management
            Section("测试与队列") {
                if let status = runtimeStatus {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("待发送 \(status.pendingCount) 条（课程 \(status.courseAlertCount ?? 0) · 日程 \(status.calendarAlertCount) · 待办 \(status.taskAlertCount ?? 0) · 摘要 \(status.briefingCount ?? 0)）")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if let upcoming = status.nextAlertsSummary, !upcoming.isEmpty {
                            ForEach(upcoming, id: \.self) { entry in
                                Text("• \(entry)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                HStack(spacing: 8) {
                    Button(isTestingNotification ? "发送中…" : "测试通知") {
                        Task {
                            isTestingNotification = true
                            statusMessage = "2 秒后触发测试通知…"
                            let delivered = await appState.notificationService.sendDiagnosticAlert(
                                soundName: appState.settings.notificationSoundName,
                                timeSensitive: appState.settings.enableTimeSensitiveAlerts
                            )
                            isTestingNotification = false
                            statusMessage = delivered ? "测试通知已送达" : "未收到送达回执，请检查系统通知权限"
                            await refreshStatus()
                        }
                    }
                    .disabled(isTestingNotification || !isAuthorized)

                    Button("预览浮窗") {
                        appState.reminderCoordinator.previewHUD(soundName: appState.settings.notificationSoundName)
                    }

                    Spacer(minLength: 4)

                    Button("刷新排期") {
                        Task {
                            appState.save()
                            await appState.scheduleNotifications()
                            await refreshStatus()
                            if let status = runtimeStatus {
                                statusMessage = "已刷新（待发送 \(status.pendingCount) 条）"
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    Button("取消全部", role: .destructive) {
                        Task {
                            await appState.cancelAllNotifications()
                            await refreshStatus()
                            statusMessage = "已取消全部待发送提醒"
                        }
                    }
                }

                if let message = statusMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .task {
            await refreshStatus()
        }
        .onDisappear {
            statusRefreshTask?.cancel()
            statusRefreshTask = nil
        }
    }

    private func persistAndRefresh() {
        // `appState.save()` already schedules debounced `scheduleNotificationsIfNeeded`;
        // avoid firing a redundant second IPC pass and only refresh diagnostics once settled.
        appState.save()
        statusRefreshTask?.cancel()
        statusRefreshTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await refreshStatus()
        }
    }

    private func refreshStatus() async {
        isAuthorized = await appState.notificationService.checkAccess()
        runtimeStatus = await appState.notificationService.diagnosticStatus()
    }

    private func openSystemNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func alertStyleLabel(_ raw: Int?) -> String {
        switch raw {
        case UNAlertStyle.none.rawValue: return "无弹窗"
        case UNAlertStyle.banner.rawValue: return "横幅（自动消失）"
        case UNAlertStyle.alert.rawValue: return "提醒（持续显示）"
        default: return "未知"
        }
    }

    private func alertStyleColor(_ raw: Int?) -> Color {
        switch raw {
        case UNAlertStyle.none.rawValue: return .red
        case UNAlertStyle.banner.rawValue: return .orange
        case UNAlertStyle.alert.rawValue: return .green
        default: return .secondary
        }
    }

    private func settingLabel(_ raw: Int?) -> String {
        switch raw {
        case UNNotificationSetting.enabled.rawValue: return "已开启"
        case UNNotificationSetting.disabled.rawValue: return "已关闭"
        case UNNotificationSetting.notSupported.rawValue: return "不支持"
        default: return "未知"
        }
    }
}
