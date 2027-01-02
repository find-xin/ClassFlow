# ClassFlow CachyOS 与 macOS UI 逐项对照

> 对照基线：`apps/macos/Sources/UI/**`、`apps/macos/Sources/App/MenuBarExtraController.swift`、
> `apps/macos/Sources/Storage/AppSettings.swift` 与 `apps/cachyos/ui/**`。
> 状态标签沿用 `AGENTS.md`：`[VERIFIED]` / `[UNVERIFIED]` / `[BLOCKED]`。

## 1. 主窗口与顶部工具栏

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `MainWindowView` 全宽画布 + 底部三标签 | `ui/mainwindow/MainWindow.qml` + `BottomTabBar.qml` | `[VERIFIED]` | 日程 / 课程 / 学习切换、快捷键、底部选中下划线一致 |
| 原生 macOS 交通灯 + 隐藏标题栏 | KDE/CachyOS 原生窗口装饰 | `[VERIFIED]` | 已移除自绘交通灯，关闭/最小化/最大化交给系统 |
| `WakeUpHeaderView` 周标题、日期副标题、周/日分段、操作图标 | `ui/mainwindow/MainToolbar.qml` | `[VERIFIED]` | 40px 左边距、周次/日期/学期、周次弹层、添加/导入/导出/快捷功能 |
| `WakeUpQuickGridPopover` 六宫格 | 同文件内 quickMenu | `[VERIFIED]` | 上课时间、课表设置、事项管理、课表外观、小组件、夜间模式 |
| `WakeUpWeekPopoverView` 周次滑块、矩阵、学期卡片 | 同文件内 weekPopup | `[VERIFIED]` | 不透明粉蓝材质（避免 Wayland 无 blur 时透底）、顶部指示箭头、周滑块、5 列周次矩阵、当前周标记、大号学期方牌 |

## 2. 课表画布

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `TimetableGridView.expandedSections` 早/晚节次扩展 | `TimetableLayout::expandSections` + `AppState.effectiveSectionsModel` | `[VERIFIED]` | 早于首节、超出末节、晚于末节均自动扩展 |
| 月份/星期/今日日期头部 | `ui/mainwindow/TimetableGridView.qml` | `[VERIFIED]` | 今日日期使用 24×24 圆角徽标；暗色模式自动使用珊瑚色，与 macOS `DayHeaderView` 一致 |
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
| `TodayAgendaTimelineView` 日期标题、周次翻页与胶囊 | `ui/mainwindow/TodayAgendaView.qml` | `[VERIFIED]` | 第 N 周、前后周、回到今日 |
| 星期日期选择条 | 同文件 | `[VERIFIED]` | 7 日日期、选中/今日样式 |
| Hero 卡（即将开始/进行中） | 同文件 | `[VERIFIED]` | 背景取事项色，查看详情、地点/教师/节次 |
| 当日课程日程双栏 | 同文件 | `[VERIFIED]` | 时间、色条、日程/非本周标签、详情箭头 |
| 今日待办筛选与专注联动 | 同文件 | `[VERIFIED]` | 进行中/全部/已完成；新增一键专注按钮 |
| 周次选择弹层 | 同文件 | `[VERIFIED]` | 5 列矩阵、当前周圆点、蓝色选中 |

## 5. 学习 / 专注

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `StudyFocusView` 子标签 | `ui/mainwindow/StudyFocusView.qml` | `[VERIFIED]` | 专注时钟 / 统计与热力图 |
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
| `TimetableProfilesSheet` 预设列表 | `ui/sectiontime/TimetableProfilesDialog.qml` | `[VERIFIED]` | 单选、新建、编辑、删除 |
| `TimetableProfileEditSheet` 逐节时间 | 同文件编辑弹层 + `SemesterSectionsDialog.qml` | `[VERIFIED]` | 520×480 独立弹层：上课时间设置标题、当前课表副标题、快捷模板、逐节开始/结束时间、红色删除、保存并应用；课表管理可直接编辑当前学期节次 |

## 9. 事项管理与编辑

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `UnifiedEntityManagerSheet` 三标签、搜索 | `ui/coursedetail/EntityManagerDialog.qml` | `[VERIFIED]` | 课程/日程/待办、计数与空态 |
| 课程卡片、学分、教师、时段、教室 | 同文件 | `[VERIFIED]` | 自定义周次压缩为 `11-16周` |
| 日程卡片、频率、日期范围、备注 | 同文件 | `[VERIFIED]` | 重复日程删除支持仅本次/以后/全部 |
| 待办卡片、关联课程、目标、截止 | 同文件 | `[VERIFIED]` | 编辑/删除/完成 |
| `CourseAddSheet` / `CourseEditSheet` 多时段 | `ui/coursedetail/CourseEditDialog.qml` | `[VERIFIED]` | 500×600；FormRow plain 字段、全课程/仅临时调课双标签、多时段独立教师/教室/节次或具体时间、周次矩阵快捷操作、HSV 自定义取色面板 |
| `ScheduleItemCreateSheet` 日程/待办双模式 | `ui/coursedetail/ScheduleItemDialog.qml` | `[VERIFIED]` | 480×580；页头内嵌日程/待办分段、标题/颜色、macOS 风格日历弹层、按节次或具体时间、自定义星期/周次矩阵、重复终止、地点/备注图标字段、来源日历；专注页可直接打开「新建专注待办」 |
| 待办编辑：关联课程、优先级、目标、周期、开始/截止 | 同文件 | `[VERIFIED]` | 时长快捷胶囊、开始/截止日历、自定义星期/周次、重复终止；关联课程同步 |
| 导入预览与学期管理 | `ImportPreviewDialog.qml`、`SemesterManagerDialog.qml`、`SemesterCreateDialog.qml` | `[VERIFIED]` | 导入预览 480×460；课表管理 600×440（上课时间/编辑/删除）；新建课表 440×340；嵌套编辑 420×280 |

## 10. 详情 Popover 与托盘伴侣

| macOS 实现 | CachyOS 实现 | 状态 | 说明 |
| :--- | :--- | :--- | :--- |
| `CoursePopoverView` 详情、冲突、停课、专注、编辑、删除范围 | `ui/coursedetail/CoursePopover.qml` | `[VERIFIED]` | 330pt 事项色半透明材质 + 底部箭头、三级删除、恢复/停课/临时调课；停课与删除走 macOS 风格确认弹窗（`ConfirmDialog.qml`） |
| `MenuBarCompanionView` 专注条/全天/已结束/进行中/下一项/稍后/底栏 | `ui/notifications/TrayCompanionPopup.qml` | `[VERIFIED]` | 已结束/稍后抽屉滚动；进行中并发数、暂停、专注胶囊；空态横向卡片；底栏主按钮+添加/设置/退出 |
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
| **1. 课前与日程通知升级** | 课前提前 + 准点二次提醒、全天日程指定时间触发、未单独配置的旧日程兜底 vs 显式静音、待办截止与早间每日摘要（课程+日程+待办）、10 项提示音试听与保存、修复开机前日期（`now < semester.startDate`）越界崩溃、通知排期迁移至 App 级生命周期与休眠唤醒/跨日恢复、`Info.plist` alert 样式 | `apps/cachyos/platform/notifications/NotificationService.{h,cpp}`、`apps/cachyos/core/models/AppSettings.h`、`apps/cachyos/core/engine/WeekCalculator.cpp`、`apps/cachyos/ui/settings/SettingsDialog.qml` |
| **2. 通知直达课表与悬浮提醒卡** | 非抢焦点磨砂悬浮提醒卡（支持“查看 / 推迟 5 分钟 / 关闭”首击直达与防重复去重）；点击系统通知或浮窗“查看”后统一路由至 **课程** Tab，自动切换对应教学周并紧邻该卡片弹出详情（即使日程与课程重叠也会在选中态保留展示用于锚定弹窗） | `apps/cachyos/app/state/AppState.{h,cpp}`、`apps/cachyos/platform/notifications/NotificationService.cpp`、`apps/cachyos/ui/mainwindow/MainWindow.qml`、`apps/cachyos/ui/mainwindow/TimetableGridView.qml` |
| **3. App 级专注与桌面/托盘联动** | 专注倒计时升级为 App 级生命周期（切页/关主窗后台自动结算、写记录并严格单次通知，彻底取消离线兜底防双响）；新增桌面悬浮迷你专注胶囊（记忆位置、`✕` 仅本次隐藏不改偏好）；记忆 `preferredFocusMode` / `preferredFocusMinutes`；正向计时暂停后保留「继续 / 结算 / 重置」；计时环与托盘伴侣内展示“已专注 / 剩余”双指标 | `apps/cachyos/core/models/FocusSession.h`、`apps/cachyos/core/models/AppSettings.h`、`apps/cachyos/app/state/AppState.{h,cpp}`、`apps/cachyos/ui/mainwindow/StudyFocusView.qml`、`apps/cachyos/ui/notifications/TrayCompanionPopup.qml`、`apps/cachyos/platform/integrations/WaybarStatusFormatter.cpp` |
| **4. 性能、内存与耗电优化** | ① `AppState.save()` 域指纹去重（纯外观修改免重排通知/Widget/投影）+ App 运行期改为串行异步合并落盘（`CoalescingDatabaseWriter`，退场与云同步前 `flushPendingSaves()`）；② 新增纯整数 `FastISODate`（日程周投影 6×–10× 提速），全项目热路径 `DateFormatter` 静态缓存；③ 壁纸限幅 2048px、移除全窗 `.drawingGroup` 离屏纹理与 `GeometryReader`，切回预设/纯色时即时释放壁纸缓存，卡片移除每张阴影改轻量高光；④ 空闲自适应长间隔休眠（带 `tolerance`）、隐藏即停 1Hz 刷新 | `apps/cachyos/core/utils/DateUtils.{h,cpp}`、`apps/cachyos/core/engine/CalendarEventProjector.cpp`、`apps/cachyos/app/state/AppStateSyncIO.cpp`（已有异步落盘队列，可补齐投影层纯整数快路径与域指纹去重）、`apps/cachyos/platform/wallpaper/WallpaperCache.cpp`、`apps/cachyos/ui/components/WallpaperBackground.qml` |
| **5. 课表日/周视图与日程顶栏统一** | 课表日视图与周视图彻底复用同一套顶部表头（`timetableHeaderRow` + `timetableDayHeaderCell`，同左轴双行月份与圆角日期徽章，删除日视图冗余 `<` `>`）；主工具栏移除 `<` `>` 步进按钮，保留「本周 / 今天」胶囊于分段右侧；日程页将「回到今日」与 7 日星期栏同置顶部右侧单行排版；详情 Popover 智能分边贴卡弹出 + `2pt` 选中描边；空待办按钮直开待办模式、日程/待办行悬停反馈 | `apps/cachyos/ui/mainwindow/TimetableGridView.qml`、`apps/cachyos/ui/coursedetail/CoursePopover.qml`、`apps/cachyos/ui/mainwindow/MainToolbar.qml`、`apps/cachyos/ui/mainwindow/TodayAgendaView.qml` |
| **6. 设计系统统一与冗余清理** | 新增 `ClassFlowDesignSystem.swift`（`ClassFlowDesign`、`.classFlowPill`、`.classFlowCard`、`.classFlowInnerRow`、`.classFlowFormCard`、`ClassFlowSheetHeader`、`ClassFlowFormHeader`）；底部悬浮磨砂胶囊导航栏；全主 Tab、弹窗表单、偏好设置与桌面小组件收敛至系统强调色替代局部硬编码 `#FF5A5F`；重做「关于」页动态读版本号；移除 4 个未引用的历史遗留视图并补齐触控板滑动复位与 `.contentShape` 热区 | `apps/cachyos/ui/Theme.qml`、`apps/cachyos/ui/components/*`、`apps/cachyos/ui/coursedetail/*`、`apps/cachyos/ui/settings/SettingsDialog.qml` |
| **7. 数据安全与编辑保真** | `SyncEngine` 修复单双周/分教室时段被误合并并停止保存期破坏性合并；`LocalDatabase` 解码失败自动隔离备份（`database.corrupted.<ts>.json`）；修复待办重复规则丢失、编辑日程重置重复次数/非重复日程污染截止日期、单双周课程回显覆盖、删除重复日程/清空专注历史写墓碑防复活，以及 `WeekCalculator` 非法开学日防崩 | `apps/cachyos/core/sync/SyncEngine.cpp`、`apps/cachyos/core/storage/LocalDatabase.cpp`、`apps/cachyos/ui/coursedetail/CourseEditDialog.qml`、`apps/cachyos/ui/coursedetail/ScheduleItemDialog.qml`、`apps/cachyos/ui/coursedetail/EntityManagerDialog.qml` |
| **8. 极低功耗与零冗余重绘（Build 38）** | ① `AppState` 窗口遮挡/隐藏监听并在不可见时停表 60s/1s `TimelineView` 且释放瞬态周缓存；② 禁用菜单栏倒计时即停 ticker（0 唤醒）、夜间/空闲休眠至 6 小时、滚动通知刷新放宽至 4 小时；③ 菜单栏弹窗关闭态零计时唤醒；④ `CoalescingDatabaseWriter.flushAsync()` 消除异步读盘竞态；⑤ `FocusLiveClockView` 与统计图三子视图/悬停局部隔离、`LazyVStack` 全量懒加载、`CourseCardView` `Equatable` 窄切片、去除通用卡片阴影；⑥ 修复专注模式切换未落盘与休息阶段挂钟对齐 | `apps/cachyos/app/state/AppState.{h,cpp}`、`apps/cachyos/ui/mainwindow/MainWindow.qml`、`apps/cachyos/ui/notifications/TrayCompanionPopup.qml`、`apps/cachyos/ui/mainwindow/StudyFocusView.qml`、`apps/cachyos/ui/mainwindow/StudyStatsPanel.qml`、`apps/cachyos/ui/mainwindow/TimetableGridView.qml` |
| **9. 单实例防重窗、Canvas 空槽、惰性页签与直浮胶囊（Build 39）** | ① 主场景改为单实例 `Window` + 禁用窗口恢复、Dock 重开单窗门禁、严格过滤已关闭僵尸窗并在主窗激活时回收重复窗，偏好设置统一走原生设置窗（非模态 sheet）防无法关闭；② 课表每列改用单 `Canvas` + 单 `.onContinuousHover` / 点按定位替代 84+ 独立空槽 Button/Popover；③ 主页三标签与设置六分类改为首次访问惰性创建 + 隐藏保活 `ZStack`（切换零卡顿且隐匿页零 `TimelineView` 唤醒）；④ 消除通知/日历设置双次 `usernoted` IPC 与冗余落盘，统计热力图改用 `FastISODate` 纯整数运算；⑤ 移除底部全宽占位条，直接将「日程 / 课程 / 学习」`.regularMaterial` 胶囊悬浮在内容底端（留出 72–76pt 滚动余量） | `apps/cachyos/ui/mainwindow/MainWindow.qml`、`apps/cachyos/ui/components/BottomTabBar.qml`、`apps/cachyos/app/state/AppState.{h,cpp}`、`apps/cachyos/ui/mainwindow/TimetableGridView.qml`、`apps/cachyos/ui/settings/SettingsDialog.qml`、`apps/cachyos/ui/mainwindow/StudyStatsPanel.qml` |
| **10. 关窗后台服务常驻、进一步降醒与完整视觉基准库（Build 40）** | ① `applicationShouldTerminateAfterLastWindowClosed -> false` 保障关闭主窗口后通知/浮窗/专注计时/悬浮胶囊/托盘/MCP/隧道与云同步全程后台保活；② 无头后台自动释放壁纸解码位图，隐藏菜单栏时有期限专注直接睡眠到完成时刻、正向计时零轮询，离开「学习」页停表 1Hz 专注圆环；③ 新增 `--export-showcase` 导出全 app 5 大类真实视觉截图与对照索引 (`docs/showcase/macos/README.md`) | `apps/cachyos/app/ClassFlowApplication` / `MainWindow.qml`（关窗最小化托盘与 `classflow-notify.service` 对齐）、`apps/cachyos/platform/wallpaper/WallpaperCache.cpp`、`apps/cachyos/ui/mainwindow/StudyFocusView.qml`、`docs/showcase/macos/README.md` |
| **11. 桌面小组件全面重设计、日程样式统一与紧凑偏好设置（Build 41–46）** | ① 删除重复目录，桌面 `.appex` 与应用内预览统一由 `Sources/Widgets/` 单一真源编译，新增 ExtraLarge 巨幕周课表（智能双视图 / 仅课程 / 聚焦周表 3 模式 + `auto/fullDay` 轴）并与主窗“课程”顶栏一致；② 主窗与周小组件课程优先屏蔽同槽冲突日程，日程统一采用淡色背景+左侧 3pt 强调竖条；③ 偏好设置窗口收紧至与 CachyOS 对齐的 `530×530` 顶部居中胶囊分类栏，通用页恢复「显示学习 / 专注模块」开关并统一表单卡片，Widget 预览弹层扩至 `640×640` | `apps/cachyos/ui/settings/SettingsDialog.qml`、`apps/cachyos/ui/timetable/CourseCard.qml`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/` |
| **12. 深层次性能/能耗重构、深色对比度修复与工程模块化（Build 47）** | ① `CalendarEventRecurrence` 增加 `fromDay` 跳过非计数历史日程，`FastISODate`/`SharedFormatters` 全热路径缓存格式器，`CalendarAlertPlan`/`CourseNotificationPlan` 按周批量投影；② `MenuBarTimelinePolicy` 拆分为 `materializeDay` 天级缓存 + O(N) `partition`；③ 接入 `NSWorkspace` 关屏休眠门控与系统低电量自动同步降频，专注提醒改 `upsert`/`cancel` 定向快路径，壁纸 `24MB` 内存警告主动释放，`TunnelManager` 共享 `URLSession` + 60s 就绪探测 + 指数退避；④ 修复深色今日角标 `#E86C62`、浅色槽高亮对比度、深色非本周卡片文字及 `SettingsView` 深色窗背景；⑤ 拆分 `AppState+*.swift`、布局/统计/图库子模块，补充核心/菜单栏/专注快路径单测至 80+165 项、Showcase 扩至 48 屏并新增 [`MACOS_MAINTENANCE.md`](MACOS_MAINTENANCE.md) | `apps/cachyos/core/engine/CalendarEventProjector.cpp`、`apps/cachyos/app/AppState*.cpp`、`apps/cachyos/platform/WallpaperCache.cpp`、`docs/MACOS_MAINTENANCE.md` |
| **13. 小组件深链滚动定位、跨周零点翻转与全链路性能/结构化（Build 48–49）** | ① `TimetableGridView` 启用 macOS 15 `.scrollPosition` + `TimetableScrollRequest`（含隐藏周末兜底），小组件点击晚间课程/日程自动滚动居中展示并贴卡弹窗；② `WidgetTimelinePayload` 预打包 `nextWeekNumber`/`nextWeekSchedule`，`upcomingTransitionDates` 恒定安排次日 `00:00` 刷新并由 `recomputeLivePayload` 在周日→周一零点离线晋升下周课表，主 App 接入 `handlePotentialDayRollover`；③ `S3/WebDAVStorageProvider` 共享 `URLSession`，`SyncEngine` 拆分为 3 模块 + 前缀序号跳过 + `lastPublishedStateFingerprint` 防空闲乒乓，取消 `AppState+CloudSync` 同步前主线程磁盘阻塞与 `LocalDatabase.sortedKeys`；④ 悬浮胶囊合并为单一 `store.isDisplayAwake` 门控 1Hz `TimelineView`，统计趋势图改 `Canvas`，菜单栏伴侣关闭态返回空视图；⑤ 抽出 `ScheduleRecurrenceSection`、`ScheduleEventFormView`/`TaskFormView`、`TodayAgendaSubviews`、`StudyFocusSubviews`、`MenuBarCompanionSubviews`、`UnifiedEntityRows` 与 `WeekScrubberSlider`/`SemesterCardStrip`，统一 `.windowBackgroundColor` 与高对比强调色（单测扩至 81+169 项） | `apps/cachyos/core/sync/SyncEngine.cpp`、`apps/cachyos/ui/timetable/TimetableGridView.qml`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/`、`apps/cachyos/ui/dialogs/*` |
| **14. 小组件高度感知排版、潜藏 Bug 加固与模块拆分（Build 50）** | ① 周课表小组件移除 `height >= 44 ? 2 : 1` 硬编码行数，改由 `WidgetWeekLayoutEngine.gridCardTypography` 按卡片高度/列宽/类型/footer 预算动态输出 1–9 行标题与缩放系数；行数严格向下取整避免幽灵行，footer 挤占标题时优先标题（去掉 footer 能多显示标题行即隐藏 footer），Small 倒计时角标改 `N分后`；② WidgetKit 多条目时间线统一传 `entry.date`，视图不再直读 `Date()`；③ `WebDAVStorageProvider` 递归 MKCOL 建目录并消除 pathPrefix 双前缀，`SyncEngine` 上传批次快照保证上传期间新操作不丢失且不被误写进 `latestRevisionFile`，`ZipArchive` 补 EOCD/中央目录/本地头边界与 128MB 解压上限，`WeekCalculator` 去 force unwrap；④ 拆分 `WidgetModels`/`WidgetDataStore`/`WidgetWeekLayoutEngine`/`WidgetWeekGridView`，统计图拆为 `FocusTrendChartCard`/`SubjectDonutChartCard`/`FocusHeatmapCard`，课程表单抽出 `CourseFormComponents`（单测扩至 87+176 项） | `apps/cachyos/platform/WidgetDataFormatter.cpp`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/main.qml`、`apps/cachyos/core/sync/WebDAVStorageProvider.cpp`、`apps/cachyos/core/sync/SyncEngine.cpp`、`apps/cachyos/core/io/ZipArchive.cpp` |
| **15. 课程优先通知过滤（Build 51 / Android 28）** | ① 通知规划复用画布同一套时间/节次重叠规则：同一天与当前周课程重叠的定时日程不再生成日程提醒；全天、相邻、跨天与空闲时段日程保留；② 每日行程概览同步排除冲突日程；③ Android `ReminderPlan` 与 CachyOS `CourseEventConflictResolver` + `platform/notifications/NotificationService` 接入同一规则；macOS 测试 181 项、Android app 91 + adapter 2 项通过（CachyOS build 125–129 已验证） | `apps/cachyos/core/engine/CourseEventConflictResolver.h`、`apps/cachyos/platform/notifications/NotificationService.cpp`、`apps/cachyos/platform/notifications/NotificationService.h` |
| **16. 小组件紧凑头部与高卡片字号（Build 52）** | ① `WidgetWakeUpHeaderBar` 改为单行（周次/星期 + 内联日期范围/学期 + 状态胶囊），日表头徽章 15–16pt、月列与间距收紧；② 三个 Widget 配置启用 `.contentMarginsDisabled()`，真实组件与 Showcase 预览统一 12pt 内边距；③ 高卡片标题字号在 52/70pt 分档放大并同步 footer 字号（macOS 测试 181 项通过；CachyOS build 125–129 已同步对应组件 `WidgetHeaderBar.qml` / `WidgetWeekGrid.qml` / `gridCardTypography` 调整） | `apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/WidgetHeaderBar.qml`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/WidgetWeekGrid.qml` |
| **17. 巨幕智能双视图去重头部与智能列表收紧（Build 53）** | ① `WidgetWeekGridView.showsHeaderBar=false` 让 ExtraLarge Smart 右栏复用左侧日期 + 周次标题；② 双栏间距 11→9pt、左栏 244→232pt、列表行距与内边距收紧；③ Large 智能列表同步收紧头部/星期条/列表间距（macOS 测试 181 项通过；CachyOS build 125–129 的 Smart XL 已对齐并进一步做响应式左栏与圆角安全区） | `apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/WidgetSmartXlView.qml`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/WidgetCard.qml` |
| **18. 小组件时间线陈旧修复（Build 54）** | 修复 `upcomingTransitionDates` 6 小时视界与 8 条截断叠加刷新锚点被拖到午夜，导致 23:36 仍显示 15:30 entry 的问题：覆盖全天起止时间 + 零点（上限 48 条），刷新取 15 分钟与次日 00:00:05 较早值，`getSnapshot` 预览也实时重算进行状态（macOS 测试 181 项通过；CachyOS Plasma 小组件每 5 分钟拉取 + 本地墙钟分钟重算，不存在 WidgetKit timeline 截断问题） | `apps/macos/Sources/Widgets/WidgetWeekLayoutEngine.swift`、`apps/macos/Sources/Widgets/ClassFlowWidgetExtension.swift`、`apps/macos/Tests/WidgetExtensionTests.swift` |
| **19. Core 数据完整性与 macOS 可靠性精修（Build 55）** | ① ZIP CRC/严格解压/累计上限/确定性排序；② Semester/CourseSchedule/WeekPattern 解码钳制；③ ICS 非活跃周过滤 + 时区偏移 + CalendarSyncPlanner 学期时区；④ workday/until_date 重复别名与不重复任务保护；⑤ SyncEngine 同 UUID 课时迁移；⑥ 专注通知串行、Agenda selectToday、节次时间校验、同步凭据双驱动保存与串行 Keychain、WCAG 对比度、MCP 日期缓存、小组件次日时间线与优先切片；macOS 测试 188 + Core 93 通过 | `packages/core-engine/Sources/ClassFlowCore/ImportExport/ZipArchive.swift`、`packages/core-engine/Sources/ClassFlowCore/Sync/SyncEngine+Merge.swift`、`apps/macos/Sources/App/AppState+Focus.swift`、`apps/macos/Sources/Utilities/SectionTimeValidator.swift` |
| **20. 聚焦周表小组件归档性能修复（Build 56）** | ① `upcomingTransitionDates` 增加 `lookaheadMinutes`，provider 只请求覆盖 15 分钟刷新窗口的 ≤4 条 entry + 零点锚点，避免 WidgetKit 每次 reload 归档 48 份全天/次日重型视图；② 高密度网格 >36 张卡时仅课程保留 `Link`，日程静态绘制，解决 90+ Link 导致 100% CPU 与占位骨架；③ 真实 focusedGrid 数据实测 XL/Large 归档约 1.0s/0.9s 并进入 LIVE；（macOS 测试 188 + Core 93 通过；CachyOS Plasma 小组件独立 QML 布局不受影响） | `apps/macos/Sources/Widgets/WidgetWeekLayoutEngine.swift`、`apps/macos/Sources/Widgets/ClassFlowWidgetExtension.swift`、`apps/macos/Sources/Widgets/WidgetWeekGridView.swift` |
| **21. L / XL 小组件显示设置独立（Build 57）** | macOS `AppSettings` / `WidgetTimelinePayload` 拆分 Large 与 ExtraLarge 的显示模式与时间轴范围，旧配置自动继承；设置页拆为 L、XL 两张卡片，`WeekOverviewWidgetView` 按 WidgetFamily 解析；新增回归测试（macOS 188 + Core 93 通过）。CachyOS 当前 `widgetWeekDisplayMode` / `widgetWeekTimeRangeMode` 仍为全局共享，待后续在 `core/models/AppSettings.h`、`platform/integrations/WidgetDataFormatter.cpp`、`ui/widgets/WidgetDialog.qml` 与 plasmoid 上下文菜单拆分为按尺寸配置 | `apps/cachyos/core/models/AppSettings.h`、`apps/cachyos/platform/integrations/WidgetDataFormatter.cpp`、`apps/cachyos/ui/widgets/WidgetDialog.qml`、`apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/contents/ui/main.qml` |
| **22. 小组件显示设置预览回退旧/示例数据修复（Build 59）** | `WidgetSettingsTab` 预览改用 `AppState.makeWidgetTimelinePayload(now:)` 从内存实时课表构建并叠加 L/XL 配置，切换显示模式时强制刷新快照与缓存预览，不再与 `widget_data.json` 异步写盘竞态；移除未发布的今日 M 双列紧凑实验，M 恢复原日期列单列布局；新增回归测试（macOS 190 + Core 93 通过）。CachyOS 端预览/控制页直接读当前内存数据，无此异步快照回退问题 | `apps/macos/Sources/UI/Settings/WidgetSettingsTab.swift`、`apps/macos/Sources/App/AppState+WidgetsAndIO.swift`、`apps/macos/Tests/WidgetExtensionTests.swift` |
| **23. 潜藏 Bug、通知/耗电/内存、WCAG UI 与 Core 同步加固（Build 60）** | ① 通知计划内容签名去重、专注通知移除/即时 ID 竞态、CalendarAlertPlan 预计算活跃课程；② 小组件 now 线真实时间、近邻 transition 优先、全结束空态、过期清空周网格、链接总数 36、布局移出 GeometryReader + 按列二分、WidgetDataStore 去权限 `/tmp`/0600/最新有效候选；③ 学习页休息态任务“开始”、浮层转弹窗延迟、WCAG 相对亮度前景色覆盖课程/提醒/表头/菜单栏/浅色网格、统计完整记录签名、同步凭据防抖保存/清除；④ MCP 周一对齐周次与深链单周定位、隧道健康文件后台读取；⑤ Core 多异常确定性优先级与未知类型忽略、ICS UTC/TZID/VALARM/DST 导出、同步批次序号/失败游标回退/重启离线编辑发布；macOS 198 + Core 98 通过。CachyOS 端对应周次/深链/凭据与 Core 同步变更待后续 Linux 实机同步验证 | `apps/macos/Sources/Widgets/WidgetWeekLayoutEngine.swift`、`apps/macos/Sources/Widgets/WidgetDataStore.swift`、`apps/macos/Sources/App/AppState+NotificationsAndWindows.swift`、`apps/macos/Sources/UI/Components/Color+Hex.swift`、`packages/core-engine/Sources/ClassFlowCore/Sync/SyncEngine.swift`、`packages/core-engine/Sources/ClassFlowCore/ImportExport/ICSImporter.swift` |

### 13.1 CachyOS 对齐结果（2026-12-13）

以下按第 13 节 10 个模块逐项记录 Linux 端落地状态。

| 模块 | 状态 | CachyOS 落地与验证 |
| :--- | :--- | :--- |
| **1. 课前与日程通知升级** | `[VERIFIED]` 核心逻辑 / `[UNVERIFIED]` 系统提示音与 D-Bus 动作 | `NotificationPlanner` 增加上课准点二次提醒、日程默认兜底/显式静音、全天日程 08:30 锚点、待办截止提醒、课程+日程+待办统一早间摘要；新增 10 个提示音选项与试听，设置写入 `notificationSoundName`；通知预算为课程 36 / 日程 32 / 待办 12 / 摘要 7 / 总计 63。`WeekCalculator` 支持斜杠日期、空白和非法日期回落，`now < semester.startDate` 不再越界。D-Bus urgency、sound-name、默认点击和 snooze action 已接入，但不同通知服务器的实际按钮行为仍需实机验证。 |
| **2. 通知直达与悬浮提醒卡（build 53 已按 16/17 参考图把关闭按钮校准为 22×22、卡片圆角 14、操作按钮 7px 圆角并隐藏专注完成倒计时）** | `[VERIFIED]` 排队/路由 / `[UNVERIFIED]` Wayland 首次点击 | 新增 `ReminderHudWindow.qml`：右上角非抢焦点卡片、最多 3 张、120 秒自动关闭、查看/稍后 5/10 分钟/知道了、按 `id+fireEpoch` 去重；HUD 开启时不再发送第二份 D-Bus 系统通知；HUD 位置会随专注胶囊显隐自动上移/下移；`targetTab/sourceId/eventDate/color` 用于直达路由；操作行使用 `RowLayout`，`知道了` 不再越出卡片，HUD 默认上移到 52px、专注胶囊可见时下移到 118px。`AppState::openReminderPlan()` 自动切 Tab、周次、星期并打开对应 Popover；选中的重叠日程不再被课程压制，并显示 2pt 强调描边。 |
| **3. App 级专注与桌面/托盘联动** | `[VERIFIED]` 状态与生命周期 / `[UNVERIFIED]` Wayland 拖动持久化 | 专注计时仍在 `AppState`；有 SNI 托盘时关闭主窗不再退出应用，专注继续结算。新增 `FocusPillWindow.qml` 304×56 悬浮胶囊，显示剩余/正向、暂停、结算、本次隐藏、双指标 `focusDetailText`；托盘专注条同步展示“已专注 / 还剩”并提供暂停/结算。`preferredFocusMode`/`preferredFocusMinutes` 会持久化，Pomodoro 计数只统计番茄模式，停止不足 1 分钟不写记录但仍给出视觉反馈。Wayland 下胶囊通过 LayerShellQt 固定右上角，拖动位置记忆仍受合成器限制。 |
| **4. 性能、内存与耗电** | `[VERIFIED]` 主要项 / `[PARTIAL]` 域指纹与整数投影 | 已有串行合并异步落盘；设置更新走 250ms 防抖快路径，外观修改不重建时间线；壁纸最长边从 4096 降到 2048，缓存从 4 张降到 2 张，并加入 active-path/generation 防止旧解码回填；切回预设/纯色会释放壁纸缓存；课程卡阴影改为轻量矢量层；数据库 JSON 改为紧凑输出；主窗隐藏后 UI 时钟从 30 秒降为 15 分钟。`CalendarEventProjector` 的纯整数批处理与完整域指纹仍是后续优化项。 |
| **5. 日/周视图与日程顶栏统一** | `[VERIFIED]` | 课表日/周视图复用同一个 `headerRoot` 表头：日视图仍显示完整 7 天表头、选中日填充/今天描边、22×22 圆角日期徽章、统一 58px 高度、悬停反馈，删除日视图冗余左右箭头；顶部使用渐变过渡而非实色带；工具栏增加「本周/今天」tinted 胶囊并去掉旧步进；日程页「回到今日」移到 7 日星期栏左侧，标题按选中日期显示；Popover 根据卡片位置智能左右/上下贴卡并翻转箭头；选中卡片 2pt 描边；待办行增加悬停和点击编辑；触控板水平 WheelHandler 支持周切换/日切换并在 350ms 内复位。 |
| **6. 设计系统统一与冗余清理** | `[VERIFIED]` 主视觉 / `[PARTIAL]` 完整 token 化 | `Theme.accent` 改为 `SystemPalette.highlight`，全界面 chrome 的 `#FF5A5F`/coral CTA 收敛到系统强调色；底部导航重做为居中悬浮磨砂胶囊；关于页版本读取 `appState.appVersion`；Linux 没有 macOS 那 4 个未引用 Swift 视图，QML 文件均有引用。后续可继续把剩余的圆角/间距/内行背景抽成统一 token。 |
| **7. 数据安全与编辑保真** | `[VERIFIED]` 核心逻辑 | `SyncEngine` 合并条件加入教室、教师、自定义时间、周次交集校验，单双周/分教室不再误合并；`LocalDatabase` 解码失败自动写 `database.corrupted.<ts>.json` 并隔离；编辑日程时非重复日程不再写入 endDate/until/count，重复日程保留次数并清理冲突字段；课程编辑器按 odd/even/all 展开有效周次，周范围编辑保持 parity；删除完整重复日程清理关联例外；清空专注历史写 `pomodoroRecord` 墓碑；schedule 墓碑统一写 `schedule`；`WeekCalculator` 非法开学日不再崩溃；S3 key 前缀幂等化、旧 revision 按序列号跳过、单实例 `QLockFile` 门禁减少同步互相覆盖。 |
| **8. 极低功耗与零冗余重绘** | `[PARTIAL]` | 主窗隐藏时 UI 时钟由 30 秒降为 15 分钟；壁纸 2048px/2 张缓存并带 generation 防回填；课表空槽已使用单列共享悬停层与 Loader；尚未实现 macOS 式窗口遮挡检测后停表、夜间 6 小时休眠和通知 4 小时滚动刷新。 |
| **9. 单实例防重窗、Canvas 空槽、惰性页签与直浮胶囊** | `[PARTIAL]` | 主页三标签、设置分类和全部弹窗已懒加载；空槽菜单已 Loader 化；底部导航已改为居中悬浮胶囊；`main.cpp` 已用 `QLockFile` 阻止重复 GUI 实例写同一设备快照。空槽仍由 QML 网格交互而非单 Canvas 命中测试。 |
| **10. 关窗后台服务常驻、进一步降醒与 48 屏视觉基准** | `[VERIFIED]` 常驻 / `[PARTIAL]` 降醒 | 有 SNI 托盘时 `setQuitOnLastWindowClosed(false)`，关主窗后专注/HUD/托盘/MCP/云同步继续运行；壁纸切回预设/纯色释放缓存。尚未实现隐藏时专注完成时刻睡眠和离开学习页停 1Hz；48 屏视觉基准已随本次 pull 引入 `docs/showcase/macos/`。 |

验证：GUI CTest 47/47、headless CTest 30/30、`qmllint`、offscreen QML 加载、真实数据与桌面截图冒烟均通过。真实 S3/WebDAV 写入、跨设备冲突、Wayland HUD 首次点击/胶囊拖动持久化仍标记 `[UNVERIFIED]`。


### 13.2 CachyOS build 54–60 逐屏与结构补充（2026-12-13）

- 偏好设置改为**独立无边框窗口**（build 54 为 660×600，build 61 收紧到 530×530）（可拖动、Esc/完成关闭、屏幕居中），分类页保留灰底 + 白卡；新增 QML 冒烟测试覆盖 `open()` 与 `openCategory("sync")`。
- 菜单栏伴侣 HUD 移除参考图没有的顶部箭头，专注横幅补上「暂停/继续、结算、隐藏浮窗」与 3px 进度条，下一项时间右对齐省略。
- 外观、作息表、节次时间、作息编辑、事项管理、课程/日程/待办弹层完成字号、行高、分组卡与灰底统一。
- 同步页分组恢复白色卡片层次；只读 `ValueField` 光标回到开头，MCP 服务器路径不再从中间截断。
- 新增粘贴教务 JSON 导入（`PasteJsonDialog` + `AppState::stageImportText()`），导入预览按 macOS 41/42 参考重做为灰底白卡 + 合并导入卡 + 确认按钮。
- build 58 移除 build 55 引入的全窗白色遮罩；build 59 进一步移除顶部/节次轴的灰色磨砂条，改为按壁纸顶部亮度自动切换白色/深色文字（`customWallpaperLuminance`），默认与深色照片壁纸都不再出现灰罩。
- 偏好设置分类栏按用户要求保留 Linux 紧凑样式（48px、13pt、深色选中胶囊），不回退到 macOS 大号分类栏。
- 学习页「悬浮计时」关闭时为灰色文字/图标 + 灰底，仅打开时使用蓝色。
- CachyOS 代码结构已按 macOS 域重新划分，映射与新增功能落点见 `docs/CACHYOS_CODE_STRUCTURE.md`。
- 2026-12-13 上游新增 macOS Build 41–47 与 ExtraLarge 小组件展示（48 屏）；CachyOS 已按 `docs/CACHYOS_CODE_STRUCTURE.md` 完成代码域划分，后续逐项吸收 Build 47 的性能/对比度改进。
- 逐屏结论与本机截图见 `docs/CACHYOS_PARITY_AUDIT_2026-12-13.md` 与 `docs/showcase/cachyos-2026-12-13/`。


### 13.3 macOS Build 41–47 / 48 屏对齐（build 61）

- 偏好设置窗口 530×530，顶部标题 + 完成胶囊，分类栏保留 Linux/新 macOS 一致的紧凑深色选中胶囊；通用页分组标题与行高压缩，530×530 内完整显示。
- 深色今日角标 `#E86C62`；浅色保持 `#1F1F1F`。
- 日历事件卡改为浅色 0.16 / 深色 0.30 半透明背景 + 3pt 强调竖条，课程卡保持饱和色。
- 课程编辑 500×600、日程/待办 480×580、粘贴 JSON 480×380、小组件 640×640；粘贴 JSON 采用 Build 47 的顶部说明 + 白色文本卡 + 左下粘贴/右下解析布局。
- macOS Build 47 新增 ExtraLarge（XL）小组件与 46–48 屏参考；Linux 继续使用 Plasma 原生小组件，Widget 预览已包含 XL 选项，标记 `[PLATFORM]`。
- 上游 `MACOS_MAINTENANCE.md`、`DESIGN_SYSTEM.md` 已合并；CachyOS 代码结构见 `docs/CACHYOS_CODE_STRUCTURE.md`。


### 13.4 Plasma 小组件对齐（build 62）

- 新增 `WidgetCard.qml` / `WidgetHeaderBar.qml` / `WidgetTodayList.qml` / `WidgetWeekGrid.qml`，Plasma widget 按 macOS Large（周条 + 今日列表）与 XL（今日列表 + 时间比例周网格）拆分。
- `WidgetDataFormatter` 将当前周日历事件并入 `weekSchedule`/`today`，课程优先屏蔽同槽事件；今日卡支持「今日安排已结束」状态。
- 轮询 15s→60s，Timer 只在完整 widget 显示时运行；移除未使用壁纸模糊 provider。


### 13.5 macOS Build 48–49 / 四尺寸 Widget family（build 87）

- macOS 注册 3 个 Widget kind，但呈现 4 个 family：Small = `NextClassWidgetView`，Medium = `TodayClassesWidgetView`，Large/XL = `WeekOverviewWidgetView`；Large smart = `smartLargeView`，XL smart = `smartExtraLargeView`，Large/XL focusedGrid = `proportionalGridView`。
- Linux 默认 `widgetWeekDisplayMode` 为 `focusedGrid`；Large/XL 都渲染完整 7 日网格。当前桌面 Applet-103 为 656×320 逻辑像素（逻辑屏 2048×1152 @1.25，物理 820×400；参考 648×308），横向槽使用完整时刻轴与起止时间。
- WidgetCard 为不透明白色大圆角卡片；事件 = 淡色底 + 3pt 强调条 + 主题深色文字，课程 = 实色底 + 白/深色文字；Inter 字体随包提供，中文回退 Noto Sans CJK。
- Medium/Small 保持 macOS 的日期柱 + 3 条今日卡 / 下一节卡片；今日列表按 `prioritizeTodayItems` 优先进行中与下一项，并显示「+ 后续还有 N 项」。
- **真机验证**：`plasmawindowed` 载入真实 plasmoid，656×432 的 7 日全宽网格；时间窗口按当前时间在 08–16 / 12–20 / 16–24 间滑动。
- **已补齐**：周日→周一零点无刷新翻转见 13.7；SyncEngine 三模块拆分、菜单栏关闭态空视图仍未移植。

### 13.6 macOS Build 50–51 / CachyOS build 87（85–87 增量见 13.7）

- **Widget 自适应排版（Build 50）**：QML 移植 `gridCardTypography` 的 1–9 行预算、footer 让位标题、短卡片 1 行与 `N分后` 角标；648×308 下长标题可完整换行，不再固定 2 行截断。
- **课程优先通知（Build 51）**：新增 `core/engine/TimelineItemOverlap.h` 与 `CourseEventConflictResolver.h`；`buildCalendarAlerts` 与 `buildDailyBriefings` 过滤同日与当前周课程重叠的定时日程，全天日程保留；新增 CTest 49（含 129MB ZIP 拒绝）。
- **同步/IO 加固（Build 50）**：`SyncEngine` 上传批次快照 + 失败回队列 + 仅发布已上传 sequence；`ZipArchive` 128MB 单条目上限；WebDAV 递归 MKCOL 与 pathPrefix 归一化保持。
- **验证**：GUI CTest 49/49、headless 31/31；`1.2.0-84` 已安装并重启 plasmashell。build 85–87 的增量见 13.7。

### 13.7 CachyOS build 85–87：小组件跨午夜翻转与 WebDAV 真链路

- **14 天预测载荷**：`WidgetDataFormatter` 输出 `nextWeekNumber` / `nextWeekSchedule`，按当前学期过滤课程与事件（避免多学期串课），并复用 `CourseEventConflictResolver` 课程优先规则。
- **跨午夜无刷新翻转**：`WidgetCard.qml` 移植 `recomputeLivePayload`；同周内按日期切换 `today` 与进行中/下一项，周日→周一提升下周数组并清空 nextWeek，离线超过 14 天清空过期数据。`main.qml` 本地午夜 Timer 只递增 `clockTick`，无需等待 60 秒轮询。
- **视觉细节**：footer 阈值对齐 macOS（教室 ≥24pt、时间 ≥28pt、起止 ≥66pt）、课程 `deepShade`、课程 Bold / 日程 DemiBold、2.5pt 事件条、课程顶部高光与 0.5pt 描边；宽高比 ≥1.25 的横向 XL slot 使用完整时刻轴与起止时间。
- **WebDAV 真 HTTP 回环**：`M2WebDAVTest.LiveHttpServerRecursiveMkcolAndPathPrefixRoundtrip` 在回环地址启动严格 WebDAV 服务器，验证 Basic Auth、409 → 递归 MKCOL（405 容错）→ PUT 重试、GET/HEAD/PROPFIND/DELETE 与嵌套 `pathPrefix`；第三方服务仍为 `[UNVERIFIED]`。
- **自动化回归**：新增 `WidgetPayloadPreloadsNextWeekForLocalMidnightRollover` 与 `WidgetRolloverQmlTest`；GUI CTest **52/52**、headless **34/34**；`1.2.0-87` 已安装并重启 plasmashell。

### 13.8 CachyOS build 88：7 日网格视觉留白与时间轴对齐

- **反馈与范围**：build 87 的桌面 widget 仍偏「基础显示」；只调整排版、间距与网格观感，保留 7 日 `focusedGrid` 方向、四尺寸 family 映射与 Applet 尺寸（656×320 逻辑像素，屏幕逻辑 2048×1152 @1.25）。
- **外框与留白**：WidgetCard 卡面改为 8px 外边距 + 半径 20，给软阴影留出空间；全宽网格内容左右留白 28、上下 26，标题/日期/网格线位置对齐 648×308 macOS 参考（参考卡面约 26px 内边距、7 列约 75px 宽（按 648 宽截图比例））。
- **网格细节**：移除日列之间的 1px 竖向表格线（macOS 只有圆角日列底色与水平小时线）；补上 4pt 时间轴与日列间距；时间范围映射到完整网格高度（不再上下内缩 7px），首尾小时线贴网格边缘，时间标签在顶/底按 macOS 方式裁剪；列背景圆角 4；网格头部高度收紧到 30、垂直间距减为 2/4，以便增加外框留白后 08:00–16:00 仍完整显示。
- **兼容性**：Small/Medium/Large/XL 四族与 648×648 dense Large 回归通过；648×308、656×320、656×432、560×274 不裁切。
- **验证**：GUI CTest **52/52**、headless **34/34**；`qmllint` 5 文件；qml6 离屏 648×308 / 656×320 / 656×432 / 560×274 / 648×648 / 715×354 / 364×382 / 364×170 / 170×170；安装 `1.2.0-88` 并重启 plasmashell，Applet-103 仍为 656×320，无需删除重加。

### 13.9 CachyOS build 89：主窗口逐屏视觉对齐（popover / 伴侣 / 最近专注记录）

- **课程详情 popover**：`arrowEdge` 改为「弹出层所在卡片侧」，背景箭头画在对侧边缘；`cardRectForItem` 返回映射后的窗口坐标（计入滚动与工具栏），`placePopoverForItem` 下一帧再定位；切换底部 tab 自动关闭。视觉按 macOS `CoursePopoverView`：348 宽/16 内边距、标题 16/明细 12/标签列 32、8px 行距、备注顶对齐、8×28 色条、32px 渐变专注按钮、28px 底部按钮、28px 提示条、中性灰底。
- **托盘伴侣**：按 macOS `MenuBarCompanionView` 对齐字号与间距（11–13pt、卡片内边距 10、焦点横幅 86、紧凑行 34），页脚改为蓝色胶囊「打开主课表」+ 24×24 图标按钮 + 自适应退出按钮，隐藏空副标题，中性灰底。
- **最近专注记录**：按 macOS `StudyRecentRecordsCard` 重写：圆角 16/内边距 18/列距 14、标题 15、records 计数、红色「清空历史」+ 确认框、RowLayout 行（模式胶囊、13pt 等宽粗体时长、11pt 时间、按是否有课程动态行高 34/46、圆角 11 细边框）。
- **其余同步**：课表轴宽 44 与表头字号、日程页头部/卡片/行高、设置页标题/分类/滚动区、快速操作 popover 300×232、卡片冲突角标、popover 中性灰底、学习/统计卡片圆角 16。
- **验证**：GUI CTest **52/52**、headless **34/34**；隔离实例真机截图覆盖课程 popover、托盘伴侣、学习最近记录、设置、日程、课表；安装 `1.2.0-89` 并重启 plasmashell（主程序用户服务也已重启加载新版本），Applet-103 仍为 656×320。

### 13.10 CachyOS build 90：颜色专项——系统蓝、卡片对比度与统计配色

- **背景**：用户逐屏复核后指出 CachyOS 的颜色明显不如 macOS；build 89 期间只重做了布局/字号，色彩 token 仍沿用 KDE Breeze 强调色与部分非 macOS 调色。
- **强调色与文字**：`Theme.accent` 固定为 macOS 系统蓝（浅 `#007AFF` / 深 `#0A84FF`），不再读取 `SystemPalette.highlight`；`greenAccent` 使用 macOS 自适应绿（浅 `#1E8E3E` / 深 `#30D158`），`amberAccent #FF9500`；`cardTextColor` 的 `isLight` 阈值从 0.74 改为 macOS 的 0.62，并把非本周透明度、深色模式下浅色卡文字、日程/课程文字透明度按 `CourseCardView.swift` 的 `effectiveTextColor` 实现。
- **卡片**：`CourseCard.qml` 移除卡面投影；默认 `cardBorderColorMode=none` 时描边透明（仅 `subtle`/`cardColor` 绘制），事件卡与课程卡填充、强调条透明度、悬浮遮罩与 macOS 源码一致。`TodayAgendaView` 的 hero 改为 `color → color@0.85` 渐变并按 `isLight` 选择 `deepShade`/白色文字；日程任务行、课程行改为 macOS 的内嵌行填充（light `white@0.56`、hover `0.84`）与 hairline 描边；日选择器选中项改为实心强调蓝 + 白字，今日未选中为 `accent@0.12`。
- **统计页**：热力图色阶从红色改为强调蓝 0.32/0.58/0.82/1.0；环形图、图例、趋势柱/折线改用 macOS 的 accent、`#5B7FB5`、`#56A3A6`、`#C47A45`、`#9B59B6`、`#3498DB` 与琥珀色；指标卡数值色/单位/圆角/内边距/描边按 macOS `metricBox` 调整；`Canvas` 调色板在 onPaint 外预计算，避免 Qt 6 Canvas 上下文对 Theme 单例的解析问题，并把与 QQuickItem 冲突的 `palette` 属性改名为 `chartPalette`。
- **设置/弹层**：新增 `Theme.windowBg`（浅 `#ECECEC` / 深 `#1E1E1E`）作为 AppKit `windowBackgroundColor` 等价物；`SheetBackground` 增加 `sheetColor` 参数，设置窗口整体使用 windowBg，分组卡片使用 `#FCFCFC`；`AppearanceDialog`、`CourseEditDialog`、`SettingsSyncTab` 同步到新背景/Card 色。
- **其他**：tab 栏（胶囊 40/项 32/字号 13/间距 6）、工具栏标题行间距与 chevron、学习页子标签字号、课表今日列强调色底/描边、`WeekdayChipPicker` 选中态与周日→周六顺序、明亮模式 `aurora`/`midnight` 壁纸预设（改为 macOS 浅色渐变）、`focusDetailText`（去掉标题、改用 compact duration 与 countUp 目标倒计时）及对应测试、Plasma 小组件成功标签文字 `#1E8E3E`。
- **验证**：GUI CTest **52/52**、headless **34/34**；`qmllint`；隔离实例用 KWin ScreenShot2 抓取 01/04/06/20 并刷新 showcase，安装 `1.2.0-90`，重启主程序用户服务与 plasmashell，Applet-103 仍为 656×320。验证时会话被锁定，08 统计页与 12 popover 未重新截图（保留 build 89 图片），待解锁后补截。
- **交付包**：`dist/classflow-1.2.0-90-x86_64.pkg.tar.zst`（SHA-256 `9779c9ac8be1e3f63599b2cb97f39584b80971609aa543117205c972513a3e72`），已本机安装，未发布。

### 13.11 CachyOS build 91–123：毛玻璃材质、统计图 QML 化、内存/功耗与隐藏 bug 修复

- **应用内毛玻璃**：`FrostedMaterial.qml` 采样 `contentHost` 背景 → `ShaderEffectSource` → `MultiEffect`（blur + saturation + 圆角 mask）→ tint；标签栏、课程 popover、周 popup、快速操作 popup、MenuPopup 使用。固定材质只在打开/切 tab 时快照（`liveBackdrop:false` + 60/180ms 刷新），避免常驻背景采样导致 GPU/耗电升高。
- **独立窗口毛玻璃**：`WindowEffects` QML 单例封装 KF6 `KWindowEffects::enableBlurBehind`/`enableBackgroundContrast`；托盘伴侣、提醒 HUD、专注胶囊在 `Component.onCompleted`/visible 时启用。伴侣/HUD/胶囊表面透明度下调到 0.84–0.90；临时降到 0.35 做过全屏对照截图，确认 KWin 模糊了窗口后的 Konsole/桌面，再恢复。
- **统计图**：`StudyTrendChart.qml`（柱状 + `Shape` 折线 + 数值 + 图例）与 `StudySubjectDonut.qml`（`Shape` 描边环 + macOS 调色 + top5 图例）替换 Canvas；解决懒加载/启动路径 Canvas 空白，减少 Canvas FBO；`StudyStatsPanel` 只留数据聚合/布局。
- **内存/功耗**：`MainWindow` 每 60s 检查已关闭的懒加载 Window Loader 并置 `active=false`；`PillButton` 去掉颜色动画；实测空闲 10s CPU **0.0%**，新进程 RSS 约 298MB（build 90 292MB，含毛玻璃标签栏约 +6MB），设置窗口打开 +约 21MB（等待新 Timer 回收验证）。
- **验证**：GUI 54/54、headless 34/34；新增 `StudyStatsPanel` offscreen 实例化测试、build 101 About 页加载断言、build 105 设置页按钮断言；`qmllint`；最新包 `1.2.0-123` 已构建并安装（用户服务已重启，锁文件已解除），Applet-103 仍为 656×320。
- **build 92**：修正 `StudySubjectDonut` 的 `palette` 属性覆盖 QQuickItem 内置 `palette` 的 QML 告警，重命名为 `chartPalette`；无视觉变化。
- **build 93**：修正 `FrostedMaterial` 的绘制层级——tint 必须在 `MultiEffect` 之后叠加，否则会被模糊层完全覆盖，导致 popover/标签栏偏透明；修正后重拍 01/04/06/12。
- **build 94 隐藏 bug**：KF6 Wayland 把 BlurBehind 报告为不可用，但 `enableBlurBehind` 在 KWin 上实际有效；若不修，新的可用性 fallback 会让伴侣/HUD/胶囊恢复不透明。现对 KDE Wayland 假定可用（runtime 日志确认），其他合成器才回退不透明；offscreen/minimal 不调用 KWindowEffects。补 `icon` image provider 到 GUI 测试引擎；为标签栏刷新 Timer 增加初始化时序保护；磨砂层之上补画 GlassPanel/标签栏边框；趋势折线在 <2 点时隐藏。
- **内存/功耗（build 94）**：`MainWindow.unloadInactivePages()` 每 5 分钟释放非活跃日程/学习页；统计面板离开 2 分钟后释放；GUI 测试直接验证“关闭设置弹窗→深清理”“日程页卸载→重新加载”，避免仅靠 Timer 长等待。
- **build 95 QML 结构**：`StudyStatsPanel` 拆出 `StudyMetricCards.qml`/`StudyHeatmapCard.qml`；`StudyFocusView` 拆出 `StudyRecentRecordsCard.qml`；`TodayAgendaView` 拆出 `AgendaHeroCard.qml`；统计面板从 414 行减到 169 行。新增 GUI 回归覆盖学习页真实加载（`enableStudyModule`）与卸载。
- **build 96 QML/UI**：拆出 `StudyTaskListCard.qml`、`AgendaTaskPanel.qml`；学习/日程待办行改为 mac 风格的“标题+标签+日历到期日+重复”第一行、备注第二行；学习模式选中态改为浅蓝 accent@0.14。04/06 截图用隔离测试库两条示例待办展示行样式。
- **build 97 QML 结构**：新增 `FocusRing`、`FocusModeSelector`、`AgendaClassRow`；`StudyFocusView` 731→600 行、`TodayAgendaView` 657→507 行。
- **build 97 隐藏 bug**：自定义组件作为 Repeater delegate 时，组件内的 `property var modelData` 遮蔽了 Repeater 注入的 modelData，导致课程行 title/time/color 等全为 undefined、只显示标签。`AgendaClassRow` 改为 `required property var modelData` 并新增回归测试；04 已重新抓取确认课程行完整。
- **build 98 QML 结构**：新增 `StudyFocusClock.qml`，将目标、时长预设、引语、会话操作整卡拆出；`StudyFocusView` 600→323 行；学习页 GUI 加载测试覆盖。
- **build 99 设置页**：主题选项改为「跟随系统/浅色/深色」；移除菜单栏图标副标题；`PillButton` 增加边框覆盖，清空历史改为带描边白胶囊；设置内容高度收紧到 `contentColumn + 32` 消除滚动条；排查确认 60s 卸载 Timer 不会清掉可见设置窗口。
- **build 100 通知设置页**：对齐 mac 24（系统权限/通知授权/已允许）；移除提醒行副标题；设置窗口 `SlimScrollBar.autoHide` 让滚动条仅在悬停/滚动时显示。mac 专有的「弹窗样式/系统提示音/打开系统通知设置」未伪造，保留真实 D-Bus 可用性状态。
- **build 101 关于页**：按 mac 26 对齐实际应用图标、版本胶囊、平台说明、四行信息卡（运行平台/核心引擎/数据模式/开源协议）、GitHub 主页/复制版本按钮和版权；新增 `clipboard.svg` 图标。26 设置页已重拍，GUI 测试打开 About 页断言内容加载。
- **build 100 页面卸载实测**：隔离实例 `--open-tab` 依次加载 timetable→schedule→study→timetable，5 分钟非活跃卸载后 RSS 373,680→303,404 kB（−70,276），PSS 273,273→237,490 kB（−35,783）；`Private_Dirty` 171,740→171,704 kB 基本未回落，堆内存归还与关闭弹窗 RSS 仍待进一步采样/优化。
- **build 102 堆内存归还**：新增 QML 单例 `ProcessMemory.trim()`（glibc `malloc_trim(0)`），在关闭弹窗/非活跃页/统计面板卸载后 `Qt.callLater` 调用。验证用临时 30 秒页面卸载 Timer（正式仍 5 分钟）与临时日志：RSS 365,924→331,860 kB、`Private_Dirty` 163,808→135,220 kB，`malloc_trim` 返回 true；剩余私有内存仍高于启动约 18MB（QML/Qt 缓存）。日志/短 Timer 已移除，GUI 测试新增单例解析断言，52/52 通过。
- **build 103 设置页模块化**：`SettingsAiTab`、`SettingsCalendarTab`、`SettingsNotificationsTab`、`SettingsAboutTab` 四个独立 QML 模块，`SettingsDialog` 1362→470 行；Loader 传 `settings`/`notifAvailable`；GUI 测试逐一加载四个标签，通知/关于重拍无视觉变化。
- **build 104 通用设置模块与弹窗内存**：新增 `SettingsGeneralTab.qml`（225 行），`SettingsDialog` 470→260 行，六个设置标签全部独立；GUI 测试新增 `generalContent`。临时 15 秒弹窗卸载 Timer 实测关闭设置窗口后 RSS 323,404→301,768 kB、`Private_Dirty` 131,120→115,648 kB（PSS 255,720→239,735 kB），窗口列表确认已关闭；正式 Timer 仍为 60 秒，测试钩子已移除。
- **build 105 系统通知设置入口**：新增 `SystemSettingsLauncher` QML 单例，通知设置页「系统权限」卡片新增真实按钮，打开 KDE `systemsettings kcm_notifications`；缺 command 时按钮禁用。`systemsettings --list` / `kcmshell6 --list` 均已确认有 `kcm_notifications`。GUI 测试断言按钮存在；24 号截图已更新。mac 的「弹窗样式」「系统提示音」当时未伪造；build 113 用 KDE 只读状态补齐。
- **build 106 设置页视觉与空闲测量**：云同步驱动改为 `SelectField`（关闭/WebDAV/S3），AI 代码预览换行并隐藏横向滚动条；22/23/25 截图刷新。空闲 60 秒 `user=1 sys=0` ticks（≈0.017%，按 0.0% 记录），RSS 301,556 kB、`Private_Dirty` 116,832 kB。
- **build 107 主内容滚动条**：日程/学习/课表/托盘伴侣弹窗的 `SlimScrollBar` 默认隐藏，仅在悬停/滚动时显示；04/06 已重拍确认常驻滚动条消失。
- **build 108 滚动条默认**：`SlimScrollBar` 默认 autoHide=true，剩余弹窗/表单也采用 overlay；10 伴侣截图更新为当前“已结束/进行中/下一项/稍后”结构。
- **build 109 分钟定时器**：`minuteTimer_` 改为排程到下一墙钟分钟的单次 QTimer，可见时约 1 wake/min，隐藏仍 15min；空闲 60 秒 CPU 0.017%、RSS 298,208 kB。
- **build 110 测试与截图**：`nextMinuteDelayMs` 抽取并新增 6 个边界断言，GUI 53/53；08 统计与 12 课程 popover 用当前数据重拍。
- **build 111 定时器整合**：移除 60 秒 QML 清理 Timer，由 `AppState.minuteTick` 驱动弹窗卸载；窗口隐藏立即清理；GUI 测试通过真实信号覆盖清理链路，53/53。空闲 60 秒 CPU 0.017%、RSS 302,892 kB。
- **build 112 定时器重新排程测试**：测试专用短间隔将 QTimer 设为 50ms，300ms 内至少两次 `minuteTick`，确认真实 QTimer 会重新排程；生产策略不变。GUI 53/53。
- **build 113 系统通知状态**：新增只读 `SystemNotificationState` 单例，读取 `org.freedesktop.Notifications.Inhibited` 与 `plasmanotifyrc` 的 DND 静音标记；通知页补齐「弹窗样式 / 系统提示音」两行并刷新 24 截图。KDE 弹窗为瞬时提醒，不冒充 mac 的持续显示样式；不写入系统配置。
- **build 114 DND 配置单测与 50 截图**：`readMutedState` 对 KDE `[DoNotDisturb]` 标志提供纯函数并新增独立测试（54/54）；50 最近专注记录用当前卡片重拍。GUI 54/54。
- **build 115 WebDAV 表单**：修复 WebDAV 模式串显 S3 Path-Style 行，补 WebDAV 标题与 mac 风格标签，25 截图以 WebDAV 配置态重拍；测试覆盖 provider 切换时的行可见性。
- **build 116 云同步标题**：连接诊断区标题改为「连接测试」、同步策略区标题改为「自动同步」，与 mac 参考对齐；25 截图更新。
- **build 117 托盘伴侣**：抽离 `CompanionFocusBanner.qml`；修复进行中/下一项卡片副标题未计入高度导致的重叠；10 截图以焦点会话重拍。GUI 54/54。
- **build 118 伴侣下一项卡片**：抽离 `CompanionNextCard.qml`，修复抽离时遗漏的宽度绑定（进度条、标题省略、按钮右对齐），新增卡片高度回归断言；10 截图确认完整进度条与右对齐按钮。GUI 54/54。
- **build 119 伴侣时间线行**：抽离 `CompanionTimelineRow.qml`，完成/稍后列表共享委托，父文件降至 724 行；QML 组件测试通过。
- **build 120 伴侣底栏**：抽离 `CompanionFooter.qml`，动作改为信号；父文件降至 636 行。10 截图在焦点态重拍，含进行中/下一项卡片。
- **build 121 进行中卡片**：抽离 `CompanionOngoingCard.qml`，补齐宽度绑定并补组件测试；10 截图确认标题/专注胶囊恢复。GUI 54/54。
- **build 122 全天/空状态组件**：抽离 `CompanionAllDayStrip.qml`、`CompanionEmptyState.qml`，父文件降至 396 行；10 截图加入隔离数据库注入的全天事件；通知配置单测稳定化。
- **build 123 完成/稍后列表组件**：抽离 `CompanionCompletedSection.qml`、`CompanionLaterSection.qml`，父文件降至 241 行；展开行 QML 测试通过；10 截图确认布局。
- **交付状态（build 123）**：`dist/classflow-1.2.0-123-x86_64.pkg.tar.zst`（SHA-256 `b2b4cfc7f5479d4866f84ad861aeda6889c66ca01e72bc496e3d7890a837cc50`）已构建并安装为 **1.2.0-123**；用户服务已重启，安装后 MCP 传输校验通过。
- **截图**：01 在 build 111 刷新（主内容滚动条隐藏）；04/06 在 build 107 更新为自动隐藏滚动条；10 在 build 123 以焦点会话重拍（完整进度条+右对齐按钮+进行中专注胶囊+全天条目/下一项卡片）；08/12 在 build 110 用当前数据重拍；20/22/23/24/25/26 为设置页最新截图（24 在 build 113 刷新，25 在 build 116 以 WebDAV 配置态刷新）；50 在 build 114 更新，22/23/25 的功能集仍与 mac 参考不同。
- **限制**：固定材质不实时更新（性能取舍）；Plasma 小组件内部毛玻璃未做；Qt/QML 缓存仍使页面卸载后的私有内存高于启动约 18MB；KDE/KWin 的 blur-behind 对 layer-shell 的支持依赖合成器实现（本机已验证托盘伴侣）；AI/日历/云同步设置页的 mac 参考包含 CachyOS 尚未实现的功能（ChatGPT 隧道、EventKit 日历等），当前只对齐已有功能样式，不伪造缺失功能；通知页的「弹窗样式」「系统提示音」自 build 113 读取 KDE 真实状态（只读），KDE 不提供 mac 的持续显示弹窗样式；「打开系统通知设置」仅能启动桌面系统设置。

### 13.12 CachyOS build 124：提醒/待办 UI、Widget 功耗、内存回收与云同步空闲写放大修复

- **提醒 HUD 与日程待办**：`ReminderHudWindow` 倒计时文本改为依赖 `hud.tick`，15 秒 Timer 能真正把“15 分钟后”更新为“现在开始”；副标题不再因 countdown 徽标而隐藏，与 macOS 16/17 一致。`AgendaTaskPanel` 右侧改为 macOS 风格的「时钟 + 25m」时长胶囊（点击开始专注），任务行 `clip` + 标题 elide，避免窄窗口标签/胶囊溢出；新增离屏截图 `04b_agenda_task_duration_offscreen.png`、`16b_reminder_hud_subtitle_offscreen.png`。
- **学习页功耗**：`StudyFocusView.pageActive` 由 MainWindow 的当前 tab、窗口可见性和最小化状态驱动，45 秒引语 Timer 只在学习页可见且停留在「专注时钟」子页时运行。
- **内存回收**：`ProcessMemory.scheduleCleanup()` 在 0ms Timer 中处理 `QEvent::DeferredDelete` → `QQmlEngine::collectGarbage()` → `malloc_trim(0)`，不再在 Loader 对象尚未真正析构时立即 trim；关闭弹窗、非活跃页、统计面板卸载均改用该路径。GUI 测试覆盖单例调用。
- **Widget 功耗/跨日**：同一天也按墙钟 `nowMinutes` 重算 `today/ongoing/next/completed` 并保留 allDay；`main.qml` 增加分钟对齐 Timer，数据拉取从 60 秒降为 **5 分钟**，展开时即时刷新，午夜额外 `root.refresh()`。tooltip/compact 使用 `effectiveData` 快照；qml6 离屏 656×368 / 656×320 / 648×308 / 648×648 / 560×274 无裁切，实际 Applet 几何仍为 656×368。
- **云同步**：新增持久化 `stateFingerprint`（`cloud_sync.json`），仅在上传本地操作、首次 bootstrap 或检测到未记录的本地直接变更时发布 snapshot/manifest；空闲同步不再递增序号、重写快照或引发 peer 序号乒乓；endpoint/bucket/pathPrefix 变化会清空指纹/peer 序号并强制一次 bootstrap。新增 `IdleSyncKeepsSequenceAndSnapshotStable` 回归。
- **递归投影**：`CalendarEventProjector::occurrenceDates` 增加窗口起始日跳过；开放重复日程不再从数年前逐日枚举，多日跨周尾段仍保留，count 限制仍从原点计数。新增长历史 weekly/customDays 与 count 回归。
- **其它 bug**：`SystemNotificationState` 的 `Inhibited` 改为异步 DBus `Properties.Get`；S3/WebDAV 增加 `CURLOPT_NOSIGNAL`；WebDAV collection 变体与尾部 `/`、S3 空前缀 `back()`、WallpaperCache 亮度缓存、午夜统计缓存均有修复。
- **验证**：GUI CTest **58/58**、headless **37/37**、`qmllint`、离屏启动无 QML 错误、包内 `--widget-data`/MCP 传输通过；`1.2.0-124` 已安装，plasmashell 重启后 Applet-103 仍为 656×368。为遵守“不弹测试窗口”的要求，本轮截图使用 offscreen `grabWindow`/qml6，未启动可见主程序。
- **限制**：Widget 卡面仍不透明；FrostedMaterial 仍为打开时快照；真实第三方 WebDAV 仍为 `[UNVERIFIED]`；Qt/QML 缓存使卸载后的私有内存仍高于启动。

### 13.13 CachyOS build 125：同步 macOS Build 52–53、Widget 对齐与性能/结构精修

- **上游基线**：合并 `origin/main` 的 `63ca175`（macOS Build 52）与 `ce0bca5`（macOS Build 53），macOS 小组件 Swift 源码、测试、48 屏截图与 dist 产物同步到 build 53；上游旧 CachyOS 路径补丁由本地 `platform/notifications/` 当前架构替代，课程优先通知过滤保持通过。
- **Widget 对齐 Build 52**：`WidgetHeaderBar` 单行紧凑化（标题 + 内联日期范围/学期 + 8/8.5pt 状态胶囊）；`WidgetWeekGrid` 表头 30→26、月轴 9/9.5 与 7/7.5pt、星期 8.5/9pt、日期徽章 15/16、圆角 5；`gridCardTypography` 在 52/70pt 分档提升标题 +1pt、footer +0.5pt、行高 `字号 × 1.2`。
- **Widget 对齐 Build 53**：Smart XL 右栏隐藏重复周次/日期头部（左栏显示日期 + 周次徽章），左栏 232、栏距 9、内边距 10、列表间距收紧；Large 智能列表同步收紧 Header/周条/列表行距与内边距。
- **结构/性能/内存**：`WidgetCard` 拆为五个布局组件（Large / SmartXL / FocusedGrid / Medium / Small），并用 `Loader` 只实例化当前布局；`MenuBarTimelinePolicy` 增加 `MenuBarDayTemplate`/`snapshotFromTemplate`，Companion 分钟 tick 只重分区缓存条目；选中日议程模型按 revision/周/日缓存；托盘伴侣隐藏 5 分钟后卸载内容并触发 GC/堆回收。
- **验证**：GUI CTest **60/60**、Headless **39/39**、`qmllint`、qml6 多尺寸离屏渲染、包内 `--widget-data`/MCP 传输通过；`1.2.0-125` 已安装、plasmashell 已重启；当前 Applet-103 几何 656×336；截图 49b/49d/49e/49f 已更新/新增。
- **发布**：`main` 已推送 `origin/main`（合并 `1ca956f`、build 125 `7890361`、包入库 `8d46f86`）；手动触发 Release 工作流（run `49717301535`）成功更新 GitHub Release `v1.2.0`，附件含 `classflow-1.2.0-125-x86_64.pkg.tar.zst`（SHA-256 `1406b45b5b52d994563202152107e76e07dc35d10767c4ed81039be0a3ee1775`）及 macOS Build 53 产物。
- **限制**：Widget 卡面仍不透明；真实第三方 WebDAV 仍 `[UNVERIFIED]`；用户主程序 PID 77792 为安装 125 前启动的旧内存版本，未为不弹窗而重启。
### 13.14 CachyOS build 126–127：桌面小部件右键切换显示模式与即时刷新

- **交互入口**：Plasma 小部件右键菜单新增 `Plasmoid.contextualActions`：智能双视图、仅课程、聚焦周表（分隔）时间轴智能适配/全天 08:00-23:00；打开菜单时按当前 payload 同步勾选；点击后立即重新拉取 `--widget-data`，无需等待 5 分钟轮询或重启 plasmashell。
- **CLI/IPC**：新增 `classflow --set-widget-display-mode` 与 `--set-widget-time-range`；build 126+ 主程序通过独立 `classflow-widget-settings.sock` 写入设置并落盘后回执，旧版主程序或无主程序时回退直接更新 `database.json`，不会触发旧 `classflow-gui.sock` 的主窗口弹出。
- **文案/验证**：WidgetDialog 说明更新为 5 分钟轮询与右键切换提示；GUI CTest **60/60**、Headless **39/39**、`qmllint`、隔离 DB/IPC 回归通过；安装 `1.2.0-127`，Applet-103 几何保持 656×368。

### 13.15 CachyOS build 128：Smart XL 双视图排版精修与中文行高修复

- **排版**：Smart XL 左侧今日列表对齐 macOS compact 字号（标题 11、时间 10/8、meta 9、状态胶囊 8px/15 高、内边距 4/5、行高上限 38），周次徽章 18→16、今日计数 10px、行距 4；网格根间距 2→3 并传入 `fullGridScale`。
- **中文行高**：为卡片标题/footer 与今日行标题/meta 设置 `Text.FixedHeight` 行高，网格卡片标题底部锚定 footer 并裁剪省略，修复 CJK 回退字体行高偏大导致的两行标题与位置 footer 重叠。
- **验证**：GUI CTest **60/60**、Headless **39/39**、qmllint 全部通过；新增 49g 656×368 Smart XL 离屏截图；安装 `1.2.0-128`，Applet-103 几何保持 656×368。

### 13.16 CachyOS build 129：Widget 卡片圆角安全区、Smart XL 响应式左栏与布局性能精修

- **根因修复**：`WidgetCard` 新增 `contentLayer { anchors.fill: card }`，所有视图 Loader 在卡片边界内布局，SmartXL/Large 的 10px 与 Medium/Small 的 14px padding 从圆角卡片边缘起算，左上「12月…」不再落入 20px 圆角外被截断；`FocusedGridView` 边距 28/26→20/18 保持全宽网格原几何。
- **macOS 对齐**：Smart XL 左栏宽度按宽度 0.34×响应式（190–232，656 宽约 223）为右侧 7 日网格释放列宽；网格间距与 `fullGridScale` 对齐。
- **性能/结构**：`WidgetTodayList` 用整数模型 + `items[index]` 保留行 delegate，分钟刷新不再整批重建；SmartXL/Large/Medium 缓存 `visibleToday`/`hiddenToday`；`WidgetWeekGrid.totalBlocks` 轻量计数，block `typography` 单次计算。
- **验证**：GUI CTest **60/60**、Headless **39/39**、qmllint 全部通过；49g（656×368）与 49e（656×432）Smart XL 离屏截图刷新；安装 `1.2.0-129`，Applet-103 几何保持 656×368。

### 13.17 上游 Build 54–55 Core 修复移植（CachyOS build 130）

- **同步基线**：本地 fast-forward 至 `05498c5`（macOS Build 55 / Android 28）；Build 54 为 macOS 小组件时间线修复，Build 55 包含 Core 与 macOS 客户端修复。CachyOS 保留 build 129 提交线并移植 Core 部分为 build 130（本地提交，未 push/发布）。
- **ZIP 完整性**：`ZipArchive` 解压增加 4096 条目、128MB 单条目、256MB 累计上限、STORE 大小一致性、读取长度校验、CRC-32 校验与关闭错误检查；归档键顺序确定性；新增损坏/确定性/4097 条目回归。
- **重复/模型**：`normalizedFrequency` 支持 trim 与 `workday`；新增 `normalizedEndRepeatType`（`until_date`/`until`/`untildate` → `untilDate`）；`TaskRecurrence`、`normalizeEventRecurrence` 使用归一化；`Semester.totalWeeks` 1–60、`CourseSchedule` day 1–7 与节次区间解码钳制。
- **ICS/同步**：`ICSExporter` 按学期时区生成 VTIMEZONE，跳过非活跃周；`SyncEngine` 同 UUID 课时原位更新而不是落入重叠合并。
- **不适用项**：Build 54 小组件时间线视界修复不适用于 CachyOS（5 分钟轮询 + 本地墙钟分钟/午夜重算）；macOS 专属提醒/凭据/节次校验 UI 未移植。
- **验证**：GUI CTest **65/65**、Headless **44/44**；`build 130` 包内 MCP 校验通过；安装 `1.2.0-130` 并重启 plasmashell；Applet-103 保持 656×368。
- **交付包**：`dist/classflow-1.2.0-130-x86_64.pkg.tar.zst`（SHA-256 `33dc8dd04c0e700d4bedd5a14790952c5e6b41afdd77f11c834481d20cdf0131`），本地已安装，未 push/未发布。

### 13.18 上游 macOS build 56–60 对照：L/XL 小部件显示设置独立与同类 Bug 修复（CachyOS build 131）

- **macOS build 57（L/XL 独立显示设置，已移植）**：
  - `AppSettings` 新增 `widgetExtraLargeDisplayMode` / `widgetExtraLargeTimeRangeMode`，旧版 JSON 缺失时继承 `widgetWeek*`，并对非法模式/时间轴做归一化；`AppState::updateSettings`、`settingsMap` 与新增的设置卡片均支持四套配置独立编辑。
  - `WidgetDataFormatter` 输出 `extraLargeDisplayMode` / `extraLargeTimeRangeMode`（保留 `weekDisplayMode` / `weekTimeRangeMode` 兼容旧载荷）。plasmoid `WidgetCard` 在 `layoutMode === "xl"` 时解析 XL 字段，Large/Medium/Small 使用 L 字段，旧 payload 缺 XL 字段时回退继承 L 配置。
  - `WidgetDialog` 拆为「周课表 (L) 显示设置」与「巨幕周表 (XL) 显示设置」两张独立卡片（新组件 `ui/widgets/WidgetDisplaySettingsCard.qml`），说明文案与 macOS 参考一致；预览标题更新为实时效果预览（数据继续直接来自 `AppState` 内存模型）。
  - 新增 `classflow --set-widget-extra-large-display-mode` / `--set-widget-extra-large-time-range`，并升级独立设置 IPC socket 为 `classflow-widget-settings-v2.sock`；plasmoid 右键菜单按当前小部件尺寸写入对应 L/XL 配置并立即刷新；旧主程序或未运行时回退直接更新数据库。
- **macOS build 59（切换设置预览回退旧/示例快照）**：CachyOS `WidgetDialog` 预览始终读取 `appState.companionSnapshot`、`agendaDayItemsModel` 与 `computeTimetableLayout()` 内存实时数据，不读取共享 JSON 快照，不存在同款竞态；未移植不需要的 macOS `widget_data.json` 路径。
- **macOS build 60 / 56 同类 Widget Bug 排查与修复**：
  - **过期 >14 天快照**：CachyOS `WidgetCard.recomputeLiveData` 此前只清空今日列表，仍保留旧 `weekSchedule`/`nextWeekSchedule`；现与 macOS 一致同步清空，过期后网格不再显示旧课表。
  - **全部结束时列表**：`prioritizedToday()` 此前在条目 ≤ limit 时仍回显已完成项；现新增 `activeToday`（仅进行中/未开始），`prioritizedToday`/`remainingToday` 与各视图 `hiddenToday` 基于活跃条目，全部结束后展示「今日安排已结束」空态。
  - **高密度网格交互**：镜像 macOS build 56/60 的 36 卡片上限，`WidgetWeekGrid` 卡片数 >36 时仅课程保留点击深链，作息日程降级静态卡片，减少 focusedGrid 大量 MouseArea 的事件处理开销（Plasma 无 WidgetKit 归档卡死问题，但同款降载仍有益）。
  - **已确认无同款问题**：当前时刻红线使用本地墙钟 `nowMinutes`（非午夜日期）；`--widget-data` 每次直接读取数据库，无 `/tmp` 世界可读快照；Smart XL 仅构建实际使用的课程网格分支。
- **测试**：新增 `M1SettingsTest.WidgetDisplaySettingsSplitAcrossLargeAndExtraLarge`、`M3WaybarTest.WidgetPayloadCarriesIndependentLargeAndExtraLargeDisplaySettings`；`WidgetRolloverQmlTest` 覆盖 L/XL 独立解析、旧 payload 继承、全部结束清空活跃列表、过期快照清空周表与 XL 布局实际解析。GUI CTest **67/67**、Headless CTest **46/46**、`qmllint` 通过；隔离环境验证 CLI 直写数据库与 v2 IPC 双家族独立设置。
- **交付**：`dist/classflow-1.2.0-131-x86_64.pkg.tar.zst`（SHA-256 `5c8e7e3586effc182a0609cc55bb01cd00ab4e25e575caaca74222cc207a04ee`）已本机安装为 `1.2.0-131`，重启 plasmashell 验证 Applet-103 几何保持 656×368、无 QML 错误；旧 schema 数据库自动继承 L 配置（当前 smart / auto）。未推送 GitHub / 未发布 Release（另有 Android 平板端并行改动）。

### 13.19 CachyOS build 132：桌面小部件监听数据库即时刷新显示设置

- **用户反馈**：L/XL 显示设置已拆分，但在主程序 WidgetDialog 中修改后桌面小部件没有任何变化。
- **根因**：主程序 `AppState::updateSettings` 会防抖写回 `database.json`，而 plasmoid 只在 5 分钟 `dataRefreshTimer` 或右键命令后读取 `--widget-data`，没有监听设置落盘，导致最长 5 分钟内无反应。
- **修复**：plasmoid `main.qml` 新增 `Qt.labs.folderlistmodel.FolderListModel` 监听 `StandardPaths.GenericDataLocation/classflow` 下的 `database.json`，通过 `FileModified:FileSize` 签名变化在 300ms 防抖后调用 `refresh(true)`；刷新期间再次变更以 `refreshPending` 排队并在完成后立即补刷新；保留 5 分钟轮询作为兜底，并为 `Qt.labs.platform` 的 `StandardPaths` 增加别名导入。任何设置/课程/同步写入数据库后都会触发刷新，运行中的旧主程序 131 的设置保存也会立即生效。
- **验证**：确认 plasmashell 进程对 `~/.local/share/classflow` 建立 inotify watch；离屏渲染 656×368 验证 `extraLargeDisplayMode = coursesOnly/smart` 分别解析为 `focusedGrid`/`smart` 布局；GUI CTest **67/67**、Headless **46/46**、`qmllint` 通过；打包 `dist/classflow-1.2.0-132-x86_64.pkg.tar.zst`（SHA-256 `acb4266474befbad835eaff94d94c3103e48d0e35ee6550e583b49a05016a447`）并安装为 `1.2.0-132`，重启 plasmashell 后 Applet-103 几何保持 656×368；未推送/未发布。

### 13.20 上游 macOS build 61 对照：CachyOS 同类问题修复（CachyOS build 133）

- **上游 build 61 审查**：`c8a2694` 覆盖 P0/P1 修复、性能优化与 UI 拆分。CachyOS 端逐项对照后确认存在同类问题的部分已修复；平台专属项（EventKit 系统日历同步、ChatGPT 隧道进程治理、WidgetKit/CoalescingDatabaseWriter 启动门控、macOS UI 文件拆分）不适用或 CachyOS 已有等价实现，保持现状。
- **同步合并矩阵（核心）**：
  - `PomodoroTask` 新增可空 `updatedAt`，支持旧 `completedMinutes`/ISO 时间戳读写；`AppState` 的 addTask/updateTask/toggleTaskCompleted/stopFocus 及 MCP task/focus 处理器在任务变更时写入 `updatedAt`。
  - `SyncEngine::mergeTask` 移植新版字段级合并：`updatedAt` 新旧主版本判定与显式清空、单侧时间戳非严格回退、snapshotById 相同时间戳字典序可交换、`operationUpdate` 以 `op.timestamp` 兜底；始终单调保护 `completedPomodoros`/`totalFocusMinutes`/完成状态与最早 `completedAt`；`courseId/courseName` 成对补全、`targetMinutes/estimatedPomodoros` 联动、重复规则整组原子合并并归一化空集合。
  - `WeekPattern` 新增 `expandedWeeks`/`canonicalized`，`custom` 过滤 <1 并去重；`SyncEngine::canMergeOverlappingSchedules` 对齐房间/教师空值兼容、自定义时间、周次重叠及「相同节次区间或相同周集合」双重约束，合并后周表规范化为 All/Odd/Even/Custom；同 UUID 课表迁移继续原位更新。
  - `applyPeerOperation` 的课程 UPDATE 改为合并 `credit`/`notes`/课表而不是整体覆盖；新增 `pomodoroRecord` DELETE 处理并写入墓碑；peer 修订读取失败时保留上次成功游标供下次重试，不再跳过未读修订。
  - `S3StorageProvider::listObjects` 增加 continuation token 循环保护，避免云端异常响应导致无限分页。
- **Core/IO 修复**：
  - `ScheduleMutationCoordinator` 在 `ThisAndFuture` 的 `futureWeeks` 为空时不再追加空周次课程副本。
  - `TaskRecurrence` 对 `startDate`/`dueDate` 去空白并支持 `YYYY-MM-DDTHH:mm` 前缀日期，同时保留 due 时间后缀。
  - `ICSImporter` 使用属性名/参数解析（支持 `UID;X=...`、`SUMMARY;LANGUAGE=...` 等）、单遍反转义（`\n`、`\\n`、`\,`、`\;` 与未知转义保留），跳过没有有效教学周的 ICS 事件。
- **验证**：新增/扩展 C++ 回归覆盖 `WeekPattern` 规范化、`PomodoroTask.updatedAt` JSON、ICS 参数/反转义/空周、TaskRecurrence 前缀日期、ScheduleMutation 空 future、同步合并矩阵（任务时间戳/进度/课程绑定/重复规则/课表合并约束）、课程 UPDATE/pomodoroRecord DELETE、任务操作时间戳兜底、peer 修订失败重试、AppState 任务更新时间戳。GUI CTest **78/78**、Headless CTest **57/57**、`qmllint` 通过。
- **交付**：`dist/classflow-1.2.0-133-x86_64.pkg.tar.zst`（SHA-256 `a2487e395e7d5fd63859929903c715224096a93e10e64c062359a7214fd5cf7d`）已本机安装为 `1.2.0-133`；未触碰 Android 平板端并行改动，未推送/未发布。

### 13.21 CachyOS build 134：代码/UI 与功耗审计精修

- **背景**：按用户要求对 CachyOS 端做一轮完整代码/UI 审计：查隐藏 Bug、优化性能/CPU/内存/耗电、对照 macOS 结构整理，并只读核对上游 macOS 修复是否同样影响 Android 平板端（Android 由并行 Agent 修改，本轮未改动 Android 文件）。
- **核心 Bug 修复**：
  - **专注暂停双重计时**：`pauseFocus` 只记录 `pausedAt`，`resumeFocus` 统一结算 `accumulatedSeconds` 并重置 `startedAt`（此前暂停时结算一次、进行中时间继续累计，恢复后会重复计算）。新增 `M1ModelTest.FocusSessionPausedElapsedDoesNotDoubleCount`。
  - **任务目标时长**：`updateTask` 支持 `targetMinutes`（>0 设置，否则清除），补齐任务编辑路径。
  - **通知/托盘刷新**：`updateSettings` 将 `enableFloatingReminderHUD`、`enableTimeSensitiveAlerts` 纳入通知重建条件；`updateTimetableProfileSections` 节次时间变更后重建通知；`applyCancellationCleanup` 递增 payload generation 并刷新通知与托盘摘要。
  - **级联删除与同步墓碑**：`deleteSemester` 级联清理该学期的课程、课表、例外、日程事件与专注任务并写 tombstone（同时清除被删任务的 `activeTaskId`）；`deleteCourse` 为关联例外写 tombstone；`cancelCourseOccurrence` 为移除的课表写 `schedule` tombstone、清理并墓碑关联例外，新例外按 `scheduleId + originalDate` 去重覆盖；`restoreCancelledOccurrence` 删除例外时写 tombstone。
  - **云同步并发安全**：新增 `CloudTaskLifetime` 共享生命周期，detached 云任务回调在 AppState 析构后不再投递（修复析构期 use-after-free）；新增 `payloadGeneration_` 并在 `saveAndRefresh` / `saveFocusStateOnly(true)` / `saveTasksOnly` / 清理应用时递增，同步完成时 revision 或 generation 变化即判定本地有修改并放弃旧快照覆盖。
  - **ICS 导出/导入**：导出前按当前学期过滤课程、例外与日历事件；导入解析属性参数 `TZID`、`VALUE=DATE` 与 UTC `Z` 后缀并转换到学期时区，全天日期正确落为 date-only；清理日期/时间格式化截断警告与未用 helper。
  - **S3 分页保护**：`listObjects` 对空/重复 continuation token 立即终止，避免异常响应导致无限分页。
  - **日程模型通知**：`agendaDayItemsModel` 改由专用 `agendaDayChanged` 信号驱动，日程页隐藏时不再每分钟随 `liveClockChanged` 重建模型。
- **UI/视觉精修**：
  - 课表日视图仅当所选日为今天时显示当前时间红线。
  - 专注模式切换器选中态改为 macOS 风格实心 accent 背景 + 白色图标/文字；暂停态隐藏时长预设按钮。
  - 暗色主题 `PillButton` 文本改用深色，修复白底白字。
  - 桌面小部件周表表头改用与网格列一致的绝对列坐标，修复 Smart/XL 日表头漂移与溢出；今日列表状态色按明暗主题分别取色（暗色 `#30D158`/`#FFB340`）。
- **测试与验证**：新增 `M1BackupAndICSTest.IcsImporterConvertsUtcTzidAndDateOnlyValues`、`M1ModelTest.FocusSessionPausedElapsedDoesNotDoubleCount`、`M4AppStateTest.SemesterDeletionCascadesAndIcsExportFiltersSemester` 及任务/专注断言；GUI CTest **81/81**、Headless CTest **59/59**、`qmllint` 通过；离屏渲染核对 656×368 小部件；安装 `1.2.0-134`，重启 plasmashell 后 Applet-103 几何保持 656×368、无 QML 错误。
- **交付**：`dist/classflow-1.2.0-134-x86_64.pkg.tar.zst`（SHA-256 `ba9146cc4ce67e8f3506426fdac63d364c4d3a1c23b3be2e8e0bfd3be07c502c`）已本机安装为 `1.2.0-134`；未推送 / 未发布 Release。
- **Android 只读对照记录（供并行的 Android Agent 参考，本轮未改动 Android）**：
  - `MainScreenHost.kt` 的 `THIS_AND_FUTURE` 删除忽略 Odd/Even 周模式；删除课程/课表遗留 exceptions 与 tombstones。
  - `SyncMergeRules.kt` 将显式 `targetMinutes=45` 误判为未设置；`ClassFlowViewModel.kt` 创建专注学习任务未写 `updatedAt`。
  - `S3StorageProvider.kt` XML 实体双重解码且不支持数字实体；`CalendarCancellationCleanup.kt` 未归一化 `frequency`。
  - `WidgetsAndAppearanceDialogs.kt` / `WidgetDataManager.kt` 预览回退示例数据且组合期写快照；`FullSyncManager.kt` 旧 bundle 丢周次边界/自定义时间，pattern 大小写敏感。
  - `TaskRecurrence.kt` 空白 due 返回空串而非 null 且继承旧时间戳；`ReminderPlan.kt` 课程重叠缺 section 回退。
- **已知未修（后续可跟进）**：`SyncEngine` peer ingest 覆盖本地未同步编辑且应用 peer 后未重新发布合并结果、`LocalSyncRebase` 未接入云端同步；`ICSExporter` 的 VTIMEZONE 仍未生成 DST 规则、ICS RRULE 导入未展开；Agenda popover 仍居中定位、课表网格选卡重建与高度自适应、统计图表细节、Widget fullGridScale 上限等 UI 精修项。

### 13.22 CachyOS build 135：性能/UI 细节续修与统计真值修复

- **性能与功耗**：
  - 课表选中卡片不再重建全部 `CourseCard` delegate：新增 `baseLayoutCards` 缓存无选中布局，仅当选中项是原本被课程遮挡的日历事件时才重新计算重叠布局；普通课程/日程选中只更新选中态绑定。
  - 托盘 SNI 摘要缓存标题/副标题，文案未变化时不再每分钟写 D-Bus tooltip。
- **UI/macOS 对齐**：
  - 课表 `periodHeight` 按 macOS `dynamicPeriodHeight` 逻辑随窗口高度拉伸（`max(configuredPeriodHeight, floor(available / sectionCount))`），保留用户设置的 `gridHeight` 为最小值，空间足够时铺满而不产生多余滚动。
  - 日程页课程行点击后的 popover 改为按行矩形锚定（左右自动翻转、上下回退），替代原先固定窗口中心 `(width/2, 180)` 的定位；英雄卡片保留原有回退路径。
  - 统计页：热力图采用 15×14 单元格 / 5px 间距与 5 格图例（含 0 档），跳过未来日期；趋势图 `maxMinutes` 下限 60、橙色虚线（CustomDashLine 4/3）+ 数据点、图例圆环；学科环形图补上「+ 其余 N 项」汇总行，默认范围改为近 30 天以对齐 macOS。
- **隐藏 Bug**：
  - 统计页周/月趋势与学科分布（7/30/年）及「共记录 N 次专注」/清空确认此前读取仅保留最近 20 条的 `pomodoroRecordsModel`，超过 20 条记录会被截断；新增全量 `statisticsRecordsModel`（最小字段）与 `totalPomodoroRecordCount`，统计面板、最近记录卡和清空确认改用全量，`pomodoroRecordsModel` 保持 20 条上限。
  - 热力图等级阈值对齐 macOS（>100=4，>50=3，>25=2，>0=1）。
  - ICS 导出 `VTIMEZONE` 由固定 1970 单一 STANDARD 改为按学期日期窗口探测时区转换，输出初始 STANDARD/DAYLIGHT 及各 DST 切换组件（TZOFFSETFROM/TO、TZNAME、按旧偏移换算本地墙钟的 DTSTART）；无 DST 时区保持单组件。
- **测试与交付**：新增 `M1BackupAndICSTest.IcsExporterWritesDaylightTransitionsInVTimezone`，扩展 `Top20FocusHistorySortedNewestFirstAndAnalyticsValid` 全量统计断言与 GUI 课表布局/统计卡数据实例化回归；GUI CTest **82/82**、Headless CTest **60/60**、`qmllint` 通过；`dist/classflow-1.2.0-135-x86_64.pkg.tar.zst`（SHA-256 `fbb9fc47c22de253550679081981b32b4a1da52ee9ca5c6d0679597e1da78ae2`）已本机安装为 `1.2.0-135`；未推送 / 未发布，未触碰 Android。

### 13.23 CachyOS build 136：SyncEngine 持久化序列恢复与同步策略核对

- **上游 build 61 遗漏项移植**：`SyncEngine::executeSync` 在首次发布前读取自身 `device_manifest.json` 时，新增 `restoredLocalSequenceAhead` 判断——若持久化 `localSequence` 领先于云端 manifest 的最新序列（离线编辑跨进程重启保留），直接按未入队本地修改处理并重新发布快照，不再因缺少 fingerprint 或把旧快照当权威而丢失本地编辑；判断复用已有发布分支，不会额外递增序列。
- **合并策略核对**：build 133 已移植 build 61 的同步合并矩阵（任务时间戳/进度、课程 UPDATE 合并课表、重叠课表约束、`WeekPattern` 规范化与去重、修订单/删除墓碑、PomodoroTask 更新合并等），本轮复核 `SyncEngine` 与 macOS 逐段差异后确认主路径一致；CachyOS 在应用层用 `payloadGeneration_` 整包丢弃同步期间的本地并发编辑（保留本地数据并提示重试），因此不接入 macOS 的 `LocalSyncRebase` 合并路径；peer snapshot 覆盖策略与 macOS 当前实现保持一致。
- **测试与交付**：新增 `M2SyncEngineTest.PersistedLocalSequenceAheadOfManifestRepublishesSnapshot` 覆盖序列领先重启场景的 manifest/snapshot 重新发布；GUI/combined CTest **83/83**、Headless CTest **61/61**、`qmllint` 通过；`dist/classflow-1.2.0-136-x86_64.pkg.tar.zst`（SHA-256 `38ada8eaa5161f315cc1267f19e6254688292b7e67c8dbab3737364eae3ed151`）已本机安装为 `1.2.0-136`；未推送 / 未发布，未触碰 Android。

### 13.24 CachyOS build 137：CachyOS 与 Android 弹窗样式统一（macOS 暂未改动）

- **范围说明**：按用户要求先统一 CachyOS 与 Android 的弹窗/选择器样式；macOS 端本轮保持未改动（无 Mac 真机验证条件），后续推送 GitHub/Release Notes 时注明此边界。
- **共享标题栏组件**：新增 `ui/components/SheetHeader.qml`（48px 高、透明背景、16px 粗体标题 + 可选 11px 副标题、右侧默认插槽操作区 + 1px 底部分隔线）与 `EditorSheetHeader.qml`（取消左 / 居中标题与副标题（或自定义居中内容，支持 ScheduleItemDialog 的 日程/待办分段）/ 主色 `PillButton` 确认右 + 分隔线）；注册到 `apps/cachyos/CMakeLists.txt` QML_FILES。
- **弹窗底色/圆角/遮罩统一**：所有 `Dialog` 的 `SheetBackground` 改为 `sheetColor: Theme.windowBg`，去掉浅色模式下白色顶部条与 `#F2F2F7`/`#15161A` 内容底色；`Overlay.modal` 统一 `rgba(0,0,0,0.18)`；弹窗圆角统一由 `SheetBackground` 提供 14px 发丝描边；保留原有按内容设定的桌面宽度（设置 530、外观 520、小组件 640、事项管理 560 等）。
- **逐弹窗统一**：
  - `CourseEditDialog`、`ScheduleItemDialog`、`TimetableProfilesDialog`（含内嵌编辑弹窗）、`SemesterSectionsDialog`、`SemesterCreateDialog`、`SemesterManagerDialog`（含内嵌编辑弹窗）改用 `EditorSheetHeader`/`SheetHeader`，去掉底部重复按钮条（保留精简提示条）并同步修正滚动区高度（56/58/54→48）；
  - `AppearanceDialog` 改为 `SheetHeader` + “恢复默认”（danger 胶囊）+“完成”主胶囊；`WidgetDialog`、`EntityManagerDialog` 头部改 `SheetHeader`（添加按钮统一 tinted 胶囊、完成主胶囊），事项管理删除确认 Popup 增加 `SheetHeader`；
  - `ImportPreviewDialog`、`PasteJsonDialog` 头部改 `SheetHeader`，粘贴 JSON 底部操作改标准胶囊按钮；`ConfirmDialog` 改为 `SheetHeader`+正文+底部胶囊操作（圆角 14/窗口底色）；`ColorPickerDialog` 去掉渐变圆角 18 自绘面板，改 `SheetBackground` 窗口底色 + `SheetHeader`（取消/保存）+ 内容缩放适配；`DatePickerField` 日历弹层改用 `SheetBackground` + 0.18 遮罩；
  - `SettingsDialog` 已是 48px 标题 + 窗口底色 + 主胶囊，保持不变。
- **弹出菜单圆角**：`MenuPopup` 10→12px，`CoursePopover` 与 `MainToolbar` 弹层 16→14px，`TimetableGridView` 槽位菜单 10→12px，与 Android `ClassFlowDropdownMenu` 12px 对齐。
- **验证/产物**：`qmllint` 通过；CMake 全量构建成功；`QT_QPA_PLATFORM=offscreen ctest --test-dir apps/cachyos/build` GUI CTest **83/83** 通过（含 QML 引擎加载与小组件测试）；`scripts/package_cachyos.sh` 生成并校验 `dist/classflow-1.2.0-137-x86_64.pkg.tar.zst`（SHA-256 `545abf7f81285ef9765f68abcbe7b262e9fedbe6f2c66db25a202081d53fe236`），MCP 30 工具/桌面文件校验通过；已通过 `sudo -n /usr/local/bin/classflow-update` 安装为 `classflow 1.2.0-137`；`dist/SHA256SUMS.txt` 已追加。
- **限制**：未对全部弹窗逐屏截图/桌面真机点击验收（仅 QML 引擎与组件级测试通过）`[UNVERIFIED]`；macOS 未改动；未 commit/push/发布。

### 13.25 CachyOS build 138：弹窗标题栏与内容边距对齐修正

- **问题**：build 137 统一 48px 标题栏（标题左边距 20px）后，部分弹窗正文仍沿用旧的 16/18/22/24px 水平内边距，导致顶部标题与下方内容在视觉上相差 2–4px。
- **修复**：`CourseEditDialog` 编辑列 16→20（宽 -32→-40）、`PasteJsonDialog` 错误提示 22→20、`SemesterCreateDialog` 表单列 24→20（-48→-40）、`SemesterManagerDialog` 内嵌编辑框 18→20（-36→-40）与底部提示 22→20、`SemesterSectionsDialog` / `TimetableProfilesDialog` 内嵌编辑列与模板行/提示 22→20（-44→-40）；`EditorSheetHeader` 的“取消”点击区左偏移 12→8，使文字视觉起点也对齐正文 20px；其余弹窗（设置/外观/小组件/事项管理/日程与待办编辑器/确认框/颜色选择器）已为 20px。
- **验证/交付**：`qmllint`、CMake 构建、offscreen GUI CTest **83/83** 通过；`dist/classflow-1.2.0-138-x86_64.pkg.tar.zst`（SHA-256 `7fe2d0ce136f938d897f6ecb673ce06bd9c7557faa2b58fe823a49b6ce35d6e5`）打包校验并安装为 `classflow 1.2.0-138`，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。

### 13.26 CachyOS build 139：滚动条宽度导致的弹窗错位修复与设置时间表编辑按钮恢复

- **错位根因**：`ScrollView` 在内容超出出现 `SlimScrollBar`（宽 12px）时，`availableWidth` 会缩小 12px；外观/偏好设置/上课时间等弹窗的 `contentWidth` 与内部容器宽度仍绑定 `availableWidth`，导致右侧卡片比顶部标题栏按钮内缩约 10–12px（左侧保持 20px 对齐，视觉上"顶部与下边内容错位"）。
- **修复**：将 `SettingsDialog`、`AppearanceDialog`、`WidgetDialog`、`TimetableProfilesDialog`（主列表与内嵌编辑弹窗）、`SemesterSectionsDialog`、`CourseEditDialog`、`ScheduleItemDialog`、`SemesterManagerDialog` 的 ScrollView 内容宽度统一改为绑定 `scroll.width`（`contentWidth: width`），滚动条仍叠加在 20px 右边距内，不再挤压正文卡片。
- **设置时间表编辑/新建按钮无响应**：此前统一弹窗底部时误删文件末尾的 `openNewProfile()` / `openEditProfile(profile)` 两个函数，点击铅笔与新建只触发未定义函数。已恢复并置于根 Dialog 作用域内；隔离实例实际打开“编辑课表信息”内嵌弹窗验证通过，日志无 TypeError。
- **验证/产物**：隔离实例渲染截图实测：课表外观标题/右侧胶囊/白色卡片左缘 25 raw px（20px 逻辑）、右缘 624（右侧内缩 25 raw px）完全对齐；`设置时间表` 主卡片与标题/右侧胶囊同为 20px 内缩；`交叉编译`构建通过，offscreen GUI CTest **83/83**；`dist/classflow-1.2.0-139-x86_64.pkg.tar.zst`（SHA-256 `f513109b3fbf636494feda7454a9552a6c45f99006b61cd5b0bfea7890b3faee`）打包校验并安装为 `classflow 1.2.0-139`，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。

### 13.27 CachyOS build 140：弹窗内容区覆盖圆角边框导致顶部/正文 1px 错位修复

- **用户截图定位**：偏好设置、设置时间表、课表外观的左右上角边框处可见 1px 台阶，正文区域比顶部标题区每侧宽约 1 个物理像素，同时盖住了 `SheetBackground` 的 0.5px 边框与圆角。
- **根因**：`Dialog` 的 `contentItem` 是 `SheetBackground` 的兄弟节点，不随 sheet 面板 `clip: true` 裁切；其中 `ScrollView` 自带的 `background: Rectangle { color: Theme.windowBg }` 以及 `ImportPreviewDialog` 的全幅背景 `Rectangle` 以方形铺满内容区，覆盖了圆角外缘与描边，造成"窗口顶部和下边内容错位"。
- **修复**：移除 `SettingsDialog`、`AppearanceDialog`、`TimetableProfilesDialog`、`CourseEditDialog`、`ScheduleItemDialog` 中 ScrollView 的不透明全幅 `background`（改 `background: null`，由 `SheetBackground { sheetColor: Theme.windowBg }` 统一提供底色），移除 `ImportPreviewDialog` 的全幅背景 Rectangle；其余弹窗（WidgetDialog/SemesterSectionsDialog/SemesterManagerDialog/PasteJsonDialog）本身无全幅底色，圆角边框保持完整。
- **验证/交付**：隔离实例重新渲染偏好设置与课表外观，逐行检测 sheet 左右边缘在全高一致（无 1px 台阶），圆角与描边完整；offscreen GUI CTest **83/83** 通过；`dist/classflow-1.2.0-140-x86_64.pkg.tar.zst`（SHA-256 `d983bde81e534f2f23b0c75dcd8d3ad0205f911572e5e42176f3ade124f309d0`）打包校验并通过 `classflow-update` 安装为 1.2.0-140；`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。

### 13.28 CachyOS build 141：云同步设置合并与日视图今日高亮修正

- **云同步设置合并**：`SettingsSyncTab.qml` 将“云同步服务 (BYOC) / WebDAV 与 S3 配置 / 连接测试”合并为单张 `syncServiceCard`（`syncServiceColumn` 自适应高度）：同步驱动、服务商字段、保存连接配置/测试云端连接/清除钥匙串凭据同一卡片；`自动同步` 与 `多端同步` 保持独立。同步更新 `test_platform_ui.cpp` 检查 `syncServiceCard` / `syncEndpointRow` / `pathStyleEndpointRow` 的可见性，替换已移除的 `webdavConfigHeading`。
- **日视图今日高亮**：`TimetableGridView.qml` 日视图（`dayMode`）不再绘制今日列的 accent 透明底、描边与槽位浅色覆盖，仅周视图保留今日列高亮；当前时间红线保持。
- **验证/产物**：增量构建通过；`ctest -R M4AppStateTest.DomainMutations...` 通过（含设置弹窗 QML 加载与同步页检查）；`dist/classflow-1.2.0-141-x86_64.pkg.tar.zst`（SHA-256 `2a152b48dc438f1fd8ebb5b5d8e04f3a482870c73b5c08474a8add7a5c79524e`）打包、桌面文件与 MCP 30 工具校验通过；`dist/SHA256SUMS.txt` 已更新。macOS 未改动（提交 GitHub 时注明）；未 commit/push/发布。

### 13.29 CachyOS build 142：同步操作行可见性与周期任务/托盘刷新修复

- **云同步关闭入口**：build 141 合并同步卡片时误将“保存连接配置/测试云端连接/清除钥匙串凭据”操作行放进 `provider !== "none"` 可见条件，选择“关闭”后无法保存关闭状态。build 142 恢复 `syncActionRow` 与前置分隔线始终可见（驱动为 `none` 时配置字段隐藏，测试按钮禁用，保存仍写回 `provider: none`）。
- **周期任务去重**：`toggleTaskCompleted` 在生成周期后继前检查 `pomodoroTasks` 是否已有相同 ID，避免“完成→取消完成→再完成”追加重复后继。
- **托盘刷新**：主窗口 `toggleCompanionWindow()` 显示伴随弹窗前及 `TrayCompanionPopup.onVisibleChanged` 显示时主动调用 `appState.refreshLiveSnapshots()`，减少主窗口隐藏后 15 分钟定时器导致的“剩余/下一项”滞后。
- **验证/产物**：增量构建通过；`ctest -R "M1MutationAndTaskTest.ScheduleMutationAndTaskRecurrenceWorkDeterministically|M4AppStateTest.DomainMutationsUuidRotationTaskRecurrenceCleanupAndQmlEngineLoad"` 2/2 通过；`dist/classflow-1.2.0-142-x86_64.pkg.tar.zst`（SHA-256 `3d7b9ca61ec56f07caacd5c4b063953e91c6407110ef8522da360a341b71dfa1`）打包校验并安装为 `classflow 1.2.0-142`；未 commit/push/发布。


### 13.30 CachyOS build 143：课程/日程详情删除与停课无响应、课程专注未关联目标修复

- **详情删除/停课无响应**：build 141 重写 `ConfirmDialog.qml` 后在 `contentItem` 内新增 `Text { id: messageText }`，与根对象 `property string messageText` 重名；`openConfirm()` 执行 `messageText = message` 时异常中断，`open()` 未调用，因此所有走 `showConfirm` 的入口（详情左下角垃圾桶、停课、删除确认等）点击无反应。将 `Text` id 改为 `messageLabel` 并更新高度绑定，确认框在已有非模态 Popover 打开时也能正常弹出。
- **开启课程专注**：`CoursePopover` 原来调用 `startFocusForItem(item.title, "")` 直接启动无关联番茄钟。新增 `AppState.startFocusForCourse(courseId, courseTitle)` 对齐 macOS `startFocusForCourse`：在当前学期未完成待办中按 `courseId` 或 `courseName` 复用；否则创建「`课程名` 课前预习与复习」待办（关联课程 ID/名称、预计 2 个番茄、日常重要优先级、插入列表首位）并设为当前目标；随后切换到学习页（不自动启动计时）。`MainWindow` 的 `onRequestStartFocus` 改调该接口。
- **验证/产物**：新增回归 `M4ConfirmDialogTest.OpensFromAnActiveNonModalPopup`、`M4FocusParityTest.StartFocusForCourseLinksOrCreatesTaskAndJumpsToStudy` 及既有焦点历史/偏好测试共 4/4 通过；`qmllint` 通过；`scripts/package_cachyos.sh` 生成并校验 `dist/classflow-1.2.0-143-x86_64.pkg.tar.zst`（SHA-256 `457e045c653c4870bb5d058a774750e7c62e7990d6546044a1053df8f7169251`），MCP 30 工具/桌面文件校验通过。未 commit/push/发布；macOS 未改动。


### 13.31 CachyOS build 144：专注目标支持自定义输入（Android 同步，macOS 暂不改动）

- **CachyOS**：`AppState.setFocusTargetTitle(title)` 在当前学期未完成待办中按标题复用，否则创建「自定义目标」待办（2 番茄、日常重要、插入列表首位）并设为当前目标；`StudyFocusView` 的目标菜单新增「自定义目标…」与弹窗（`EditorSheetHeader` + `ValueField` 输入，回车/确定提交），番茄钟与正向计时共用。`ValueField` 补充 `accepted()` / `focusInput()`。
- **Android**：`StudyScreen` 目标下拉新增「自定义目标…」项与 `ClassFlowFormDialog` 输入框，支持输入名称并复用/创建 `StudyTask`（`estimatedPomodoros=2`）后设为当前目标；`resolveCustomFocusTarget()` 抽为纯函数并新增 `FocusTimerStateTest.customFocusTargetReusesUnfinishedAndCreatesNewTask`。
- **验证/产物**：CachyOS 相关 GUI 测试 5/5（含新增 `SetFocusTargetTitleReusesOrCreatesUnfinishedTask`）通过，`qmllint` 通过；Android `:app:testDebugUnitTest` + `:hyperos-adapter:testDebugUnitTest` 共 241 项通过，`:app:assembleRelease` 成功（versionCode 114）。`dist/classflow-1.2.0-144-x86_64.pkg.tar.zst`（SHA-256 `25d51ece0febdd2209f6887cfd0d187ddffcab9f2f9cd05ffc1573082f8a46ca`）与 `dist/ClassFlow-Android-1.2.0-build114-preview.apk`（SHA-256 `23d3cc3b20d898cb5d8562ae2ccf1190b7170b7f3b29d57bbc983ed35e852fa8`）。macOS 端未改动；未 commit/push/发布。


### 13.32 CachyOS build 145：自定义专注目标弹窗输入框与说明文字越界修复

- 用户截图确认 `StudyFocusView` 自定义目标弹窗中说明文字与 `ValueField` 超出 360px 圆角面板右缘：内层 `Column` 仅设置左右 `padding`，但子项宽度仍绑定父级整宽 `parent.width`。
- 修复：内容列改为 `x: 20; width: parent.width - 40` 并移除左右 padding；`Text` 与 `ValueField` 以 320px 内容宽度对齐，右侧保留 20px 边距。Android 自定义目标入口与「自由专注」统一单行高度（移除多余 `heightIn(min=48.dp)`，保留 12dp 横/8dp 纵内边距）。
- 验证/产物：`qmllint` 通过；`dist/classflow-1.2.0-145-x86_64.pkg.tar.zst`（SHA-256 `df80b3a0a3714f62aac248219b8265007f54be3922020d9de78def30d3a0b91b`）打包、桌面文件与 MCP 30 工具校验通过并安装为 `classflow 1.2.0-145`。未 commit/push/发布；macOS 未改动。


### 13.33 CachyOS build 146：提醒 HUD 模糊区域收紧到卡片圆角（移除窗口外圈色边）

- 用户截图确认提醒 HUD 卡片外出现一圈矩形色边：`KWindowEffects` 整窗 `enableBlurBehind` 覆盖了窗口为圆角和阴影预留的透明边距，导致桌面背景被模糊着色后从边距透出。
- 修复：`WindowEffects` 新增 `setBlurRegion(window, rects, radius)`，以卡片圆角矩形区域（逻辑像素）调用 `KWindowEffects::enableBlurBehind(window, true, region)`；`ReminderHudWindow` 在显示/窗口缩放/提醒变化/卡片高度变化时更新模糊区域，隐藏时关闭模糊。外围阴影与透明边距恢复为无模糊背景。
- 验证/产物：`qmllint` 通过；`M4ReminderHudTest.ActiveReminderShowsAndDismissesOffscreen` 通过；`dist/classflow-1.2.0-146-x86_64.pkg.tar.zst`（SHA-256 `19d4ebe474d35034ccc3b8f4a67ace180526bfbf05b4c194c9ed0c2d880aa031`）打包、桌面文件与 MCP 30 工具校验通过并安装为 `classflow 1.2.0-146`。未 commit/push/发布；macOS 未改动。


### 13.34 CachyOS build 147：提醒 HUD 去外侧阴影/边距

- 用户反馈 build 146 后外圈仍有淡色层：除整窗模糊外，窗口为 `RectangularShadow` 预留的外边距也会形成一圈可见矩形/阴影。
- 修复：`ReminderHudWindow` 窗口宽度收紧为 368、内容列 `x:0,y:0,width:parent.width`，高度等于卡片列高度；移除 `RectangularShadow` 外阴影，卡片圆角直接贴合窗口边界；模糊区域继续只覆盖卡片圆角。窗口外不再预留任何可见层。
- 验证/产物：`qmllint` 通过；`M4ReminderHudTest` 通过；`dist/classflow-1.2.0-147-x86_64.pkg.tar.zst`（SHA-256 `0cdcf3153b598a4bffa563be70cd8fb943942606b628f47f5d6796c6543d7a86`）打包校验并安装为 `classflow 1.2.0-147`。未 commit/push/发布；macOS 未改动。


### 13.35 CachyOS build 148：修复提醒 HUD 首次显示高度 0 导致 Wayland 闪退

- 用户点击「预览浮窗」后应用退出：系统日志显示 `zwlr_layer_surface_v1: error 1: the layer surface has a height of 0`。build 147 收紧 HUD 高度后，首次显示时卡片列尚未布局，`cardColumn.implicitHeight` 为 0，layer-shell 因 anchor 仅 top/right 拒绝 0 高度并终止客户端。
- 修复：HUD 高度改为 `Math.max(1, Math.min(560, Math.max(0, cardColumn.implicitHeight)))`，布局完成后自动更新为实际卡片高度；回归测试增加 `hudWindow->height() > 0` 断言。
- 验证/产物：`qmllint` 通过；`M4ReminderHudTest.ActiveReminderShowsAndDismissesOffscreen` 通过；`dist/classflow-1.2.0-148-x86_64.pkg.tar.zst`（SHA-256 `81dbfb6fb0b2706c33c8f0053a406d884f163f1788bbaf4d3f8221ffcc295cfb`）打包校验并安装为 `classflow 1.2.0-148`。未 commit/push/发布；macOS 未改动。


### 13.36 CachyOS build 149：桌面伴侣弹窗改为圆角面板区域模糊（去外圈色边）

- 用户截图确认顶部栏图标打开的「桌面伴侣」弹窗也存在与提醒 HUD 相同的外围矩形层：`TrayCompanionPopup` 对整窗启用 `WindowEffects.setBlurBehind`，同时窗口为 `RectangularShadow` 与 `anchors.topMargin: 8` 预留了透明外圈。
- 修复：移除 `RectangularShadow` 与顶部 8px 外边距，面板紧贴 300px 窗口边界（高度公式同步去掉多余 8px）；显示/隐藏/尺寸变化时调用 `WindowEffects.setBlurRegion(popupWin, [面板矩形], 14)`，隐藏时关闭模糊；保留原有打开统计、内容加载与内存回收逻辑。
- 验证/产物：`qmllint` 通过；`M4AppStateTest.DomainMutations*` 与 `M4ReminderHudTest.*` 共 2/2 通过；`dist/classflow-1.2.0-149-x86_64.pkg.tar.zst`（SHA-256 `a759ababc6ffb11423922d1b0ea33065917d8b8984f1c41332977f2d1d1392ca`）打包校验并安装为 `classflow 1.2.0-149`。未 commit/push/发布；macOS 未改动。


### 13.37 CachyOS build 150：桌面伴侣进行中/下一项卡片收起空副标题行

- 用户截图确认进行中卡片标题与进度条之间多出一行空白、整个弹窗高度偏高：`CompanionOngoingCard` 与 `CompanionNextCard` 的副标题 `Text` 固定 `height: 16`，即使无地点/节次副标题也占位；macOS `MenuBarExtraController` 仅在 `subtitleText/detailLine` 非空时才渲染该行。
- 修复：两个组件副标题改为 `visible: text.length > 0` 并移除固定高度，无副标题时卡片高度与窗口高度同步收缩，与 macOS 一致。
- 验证/产物：`qmllint` 通过；相关 GUI 测试 2/2 通过；`dist/classflow-1.2.0-150-x86_64.pkg.tar.zst`（SHA-256 `f0b520537e17fb710aa70c978574387f806656e2e3ff99b9a0597f86aa12a270`）打包校验并安装为 `classflow 1.2.0-150`。未 commit/push/发布；macOS 未改动。


### 13.38 CachyOS build 151：桌面伴侣弹窗下移，与顶部栏留出间距

- 截图确认桌面伴侣面板顶部紧贴顶部栏下缘（layer-shell 上边距 28 逻辑像素恰好等于顶栏高度，间隔为 0）。
- 修复：`main.cpp` 中桌面伴侣 layer-shell 上边距由 28 调整为 36（逻辑像素），与顶部栏保持约 8px 间距，贴合 macOS 菜单栏 popover 的悬停距离。
- 验证/产物：编译通过；`dist/classflow-1.2.0-151-x86_64.pkg.tar.zst`（SHA-256 `c202654b4788d0b3f9b408a92d05ee14292c2b2ededed1863932aa097b1e34de`）打包校验并安装为 `classflow 1.2.0-151`。未 commit/push/发布；macOS 未改动。


### 13.39 CachyOS build 152：偏好设置独立窗口去圆角阴影残留；悬浮专注条改用圆角模糊区域

- 截图确认偏好设置窗口底部两角出现模糊灰白弧块：`SettingsDialog` 为独立透明窗口，`SheetBackground` 的 `RectangularShadow` 在窗口等于面板尺寸时只能画进透明圆角区域，被窗口边界裁切后形成残留；窗口内 Dialog 的阴影可正常外扩，不受影响。
- 修复：`SheetBackground` 增加 `shadowEnabled` 属性（默认 true）；`SettingsDialog` 关闭阴影，圆角外保持纯透明。审计其余独立透明窗口后，`FocusPillWindow` 仍在用整窗 `setBlurBehind`（会在圆角外形成模糊方块），改为 `setBlurRegion(..., radius 14)` 并随显示/尺寸更新，隐藏时关闭模糊；其余 `ReminderHudWindow`、`TrayCompanionPopup` 已按区域模糊处理。
- 验证/产物：`qmllint` 通过；相关 GUI 测试 2/2 通过；`dist/classflow-1.2.0-152-x86_64.pkg.tar.zst`（SHA-256 `db27cc75d9a1bbf5a31cf0ec065fcdddac9071e2309cc47cacfaf110e07b1b16`）打包校验并安装为 `classflow 1.2.0-152`。未 commit/push/发布；macOS 未改动。


### 13.40 CachyOS build 153：课程/日程详情弹窗未与卡片垂直居中对齐导致箭头错位

- 截图确认日程详情弹窗左侧箭头指向两卡片之间的空白：`placePopoverForRect` 在 `popover.open()` 后的下一个事件循环就读取 `popover.height` 计算居中位置；此时弹窗内容宽度/布局尚未稳定（可换行文本的临时高度偏大），随后高度收缩但 y 不再更新，弹窗整体偏高、箭头偏离被点击卡片中心。
- 修复：`MainWindow` 记录 `popoverAnchorRect` 与 `popoverPreferredEdge`，新增 `layoutPopoverAtAnchor()` 统一定位；弹窗显示后以及 `height/width` 每次变化（含布局稳定后的收缩）都重新按锚点居中对齐，关闭时清空锚点；`placePopover(x,y)` 路径清空锚点保持旧行为。
- 验证/产物：`qmllint` 通过；相关 GUI 测试 2/2 通过；`dist/classflow-1.2.0-153-x86_64.pkg.tar.zst`（SHA-256 `7b3fc2dbc27e7d64eedb393aa41a1a0031d9cf9198648c2d63bf8de2bd94f5f8`）打包校验并安装为 `classflow 1.2.0-153`。未 commit/push/发布；macOS 未改动。


### 13.41 CachyOS build 154：桌面小组件深链定位到被点击课程/日程所在周

- 用户反馈点击桌面小组件具体课程/日程后，主窗口「课程」页弹出的是别的详情：`AppState::openOccurrenceById` 只在当前 `selectedWeek_` 的 `cachedWeekOccurrences_` 中查找 ID；小组件展示当前周（或跨周本地滚动到下一周）的条目，当运行中应用处于其他周（或跨周后仍缓存旧周）时查找失败，不会更新弹窗，旧弹窗/旧选中态被重新显示成「别的详情」。
- 修复：未在当前周缓存命中时，从 occurrence ID 末尾的 `_YYYY-MM-DD` 解析日期，利用学期时区 `WeekCalculator` 计算所在周并 `selectWeek` 重建缓存后再次精确匹配 ID，再按 `weekNumber/dayOfWeek` 定位并延迟打开详情；新增回归 `M4WidgetDeepLinkTest.OpenOccurrenceByIdSwitchesToOccurrenceWeekAndEmitsMatchingPlan`。
- 验证/产物：相关 GUI 测试 3/3 通过；`qmllint` 通过（无 QML 改动）；`dist/classflow-1.2.0-154-x86_64.pkg.tar.zst`（SHA-256 `c33badcdbcc117804f9be44a896c9b4d29b20307f3881359f5218472e90dc897`）打包校验并安装为 `classflow 1.2.0-154`。未 commit/push/发布；macOS 未改动。


### 13.42 CachyOS build 156（2.0.1）：修复旧小组件实例「进行中/多少分后」徽章与文字溢出裁切

- 用户对比未重新添加与重新添加的 XL 小组件：旧实例左栏「进行中 / 17分后」等状态徽章被卡片右缘裁切、标题未省略；旧实例在 plasmashell 启动时加载，状态文字随分钟刷新从短文本变为更长文本（如「课程」→「167分后」），而 `WidgetTodayList` 状态徽章使用显式 `width: statusRow.implicitWidth + 10` 而未向 `RowLayout` 暴露 `implicitWidth/Layout.preferredWidth`，布局不会因文本宽度变化重新排版，标题列也无法及时收缩省略。
- 修复：`WidgetTodayList` 状态徽章改用 `implicitWidth` + `Layout.preferredWidth` 并给标题 `ColumnLayout` 补 `Layout.minimumWidth: 0`；同类的 `WidgetSmallView` 状态徽章与 `WidgetSmartXlView` 周次徽章也统一为 `implicitWidth` / `Layout.preferredWidth`，确保文本/周次变化时布局自动重排。
- 验证/产物：`qmllint` 通过；`scripts/package_cachyos.sh` 生成 `dist/classflow-2.0.1-156-x86_64.pkg.tar.zst`（SHA-256 `fe7addef9dae1035e779d1cfe2755d84dff6b430183cd08aca4dc1dc1f55865c`）并校验通过，安装为 `classflow 2.0.1-156`；重启 `plasma-plasmashell.service` 后原有 XL 小组件实例无需重新添加即正确显示「进行中」「17分后/137分后/167分后」徽章且标题省略正常（已用全屏截图核对），日志无 QML 报错。未 commit/push/发布；macOS / Android 未改动。
