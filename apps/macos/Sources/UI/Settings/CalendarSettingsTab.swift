import SwiftUI
import AppKit
import ClassFlowCore

/// Settings tab for macOS EventKit Calendar synchronization.
public struct CalendarSettingsTab: View {
    @Bindable public var appState: AppState

    @State private var accessStatus: CalendarAccessStatus = .notDetermined
    @State private var isExecuting: Bool = false
    @State private var statusMessage: String? = nil
    @State private var isShowingClearAlert: Bool = false
    @State private var lastSavedCalendarName: String = ""

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Authorization Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("系统日历授权状态")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        HStack {
                            Text("日历访问权限")
                                .font(.system(size: 14))
                            Spacer()
                            switch accessStatus {
                            case .fullAccess:
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                    Text("已完整授权 (Full Access)")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.green)
                                }
                            case .denied:
                                HStack(spacing: 4) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.red)
                                    Text("已拒绝访问")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.red)
                                }
                            case .restricted:
                                HStack(spacing: 4) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.orange)
                                    Text("权限受限")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.orange)
                                }
                            case .notDetermined:
                                HStack(spacing: 4) {
                                    Image(systemName: "questionmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                    Text("未设置")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)

                        if accessStatus == .denied || accessStatus == .restricted {
                            Divider().padding(.leading, 14)

                            HStack {
                                Spacer()
                                Button {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                                        NSWorkspace.shared.open(url)
                                    }
                                } label: {
                                    Text("打开系统日历隐私设置")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 5)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        } else if accessStatus != .fullAccess {
                            Divider().padding(.leading, 14)

                            HStack {
                                Spacer()
                                Button {
                                    Task {
                                        let granted = (try? await appState.calendarService.requestAccess()) ?? false
                                        await refreshStatus()
                                        if granted {
                                            statusMessage = "已成功获取系统日历权限！"
                                        } else {
                                            statusMessage = "未能获取系统日历权限，请前往系统设置 > 隐私与安全性 > 日历中开启。"
                                        }
                                    }
                                } label: {
                                    Text("请求系统日历权限")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 5)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                    }
                    .classFlowFormCard(cornerRadius: 12)
                }

                // 2. Sync Options Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("同步选项")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            Text("目标日历名称")
                                .font(.system(size: 14))
                            Spacer(minLength: 12)
                            TextField("", text: $appState.settings.calendarName)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 240)
                                .onSubmit {
                                    lastSavedCalendarName = appState.settings.calendarName
                                    appState.save()
                                }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        Divider().padding(.leading, 14)

                        HStack {
                            Text("上课前提醒")
                                .font(.system(size: 14))
                            Spacer()
                            Picker("", selection: Binding(
                                get: { appState.settings.calendarReminderMinutes ?? 0 },
                                set: {
                                    let next = $0 == 0 ? nil : $0
                                    if appState.settings.calendarReminderMinutes != next {
                                        appState.settings.calendarReminderMinutes = next
                                        appState.save()
                                    }
                                }
                            )) {
                                Text("不提醒").tag(0)
                                Text("提前 5 分钟").tag(5)
                                Text("提前 10 分钟").tag(10)
                                Text("提前 15 分钟").tag(15)
                                Text("提前 30 分钟").tag(30)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 140, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        Divider().padding(.leading, 14)

                        HStack {
                            Text("备注包含教师与节次")
                                .font(.system(size: 14))
                            Spacer()
                            Toggle("", isOn: $appState.settings.calendarIncludeNotes)
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .onChange(of: appState.settings.calendarIncludeNotes) { _, _ in
                                    appState.save()
                                }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)

                        if let lastSync = appState.settings.lastCalendarSyncTime {
                            Divider().padding(.leading, 14)

                            HStack {
                                Text("上次同步")
                                    .font(.system(size: 14))
                                Spacer()
                                Text(Self.formattedSyncTime(lastSync))
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                        }

                        Divider().padding(.leading, 14)

                        HStack {
                            Text("已同步日程")
                                .font(.system(size: 14))
                            Spacer()
                            Text("\(appState.calendarMappings.count) 个")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                    }
                    .classFlowFormCard(cornerRadius: 12)
                }

                // 3. Sync Actions Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("同步操作")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            Button {
                                performCalendarSync()
                            } label: {
                                HStack(spacing: 6) {
                                    if isExecuting {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                                    Text("同步到系统日历")
                                }
                                .font(.system(size: 12.5, weight: .bold))
                                .classFlowPill(
                                    .primary,
                                    horizontalPadding: 14,
                                    verticalPadding: 5,
                                    isEnabled: !(isExecuting || accessStatus != .fullAccess)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(isExecuting || accessStatus != .fullAccess)

                            Button {
                                isShowingClearAlert = true
                            } label: {
                                Text("清空已同步日程")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .classFlowPill(
                                        .danger,
                                        horizontalPadding: 12,
                                        verticalPadding: 5,
                                        isEnabled: !(isExecuting || accessStatus != .fullAccess || appState.calendarMappings.isEmpty)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(isExecuting || accessStatus != .fullAccess || appState.calendarMappings.isEmpty)

                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)

                        if let message = statusMessage {
                            Divider().padding(.leading, 14)

                            HStack {
                                Text(message)
                                    .font(.caption)
                                    .foregroundStyle(message.contains("失败") || message.contains("未能") ? .red : .secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                    }
                    .classFlowFormCard(cornerRadius: 12)
                }

                // 4. Historical Cancellation Maintenance Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("历史取消记录维护")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 4)

                    CalendarCancellationMaintenanceView(appState: appState)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .classFlowFormCard(cornerRadius: 12)
                }
            }
            .padding(ClassFlowDesign.sheetPadding)
        }
        .onAppear {
            lastSavedCalendarName = appState.settings.calendarName
        }
        .task {
            await refreshStatus()
        }
        .onDisappear {
            if appState.settings.calendarName != lastSavedCalendarName {
                lastSavedCalendarName = appState.settings.calendarName
                appState.save()
            }
        }
        .alert("确认清空已同步日历？", isPresented: $isShowingClearAlert) {
            Button("取消", role: .cancel) {}
            Button("确认清空", role: .destructive) {
                performClearCalendar()
            }
        } message: {
            Text("将从系统日历「\(appState.settings.calendarName)」中移除所有 ClassFlow 相关的课程日程。")
        }
    }

    private func refreshStatus() async {
        accessStatus = await appState.calendarService.checkAccess()
    }

    private func performCalendarSync() {
        isExecuting = true
        statusMessage = "正在同步课程到系统日历..."
        Task {
            do {
                let result = try await appState.syncToSystemCalendar()
                await refreshStatus()
                isExecuting = false
                if result.errors.isEmpty {
                    statusMessage = "同步成功：新增 \(result.createdCount) 个，更新 \(result.updatedCount) 个，删除 \(result.deletedCount) 个日程。"
                } else {
                    statusMessage = "部分同步失败（\(result.errors.count) 项错误）：新增 \(result.createdCount) 个，更新 \(result.updatedCount) 个，删除 \(result.deletedCount) 个。"
                }
            } catch {
                isExecuting = false
                statusMessage = "同步失败：\(error.localizedDescription)"
            }
        }
    }

    private static func formattedSyncTime(_ iso: String) -> String {
        guard let date = SharedFormatters.date(fromISO8601: iso) else { return iso }
        return SharedFormatters.formatDateTime(date)
    }

    private func performClearCalendar() {
        isExecuting = true
        statusMessage = "正在清空系统日历..."
        Task {
            do {
                let count = try await appState.clearSystemCalendar()
                await refreshStatus()
                isExecuting = false
                statusMessage = "已成功移除 \(count) 个已同步的日程。"
            } catch {
                isExecuting = false
                statusMessage = "清空失败：\(error.localizedDescription)"
            }
        }
    }
}
