# ClassFlow CachyOS 与 macOS UI 逐项对照

> 对照基线：`apps/macos/Sources/UI/**`、`apps/macos/Sources/App/MenuBarExtraController.swift`、
> `apps/macos/Sources/Storage/AppSettings.swift` 与 `apps/cachyos/ui/**`。
> 状态标签沿用 `AGENTS.md`：`[VERIFIED]` / `[UNVERIFIED]` / `[BLOCKED]`。

## 1. 主窗口与顶部工具栏

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `MainWindowView` 全宽画布 + 底部三标签 | `ui/MainWindow.qml` + `BottomTabBar.qml` | `[VERIFIED]` | 日程 / 课程 / 学习切换、快捷键、底部选中下划线一致 |
| 原生 macOS 交通灯 + 隐藏标题栏 | KDE/CachyOS 原生窗口装饰 | `[VERIFIED]` | 已移除自绘交通灯，关闭/最小化/最大化交给系统 |
| `WakeUpHeaderView` 周标题、日期副标题、周/日分段、操作图标 | `ui/toolbar/MainToolbar.qml` | `[VERIFIED]` | 40px 左边距、周次/日期/学期、周次弹层、添加/导入/导出/快捷功能 |
| `WakeUpQuickGridPopover` 六宫格 | 同文件内 quickMenu | `[VERIFIED]` | 上课时间、课表设置、事项管理、课表外观、小组件、夜间模式 |
| `WakeUpWeekPopoverView` 周次滑块、矩阵、学期卡片 | 同文件内 weekPopup | `[VERIFIED]` | 不透明粉蓝材质（避免 Wayland 无 blur 时透底）、顶部指示箭头、周滑块、5 列周次矩阵、当前周标记、大号学期方牌 |

## 2. 课表画布

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `TimetableGridView.expandedSections` 早/晚节次扩展 | `TimetableLayout::expandSections` + `AppState.effectiveSectionsModel` | `[VERIFIED]` | 早于首节、超出末节、晚于末节均自动扩展 |
| 月份/星期/今日日期头部 | `ui/timetable/TimetableGridView.qml` | `[VERIFIED]` | 今日日期使用 24×24 圆角徽标；暗色模式自动使用珊瑚色，与 macOS `DayHeaderView` 一致 |
| `SectionAxisView` 节次轴 | 同文件 | `[VERIFIED]` | “早/晚”特殊节次、起止时间、可隐藏时间 |
| Google Calendar 式重叠分栏 | `TimetableLayout::computeDayLayout` | `[VERIFIED]` | 真实时间区间决定分栏；相邻事件不再误拆成半宽 |
| 课程优先隐藏重叠日程 | `TimetableLayout` / `MenuBarTimelinePolicy` | `[VERIFIED]` | 停课、非本周、删除后自动恢复日程 |
| 当前时间线 | 同文件 | `[VERIFIED]` | 今日列圆点 + 横线，1 分钟级刷新 |
| 全天行 | 同文件 | `[VERIFIED]` | 有全天事项时显示，点击打开详情 |
| 空槽位添加 Popover | 同文件 `slotPopup` | `[VERIFIED]` | 添加课程 / 添加日程 |
| 空课表一键导入 | 同文件 | `[VERIFIED]` | 打开导入文件对话框 |
| 周/日视图、日视图左右切换、回到今天 | 同文件 | `[VERIFIED]` | 7 日选择条、左右按钮与“今”胶囊 |

## 3. 课程卡片

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `CourseCardView` 过去/本周/非本周透明度 | `ui/timetable/CourseCard.qml` | `[VERIFIED]` | `cardOpacity`、`nonCurrentWeekOpacityRatio` |
| 12 色语义色板 + Hex + 自动深色文字 | `Theme.qml` + CourseCard | `[VERIFIED]` | 亮度阈值 0.74，粉/青/灰等中间色优先使用白字；极浅色回退 deep shade |
| 标题/地点/教师/时间/备注/居中配置 | 同文件 | `[VERIFIED]` | 全部由 AppSettings 控制 |
| 停课/调课状态、冲突图标 | 同文件 | `[VERIFIED]` | 已补冲突三角提示 |
| 毛玻璃高光、圆角、虚线/同色边框 | 同文件 | `[VERIFIED]` | 虚线边框使用加粗描边近似；其余一致 |

## 4. 日程标签

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `TodayAgendaTimelineView` 日期标题、周次翻页与胶囊 | `ui/agenda/TodayAgendaView.qml` | `[VERIFIED]` | 第 N 周、前后周、回到今日 |
| 星期日期选择条 | 同文件 | `[VERIFIED]` | 7 日日期、选中/今日样式 |
| Hero 卡（即将开始/进行中） | 同文件 | `[VERIFIED]` | 背景取事项色，查看详情、地点/教师/节次 |
| 当日课程日程双栏 | 同文件 | `[VERIFIED]` | 时间、色条、日程/非本周标签、详情箭头 |
| 今日待办筛选与专注联动 | 同文件 | `[VERIFIED]` | 进行中/全部/已完成；新增一键专注按钮 |
| 周次选择弹层 | 同文件 | `[VERIFIED]` | 5 列矩阵、当前周圆点、蓝色选中 |

## 5. 学习 / 专注

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `StudyFocusView` 子标签 | `ui/study/StudyFocusView.qml` | `[VERIFIED]` | 专注时钟 / 统计与热力图 |
| 番茄钟 / 正向计时 | 同文件 + AppState FocusSession | `[VERIFIED]` | 模式切换改为独立分段点击区域；正向计时重启后可恢复 |
| 目标待办、圆环、时长胶囊、报价、开始/暂停/结算/重置 | 同文件 | `[VERIFIED]` | 圆环 1Hz 仅在运行态刷新 |
| 待办清单、过滤、关联课程、目标/番茄徽标 | 同文件 | `[VERIFIED]` | 行内开始/计时中/删除 |
| 最近专注记录 | 同文件 + `AppState.pomodoroRecordsModel` | `[VERIFIED]` | 最近 5 条，时长、模式、时间与清空历史 |

## 6. 专注统计

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| 四张统计卡 | `StudyFocusView` 统计页 | `[VERIFIED]` | 连续天数、累计天数、累计时长、任务完成率 |
| 26 周热力图 + 少/多图例 + 当日详情 | 同文件 + `AppState.focusAnalytics` | `[VERIFIED]` | 星期标签与格子行对齐 |
| 专注趋势洞察 | 同文件 Canvas | `[VERIFIED]` | 近 7 天 / 按周 / 按月切换，柱状 + 频次折线 + 空态 |
| 学科投入环形分布 | 同文件 Canvas | `[VERIFIED]` | 近7天/近30天/按年/全部切换；总投入、图例、百分比与分钟数 |

## 7. 偏好设置

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| 六分类胶囊导航 | `ui/settings/SettingsDialog.qml` | `[VERIFIED]` | 通用 / AI-MCP / 日历 / 通知 / 云同步 / 关于 |
| 长内容滚动 | `SlimScrollBar.qml` | `[VERIFIED]` | 可见细滚动条，支持拖动/滚轮/触控板 |
| 通用：主题、托盘、显示学习模块、快速定制、清空专注历史 | 同文件 | `[VERIFIED]` | 包括新增“显示学习/专注模块” |
| AI：本地 MCP 路径、Antigravity 配置、Waybar 片段 | 同文件 | `[VERIFIED]` | Linux 以 MCP 替代 macOS ChatGPT 隧道，未伪造隧道 |
| 日历：取消记录维护、日历名、默认提醒 | 同文件 | `[VERIFIED]` | 日历名用于 ICS `X-WR-CALNAME`，提醒用于新建日程默认值 |
| 通知：权限、课前提醒、每日简报、测试/更新/取消 | 同文件 | `[VERIFIED]` | 接入 D-Bus NotificationService |
| 云同步：WebDAV/S3、钥匙串、连接测试、两步同步、多端状态 | 同文件 | `[VERIFIED]` | 启动时同步 + 定时同步定时器真实接入 |
| 关于 | 同文件 | `[VERIFIED]` | 版本、技术栈、隐私原则 |

## 8. 课表外观与时间表

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `TimetableAppearanceSheet` 皮肤横向轮播 | `ui/settings/AppearanceDialog.qml` | `[VERIFIED]` | 默认/极光/星空/暖阳/薄荷/天空 |
| 纯色背景、壁纸、表头颜色、网格线、周六日 | 同文件 | `[VERIFIED]` | 原生 ColorDialog + FileDialog |
| 全部卡片参数滑杆/开关 | 同文件 | `[VERIFIED]` | 高度、圆角、透明度、字体、居中、边框等 |
| `TimetableProfilesSheet` 预设列表 | `ui/settings/TimetableProfilesDialog.qml` | `[VERIFIED]` | 单选、新建、编辑、删除 |
| `TimetableProfileEditSheet` 逐节时间 | 同文件编辑弹层 + `SemesterSectionsDialog.qml` | `[VERIFIED]` | 520×480 独立弹层：上课时间设置标题、当前课表副标题、快捷模板、逐节开始/结束时间、红色删除、保存并应用；课表管理可直接编辑当前学期节次 |

## 9. 事项管理与编辑

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `UnifiedEntityManagerSheet` 三标签、搜索 | `ui/dialogs/EntityManagerDialog.qml` | `[VERIFIED]` | 课程/日程/待办、计数与空态 |
| 课程卡片、学分、教师、时段、教室 | 同文件 | `[VERIFIED]` | 自定义周次压缩为 `11-16周` |
| 日程卡片、频率、日期范围、备注 | 同文件 | `[VERIFIED]` | 重复日程删除支持仅本次/以后/全部 |
| 待办卡片、关联课程、目标、截止 | 同文件 | `[VERIFIED]` | 编辑/删除/完成 |
| `CourseAddSheet` / `CourseEditSheet` 多时段 | `ui/dialogs/CourseEditDialog.qml` | `[VERIFIED]` | 500×600；FormRow plain 字段、全课程/仅临时调课双标签、多时段独立教师/教室/节次或具体时间、周次矩阵快捷操作、HSV 自定义取色面板 |
| `ScheduleItemCreateSheet` 日程/待办双模式 | `ui/dialogs/ScheduleItemDialog.qml` | `[VERIFIED]` | 480×580；页头内嵌日程/待办分段、标题/颜色、macOS 风格日历弹层、按节次或具体时间、自定义星期/周次矩阵、重复终止、地点/备注图标字段、来源日历；专注页可直接打开「新建专注待办」 |
| 待办编辑：关联课程、优先级、目标、周期、开始/截止 | 同文件 | `[VERIFIED]` | 时长快捷胶囊、开始/截止日历、自定义星期/周次、重复终止；关联课程同步 |
| 导入预览与学期管理 | `ImportPreviewDialog.qml`、`SemesterManagerDialog.qml`、`SemesterCreateDialog.qml` | `[VERIFIED]` | 导入预览 480×460；课表管理 600×440（上课时间/编辑/删除）；新建课表 440×340；嵌套编辑 420×280 |

## 10. 详情 Popover 与托盘伴侣

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `CoursePopoverView` 详情、冲突、停课、专注、编辑、删除范围 | `ui/timetable/CoursePopover.qml` | `[VERIFIED]` | 330pt 事项色半透明材质 + 底部箭头、三级删除、恢复/停课/临时调课；停课与删除走 macOS 风格确认弹窗（`ConfirmDialog.qml`） |
| `MenuBarCompanionView` 专注条/全天/已结束/进行中/下一项/稍后/底栏 | `ui/companion/TrayCompanionPopup.qml` | `[VERIFIED]` | 已结束/稍后抽屉滚动；进行中并发数、暂停、专注胶囊；空态横向卡片；底栏主按钮+添加/设置/退出 |
| 300px 紧凑弹窗 | 同文件 | `[VERIFIED]` | 宽度固定 300，动态高度上限 568；已结束/稍后抽屉内部滚动，未启用学习模块时隐藏专注入口；点击条目定位到主课表对应事项 |

## 11. 视觉材质与字体

- 主窗口使用 CachyOS/KDE 原生窗口装饰，内容区采用 macOS 排版密度。
- 浮动菜单、周次弹层、课程/日程详情使用半透明渐变材质与柔和阴影；长内容统一使用右侧 `SlimScrollBar`。
- 编辑器使用 `FormRow` 行式布局（左标签、右控件、分隔线）；课程/日程标题与备注使用无边框 plain 字段，选择器保留 macOS 蓝色圆形下拉箭头。
- 课表每节高度严格采用 `gridHeight`（默认 64）并纵向滚动，不再压缩全部节次以适配窗口。
- 内置 Inter 字体（OFL）作为 SF Pro 的替代，中文回退 Noto Sans CJK。
- 新增 macOS 风格 `ConfirmDialog`、HSV `ColorPickerDialog` 与日历 `DatePickerField`（月/年快速切换与十年年份网格）；Sheet 打开时以 18% 遮罩压暗主视图，嵌套面板再叠加一层。
- 课程/日程/待办文本字段支持历史建议下拉，减少重复输入；靠近窗口底部的字段会向上展开，点击表单空白会失焦并关闭建议。

## 12. 有意保留的差异

- 主窗口装饰使用 KDE/CachyOS 原生窗口，不复制 macOS 交通灯。
- macOS 的 ChatGPT Tunnel 在 Linux 以本地 MCP + Antigravity/Waybar 替代，不伪造不可用能力。
- 桌面小组件按 Linux 方式展示为 Waybar/托盘伴侣预览，而不是 macOS WidgetKit。
- 字体使用 Noto Sans CJK 作为 SF Pro/PingFang 的系统级替代。
- 托盘弹窗位置受 Wayland 合成器约束，无法精确锚定状态栏图标。
- KWallet/GNOME Keyring、真实 S3/WebDAV 账号、Hyprland SNI 点击仍为 `[UNVERIFIED]`。

---

## 13. macOS Build 27–49 迭代变更总览与 CachyOS 双端对齐清单

> 2026-12-11 至 2026-12-14 期间，macOS 端围绕 **通知系统、App 级专注体验、性能/内存/耗电、稳定性 Bug、桌面小组件统一、跨天/跨周实时翻转、深链自动定位与全应用 UI 统一** 连续完成了 Build 27–49 迭代；全部 48 屏最新界面视觉参考见 [`docs/showcase/macos/README.md`](showcase/macos/README.md)（同步提供 Release 附件 `ClassFlow-1.2.0-macOS-Showcase.zip`），供 CachyOS 端逐项对齐双端体验。

| 模块 | macOS Build 27–37 核心改动 | 对应 CachyOS 待同步文件 / 模块 |
| :--- | :--- | :--- |
| **1. 课前与日程通知升级** | 课前提前 + 准点二次提醒、全天日程指定时间触发、未单独配置的旧日程兜底 vs 显式静音、待办截止与早间每日摘要（课程+日程+待办）、10 项提示音试听与保存、修复开机前日期（`now < semester.startDate`）越界崩溃、通知排期迁移至 App 级生命周期与休眠唤醒/跨日恢复、`Info.plist` alert 样式 | `apps/cachyos/platform/NotificationService.{h,cpp}`、`apps/cachyos/core/models/AppSettings.h`、`apps/cachyos/core/engine/WeekCalculator.cpp`、`apps/cachyos/ui/settings/SettingsDialog.qml` |
| **2. 通知直达课表与悬浮提醒卡** | 非抢焦点磨砂悬浮提醒卡（支持“查看 / 推迟 5 分钟 / 关闭”首击直达与防重复去重）；点击系统通知或浮窗“查看”后统一路由至 **课程** Tab，自动切换对应教学周并紧邻该卡片弹出详情（即使日程与课程重叠也会在选中态保留展示用于锚定弹窗） | `apps/cachyos/app/AppState.{h,cpp}`、`apps/cachyos/platform/NotificationService.cpp`、`apps/cachyos/ui/MainWindow.qml`、`apps/cachyos/ui/timetable/TimetableGridView.qml` |
| **3. App 级专注与桌面/托盘联动** | 专注倒计时升级为 App 级生命周期（切页/关主窗后台自动结算、写记录并严格单次通知，彻底取消离线兜底防双响）；新增桌面悬浮迷你专注胶囊（记忆位置、`✕` 仅本次隐藏不改偏好）；记忆 `preferredFocusMode` / `preferredFocusMinutes`；正向计时暂停后保留「继续 / 结算 / 重置」；计时环与托盘伴侣内展示“已专注 / 剩余”双指标 | `apps/cachyos/core/models/FocusSession.h`、`apps/cachyos/core/models/AppSettings.h`、`apps/cachyos/app/AppState.{h,cpp}`、`apps/cachyos/ui/study/StudyFocusView.qml`、`apps/cachyos/ui/companion/TrayCompanionPopup.qml`、`apps/cachyos/platform/WaybarStatusFormatter.cpp` |
| **4. 性能、内存与耗电优化** | ① `AppState.save()` 域指纹去重（纯外观修改免重排通知/Widget/投影）+ App 运行期改为串行异步合并落盘（`CoalescingDatabaseWriter`，退场与云同步前 `flushPendingSaves()`）；② 新增纯整数 `FastISODate`（日程周投影 6×–10× 提速），全项目热路径 `DateFormatter` 静态缓存；③ 壁纸限幅 2048px、移除全窗 `.drawingGroup` 离屏纹理与 `GeometryReader`，切回预设/纯色时即时释放壁纸缓存，卡片移除每张阴影改轻量高光；④ 空闲自适应长间隔休眠（带 `tolerance`）、隐藏即停 1Hz 刷新 | `apps/cachyos/core/utils/DateUtils.{h,cpp}`、`apps/cachyos/core/engine/CalendarEventProjector.cpp`、`apps/cachyos/app/AppStateSyncIO.cpp`（已有异步落盘队列，可补齐投影层纯整数快路径与域指纹去重）、`apps/cachyos/platform/WallpaperCache.cpp`、`apps/cachyos/ui/components/WallpaperBackground.qml` |
| **5. 课表日/周视图与日程顶栏统一** | 课表日视图与周视图彻底复用同一套顶部表头（`timetableHeaderRow` + `timetableDayHeaderCell`，同左轴双行月份与圆角日期徽章，删除日视图冗余 `<` `>`）；主工具栏移除 `<` `>` 步进按钮，保留「本周 / 今天」胶囊于分段右侧；日程页将「回到今日」与 7 日星期栏同置顶部右侧单行排版；详情 Popover 智能分边贴卡弹出 + `2pt` 选中描边；空待办按钮直开待办模式、日程/待办行悬停反馈 | `apps/cachyos/ui/timetable/TimetableGridView.qml`、`apps/cachyos/ui/timetable/CoursePopover.qml`、`apps/cachyos/ui/toolbar/MainToolbar.qml`、`apps/cachyos/ui/agenda/TodayAgendaView.qml` |
| **6. 设计系统统一与冗余清理** | 新增 `ClassFlowDesignSystem.swift`（`ClassFlowDesign`、`.classFlowPill`、`.classFlowCard`、`.classFlowInnerRow`、`.classFlowFormCard`、`ClassFlowSheetHeader`、`ClassFlowFormHeader`）；底部悬浮磨砂胶囊导航栏；全主 Tab、弹窗表单、偏好设置与桌面小组件收敛至系统强调色替代局部硬编码 `#FF5A5F`；重做「关于」页动态读版本号；移除 4 个未引用的历史遗留视图并补齐触控板滑动复位与 `.contentShape` 热区 | `apps/cachyos/ui/Theme.qml`、`apps/cachyos/ui/components/*`、`apps/cachyos/ui/dialogs/*`、`apps/cachyos/ui/settings/SettingsDialog.qml` |
| **7. 数据安全与编辑保真** | `SyncEngine` 修复单双周/分教室时段被误合并并停止保存期破坏性合并；`LocalDatabase` 解码失败自动隔离备份（`database.corrupted.<ts>.json`）；修复待办重复规则丢失、编辑日程重置重复次数/非重复日程污染截止日期、单双周课程回显覆盖、删除重复日程/清空专注历史写墓碑防复活，以及 `WeekCalculator` 非法开学日防崩 | `apps/cachyos/core/sync/SyncEngine.cpp`、`apps/cachyos/core/storage/LocalDatabase.cpp`、`apps/cachyos/ui/dialogs/CourseEditDialog.qml`、`apps/cachyos/ui/dialogs/ScheduleItemDialog.qml`、`apps/cachyos/ui/dialogs/EntityManagerDialog.qml` |
| **8. 极低功耗与零冗余重绘（Build 38）** | ① `AppState` 窗口遮挡/隐藏监听并在不可见时停表 60s/1s `TimelineView` 且释放瞬态周缓存；② 禁用菜单栏倒计时即停 ticker（0 唤醒）、夜间/空闲休眠至 6 小时、滚动通知刷新放宽至 4 小时；③ 菜单栏弹窗关闭态零计时唤醒；④ `CoalescingDatabaseWriter.flushAsync()` 消除异步读盘竞态；⑤ `FocusLiveClockView` 与统计图三子视图/悬停局部隔离、`LazyVStack` 全量懒加载、`CourseCardView` `Equatable` 窄切片、去除通用卡片阴影；⑥ 修复专注模式切换未落盘与休息阶段挂钟对齐 | `apps/cachyos/app/AppState.{h,cpp}`、`apps/cachyos/ui/MainWindow.qml`、`apps/cachyos/ui/companion/TrayCompanionPopup.qml`、`apps/cachyos/ui/study/StudyFocusView.qml`、`apps/cachyos/ui/study/StudyStatsPanel.qml`、`apps/cachyos/ui/timetable/TimetableGridView.qml` |
| **9. 单实例防重窗、Canvas 空槽、惰性页签与直浮胶囊（Build 39）** | ① 主场景改为单实例 `Window` + 禁用窗口恢复、Dock 重开单窗门禁、严格过滤已关闭僵尸窗并在主窗激活时回收重复窗，偏好设置统一走原生设置窗（非模态 sheet）防无法关闭；② 课表每列改用单 `Canvas` + 单 `.onContinuousHover` / 点按定位替代 84+ 独立空槽 Button/Popover；③ 主页三标签与设置六分类改为首次访问惰性创建 + 隐藏保活 `ZStack`（切换零卡顿且隐匿页零 `TimelineView` 唤醒）；④ 消除通知/日历设置双次 `usernoted` IPC 与冗余落盘，统计热力图改用 `FastISODate` 纯整数运算；⑤ 移除底部全宽占位条，直接将「日程 / 课程 / 学习」`.regularMaterial` 胶囊悬浮在内容底端（留出 72–76pt 滚动余量） | `apps/cachyos/ui/MainWindow.qml`、`apps/cachyos/ui/components/BottomTabBar.qml`、`apps/cachyos/app/AppState.{h,cpp}`、`apps/cachyos/ui/timetable/TimetableGridView.qml`、`apps/cachyos/ui/settings/SettingsDialog.qml`、`apps/cachyos/ui/study/StudyStatsPanel.qml` |
| **10. 关窗后台服务常驻、进一步降醒与完整视觉基准库（Build 40）** | ① `applicationShouldTerminateAfterLastWindowClosed -> false` 保障关闭主窗口后通知/浮窗/专注计时/悬浮胶囊/托盘/MCP/隧道与云同步全程后台保活；② 无头后台自动释放壁纸解码位图，隐藏菜单栏时有期限专注直接睡眠到完成时刻、正向计时零轮询，离开「学习」页停表 1Hz 专注圆环；③ 新增 `--export-showcase` 导出全 app 5 大类真实视觉截图与对照索引 (`docs/showcase/macos/README.md`) | `apps/cachyos/app/ClassFlowApplication` / `MainWindow.qml`（关窗最小化托盘与 `classflow-notify.service` 对齐）、`apps/cachyos/platform/WallpaperCache.cpp`、`apps/cachyos/ui/study/StudyFocusView.qml`、`docs/showcase/macos/README.md` |
| **11. 桌面小组件全面重设计、日程样式统一与紧凑偏好设置（Build 41–46）** | ① 删除重复目录，桌面 `.appex` 与应用内预览统一由 `Sources/Widgets/` 单一真源编译，新增 ExtraLarge 巨幕周课表（智能双视图 / 仅课程 / 聚焦周表 3 模式 + `auto/fullDay` 轴）并与主窗“课程”顶栏一致；② 主窗与周小组件课程优先屏蔽同槽冲突日程，日程统一采用淡色背景+左侧 3pt 强调竖条；③ 偏好设置窗口收紧至与 CachyOS 对齐的 `530×530` 顶部居中胶囊分类栏，通用页恢复「显示学习 / 专注模块」开关并统一表单卡片，Widget 预览弹层扩至 `640×640` | `apps/cachyos/ui/settings/SettingsDialog.qml`、`apps/cachyos/ui/timetable/CourseCard.qml`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/` |
| **12. 深层次性能/能耗重构、深色对比度修复与工程模块化（Build 47）** | ① `CalendarEventRecurrence` 增加 `fromDay` 跳过非计数历史日程，`FastISODate`/`SharedFormatters` 全热路径缓存格式器，`CalendarAlertPlan`/`CourseNotificationPlan` 按周批量投影；② `MenuBarTimelinePolicy` 拆分为 `materializeDay` 天级缓存 + O(N) `partition`；③ 接入 `NSWorkspace` 关屏休眠门控与系统低电量自动同步降频，专注提醒改 `upsert`/`cancel` 定向快路径，壁纸 `24MB` 内存警告主动释放，`TunnelManager` 共享 `URLSession` + 60s 就绪探测 + 指数退避；④ 修复深色今日角标 `#E86C62`、浅色槽高亮对比度、深色非本周卡片文字及 `SettingsView` 深色窗背景；⑤ 拆分 `AppState+*.swift`、布局/统计/图库子模块，补充核心/菜单栏/专注快路径单测至 80+165 项、Showcase 扩至 48 屏并新增 [`MACOS_MAINTENANCE.md`](MACOS_MAINTENANCE.md) | `apps/cachyos/core/engine/CalendarEventProjector.cpp`、`apps/cachyos/app/AppState*.cpp`、`apps/cachyos/platform/WallpaperCache.cpp`、`docs/MACOS_MAINTENANCE.md` |
| **13. 小组件深链滚动定位、跨周零点翻转与全链路性能/结构化（Build 48–49）** | ① `TimetableGridView` 启用 macOS 15 `.scrollPosition` + `TimetableScrollRequest`（含隐藏周末兜底），小组件点击晚间课程/日程自动滚动居中展示并贴卡弹窗；② `WidgetTimelinePayload` 预打包 `nextWeekNumber`/`nextWeekSchedule`，`upcomingTransitionDates` 恒定安排次日 `00:00` 刷新并由 `recomputeLivePayload` 在周日→周一零点离线晋升下周课表，主 App 接入 `handlePotentialDayRollover`；③ `S3/WebDAVStorageProvider` 共享 `URLSession`，`SyncEngine` 拆分为 3 模块 + 前缀序号跳过 + `lastPublishedStateFingerprint` 防空闲乒乓，取消 `AppState+CloudSync` 同步前主线程磁盘阻塞与 `LocalDatabase.sortedKeys`；④ 悬浮胶囊合并为单一 `store.isDisplayAwake` 门控 1Hz `TimelineView`，统计趋势图改 `Canvas`，菜单栏伴侣关闭态返回空视图；⑤ 抽出 `ScheduleRecurrenceSection`、`ScheduleEventFormView`/`TaskFormView`、`TodayAgendaSubviews`、`StudyFocusSubviews`、`MenuBarCompanionSubviews`、`UnifiedEntityRows` 与 `WeekScrubberSlider`/`SemesterCardStrip`，统一 `.windowBackgroundColor` 与高对比强调色（单测扩至 81+169 项） | `apps/cachyos/core/sync/SyncEngine.cpp`、`apps/cachyos/ui/timetable/TimetableGridView.qml`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/`、`apps/cachyos/ui/dialogs/*` |
| **14. 小组件高度感知排版、潜藏 Bug 加固与模块拆分（Build 50）** | ① 周课表小组件移除 `height >= 44 ? 2 : 1` 硬编码行数，改由 `WidgetWeekLayoutEngine.gridCardTypography` 按卡片高度/列宽/类型/footer 预算动态输出 1–9 行标题与缩放系数；行数严格向下取整避免幽灵行，footer 挤占标题时优先标题（去掉 footer 能多显示标题行即隐藏 footer），Small 倒计时角标改 `N分后`；② WidgetKit 多条目时间线统一传 `entry.date`，视图不再直读 `Date()`；③ `WebDAVStorageProvider` 递归 MKCOL 建目录并消除 pathPrefix 双前缀，`SyncEngine` 上传批次快照保证上传期间新操作不丢失且不被误写进 `latestRevisionFile`，`ZipArchive` 补 EOCD/中央目录/本地头边界与 128MB 解压上限，`WeekCalculator` 去 force unwrap；④ 拆分 `WidgetModels`/`WidgetDataStore`/`WidgetWeekLayoutEngine`/`WidgetWeekGridView`，统计图拆为 `FocusTrendChartCard`/`SubjectDonutChartCard`/`FocusHeatmapCard`，课程表单抽出 `CourseFormComponents`（单测扩至 87+176 项） | `apps/cachyos/platform/WidgetDataFormatter.cpp`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/main.qml`、`apps/cachyos/core/sync/WebDAVStorageProvider.cpp`、`apps/cachyos/core/sync/SyncEngine.cpp`、`apps/cachyos/core/io/ZipArchive.cpp` |
| **15. 课程优先通知过滤（Build 51 / Android 28）** | ① 通知规划复用画布同一套时间/节次重叠规则：同一天与当前周课程重叠的定时日程不再生成日程提醒；全天、相邻、跨天与空闲时段日程保留；② 每日行程概览同步排除冲突日程；③ Android `ReminderPlan` 接入同一规则；macOS 测试 180 项、Android app 91 + adapter 2 项通过；CachyOS `NotificationService.cpp` 源码已同步同一过滤规则并补充 C++ 测试（本机无 Qt6/KF6 未能编译，`[UNVERIFIED]`） | `apps/cachyos/platform/NotificationService.cpp`、`apps/cachyos/platform/NotificationService.h`、`apps/cachyos/tests/test_m4_platform_ui.cpp` |
| **16. 小组件紧凑头部与高卡片字号（Build 52）** | ① `WidgetWakeUpHeaderBar` 改为单行（周次/星期 + 内联日期范围/学期 + 状态胶囊），日表头徽章 15–16pt、月列与间距收紧；② 三个 Widget 配置启用 `.contentMarginsDisabled()`，真实组件与 Showcase 预览统一 12pt 内边距，把高度还给课表网格；③ 高卡片标题字号在 52/70pt 分档放大并同步 footer 字号（macOS 测试 180 项通过；CachyOS Plasma 小组件 `main.qml` 已同步紧凑间距与按卡片高度自适应字号，`[UNVERIFIED]` 待 Qt6 环境验证） | `apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/main.qml`、`apps/cachyos/platform/WidgetDataFormatter.cpp`
| **17. 巨幕智能双视图去重头部与智能列表收紧（Build 53）** | ① `WidgetWeekGridView.showsHeaderBar=false` 让 ExtraLarge Smart 右栏复用左侧日期 + 周次标题，直接进入星期/日期行并增加网格可用高度；② 双栏间距 11→9pt、左栏 244→232pt、列表行距与内边距收紧；③ Large 智能列表同步收紧头部/星期条/列表间距（macOS 测试 180 项通过；CachyOS Plasma 小组件无对应双栏布局，仅同步紧凑间距与自适应字号） | `apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/main.qml`、`apps/macos/Sources/Widgets/WeekOverviewWidgetView.swift`、`apps/macos/Sources/Widgets/WidgetWeekGridView.swift` |
