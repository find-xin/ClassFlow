import SwiftUI
import AppKit
import ClassFlowCore

@MainActor
struct ShowcaseEntry {
    let folder: String
    let filename: String
    let title: String
    let sourceView: String
    let cachyosTarget: String
    let size: CGSize
    let darkMode: Bool
    let studioBackdrop: Bool
    let makeView: (AppState, WidgetTimelinePayload, ImportPreview) -> AnyView
}

@MainActor
enum ShowcaseCatalog {

    static func buildEntries(
        sampleCourseItem: TimelineItem,
        sampleEventItem: TimelineItem,
        sampleCourse: Course,
        sampleProfile: TimetableProfile,
        courseReminders: [ScheduledReminder],
        eventAndFocusReminders: [ScheduledReminder]
    ) -> [ShowcaseEntry] {
        let countUpPausedSession = FocusSession(
            taskId: nil,
            title: "阅读《深入理解计算机系统》",
            mode: .countUp,
            durationMinutes: 45,
            startedAt: Date().addingTimeInterval(-1980),
            accumulatedSeconds: 1842,
            pausedAt: Date(),
            courseId: nil,
            courseName: nil,
            location: nil
        )

        var list: [ShowcaseEntry] = []

        // 1. Main Windows (9)
        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "01_timetable_week_light.png",
            title: "主窗口 · 课程周视图（浅色 + 悬浮底栏胶囊）",
            sourceView: "MainWindowView / TimetableGridView", cachyosTarget: "ui/MainWindow.qml + TimetableGridView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "timetable"
            state.timetableDisplayMode = .week
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "02_timetable_week_dark.png",
            title: "主窗口 · 课程周视图（深色模式）",
            sourceView: "MainWindowView / TimetableGridView", cachyosTarget: "ui/MainWindow.qml + TimetableGridView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "timetable"
            state.timetableDisplayMode = .week
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "03_timetable_day_light.png",
            title: "主窗口 · 课程日视图（复用统一星期表头与当前时间线）",
            sourceView: "MainWindowView / TimetableGridView (.day)", cachyosTarget: "ui/timetable/TimetableGridView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "timetable"
            state.timetableDisplayMode = .day
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "04_agenda_today_light.png",
            title: "主窗口 · 今日日程视图（浅色）",
            sourceView: "TodayAgendaTimelineView", cachyosTarget: "ui/agenda/TodayAgendaView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "schedule"
            state.timetableDisplayMode = .week
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "05_agenda_today_dark.png",
            title: "主窗口 · 今日日程视图（深色）",
            sourceView: "TodayAgendaTimelineView", cachyosTarget: "ui/agenda/TodayAgendaView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "schedule"
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "06_study_focus_running_light.png",
            title: "主窗口 · 学习专注计时（番茄钟运行态 + 已专注/剩余双指标）",
            sourceView: "StudyFocusView (running)", cachyosTarget: "ui/study/StudyFocusView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "study"
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "07_study_focus_idle_dark.png",
            title: "主窗口 · 学习专注计时（深色准备态）",
            sourceView: "StudyFocusView (idle dark)", cachyosTarget: "ui/study/StudyFocusView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            let saved = state.focusSession
            state.focusSession = nil
            state.settings.selectedTab = "study"
            return AnyView(
                MainWindowView(appState: state)
                    .onDisappear { state.focusSession = saved }
            )
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "08_study_statistics_light.png",
            title: "主窗口 · 专注统计与 24 周热力图（浅色）",
            sourceView: "StudyFocusView (.statistics) / PomodoroStatisticsView", cachyosTarget: "ui/study/StudyStatsPanel.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "study"
            return AnyView(
                ZStack(alignment: .bottom) {
                    StudyFocusView(appState: state, isTabActive: true, initialSubTab: .statistics)
                    WakeUpTabBar(selectedTab: .constant("study"), showStudyTab: true, onTabSelected: { _ in })
                        .padding(.bottom, 12)
                }
                .background { WallpaperBackgroundView(settings: state.settings) }
            )
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "09_study_statistics_dark.png",
            title: "主窗口 · 专注统计与 24 周热力图（深色）",
            sourceView: "StudyFocusView (.statistics) / PomodoroStatisticsView", cachyosTarget: "ui/study/StudyStatsPanel.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "study"
            return AnyView(
                ZStack(alignment: .bottom) {
                    StudyFocusView(appState: state, isTabActive: true, initialSubTab: .statistics)
                    WakeUpTabBar(selectedTab: .constant("study"), showStudyTab: true, onTabSelected: { _ in })
                        .padding(.bottom, 12)
                }
                .background { WallpaperBackgroundView(settings: state.settings) }
            )
        })

        // 2. Popovers & Floating HUDs (10)
        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "10_menubar_companion_light.png",
            title: "菜单栏 / 托盘伴侣弹窗（浅色）",
            sourceView: "MenuBarCompanionView", cachyosTarget: "ui/companion/TrayCompanionPopup.qml",
            size: CGSize(width: 360, height: 590), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                MenuBarCompanionView(appState: state, alwaysRender: true)
                    .frame(width: 300)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "11_menubar_companion_dark.png",
            title: "菜单栏 / 托盘伴侣弹窗（深色）",
            sourceView: "MenuBarCompanionView", cachyosTarget: "ui/companion/TrayCompanionPopup.qml",
            size: CGSize(width: 360, height: 590), darkMode: true, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                MenuBarCompanionView(appState: state, alwaysRender: true)
                    .frame(width: 300)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "12_course_detail_popover_course.png",
            title: "课程详情贴卡 Popover（含学分、调课/停课/专注/三级删除）",
            sourceView: "CourseDetailPopoverContent / CoursePopoverView", cachyosTarget: "ui/timetable/CoursePopover.qml",
            size: CGSize(width: 390, height: 420), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                CourseDetailPopoverContent(appState: state, item: sampleCourseItem)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "13_course_detail_popover_event.png",
            title: "日程详情贴卡 Popover（时间/地点详情、跳转编辑与三级删除）",
            sourceView: "CourseDetailPopoverContent (event)", cachyosTarget: "ui/timetable/CoursePopover.qml",
            size: CGSize(width: 390, height: 390), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                CourseDetailPopoverContent(appState: state, item: sampleEventItem)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "14_week_and_semester_popover.png",
            title: "顶栏周次与学期切换弹出层",
            sourceView: "WakeUpWeekPopoverView", cachyosTarget: "ui/toolbar/MainToolbar.qml (weekPopup)",
            size: CGSize(width: 420, height: 500), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                WakeUpWeekPopoverView(appState: state, isPresented: .constant(true))
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "15_quick_actions_popover.png",
            title: "右上角「快捷功能与设置」六宫格弹出层",
            sourceView: "WakeUpQuickGridPopover", cachyosTarget: "ui/toolbar/MainToolbar.qml (quickMenu)",
            size: CGSize(width: 360, height: 290), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                WakeUpQuickGridPopover(appState: state, isPresented: .constant(true))
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "16_floating_reminder_hud_course.png",
            title: "非抢焦点磨砂悬浮提醒卡（课前提醒：查看 / 推迟 5 分钟 / 关闭）",
            sourceView: "FloatingReminderHUDController", cachyosTarget: "platform/NotificationService + ReminderOverlay",
            size: CGSize(width: 430, height: 240), darkMode: false, studioBackdrop: true
        ) { _, _, _ in
            FloatingReminderHUDController.makeShowcaseView(reminders: courseReminders)
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "17_floating_reminder_hud_event_and_focus.png",
            title: "非抢焦点磨砂悬浮提醒卡（日程准点 + 专注完成多卡堆叠）",
            sourceView: "FloatingReminderHUDController (stack)", cachyosTarget: "platform/NotificationService + ReminderOverlay",
            size: CGSize(width: 430, height: 420), darkMode: true, studioBackdrop: true
        ) { _, _, _ in
            FloatingReminderHUDController.makeShowcaseView(reminders: eventAndFocusReminders)
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "18_floating_focus_pill_running.png",
            title: "桌面迷你悬浮专注胶囊（304×56 · 番茄钟运行态）",
            sourceView: "FocusFloatingHUDController", cachyosTarget: "Waybar 专注状态 + 桌面悬浮胶囊",
            size: CGSize(width: 380, height: 130), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            let session = state.focusSession ?? FocusSession(
                title: "红黑树证明", mode: .pomodoro, durationMinutes: 25,
                startedAt: Date().addingTimeInterval(-600), accumulatedSeconds: 0
            )
            return FocusFloatingHUDController.makeShowcaseView(session: session, targetMinutes: 75)
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "19_floating_focus_pill_paused_countup.png",
            title: "桌面迷你悬浮专注胶囊（304×56 · 正向计时已暂停态）",
            sourceView: "FocusFloatingHUDController (paused count-up)", cachyosTarget: "Waybar 专注状态 + 桌面悬浮胶囊",
            size: CGSize(width: 380, height: 130), darkMode: true, studioBackdrop: true
        ) { _, _, _ in
            FocusFloatingHUDController.makeShowcaseView(session: countUpPausedSession, targetMinutes: 45)
        })

        // 3. Settings Windows (7)
        let settingsSize = CGSize(width: SettingsView.preferredWidth, height: SettingsView.preferredHeight)
        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "20_settings_general.png",
            title: "偏好设置 · 通用（外观主题、菜单栏、学习模块、快速定制）",
            sourceView: "SettingsView (general)", cachyosTarget: "ui/settings/SettingsDialog.qml",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "general", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "21_settings_general_dark.png",
            title: "偏好设置 · 通用（深色模式）",
            sourceView: "SettingsView (general dark)", cachyosTarget: "ui/settings/SettingsDialog.qml",
            size: settingsSize, darkMode: true, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "general", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "22_settings_ai_chatgpt.png",
            title: "偏好设置 · AI / ChatGPT 与本地 MCP 接入",
            sourceView: "SettingsView / AISettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (AI/MCP)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "ai", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "23_settings_calendar.png",
            title: "偏好设置 · 系统日历同步与历史取消维护",
            sourceView: "SettingsView / CalendarSettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (Calendar)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "calendar", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "24_settings_notifications.png",
            title: "偏好设置 · 通知（课前+准点提醒、悬浮卡片、10项音效试听与诊断）",
            sourceView: "SettingsView / NotificationSettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (Notifications)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "notifications", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "25_settings_sync.png",
            title: "偏好设置 · BYOC 云同步（S3 / WebDAV 配置与连接状态）",
            sourceView: "SettingsView / SyncSettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (Sync)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "sync", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "26_settings_about.png",
            title: "偏好设置 · 关于 ClassFlow（动态版本与技术栈信息）",
            sourceView: "SettingsView (about)", cachyosTarget: "ui/settings/SettingsDialog.qml (About)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "about", onDismiss: {})) })

        // 4. Sheets & Dialogs (17)
        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "27_entity_manager_courses.png",
            title: "事项管理弹窗 · 课程列表",
            sourceView: "UnifiedEntityManagerSheet (.courses)", cachyosTarget: "ui/dialogs/EntityManagerDialog.qml",
            size: CGSize(width: 560, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(UnifiedEntityManagerSheet(appState: state, initialTab: .courses)) })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "28_entity_manager_events.png",
            title: "事项管理弹窗 · 日程列表",
            sourceView: "UnifiedEntityManagerSheet (.schedules)", cachyosTarget: "ui/dialogs/EntityManagerDialog.qml",
            size: CGSize(width: 560, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(UnifiedEntityManagerSheet(appState: state, initialTab: .schedules)) })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "29_entity_manager_tasks.png",
            title: "事项管理弹窗 · 待办列表",
            sourceView: "UnifiedEntityManagerSheet (.tasks)", cachyosTarget: "ui/dialogs/EntityManagerDialog.qml",
            size: CGSize(width: 560, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(UnifiedEntityManagerSheet(appState: state, initialTab: .tasks)) })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "30_course_add_sheet.png",
            title: "添加课程弹窗（学分、多时段、独立教师/教室与周次矩阵）",
            sourceView: "CourseAddSheet", cachyosTarget: "ui/dialogs/CourseEditDialog.qml",
            size: CGSize(width: 500, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(CourseAddSheet(
                semesterId: state.currentSemester?.id ?? UUID(),
                availableSections: state.currentSemester?.sections ?? Semester.standardDefaultSections,
                totalWeeks: state.currentSemester?.totalWeeks ?? 20,
                defaultDayOfWeek: 1,
                initialSlot: (dayOfWeek: 2, startSection: 5, endSection: 6),
                courseNameSuggestions: ["数据结构与算法", "操作系统原理"],
                teacherSuggestions: ["陈致远", "林静怡"],
                classroomSuggestions: ["一教 204", "明德楼 108"],
                onSave: { _ in },
                onDismiss: {}
            ))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "31_course_edit_sheet.png",
            title: "编辑课程弹窗（全课程 / 仅临时调课双模式）",
            sourceView: "CourseEditSheet", cachyosTarget: "ui/dialogs/CourseEditDialog.qml",
            size: CGSize(width: 500, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(CourseEditSheet(
                course: sampleCourse,
                occurrence: sampleCourseItem,
                initialMode: .fullCourse,
                availableSections: state.currentSemester?.sections ?? Semester.standardDefaultSections,
                totalWeeks: state.currentSemester?.totalWeeks ?? 20,
                courseNameSuggestions: ["数据结构与算法"],
                teacherSuggestions: ["陈致远"],
                classroomSuggestions: ["一教 204"],
                onSaveCourse: { _ in },
                onApplyMutation: nil,
                onDismiss: {}
            ))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "32_schedule_event_create_sheet.png",
            title: "新建日程弹窗（节次/具体时间、重复规律、提醒与颜色）",
            sourceView: "ScheduleItemCreateSheet (.event)", cachyosTarget: "ui/dialogs/ScheduleItemDialog.qml",
            size: CGSize(width: 480, height: 580), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(ScheduleItemCreateSheet(appState: state, initialMode: .event, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "33_schedule_task_create_sheet.png",
            title: "新建待办弹窗（同一整合面板切换至待办模式）",
            sourceView: "ScheduleItemCreateSheet (.task)", cachyosTarget: "ui/dialogs/ScheduleItemDialog.qml",
            size: CGSize(width: 480, height: 580), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(ScheduleItemCreateSheet(appState: state, initialMode: .task, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "34_pomodoro_task_create_sheet.png",
            title: "学习页快捷新建专注待办弹窗",
            sourceView: "PomodoroTaskCreateSheet", cachyosTarget: "ui/dialogs/ScheduleItemDialog.qml",
            size: CGSize(width: 480, height: 560), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(PomodoroTaskCreateSheet(appState: state, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "35_timetable_appearance_sheet.png",
            title: "课表外观与皮肤定制弹窗",
            sourceView: "TimetableAppearanceSheet", cachyosTarget: "ui/settings/AppearanceDialog.qml",
            size: CGSize(width: 520, height: 680), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(TimetableAppearanceSheet(appState: state, isPresented: .constant(true)))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "36_timetable_profiles_sheet.png",
            title: "作息时间表方案管理弹窗",
            sourceView: "TimetableProfilesSheet", cachyosTarget: "ui/settings/TimetableProfilesDialog.qml",
            size: CGSize(width: 480, height: 560), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(TimetableProfilesSheet(appState: state, isPresented: .constant(true)))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "37_timetable_profile_edit_sheet.png",
            title: "编辑作息时间表弹窗（每节起止时间与固定时长联动）",
            sourceView: "TimetableProfileEditSheet", cachyosTarget: "ui/settings/TimetableProfilesDialog.qml",
            size: CGSize(width: 480, height: 600), darkMode: false, studioBackdrop: false
        ) { _, _, _ in
            AnyView(TimetableProfileEditSheet(profile: sampleProfile, onSave: { _ in }, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "38_section_time_edit_sheet.png",
            title: "当前学期逐节上课时间微调弹窗",
            sourceView: "SectionTimeEditSheet", cachyosTarget: "ui/settings/SemesterSectionsDialog.qml",
            size: CGSize(width: 520, height: 480), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(SectionTimeEditSheet(appState: state, targetSemester: state.currentSemester))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "39_semester_manage_sheet.png",
            title: "学期课表管理弹窗",
            sourceView: "SemesterManageSheet", cachyosTarget: "ui/dialogs/SemesterManagerDialog.qml",
            size: CGSize(width: 600, height: 440), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(SemesterManageSheet(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "40_semester_create_sheet.png",
            title: "新建学期课表弹窗",
            sourceView: "SemesterCreateSheet", cachyosTarget: "ui/dialogs/SemesterCreateDialog.qml",
            size: CGSize(width: 440, height: 340), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(SemesterCreateSheet(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "41_import_preview_sheet.png",
            title: "导入 .classflow 备份文件预检与合并确认弹窗",
            sourceView: "ImportPreviewSheet", cachyosTarget: "ui/dialogs/ImportPreviewDialog.qml",
            size: CGSize(width: 480, height: 480), darkMode: false, studioBackdrop: false
        ) { _, _, preview in
            AnyView(ImportPreviewSheet(preview: preview, onConfirm: { _ in }, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "42_paste_json_import_sheet.png",
            title: "粘贴教务 JSON 导入弹窗（兼容 WakeUp / AISchedule）",
            sourceView: "PasteJSONImportSheet", cachyosTarget: "ui/dialogs/ImportPreviewDialog.qml",
            size: CGSize(width: 480, height: 420), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(PasteJSONImportSheet(
                appState: state,
                isPresented: .constant(true),
                initialText: "[{\"courseName\":\"编译原理\",\"teacher\":\"李教授\",\"classroom\":\"A201\",\"startSection\":1,\"endSection\":2,\"dayOfWeek\":1}]"
            ))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "43_widgets_sheet.png",
            title: "桌面与通知中心小组件实时预览弹窗（Small / Medium / Large / ExtraLarge）",
            sourceView: "WidgetSettingsTab", cachyosTarget: "Waybar + Plasma 6 小组件预览",
            size: CGSize(width: 640, height: 640), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(
                VStack(spacing: 0) {
                    ClassFlowSheetHeader(title: "桌面与通知中心小组件", onDismiss: {})
                    WidgetSettingsTab(appState: state)
                }
                .frame(width: 640, height: 640)
            )
        })

        // 5. Widget Gallery (5)
        list.append(ShowcaseEntry(
            folder: "05_widgets", filename: "44_widgets_gallery_light.png",
            title: "桌面与通知中心小组件全家桶（Small / Medium / Large · 浅色）",
            sourceView: "NextClassWidgetView / TodayClassesWidgetView / WeekOverviewWidgetView",
            cachyosTarget: "Plasma 6 Widget + Waybar",
            size: CGSize(width: 900, height: 400), darkMode: false, studioBackdrop: true
        ) { _, payload, _ in
            AnyView(ShowcaseExporter.widgetGalleryView(payload: payload, darkMode: false))
        })

        list.append(ShowcaseEntry(
            folder: "05_widgets", filename: "45_widgets_gallery_dark.png",
            title: "桌面与通知中心小组件全家桶（Small / Medium / Large · 深色）",
            sourceView: "NextClassWidgetView / TodayClassesWidgetView / WeekOverviewWidgetView",
            cachyosTarget: "Plasma 6 Widget + Waybar",
            size: CGSize(width: 900, height: 400), darkMode: true, studioBackdrop: true
        ) { _, payload, _ in
            AnyView(ShowcaseExporter.widgetGalleryView(payload: payload, darkMode: true))
        })

        list.append(ShowcaseEntry(
            folder: "05_widgets", filename: "46_widgets_extralarge_light.png",
            title: "巨幕周课表小组件 ExtraLarge（智能双视图 · 浅色）",
            sourceView: "WeekOverviewWidgetView (.systemExtraLarge / smart)",
            cachyosTarget: "Plasma 6 Desktop ExtraLarge Widget",
            size: CGSize(width: 720, height: 375), darkMode: false, studioBackdrop: true
        ) { _, payload, _ in
            AnyView(ShowcaseExporter.widgetExtraLargeView(payload: payload, darkMode: false))
        })

        list.append(ShowcaseEntry(
            folder: "05_widgets", filename: "47_widgets_extralarge_dark.png",
            title: "巨幕周课表小组件 ExtraLarge（智能双视图 · 深色）",
            sourceView: "WeekOverviewWidgetView (.systemExtraLarge / smart)",
            cachyosTarget: "Plasma 6 Desktop ExtraLarge Widget",
            size: CGSize(width: 720, height: 375), darkMode: true, studioBackdrop: true
        ) { _, payload, _ in
            AnyView(ShowcaseExporter.widgetExtraLargeView(payload: payload, darkMode: true))
        })

        list.append(ShowcaseEntry(
            folder: "05_widgets", filename: "48_widgets_extralarge_modes.png",
            title: "巨幕周课表小组件显示模式对比（仅课程 coursesOnly vs 聚焦周表 focusedGrid）",
            sourceView: "WeekOverviewWidgetView (.coursesOnly / .focusedGrid)",
            cachyosTarget: "Plasma 6 Desktop ExtraLarge Widget",
            size: CGSize(width: 720, height: 700), darkMode: false, studioBackdrop: true
        ) { _, payload, _ in
            AnyView(ShowcaseExporter.widgetModesComparisonView(payload: payload, darkMode: false))
        })

        return list
    }
}
