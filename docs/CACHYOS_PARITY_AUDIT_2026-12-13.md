# CachyOS ↔ macOS 逐屏视觉审查记录（2026-12-15 · build 87 · 48 屏）

> 本轮按 `docs/showcase/macos/` 的 48 张参考图逐组运行真实 Qt 客户端、截取本机窗口并对比。
> 审查方式：启动真实 `build/classflow`（隔离 `XDG_DATA_HOME`），通过真实 Qt 窗口截图与 macOS 参考图并排检查；无法稳定截图的托盘/小组件按源码与运行日志审查。
> 本机实机截图保存在 [`docs/showcase/cachyos-2026-12-13/`](showcase/cachyos-2026-12-13/)，可直接与 macOS 参考图并排查看。
>
> **build 89 重新核对（2026-12-15）**：用户复核后确认 10–13 的弹出层/伴侣、学习页最近专注记录、课表表头、日程头部、设置页标题等仍与 macOS 不一致（部分「FIXED」结论过宽）。build 89 已按 macOS 源码重做这些区域：课程 popover 箭头方向与锚点、伴侣页脚/字号、最近专注记录、课表/日程/设置排版，详见 `CACHYOS_MACOS_PARITY.md` 13.9 与 `PROJECT_HANDOVER.md` build 89 记录。本表其余条目的结论在下一轮逐页复核前仅供参考。
>
> **build 90 颜色专项（2026-12-15）**：用户指出 CachyOS 颜色明显不如 macOS。build 90 已把强调色从 KDE Breeze `#3DAEE9` 改为 macOS 系统蓝（`#007AFF`/`#0A84FF`），并统一 green/amber 语义色、课程卡去阴影与默认描边、卡片文字对比度（isLight 0.62）、今日列强调色底、日程星期胶囊实心选中、设置窗口 `#ECECEC`/`#FCFCFC` 背景卡面，以及统计页热力图（蓝阶）/趋势/环形图配色。详见 `CACHYOS_MACOS_PARITY.md` 13.10 与 `PROJECT_HANDOVER.md` build 90 记录。08 统计页与 12 popover 的截图因验证时会话锁定尚未重拍，表中旧结论仅供参考。
>
> **build 91–123 材质与性能（2026-12-15）**：新增应用内 `FrostedMaterial` 与独立窗口 `WindowEffects`（KWin blur-behind）；标签栏、课程 popover、周/快速弹层、托盘伴侣/HUD/专注胶囊开始使用 macOS 风格毛玻璃。统计页趋势/环形图由 Canvas 改为 QML Shapes 并拆为 `StudyTrendChart.qml`/`StudySubjectDonut.qml`，懒加载下不再空白；关闭的懒加载弹窗 60s 后释放，空闲 CPU 实测 0.0%。build 92 修正 QML `palette` 告警，build 93 修正 tint 层顺序；build 94 修复 KDE Wayland blur 探测假阴性、标签栏刷新时序、磨砂边框/空折线，并新增关闭弹窗与非活跃页卸载回归测试；build 95 拆出统计指标/热力图、最近专注记录、日程 Hero 卡片并补学习页加载回归；build 96 拆出待办清单/日程待办列并对齐待办行与专注模式选中态；build 97 拆出计时环/模式切换/日程课程行，并修复 Repeater delegate 的 modelData 遮蔽 bug；build 98 拆出整张 StudyFocusClock；build 99 对齐设置页主题选项/菜单栏行/清空历史按钮并消除常驻滚动条；build 100 对齐通知设置页并引入设置滚动条自动隐藏；build 101 对齐设置「关于」页（实际应用图标、信息卡、GitHub/复制版本按钮、版权）。build 100 隔离实例实测非活跃页 5 分钟卸载后 RSS 373,680→303,404 kB，PSS 273,273→237,490 kB；Private_Dirty 未回落，关闭弹窗 RSS 仍待采样。build 102 新增 `ProcessMemory.trim()`（glibc `malloc_trim`），临时 30 秒页面卸载验证中 RSS 365,924→331,860 kB、`Private_Dirty` 163,808→135,220 kB，`malloc_trim` 返回 true；关闭弹窗 RSS 与剩余 Qt/QML 缓存继续待测。build 103 将设置页 AI/日历/通知/关于拆为独立 QML 模块（`SettingsDialog` 1362→470 行），GUI 测试逐一加载四个标签。build 104 将通用设置标签拆为 `SettingsGeneralTab.qml`（`SettingsDialog` 470→260 行），并实测关闭设置窗口后 RSS 323,404→301,768 kB、`Private_Dirty` 131,120→115,648 kB；剩余 Qt/QML 缓存继续评估。build 105 在通知设置页接入真实「打开系统通知设置」按钮（KDE systemsettings `kcm_notifications`）。build 106 对齐云同步驱动选择器、改善 AI 代码预览并刷新 22/23/25 截图；空闲 60 秒 CPU 约 0.017%（按 0.0% 记录），RSS 301,556 kB。build 107 将主内容/伴侣弹窗滚动条改为自动隐藏，04/06 重拍确认常驻滚动条消失。build 108 将 `SlimScrollBar` 默认行为改为自动隐藏并刷新伴侣截图。build 109 将分钟定时器对齐墙钟分钟；空闲 60 秒 CPU 0.017%、RSS 298,208 kB。build 110 抽取 `nextMinuteDelayMs`、新增 6 个边界断言（GUI 53/53）并重拍 08/12。build 111 移除 60 秒 QML 清理 Timer，由 `minuteTick` 驱动弹窗清理，并刷新 01 截图；空闲 60 秒 CPU 0.017%、RSS 302,892 kB。build 112 用测试专用短间隔验证 QTimer 重新排程；build 113 通知页读取真实 KDE 弹窗/声音状态并刷新 24 截图；build 114 为 DND 配置解析补单测并刷新 50 截图；build 115 修复 WebDAV 表单串显并重拍 25；build 116 对齐云同步区块标题；build 117 抽离伴侣专注横幅并修复卡片副标题重叠；build 118 抽离下一项卡片、补齐宽度绑定并新增高度回归测试；build 119 抽离伴侣时间线行组件；build 120 抽离伴侣底栏并改善测试临时目录冲突；build 121 抽离进行中卡片、补齐宽度绑定并补组件测试；build 122 抽离全天/空状态组件并稳定通知配置单测；build 123 抽离完成/稍后列表并补展开行测试，最新包已安装为 1.2.0-123。详见 `CACHYOS_MACOS_PARITY.md` 13.11。
>
> 状态说明：
> - `[FIXED]` 本轮已修改并重新截图确认。
> - `[VERIFIED]` 结构/尺寸与参考一致，本轮无需修改。
> - `[PARTIAL]` 主体结构存在，仍有细节或尚未逐像素校准。
> - `[DATA]` 差异来自示例数据（课程、记录、任务数量），不是组件样式问题。
> - `[PLATFORM]` 平台能力不同（Plasma 小组件 / 菜单栏 vs 托盘），按原生实现保留。

## 1. 主窗口（01–09）

| 参考图 | 本机对应 | 状态 | 结论 |
| :--- | :--- | :--- | :--- |
| `01_timetable_week_light` | `TimetableGridView.qml` / `MainToolbar.qml` | `[FIXED]` | 顶栏删除 macOS 没有的常驻云同步图标；操作顺序改为「本周/今天 → 周/日 → ＋/导入/导出/更多」；右侧图标间距 10、边距 20；节次轴数字 18→14、时间 10→9，更接近参考的 13/8.5；标题/日期副标题/星期表头/今日徽章保持 58px 表头与 22px 徽章。 |
| `02_timetable_week_dark` | 同上 | `[VERIFIED]` | 深色下卡片、表头、底栏与参考一致；示例课程颜色不同属 `[DATA]`。 |
| `03_timetable_day_light` | `TimetableGridView.qml` | `[VERIFIED]` | 日视图保留完整 7 天表头；选中日填充徽章、今天未选中描边；日期徽章 22×22、圆角 6；无冗余左右箭头。 |
| `04_agenda_today_light` | `TodayAgendaView.qml` | `[FIXED]` | 右侧卡片标题由「今日待办」改为 macOS 的「学期待办」；空状态 Hero 圆角 22→18；空状态图标、文案、添加按钮与参考一致。 |
| `05_agenda_today_dark` | 同上 | `[VERIFIED]` | 深色卡片、选中星期、Hero 空白态正常。 |
| `06_study_focus_running_light` | `StudyFocusView.qml` | `[FIXED]` | 增加顶栏「悬浮计时」快捷开关；圆环下增加「计划专注 N 分钟」胶囊；时长预设选中态由浅色 tint 改为 macOS 的实心强调色胶囊。 |
| `07_study_focus_idle_dark` | 同上 | `[FIXED]` | 与 06 同一组修正；深色卡片、目标按钮、准备就绪状态对齐。 |
| `08_study_statistics_light` | `StudyStatsPanel.qml` | `[VERIFIED]` | 四张统计卡、热力图、趋势、学科环形分布结构一致；热力图/趋势数据为空属 `[DATA]`。 |
| `09_study_statistics_dark` | 同上 | `[VERIFIED]` | 深色统计卡与图表背景正常。 |

## 2. 弹出层与悬浮 HUD（10–19）

| 参考图 | 本机对应 | 状态 | 结论 |
| :--- | :--- | :--- | :--- |
| `10/11_menubar_companion` | `ui/notifications/TrayCompanionPopup.qml` | `[FIXED]` | 真实 Wayland 截图确认：移除参考图没有的顶部箭头；卡面改暖白；专注横幅补「暂停/继续、结算、隐藏浮窗」与 3px 进度条；详情改为「已专注 3 秒 · 还剩 24 分钟」；空状态文案改「今日暂无安排」；下一项时间右对齐省略。 |
| `12_course_detail_popover_course` | `ui/coursedetail/CoursePopover.qml` | `[FIXED]` | 宽度 360→340、内边距 20；背景由彩色渐变改为 macOS 的暖白卡面；行图标 12→16、正文 12→14、标签列 38px；增加「地点」标签；专注按钮改为实心强调色 38px，并把「番茄钟」标签移到右侧；底部分隔线 + 40×34 垃圾桶按钮 + 32px 操作按钮（圆角 8）。 |
| `13_course_detail_popover_event` | 同上 | `[FIXED]` | 日程隐藏学分行与专注按钮；保留绿色「日程」标签；仅显示删除 + 编辑日程。 |
| `14_week_and_semester_popover` | `MainToolbar.qml (weekPopup)` | `[FIXED]` | 背景由强粉渐变改为暖白/深灰卡面，箭头同步；周网格、选中周、学期卡片结构保持。 |
| `15_quick_actions_popover` | `MainToolbar.qml (quickMenu)` | `[FIXED]` | 尺寸 340×258→320×244；图标圆 54→42、图标 19→18、网格间距 12；卡面改暖白，接近参考的 300×232。 |
| `16_floating_reminder_hud_course` | `ui/notifications/ReminderHudWindow.qml` | `[FIXED]` | **macOS 确实有 X 关闭按钮**，本轮确认并对齐：22×22 圆、X 图标 11、背景 `primary 6%`；卡片圆角 18→14；关闭按钮 30→22；操作按钮由胶囊改为 7px 圆角矩形；「稍后」按钮改灰色填充；「查看/知道了」使用卡片强调色；卡片宽度 360→368；标题/副标题/正文改为 15/12/12；新增卡片投影。 |
| `17_floating_reminder_hud_event_and_focus` | 同上 | `[FIXED]` | 多卡堆叠、红色/绿色强调色按钮、深色卡面正常；`focus_complete` 不再显示「现在开始」倒计时胶囊，与参考一致。 |
| `18_floating_focus_pill_running` | `ui/notifications/FocusPillWindow.qml` | `[FIXED]` | 304×56、圆角 14、边框 28%；左侧改为三横线拖拽柄；时间 18→15 等宽粗体；模式徽章 10pt；详情 10.5；按钮 32→26px、图标 11；底部增加 3px 半透明轨道。 |
| `19_floating_focus_pill_paused_countup` | 同上 | `[FIXED]` | 暂停为琥珀色、正向计时为青色；徽章/进度条/按钮随状态换色；详情改为「已专注 10 分钟 · 任务名」而非重复显示剩余时间。 |

## 3. 偏好设置（20–26）

| 参考图 | 本机对应 | 状态 | 结论 |
| :--- | :--- | :--- | :--- |
| `20/21_settings_general(_dark)` | `ui/settings/SettingsDialog.qml` | `[FIXED]` | 已改为 530×530 独立无边框窗口（build 61 与 macOS Build 41–47 对齐）（可拖动、Esc/完成关闭、屏幕居中）；分类栏 58、字号 14、图标 14、选中胶囊 14×6；标题 17；分组卡白底、内容灰底；SettingRow 标题 15、副标题 12、行高 50/56；深色下同样验证。 |
| `22_settings_ai_chatgpt` | 同上 | `[FIXED]` 视觉 / `[PLATFORM]` 内容 | 分类名「AI / MCP」改为参考的「AI / ChatGPT」；页面灰底 + 白卡、MCP 配置/代码块正常；Linux 端以本地 MCP 服务替代 macOS ChatGPT tunnel，属平台能力差异。修复只读服务器路径从中间截断的问题。 |
| `23_settings_calendar` | 同上 | `[FIXED]` 视觉 / `[PLATFORM]` 功能 | 灰底 + 白色分组卡、历史取消记录维护与日历设置完整；macOS 的 EventKit「同步到系统日历/清除已同步」在 Linux 无对应平台，保留本地历史维护能力。 |
| `24_settings_notifications` | 同上 | `[FIXED]` | 独立设置窗口下验证：通知状态、悬浮卡、时效性、菜单栏倒计时、专注胶囊、提示音试听、课前提醒均为白色分组卡；字号/行高与参考一致。 |
| `25_settings_sync` | `ui/settings/SettingsSyncTab.qml` | `[FIXED]` | 分组卡改白底、分隔线 18、行内边距 18、分组标题 14 主文字色；S3/WebDAV 表单、保存/测试/清除凭据、同步策略在独立窗口下显示正常；同步错误文本允许两行。 |
| `26_settings_about` | 同上 | `[VERIFIED]` | 动态版本、核心原则与平台信息完整；未复刻 macOS 导出图中大留白 + 底部信息行的布局。 |
| 设置窗口形态 | `Window` | `[FIXED]` | 已改为独立无边框 `Window`，QML 冒烟测试覆盖 `open()`/`openCategory("sync")`；真实 Wayland 截图确认可独立显示、居中且无标题栏。 |

## 4. 编辑弹层（27–43）

| 参考图 | 本机对应 | 状态 | 结论 |
| :--- | :--- | :--- | :--- |
| `27/28/29_entity_manager` | `ui/coursedetail/EntityManagerDialog.qml` | `[FIXED]` | 标题 20、副标题 13、完成按钮改实心主按钮；搜索框 38；卡片标题 17、学分/备注标签 19/11/10、教师/时段 13、时间行 12、左条 6×56、编辑/删除 32；三分类与卡片密度接近参考。 |
| `30/31_course_add_edit` | `ui/coursedetail/CourseEditDialog.qml` | `[FIXED]` | 宽度 500→560、高度 680、表头 56、标题 18、取消/保存 16；表单行 54/62、标签 15、输入框 34；基础信息四项包进白色圆角卡；颜色圆点 22→30；时段标签/按钮同步放大。 |
| `32/33_schedule_event_task` | `ui/coursedetail/ScheduleItemDialog.qml` | `[FIXED]` | 宽度 480→560、高度 700、表头 56、标题 18、取消/保存 16；表单行与输入框统一放大；同时修复 `DatePickerField` 打开时 `calendarPopup is not defined` 的 ReferenceError。 |
| `34_pomodoro_task_create` | 同上 | `[FIXED]` | 复用任务弹层，已同步灰底 + 白色表单卡、15pt 标签与 34px 输入框；专注时长/优先级/重复规则与参考一致。 |
| `35_timetable_appearance` | `ui/settings/AppearanceDialog.qml` | `[FIXED]` | 头部改为「恢复默认 / 课表外观 / 完成」，实现恢复默认外观设置；内容灰底、白色分组卡；皮肤卡 140×210 与参考一致；开关/滑块/表头色行使用统一 SettingRow。 |
| `36/37_timetable_profiles` | `ui/sectiontime/TimetableProfilesDialog.qml` | `[FIXED]` | 头部改为左侧标题 + 新建/关闭；内容灰底、白色方案卡；编辑弹层表头 18、行高 50、节次标签 14、时间输入 32/13、删除按钮 30、模板/页脚同步放大。 |
| `38_section_time_edit` | `ui/sectiontime/SemesterSectionsDialog.qml` | `[FIXED]` | 标题 18/副标题 12、取消胶囊 13、模板栏 52、行高 50、节次标签 14、时间输入 32/13、删除 30、页脚提示/按钮放大；与作息表内编辑保持同一尺度。 |
| `39/40_semester_manage_create` | `ui/coursedetail/SemesterManagerDialog.qml` / `SemesterCreateDialog.qml` | `[FIXED]` | 学期管理沿用白色方案卡 + 添加/完成；新建弹层 440×340，表头 54、标题 17、取消/创建 15、表单行 52、输入框 34，尺寸与参考 40 一致。 |
| `41_import_preview` | `ui/coursedetail/ImportPreviewDialog.qml` | `[FIXED]` | 重做为参考图布局：20pt 标题 + 13pt 副标题 + 取消主按钮；灰底白卡汇总文件类型/学期/课程/新增/冲突/日程；蓝框合并导入卡；右下确认按钮。真实 .classflow 与 AISchedule JSON 均截图验证。 |
| `42_paste_json_import` | `ui/coursedetail/PasteJsonDialog.qml` | `[FIXED]` | 新增粘贴 JSON 弹层：20pt 标题、取消、白色等宽文本卡、从剪贴板粘贴/清空/导入预览；新增 `AppState::stageImportText()`，先写临时 `.json` 再走统一预检，单元测试验证不修改数据库。工具栏导入菜单已加入「粘贴教务脚本 JSON 快速导入...」。 |
| `43_widgets_sheet` | `ui/widgets/WidgetDialog.qml` | `[PLATFORM]` | Linux 使用 Plasma 原生小组件预览与 S/M/L/XL 选择；macOS 为 WidgetKit 配置面板，按平台保留。 |

## 5. 桌面小组件（44/45）

| 参考图 | 本机对应 | 状态 | 结论 |
| :--- | :--- | :--- | :--- |
| `44/45_widgets_gallery` | Plasma 6 小组件 | `[FIXED]` 结构 / `[PLATFORM]` 渲染 | build 87 按 macOS Large 重做：周标题 + 7 日周条（课程色点）+ 今日优先列表；footer 起止时间、deepShade 与 2.5pt 事件条对齐 macOS；Plasma 原生承载，不逐像素复刻 WidgetKit 材质。 |
| `46/47/48_widgets_extralarge` | Plasma 6 小组件 | `[FIXED]` 结构 / `[PLATFORM]` 渲染 | XL 改为左侧今日列表 + 右侧时间比例周网格；Widget 数据已包含日历事件、课程优先屏蔽与 14 天下周预载；656×432 横向槽使用完整时刻轴与起止时间。 |
| `46/47_widgets_extralarge_light/dark` | `ui/widgets/WidgetDialog.qml` + Plasma 小部件 | `[PLATFORM]` | macOS Build 47 新增 ExtraLarge 周课表；Linux Widget 预览已提供 XL 规格，但实际桌面仍由 Plasma 原生布局承载。 |
| `48_widgets_extralarge_modes` | 同上 | `[PLATFORM]` | 智能双视图/仅课程/聚焦周表为 WidgetKit 专属模式，Linux 不伪造，保留 Plasma 原生响应式布局。 |

## Build 41–47 / 48 屏补充（build 61）

- 深色今日角标改为 `#E86C62`；日历事件卡改为淡色半透明 + 3pt 强调竖条；课程卡保持饱和色。
- 偏好设置 530×530，分类栏保持紧凑深色选中胶囊；通用页行高/间距压缩到一屏显示。
- 课程编辑 500×600、日程/待办 480×580、粘贴 JSON 480×380、Widget 640×640。
- 粘贴 JSON 改为顶部说明 + 白色文本卡 + 左下「从剪贴板粘贴」/右下「解析并导入」。
- 新增 ExtraLarge 小组件参考 46–48，Linux 标记 `[PLATFORM]`。

## 背景与视觉观感补充（build 58）

- **默认壁纸**：与 macOS 参考一致，浅蓝渐变背景、彩色课程卡、星期表头和底栏均保持原色，没有全窗灰色遮罩。
- **自定义壁纸**：build 55 的全窗白罩、build 58 的顶部/节次轴灰色磨砂条均已在 build 59 移除；顶部直接显示壁纸，并按壁纸顶部亮度自动使用白色或深色文字。默认壁纸保持深色文字与浅蓝渐变。
- **偏好设置分类栏**：按用户反馈保留 Linux 紧凑样式（48px、13pt、深色选中胶囊），不再向 macOS 分类栏靠拢；仅保留独立窗口、灰底白卡和内容字号调整。
- **悬浮计时**：关闭时灰色文字/图标 + 灰底，打开时才使用蓝色强调色。

## 本轮顺带修复的运行时问题

- `StudyFocusView.qml`：`localMode` / `selectedMinutes` 与设置双向绑定导致 QML binding loop；改为 `Component.onCompleted` 初始化 + `applyingPreferences` 保护，用户修改仍会写回设置。
- `MainWindow.qml`：`onVisibilityChanged` 参数注入弃用警告；改为显式函数体并读取 `mainWin.visibility`。
- `DatePickerField.qml`：弹层内 `calendarPopup` 在 Loader 外不可见，导致 5 次 ReferenceError；改为读取 `calendarLoader.item.opened`。
- Plasma 小组件 `onExpandedChanged` 参数注入警告；改为显式 `function(expanded)`。

## 下一轮优先项

1. 桌面/通知中心小组件 44/45 属 Plasma 原生实现，按 `[PLATFORM]` 保留，不追求逐像素复刻。
2. Wayland 下 HUD 首次点击不抢焦点、专注胶囊拖动位置持久化、独立设置窗口拖动仍需实机确认。
3. 回归基线已归档到 `docs/showcase/cachyos-2026-12-13/`（含导入预览/粘贴 JSON/设置窗口/伴侣 HUD/外观/作息/事项管理）。
