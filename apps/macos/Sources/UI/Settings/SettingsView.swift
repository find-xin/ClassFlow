import SwiftUI
import AppKit
import ClassFlowCore

/// Native macOS preferences hub with instant tab switching, full-area hit targets,
/// single-scroll tab containers (zero nested ScrollView + grouped Form stutter), and live About metadata.
public struct SettingsView: View {
    @Bindable public var appState: AppState
    public var onDismiss: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCategory: String = "general"
    @State private var visitedCategories: Set<String> = ["general"]
    @State private var hoveredCategory: String? = nil
    @State private var copiedDiagnostics: Bool = false
    @State private var isConfirmingClearHistory: Bool = false

    public init(appState: AppState, initialCategory: String = "general", onDismiss: (() -> Void)? = nil) {
        self.appState = appState
        self.onDismiss = onDismiss
        self._selectedCategory = State(initialValue: initialCategory)
        self._visitedCategories = State(initialValue: [initialCategory])
    }

    public static let preferredWidth: CGFloat = 530
    public static let preferredHeight: CGFloat = 530

    public static let categories: [(id: String, name: String, icon: String)] = [
        ("general", "通用", "gearshape"),
        ("ai", "AI / ChatGPT", "sparkles"),
        ("calendar", "日历", "calendar"),
        ("notifications", "通知", "bell"),
        ("sync", "云同步", "icloud"),
        ("about", "关于", "info.circle")
    ]

    public var body: some View {
        VStack(spacing: 0) {
            // 1. Clean CachyOS-aligned Header
            HStack(alignment: .center) {
                Text("偏好设置")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                Button {
                    if let onDismiss {
                        onDismiss()
                    } else {
                        dismiss()
                    }
                } label: {
                    Text("完成")
                        .font(.system(size: 13, weight: .bold))
                        .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 5)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, ClassFlowDesign.sheetPadding)
            .frame(height: ClassFlowDesign.sheetHeaderHeight)

            // 2. Centered Capsule Category Bar
            HStack(spacing: 4) {
                ForEach(Self.categories, id: \.id) { cat in
                    let isSelected = (selectedCategory == cat.id)
                    let isHovered = (hoveredCategory == cat.id)
                    let selectedBg = colorScheme == .dark
                        ? Color.white.opacity(0.92)
                        : Color(red: 0.13, green: 0.13, blue: 0.14)
                    let unselectedBg = isHovered ? Color.primary.opacity(0.06) : Color.clear
                    let selectedFg = colorScheme == .dark
                        ? Color(red: 0.11, green: 0.11, blue: 0.12)
                        : Color.white
                    let unselectedFg = isHovered ? Color.primary : Color.primary.opacity(0.78)

                    Button(action: {
                        visitedCategories.insert(cat.id)
                        selectedCategory = cat.id
                    }) {
                        HStack(spacing: 4.5) {
                            Image(systemName: cat.icon)
                                .font(.system(size: 11.5, weight: .medium))
                            Text(cat.name)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundColor(isSelected ? selectedFg : unselectedFg)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(isSelected ? selectedBg : unselectedBg)
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .onHover { isInside in
                        if isInside {
                            hoveredCategory = cat.id
                        } else if hoveredCategory == cat.id {
                            hoveredCategory = nil
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 12)

            Divider()

            // 3. Lazy keep-alive tab host — avoids destroying/rebuilding Form NSScrollView hierarchies on switch
            ZStack {
                lazyCategory("general") {
                    ScrollView {
                        generalCategoryView
                            .padding(20)
                    }
                }
                lazyCategory("ai") {
                    AISettingsTab(appState: appState)
                }
                lazyCategory("calendar") {
                    CalendarSettingsTab(appState: appState)
                }
                lazyCategory("notifications") {
                    NotificationSettingsTab(appState: appState)
                }
                lazyCategory("sync") {
                    SyncSettingsTab(appState: appState)
                }
                lazyCategory("about") {
                    ScrollView {
                        aboutCategoryView
                            .padding(20)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: Self.preferredWidth, height: Self.preferredHeight)
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("清空专注历史", isPresented: $isConfirmingClearHistory) {
            Button("取消", role: .cancel) {}
            Button("确认清空", role: .destructive) {
                appState.clearPomodoroRecords()
            }
        } message: {
            Text("将清空全部 \(appState.pomodoroRecords.count) 条专注记录并同步至云端，此操作无法撤销。")
        }
    }

    @ViewBuilder
    private func lazyCategory<Content: View>(_ id: String, @ViewBuilder content: () -> Content) -> some View {
        let isActive = (selectedCategory == id)
        if visitedCategories.contains(id) || isActive {
            content()
                .opacity(isActive ? 1 : 0)
                .allowsHitTesting(isActive)
                .accessibilityHidden(!isActive)
                .zIndex(isActive ? 1 : 0)
        }
    }

    // MARK: - General Tab

    private var generalCategoryView: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Appearance Card
            VStack(alignment: .leading, spacing: 10) {
                Text("外观与显示")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    HStack {
                        Text("主题外观")
                            .font(.system(size: 14))
                        Spacer()
                        Picker("", selection: $appState.settings.themeMode) {
                            Text("跟随系统").tag("system")
                            Text("浅色").tag("light")
                            Text("深色").tag("dark")
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 200)
                        .onChange(of: appState.settings.themeMode) { _, _ in
                            appState.save()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    HStack {
                        Text("菜单栏常驻图标")
                            .font(.system(size: 14))
                        Spacer()
                        Toggle("", isOn: $appState.settings.enableMenuBarExtra)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .onChange(of: appState.settings.enableMenuBarExtra) { _, _ in
                                appState.save()
                            }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("显示学习 / 专注模块")
                                .font(.system(size: 14))
                            Text("在底部标签中显示「学习」，并启用课程卡片一键专注")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $appState.settings.enableStudyModule)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .onChange(of: appState.settings.enableStudyModule) { _, enabled in
                                if !enabled && appState.settings.selectedTab == "study" {
                                    appState.settings.selectedTab = "timetable"
                                }
                                appState.save()
                            }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .classFlowFormCard(cornerRadius: 12)
            }

            // Quick Jump to Appearance and Profiles
            VStack(alignment: .leading, spacing: 10) {
                Text("快速定制")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    Button(action: {
                        if let onDismiss {
                            onDismiss()
                        } else {
                            dismiss()
                        }
                        appState.bringMainWindowToFront()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            appState.isShowingAppearance = true
                        }
                    }) {
                        HStack {
                            Label("课表外观与壁纸", systemImage: "paintbrush")
                                .font(.system(size: 14))
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Divider().padding(.leading, 16)

                    Button(action: {
                        if let onDismiss {
                            onDismiss()
                        } else {
                            dismiss()
                        }
                        appState.bringMainWindowToFront()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            appState.isShowingSectionProfiles = true
                        }
                    }) {
                        HStack {
                            Label("作息时间表", systemImage: "clock")
                                .font(.system(size: 14))
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .classFlowFormCard(cornerRadius: 12)
            }

            // Data & History Management
            VStack(alignment: .leading, spacing: 10) {
                Text("数据管理")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("专注记录")
                                .font(.system(size: 14))
                            Text("已记录 \(appState.pomodoroRecords.count) 条")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button {
                            isConfirmingClearHistory = true
                        } label: {
                            Text("清空历史")
                                .font(.system(size: 12.5, weight: .medium))
                                .classFlowPill(.danger, horizontalPadding: 12, verticalPadding: 5)
                                .opacity(appState.pomodoroRecords.isEmpty ? 0.45 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .disabled(appState.pomodoroRecords.isEmpty)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .classFlowFormCard(cornerRadius: 12)
            }
        }
    }

    // MARK: - About Tab

    public static var displayVersionString: String {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ClassFlowVersion.version
        if let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String, !build.isEmpty {
            return "v\(shortVersion) (Build \(build))"
        }
        return "v\(shortVersion)"
    }

    private var diagnosticsSummaryText: String {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        return "ClassFlow \(Self.displayVersionString) | macOS \(os) | Core \(ClassFlowVersion.version)"
    }

    private var aboutCategoryView: some View {
        VStack(spacing: 18) {
            // App Hero
            VStack(spacing: 10) {
                if Bundle.main.bundleIdentifier != nil, let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Color.black.opacity(0.12), radius: 8, y: 4)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.accentColor, Color.accentColor.opacity(0.78)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 68, height: 68)

                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }

                VStack(spacing: 4) {
                    Text("ClassFlow")
                        .font(.system(size: 20, weight: .bold))

                    Text(Self.displayVersionString)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))

                    Text("macOS 原生课程表与日程管理")
                        .font(.system(size: 12.5))
                        .foregroundColor(.secondary)
                        .padding(.top, 2)
                }
            }
            .padding(.top, 6)

            // Metadata Card
            VStack(spacing: 0) {
                aboutRow(label: "运行平台", value: "macOS 15.8+ · Apple Silicon")
                Divider().padding(.leading, 16)
                aboutRow(label: "核心引擎", value: "ClassFlowCore \(ClassFlowVersion.version)")
                Divider().padding(.leading, 16)
                aboutRow(label: "数据模式", value: "本地离线优先 · 可选 WebDAV / S3")
                Divider().padding(.leading, 16)
                aboutRow(label: "开源协议", value: "Apache License 2.0")
            }
            .classFlowFormCard(cornerRadius: 12)

            // Actions Row
            HStack(spacing: 12) {
                if let repoURL = URL(string: "https://github.com/find-xin/ClassFlow") {
                    Link(destination: repoURL) {
                        Label("GitHub 主页", systemImage: "arrow.up.right.square")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(diagnosticsSummaryText, forType: .string)
                    copiedDiagnostics = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(2))
                        copiedDiagnostics = false
                    }
                } label: {
                    Label(copiedDiagnostics ? "已复制版本信息" : "复制版本信息", systemImage: copiedDiagnostics ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .buttonStyle(.bordered)
            }

            Text("Copyright © 2026 ClassFlow Contributors")
                .font(.system(size: 11))
                .foregroundColor(.secondary.opacity(0.75))
                .padding(.top, 2)
        }
    }

    private func aboutRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
