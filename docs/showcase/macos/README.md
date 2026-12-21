# ClassFlow macOS 完整界面视觉展示与双端对齐参考库 (Build 57 · 48 Screens)

> 本图库由真实生产 SwiftUI / AppKit 组件通过 `--export-showcase` 在隔离沙箱数据源下高分渲染生成，涵盖全部主窗口、弹出层、悬浮 HUD、偏好设置、编辑弹层与桌面小组件，供效果展示及 **CachyOS / Arch Linux (Qt 6 / QML / Kirigami 6)** 端实现双端交互与视觉一致时逐项比对。

## 目录分组总览

- [`01_main_windows/`](01_main_windows/) — 主窗口核心视图（课程周/日视图、今日日程、专注计时、统计与热力图，浅/深色）
- [`02_popovers_and_huds/`](02_popovers_and_huds/) — 菜单栏伴侣、贴卡详情 Popover、周次与快捷六宫格、非抢焦点提醒 HUD 与悬浮专注胶囊
- [`03_settings/`](03_settings/) — 偏好设置全部分类（通用、AI / ChatGPT、日历、通知、云同步、关于）
- [`04_sheets_and_dialogs/`](04_sheets_and_dialogs/) — 全部二级功能弹窗（事项管理、课程/日程/待办编辑、外观与作息表、学期管理、导入预览、小组件配置）
- [`05_widgets/`](05_widgets/) — 桌面与通知中心小组件全家桶（Small / Medium / Large / ExtraLarge 浅深色与显示模式对比）

## 1. 主窗口核心界面 (Main Windows)

| 截图文件 | 界面说明 | macOS 源视图 | 对应 CachyOS 目标 |
| :--- | :--- | :--- | :--- |
| [`01_timetable_week_light.png`](01_main_windows/01_timetable_week_light.png) | 主窗口 · 课程周视图（浅色 + 悬浮底栏胶囊） | `MainWindowView / TimetableGridView` | `ui/MainWindow.qml + TimetableGridView.qml` |
| [`02_timetable_week_dark.png`](01_main_windows/02_timetable_week_dark.png) | 主窗口 · 课程周视图（深色模式） | `MainWindowView / TimetableGridView` | `ui/MainWindow.qml + TimetableGridView.qml` |
| [`03_timetable_day_light.png`](01_main_windows/03_timetable_day_light.png) | 主窗口 · 课程日视图（复用统一星期表头与当前时间线） | `MainWindowView / TimetableGridView (.day)` | `ui/timetable/TimetableGridView.qml` |
| [`04_agenda_today_light.png`](01_main_windows/04_agenda_today_light.png) | 主窗口 · 今日日程视图（浅色） | `TodayAgendaTimelineView` | `ui/agenda/TodayAgendaView.qml` |
| [`05_agenda_today_dark.png`](01_main_windows/05_agenda_today_dark.png) | 主窗口 · 今日日程视图（深色） | `TodayAgendaTimelineView` | `ui/agenda/TodayAgendaView.qml` |
| [`06_study_focus_running_light.png`](01_main_windows/06_study_focus_running_light.png) | 主窗口 · 学习专注计时（番茄钟运行态 + 已专注/剩余双指标） | `StudyFocusView (running)` | `ui/study/StudyFocusView.qml` |
| [`07_study_focus_idle_dark.png`](01_main_windows/07_study_focus_idle_dark.png) | 主窗口 · 学习专注计时（深色准备态） | `StudyFocusView (idle dark)` | `ui/study/StudyFocusView.qml` |
| [`08_study_statistics_light.png`](01_main_windows/08_study_statistics_light.png) | 主窗口 · 专注统计与 24 周热力图（浅色） | `StudyFocusView (.statistics) / PomodoroStatisticsView` | `ui/study/StudyStatsPanel.qml` |
| [`09_study_statistics_dark.png`](01_main_windows/09_study_statistics_dark.png) | 主窗口 · 专注统计与 24 周热力图（深色） | `StudyFocusView (.statistics) / PomodoroStatisticsView` | `ui/study/StudyStatsPanel.qml` |

## 2. 弹出层与桌面悬浮 HUD (Popovers & Floating HUDs)

| 截图文件 | 界面说明 | macOS 源视图 | 对应 CachyOS 目标 |
| :--- | :--- | :--- | :--- |
| [`10_menubar_companion_light.png`](02_popovers_and_huds/10_menubar_companion_light.png) | 菜单栏 / 托盘伴侣弹窗（浅色） | `MenuBarCompanionView` | `ui/companion/TrayCompanionPopup.qml` |
| [`11_menubar_companion_dark.png`](02_popovers_and_huds/11_menubar_companion_dark.png) | 菜单栏 / 托盘伴侣弹窗（深色） | `MenuBarCompanionView` | `ui/companion/TrayCompanionPopup.qml` |
| [`12_course_detail_popover_course.png`](02_popovers_and_huds/12_course_detail_popover_course.png) | 课程详情贴卡 Popover（含学分、调课/停课/专注/三级删除） | `CourseDetailPopoverContent / CoursePopoverView` | `ui/timetable/CoursePopover.qml` |
| [`13_course_detail_popover_event.png`](02_popovers_and_huds/13_course_detail_popover_event.png) | 日程详情贴卡 Popover（时间/地点详情、跳转编辑与三级删除） | `CourseDetailPopoverContent (event)` | `ui/timetable/CoursePopover.qml` |
| [`14_week_and_semester_popover.png`](02_popovers_and_huds/14_week_and_semester_popover.png) | 顶栏周次与学期切换弹出层 | `WakeUpWeekPopoverView` | `ui/toolbar/MainToolbar.qml (weekPopup)` |
| [`15_quick_actions_popover.png`](02_popovers_and_huds/15_quick_actions_popover.png) | 右上角「快捷功能与设置」六宫格弹出层 | `WakeUpQuickGridPopover` | `ui/toolbar/MainToolbar.qml (quickMenu)` |
| [`16_floating_reminder_hud_course.png`](02_popovers_and_huds/16_floating_reminder_hud_course.png) | 非抢焦点磨砂悬浮提醒卡（课前提醒：查看 / 推迟 5 分钟 / 关闭） | `FloatingReminderHUDController` | `platform/NotificationService + ReminderOverlay` |
| [`17_floating_reminder_hud_event_and_focus.png`](02_popovers_and_huds/17_floating_reminder_hud_event_and_focus.png) | 非抢焦点磨砂悬浮提醒卡（日程准点 + 专注完成多卡堆叠） | `FloatingReminderHUDController (stack)` | `platform/NotificationService + ReminderOverlay` |
| [`18_floating_focus_pill_running.png`](02_popovers_and_huds/18_floating_focus_pill_running.png) | 桌面迷你悬浮专注胶囊（304×56 · 番茄钟运行态） | `FocusFloatingHUDController` | `Waybar 专注状态 + 桌面悬浮胶囊` |
| [`19_floating_focus_pill_paused_countup.png`](02_popovers_and_huds/19_floating_focus_pill_paused_countup.png) | 桌面迷你悬浮专注胶囊（304×56 · 正向计时已暂停态） | `FocusFloatingHUDController (paused count-up)` | `Waybar 专注状态 + 桌面悬浮胶囊` |

## 3. 偏好设置窗口 (Preferences Window)

| 截图文件 | 界面说明 | macOS 源视图 | 对应 CachyOS 目标 |
| :--- | :--- | :--- | :--- |
| [`20_settings_general.png`](03_settings/20_settings_general.png) | 偏好设置 · 通用（外观主题、菜单栏、学习模块、快速定制） | `SettingsView (general)` | `ui/settings/SettingsDialog.qml` |
| [`21_settings_general_dark.png`](03_settings/21_settings_general_dark.png) | 偏好设置 · 通用（深色模式） | `SettingsView (general dark)` | `ui/settings/SettingsDialog.qml` |
| [`22_settings_ai_chatgpt.png`](03_settings/22_settings_ai_chatgpt.png) | 偏好设置 · AI / ChatGPT 与本地 MCP 接入 | `SettingsView / AISettingsTab` | `ui/settings/SettingsDialog.qml (AI/MCP)` |
| [`23_settings_calendar.png`](03_settings/23_settings_calendar.png) | 偏好设置 · 系统日历同步与历史取消维护 | `SettingsView / CalendarSettingsTab` | `ui/settings/SettingsDialog.qml (Calendar)` |
| [`24_settings_notifications.png`](03_settings/24_settings_notifications.png) | 偏好设置 · 通知（课前+准点提醒、悬浮卡片、10项音效试听与诊断） | `SettingsView / NotificationSettingsTab` | `ui/settings/SettingsDialog.qml (Notifications)` |
| [`25_settings_sync.png`](03_settings/25_settings_sync.png) | 偏好设置 · BYOC 云同步（S3 / WebDAV 配置与连接状态） | `SettingsView / SyncSettingsTab` | `ui/settings/SettingsDialog.qml (Sync)` |
| [`26_settings_about.png`](03_settings/26_settings_about.png) | 偏好设置 · 关于 ClassFlow（动态版本与技术栈信息） | `SettingsView (about)` | `ui/settings/SettingsDialog.qml (About)` |

## 4. 功能编辑与管理弹窗 (Sheets & Dialogs)

| 截图文件 | 界面说明 | macOS 源视图 | 对应 CachyOS 目标 |
| :--- | :--- | :--- | :--- |
| [`27_entity_manager_courses.png`](04_sheets_and_dialogs/27_entity_manager_courses.png) | 事项管理弹窗 · 课程列表 | `UnifiedEntityManagerSheet (.courses)` | `ui/dialogs/EntityManagerDialog.qml` |
| [`28_entity_manager_events.png`](04_sheets_and_dialogs/28_entity_manager_events.png) | 事项管理弹窗 · 日程列表 | `UnifiedEntityManagerSheet (.schedules)` | `ui/dialogs/EntityManagerDialog.qml` |
| [`29_entity_manager_tasks.png`](04_sheets_and_dialogs/29_entity_manager_tasks.png) | 事项管理弹窗 · 待办列表 | `UnifiedEntityManagerSheet (.tasks)` | `ui/dialogs/EntityManagerDialog.qml` |
| [`30_course_add_sheet.png`](04_sheets_and_dialogs/30_course_add_sheet.png) | 添加课程弹窗（学分、多时段、独立教师/教室与周次矩阵） | `CourseAddSheet` | `ui/dialogs/CourseEditDialog.qml` |
| [`31_course_edit_sheet.png`](04_sheets_and_dialogs/31_course_edit_sheet.png) | 编辑课程弹窗（全课程 / 仅临时调课双模式） | `CourseEditSheet` | `ui/dialogs/CourseEditDialog.qml` |
| [`32_schedule_event_create_sheet.png`](04_sheets_and_dialogs/32_schedule_event_create_sheet.png) | 新建日程弹窗（节次/具体时间、重复规律、提醒与颜色） | `ScheduleItemCreateSheet (.event)` | `ui/dialogs/ScheduleItemDialog.qml` |
| [`33_schedule_task_create_sheet.png`](04_sheets_and_dialogs/33_schedule_task_create_sheet.png) | 新建待办弹窗（同一整合面板切换至待办模式） | `ScheduleItemCreateSheet (.task)` | `ui/dialogs/ScheduleItemDialog.qml` |
| [`34_pomodoro_task_create_sheet.png`](04_sheets_and_dialogs/34_pomodoro_task_create_sheet.png) | 学习页快捷新建专注待办弹窗 | `PomodoroTaskCreateSheet` | `ui/dialogs/ScheduleItemDialog.qml` |
| [`35_timetable_appearance_sheet.png`](04_sheets_and_dialogs/35_timetable_appearance_sheet.png) | 课表外观与皮肤定制弹窗 | `TimetableAppearanceSheet` | `ui/settings/AppearanceDialog.qml` |
| [`36_timetable_profiles_sheet.png`](04_sheets_and_dialogs/36_timetable_profiles_sheet.png) | 作息时间表方案管理弹窗 | `TimetableProfilesSheet` | `ui/settings/TimetableProfilesDialog.qml` |
| [`37_timetable_profile_edit_sheet.png`](04_sheets_and_dialogs/37_timetable_profile_edit_sheet.png) | 编辑作息时间表弹窗（每节起止时间与固定时长联动） | `TimetableProfileEditSheet` | `ui/settings/TimetableProfilesDialog.qml` |
| [`38_section_time_edit_sheet.png`](04_sheets_and_dialogs/38_section_time_edit_sheet.png) | 当前学期逐节上课时间微调弹窗 | `SectionTimeEditSheet` | `ui/settings/SemesterSectionsDialog.qml` |
| [`39_semester_manage_sheet.png`](04_sheets_and_dialogs/39_semester_manage_sheet.png) | 学期课表管理弹窗 | `SemesterManageSheet` | `ui/dialogs/SemesterManagerDialog.qml` |
| [`40_semester_create_sheet.png`](04_sheets_and_dialogs/40_semester_create_sheet.png) | 新建学期课表弹窗 | `SemesterCreateSheet` | `ui/dialogs/SemesterCreateDialog.qml` |
| [`41_import_preview_sheet.png`](04_sheets_and_dialogs/41_import_preview_sheet.png) | 导入 .classflow 备份文件预检与合并确认弹窗 | `ImportPreviewSheet` | `ui/dialogs/ImportPreviewDialog.qml` |
| [`42_paste_json_import_sheet.png`](04_sheets_and_dialogs/42_paste_json_import_sheet.png) | 粘贴教务 JSON 导入弹窗（兼容 WakeUp / AISchedule） | `PasteJSONImportSheet` | `ui/dialogs/ImportPreviewDialog.qml` |
| [`43_widgets_sheet.png`](04_sheets_and_dialogs/43_widgets_sheet.png) | 桌面与通知中心小组件实时预览弹窗（Small / Medium / Large / ExtraLarge） | `WidgetSettingsTab` | `Waybar + Plasma 6 小组件预览` |

## 5. 桌面与通知中心小组件 (Widgets)

| 截图文件 | 界面说明 | macOS 源视图 | 对应 CachyOS 目标 |
| :--- | :--- | :--- | :--- |
| [`44_widgets_gallery_light.png`](05_widgets/44_widgets_gallery_light.png) | 桌面与通知中心小组件全家桶（Small / Medium / Large · 浅色） | `NextClassWidgetView / TodayClassesWidgetView / WeekOverviewWidgetView` | `Plasma 6 Widget + Waybar` |
| [`45_widgets_gallery_dark.png`](05_widgets/45_widgets_gallery_dark.png) | 桌面与通知中心小组件全家桶（Small / Medium / Large · 深色） | `NextClassWidgetView / TodayClassesWidgetView / WeekOverviewWidgetView` | `Plasma 6 Widget + Waybar` |
| [`46_widgets_extralarge_light.png`](05_widgets/46_widgets_extralarge_light.png) | 巨幕周课表小组件 ExtraLarge（智能双视图 · 浅色） | `WeekOverviewWidgetView (.systemExtraLarge / smart)` | `Plasma 6 Desktop ExtraLarge Widget` |
| [`47_widgets_extralarge_dark.png`](05_widgets/47_widgets_extralarge_dark.png) | 巨幕周课表小组件 ExtraLarge（智能双视图 · 深色） | `WeekOverviewWidgetView (.systemExtraLarge / smart)` | `Plasma 6 Desktop ExtraLarge Widget` |
| [`48_widgets_extralarge_modes.png`](05_widgets/48_widgets_extralarge_modes.png) | 巨幕周课表小组件显示模式对比（仅课程 coursesOnly vs 聚焦周表 focusedGrid） | `WeekOverviewWidgetView (.coursesOnly / .focusedGrid)` | `Plasma 6 Desktop ExtraLarge Widget` |
