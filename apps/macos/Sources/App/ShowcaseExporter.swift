import SwiftUI
import AppKit
import ClassFlowCore
import WidgetKit
import UserNotifications

/// Headless Retina UI Showcase exporter (`--export-showcase <dir>`) that renders all ClassFlow
/// macOS screens (Main Views, Popovers & Floating HUDs, Settings, Sheets & Widgets) using an
/// isolated temporary sandbox database (never touching user data, Keychain, or NotificationCenter).
@MainActor
public enum ShowcaseExporter {

    private final class ShowcaseNotificationProvider: NotificationServiceProtocol {
        func checkAccess() async -> Bool { true }
        func requestAccess() async throws -> Bool { true }
        func schedulePreClassAlerts(occurrences: [TimelineItem], offsetMinutes: Int) async {}
        func scheduleDailyBriefing(todayOccurrences: [TimelineItem], hour: Int, minute: Int) async {}
        func scheduleCalendarAlerts(events: [CalendarEvent], semesters: [Semester], exceptions: [ScheduleException]) async {}
        func authorizationStatusRaw() async -> Int { UNAuthorizationStatus.authorized.rawValue }
        func cancelClassAlerts() async {}
        func cancelAll() async {}
        func diagnosticStatus() async -> NotificationRuntimeStatus? {
            NotificationRuntimeStatus(
                authorization: UNAuthorizationStatus.authorized.rawValue,
                pendingCount: 28,
                calendarAlertCount: 6,
                nextCalendarAlerts: ["19:00 产品需求评审会 · 明德楼 302", "20:30 实验室例会 · 信息楼 B201"],
                plannedCalendarAlertCount: 6,
                acceptedCalendarAlertCount: 6,
                alertStyle: UNAlertStyle.alert.rawValue,
                soundSetting: UNNotificationSetting.enabled.rawValue,
                alertSetting: UNNotificationSetting.enabled.rawValue,
                timeSensitiveSetting: UNNotificationSetting.enabled.rawValue,
                courseAlertCount: 14,
                taskAlertCount: 3,
                briefingCount: 5,
                nextAlertsSummary: ["08:20 数据结构与算法", "14:00 操作系统原理"]
            )
        }
    }

    public static func run(outputDirectory: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let outURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("classflow-showcase-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: tempRoot)
        }

        do {
            try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)

            let demo = ShowcaseDemoFixtures.buildDemoEnvironment(
                tempRoot: tempRoot,
                notificationService: ShowcaseNotificationProvider()
            )
            let appState = demo.appState
            let payload = demo.widgetPayload
            let importPreview = demo.importPreview

            let entries = ShowcaseCatalog.buildEntries(
                sampleCourseItem: demo.sampleCourseItem,
                sampleEventItem: demo.sampleEventItem,
                sampleCourse: demo.sampleCourse,
                sampleProfile: demo.sampleProfile,
                courseReminders: demo.sampleCourseReminder,
                eventAndFocusReminders: demo.sampleEventAndFocusReminders
            )

            // Capture main windows at 1.5x (crisp & compact) and smaller sheets/popovers at 2.0x Retina
            for (index, entry) in entries.enumerated() {
                let folderURL = outURL.appendingPathComponent(entry.folder, isDirectory: true)
                try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

                // Reset transient per-shot theme tweaks
                appState.settings.themeMode = entry.darkMode ? "dark" : "light"
                appState.settings.usePureColorBackground = false
                appState.settings.wallpaperPreset = "aurora"

                let view = entry.makeView(appState, payload, importPreview)
                let scale: CGFloat = entry.size.width >= 900 ? 1.5 : 2.0
                let framedView: AnyView
                if entry.studioBackdrop {
                    framedView = AnyView(studioStage(darkMode: entry.darkMode) {
                        view
                    })
                } else {
                    framedView = view
                }

                let fileURL = folderURL.appendingPathComponent(entry.filename)
                try renderView(framedView, size: entry.size, scale: scale, darkMode: entry.darkMode, to: fileURL)
                print(String(format: "[Showcase %02d/%02d] %@", index + 1, entries.count, "\(entry.folder)/\(entry.filename)"))
            }

            let readmeText = buildShowcaseREADME(entries: entries)
            try readmeText.write(to: outURL.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
            print("Showcase export completed: \(entries.count) screens written to \(outURL.path)")
        } catch {
            fputs("Showcase export failed: \(error)\n", stderr)
            Foundation.exit(1)
        }
    }

    // MARK: - Composition Helpers

    @ViewBuilder
    static func studioStage<Content: View>(darkMode: Bool, @ViewBuilder content: () -> Content) -> some View {
        ZStack {
            LinearGradient(
                colors: darkMode
                    ? [Color(hex: "#121826"), Color(hex: "#1E293B"), Color(hex: "#0F172A")]
                    : [Color(hex: "#E6EEF9"), Color(hex: "#EDF3FC"), Color(hex: "#E5EFEA")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            content()
                .padding(20)
        }
    }

    @ViewBuilder
    static func widgetGalleryView(payload: WidgetTimelinePayload, darkMode: Bool) -> some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 16) {
                NextClassWidgetView(payload: payload)
                    .frame(width: 155, height: 155)
                    .background(WidgetFrostedBackground())
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(darkMode ? 0.16 : 0.45), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(darkMode ? 0.35 : 0.14), radius: 12, y: 5)

                TodayClassesWidgetView(payload: payload)
                    .frame(width: 325, height: 155)
                    .background(WidgetFrostedBackground())
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(darkMode ? 0.16 : 0.45), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(darkMode ? 0.35 : 0.14), radius: 12, y: 5)
            }

            WeekOverviewWidgetView(payload: payload, explicitFamily: .systemLarge)
                .frame(width: 325, height: 326)
                .background(WidgetFrostedBackground())
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(darkMode ? 0.16 : 0.45), lineWidth: 1)
                )
                .shadow(color: .black.opacity(darkMode ? 0.35 : 0.14), radius: 12, y: 5)
        }
    }

    static func widgetExtraLargeView(
        payload: WidgetTimelinePayload,
        darkMode: Bool,
        mode: String = "smart"
    ) -> some View {
        var modified = payload
        modified.extraLargeDisplayMode = WidgetTimelinePayload.normalizedWeekDisplayMode(mode)
        return WeekOverviewWidgetView(payload: modified, explicitFamily: .systemExtraLarge)
            .frame(width: 680, height: 332)
            .background(WidgetFrostedBackground())
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(darkMode ? 0.16 : 0.45), lineWidth: 1)
            )
            .shadow(color: .black.opacity(darkMode ? 0.35 : 0.14), radius: 12, y: 5)
    }

    @ViewBuilder
    static func widgetModesComparisonView(payload: WidgetTimelinePayload, darkMode: Bool) -> some View {
        VStack(spacing: 18) {
            widgetExtraLargeView(payload: payload, darkMode: darkMode, mode: "coursesOnly")
            widgetExtraLargeView(payload: payload, darkMode: darkMode, mode: "focusedGrid")
        }
    }

    // MARK: - Off-Screen Window Renderer

    private static func renderView(
        _ view: AnyView,
        size: CGSize,
        scale: CGFloat,
        darkMode: Bool,
        to url: URL
    ) throws {
        let appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        let colorScheme: ColorScheme = darkMode ? .dark : .light
        let wrapped = view
            .frame(width: size.width, height: size.height)
            .background(
                darkMode
                    ? Color(nsColor: NSColor(calibratedWhite: 0.14, alpha: 1.0))
                    : Color(nsColor: .windowBackgroundColor)
            )
            .preferredColorScheme(colorScheme)

        let window = NSWindow(
            contentRect: NSRect(x: -12000, y: -12000, width: size.width, height: size.height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.isOpaque = false
        window.backgroundColor = darkMode ? NSColor(calibratedWhite: 0.10, alpha: 1.0) : NSColor.windowBackgroundColor

        let hostingView = NSHostingView(rootView: wrapped)
        hostingView.appearance = appearance
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: size)
        window.contentView = hostingView

        // Keep window off-screen while giving WindowServer & SwiftUI .onAppear/.task cycles to settle cleanly
        window.orderFrontRegardless()
        for _ in 0..<4 {
            hostingView.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        }

        let pixelW = max(1, Int((size.width * scale).rounded()))
        let pixelH = max(1, Int((size.height * scale).rounded()))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            window.orderOut(nil)
            throw NSError(domain: "ShowcaseExporter", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
        }
        rep.size = size

        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        window.orderOut(nil)
        window.contentView = nil

        guard let pngData = rep.representation(using: .png, properties: [.interlaced: false]) else {
            throw NSError(domain: "ShowcaseExporter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
        }
        try pngData.write(to: url, options: .atomic)
    }

    // MARK: - Index README Generation

    private static func buildShowcaseREADME(entries: [ShowcaseEntry]) -> String {
        let buildVersion = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "47"
        var lines: [String] = []
        lines.append("# ClassFlow macOS 完整界面视觉展示与双端对齐参考库 (Build \(buildVersion) · \(entries.count) Screens)")
        lines.append("")
        lines.append("> 本图库由真实生产 SwiftUI / AppKit 组件通过 `--export-showcase` 在隔离沙箱数据源下高分渲染生成，涵盖全部主窗口、弹出层、悬浮 HUD、偏好设置、编辑弹层与桌面小组件，供效果展示及 **CachyOS / Arch Linux (Qt 6 / QML / Kirigami 6)** 端实现双端交互与视觉一致时逐项比对。")
        lines.append("")
        lines.append("## 目录分组总览")
        lines.append("")
        lines.append("- [`01_main_windows/`](01_main_windows/) — 主窗口核心视图（课程周/日视图、今日日程、专注计时、统计与热力图，浅/深色）")
        lines.append("- [`02_popovers_and_huds/`](02_popovers_and_huds/) — 菜单栏伴侣、贴卡详情 Popover、周次与快捷六宫格、非抢焦点提醒 HUD 与悬浮专注胶囊")
        lines.append("- [`03_settings/`](03_settings/) — 偏好设置全部分类（通用、AI / ChatGPT、日历、通知、云同步、关于）")
        lines.append("- [`04_sheets_and_dialogs/`](04_sheets_and_dialogs/) — 全部二级功能弹窗（事项管理、课程/日程/待办编辑、外观与作息表、学期管理、导入预览、小组件配置）")
        lines.append("- [`05_widgets/`](05_widgets/) — 桌面与通知中心小组件全家桶（Small / Medium / Large / ExtraLarge 浅深色与显示模式对比）")
        lines.append("")

        let folderNames: [(String, String)] = [
            ("01_main_windows", "1. 主窗口核心界面 (Main Windows)"),
            ("02_popovers_and_huds", "2. 弹出层与桌面悬浮 HUD (Popovers & Floating HUDs)"),
            ("03_settings", "3. 偏好设置窗口 (Preferences Window)"),
            ("04_sheets_and_dialogs", "4. 功能编辑与管理弹窗 (Sheets & Dialogs)"),
            ("05_widgets", "5. 桌面与通知中心小组件 (Widgets)")
        ]

        for (folder, heading) in folderNames {
            lines.append("## \(heading)")
            lines.append("")
            lines.append("| 截图文件 | 界面说明 | macOS 源视图 | 对应 CachyOS 目标 |")
            lines.append("| :--- | :--- | :--- | :--- |")
            for e in entries where e.folder == folder {
                let rel = "\(e.folder)/\(e.filename)"
                lines.append("| [`\(e.filename)`](\(rel)) | \(e.title) | `\(e.sourceView)` | `\(e.cachyosTarget)` |")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
