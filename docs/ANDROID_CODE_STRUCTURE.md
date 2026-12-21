# Android 客户端代码结构（build 91）

Android 端按平台无关的数据/业务层、状态层和 Compose UI 层拆分，目录语义与 macOS/CachyOS 的 domain 对齐，便于后续按功能添加模块。

## 数据与业务层（`org.classflow.data` / `org.classflow.sync` / `org.classflow.widgets` / `org.classflow.notifications` / `org.classflow.calendar` / `org.classflow.automation`）

| 目录 | 职责 | 对应 macOS/CachyOS |
| --- | --- | --- |
| `data/model/DomainModels.kt` | `Semester`、`Course`、`CourseSchedule`、`CalendarEvent`、`ScheduleException`、`StudyTask`、`FocusRecord` 等共享模型 | `packages/core-engine/.../Models` |
| `data/local/CourseDataManager.kt` | SharedPreferences JSON 单一事实源（课程/日程/学期/节次/例外/待办/专注记录/墓碑） | `Core` 存储 + AppState 持久化 |
| `data/local/TimelineProjection.kt` | 周实例投影；冲突检测只作用于课程实例并按日期分组（与 macOS `TimelineEngine` + `ConflictDetector` 一致，日历日程不参与冲突标记） | `Engine/TimelineEngine.swift` + `ConflictDetector.swift` |
| `data/local/CalendarEventProjection.kt` | 日程重复/例外/跨天投影（`timeMode`、`endRepeat*`、`excludedDates`） | `Engine/CalendarEventProjector.swift` |
| `data/local/TaskRecurrence.kt` | 待办重复规则与后继日期 | `Core` 任务重复逻辑 |
| `data/local/ClassFlowBackupManager.kt` | `.classflow` v1/v2 ZIP 打包/校验解析、ICS 生成/解析 | `ImportExport/ClassFlowBackup.swift`、`ICSImporter/Exporter` |
| `data/local/ClassFlowImportPlanner.kt` | 导入合并/覆盖的纯数据计划（合并保留 ID/排除日期；覆盖生成墓碑；v1 保留日历事件） | `commitClassFlowImport` |
| `data/local/SettingsManager.kt` | AppSettings JSON、BYOC 同步凭据（Android Keystore / EncryptedSharedPreferences，带旧明文迁移）、首选专注模式/时长、设备 ID/同步序列 | `AppSettings.swift` + Keychain |
| `data/local/ScheduleMutationCoordinator.kt` | 本次/本次及以后/整学期调课与删除协调 | `AppState+Timetable.swift` mutation scopes |
| `data/local/WidgetDataManager.kt`、`widgets/` | Glance 小组件数据、周视图布局、显示模式/时间轴范围、刷新；`WidgetPalette.kt` 提供 Glance 与预览共用的 Apple 中性调色板（容器/文字/分隔/日列轻底/网格线/徽章/状态色）；`LargeWeekTimetableWidget.kt` 为 4×4 周课表 (L)，`GlanceWidgets.kt` 含 2×2 下节 / 4×2 今日 / 独立 6×4 巨幕周表 (XL) | `WidgetTimelinePayload` / WidgetKit 对应逻辑 |
| `sync/` | `FullSyncManager` + WebDAV/S3 provider，`devices/{deviceId}` snapshot/revision/manifest、tombstone、幂等合并 | `core/sync` + `AppState+CloudSync.swift` |
| `notifications/` | `ReminderPlan`/`ReminderModels`/`ReminderSettings`/`ReminderScheduler`/`ReminderAlarmChanges`/`FocusNotificationController`：课程（课前+准点）/日程/全天/待办/每日摘要、提示音渠道、贪睡动作、分类队列、专注常驻通知+完成兜底+顶部条数据源 | `Reminders` / `NotificationService` / `FocusFloatingHUD` / 菜单栏伴侣对应逻辑 |
| `calendar/` | 系统日历 `CalendarContract` 同步 | `CalendarService`（EventKit 对应物） |
| `automation/` | 本设备独立的 ChatGPT MCP 服务（4 工具、Tunnel、前台服务、加密密钥） | 独立于 macOS 凭据的 Android 专属实现 |
| `hyperos-adapter/` | HyperOS 公开能力适配（Super Island `[BLOCKED]`，不伪造悬浮窗） | 平台专有隔离 |
| `data/security/` | Keystore 加密辅助 | macOS Keychain 对应物 |

## 状态层（`org.classflow.ui.state`）

- `ClassFlowViewModel`：持有业务列表与 `SavedStateHandle` 导航/选择状态，负责导入导出后的 `reloadAll`、待办/日程/课程的保存与墓碑、同步/提醒/小组件刷新链路。
- `FocusTimerState`：纯不可变专注计时状态机（模式、阶段、时长 1–360、秒数、目标待办），`FocusTimerSummary` 提供不含秒数变化的低频摘要。
- 计时器 1 Hz 更新通过 `syncFocusTicker()` 驱动 ViewModel 状态；Compose 侧通过 `timerStateProvider` + `derivedStateOf { summary() }` 把每秒读取限制在 `FocusArenaCard` 时钟叶子内，任务列表、记录与统计图表不会随秒数重组；未开启常驻专注通知时不创建每秒通知更新。

## UI 层（`org.classflow.ui`）

| 文件 | 职责 |
| --- | --- |
| `MainActivity.kt` | Activity 入口、edge-to-edge、窗口 SizeClass、通知/小组件 Intent 跳转、主题与 `MainApp` 组合根 |
| `MainScreenHost.kt` | 应用主状态宿主：当前/目标周投影（当前周复用，避免重复计算）、周/日/学期派生数据、导入导出 launcher、同步/启动自动同步循环、小组件推送、全部弹层开关与回调 |
| `navigation/AdaptiveAppShell.kt`、`components/AdaptiveLayout.kt` | 手机底栏 / 竖屏 Rail / 横屏悬浮胶囊自适应壳与页面双栏判定 |
| `components/` | `FrostedGlass`（Android 12+ 弹窗真实模糊与玻璃材质）、`MacPopover`（锚定非模态 Popover 定位）、`WeekMatrixPicker`、颜色选择器、日期时间选择器、`GoogleCalendarColorPicker` 等共享控件 |
| `timetable/TimetableScreen.kt` | 周/日课表网格、全天行、重叠 lane、冲突徽章（仅课程间冲突） |
| `timetable/WakeUpHeaderView.kt` | 课表/日程顶栏（周次标题、日期条、周切换、工具按钮） |
| `timetable/QuickActionSheets.kt` | 节次时间编辑、时间表设置、WebDAV/S3 设置、课程列表入口等快捷弹层 |
| `timetable/EntityManagerDialog.kt` | 事项管理（课程/日程/待办三 Tab、搜索、行操作、删除确认） |
| `timetable/WidgetsAndAppearanceDialogs.kt` | 课表外观设置与桌面小组件设置/实时预览（`buildWidgetPreviewModel` 读取真实课表，无数据回退示例） |
| `timetable/ScheduleAddDialog.kt` + `ScheduleFormLogic.kt` | 统一日程/待办/专注待办创建编辑弹窗；纯映射/校验/默认值规则在 `ScheduleFormLogic` |
| `timetable/CourseAddDialog.kt`、`CourseEditDialog.kt` | 添加课程、编辑课程与临时调课 |
| `agenda/AgendaScreen.kt` | 今日日程（Hero、七日条、课程日程列、学期待办列、周选择 Popover；投影可复用 MainScreenHost 结果） |
| `agenda/AgendaTimelinePolicy.kt` | 纯逻辑：按实际起止时间排序（日期→全天→startTime→endTime→id）与 Hero 选择（进行中优先、其次下一项），与 macOS `AgendaTimelinePolicy` 一致 |
| `study/StudyScreen.kt` | 学习专注页（分段、专注卡、待办清单、最近记录、目标 Popover、常驻通知叶子；1Hz 时钟集中在 `FocusClockLeaf`） |
| `study/StudyStatistics.kt` | 统计与热力图（指标卡、24 周热力图、趋势 Bar+Line、学科环形，全部为纯派生计算） |
| `settings/MacSettingsDialog.kt` | 偏好设置窗口骨架与共享设置控件（`SettingsCard`/`SettingsInputRow`/`SettingsSegmentedControl` 等） |
| `settings/*SettingsPage.kt` | 通用、AI/ChatGPT、日历、通知、云同步、备份、关于分页；`CalendarSettingsView`、`TimetableAppearanceSheet`、`TimetableProfilesDialog` 分属各自 domain |
| `detail/CourseDetailBottomSheet.kt` | 课程/日程详情（宽屏锚定 Popover / 窄屏 BottomSheet、冲突/停课状态、操作按钮、删除/停课确认） |
| `import/ImportPreviewDialog.kt`、`ImportExportDialogs.kt` | 导入预览（合并/覆盖双策略）、粘贴 JSON、文件导入、导出内容弹窗 |

## 小组件层（`org.classflow.widgets`）

| 文件 | 职责 |
| --- | --- |
| `GlanceWidgets.kt` | 2×2 下节课、4×2 今日课程、4×4 周表（Smart XL 双栏/仅课程/聚焦周表）Glance 组件；字号随控件 `LocalSize` 缩放；WCAG 对比前景；Smart XL 左栏今日状态胶囊+后续提示，右栏仅课程比例周表/两小时刻度/整点网格线/当前红线 |
| `WidgetDisplayMode.kt` | `smart/coursesOnly/focusedGrid` 与 `auto/fullDay` 归一化、过滤、自动时间范围（最早≤08:00、最晚≥20:00，按 2 小时取整）、聚焦窗口纯逻辑 |
| `WidgetWeekLayout.kt` | 课程卡分带与并排 lane；`proportional=true` 以分钟线性坐标供 Glance 网格、刻度与当前时间线对齐 |
| `NextClassWidgetPlan.kt` | 下节课/进行中 2 槽位与下一次刷新边界（课程起止/午夜）及 15 分钟回退 |
| `NextClassWidgetRefresh.kt` | 三类小组件统一刷新与 AlarmManager 边界/15 分钟回退调度（无唤醒 RTC，无小组件时取消） |

## 性能与离线性约定

- 大型列表/投影用 `remember` 以数据版本为键缓存；当前周视图复用已投影的 `currentOccurrences`。
- 1 Hz 计时状态只在 `FocusClockLeaf` 读取（`FocusTimerSummary` 过滤秒数变化）；ViewModel 状态机保持纯函数，便于 `FocusTimerStateTest` 覆盖。
- 日程排序/Hero 选择集中在纯对象 `AgendaTimelinePolicy`，MainScreenHost 复用周投影结果；自定义壁纸采样解码限制最大 2048px，避免高分辨率原图内存峰值。
- 所有磁盘/网络 IO 在 `Dispatchers.IO` 或同步协程中执行；UI 层不直接做阻塞 IO。
- 弹窗统一 `GlassBackdropBlur`（Android 12+ 才启用，低版本自动降级），越界点击不关闭模态表单。

新增功能时：数据模型/解析放 `data/` 并配 JUnit 测试；跨端协议与同步放 `sync/`；页面状态提升到 `ClassFlowViewModel`/`MainScreenHost`；可复用 UI 放 `components/`；按 domain 新建文件而不是继续扩大 `MainActivity` 或单一 Screen 文件。
