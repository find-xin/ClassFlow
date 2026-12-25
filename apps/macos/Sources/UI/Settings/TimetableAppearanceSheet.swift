import SwiftUI
import AppKit
import ClassFlowCore

/// Sheet replicating WakeUp's "课表外观" / 皮肤设置界面 (Images 3 & 4)
public struct TimetableAppearanceSheet: View {
    @Bindable public var appState: AppState
    @Binding public var isPresented: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var debouncedSaveTask: Task<Void, Never>? = nil
    @State private var isConfirmingResetDefaults: Bool = false

    private var isDarkMode: Bool {
        appState.settings.themeMode == "dark" || (appState.settings.themeMode == "system" && colorScheme == .dark)
    }

    public struct SkinPreset: Identifiable {
        public let id: String
        public let name: String
        public let colors: [Color]
    }

    private let presets: [SkinPreset] = [
        SkinPreset(id: "default", name: "默认蓝灰", colors: [Color(hex: "#B7D2EC"), Color(hex: "#CFE1F6")]),
        SkinPreset(id: "aurora", name: "极光", colors: [Color(hex: "#C5D7F2"), Color(hex: "#BFEAE2")]),
        SkinPreset(id: "midnight", name: "星空", colors: [Color(hex: "#D0D7E5"), Color(hex: "#C7D0E0")]),
        SkinPreset(id: "warm_cream", name: "暖阳", colors: [Color(hex: "#EFE0CE"), Color(hex: "#F9F2E7")]),
        SkinPreset(id: "mint", name: "薄荷", colors: [Color(hex: "#C6E8DB"), Color(hex: "#DDF4EC")]),
        SkinPreset(id: "lavender", name: "薰衣草", colors: [Color(hex: "#D6CAEC"), Color(hex: "#ECE4F7")]),
        SkinPreset(id: "sky", name: "天空", colors: [Color(hex: "#E0F2FE"), Color(hex: "#7DD3FC")])
    ]

    public init(appState: AppState, isPresented: Binding<Bool>) {
        self.appState = appState
        self._isPresented = isPresented
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowSheetHeader(
                title: "课表外观",
                dismissTitle: "完成",
                onDismiss: { isPresented = false }
            ) {
                Button {
                    isConfirmingResetDefaults = true
                } label: {
                    Text("恢复默认")
                        .font(.system(size: 13, weight: .semibold))
                        .classFlowPill(.danger, horizontalPadding: 12, verticalPadding: 5)
                }
                .buttonStyle(.plain)
                .help("恢复课表默认外观设置")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    skinSection
                    interfaceSection
                    cardSection
                }
                .padding(20)
            }
        }
        .frame(width: 520)
        .frame(minHeight: 480, idealHeight: 580, maxHeight: 660)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: appState.settings) { _, _ in
            let wantsWeekends = appState.settings.showSaturday || appState.settings.showSunday
            if appState.settings.showWeekends != wantsWeekends {
                appState.settings.showWeekends = wantsWeekends
            }
            debouncedSaveTask?.cancel()
            debouncedSaveTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                appState.save()
            }
        }
        .onDisappear {
            debouncedSaveTask?.cancel()
            appState.save()
        }
        .alert("恢复默认外观", isPresented: $isConfirmingResetDefaults) {
            Button("取消", role: .cancel) {}
            Button("确认恢复", role: .destructive) {
                resetAppearanceDefaults()
            }
        } message: {
            Text("将重置皮肤预设、背景与课程格子样式为默认值，确定继续吗？")
        }
    }

    // MARK: - Subviews

    private var skinSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("皮肤设置")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(presets) { preset in
                        let isSelected = (appState.settings.wallpaperPreset == preset.id && appState.settings.customBackgroundPath == nil && !appState.settings.usePureColorBackground)

                        VStack(alignment: .leading, spacing: 6) {
                            ZStack(alignment: .bottomLeading) {
                                LinearGradient(
                                    colors: WallpaperBackgroundView.presetGradientColors(for: preset.id, isDarkMode: isDarkMode),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .frame(width: 140, height: 210)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                if isSelected {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.accentColor, lineWidth: 2.5)

                                    ZStack {
                                        Circle()
                                            .fill(Color.accentColor)
                                            .frame(width: 20, height: 20)
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                    .padding(8)
                                }
                            }

                            Text(preset.name)
                                .font(.system(size: 12.5, weight: isSelected ? .bold : .regular))
                                .foregroundColor(.primary)
                                .padding(.leading, 2)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            appState.settings.wallpaperPreset = preset.id
                            appState.settings.customBackgroundPath = nil
                            appState.settings.usePureColorBackground = false
                            appState.save()
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var interfaceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("整体界面")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                settingToggle(title: "使用纯色背景", isOn: $appState.settings.usePureColorBackground)
                Divider().padding(.leading, 16)

                HStack {
                    Text("背景图片")
                        .font(.system(size: 14))
                    Spacer()
                    if appState.settings.customBackgroundPath != nil {
                        Button("恢复默认") {
                            appState.settings.customBackgroundPath = nil
                            appState.settings.wallpaperPreset = "default"
                            appState.settings.usePureColorBackground = false
                            WallpaperImageCache.shared.clearCache()
                            appState.save()
                        }
                        .font(.caption)
                        .buttonStyle(.plain)
                        .foregroundColor(.red)
                        .padding(.trailing, 8)
                    }
                    Button("选择壁纸...") {
                        pickCustomWallpaper()
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().padding(.leading, 16)

                HStack {
                    Text("表头颜色")
                        .font(.system(size: 14))
                    Spacer()
                    ColorPicker("", selection: Binding(
                        get: { Color(hex: appState.settings.headerColorHex) },
                        set: { newCol in
                            if let hex = newCol.toHex(), hex != appState.settings.headerColorHex {
                                appState.settings.headerColorHex = hex
                            }
                        }
                    ))
                    .labelsHidden()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider().padding(.leading, 16)

                settingToggle(title: "显示网格辅助线", isOn: $appState.settings.showGridGuideLines)
                Divider().padding(.leading, 16)

                settingToggle(title: "节数栏显示时间", isOn: $appState.settings.showSectionTimeInAxis)
                Divider().padding(.leading, 16)

                settingToggle(title: "显示周六", isOn: $appState.settings.showSaturday)
                Divider().padding(.leading, 16)

                settingToggle(title: "显示周日", isOn: $appState.settings.showSunday)
                Divider().padding(.leading, 16)

                settingToggle(title: "显示非本周课程", isOn: $appState.settings.showNonCurrentWeekCourses)
            }
            .classFlowFormCard(cornerRadius: 12)
        }
    }

    private var cardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("课程格子")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                HStack {
                    Text("文字颜色")
                        .font(.system(size: 14))
                    Spacer()
                    Picker("", selection: $appState.settings.cardTextColorMode) {
                        Text("自动").tag("auto")
                        Text("浅色").tag("light")
                        Text("深色").tag("dark")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 160)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider().padding(.leading, 16)

                HStack {
                    Text("边框颜色")
                        .font(.system(size: 14))
                    Spacer()
                    Picker("", selection: $appState.settings.cardBorderColorMode) {
                        Text("无边框").tag("none")
                        Text("与格子同色").tag("cardColor")
                        Text("浅灰细线").tag("subtle")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 236)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider().padding(.leading, 16)

                sliderRow(title: "格子高度", value: $appState.settings.gridHeight, inRange: 48...96, step: 2, unit: "")
                Divider().padding(.leading, 16)

                sliderRow(title: "圆角半径", value: $appState.settings.cardCornerRadius, inRange: 0...16, step: 1, unit: "")
                Divider().padding(.leading, 16)

                sliderRow(title: "不透明度", value: $appState.settings.cardOpacity, inRange: 0.2...1.0, step: 0.05, unit: "%", multiplier: 100)
                Divider().padding(.leading, 16)

                sliderRow(title: "非本周课程不透明比", value: $appState.settings.nonCurrentWeekOpacityRatio, inRange: 0.1...1.0, step: 0.05, unit: "%", multiplier: 100)
                Divider().padding(.leading, 16)

                sliderRow(title: "字体大小", value: $appState.settings.cardFontSize, inRange: 10...18, step: 1, unit: "")
                Divider().padding(.leading, 16)

                settingToggle(title: "格子内显示上课时间", isOn: $appState.settings.showTimeInCard)
                Divider().padding(.leading, 16)

                settingToggle(title: "格子内显示上课地点", isOn: $appState.settings.showLocationInCard)
                Divider().padding(.leading, 16)

                settingToggle(title: "教室前显示 @", isOn: $appState.settings.showAtPrefixForRoom)
                Divider().padding(.leading, 16)

                settingToggle(title: "格子内显示授课老师", isOn: $appState.settings.showTeacherInCard)
                Divider().padding(.leading, 16)

                settingToggle(title: "格子内显示备注", isOn: $appState.settings.showNotesInCard)
                Divider().padding(.leading, 16)

                settingToggle(title: "格子文字水平居中", isOn: $appState.settings.cardTextHorizontalCenter)
                Divider().padding(.leading, 16)

                settingToggle(title: "格子文字垂直居中", isOn: $appState.settings.cardTextVerticalCenter)
                Divider().padding(.leading, 16)

                settingToggle(title: "格子使用虚线边框", isOn: $appState.settings.cardUseDottedBorder)
                Divider().padding(.leading, 16)

                settingToggle(title: "课程文字颜色叠加格子颜色", isOn: $appState.settings.cardTextBlendCardColor)
            }
            .classFlowFormCard(cornerRadius: 12)
        }
    }

    private func sliderRow(title: String, value: Binding<Double>, inRange: ClosedRange<Double>, step: Double, unit: String, multiplier: Double = 1.0) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14))
            Spacer()
            Slider(value: value, in: inRange, step: step)
                .frame(width: 140)
            Text("\(Int((value.wrappedValue * multiplier).rounded()))\(unit)")
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func settingToggle(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14))
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private func pickCustomWallpaper() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
            let appDir = appSupport.appendingPathComponent("ClassFlow", isDirectory: true)
            try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
            let destUrl = appDir.appendingPathComponent("custom_wallpaper.\(url.pathExtension)")
            try? FileManager.default.removeItem(at: destUrl)
            do {
                try FileManager.default.copyItem(at: url, to: destUrl)
                WallpaperImageCache.shared.clearCache()
                appState.settings.customBackgroundPath = destUrl.path
            } catch {
                WallpaperImageCache.shared.clearCache()
                appState.settings.customBackgroundPath = url.path
            }
            appState.settings.wallpaperPreset = "custom"
            appState.settings.usePureColorBackground = false
            appState.save()
        }
    }

    private func resetAppearanceDefaults() {
        let defaults = AppSettings()
        appState.settings.wallpaperPreset = defaults.wallpaperPreset
        appState.settings.customBackgroundPath = nil
        appState.settings.usePureColorBackground = defaults.usePureColorBackground
        appState.settings.headerColorHex = defaults.headerColorHex
        appState.settings.showGridGuideLines = defaults.showGridGuideLines
        appState.settings.showSectionTimeInAxis = defaults.showSectionTimeInAxis
        appState.settings.showSaturday = defaults.showSaturday
        appState.settings.showSunday = defaults.showSunday
        appState.settings.cardTextColorMode = defaults.cardTextColorMode
        appState.settings.cardBorderColorMode = defaults.cardBorderColorMode
        appState.settings.gridHeight = defaults.gridHeight
        appState.settings.cardCornerRadius = defaults.cardCornerRadius
        appState.settings.cardOpacity = defaults.cardOpacity
        appState.settings.nonCurrentWeekOpacityRatio = defaults.nonCurrentWeekOpacityRatio
        appState.settings.cardFontSize = defaults.cardFontSize
        appState.settings.showTimeInCard = defaults.showTimeInCard
        appState.settings.showLocationInCard = defaults.showLocationInCard
        appState.settings.showAtPrefixForRoom = defaults.showAtPrefixForRoom
        appState.settings.showTeacherInCard = defaults.showTeacherInCard
        appState.settings.showNotesInCard = defaults.showNotesInCard
        appState.settings.cardTextHorizontalCenter = defaults.cardTextHorizontalCenter
        appState.settings.cardTextVerticalCenter = defaults.cardTextVerticalCenter
        appState.settings.cardUseDottedBorder = defaults.cardUseDottedBorder
        appState.settings.cardTextBlendCardColor = defaults.cardTextBlendCardColor
        appState.save()
    }
}
