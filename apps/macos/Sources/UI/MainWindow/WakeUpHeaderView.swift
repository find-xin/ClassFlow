import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ClassFlowCore

/// Header bar matching WakeUp's minimalist typography and layout:
/// - Left: Clickable week and date title (toggles week & timetable popover)
/// - Center: Clean and spacious (reverting the center pill to respect WakeUp aesthetics)
/// - Right: Delicate ghost action icons with native Popovers and Menus (dismissing automatically upon click-outside)
public struct WakeUpHeaderView: View {
    @Bindable public var appState: AppState

    @State private var isShowingWeekPopover: Bool = false
    @State private var isShowingQuickMenuPopover: Bool = false
    @State private var isShowingPasteJSONSheet: Bool = false
    @State private var pastedJSONText: String = ""
    @State private var isTitleHovered: Bool = false

    public init(appState: AppState) {
        self.appState = appState
    }

    private static let slashDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .autoupdatingCurrent
        df.dateFormat = "yyyy/MM/dd"
        return df
    }()

    private var selectedWeekRangeText: String {
        let dates = appState.currentWeekDates
        guard let first = dates.first, let last = dates.last else {
            return Self.slashDateFormatter.string(from: Date())
        }
        let fmt: (String) -> String = { iso in
            let parts = iso.split(separator: "-")
            guard parts.count == 3 else { return iso }
            return "\(Int(parts[1]) ?? 0)/\(Int(parts[2]) ?? 0)"
        }
        return "\(fmt(first)) – \(fmt(last))"
    }

    private var todayWeekdayShort: String {
        let weekday = Calendar.current.component(.weekday, from: Date())
        let dayNames = ["日", "一", "二", "三", "四", "五", "六"]
        return dayNames[(weekday - 1) % 7]
    }

    private var todayWeekday: Int {
        let w = Calendar.current.component(.weekday, from: Date())
        return w == 1 ? 7 : (w - 1)
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            // 1. Left: Pure WakeUp-style Clickable Week and Date Title
            Button(action: {
                isShowingWeekPopover.toggle()
            }) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(appState.isViewingCurrentWeek ? "第\(appState.selectedWeek)周 · 周\(todayWeekdayShort)" : "第\(appState.selectedWeek)周")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.primary)

                            Image(systemName: isShowingWeekPopover ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.secondary.opacity(0.7))
                        }

                        HStack(spacing: 6) {
                            Text(selectedWeekRangeText)
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundColor(.secondary.opacity(0.85))

                            if let semName = appState.currentSemester?.name {
                                Text("·")
                                    .foregroundColor(.secondary.opacity(0.5))
                                Text(semName)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.secondary.opacity(0.75))
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isTitleHovered ? Color.primary.opacity(0.06) : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { h in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isTitleHovered = h
                }
            }
            .popover(isPresented: $isShowingWeekPopover, arrowEdge: .bottom) {
                WakeUpWeekPopoverView(appState: appState, isPresented: $isShowingWeekPopover)
            }
            .help("点击展开周数与课表切换面板")

            // 2. Center: Empty spacer preserving breathing room and aesthetic wallpaper canvas
            Spacer()

            // Return to current week / today pill placed neatly beside the view-mode segmented picker
            if !appState.isViewingCurrentWeek || (appState.timetableDisplayMode == .day && appState.selectedDayOfWeek != todayWeekday) {
                Button(action: {
                    if appState.timetableDisplayMode == .day {
                        appState.selectToday()
                    } else {
                        appState.jumpToCurrentWeek()
                    }
                }) {
                    Text(appState.isViewingCurrentWeek ? "今天" : "本周")
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .classFlowPill(.tinted, horizontalPadding: 10, verticalPadding: 4.5)
                }
                .buttonStyle(.plain)
                .help(appState.timetableDisplayMode == .day ? "回到今天 (⌘0)" : "回到本周 (⌘0)")
                .accessibilityLabel(appState.isViewingCurrentWeek ? "回到今天" : "回到本周")
            }

            // View Mode Toggle (周视图 vs 日视图)
            Picker("", selection: $appState.timetableDisplayMode) {
                Text("周").tag(AppState.TimetableDisplayMode.week)
                Text("日").tag(AppState.TimetableDisplayMode.day)
            }
            .pickerStyle(.segmented)
            .frame(width: 88)
            .padding(.trailing, 4)

            // 3. Right: 4 Sleek Ghost Action Icons (Add, Import, Export, More)
            HStack(spacing: 10) {
                // (+) Add Menu (Course or Event)
                Menu {
                    Button(action: {
                        appState.startAddingCourse()
                    }) {
                        Label("添加课程...", systemImage: "book.pages")
                    }

                    Button(action: {
                        appState.startAddingCalendarEvent()
                    }) {
                        Label("添加日程 / 待办...", systemImage: "calendar.badge.plus")
                    }
                } label: {
                    GhostMenuIcon(systemName: "plus")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("添加课程或日程待办")
                .accessibilityLabel("添加课程或日程待办")

                // (↓) Import Menu (Supporting .classflow, .ics, AISchedule / WakeUp JSON)
                Menu {
                    Button("从 .classflow 备份包导入...") {
                        openImportDialog(allowedExtensions: ["classflow"])
                    }
                    Button("从 .ics 日历文件导入...") {
                        openImportDialog(allowedExtensions: ["ics"])
                    }
                    Button("从 AISchedule / WakeUp JSON 导入...") {
                        openImportDialog(allowedExtensions: ["json"])
                    }
                    Divider()
                    Button("粘贴教务脚本 JSON 快速导入...") {
                        if let pb = NSPasteboard.general.string(forType: .string), !pb.isEmpty {
                            pastedJSONText = pb
                        }
                        isShowingPasteJSONSheet = true
                    }
                } label: {
                    GhostMenuIcon(systemName: "square.and.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("导入课表 (支持 ClassFlow、ICS、小爱/WakeUp 规范)")
                .accessibilityLabel("导入课表")

                // (↑) Export Menu
                Menu {
                    Button("导出当前课表为日历 (.ics)...") {
                        exportICSDialog()
                    }
                    Button("导出完整备份包 (.classflow)...") {
                        exportBackupDialog()
                    }
                } label: {
                    GhostMenuIcon(systemName: "square.and.arrow.up")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("导出或备份课表")
                .accessibilityLabel("导出或备份课表")

                // (···) Quick Actions Menu Popover (Automatically dismisses upon click-outside)
                Button(action: {
                    isShowingQuickMenuPopover.toggle()
                }) {
                    GhostMenuIcon(systemName: "ellipsis")
                }
                .buttonStyle(.plain)
                .popover(isPresented: $isShowingQuickMenuPopover, arrowEdge: .bottom) {
                    WakeUpQuickGridPopover(appState: appState, isPresented: $isShowingQuickMenuPopover)
                }
                .help("快捷功能与设置")
                .accessibilityLabel("快捷功能与设置")
            }
        }
        .sheet(isPresented: $isShowingPasteJSONSheet) {
            PasteJSONImportSheet(appState: appState, isPresented: $isShowingPasteJSONSheet, initialText: pastedJSONText)
        }
    }

    @MainActor
    private func openImportDialog(allowedExtensions: [String]) {
        ScheduleImportHelper.openImportDialog(appState: appState, allowedExtensions: allowedExtensions)
    }

    @MainActor
    private func exportICSDialog() {
        guard let icsText = appState.exportCurrentSemesterICS() else {
            appState.importErrorMessage = "当前学期暂无可导出的课表数据。"
            return
        }
        let panel = NSSavePanel()
        if let icsType = UTType(filenameExtension: "ics") {
            panel.allowedContentTypes = [icsType]
        }
        panel.nameFieldStringValue = "\(appState.currentSemester?.name ?? "ClassFlow").ics"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try icsText.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                appState.importErrorMessage = "导出 ICS 失败：\(error.localizedDescription)"
            }
        }
    }

    @MainActor
    private func exportBackupDialog() {
        let data: Data
        do {
            data = try appState.exportClassFlowBackup()
        } catch {
            appState.importErrorMessage = "生成备份包失败：\(error.localizedDescription)"
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "ClassFlow_Backup.classflow"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                appState.importErrorMessage = "导出备份失败：\(error.localizedDescription)"
            }
        }
    }
}

private struct GhostMenuIcon: View {
    let systemName: String
    @State private var isHovered: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(isHovered ? Color.primary.opacity(0.08) : Color.clear)
                .frame(width: 32, height: 32)

            Image(systemName: systemName)
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(.primary.opacity(isHovered ? 1.0 : 0.85))
        }
        .contentShape(Circle())
        .onHover { h in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = h
            }
        }
    }
}
