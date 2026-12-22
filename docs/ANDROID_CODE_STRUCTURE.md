# Android 客户端代码结构（build 99）

Android 端按平台无关的数据/业务层、状态层和 Compose UI 层拆分，目录语义与 macOS/CachyOS 的 domain 对齐，便于后续按功能添加模块。

## 数据与业务层（`org.classflow.data` / `org.classflow.sync` / `org.classflow.widgets` / `org.classflow.notifications` / `org.classflow.calendar` / `org.classflow.automation`）

| 目录 | 职责 | 对应 macOS/CachyOS |
| --- | --- | --- |
| `data/model/DomainModels.kt` | `Semester`、`Course`、`CourseSchedule`、`CalendarEvent`、`ScheduleException`、`StudyTask`、`FocusRecord` 等共享模型 | `packages/core-engine/.../Models` |
| `data/local/CourseDataManager.kt` | SharedPreferences JSON 单一事实源（课程/日程/学期/节次/例外/待办/专注记录/墓碑）；严格解码入口供备份导入校验、非严格入口逐元素跳过坏条目对齐 Swift resilient decode；Swift 参考日期/优先级/createdAt/updatedAt 兼容 | `Core` 存储 + AppState 持久化 |
| `data/local/JsonExtensions.kt` | 内部 `optNullableString` 等 JSON 读取辅助：避免 Android `org.json` 将显式 `null` 转成字面量 `"null"`，统一课程/日程/待办/例外/专注记录解码 | `Codable` 可选字段语义 |
| `data/local/WeekPatternRules.kt` | 周次模式纯规则：ALL/ODD/EVEN 只受 startWeek/endWeek 约束，CUSTOM 使用 customWeeks；`canonicalize` 对齐 Swift `WeekPattern` | `Core/Models/WeekPattern.swift` |
| `data/local/SyncMergeRules.kt` | 同步合并纯规则：同 UUID 课表原位更新、重叠课表防误合并、任务 updatedAt 字段级合并与单调进度、课程/日程元数据合并 | `SyncEngine+Merge.swift` |
| `data/local/OpenFormatCourseImporter.kt` | AISchedule / WakeUp / 课程数组解析（分组同名课程、课表节次、周次、学分与安全钳制） | `OpenFormatCourseImporter.swift` |
| `data/local/TimelineProjection.kt` | 周实例投影；冲突检测只作用于课程实例并按日期分组（与 macOS `TimelineEngine` + `ConflictDetector` 一致，日历日程不参与冲突标记） | `Engine/TimelineEngine.swift` + `ConflictDetector.swift` |
| `data/local/CalendarEventProjection.kt` | 日程重复/例外/跨天投影（`timeMode`、`endRepeat*`、`excludedDates`） | `Engine/CalendarEventProjector.swift` |
| `data/local/TaskRecurrence.kt` | 待办重复规则：startDate → dueDate → createdAt 锚点、自定义星期/周次、终止次数递减（缺 count 即终止）、稳定 SHA-256 后继 UUID（含 due 时间后缀）；createdAt 锚点使用设备本地时区 | `Core` 任务重复逻辑 |
| `data/local/ClassFlowBackupManager.kt` | `.classflow` v1/v2 ZIP 打包/校验解析（可选 studyTasks/focusRecords/dailyMinutes/timetableProfiles 扩展条目与独立 extrasChecksum，核心六条目兼容）、ICS 生成/解析 | `ImportExport/ClassFlowBackup.swift`、`ICSImporter/Exporter` |
| `data/local/ClassFlowImportPlanner.kt` | 导入合并/覆盖的纯数据计划（合并保留 ID/排除日期；覆盖生成墓碑；v1 保留日历事件） | `commitClassFlowImport` |
| `data/local/SettingsManager.kt` | AppSettings JSON、BYOC 同步凭据（Android Keystore / EncryptedSharedPreferences，带旧明文迁移）、首选专注模式/时长、设备 ID/同步序列 | `AppSettings.swift` + Keychain |
| `data/local/ScheduleMutationCoordinator.kt` | 本次/本次及以后/整学期调课与删除协调；`truncateBefore` 按 ALL/ODD/EVEN/CUSTOM 计算剩余活跃周并规范化周模式 | `AppState+Timetable.swift` mutation scopes |
| `data/local/WidgetDataManager.kt`、`widgets/` | Glance 小组件数据、周视图布局、显示模式/时间轴范围、刷新；`peekWidgetData` 提供只读缓存给设置预览，预览从真实课表构建且不在组合期写快照；`WidgetPalette.kt` 提供 Glance 与预览共用的 Apple 中性调色板（容器/文字/分隔/日列轻底/网格线/徽章/状态色）；`LargeWeekTimetableWidget.kt` 为 4×4 周课表 (L)，`GlanceWidgets.kt` 含 2×2 下节 / 4×2 今日 / 独立 6×4 巨幕周表 (XL) | `WidgetTimelinePayload` / WidgetKit 对应逻辑 |
| `sync/` | `FullSyncManager` + WebDAV/S3 provider，`devices/{deviceId}` snapshot/revision/manifest、tombstone、幂等合并 | `core/sync` + `AppState+CloudSync.swift` |
| `notifications/` | `ReminderPlan`/`ReminderModels`/`ReminderSettings`/`ReminderScheduler`/`ReminderAlarmChanges`/`FocusNotificationController`：课程（课前+准点）/日程/全天/待办/每日摘要、提示音渠道、贪睡动作、分类队列；倒计时边界独立 Alarm 只刷新状态通知且 Receiver 正确分派、倒计时目标用 LocalDate/LocalTime 绝对时间；专注会话带会话 ID/墙钟锚点持久化、完成闹钟与常驻通知开关解耦并在开机/改时区后重排、外部完成/后台结算结果持久化去重、清理旧常驻通知、顶部条数据源 | `Reminders` / `NotificationService` / `FocusFloatingHUD` / 菜单栏伴侣对应逻辑 |
| `calendar/` | 系统日历 `CalendarContract` 同步：`CalendarSyncRules` 负责稳定映射键/学期时区时间戳/全天 UTC 零点与次日互斥结束/含 calendarId 的内容哈希，仅同步当前周有效实例、按学期隔离映射，目标日历改名时迁移旧事件并同步提醒，逐项异常保护返回部分失败并保留映射避免重复；调度/同步时间统一使用设备本地时区，仅 ICS 交换保留学期时区 | `CalendarService`（EventKit 对应物） |
| `automation/` | 本设备独立的 ChatGPT MCP 服务（4 工具、Tunnel、前台服务、加密密钥） | 独立于 macOS 凭据的 Android 专属实现 |
| `hyperos-adapter/` | HyperOS 公开能力适配（Super Island `[BLOCKED]`，不伪造悬浮窗） | 平台专有隔离 |
| `data/security/` | Keystore 加密辅助 | macOS Keychain 对应物 |

## 状态层（`org.classflow.ui.state`）

- `ClassFlowViewModel`：持有业务列表与 `SavedStateHandle` 导航/选择状态，负责导入导出后的 `reloadAllAsync`（IO 读取快照、合并 stored/派生 `dailyMinutes`、保留恢复周次）、待办/日程/课程的保存与墓碑、active 学期节次同步、同步/提醒/小组件刷新链路；后台通知动作前按墙钟补算专注计时。
- `FocusTimerState`：纯不可变专注计时状态机（模式、阶段、时长 1–360、秒数、目标待办、sessionId），`FocusTimerSummary` 提供不含秒数变化的低频摘要；`ClassFlowViewModel` 提供带 tombstone 的例外删除/覆盖辅助，以及专注新建任务的 `createdAt/updatedAt` 时间戳。
- 计时器 1 Hz 更新通过 `syncFocusTicker()` 驱动 ViewModel 状态；Compose 侧通过 `timerStateProvider` + `derivedStateOf { summary() }` 把每秒读取限制在 `FocusArenaCard` 时钟叶子内，任务列表、记录与统计图表不会随秒数重组；未开启常驻专注通知时不创建每秒通知更新。

## UI 层（`org.classflow.ui`）

| 文件 | 职责 |
| --- | --- |
| `MainActivity.kt` | Activity 入口（`singleTop`，旋转/分屏/密度/uiMode 由 `configChanges` 交给 Compose 自适应）、edge-to-edge、窗口 SizeClass、通知/小组件 Intent 跳转（缺失 tab extra 时保持当前页）、主题与 `MainApp` 组合根 |
| `MainScreenHost.kt` | 应用主状态宿主：当前/目标周投影（当前周复用，避免重复计算）、周/日/学期派生数据、导入/导出在 IO 协程解析与生成、同步/启动自动同步循环、小组件推送、全部弹层开关与回调；`LocalMacPopoverAnchor` 覆盖所有弹层 |
| `navigation/AdaptiveAppShell.kt`、`components/AdaptiveLayout.kt` | Compact 底栏 / Medium+Expanded（横竖屏）统一悬浮胶囊自适应壳与页面双栏判定；已移除竖屏 NavigationRail |
| `components/` | `FrostedGlass`（Android 12+ 弹窗真实模糊与玻璃材质）、`MacPopover`（锚定非模态 Popover 定位）、`DateTicker`（跨午夜自动刷新今天/周次）与 `ui/AppForeground`（前后台门控分钟/专注 ticker）、`WeekMatrixPicker`、颜色选择器、日期时间选择器、`GoogleCalendarColorPicker` 等共享控件 |
| `theme/ContrastColors.kt` | 共享 `Color.preferredForeground()`（WCAG 相对亮度 gamma 2.4、阈值 0.179，黑 88%/白），供课表卡片/表头/全天行/日程 Hero 与测试复用 |
| `components/SectionCardSegment.kt` | `Modifier.sectionCardSegment()`：为 LazyColumn 中分段卡片绘制首尾圆角与连续侧边发丝线，供 Study/Agenda 任务/课程逐项虚拟化复用 |
| `ui/state/DraftSavers.kt` | `Course/CalendarEvent/StudyTask/TimelineItem/TimetableProfile` 的 `rememberSaveable` Saver，配合表单字段让编辑弹窗与时间表编辑跨进程恢复 |
| `timetable/TimetableScreen.kt`、`timetable/WeekGridColumns.kt` | 周/日课表网格、全天行、重叠 lane、冲突徽章（仅课程间冲突）；窄窗按 88dp×字体缩放最小列宽横向滚动并在表头/全天行/网格间同步（宽度充足时 7 日满铺） |
| `timetable/WakeUpHeaderView.kt` | 课表/日程顶栏（周次标题、日期条、周切换、工具按钮） |
| `timetable/QuickActionSheets.kt` | 节次时间编辑、时间表设置、WebDAV/S3 设置、课程列表入口等快捷弹层 |
| `timetable/EntityManagerDialog.kt` | 事项管理（课程/日程/待办三 Tab、搜索、行操作、删除确认；列表为带稳定 key 的 `LazyColumn`） |
| `timetable/WidgetsAndAppearanceDialogs.kt` | 课表外观设置与桌面小组件设置/实时预览（`buildWidgetPreviewModel` 读取真实课表，无数据回退示例） |
| `timetable/ScheduleAddDialog.kt` + `ScheduleFormLogic.kt` | 统一日程/待办/专注待办创建编辑弹窗；纯映射/校验/默认值规则在 `ScheduleFormLogic` |
| `timetable/CourseAddDialog.kt`、`CourseEditDialog.kt` | 添加课程、编辑课程与临时调课 |
| `agenda/AgendaScreen.kt` | 今日日程（Hero、七日条、课程日程列、学期待办列、周选择 Popover；投影可复用 MainScreenHost 结果；Hero 分钟 ticker 局部化） |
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
| `GlanceWidgets.kt` | 2×2 下节课、4×2 今日课程、4×4 周表（Smart XL 双栏/仅课程/聚焦周表）Glance 组件；字号随控件 `LocalSize` 缩放；WCAG 对比前景；Smart XL 左栏今日状态胶囊+后续提示，右栏仅课程比例周表/两小时刻度/整点网格线/当前红线；引导线/刻度/今日行按 ≤10 子项分块避免 Glance 截断；`fullDay` 动态 06:00–24:00 |
| `WidgetDisplayMode.kt` | `smart/coursesOnly/focusedGrid` 与 `auto/fullDay` 归一化、过滤、自动时间范围（最早≤08:00、最晚≥20:00，按 2 小时取整）、聚焦窗口纯逻辑 |
| `WidgetWeekLayout.kt` | 课程卡分带与并排 lane；`proportional=true` 以分钟线性坐标供 Glance 网格、刻度与当前时间线对齐 |
| `NextClassWidgetPlan.kt` | 下节课/进行中 2 槽位与下一次刷新边界（课程起止/午夜）及 15 分钟回退 |
| `NextClassWidgetRefresh.kt` | 四类小组件统一刷新与 AlarmManager 边界/15 分钟回退调度（无唤醒 RTC，无小组件时取消）；`WidgetDataManager.computeDataFingerprint` 使课表/学期/例外变化后即使 UI 关闭也重建缓存 |

## 性能与离线性约定

- 大型列表/投影用 `remember` 以数据版本为键缓存；当前周视图复用已投影的 `currentOccurrences`。
- 1 Hz 计时状态只在 `FocusClockLeaf` 读取（`FocusTimerSummary` 过滤秒数变化）；ViewModel 状态机保持纯函数，便于 `FocusTimerStateTest` 覆盖。
- 日程排序/Hero 选择集中在纯对象 `AgendaTimelinePolicy`，MainScreenHost 复用周投影结果；自定义壁纸采样解码限制最大 2048px，避免高分辨率原图内存峰值。
- 所有磁盘/网络 IO 在 `Dispatchers.IO` 或同步协程中执行；UI 层不直接做阻塞 IO；`reloadAllAsync()` 在 IO 读取快照后回主线程应用，粘贴 JSON 解析在 `Dispatchers.Default`；导出内容先写 `cacheDir/pending_exports` 临时文件并用 `rememberSaveable` 保存路径，Activity 重建后仍可完成 SAF 写入（深链目标由 `onSaveInstanceState` 保留）；壁纸亮度检测异步计算；弹窗锚点坐标用普通 `ConcurrentHashMap` 避免每帧 Snapshot 写入。
- Release 构建启用 R8（`isMinifyEnabled`）与 `isShrinkResources`，配合 `proguard-rules.pro` 保留 Room/Glance/数据模型/同步类；APK 约 3.8MB。
- 弹窗统一 `GlassBackdropBlur`（Android 12+ 才启用，低版本自动降级），越界点击不关闭模态表单。
- 材质遵循 macOS `regularMaterial`/`ultraThinMaterial`：底部胶囊与 `glassPill` 使用平铺半透明色 + 发丝边（不再叠加白色 `glassSheen` 渐变）；自定义壁纸用整图+scrim 计算的 `isWallpaperDark` 决定页头 ink/胶囊/系统栏极性。
- 加密凭据 prefs（`classflow_sync_prefs_secure`、`classflow_chatgpt_private`）通过 `data_extraction_rules.xml`/`backup_rules.xml` 排除出云备份与设备迁移；`SettingsManager` 缓存同步凭据内存草稿，`AndroidAutomationStore` 与 `CourseDataManager` 共享监视器并在提交前校验基线避免覆盖并发编辑。

新增功能时：数据模型/解析放 `data/` 并配 JUnit 测试；跨端协议与同步放 `sync/`；页面状态提升到 `ClassFlowViewModel`/`MainScreenHost`；可复用 UI 放 `components/`；按 domain 新建文件而不是继续扩大 `MainActivity` 或单一 Screen 文件。
