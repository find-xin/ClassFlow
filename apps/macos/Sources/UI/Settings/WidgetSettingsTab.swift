import SwiftUI
import WidgetKit
import ClassFlowCore

/// Settings tab for previewing and configuring macOS desktop and Notification Center widgets.
public struct WidgetSettingsTab: View {
    @Bindable public var appState: AppState

    @State private var selectedPreviewTab: Int = 0 // 0: Small, 1: Medium, 2: Large, 3: XL
    @State private var isRefreshing: Bool = false
    @State private var statusMessage: String? = nil
    @State private var cachedPayload: WidgetTimelinePayload? = nil

    public init(appState: AppState) {
        self.appState = appState
    }

    func buildResolvedPayload(now: Date = Date()) -> WidgetTimelinePayload {
        var payload: WidgetTimelinePayload
        if let livePayload = appState.makeWidgetTimelinePayload(now: now) {
            // Always preview from the live in-memory schedule. Reading widget_data.json here
            // raced with background writes and could surface a stale sample snapshot after
            // toggling Large/ExtraLarge display settings.
            payload = WidgetWeekLayoutEngine.recomputeLivePayload(livePayload, at: now)
        } else {
            let stored = appState.widgetDataStore.load()
            if stored.todayDateString.isEmpty {
                payload = ClassFlowTimelineProvider.makePreviewPayload()
            } else {
                payload = WidgetWeekLayoutEngine.recomputeLivePayload(stored, at: now)
            }
        }
        payload.weekDisplayMode = WidgetTimelinePayload.normalizedWeekDisplayMode(appState.settings.widgetWeekDisplayMode)
        payload.weekTimeRangeMode = appState.settings.widgetWeekTimeRangeMode
        payload.extraLargeDisplayMode = WidgetTimelinePayload.normalizedWeekDisplayMode(appState.settings.widgetExtraLargeDisplayMode)
        payload.extraLargeTimeRangeMode = appState.settings.widgetExtraLargeTimeRangeMode
        payload.headerColorHex = appState.settings.headerColorHex
        payload.cardOpacity = appState.settings.cardOpacity
        payload.cardCornerRadius = appState.settings.cardCornerRadius
        payload.showAtPrefixForRoom = appState.settings.showAtPrefixForRoom
        return payload
    }

    private var activePayload: WidgetTimelinePayload {
        cachedPayload ?? buildResolvedPayload()
    }

    public var body: some View {
        let payload = activePayload
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Live Interactive Preview
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("小组件实时效果预览")
                            .font(.headline)
                        Spacer()
                        Picker("小组件规格", selection: $selectedPreviewTab) {
                            Text("下节 (S)").tag(0)
                            Text("今日 (M)").tag(1)
                            Text("周课表 (L)").tag(2)
                            Text("巨幕周表 (XL)").tag(3)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 340)
                    }

                    HStack {
                        Spacer()
                        Group {
                            switch selectedPreviewTab {
                            case 0:
                                NextClassWidgetView(payload: payload)
                                    .frame(width: 164, height: 164)
                            case 1:
                                TodayClassesWidgetView(payload: payload)
                                    .frame(width: 344, height: 164)
                            case 2:
                                WeekOverviewWidgetView(payload: payload, explicitFamily: .systemLarge)
                                    .frame(width: 344, height: 344)
                            default:
                                WeekOverviewWidgetView(payload: payload, explicitFamily: .systemExtraLarge)
                                    .frame(width: 560, height: 274)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: Color.black.opacity(0.20), radius: 14, x: 0, y: 6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(0.25), lineWidth: 1)
                        )
                        .padding(.vertical, 14)
                        Spacer()
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.blue.opacity(0.18), Color.purple.opacity(0.15), Color.orange.opacity(0.10)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                }
                .classFlowCard(cornerRadius: 12, padding: 14)

                // 2. Independent Display Settings for Large (L) and ExtraLarge (XL)
                widgetDisplaySettingsCard(
                    title: "周课表 (L) 显示设置",
                    subtitle: "仅控制「周课表 (L)」小组件，与巨幕周表互不影响。",
                    displayMode: $appState.settings.widgetWeekDisplayMode,
                    timeRangeMode: $appState.settings.widgetWeekTimeRangeMode
                )

                widgetDisplaySettingsCard(
                    title: "巨幕周表 (XL) 显示设置",
                    subtitle: "仅控制「巨幕周表 (XL)」小组件，可单独选择智能双视图 / 仅课程 / 聚焦周表。",
                    displayMode: $appState.settings.widgetExtraLargeDisplayMode,
                    timeRangeMode: $appState.settings.widgetExtraLargeTimeRangeMode
                )

                // 3. Refresh & Data Status
                VStack(alignment: .leading, spacing: 10) {
                    Text("小组件数据状态")
                        .font(.headline)

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("本地存储位置：~/Library/Application Support/ClassFlow/widget_data.json")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("最近更新时间：\(payload.lastUpdated)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            refreshWidgets()
                        } label: {
                            HStack(spacing: 5) {
                                if isRefreshing {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text("立即刷新小组件")
                            }
                            .font(.system(size: 12.5, weight: .bold))
                            .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(isRefreshing)
                    }

                    if let msg = statusMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                .classFlowCard(cornerRadius: 12, padding: 14)

                // 3. User Guide on Adding Widgets to Desktop / Notification Center
                VStack(alignment: .leading, spacing: 12) {
                    Text("如何将小组件添加到 Mac 桌面或通知中心")
                        .font(.headline)

                    VStack(alignment: .leading, spacing: 8) {
                        GuideStepRow(
                            step: "1",
                            title: "打开小组件库",
                            desc: "在 Mac 桌面任意空白处右键（或双指点按），点击「编辑小组件…」；或者点击屏幕右上角时间打开通知中心，滑到最底部点击「编辑小组件」。"
                        )

                        GuideStepRow(
                            step: "2",
                            title: "在左侧找到 ClassFlow",
                            desc: "在小组件列表侧边栏中搜索或点击「ClassFlow 课程表」。"
                        )

                        GuideStepRow(
                            step: "3",
                            title: "拖拽放置到桌面",
                            desc: "浏览「下节课程」、「今日课程」与「周课程表」，直接将其拖拽至桌面上喜欢的位置即可常驻显示。"
                        )
                    }
                }
                .classFlowCard(cornerRadius: 12, padding: 14)
            }
            .padding(ClassFlowDesign.sheetPadding)
        }
        .onAppear {
            if cachedPayload == nil {
                cachedPayload = buildResolvedPayload()
            }
        }
        .onChange(of: appState.dataVersion) { _, _ in
            // Keep the live preview in sync if cloud sync, MCP, calendar edits or a day rollover
            // mutate the schedule while this sheet stays open.
            cachedPayload = buildResolvedPayload()
        }
        .onChange(of: appState.settings.cardOpacity) { _, _ in refreshCachedPreview() }
        .onChange(of: appState.settings.cardCornerRadius) { _, _ in refreshCachedPreview() }
        .onChange(of: appState.settings.showAtPrefixForRoom) { _, _ in refreshCachedPreview() }
        .onChange(of: appState.settings.headerColorHex) { _, _ in refreshCachedPreview() }
    }

    private func refreshCachedPreview() {
        guard cachedPayload != nil else { return }
        cachedPayload = buildResolvedPayload()
    }

    private func applyWidgetDisplayPreferences() {
        // `save()` already triggers a single widget snapshot write/timeline reload when the widget
        // fingerprint changes; rebuilding the preview from live state avoids duplicate disk writes.
        appState.save()
        cachedPayload = buildResolvedPayload()
        statusMessage = "已更新小组件显示配置并刷新时间线"
    }

    @ViewBuilder
    private func widgetDisplaySettingsCard(
        title: String,
        subtitle: String,
        displayMode: Binding<String>,
        timeRangeMode: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text("显示模式")
                    .font(.subheadline)
                Spacer()
                Picker("显示模式", selection: displayMode) {
                    Text("智能双视图").tag("smart")
                    Text("仅课程").tag("coursesOnly")
                    Text("聚焦周表").tag("focusedGrid")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 280)
            }
            .onChange(of: displayMode.wrappedValue) { _, _ in
                applyWidgetDisplayPreferences()
            }

            HStack {
                Text("时间轴范围")
                    .font(.subheadline)
                Spacer()
                Picker("时间轴范围", selection: timeRangeMode) {
                    Text("智能适配").tag("auto")
                    Text("全天 08:00-23:00").tag("fullDay")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 280)
            }
            .onChange(of: timeRangeMode.wrappedValue) { _, _ in
                applyWidgetDisplayPreferences()
            }

            Text("「智能双视图」将今日实时日程与周课表有机结合（推荐）；「仅课程」展示纯净七天课程网格；「聚焦周表」聚焦当前 8 小时活跃时段，防止全天密集日程重叠裁切。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .classFlowCard(cornerRadius: 12, padding: 14)
    }

    private func refreshWidgets() {
        isRefreshing = true
        if let refreshed = appState.updateWidgetData(force: true) {
            cachedPayload = refreshed
        } else {
            cachedPayload = buildResolvedPayload()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            isRefreshing = false
            statusMessage = "小组件数据已成功刷新并写入共享存储！"
        }
    }
}

private struct GuideStepRow: View {
    let step: String
    let title: String
    let desc: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(step)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
