import SwiftUI
import AppKit
import ClassFlowCore

struct ClassFlowApp: App {
    @State private var appState: AppState
    @NSApplicationDelegateAdaptor(ClassFlowAppDelegate.self) private var appDelegate

    init() {
        let state = AppState(deferInitialLoad: true)
        _appState = State(initialValue: state)
        ClassFlowAppDelegate.bind(appState: state)
    }

    var body: some Scene {
        // 1. Primary Single-Instance Application Window
        Window("ClassFlow", id: "main") {
            MainWindowView(appState: appState)
                .preferredColorScheme(colorScheme(for: appState.settings.themeMode))
                .onOpenURL { url in
                    appState.handleDeepLink(url)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1020, height: 720)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: ["*"])
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建课程...") {
                    appState.bringMainWindowToFront()
                    appState.startAddingCourse()
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)

                Button("新建日程 / 待办...") {
                    appState.bringMainWindowToFront()
                    appState.startAddingCalendarEvent()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(!appState.isInitialLoadComplete)

                Button("新建学期课表...") {
                    appState.bringMainWindowToFront()
                    appState.isShowingCreateSemester = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!appState.isInitialLoadComplete)
            }

            CommandMenu("课表") {
                Button("今日日程") {
                    appState.bringMainWindowToFront()
                    appState.settings.selectedTab = "schedule"
                }
                .keyboardShortcut("1", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)

                Button("学期课表") {
                    appState.bringMainWindowToFront()
                    appState.settings.selectedTab = "timetable"
                }
                .keyboardShortcut("2", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)

                if appState.settings.enableStudyModule {
                    Button("专注学习") {
                        appState.bringMainWindowToFront()
                        appState.settings.selectedTab = "study"
                    }
                    .keyboardShortcut("3", modifiers: .command)
                    .disabled(!appState.isInitialLoadComplete)
                }

                Divider()

                Button("作息时间表设置...") {
                    appState.bringMainWindowToFront()
                    appState.isShowingSectionProfiles = true
                }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)

                Button("事项管理...") {
                    appState.bringMainWindowToFront()
                    appState.isShowingCourseList = true
                }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)

                Divider()

                Button("课表外观设置...") {
                    appState.bringMainWindowToFront()
                    appState.isShowingAppearance = true
                }
                .disabled(!appState.isInitialLoadComplete)

                Button("桌面与通知中心小组件...") {
                    appState.bringMainWindowToFront()
                    appState.isShowingWidgets = true
                }
                .disabled(!appState.isInitialLoadComplete)

                Divider()

                Button("上一周") {
                    appState.previousWeek()
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)

                Button("下一周") {
                    appState.nextWeek()
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)

                Button("回到今天") {
                    appState.selectToday()
                }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(!appState.isInitialLoadComplete)
            }
        }

        // 2. Menu Bar Companion (pure side-effect-free label driven by AppState timer;
        //    keep `.constant` because macOS 15's MenuBarExtraController KVO invokes Binding.set
        //    on every AppGraph update even when the Bool did not change, which would re-enter save().)
        MenuBarExtra(isInserted: .constant(appState.settings.enableMenuBarExtra)) {
            MenuBarCompanionView(appState: appState)
                .preferredColorScheme(colorScheme(for: appState.settings.themeMode))
        } label: {
            MenuBarStatusLabelView(appState: appState)
        }
        .menuBarExtraStyle(.window)

        // 3. Native macOS Settings Window (Cmd+,)
        Settings {
            SettingsView(appState: appState)
                .preferredColorScheme(colorScheme(for: appState.settings.themeMode))
        }
        .windowResizability(.contentSize)
    }

    private func colorScheme(for theme: String) -> ColorScheme? {
        switch theme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
}

@MainActor
final class ClassFlowAppDelegate: NSObject, NSApplicationDelegate {
    private static weak var sharedAppState: AppState?

    static func bind(appState: AppState) {
        sharedAppState = appState
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            TunnelManager.shared.startOnAppLaunch()
            Self.sharedAppState?.startReminderServices()
            Self.sharedAppState?.closeDuplicateMainWindowsIfNeeded()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            let handled = Self.sharedAppState?.bringMainWindowToFront() ?? false
            return !handled
        }
        Self.sharedAppState?.closeDuplicateMainWindowsIfNeeded()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep background reminder coordinator, focus timer/floating pill, menu bar companion,
        // MCP receiver, auto-sync, and ChatGPT tunnel alive after the main window is closed.
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        Self.sharedAppState?.flushPendingSaves()
        Self.sharedAppState?.stopReminderServices()
        TunnelManager.shared.shutdown()
    }
}

/// Isolated leaf view so 1Hz `menuBarCountdownText` mutations never invalidate `ClassFlowApp.body`.
private struct MenuBarStatusLabelView: View {
    let appState: AppState

    var body: some View {
        if let countdown = appState.menuBarCountdownText {
            HStack(spacing: 4) {
                Image(systemName: "calendar.badge.clock")
                Text(countdown)
                    .monospacedDigit()
            }
        } else {
            Image(systemName: "calendar.badge.clock")
        }
    }
}
