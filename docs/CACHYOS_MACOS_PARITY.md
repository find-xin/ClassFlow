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
