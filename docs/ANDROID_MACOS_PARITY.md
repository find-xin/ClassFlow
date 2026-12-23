# Android ↔ macOS 48 屏对照审计（2026-12-21/22，build 93–96）

参考库：`docs/showcase/macos/`（48 张，Build 55）与 `docs/showcase/cachyos-2026-12-13/` 对照图。Android 真机：联想拯救者 Y900 11（TB711FU，Android 17 / ZUXOS 2.5.11.118，2560×3840 @ 480dpi，逻辑 1280×853dp 横屏）。

状态说明：
- **✅ 对齐**：已在 Y900 真机截图核对，视觉结构、信息层级与 macOS 参考一致（Android 平台差异按 Android 能力适配）。
- **◐ 部分**：已实现/已重做，但尚未逐屏截图验收或存在平台/数据差异。
- **❌ 未实现**：Android 当前没有对应能力/页面。
- **➖ 平台专有**：macOS 专有形态，Android 不应照搬（用系统通知/小组件等机制替代或暂不提供）。

> 结论：**build 47–78 按 48 张参考图逐屏重做并多轮精修了主窗口、偏好设置、编辑弹层、快捷菜单与小组件设置，并重拍浅/深色真机截图**。build 69–84 对齐上游 macOS Build 60 Core 语义（异常确定性优先级/未知类型与 MAKEUP、ICS 折叠/VALARM/时区/转义/窗口 VTIMEZONE、同步合并后 manifest 序列）并精修桌面小组件（含卡片材质对齐 mac `weekBlockCard`/`WidgetTimelineRowCard`：课程半透明底+顶部高光+描边、日程淡底+左侧色条+描边、行卡描边/等宽时间/进行中圆点、去除多余状态徽章、按设置透明度/圆角、仅进行中与待开始项）：实时预览读取真实课表、2×2/4×2/4×4 按尺寸缩放、周课表 L 智能为 mac Large 周条+今日列表、巨幕 XL 智能无全局头左右双栏（右栏仅课程比例时间轴+两小时刻度/网格线/当前红线+左栏状态胶囊/后续提示）、聚焦周表为 mac 当前 8 小时时段并抑制重叠日程，Y900 桌面真实宿主浅色/聚焦周表验证通过；build 85 完成 macOS 颜色统一大修：新增 `WidgetPalette` 中性调色板（浅容器 #FEFEFE / 深 #1C1C1E、主文字 #1F1F1F/白、次文字 #8A8A8E/#98989D、分隔 8%、今日列 3.5%/其余列 1.4%、网格线 6%/边缘 10%、当前线 #FF3B30、深色徽章 #E86C62），Glance 组件/设置预览/静态预览图与 App 主题（错误红、surfaceVariant、Tailwind 中性色、靛蓝/emerald/破坏红、纯色背景、7 组皮肤渐变）全部对齐 macOS；Y900 桌面保留的 2×2/4×2/4×4 小组件在浅色与深色下均已真机核对，主题验证后恢复浅色。build 68 继续对齐与优化：日程列表按实际起止时间排序、Hero 优先显示进行中项（每分钟刷新，对应 `AgendaTimelinePolicy`），修复之前 08:00 排在 09:00 之后/忽略进行中项的显示问题；学习页 1Hz 时钟再拆为 `FocusClockLeaf`，自定义壁纸按最大 2048px 采样解码并移除重复启动写盘。build 67 修复“所有卡片显示 !”回归：冲突标记只作用于课程实例（按日期分组），定时日程不再参与/触发冲突（与 macOS `TimelineEngine` + `ConflictDetector` 一致）；同时隔离 1Hz 专注时钟重组、关闭未启用通知的每秒效应、复用当前周投影，并将 `MainScreenHost`/导入导出/统计/事项管理/小组件外观/设置分页拆分为独立文件（结构见 `docs/ANDROID_CODE_STRUCTURE.md`）。build 66 将 BYOC 云同步凭据迁移到 Android Keystore / EncryptedSharedPreferences 并删除旧明文 prefs；已将 CachyOS 的 S3 配置与 AK/SK 写入平板（保留独立 Android deviceId），真机字段回显正常，云端连接测试因平板所在校园网 Wi-Fi 处于 captive-portal/TLS 证书拦截环境未能成功（配置本身与 CachyOS 一致）。build 63–65 对照 mac 源码精修统计/事项管理/详情/导入：统计“共 N 个番茄钟”取真实 `FocusRecord` 数，环形无课程名时按 `tag` 归类，热力图提示为点击查看；事项管理待办番茄数改 mac 向上取整公式、截止冒号与单双周摘要对齐，补齐日程/待办 Tab 截图；课程详情节次用 `sectionRangeLabel(spaced:true)` 并仅课程或 `timeMode=="sections"` 日程展示，信息行 8dp 间距/32dp 标签列；导入预览恢复 480×480 与合并/覆盖双策略 + 红色警告/确认，`ClassFlowImportPlanner` 按 mac 语义实现合并（保留现有 ID、合并永久排除日期、追加缺失例外）与覆盖（替换数据并为移除项生成 semester/course/schedule/exception/calendarEvent 墓碑，v1 保留原日历事件），4 项回归测试。build 62 对齐跨端专注记录与偏好：`FocusRecord` 补齐 mac `PomodoroRecord` 的 `taskId/focusMode/tag` 字段，本地与 BYOC 快照读写统一带这些字段且新记录完成时间写成 `yyyy-MM-dd HH:mm`（兼容读取旧 `今日 HH:mm`/ISO8601），记录卡显示实际“番茄钟/正向计时”模式胶囊；学习页专注模式与时长按 mac `preferredFocusMode/preferredFocusMinutes` 持久化（1–360）并在进程重启后恢复。build 61 对照 macOS 源码精修学习页与日程页：`FocusTimerState` 与自定义分钟输入上限改为 1–360；计时详情改用 mac `formatCompactDuration`（已专注 X · 还剩 Y / 距目标还差 Y / 已达成目标 / 休息阶段“短休息 (5分钟) · 放松一下”），时钟超过 1 小时使用 H:MM:SS，暂停当前任务的行内“继续”按钮改主色实心、标签间距 8dp、按钮行 16dp；最近专注记录显示 HH:mm 并使用 14dp 图标；日程 Hero/课程行的节次改用 mac `ScheduleFormLogic.sectionRangeLabel`（第1-2节 / 第5节），仅课程与 `timeMode == "sections"` 日程显示节次；日程待办行移除 mac 不存在的频率标签、勾选圈垂直居中、完成任务也显示专注分钟胶囊（受学习模块开关控制）、长按菜单顺序与“开启专注”文案对齐 mac。build 59–60 统一“新建待办”入口：学习页“新建专注待办”（480×560，标题/创建、无模式分段）与日程/事项管理“添加待办/编辑待办/添加日程”（480×580、灰色选中 日程/待办 分段、保存/添加）改为与 macOS `PomodoroTaskCreateSheet`/`ScheduleItemCreateSheet` 共用的 `ScheduleTaskFormView` 等价表单（9 项重复频次含“每两周”、自定义星期/周次矩阵、从不/按日期/按次数终止及 1..100 垂直步进、预计专注时长 52×26 等宽输入 + 垂直 Stepper ±15（5..480）与 6 胶囊预设、mac 白底深勾复选框、位置/备注 12–13sp 与 14dp 图标、提醒含“提前 10 分钟”/保留自定义值、非重复全天“结束日期”、通用任务默认截止当前时间/专注待办 +4 小时/结束重复 +3 个月、保存校验标题/周次/时间范围、保存写入 `timeMode`/biweekly/courseId/截止时间取开始与截止较大值），并修复 Study/Agenda/快捷列表任务频次标签为“自定义日期/自定义周次/每两周”。build 58 对齐材质与平台能力：模态弹窗在 Android 12+ 使用公开跨窗口模糊 API 实现毛玻璃背景（不可用自动降级）；Popover 改为半透明 `.ultraThinMaterial` 风格底 + 高光渐变/发丝描边；底部悬浮胶囊与 material 胶囊按钮改为玻璃渐变；移除平板学习页的 macOS 桌面专用“悬浮计时”悬浮胶囊开关（Android 无桌面 HUD，专注常驻通知由设置→通知控制）。build 57 专项对齐所有可点击入口：导入菜单直开系统文件选择器、重叠课程直接开详情、空槽/＋菜单 132/188dp 文案图标对齐、课程与表头颜色改锚定 HSB Popover、事件详情忽略节次/空地点、设置快捷链接先关设置再开外观/作息、事项管理三 Tab 添加正确模式且删除单一确认、学习任务行点击编辑/专注动作暂停继续切换/删除清空确认/专注中禁用模式目标、作息新建取消不增项、表单弹窗禁点外部。build 55–56 依据三个并行审计逐项对照 Swift 源码：详情浮层改用卡片/行实测边界锚定（不再遮挡来源卡片）；日程周选择器与学习目标选择器改锚定 Popover；待办两行结构/勾选与行点击编辑分离/静态专注胶囊；Hero 对比色与课程专属节次；学习计时器新增暂停/继续、4 番茄 15 分钟长休息、5 分钟短休息与跳过休息；深色主卡片改中性 #1E1E20 底；偏好设置七页文案/图标/状态/校验/禁用态与间距对齐；事项管理空态/行结构/删除确认；课程/日程/作息/节次/学期/导入/粘贴/小组件弹窗尺寸、密度与文案对齐参考；主窗口图标改线性、导入补 AISchedule/WakeUp JSON、空槽去底色块、表头读取 headerColorHex。build 54 对照 macOS `.popover` 操作逻辑与出现位置：周次弹层锚定顶栏周标题下方、快捷六宫格锚定右上角 ⋯ 按钮下方、课程/日程详情锚定点击卡片或列表行附近（左半屏右展/右半屏左展、clamp 到安全区），全部为无暗幕非模态 Popup、点击外部或系统返回关闭，窄屏仍保留 ModalBottomSheet；快捷菜单主题按钮直接按当前实际深浅切 dark/light；上课时间设置行高收紧到 34dp、字段 26dp、圆角交替行底并传入当前学期页脚，同屏可见行数明显增加（本机 13 节数据可滚动）。build 53 做第三批细修：课程详情宽屏卡片 360dp/紧凑字号与按钮高度；课程编辑模式分段改为参考图的全宽 28dp、收紧内容间距并恢复 Medium 标签/教室字段白底；编辑作息时间输入改白底无框 + 时长选择器整行宽；作息方案卡片内边距收紧；小组件设置移除多余规格说明、预览渐变改蓝紫橙且数据状态卡完整显示；快捷六宫格 300dp/44dp 图标圆/18dp 图标/11sp；全部弹窗圆角统一 14dp。build 51–52 做了结构性第二批精修：修复 Material `bodyLarge` 24sp 默认行高被所有自写小文本继承导致的整体“发胖”问题（改为自然行高，所有页面/弹窗密度对齐 SwiftUI）；偏好设置窗口固定为参考尺寸 530×530（此前表单页被撑到 760 高）；统一校正弹窗参考尺寸（课程添加/编辑 500×600、日程/待办 480×580、节次 520×480、作息方案 480×560、编辑作息 480×600、事项管理 560×600、小组件设置 640×640、粘贴 JSON 480×420 等）并修复 `fillMaxWidth(0.94)` 与 `widthIn` 顺序导致的 6% 宽度缩水；通知页补齐 5 行“提醒方式与提示音”并接入真实开关（横幅优先级/时效性分类/状态栏倒计时常驻通知/专注常驻通知偏好/系统提示音试听），渠道默认高优先级并显示“提醒（持续显示）”；外观预设默认极光；课程编辑模式分段 220dp。build 50 已实现：默认极光渐变对齐参考图（移除额外压暗遮罩并迁移旧默认预设）、日程顶栏七日条补日期文本（行高裁切修复）与待办标签同行、表单类偏好设置（AI/日历/通知/云同步）改为浅灰分组卡片/无框右对齐输入、日历同步按钮按权限禁用且空上次同步隐藏、云同步默认 WebDAV、AI 页补真实“打开时自动启用”开关并接入启动逻辑、课程/日程弹窗下拉改白底描边 + 上下双箭头。偏好设置已从左侧栏全屏页改为 macOS 风格居中 530dp 偏好设置窗口（顶部横向胶囊标签：通用/AI/ChatGPT/日历/通知/云同步/关于）；主课表改用 10dp 内边距 + 44dp 轴宽 + 4dp 列/行距、当前时间线、并排重叠 lane、日历事件淡色卡与冲突/状态徽章；日程与学习页改回 macOS 单列/并排结构；多处旧 Material 大控件弹窗改为 macOS 表单规格；粘贴 JSON、列表预览、课表外观、学期管理、专注待办等均按参考重做。仍未完成/未验证：小组件深色与显示模式组合（44–48 已浅色真机验证）、日历实际写入与 BYOC 实连、竖屏/分屏/大字体/IME、导入预览（41）重做后的实机截图、事项管理日程/待办 Tab 单独截图。

## 1. 主窗口（01–09）

| # | macOS 参考 | Android 现状 | 状态 |
| --- | --- | --- | --- |
| 01 | 周视图浅色 | build 67：冲突徽章只在真实课程-课程节次重叠时出现，定时日程不显示“!”； build 51–52 采用自然行高并降低空槽底色；build 50 精修：默认使用极光渐变（参考图同款 `#C5D7F2→#D5E6F5→#BFEAE2`，移除额外压暗）；顶栏 20sp 标题 + Monospace 11.5sp 日期范围 + 88×28 周/日分段 + 本周/今天 pill；网格 10dp 边距/44dp 轴宽/4dp 列行距；今日列 0.045 accent + 白 0.04 空槽 + 当前时间线；课程卡圆角/字号/内边距/无边框/顶部高光、日历事件淡底+左色条、冲突 `!`、并排重叠 lane；底部悬浮胶囊改为白毛玻璃 + 浅蓝选中 pill/蓝字/下划线，移除齿轮（设置走 ⋯ 菜单）；见 `01_timetable_landscape_light.png`、`28_timetable_reschedule_state.png` | ✅ |
| 02 | 周视图深色 | build 49 真机截图：深色渐变、深色卡片/胶囊、浅蓝选中 pill、珊瑚今日徽章；见 `30_timetable_landscape_dark.png` | ✅ |
| 03 | 日视图浅色 | 单日全宽网格 + 共享头部/7 日表头/全天行/当前时间线；见 `12_day_view_landscape_light.png` | ✅ |
| 04 | 今日日程浅色 | build 68：列表按 `AgendaTimelinePolicy` 实际起止时间排序（修复节次近似排序错位），Hero 优先进行中项、其次下一项，每分钟更新，无候选显示空态；MainScreenHost 复用周投影；build 61：Hero/课程行节次统一 `第1-2节` 无空格且仅课程或节次模式日程显示；任务行移除频率标签、勾选圈居中、专注分钟胶囊在完成后也显示、长按菜单顺序/开启专注文案/学习模块开关对齐 mac；build 60：任务复发频次标签按 macOS `ScheduleDisplayFormatters` 显示 每天/工作日/周末/每周/每两周/每月/自定义日期/自定义周次；build 55–56：七日条日期 8.5sp、周 popover 改锚定“跳转至周次”（230dp/36×32 格/当前周圆点）；Hero 使用课程色对比前景、始终今日最近项、节次仅课程显示、标题可换行；课程/日程行 12dp 圆角/48dp 时间列/4×42 色条、去事件备注、中文节次带空格；待办行标题独占首行 + 第二行课程/优先级/到期/频率标签/备注，勾选圈单独切换、点击行编辑弹窗、长按菜单含编辑/开始专注/完成/删除、尾部仅已完成专注显示静态 `Nm` 胶囊；深色卡片改中性底；见 `04_agenda_landscape_light.png`、`41_agenda_week_picker_popover_landscape_light.png` | ✅ |
| 05 | 今日日程深色 | build 49 真机截图：深色半透明卡片、彩色 Hero、深色待办标签与绿色 #30D158；见 `31_agenda_landscape_dark.png` | ✅ |
| 06 | 学习专注运行浅色 | build 68：1Hz 时钟环/数字/进度胶囊集中在 `FocusClockLeaf`，卡片其余控件、任务与统计不随秒数重组；build 62：专注记录 `taskId/focusMode/tag` 字段与同步序列化对齐 mac，完成时间写真实 `yyyy-MM-dd HH:mm` 且记录卡显示实际模式；专注模式/时长持久化并真机验证重启恢复；build 61：`formatCompactDuration` 进度胶囊（已专注 X · 还剩 Y/距目标/已达成/休息放松）、H:MM:SS 时钟、自定义分钟 1–360、暂停当前任务“继续”主色实心胶囊、标签间距 8dp、按钮行 16dp、记录卡 HH:mm 与 14dp 图标；真机验证正向计时进度与暂停/重置；build 58 补充：移除平板无用的 macOS 桌面“悬浮计时”按钮（常驻通知移至设置→通知真实控制），目标胶囊去可见白底，结算/重置/跳过休息改为玻璃渐变胶囊；build 57 补充：任务行点击编辑、专注按钮开始/暂停/继续切换且已有会话时切换任务不重置、专注中模式与目标选择器禁用、删除/清空确认；build 55–56：阶段徽章/主按钮支持 准备就绪/专注中/已暂停/短休息(5分钟)/长休息(15分钟) 与 开始/暂停/继续专注、开始/继续/暂停休息、跳过休息；每 4 个番茄进入长休息，计时器持久化 PAUSED；暂停/休息隐藏时长预设；常驻通知识别暂停/休息；圆环底轨/详情/预设/标签胶囊改 `onSurface` 中性色；目标选择器改锚定 Popover（TrackChanges、无完成按钮）；深色卡片中性底；见 `05_study_focus_landscape_light.png`、`42_study_paused_landscape_light.png` | ✅ |
| 07 | 学习专注空闲深色 | build 49 真机截图：深色单列专注卡、27:00 圆环、预设/自定义时长、胶囊按钮与待办卡；见 `32_study_focus_landscape_dark.png` | ✅ |
| 08 | 统计与热力图浅色 | build 63：累计番茄数取真实 `FocusRecord` 数量（修复计时器默认 3 导致显示“共 3 个番茄钟”）、环形无课程名记录回退 `tag`（日常自习）、热力图提示改为“点击任意方格查看当日专注详情”；build 55–56：4 指标卡（14dp 圆角）、24 周热力图 + 中性提示条、趋势洞察与学科环形左右并排；环形空态 minHeight 180 + PieChart 图标；日均四舍五入；真实每日/时间范围过滤；见 `07_study_statistics_landscape_light.png` | ✅ |
| 09 | 统计与热力图深色 | build 49 真机截图：深色并排趋势/环形、热力图与指标卡；见 `33_statistics_landscape_dark.png` | ✅ |

## 2. 弹出层与 HUD（10–19）

| # | macOS 参考 | Android 现状 | 状态 |
| --- | --- | --- | --- |
| 10 | 菜单栏伴侣浅色 | Android 无菜单栏伴侣；对应能力为桌面小组件/通知 | ➖ |
| 11 | 菜单栏伴侣深色 | 同上 | ➖ |
| 12 | 课程详情课程 | build 63：节次改用 mac `sectionRangeLabel(spaced:true)`（第 1-2 节 / 第 5 节），节次只在课程或节次模式日程显示，详情行间距 8dp/标签列 32dp、日程绿标 10sp；build 57 补充：详情锚定逻辑保持卡片外侧、整宽 Hero 改下方锚定；build 56：宽屏非模态 Popover 通过 `LocalMacPopoverAnchor` 读取卡片/日程行实测边界，锚定在来源外侧（无 scrim、点击外部/返回关闭）；宽 348dp、padding 16、色条 8×28、标题 16sp/教师 12.5sp/正文 12sp、隐藏空教师；专注按钮 30dp 圆角 8，删除 28dp，操作按钮 28dp 圆角 6/11.5–12sp；停课确认文案对齐，窄屏仍 ModalBottomSheet；见 `02_course_detail_sheet.png`、`40_agenda_detail_popover_landscape_light.png` | ✅ |
| 13 | 课程详情日程 | build 57：通过 `calendarEventId` 识别日程，时间仅显示 `HH:mm ~ HH:mm`/全天（不显示节次），空地点隐藏，显示编辑日程按钮、隐藏教师行；见 `40_agenda_detail_popover_landscape_light.png` | ✅（单独静态截图） |
| 14 | 周次与学期弹层 | build 56：锚定顶栏周标题下方无暗幕 Popover（360dp 宽/14dp 圆角/点击外部或返回关闭），轨道 28/滑块 44×26、渲染全部 totalWeeks、5 列 28dp 格/accent 蓝选中/当前周小蓝点、78×52 学期卡（选中深色+蓝描边+18dp 白勾，名称两行）；见 `39_week_popover_landscape_light.png` | ✅ |
| 15 | 快捷功能六宫格 | build 56：锚定右上角 ⋯ 下方无暗幕 Popover（300dp 宽），项高约 76dp，44dp 图标圆/18dp 线性图标/11sp Regular 文案；主题按钮按实际深浅直切；“上课时间”进入设置时间表（作息方案）列表，符合 macOS 操作路径；见 `26_quick_actions_landscape_light.png` | ✅ |
| 16 | 悬浮课前提醒 HUD | Android 使用系统通知/提醒计划，无应用内悬浮 HUD | ➖ |
| 17 | 悬浮日程/专注提醒 HUD | 同上 | ➖ |
| 18 | 悬浮专注胶囊运行 | 无桌面悬浮窗（不伪造）；build 58 移除学习页“悬浮计时”开关（macOS 桌面 HUD 专用），Android 通过公开 NotificationCompat 常驻专注通知替代，并由设置→通知“专注时显示常驻通知”真实开关控制；通知展示未真机验收 | ➖/◐ |
| 19 | 悬浮专注胶囊暂停 | 同上，暂停时状态同步到常驻通知；未真机验收 | ➖/◐ |

## 3. 偏好设置（20–26）

| # | macOS 参考 | Android 现状 | 状态 |
| --- | --- | --- | --- |
| 20 | 通用浅色 | build 56：居中 530×530 窗口，内容区上下 20dp、分组间距 10dp；通用三段：外观与显示（主题分段、显示学习/专注模块；移除与课表外观重复的“显示周末”）、快速定制（画笔图标课表外观与壁纸、作息时间表）、数据管理（专注记录 + 紧凑清空历史）；破坏性按钮改灰底灰边仅启用红字；状态图标实心；见 `08_settings_landscape_light.png`；build 57 快捷定制先关闭设置再打开外观/作息，设置窗口点击外部不关闭 | ✅ |
| 21 | 通用深色 | build 49 真机截图：#323232 窗口/#212121 卡片、白色选中标签胶囊 + 深字、紧凑控件；见 `34_settings_general_landscape_dark.png` | ✅ |
| 22 | AI / ChatGPT | build 56：移除卡片内多余分隔线、行距 12dp；Tunnel ID/运行密钥输入、保存配置与密钥已保存到安全存储提示、真实“打开 ClassFlow 时自动启用”开关、状态默认“App 管理的连接已停止”、状态行与连接/停止按钮同行，连接中禁用输入/保存/移除，默认折叠高级选项；见 `35_settings_ai_landscape_light.png`；真实隧道连通未验证 | ✅（UI） |
| 23 | 日历 | build 56：授权文案“已完整授权 (Full Access)/已拒绝访问/未设置”+ 实心图标；默认目标日历“ClassFlow 课程表”（迁移旧默认值）；上课前提醒/备注包含教师与节次/已同步日程；同步与清空按钮灰色禁用态与确认/成功文案对齐 macOS；历史取消维护去副标题、预览与执行按钮上下排列；见 `13_settings_calendar_landscape_light.png`；实际写入系统日历未验证 | ✅（UI） |
| 24 | 通知 | build 56：系统权限卡（通知授权/弹窗样式/系统提示音/打开设置；拒绝态隐藏请求权限并主按钮化）、提醒方式与提示音 5 行（横幅/时效性/状态栏倒计时/专注常驻/系统提示音+试听）、课程提醒（课前提醒关闭时隐藏提前时间）、精确提醒；macOS 的日程与待办/每日早间摘要/测试与队列因后端未支持未添加假开关；见 `24_settings_notifications_landscape_light.png` | ✅（UI，分区未全） |
| 25 | 云同步 | build 66：Console 同步驱动的 S3 字段（Endpoint/Region/Bucket/路径前缀/AK/SK 掩码）真机回显已写入的 CachyOS 配置，凭据存储改为 Keystore 加密 `classflow_sync_prefs_secure`；build 56：默认 WebDAV，无框右对齐服务器/目录/账号/密码与 S3 输入自动保存；完整性校验补齐（WebDAV URL/账号/密码、S3 endpoint/region/bucket/AK/SK），S3 Endpoint 自动推导 Region；覆盖确认文案与同步完成状态对齐；见 `36_settings_sync_landscape_light.png`；实际云端连通未验证 | ✅（UI） |
| 26 | 关于 | build 56：72dp 图标+阴影、20sp 标题、真实 `v1.2.0 (Build 56)` 等宽胶囊、4 行元数据卡、上下 20dp 留白、按钮间距 12dp、复制版本仅按钮 2 秒状态切换无 Toast、11sp 页脚；见 `18_settings_about_landscape_light.png` | ✅ |

## 4. 编辑与管理弹层（27–43）

| # | macOS 参考 | Android 现状 | 状态 |
| --- | --- | --- | --- |
| 27 | 事项管理·课程 | build 57 补充：顶部添加按 Tab 打开添加课程，删除确认单一文案“确定要删除这门课程吗？/删除 课程名”；build 56：560dp 宽弹窗、搜索/分段/卡片；课程行拆分等宽时段 11sp 主色 82% + `•` + 次级色 `@教室`，隐藏空教师；空态 44dp 图标/14sp 标题/主色添加按钮，无结果改“未找到匹配的课程”；删除走确认弹窗；见 `14_entity_manager_landscape_light.png` | ✅ |
| 28 | 事项管理·日程 | build 63：真机切 Tab 截图 `51_entity_manager_events_landscape_light.png`；共享 14dp 圆角卡片/5×50 色条、标题+绿色频次胶囊、`第1-2节 (HH:mm ~ HH:mm)` 无空格节次标签、地点与日期范围/指定周次行、28dp 编辑/删除圆钮、删除确认； | ✅ |
| 29 | 事项管理·待办 | build 63：真机切 Tab 截图 `52_entity_manager_tasks_landscape_light.png`；专注时长按 mac 向上取整 `(target+24)/25` 显示“45 分钟 (2 番茄)”，截止标签 `截止: ...`；build 57：添加待办打开 ScheduleAddDialog 待办模式，勾选圈切换完成，删除单一确认；build 56：完成圆圈可切换、标题+课程胶囊、完成删除线，移除多余备注行； | ✅ |
| 30 | 添加课程 | build 56：500×600，取消/添加课程/保存表头；课程名/学分/备注/8 色色点；填充式教室/教师容器 + 占位文案对齐（教室 (如：理学楼 302)/任课教师 (可选)）；下拉 28dp 白底描边双箭头；时段卡 padding 10/间距 7，周次范围 + 快捷预设 + 28dp 周次矩阵；保存校验课名/时段/非空周次；弹窗不响应外部点击；见 `38_course_add_landscape_light.png`、`03_course_edit_dialog.png` | ✅ |
| 31 | 编辑课程 | build 56：全宽模式分段、内容密度与添加一致（不可外部点击关闭）；单次模式紧凑 radio 生效范围、星期/起止节/教室下拉；三级调课投影与已停/调课胶囊；见 `03_course_edit_dialog.png`、`27_course_edit_temporary_reschedule.png` | ✅ |
| 32 | 新建日程 | build 60：480×580 固定尺寸、灰色选中日程/待办分段（对应参考图；深色为 #636366）、15sp 标题/12–13sp 标签/13sp 正文、72dp 白色描边时间字段、非重复全天“结束日期”、9 项重复频次（含每两周）、提醒顺序含提前 10 分钟且保留非标准自定义提醒、行高 14×10、圆角 12 卡片与 14dp 地点/备注图标；build 56 基础结构保留；弹窗不响应外部点击；见 `25_schedule_add_landscape_light.png` | ✅ |
| 33 | 新建待办 | build 60：事项管理/日程共享 `ScheduleAddDialog` 待办模式 480×580，对照 mac 33 与 `ScheduleTaskFormView`：名称卡、关联课程、优先级分段、开始/截止（通用新建默认勾选截止=当前时间）、9 项重复含每两周与自定义星期/周次/终止、预计专注时长 52×26 等宽输入 + 垂直上下 Stepper ±15（5..480）+ 6 个 11.5sp 胶囊预设、白底深勾复选框、备注卡；`showFocusEstimation` 跟随学习模块设置；见 `50_schedule_task_create_landscape_light.png`、`43_schedule_task_edit_landscape_light.png`、`48_study_task_edit_landscape_light.png` | ✅ |
| 34 | 新建专注待办 | build 60：学习页“新建专注待办”改为复用与日程/待办同一 `ScheduleAddDialog`（不再使用旧的自定义简化弹窗）：480×560、标题“新建专注待办”/“创建”、无模式分段、默认未勾选截止（+4 小时）、自定义星期 [1..5]、结束重复 +3 个月、频率 9 项完整（含每两周/自定义星期/周次/终止条件）、垂直 Stepper 预计时长、创建后通过 `onAddTask` + `onSelectActiveTask` 自动设为当前专注目标；真机截图 + 创建流程验证；见 `16_study_new_task_landscape_light.png` | ✅ |
| 35 | 课表外观 | build 56：520×680；默认极光预设 7 种 140×210 卡片 + 左下蓝勾；内容 padding 20/间距 20、分组浅色卡 #FAFAFA；皮肤设置/整体界面/课程格子 + 表头颜色 + 内联滑杆 + 恢复默认确认；见 `17_timetable_appearance_landscape_light.png` | ✅ |
| 36 | 作息时间表方案 | build 56：480×560，卡片垂直 padding 16/间距 4/图标间距 6，默认新建名“时间表 N”，淡蓝新建+实心关闭，24dp 圆钮与 22dp 选中圆；见 `20_timetable_profiles_landscape_light.png` | ✅ |
| 37 | 编辑作息方案 | build 56：480×600，时间输入浅灰 #EFEFF0（深 White 8%）清晰可见、时长下拉“45分钟”双箭头、统一表单头/圆角 12/红色减号/校验错误置卡片下、删除文案对齐；见 `21_timetable_profile_edit_landscape_light.png`；已接入 BYOC 快照 `timetableProfiles` 合并与墓碑 | ✅ |
| 38 | 节次时间编辑 | build 54：520×480 表单，行高 34dp/时间字段 26dp/删除钮 28dp（Outlined.Delete）、圆角交替行底、添加节次 Outlined.AddCircleOutline，同屏约 9–10 节（本机 13 节数据可滚动）；页脚传入当前学期名；见 `19_section_time_landscape_light.png` | ✅ |
| 39 | 学期课表管理 | build 57 补充：作息方案新建先编辑后保存（取消不写入）；build 56：固定 600×440；去副标题，淡蓝新建+实心完成；原生列表交替底色行（去白卡/边框/蓝边高亮），实心选择圆/18dp 轮廓圆，补 N 门课程、上课时间 bordered 按钮+铅笔/垃圾桶；编辑 440×270 独立表单；见 `22_semester_manage_landscape_light.png` | ✅ |
| 40 | 新建课表 | build 56：固定 440×340，取消/新建课表/创建并使用表头 16sp；圆角 14 卡片、标签宽 80、日期/周数 −/＋ Stepper（1..35）显示“N 周”、作息模板下拉（高校标准 08:30/早八 08:00/当前作息）白底描边双箭头、单行说明；见 `23_semester_create_landscape_light.png` | ✅ |
| 41 | 导入预览 | build 63–65：恢复 mac 480×480 固定高度与“检测到合法的 ClassFlow 格式备份包”副标题；数据概览 6 行 + 合并导入 (推荐) / 覆盖导入（高风险）双策略卡 + 红色警告 + “覆盖并导入”红色按钮 + 覆盖确认弹窗；`ClassFlowImportPlanner` 按 mac 语义实现合并/覆盖与墓碑，4 项单测；Y900 真机走通文件选择→预览→双策略切换→覆盖确认→取消（未对设备数据执行覆盖）； | ✅ |
| 42 | 粘贴 JSON 导入 | build 57 补充：导入菜单直开系统文件选择器并预填 JSON；build 56：480×420 圆角 14，头部 20/14、标题 + 蓝色取消胶囊、说明、白底等宽 12sp 输入区（无 placeholder）、错误红字、左“从剪贴板粘贴”/右“解析并导入”；支持从 .json 文件读入预填；见 `37_paste_json_import_landscape_light.png` | ✅ |
| 43 | 小组件设置/实时预览 | build 85：预览与 Glance 统一 `WidgetPalette` 中性色/官方示例课程色并按各自 L/XL 设置渲染，浅色与深色真机核对；build 84：实时预览读取真实课表（无数据回退示例）；周课表 L 智能=mac Large 周条+今日列表，非智能=全宽网格（并排 lane/整点刻度/当前红线）；巨幕 XL 智能=左右双栏无全局头/右栏仅课程，非智能=全宽网格；聚焦周表=当前 8 小时时段（上午–午后等）并抑制与课程重叠日程；见 `15_widgets_landscape_light.png` | ✅（设置页） |

## 5. 小组件（44–48）

| # | macOS 参考 | Android 现状 | 状态 |
| --- | --- | --- | --- |
| 44 | 小组件 Gallery 浅色 | build 84：2×2 按控件宽度缩放（标题约 19sp/头约 13sp/底栏/药丸放大并下移标题）、4×2 日期列 27% 宽+行文字放大+3 行与后续提示、4×4 Smart XL 双栏（左栏单行日期/周次/今日计数头+分隔线+状态胶囊+最多 4 条+后续提示；右栏仅课程比例时间轴 08:00–20:00/两小时刻度/整点网格线/当前红线/卡片对齐时间，无课程显示“本周暂无课程”）；L 智能预览为 mac Large 周条+今日列表；卡片材质与主课表一致（半透明课程底+顶部高光+描边、日程左侧色条+描边、行卡描边/等宽时间/进行中圆点、无已结束/日程胶囊）；WCAG 前景色；重绘选择器静态预览图；build 85：Glance 与预览统一 `WidgetPalette` 中性容器/文字/分隔/网格线/日列轻底与官方课程示例色，全宽表头去掉整格底色并重绘静态预览图；Y900 桌面现有 2×2/4×2/4×4 小组件在浅色与深色下均实测通过（保留未移除） | ✅（浅/深色真机） |
| 45 | 小组件 Gallery 深色 | build 85：深色容器改中性炭黑 `#1C1C1E`（移除原蓝偏 `#181A24`），主文字白、次文字 `#98989D`、分隔/胶囊/网格线 primary 8%/6%、徽章 `#E86C62`、当前线 `#FF3B30`；课程/日程卡按 mac `themeColor.opacity` 叠在中性底上，WCAG 前景 `#1F1F1F`；Y900 桌面 2×2/4×2/4×4 深色实机截图核对通过 | ✅（深色真机） |
| 46 | ExtraLarge 智能双栏浅色 | build 84：4×4 Glance 宽度 ≥320dp 且 Smart 时双栏：左栏日期+第 N 周胶囊+今日 N项单行头/分隔线/今日 4 条含右侧状态胶囊/“+ 后续还有 N 项”，右栏仅课程（对齐 macOS Smart XL）、自动 08:00–20:00 两小时刻度、整点网格线、当前红色时间线、比例坐标卡片；设置预览移除多余全局标题栏与实机一致；build 85 中性配色（浅容器 #FEFEFE / 深 #1C1C1E、日列 3.5%/1.4%、文字 #1F1F1F/#8A8A8E/#98989D）设置预览与桌面实机浅/深色均核对通过（小组件保留） | ✅（浅/深色真机） |
| 47 | ExtraLarge 智能双栏深色 | build 85：四倍超大字/日列/网格线/分隔/徽章全部接入 `WidgetPalette` 深色中性色，设置→桌面小组件 XL 页签深色预览真机核对；桌面 4×4 当前为 focusedGrid 模式深浅色均实测通过，Smart XL 桌面深色截图待补 | ◐ |
| 48 | ExtraLarge 显示模式对比 | 支持 `smart / coursesOnly / focusedGrid` + `auto / fullDay` 时间轴范围；聚焦周表按 macOS 当前 8 小时时段（上午–午后/午后–傍晚/傍晚–夜间）并独立于 auto/fullDay，非 coursesOnly 网格抑制与课程重叠的日程；设置预览仅课程/聚焦周表为全宽网格（并排 lane/整点刻度/当前红线）；JVM 测试覆盖窗口/时段/抑制/比例坐标；真机已验证 Smart 与 focusedGrid 浅色、focusedGrid 深色与 Smart 预览深浅色；`coursesOnly`/`fullDay` 组合未逐一真机截图 | ◐ |

## 后续优先批次
1. Y900 桌面保留的 2×2/4×2/4×4 小组件已在 build 85 验证浅色/深色与 focusedGrid 模式；待补 Smart XL 桌面深色、`coursesOnly`/`fullDay` 组合截图验收与手机端小组件重做。
2. 补课程详情日程 Sheet（13）独立静态截图；其余 48 屏主流程与弹层已在 Y900 横屏逐屏截图核对。
3. 竖屏 NavigationRail、分屏/自由窗口、大字体、IME 键盘、BYOC 云同步实际连通、ChatGPT 隧道后台存活。
4. 平台专有项（10/11 菜单栏伴侣、16–19 悬浮 HUD/胶囊）继续保持 `➖` 或使用 Android 常驻通知替代，不伪造悬浮窗。

## build 86 增量复验（2026-12-21）
- **课程页文字居中**：真机持久化设置中“格子文字水平居中/垂直居中”被开启（macOS 默认 false），已关闭并复验主课表恢复左对齐（01/02）。
- **学习页最近专注记录**：时钟+勾选徽章图标、11dp 行圆角、系统错误红清空历史，真机对齐（06）。
- **小组件（44–48）**：新增第四类「巨幕周表 (XL)」独立 provider（6×4），周课表 (L) Smart 改为周条+今日列表；下节 (S) 过滤与课程重叠的日程；四类组件均监听共享 revision 并在设置变更时立即刷新；XL Smart 浅/深色与 `coursesOnly + fullDay` 桌面截图已完成，周四 10:15 课程正常显示；手机端小组件加入窄宽紧凑头/周条、缩放下限与按高度限行（无手机实机，`[UNVERIFIED]`）。
- **通知（24/43）**：通知设置补齐日程与待办、每日早间摘要、课程准点二次提醒、提示音选择（系统铃声/静音/试听）、预览提醒、分类队列统计；通知动作（稍后 5/10 分钟、查看）与点击 tab 路由真机验证；专注常驻通知（chronometer/暂停继续/结算）与应用内顶部专注条真机验证。
- **深色复验**：主课表/日程/学习/统计 + 设置六标签 + 快捷六宫格/课表外观/事项管理深色截图抽查通过；其余编辑弹层深色逐屏仍为待办。

## build 87 增量复验（2026-12-21）
- 课程/日程卡“文字水平/垂直居中”设置修复后真机验证标题、地点、教师、时间均居中（01/02）。
- 小组件深链详情按目标卡片真实 bounds 锚定，与直接点课表卡片一致；日程 Hero/列表锚点拆分、全天胶囊下方、日视图上下翻转、周选择器居中、颜色选择器上方翻转、顶栏周次/快捷菜单按按钮实测位置。
- 通知设置四按钮单行、精确闹钟按钮位于状态行右侧；静音倒计时通知纳入了日程，真机显示“下个日程 · 晚餐”倒计时。
- 最近专注记录行圆角 10dp、暗色中性底、图标镂空环、两行标题。

## build 88 增量复验（2026-12-21）
- 课程添加/编辑弹窗：页面 `#ECECEC`、卡片 `#FCFCFC`、白色 52dp 头部、基础信息行 12dp 纵向留白、时段卡 14dp/12dp 间距、浅边框 `#E2E2E7`、`#8E8E93` 占位符、描边教室/教师图标、周次矩阵近白面板+白色预设胶囊（真机对照 30/31 截图）。
- 课表外观：紧凑缩放开关 + 44dp 行高、白底头部、macOS ColorPicker 风格色井（真机对照 35 截图）。
- 表单类弹窗头部统一白底：新建课表 440×340（日期边框控件 + 双箭头、周数白底步进器、白底 54dp 表单头）、时间表编辑 480×600（页面 `#ECECEC`、紧凑开关、双箭头时长下拉）、课表管理 600×440、课程编辑 500×600（真机对照 37/39/40 截图）。
- 粘贴 JSON：`#ECECEC` 页底、白底头部、`#FCFCFC` 编辑区、禁用导入按钮白底描边主文字（真机对照 42 截图）；导入预览按 mac 修正为 480dp 宽与同色系页面/卡片（代码核对，未做真机文件导入截图）。
- 新建日程默认时间模式改“按作息节次”，红色预设选中（真机对照 32 截图）。
- 最近专注记录图标改为实心 `clock.badge.checkmark.fill` 同款并修复深色镂空底色（真机对照 06/07 记录卡）。
- 改动均为 UI/默认参数；`assembleRelease` 成功并直接安装 Y900（versionCode 88）；未重跑全量单元测试。

## build 89–90 增量复验（2026-12-21）
- 设置表单四页（AI / 日历 / 通知 / 云同步）分组标题改 14sp 粗体主文字（对齐 mac SwiftUI Form），通用/备份保持 13sp 次级灰；真机核对 AI / 日历 / 通知 / 云同步。
- 浅色设置输入框改透明底（与 `#F2F2F2` 卡片同底 + 14% 主文字描边），真机核对 AI 页。
- 关于页应用图标 68dp 对齐 mac。
- 导入预览概览行 17dp 高 / 16sp 行高 / 0.5dp 分隔线，行距 33.7dp（mac 33.6pt）；真机用临时合法 `.classflow` 文件验证预览页（未确认导入，测试文件已清理）。
- 深色抽查课程添加与课表外观弹窗正常；验证后恢复浅色。
- `assembleRelease` 成功并安装 Y900（versionCode 90）；未重跑全量单元测试。
- 深色复验：设置表单四页（AI/日历/通知/云同步）与导入预览均截图核对正常；临时 `.classflow` 测试文件已删除。
- 自由窗口宽度复验（`am task resize`，未改系统设置）：Medium ~653dp 竖窗自动显示左侧 NavigationRail，偏好设置 530dp / 课程添加 500dp 弹窗完整；Compact 430×700dp 窄窗自动回到底部导航，事项管理 / 添加课程 / 偏好设置均自适应无溢出。已知 Compact 周课表 7 日列过窄（约 50dp）文字较密，作为后续手机/窄窗优化项；大字体缩放因不改系统全局设置保持 `[UNVERIFIED]`。

## build 91 增量复验（2026-12-21）
- 真实桌面小组件（L Smart / M 今日 / S 下节 / XL 聚焦周表）与 44/46/48 参考图复核：M 星期改「星期一」并拆分月份次级样式、23.9% 左右比例；L/XL 日期范围 `12/21 – 12/27`；L/M 后续文案按课程/日程区分；XL/L 时间轴刻度按 mac dense 规则（字号/等宽/右对齐/轴宽）。
- 小组件设置四类预览尺寸恢复 mac 精确框：S 164×164、M 344×164、L 344×344、XL 560×274；L/XL 预览头部与后续文案字号对齐 mac。
- AI 设置输入框（22dp 高/250dp 宽/6dp 圆角/31dp 行）真机截图与 mac 22 对照。
- `assembleRelease` 成功并安装覆盖 Y900（versionCode 91）；未跑单元测试（UI/布局调整）。

## build 92 增量复验（2026-12-21）

- **Compact/窄窗周课表列宽修复**：新增 `ui/timetable/WeekGridColumns.kt`（`computeWeekGridColumns`）——可用宽度足够时维持 7 日等分满铺（平板横屏/常规宽度与既有 mac 对齐布局不变）；空间不足时每列保证 `88dp × max(1, fontScale)` 最小可读宽度，超出部分横向滚动。`WakeUpDayHeaderRow`、`AllDayEventsRow` 与 `TimetableCanvas` 共享同一 `ScrollState` 与同一列宽计算，表头日期与网格同步滚动，左侧节次轴固定；当网格进入横向滚动时禁用整周左右滑动手势，避免与列滚动冲突，改由顶部左右周箭头切周。
- **真机复验（Y900 `HA2KJP88`，build 92，直接安装覆盖）**：
  - Compact 430×700dp 自由窗口（`am start --windowingMode 5` + `am task resize`，未改系统设置）：原先每列约 47dp、标题每行 2 字；修复后每列 88dp，显示约 4 日列，标题/时间正常换行与省略，左右滑动仅滚动网格与表头（周次保持第 17 周），截图为 `docs/showcase/android-build92/01_*`、`02_*`。
  - Medium 653×780dp 自由窗口：左侧 NavigationRail + 主区域周课表；因可用日网格宽度不足 7 列均分 88dp，进入横向滚动且卡片可读，周次保持第 17 周；截图为 `03_*`。
  - 恢复横屏全屏 1280×853dp 后主界面与修复前一致（无滚动、7 日满铺）；点击日历事件“科研深度工作 A”与课程“程序分析与安全”分别弹出日程/课程详情 Popover，位置正常锚定；顶部 ＋ → 添加课程弹窗打开、标题输入框聚焦显示候选记录弹层，未保存退出（未改动数据）。
- **测试与产物**：新增 `WeekGridColumnsTest` 5 项（平板满铺、窄窗最小列宽滚动、单日全宽、最小宽度边界、大字体放大最小列）定向通过；`:app:assembleRelease` 成功；`dist/ClassFlow-Android-1.2.0-build92-preview.apk`（14,754,699 字节，SHA-256 `0e42dbf486195714900d3b7b240c252eb7ed88b437417e7f2f4b05e4c026f53e`）及 `.sha256`；versionCode 92 / versionName 1.2.0。本地未 commit/push/发布 Release。
- **限制**：`[UNVERIFIED]` 系统大字体缩放（font_scale 未改系统设置）、真实竖屏 853×1280dp（未改旋屏设置）、软键盘（测试设备未渲染软键盘）、Android 手机真机、手机端小组件重做。

## build 93 深度审计与上游 build 61 语义对齐（2026-12-21）

- **数据/同步**：`WeekPatternRules` 对齐 Swift（ALL/ODD/EVEN 不看 customWeeks，CUSTOM 显式周次 + canonicalize），移除解码时伪造 1..16 周；`SyncMergeRules` 端口 Build 61 字段级 `StudyTask.updatedAt` 合并、进度单调、课程元数据合并、同 UUID 课表原位更新与防误合并；`FullSyncManager` 增加 peer manifest 游标持久化、同步/强制拉取互斥锁、合并前重载本地状态、强制拉取前先验证快照且不提前清墓碑；focus record 兼容 Swift 参考日期数值（秒）并规范化中文优先级；WebDAV 递归 MKCOL + 404/409 重试，S3 规范化 RFC3986 URI 与 continuation-token 分页；Keystore 写入失败不再删除旧明文/回退明文，设备 ID 同步创建。
- **导入/导出**：备份导入使用 strict 解码并要求 archive 各 manifest 计数一致；ICS 导入按（标题/星期/时间）聚合课程并用学期起始周推导周次、识别全天/跨天 VEVENT 与 RRULE，同时保留非课程日程与学期时区；ICS 导出为有提醒事件输出 VALARM；OpenFormat 导入重写为 AISchedule/WakeUp/数组解析并钳制星期/节次，粘贴 JSON 对话框改为调用该解析器；导入后清除被恢复 ID 的墓碑；ICS 日程映射到当前学期。
- **通知/系统日历/专注/小组件**：`ReminderPlan` 按最大提前量扩展窗口且多日事件只在 origin 首日提醒；`ReminderScheduler` 增加倒计时状态在上下课切换/午夜动态重排闹钟，设置页 `pendingAlerts` 改为 IO 异步；`CalendarContract` 同步用稳定实体映射键、按学期隔离映射、按学期时区解析、过滤非活跃周/已停实例、更新提醒与内容哈希、失败插入不写幽灵映射；专注计时默认完成数 0→首个番茄短休息、1Hz 关闭写盘/重复设闹钟、墙钟补 tick、外部完成去重；小组件缓存指纹使同步/MCP 后即时刷新、过滤已停/幽灵实例、fullDay 06:00–24:00 动态起点、Glance 子项按 10 上限分块。
- **UI/状态/性能**：`singleTop` + `configChanges` 避免通知点击重复 Activity 与旋转丢弹层；`handleIntent` 无 tab extra 不重置页面；`LocalMacPopoverAnchor` 覆盖所有弹层修复快捷菜单/详情锚点；修复偏好设置备份子页返回、日程页“新建待办”误开日程表单、新建槽位非法节次 0/99/13；导入导出/壁纸解码移出主线程，设置持久化与同步凭据写入 250–350ms 防抖并在销毁时 flush；`DateTicker` 跨午夜刷新课表/日程/统计；导入预览/时间表弹窗高度与详情滚动适配小窗/长内容。
- **验证**：app **202** + hyperos-adapter **2** 单元测试全通过（新增 `CoreAuditRegressionTest` 6、`ImportAuditRegressionTest` 4、`SyncAuditRegressionTest` 5 等）；build 93 `:app:assembleRelease` 成功并真机安装 Y900 11，主界面/日程/学习/设置/快捷菜单锚定/桌面小组件显示正常、crash buffer 为空，截图见 `docs/showcase/android-build93/`。
- **限制**：`[UNVERIFIED]` 真实 BYOC 云同步往返与多设备游标、真实系统日历写入/提醒更新、ChatGPT 隧道云端实际调用、锁屏/Doze 通知送达与倒计时切换、系统大字体/真实竖屏全屏、手机端小组件；本轮无 macOS 源码修改。

## 第二轮深度审计（build 94，2026-12-21）

- **数据/同步/导入**：`JsonExtensions` 统一处理显式 JSON null；列表解码逐元素跳过坏条目对齐 Swift resilient decode；UUID 比较忽略大小写并去重学期/例外/专注记录；强制拉取保留本地 `excludedDates`；同步发布 snapshot/revision/manifest 写入失败与同步期间本地编辑冲突时停止覆盖并保留本地编辑；任务 `createdAt`、缺省 `targetMinutes=45`、缺省 count 终止对齐 Core；ICS 识别 macOS 导出 `周次:`/`教师:` 描述、展开课程 RRULE、普通事件使用稳定 UUID；ZIP 累计大小上限计入当前条目并跳过未知条目；频率别名 `weekdays/workdays` 兼容与未知值保留。
- **系统日历/通知/专注/小组件**：CalendarContract 全天事件改 UTC 零点→次日零点，内容哈希纳入 `calendarId`，日历改名迁移旧事件；提醒倒计时边界改用独立精确 Alarm、仅刷新状态通知，不再触发全量 rearm；预览提醒稍后动作不写入真实 snooze；提醒通知携带 key/sourceId/eventDate 并在 `MainActivity`/`MainScreenHost` 定位到对应周/实例打开详情；专注会话持久化时间锚点与会话 ID、完成闹钟不受常驻通知开关门控、外部完成结果持久化并按 taskId/sessionId 幂等消费、开始任务专注沿用当前模式/时长且休息中跳过休息；小组件日期键改 ISO 本地日期避免本地数字 locale 不匹配。
- **UI/性能/构建**：顶栏备份导出补传 schedules、设置页导出/导入移出主线程、导出临时文件持久化路径防 Activity 重建丢失、节次编辑回调同步 ViewModel、日视图 7 日表头可横向滚动、学习统计指标按 map 快照刷新、关闭学习模块隐藏课程详情专注入口、壁纸亮度异步检测与缓存、弹层锚点坐标改普通 ConcurrentHashMap 并限长、节次维护预览与学期管理统计异步化；release 开启 R8 + 资源裁剪（保留规则覆盖 Room/Glance/local/sync）。
- **验证**：app **215** + hyperos-adapter **2** 单元测试通过（新增 `AuditRound2RegressionTest` 11 项）；`:app:assembleRelease` 成功（versionCode 94，APK 约 3.78MB）；Y900 真机安装并启动主课表、桌面小组件正常、crash buffer 为空。
- **限制**：跨多日全天日程仍按每日实例写入系统日历（时区已修正）；`[UNVERIFIED]` 真实云同步/日历写入、锁屏 Doze 完成闹钟、提醒深链各提醒类型、系统大字体/竖屏/分屏、手机端小组件；触控目标 48dp 与固定紧凑高度项仍需按页面逐项做真机回归。

## CachyOS 跨端审计落地与逐页验收（build 95–96，2026-12-22）

- **来源**：对照 CachyOS build 134（`cachyos` 提交 `cbcd047` / `docs/CACHYOS_MACOS_PARITY.md` 13.21 节）留下的 Android 只读审计项逐条落地：
  - `MainScreenHost` 的 `THIS_AND_FUTURE` 删除改用 `ScheduleMutationCoordinator.truncateBefore`（按 WeekPatternRules 展开 ALL/ODD/EVEN/CUSTOM 活跃周后规范化，不再把 ODD/EVEN 当全周或留下无活跃周的幽灵时段）；课程/课表/日程删除与本次及以后截断统一清理关联 exceptions 并写 `exception`/`schedule`/`calendarEvent` 墓碑；新增例外按 `scheduleId + originalDate` 去重覆盖。
  - `SyncMergeRules.mergeTask` 将 `StudyTask.targetMinutes` 改为可空（缺省为 null、显式 45 保留），合并按 Swift `if let` 规则；`ClassFlowViewModel` 课程详情/专注入口创建的任务同时写 `createdAt/updatedAt`。
  - `S3StorageProvider.decodeXmlEntities` 改为单遍实体解码并支持 `&#123;` / `&#x1F600;`，修复 `&amp;lt;` 二次解码；`CalendarCancellationCleanup` 使用 `normalizeFrequency` 判定不重复。
  - `WidgetsAndAppearanceDialogs` 预览改读 `WidgetDataManager.peekWidgetData` 只读缓存并在 `LaunchedEffect + Dispatchers.IO` 构建，移除示例课表回退与组合期快照写入；`FullSyncManager` 旧 bundle 保留 `startWeek/endWeek/customStartTime/customEndTime/courseId` 且 `weekPattern` 大小写不敏感；`TaskRecurrence.nextTask` 对空白/非法 dueDate 返回 null 并写入新 `createdAt`、清空旧 `updatedAt`；`ReminderPlan` 重叠判定补分钟区间→节次时间→节次范围三级回退，对齐 macOS `TimelineItemOverlap`。
- **逐页真机验收（Y900 `HA2KJP88`，build 95/96，浅色横屏 1280×853dp）**：用 uiautomator 定位并逐页截图检查——主课表周视图/日视图、日程页、学习页（专注时钟、统计与热力图、滚动后最近专注记录）、偏好设置 通用 / AI / 日历 / 通知（含滚动分区）/ 云同步 / 关于、快捷六宫格、课表外观、设置时间表、事项管理（课程/日程/待办三 Tab）、周次选择 Popover、添加课程、添加日程、课程详情锚定 Popover、导出菜单、小组件设置四类实时预览（S/M/L/XL 均显示真实当前周课表）。页面层级、弹层锚点、小组件预览与 macOS 参考一致；验收发现并修复“偏好设置切换标签时保留上一标签滚动位置导致云同步页顶部被裁切”的 bug，build 96 复验已回到顶部。
- **验证与产物**：app **222** + hyperos-adapter **2** 单元测试通过（新增 legacy bundle、显式 targetMinutes、频次清理、周次截断、XML 实体、后继时间戳、节次重叠回退 7 项）；`:app:assembleRelease` 成功（versionCode 96，R8 资源裁剪 3,779,421 字节）；真机安装 build 96 冒烟无 crash；`dist/ClassFlow-Android-1.2.0-build96-preview.apk`（SHA-256 `5b14b3163f36befa70fd363b9a4ece1ed796eca0aa2f62f2ec5a0b28e2887907`）及 `.sha256`，build 94/95 产物保留，`dist/SHA256SUMS.txt` 已追加；本地未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实 BYOC 同步往返、系统日历写入、锁屏/Doze、竖屏/分屏/系统大字体、暗色逐页（前轮已验收）与手机端小组件；跨多日全天日程仍按每日实例写入系统日历；触控目标 48dp 与紧凑固定高度控件仍未逐项调整。


## 第三轮深度审计与精修（build 97，2026-12-22）

- **后台通知/专注/日历/组件审计（后台审计子代理 14 项逐条核对）**：
  - `ReminderReceiver` 转发 `ACTION_COUNTDOWN_BOUNDARY`，倒计时上下课/午夜边界 Alarm 真正生效；倒计时边界与 Chronometer 目标改用 `LocalDate + LocalTime` 绝对时间，修复秒数偏差与 DST 偏移。
  - 专注完成 Alarm 在开机/改时间/改时区广播后重排；时钟回拨触发早到时重新定时而非静默丢弃；`applyCommandFromStore` 无 ViewModel 时“结算”走 `settle()` 并把已专注分钟写入待消费完成记录；非活跃/完成/冷启动统一取消旧常驻通知；会话恢复保持 60 天上限。
  - `CalendarEventProjection` 非计数重复只枚举可能覆盖当前周的原点（`max(start, monday - span)`..`weekEnd`），避免长历史日程每周从头遍历；保留按次数规则从原点计数语义。
  - `AndroidCalendarSyncService` 主循环/清理阶段逐项异常保护，返回 `partialFailure` 并保留已处理与未处理映射，提醒写入失败不阻断映射；界面始终保存部分映射并提示可重试，避免重复事件；`CalendarSettingsView` 同步失败/中断文案区分。
  - Glance 周表 band 分块改为按数量动态分块并二层 ≤10 子节点（最多支持 1000 band），避免密集课表超 RemoteViews 10 子节点；小组件深链携带 `open_tab=timetable`，自动切回课表页消费目标。
  - ChatGPT 服务新增 `ChatGPTConnection.running` 运行态；失败/重试态仍显示“停止连接”并禁用输入，停止后可更换凭据重新连接。
  - MCP `endRepeatType` schema 增加 `untilDate`，校验兼容 `until/until_date` 并统一回写 `untilDate`；提醒深链新增 `occurrenceId/scheduleId`（计划模型/JSON/Intent/MainActivity/MainScreenHost 精确匹配），同课程同日多时段不再定位错实例；通知设置页待发送队列可见期间定时刷新。
- **数据/备份/同步（前段本轮落地复核）**：`StudyTask` 补齐 Swift `estimatedPomodoros/completedPomodoros/completedMinutes/totalFocusMinutes/completedAt`，缺省时长按 Swift 公式（默认 50 分钟），合并规则含完成番茄与总时长单调，重复后继重置并在生成前处理同 ID 墓碑；`.classflow` 新增可选扩展 4 条目（studyTasks/focusRecords/dailyMinutes/timetableProfiles）+ 独立 `extrasChecksum`，仅调用方提供扩展时写入，核心 v2 六条目格式保持完全兼容，导入要求声明与条目一致并校验；清空专注历史写 `pomodoroRecord` 墓碑；ICS 导出补周次描述并为无提醒课程输出默认 VALARM，导入用解折叠行元数据；同步 profile 同 ID 改为 peer 替换；legacy bundle 补 `courseId`；导入合并同日历系列以本地为基准并集排除日期；移除 Manifest 明文 HTTP 并强制 https（仅 localhost 回环可 http）；`dailyMinutes` 由专注记录统一派生并持久化；小组件例外集合纳入日历日程 ID；导入读取设 JSON 16MB/ICS 32MB/ZIP 128MB 上限；凭据 EncryptedSharedPreferences 单例缓存与 IO 读取；`AppForeground` 门控专注 1Hz ticker、课表/日程/今日日期分钟与午夜 ticker，后台暂停、回前台补算；多日全天日程按连续区间合并写入 CalendarContract。
- **平板 UI 精修**：课程详情窄屏 BottomSheet 增加 `verticalScroll` 不再裁切；日程页顶栏在 <820dp 或字体缩放 >1.15 时改为两行（标题+操作 / 周切换+日期条），大字体/分屏不挤出按钮；学习页专注卡顶栏在窄宽/大字体下拆两行（模式+阶段 / 目标胶囊全宽），时长预设横向滚动，自定义时长输入增至 48×36dp，子页签 `widthIn(220..280)`/`heightIn(min=32dp)`，时钟字号按系统字体缩放上限约束避免撑出 220dp 圆环；周次 Popover 增加 72% 屏高上限并可滚动，快捷周格按注释限制为前 25 周并增大至 36dp，编辑课表弹窗自动高度上限 360dp、日期行 `heightIn(min=28dp)`；课表周滑动/滚动判定改用 `onGloballyPositioned` 实测宽度（修正左侧 Rail/分屏后与 `screenWidthDp` 不一致导致的手势冲突）。
- **自动化验证**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` 通过，app **227** + adapter **2**（新增回归：长历史重复投影窗口/次数语义、备份扩展往返与仅核心包兼容、提醒 occurrence/schedule 标识、MCP `untilDate` 归一化）；`:app:assembleRelease` 成功（versionCode 97 / versionName 1.2.0，R8）。
- **真机冒烟（Y900 `HA2KJP88`）**：`adb install -r` 覆盖安装 build 97 成功（versionCode 97），启动主界面为当前周课表（截图确认 7 日网格、课程/日程卡片与底部悬浮胶囊正常），logcat 无 ClassFlow 崩溃；`wm size` 2560×3840 / density 480。未修改系统设置、未改动用户业务数据；本轮未重拍 48 屏图库。
- **产物**：`dist/ClassFlow-Android-1.2.0-build97-preview.apk`（3,795,801 字节，SHA-256 `101480f6e9c28aa0f5e7702001d18022e8de0b5dbf73c34d3dd5baa5d707b9a1`）与 `.sha256`；`dist/SHA256SUMS.txt` 已追加 build 97，保留 build 94–96 及更早产物；本地未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实 BYOC 云同步往返、系统日历真实写入、锁屏/Doze 完成闹钟与提醒送达、ChatGPT 隧道云端、系统大字体/竖屏/分屏/自由窗口/软键盘、手机端小组件；学期时区与设备时区不一致场景仍沿用 macOS/CachyOS 的混合语义（周次/系统日历用学期时区，提醒/组件“今天”用设备时区），未强行统一；部分 28dp 紧凑按钮/72dp 行的 48dp 触控目标与日程/课表每分钟 ticker 拆分待后续逐页回归；跨多日全天日程已合并写入，但覆盖更新/删除跨度边界仅代码审查。


## 时区统一、局部刷新与平板触控复验（build 98，2026-12-22）

- **统一时区策略（对齐 macOS 应用行为）**：macOS `AppState+NotificationsAndWindows` 的 `TimelineEngine` 与通知/日历规划均取 `TimeZone.current`/`Calendar.current`。Android 现新增 `TimelineProjection.deviceTimeZoneId()`，周次计算、ViewModel/主界面、提醒规划与倒计时、小组件数据/刷新、MCP 课表查询、系统日历 CalendarContract 同步全部统一使用设备本地时区；`Semester.timeZone` 仅保留用于 ICS 导入/导出与 `.classflow` 交换格式。修复设备时区与学期字段不一致时周一/午夜课程与提醒错位；新增回归 `schedulingUsesDeviceTimeZoneNotSemesterField`、`calendarSyncAllDaySpanMergesAcrossYearBoundary`。
- **逐分钟刷新局部化**：`TimetableCanvas` 当前时间红线提取为 `CurrentTimeIndicator` 叶子，仅该 7dp 指示器按分钟重组；`AgendaScreen` 的 Hero 选择与分钟 ticker 移入 `heroSection` item，日程列表/待办卡片不再随分钟重组；两者仍受 `AppForeground` 前后台门控。
- **列表惰性化**：`EntityManagerDialog` 三个 Tab 改为带稳定 `id` key 的 `LazyColumn`，保留空态与 20dp/12dp 内容内边距；学习页目标下拉列表改 `LazyColumn`（`items(..., key = { it.id })`，最大 280dp）。Agenda 已使用 LazyColumn 承载 Hero/双栏卡片。
- **触控目标补齐（保留 macOS 视觉）**：底部悬浮胶囊 Tab 高 48dp/最小宽 72dp；专注顶部条按钮 48dp；日程周切换箭头 40dp/胶囊 36dp/回到今日与新建 36dp/七日条 44dp/任务勾选与日程删除 40dp；学习子页签 40dp/模式胶囊与目标胶囊增高/时长预设 36dp/自定义输入 48×40dp/开始专注 48dp/次要操作 44dp/重置 44dp/任务勾选 40dp/开始胶囊 36dp/删除 40dp/目标行 40dp；课表表头日期格 44dp/全天条目 36dp 居中；课表顶栏图标 40dp、周/日切换 96×36dp、快捷周格 40dp、框线小按钮 36dp、选择指示 36dp、周数步进器 28×44dp；事项管理卡片操作与任务勾选 44dp、搜索框 40dp、Tab 36dp。密集设置表单与详情小胶囊保持 macOS 参考尺寸。
- **真机复验（Y900 `HA2KJP88`，build 98，versionCode 98）**：
  - 深色主课表/日程/学习三页截图正常：日程两行顶栏（日期 + 周切换/七日条/新建）与 44dp 七日条不溢出；学习页模式/目标/阶段一行、时钟/预设/按钮正常；无 crash/ANR。
  - 自由窗口：`am start --windowingMode 5` + `am task resize`（未改任何系统设置）——667×767dp Medium 显示左侧 `课流` NavigationRail、顶部周切换/本周/周-日/添加/导入/导出/更多全部可见，课表横向滚动；430×700dp Compact 回到底部 Material NavigationBar、标题与工具两行排布、课表最小 88dp 列横向滚动；新增课程弹窗在 430dp 宽内完整显示，点击“课程学分”后 Sogou 软键盘弹出且字段/弹窗保持可见；测试未保存/未修改数据。
  - 验证结束移除自由窗口任务并重新全屏启动，恢复浅色主课表（截图归档 `docs/showcase/android-build98/`）。
- **验证/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` app **229** + adapter **2** 全部通过；`:app:assembleRelease` 成功（versionCode 98 / versionName 1.2.0，R8，3,795,801 字节）；`dist/ClassFlow-Android-1.2.0-build98-preview.apk`（SHA-256 `0360b42dbfa733678063efdffef15ce756f77b2254a8e66636257348b933483e`）及 `.sha256`，保留 build 97 及更早产物，`dist/SHA256SUMS.txt` 已追加；本地未 commit/push/发布。
- **仍受环境限制**：系统字体缩放（不改系统全局设置，`[UNVERIFIED]`）、真机物理旋转竖屏（用自由窗口 430×700dp 验证布局，`[UNVERIFIED]`）、真实 BYOC 云同步往返/系统日历真实写入/ChatGPT 隧道云端/锁屏 Doze 通知送达（`[UNVERIFIED]`）、48 屏图库全量重拍（本轮只归档深色三页 + 自由窗口/键盘七张，其余沿用既有图库）。


## 竖屏导航修正（build 99，2026-12-22）

- **去掉竖屏左侧栏**：`AdaptiveLayout.usesNavigationRail` 固定为 `false`；`usesFloatingCapsule` 改为 `windowClass != Compact` —— 平板竖屏（Y900 853×1280dp Medium）与横屏/大竖屏 Expanded 统一复用横屏底部玻璃悬浮胶囊；仅 Compact 手机/窄窗保留 Material NavigationBar。`AdaptiveAppShell` 移除 `AdaptiveRailShell`、`NavigationRail/NavigationRailItem` 与设置齿轮入口（设置仍从课程顶栏“设置与快捷功能”进入，与横屏一致）。
- **Medium 表头两行防溢出**：触控按钮放大到 40dp 后，667dp 竖屏自由窗口单行标题+周切换+周/日+添加/导入/导出/更多会挤出“更多”按钮；`WakeUpHeaderView` 将 Medium 与 Compact 都按两行排列（标题行 / 工具行右对齐），全部工具完整显示。
- **真机复验（Y900 `HA2KJP88`，build 99 / versionCode 99）**：
  - 竖屏全屏（2560×3840，853×1280dp 等价）：无左侧栏，底部悬浮胶囊（日程/课程/学习）居中，标题行与工具两行完整显示 7 日课表；
  - 667×890dp 竖屏自由窗口：无 `课流` 左栏，底部胶囊完整，`上一周 / 本周 / 下一周 / 周-日 / 添加 / 导入 / 导出 / 设置与快捷功能` 全部可见；七列超出宽度时按 88dp 最小列宽横向滚动；
  - 移除自由窗口任务恢复全屏，logcat 无 crash/ANR；未修改系统设置/未改用户数据。截图 `docs/showcase/android-build99/`。
- **验证/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` app **229** + adapter **2** 通过（`AdaptiveLayoutTest` 断言更新为 Medium/Expanded 均无 rail、使用胶囊）；`:app:assembleRelease` 成功（versionCode 99，R8，3,795,801 字节）；`dist/ClassFlow-Android-1.2.0-build99-preview.apk`（SHA-256 `38afef4cf93fee72df9d68ef8ea698453f4bdd8a6d639ca708f03aa0b1abd4fe`）及 `.sha256`，保留 build 98 及更早产物，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。

## 第四轮深度审计与精修（build 100，2026-12-22）

两个只读审计子代理（数据/同步/通知/日历/组件/自动化、UI/性能/状态恢复/macOS 对齐）共报告 30 项，经逐条对照源码核实后落地：

- **专注/通知**：后台通知操作先按持久化墙钟补算再暂停/结算（修复 ViewModel 存活但 ticker 暂停时丢失后台分钟）；`FocusPendingCompletion` 区分 `complete` 与 `settle`，通知“结算”后下次启动不再误入休息阶段/多计番茄；桌面通知设置页待发送队列改为读取 `ReminderScheduler.rebuild()` 写入的 `scheduled_alert_meta`（缺失时回退旧计算），避免停留期间每 3 秒重读全库重建计划；通知页轮询与周期自动同步受 `AppForeground` 门控，周期同步回前台按上次尝试剩余间隔继续而非重置；Glance 四类 Receiver 统一走 `NextClassWidgetRefresh.request()` 合并刷新（取消各自 `super.onUpdate`+重复广播刷新风暴）。
- **日程编辑与 ICS/导入**：`ScheduleAddDialog` 兼容 `HH:mm`/`yyyy-MM-dd HH:mm`/ISO 时间（修复编辑 MCP/ICS 日程被重置为 09:00–10:30）、保留 `intervalWeeks`、校验 `HH:mm` 不会污染日期；新建全天日程开始日期变更时联动/钳制结束日期；新建日程/待办从课表槽位、当前浏览周与日程所选日推导 `initialDate`（不再落到今天），Agenda 新建使用学期总周数（不再写死 20）；ICS 标题含“课”字但无课程元数据的普通事件保持为 `CalendarEvent`。
- **数据/备份/同步**：`StudyTask` 时间戳序列化为整秒 UTC（Swift `ISO8601DateFormatter()` 默认可解析）；`ClassFlowImportPlanner` REPLACE 为保留课程内被替换的旧 schedule 写 `schedule` 墓碑，MERGE 合并旧 `dailyMinutes` 与导入/派生值；`readSnapshot` 合并 stored 与 focusRecords 派生分钟（不再覆盖无记录的旧热力图数据）；`FullSyncManager` 强制拉取遇到空学期时保留并发布本地学期；`SettingsManager.parseImportedSettings` 支持 macOS 扁平 `settings.json` 并与现有设置合并；启动/同步/导入后的 `reloadAllAsync()` 在 `Dispatchers.IO` 读取快照并保留 `SavedStateHandle` 恢复的选中周次；删除当前学期/导入切换后同步 active 学期的节次时间；`TimelineProjection` 对非 CUSTOM 但超出 startWeek/endWeek 的课程在 `showNonCurrentWeekCourses=true` 时输出 ghost（对齐 mac TimelineEngine）；系统日历同步在内容哈希未变时探测外部事件是否仍存在并校验提醒，被外部删除的事件自动重建。
- **视觉/可用性**：`ui/theme/ContrastColors.kt` 新增共享 `Color.preferredForeground()`（WCAG gamma 2.4、阈值 0.179，黑 88%/白），替换 `TimetableScreen` 原先错误的 5 次方实现并接入 Agenda Hero；状态栏/导航栏图标与底部胶囊材质/文字按 `isWallpaperDark`（自定义壁纸）切换；Compact 底部导航窗口去掉页面重复 76dp 留白；统计 24 周热力图初始滚动到当前周；粘贴 JSON 解析移到 `Dispatchers.Default`（2,000,000 字符上限并提示改用文件导入）；Activity 深链目标通过 `onSaveInstanceState` 跨重建恢复。
- **验证**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` app **238** + adapter **2** 全部通过（新增 `Build100AuditRegressionTest` 6 项与 `Build85ColorParityTest` WCAG 对比度断言）；`:app:assembleRelease` 成功（versionCode 100 / versionName 1.2.0，R8）；Y900 `HA2KJP88` 安装 build 100 冒烟：竖屏全屏主课表/日程/学习切换正常、无 FATAL/ANR，截图核对淡色胶囊与 Hero 对比色；`dist/ClassFlow-Android-1.2.0-build100-preview.apk`（`ac36116d48dbf6c66a6b609dd4708c9959d0ee6031252e97a8d81b146c8adce7`）及 `.sha256`、`dist/SHA256SUMS.txt` 已更新。未 commit/push/发布。
- **保留限制**：`[UNVERIFIED]` 真实 BYOC 云同步往返、系统日历真实写入、ChatGPT 隧道云端、锁屏/Doze 通知送达、系统字体缩放/真实物理旋转/分屏/软键盘、手机端小组件；Activity 进程重建后编辑弹窗表单草稿的完整保存、Study/Agenda 任务列表彻底 LazyColumn 化、深色/浅色自定义壁纸下 Agenda/Study 页头文字对比度与全部 28/36dp 紧凑控件 48dp 化仍待后续轮次。

## 第五轮跨端审计与 UI 精修（build 101，2026-12-22）

- **底部胶囊/材质对齐 macOS 源码**：对照 `WakeUpTabBar.swift` 与 `ClassFlowDesignSystem.swift`，移除 Android 自加的 `glassSheenBrush` 白色高光带（此前造成胶囊内“白条”与下层文字透出重影）；胶囊改为 `regularMaterial` 近似（浅 `#F1F1F1` / 深 `#232323` 96% 不透明 + primary 10–12% 发丝边 + black 14% 阴影），选中胶囊为 accent 14%（macOS 实测算出的 `#CFE0F3` / `#1E2F42` 一致），内胶囊 40dp/外 48dp 且圆角为完全胶囊；全局 `.material` 胶囊（`glassPill`）改平铺白 `#1E1F21` 86% + 9%/12% 发丝边，popover/菜单/颜色选择器/详情页/周次抽屉等 12 处 `glassSheenBrush` 叠层全部移除。
- **日程页按 macOS 重排**：顶栏统一为 `日期 → 上一周/第N周/下一周 → 弹性空白 → 回到今日 → 七日条 → 新建`（横屏与 ≥720dp 竖屏单行，窄窗两行）；`supportsWideTwoPane`（有效宽 ≥760dp 且高 ≥480dp）让 Y900 竖屏（853×1280dp）也采用 macOS 课程/待办双栏（667dp 自由窗口仍单栏）；空态文案改“当前学期暂无待办任务”。截图 `docs/showcase/android-build101/`。
- **壁纸/主题明暗组合统一**：`isWallpaperDark` 改为整图采样并计入主题 scrim；WakeUpHeader/Agenda/Study 页头文字用显式白/`#1D1D1F`（不再取主题 palette），胶囊/分段控件 chrome 跟随壁纸亮度；系统栏图标：悬浮胶囊模式跟随壁纸，紧凑 Material 底栏跟随主题（避免白图标白底/深图标深底）。
- **状态/性能/耗电/安全加固（第二组双代理 20 项审计）**：
  - Manifest `configChanges` 追加 `fontScale|locale|layoutDirection`（Compose 1.7 `AndroidComposeView.onConfigurationChanged` 更新 Density/配置，无需重建 Activity 丢弹窗）；不再单独保存无草稿的课程弹窗标志；`SaveableStateHolder` 保留各 Tab 的筛选/滚动；Study/Agenda 任务行加稳定 key 与 remembered filter；`FocusTopBar` 改为 Shell 内容流顶部条，不再覆盖/拦截课表/日程页头。
  - 学习统计热力图/趋势/环形/连续天数改用 `Calendar.add(DAY_OF_YEAR)` 与 `LocalDate` 日差，移除固定 86,400,000ms 跨 DST 错位；`parseFocusRecordDate` 昨天/明天判断同样民用日历化。
  - JSON 文件导入取消 200 万字符误拦：上限 16M 字符与 16MB 文件一致，>40 万字符不进入 `BasicTextField`（显示摘要），解析在 `Dispatchers.Default`，课程/学期/节次落盘在 IO 协程并 `reloadAllAsync`。
  - 自动化 `AndroidAutomationStore` 与 `CourseDataManager` 共用监视器，基于调用开始快照检测并发 UI 写入并返回可重试冲突；Glance 四个 Receiver 用 `goAsync()` 等待合并刷新队列完成（冷启动不被系统提前杀），时钟广播也走同一队列；`WidgetDataManager.saveAndUpdate` 不再递归触发刷新，去掉课程变更重复的 ViewModel 直发刷新/提醒（由 Application prefs 500ms 防抖统一协调）。
  - `ChatGPTService` 仅在整轮轮询+命令+响应全部成功后清零失败退避，对快速 204/空响应加 1s 让步，`onDestroy` 不再覆盖启动失败状态；Keystore 读取/保存失败全部 fail-closed 并支持加密存储损坏重建，同步凭据内存镜像避免设置页“保存/重载”竞态与分类切换丢草稿，ChatGPT Tunnel/Key 草稿跨分类保留（仅内存，不写 Bundle）；新增 `data_extraction_rules.xml` / `backup_rules.xml` 排除加密同步与 ChatGPT 凭据。
- **验证**：app **238** + adapter **2**（240 项）JUnit 全部通过；`:app:assembleRelease` 成功（versionCode 101 / versionName 1.2.0，R8，3,813,125 字节）；Y900 `HA2KJP88` 安装 build 101 真机验证：横屏主课表/日程（单行顶栏 + 双栏）/学习，FocusTopBar 在流顶部不遮挡页头，806×813dp 自由窗口竖屏日程为双栏单行顶栏且底部胶囊无白条/重影，无 FATAL/ANR；截图归档 `docs/showcase/android-build101/`；`dist/ClassFlow-Android-1.2.0-build101-preview.apk`（SHA-256 `66f2a9d33a99b25386e3a7c91432ee91727184b28099ea6059dc0005830ec294`）与 `.sha256`、`dist/SHA256SUMS.txt` 已更新；未 commit/push/发布。
- **保留限制**：`[UNVERIFIED]` 真实 BYOC 同步往返/系统日历写入/ChatGPT 隧道云端/锁屏 Doze/系统字体缩放与系统语言切换/真机物理旋转（仍以自由窗口验证竖屏宽度）/软键盘/手机端小组件；任务列表的完整 `LazyColumn` 虚拟化（目前 keyed rows + LazyColumn 外层/双栏）与编辑表单草稿的进程级持久化（仅原地配置变更不丢，进程被杀仍重置）仍待后续；部分 <48dp 紧凑控件（课程详情 28dp 操作条等）保留 macOS 视觉尺寸，触控热区扩展待做。

## 第六轮工程收尾：表单跨进程恢复、完整 LazyColumn 与 48dp 热区（build 102，2026-12-22）

- **编辑表单跨进程恢复**：新增 `ui/state/DraftSavers.kt`（`CourseDraftSaver`、`CalendarEventDraftSaver`、`StudyTaskDraftSaver`、`TimelineItemDraftSaver`）与 `ScheduleDraftListSaver`；`MainScreenHost` 的课程编辑/日程待办编辑/新建课程弹窗开关、槽位、编辑对象与临时调课 occurrence 均改为 `rememberSaveable`；`ScheduleAddDialog`、`CourseAddDialog`、`CourseEditDialog` 的全部文本/日期/时间/重复频率/自定义周次/提醒/颜色/课程/任务字段与作息草稿行改为可保存状态，进程被杀后重开同一编辑表单并保留输入。
- **完整 LazyColumn 虚拟化且保持 macOS 卡片视觉**：新增 `SectionCardSegment` draw-behind 分段卡片（首项圆角、末项圆角、侧边发丝线连续）；Study 页面外层改 `LazyColumn`，拆出 `FocusTaskListHeader` 与 `StudyTaskRowItem` 按任务逐项虚拟化；Agenda 的课程/待办两栏及单栏也按 `DayCourseHeader`/`DayTasksHeader` + 课程/任务行逐项发射，任务多时不再一次性组合全部行。空态仍使用原整卡组件；课程/待办卡片无接缝，与 macOS 外观一致。
- **紧凑控件 48dp 触控热区**：课程详情“开启课程专注”与底部操作条（删除/调课/停课/编辑/恢复）保持 28–30dp 视觉但热区 48dp；学习任务勾选/开始/删除与任务筛选分段、日程顶栏周箭头/周胶囊/回到今日/新建、待办勾选与任务筛选分段均扩为 48dp 命中区，视觉尺寸保持 macOS 参考大小。
- **验证/产物**：app **238** + adapter **2**（240 项）JUnit 全部通过；`:app:assembleRelease` 成功（versionCode 102 / versionName 1.2.0，R8，3,829,509 字节）；Y900 `HA2KJP88` 安装 build 102：横屏主课表/日程（双栏 + 逐行 LazyColumn 卡片无缝）/学习（筛选分段 48dp 热区 + 空态卡）/课程详情（28dp 视觉按钮 48dp 热区）核对正常、无 FATAL/ANR；截图 `docs/showcase/android-build102/`；`dist/ClassFlow-Android-1.2.0-build102-preview.apk`（SHA-256 `e13ad6b945f40d35905af8911fc9f9eb30b1793171c917556375b8f2e09267d4`）及 `.sha256`、`dist/SHA256SUMS.txt`（补充 CachyOS 134–136 + Android 92–102）已更新。
- **限制**：`[UNVERIFIED]` 真实 BYOC 同步/系统日历/ChatGPT 隧道/锁屏 Doze/系统字体缩放与语言切换/真机物理旋转/软键盘/手机端小组件；应用内设置页（偏好设置/外观/小组件/同步）的输入草稿仍不跨进程保存（核心课程/日程/待办编辑表单已持久化）。

## 第七轮设置输入草稿跨进程持久化（build 103，2026-12-22）

- **统一 flush**：`ClassFlowViewModel.flushSettings()` 取消 250ms 设置防抖、立即保存 `AppSettings`、刷新小组件，并同步刷出 `SettingsManager` 同步凭据内存草稿与 `ChatGPTConnection` 加密草稿；`MainActivity.onStop()` 在进程进入后台前调用它，`onCleared()` 同样收口。偏好设置（通用/日历/通知等即时写 prefs）、课表外观、小组件设置的输入值均由此在进程被杀前落盘，恢复后从最新设置重建。
- **同步设置页**：`SyncSettingsView` 每次编辑即时更新 `SettingsManager` 内存镜像并防抖写 `EncryptedSharedPreferences`；`onStop` 的 `flushCachedSyncCredentials` 保证后台挂起前写入加密存储。重新打开页面或进程重建后直接读取最新草稿。
- **ChatGPT 设置页**：新增 `ChatGPTConnection` 加密草稿（`connection_draft_json`）：Tunnel ID/运行密钥编辑即时缓存并在 350ms 后加密落盘，`onStop` 强制刷新；重新打开/进程重建后优先回填未保存草稿，已保存密钥标记仍取自真实连接；保存配置/移除密钥后清理草稿。
- **时间表编辑（设置时间表）**：`TimetableProfilesDialog` 的编辑目标改用 `TimetableProfileDraftSaver`，`TimetableProfileEditDialog` 的名称、固定时长、单节分钟数与全部 `ProfileSectionDraft` 行改用 `rememberSaveable` + `ProfileSectionDraftListSaver`，进程重建后继续编辑。
- **验证/产物**：app **238** + adapter **2**（240 项）JUnit 通过；`:app:assembleRelease` 成功（versionCode 103 / 1.2.0，R8，3,829,509 字节）；Y900 `HA2KJP88` 安装 build 103 启动与页面切换冒烟无 FATAL/ANR；`dist/ClassFlow-Android-1.2.0-build103-preview.apk`（SHA-256 `1c4f1f6ab5f25dedab119d8db518e50728a327a3ab7c0db21da75c926a8dec22`）及 `.sha256`，`dist/SHA256SUMS.txt` 已追加；已推送并更新 Release（详见 `docs/PROJECT_HANDOVER.md`）。
- **保留边界**：快捷六宫格内的 WebDAV/S3 临时配置弹窗与偏好设置内未点“保存”的其他瞬时校验文本仍不跨进程保留；`[UNVERIFIED]` 真实 BYOC/系统日历/ChatGPT 隧道/Doze/字体缩放/旋转/软键盘/手机端小组件。

## 第八轮 手机端统一悬浮胶囊与紧凑布局修复（build 104，2026-12-22）

- **确认方向**：用户确认手机端统一使用悬浮胶囊、课表默认仍保持周视图、编辑类界面继续使用居中弹窗；允许覆盖安装红米 K90 至尊版做真机验收。
- **导航统一**：`AdaptiveLayout.usesFloatingCapsule` 固定为 `true`，`AdaptiveAppShell` 移除 Compact Material `NavigationBar` 分支，手机/平板/桌面宽度全部复用同一悬浮胶囊（浅 `#F1F1F1`/深 `#232323` + 发丝边 + accent 选中胶囊，外 48dp）；内容安全区改用 `WindowInsets.systemBars.union(displayCutout)`，横屏挖孔与系统栏均可避让；系统栏图标跟随壁纸亮度。
- **日程页手机紧凑布局**：16dp 页边距，Compact 顶栏拆为三行（日期/回到今日/新建、周切换、整宽 7 日条）；短横屏/大字体窗口使用两行（日期行 + 周切换与七日条同行）；七日条高度 52dp、单格 48dp 触控高度、字号 11/10sp；宽屏 ≥800dp 容器使用 352dp 七日条；周次弹窗宽度扩展至 320dp 并改用 48dp 周格；空态/课程头部“全周课表”与新建操作补齐 48dp 热区；日程待办标签横向滚动、标题 Compact 允许两行。
- **学习页手机修复**：16dp 页边距、子页签整宽 48dp 触控层；Compact 待办行改为上下两层（标题 2 行 + 可横滑标签；时长胶囊/开始/删除在底行 48dp 热区），彻底解除标题被固定控件挤没的问题；卡片内边距 14dp、新建按钮 48dp 热区、筛选分段 144dp；专注模式/目标/时长预设/自定义时长/结算/跳过休息/重置/目标选择行补齐 48dp 热区；最近专注记录在手机端改为标题+清空操作（48dp 热区）+计数副行，记录行时间 12sp。
- **课表页顶栏触控**：周/日切换 104×48dp（视觉内胶囊 46×34）、添加/导入/导出/更多按钮 48dp、周步进 48dp；回到本周胶囊移至标题行右侧，Compact/Medium 第二行仅保留工具按钮；周次抽屉快捷周格 48dp、“回到本周”48dp；课表日期头/左侧轴高 48dp。默认显示模式保持周视图。
- **设置与居中编辑弹窗**：偏好设置分类标签 48dp 高，开关行/快捷链接/菜单行 48dp，紧凑按钮与主按钮 48dp 触控（内部视觉 32–34dp），分段控件 48dp，表单输入框 48dp；“课表外观/时间表配置”分段、按钮与编辑/删除圆钮补齐 48dp；日程编辑器复选框/输入控件/分段/星期开关按手机放大到 48dp；`ScheduleAddDialog`、`CourseAddDialog`、`CourseEditDialog` 保持居中 `Dialog`，外层改为 `BoxWithConstraints` + `imePadding/navigationBarsPadding/statusBarsPadding`，按可用高度收缩，修复键盘弹出时固定高度被吃掉与横屏状态栏重叠。
- **验证/产物**：240 项 JUnit（app 238 + adapter 2）通过；`:app:assembleRelease` 成功（versionCode 104 / versionName 1.2.0，R8，3,813,125 字节）；`dist/ClassFlow-Android-1.2.0-build104-preview.apk`（SHA-256 `0103c1229e45c5075b07db8622cc6f6c05b4930fe7f8e9c80782b57a4a2c3b00`）及 `.sha256`，`dist/SHA256SUMS.txt` 已追加，保留旧产物。验证期间红米 K90 至尊版（`M332BF` / `96f15296`）从 USB 断开且 `adb devices` 为空，覆盖安装未执行（手机仍为旧 build 25），手机端视觉效果与触控/键盘/横屏真机表现全部标 **`[UNVERIFIED]`**，待重新连接后执行 `adb install -r` 与逐页验收。

## 第九轮 弹窗样式统一、手机端信息降噪与周次弹窗对齐（build 105，2026-12-22）

- **范围说明**：按用户要求本轮统一 Android 与 CachyOS 的弹窗/选择器样式；macOS 端未做改动（无 Mac 真机验证条件），后续提交 GitHub 时需注明此边界。
- **统一弹窗基础组件（新增 `ui/components/ClassFlowDialogChrome.kt`）**：
  - `ClassFlowDialogSurface` / `ClassFlowDialogFrame`：全部弹窗统一 14dp 圆角、`palette.windowBg` 背景、0.6dp 发丝描边、16dp 阴影；手机统一左右 8dp 边距全宽填充（约 378dp）、上下 16dp，高度上限按屏高自适应（默认 660dp）。偏好设置、时间表、课表外观、事项管理、小组件、课程/日程/待办编辑器、片段/表单、导入预览、粘贴 JSON、忽略重复确认、颜色/删除/清空确认、通知提示音选择器全部迁入该框架。
  - `ClassFlowDialogHeader`：48dp 高、透明背景（彻底移除手机与平板弹窗的白色顶部条，统一为偏好设置风格）、16sp 粗体标题 + 11sp 副标题、右侧操作区、0.5dp 分隔线；`ClassFlowEditorHeader`：48dp 高、取消（左）/ 居中标题（支持副标题或调度模式分段）/ 主色胶囊保存（右）+ 分隔线。
  - `ClassFlowPillButton`：Primary / Tinted / Plain / Danger 统一胶囊按钮，手机 44dp 触控高度；`ClassFlowConfirmDialog`、`ClassFlowChoiceDialog`（循环删除范围）、`ClassFlowFormDialog` 替换所有 Material `AlertDialog`（设置页/学习页/课程详情/导入导出/同步页/日历页/实事项管理等）；新增 `ClassFlowDropdownMenu` 统一所有下拉菜单为毛玻璃弹层背景 + 12dp 圆角 + 发丝描边。
  - 手机课程详情由 `ModalBottomSheet` 改为居中标准弹窗（相同头部与圆角）；删除未被引用的旧 `AppearanceSettingsDialog`。
- **手机端移除巨幕周表 (XL)**：小组件设置页在手机端只保留 下节 (S) / 今日 (M) / 周课表 (L) 预览选项，隐藏 XL 设置卡与 XL 引导文案，并强制 `previewTab` 不进入 XL；平板端继续保留 XL。因 Android Lint 禁止 Manifest 资源随 `sw600dp` 变化，改为 `ClassFlowApplication` 启动时按 `smallestScreenWidthDp < 600` 通过 `PackageManager.setComponentEnabledSetting` 关闭 `ExtraLargeWeekTimetableWidgetReceiver`，平板保持启用（公开 API，不伪造能力）。
- **周次选择弹窗对齐**：课程顶栏周次抽屉与日程日期弹窗统一为手机 280dp 宽（`min(280, screenWidth-24)`）、外层 6dp 内边距 + 12dp 卡片内边距 + 36dp 周格；课程抽屉 `marginDp` 20→12、间距 8dp，实测两者文本左缘均为原始 `x=98`（约 12dp 左对齐）。
- **手机“日程”页降噪**：`NoUpcomingHeroCard` 手机端改为 1 行紧凑状态条（图标 + 状态 + “添加安排”，去掉大号空态卡片）；页边距内卡片内边距 14→12dp、区块间距 20→10dp、底部滚动留白 88→98dp；课程/待办行改为单层卡片 + 细分隔线（去掉嵌套卡片与边框），标签简化为：课程蓝色浅胶囊、优先级小圆点+彩色文字、截止时间图标+纯文字（去灰底胶囊）；课程/待办行内边距与元数据间距收紧；分隔卡片头部链接触控高度手机 36dp。
- **手机“学习”页降噪**：专注卡片收紧（内边距 14dp、间距 10dp、手机隐藏标语与空闲重复提示胶囊、时钟环 196→144dp、字号 42→32sp、开始按钮收紧）；任务区采用单层分隔卡片（去掉行内嵌套卡片），任务标题/备注/操作行收紧；标签与日程页一致（优先级圆点、截止日期纯文字并手机省略年份、类型文字无胶囊）；开始按钮视觉 32dp（40dp 热区）、删除按钮 40dp、筛选分段 132dp、任务卡间距收紧。
- **验证/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` 通过（app **238** + adapter **2** = 240 项，0 失败）；`:app:assembleRelease` 成功（versionCode 105 / versionName 1.2.0，R8 + LintVital，3,747,813 字节）；`dist/ClassFlow-Android-1.2.0-build105-preview.apk`（SHA-256 `510fbb8e9bab589f1c8eb4cc9ffcb71b17f02467759c1ade37c59772db35796e`）及 `.sha256`，`dist/SHA256SUMS.txt` 已追加，保留旧产物。
  - 真机验证（红米 K90 至尊版 `M332BF` / `96f15296`）：通过隔离预览包 `org.classflow.preview`（debug build 104 临时 `.preview` 后缀，含本轮全部 UI 改动）用系统安装器安装并逐页截图：设置时间表、桌面与通知中心小组件（仅三项预览）、新建日程、偏好设置、课程周次弹窗、日程周次弹窗、日程页、学习页。手机端软件包更新需再次指纹确认，旧 `org.classflow` build 25 数据保持未动。
- **限制/未验证**：最终 build 105 release APK 为 `org.classflow`，因旧安装包签名不一致未覆盖安装；手机桌面小组件选择器中 XL 入口已关闭的运行期状态 `[UNVERIFIED]`；课表外观/事项管理/课程编辑/导入导出/确认弹窗等其余弹窗虽共用同一框架并通过编译，但未逐屏截图 `[UNVERIFIED]`；横屏物理旋转/分屏/大字体/IME/深色全量复验仍 `[UNVERIFIED]`；本轮未 commit/push/发布。

## 第十轮手机端上课时间显示、日视图今日高亮与云同步模块合并（build 106，2026-12-22）

- **手机卡片上课时间**：`TimetableScreen.kt` 的 `CourseCard` 不再用 `!compactPhone` 屏蔽 `showTimeInCard`；手机紧凑卡片在 `cardHeight >= 48dp`（日历事件 `>= 44dp`）时显示开始时间（避免 45dp 窄列中完整时间段被截断成省略号），并限制开启时间后的标题行数；平板/宽屏维持完整 `start-end` 起止时间与原阈值。
- **日视图今日高亮**：`TimetableCanvas` 识别单日视图（`visibleDaysOverride` 单日），不再对今日槽位绘制周视图的透明 `todaySlotTint`；周视图今日列浅色提示保持。
- **云同步设置合并**：`SyncSettingsPage.kt` 将“云同步服务 (BYOC) / WebDriver 与 S3 配置 / 访问密钥 / 连接测试 / 云同步凭据”合并为单一“云同步服务 (BYOC)”卡片：同步驱动、动态服务商字段（WebDAV 或 S3）、`保存配置` 与 `测试云端连接` 按钮、保存/测试结果状态均在同一卡片内；`自动同步` 与 `多端同步` 仍独立。
- **真机验证**：红米 K90 至尊版（`M332BF` / `96f15296`）`org.classflow.preview` build 106 覆盖安装保留真实云端数据；截图核对周视图卡片显示 `08:00 / 09:00 / 10:15` 等开始时间、日视图无今日列透明底纹、偏好设置云同步页为单卡片合并布局。旧 `org.classflow` build 25 未动。
- **产物**：`dist/ClassFlow-Android-1.2.0-build106-preview.apk`（versionCode 106 / 1.2.0，3,731,429 字节，SHA-256 `519a3c120e026a913a244b44a769b56e92d07532d4660ce8093a2997b72a5324`）及 `.sha256`、`dist/SHA256SUMS.txt` 已更新。未 commit/push/发布。

## 第十一轮手机横屏课表顶栏对齐平板（build 107，2026-12-22）

- **问题**：红米 K90 至尊版横屏窗口约 853dp 宽、394dp 高，Material WindowWidthSizeClass 为 Expanded 但被短期高度保护逻辑降为 Medium；`WakeUpHeaderView` 依据 `layout.isMedium` 进入 `stackedHeader` 两行布局，同时因 `!phone && layout.isMedium` 显示 `< 本周 >` 内联步进器，而 `headerControls` 内部又因 `layout.isCompact` 误用紧凑图标尺寸，与平板单行顶栏不一致。
- **修复**：`WakeUpHeaderView` 使用实际 `screenWidthDp >= 840` 判定宽顶栏：横屏手机采用与平板相同的单行结构（标题/日期/学期在左，周/日切换与图标在右）；`stackedHeader` 与内联周步进器都增加 `!wideHeaderLayout` 条件；`headerControls` 的紧凑控件尺寸改为跟随 `phoneCompact`，宽顶栏统一使用平板尺寸（104dp 切换、48dp 触控与 48dp 步进/图标）。
- **真机验证**：通过 `cmd window user-rotation lock 1` 临时旋转手机至 2772×1280 横屏，`org.classflow.preview` build 107 截图确认顶栏为单行平板样式、移除 `< 本周 >` 两行堆叠；随后已恢复自动旋转与竖屏设置（`accelerometer_rotation=1/user_rotation=0/ROTATION_0`）。
- **产物**：`dist/ClassFlow-Android-1.2.0-build107-preview.apk`（versionCode 107 / 1.2.0，3,731,429 字节，SHA-256 `0f2c49b112fb9b6e8ffafd9ac5e7341eb8002f257c9816c4d3b68a46f43de8ad`）及 `.sha256`、`dist/SHA256SUMS.txt` 已更新。未 commit/push/发布。

## 第十二轮手机日视图字号、平板周/日切换与审计修复（build 108，2026-12-23）

- **手机日视图字号**：`CourseCard` 新增 `isSingleDayView`，日视图不再套用竖屏周视图 `compactPhone` 的 10.5sp 字号上限，直接使用 `cardFontSize`（最高 18sp）；60/75dp 以下卡片按高度限制标题行数，日视图卡片时间恢复显示完整起止时间，周视图仍保留紧凑开始时间。手机端真机截图复验待重新连接后执行 `[UNVERIFIED]`。
- **平板周/日分段切换**：`WeekDayViewSwitch` 改为 macOS/CachyOS 风格：48dp 触控热区内的 92×32dp 轨道（手机 68×28dp），40×24dp 白色选中胶囊（手机 30×22dp）、8dp 外圆角/6dp 内圆角与 0.5dp 描边；已在 Y900 11 平板 build 108 截图核对。
- **审计修复**：
  - `MainActivity.onStart/onStop` 直接同步 `ClassFlowViewModel.setAppForeground`，`MainScreenHost` 自动同步循环延迟后检查前台状态，避免退后台后专注 ticker/自动同步继续跑。
  - `updateFocusTimer` 按字段差异写 `SavedStateHandle`，运行中秒数/正计时每 15 秒或状态切换才落盘，减少每秒 8 次 Bundle 写。
  - 编辑日程清空排除日期并轮换 UUID 时，将关联 `ScheduleException` 的 `scheduleId` 迁移到新 ID 并清理新 ID 墓碑。
  - `SyncSettingsPage` 草稿变更统一清除旧测试结果/已保存提示；手机端“多端同步”改为上下两行避免状态文本压缩。
  - `ClassFlowPillButton` 禁用态前景色提高对比度；确认/选项弹窗正文与选项加入权重+滚动，横屏小高度不再裁切。
  - CachyOS `SettingsSyncTab` 将 `syncActionRow` 恢复为始终可见（云同步驱动切“关闭”后仍可保存）；`toggleTaskCompleted` 生成周期后继前按 ID 去重；主窗口/托盘伴随弹窗显示时主动 `refreshLiveSnapshots()`。
- **验证/产物**：Android `:app:assembleRelease` 成功（versionCode 108，`dist/ClassFlow-Android-1.2.0-build108-preview.apk` 3,731,429 字节，SHA-256 `1fab36f2fd13361278a8cee88f17df01298d18ab54ebffdaf37a60fcfce3ee5b`），已安装到 Y900 11（`TB711FU`/`HA2KJP88`）并截图确认切换控件；平板端“日视图字号已可调”逻辑与完整截图按手机端待验 `[UNVERIFIED]`。CachyOS 相关 ctest（周期任务/设置 QML 加载）2/2 通过；`dist/classflow-1.2.0-142-x86_64.pkg.tar.zst`（SHA-256 `3d7b9ca61ec56f07caacd5c4b063953e91c6407110ef8522da360a341b71dfa1`）打包校验并安装为 `classflow 1.2.0-142`。未 commit/push/发布。

## 第十三轮 手机→小米手环真实课表推送（Android build 111，2026-12-23）

- **手环端互联**：`apps/band-xiaomi` 改为标准 Vela `src/` 工程（`aiot-toolkit 2.0.5`），新增 `@system.interconnect` 握手（`__hs__`/`app_ready`/`device_info`/心跳）、chunk 收包、`band_schedule` 接收、`classflow_schedule_v1` 本地持久化与 `band_schedule_ack` 回执；默认内嵌课表快照仍保留，手机推送后实时覆盖。新增 `scripts/generate_band_schedule.py` 从 ClassFlow 数据库生成快照模块（仓库默认留空，不提交个人课表）。
- **Android 端推送**：`BandSyncManager.serializeScheduleData` 序列化学期/节次/课程周次矩阵/重复日程；新增 `BandWearableBridge.kt`，通过 `xms-wearable-lib_1.4_release.aar` 走官方小米 Wearable SDK（`NodeApi`/`AuthApi`/`MessageApi`）完成权限检查与 `DEVICE_MANAGER` 授权、监听注册、拉起 `/pages/index`、握手、分片发送 `band_schedule` 和回执超时处理。权限入口：偏好设置 → 通用 → 小米手环 → 推送课表到手环（自动请求蓝牙权限）。
- **关键约束**：互联要求手环 RPK 与手机 APK **同包名且同签名证书**。本机调试预览使用 `org.classflow.preview` + `~/.android/debug.keystore` 同证书签名 RPK；正式源码 `src/manifest.json` 保持 `org.classflow`。安装完成后需退出 AstroBox 释放蓝牙，让小米运动健康（`com.mi.health`）保持手环连接。
- **真机验证**：红米 K90 至尊版（`M332BF`）已安装 AstroBox 2.2.6 并连接小米手环 10 NFC；通过 AstroBox 安装 `org.classflow.preview` 1.1.2 RPK（进度 0→100%）。手机端点击推送在 Mi Fitness 已连接时显示「已推送到手环（第17周）」并收到手环 `band_schedule_ack` 回执（端到端链路 `[VERIFIED]`）；手环界面视觉效果由用户查看，本轮未截图 `[UNVERIFIED]`。
- **产物**：`dist/ClassFlow-Android-1.2.0-build111-preview.apk`（SHA-256 `f3fd0721b24838c4842c8a42bec4582b07889f5599fdcc851c236d1910ffee49`）；本地手环预览包 `/home/findxin/下载/ClassFlow-Preview-Band-1.1.2.rpk`。新增 `apps/android/app/libs/xms-wearable-lib_1.4_release.aar`（102,453 字节，来源 public `Music-for-Miband` repo）供本机编译。未 commit/push/发布。

## 第十四轮 手环异常/自动推送/震动提醒与右滑卡片（2026-12-23）

- **异常同步**：`BandSyncManager.serializeScheduleData` 增加课程/日程 ID 与 `exceptions`（`cancel`/`reschedule`/`room_change`/`makeup`、原日期、目标日期/节次/教室、原因）；手环 `index.ux` 按优先级解析异常：停课/调课跳过原实例，换教室覆盖地点，调课/补课在目标日期生成新实例并标记 `调课 ·`/`补课 ·`；日程支持单次取消与换教室。
- **自动推送**：`MainScreenHost` 以课程/日程/异常/学期/节次列表签名做 `LaunchedEffect`，权限已授予且数据变化时防抖 1.5s 自动推送；失败显示“自动推送失败…”不弹提示，手动按钮行为保留；推送数据包含异常。
- **手环震动提醒**：manifest 增加 `system.vibrator`/`system.prompt`；手环每 30 秒检查当天投影项，开课前 10 分钟与开始时刻触发 3 次短震 + 8 秒顶部横幅（当前仅快应用前台运行有效）。
- **右滑卡片/小部件 `[BLOCKED]`**：1.1.8 保留 `widgets/schedule/schedule.ux` 与 `router.widgets` 注册；1.1.9 按 Vela 轻卡规范补充 `type: "lite"`、`minCardPlatformVersion`、`sizes`、`deviceTypeList`、`targetManufacturers` 并修复动态 class 与轻卡 JS 打包；1.1.10 同时注册旧式 JS 卡片、带尺寸字段 JS 卡片与轻卡三种声明；用户在小米手环 10「小部件」列表中均未找到任意条目，判定该入口不接受第三方侧载快应用卡片，需小米平台支持/白名单。仓库回退到 1.1.11 单条标准 `router.widgets` 声明并保留源码。
- **构建与真机**：手环 1.1.8–1.1.11 经 AstroBox 逐个安装成功（进度 0→100%），Android 112 调试预览包安装通过，手动与自动推送均显示「已推送到手环（第17周）」并收到手环回执 `[VERIFIED]`；手环异常投影/震动提醒实际触发仍 `[UNVERIFIED]`。最终手环 1.1.11（versionCode 13，正式包名 `org.classflow`，空课表快照）产物为 `dist/ClassFlow-1.1.11-xiaomi-band.rpk` 与源码 `dist/ClassFlow-1.1.11-xiaomi-band.zip`；Android 产物 `dist/ClassFlow-Android-1.2.0-build112-preview.apk`（app 238 + adapter 2 = 240 项单测通过，`:app:assembleRelease` 成功）。


## 第十五轮 学习专注目标支持自定义输入与菜单行高对齐（Android build 114 / CachyOS build 144–145，macOS 暂不改动）

- **Android**：`StudyScreen` 目标选择下拉增加「自定义目标…」入口（与「自由专注」同高，移除多余 48dp 最小高度），点击打开 `ClassFlowFormDialog` 输入框（自动聚焦、回车提交）；确认后按标题复用当前学期未完成待办，否则创建 `StudyTask`（`estimatedPomodoros=2`，绑定当前学期）并设为当前目标，番茄钟与正向计时通用。抽离 `resolveCustomFocusTarget()` 纯函数并补 `FocusTimerStateTest.customFocusTargetReusesUnfinishedAndCreatesNewTask`。
- **CachyOS**：`AppState.setFocusTargetTitle()` 与 `StudyFocusView` 自定义目标弹窗/菜单项对齐相同行为；`ValueField` 增加回车信号与聚焦方法；弹窗内容列宽度修正为 `parent.width - 40`，避免输入框与说明文字超出窗口。
- **验证/产物**：Android 单测 app 239 + hyperos-adapter 2（共 241 项）通过；`:app:assembleRelease` 成功（versionCode 114）。CachyOS 相关 GUI 测试 5/5 通过、`qmllint` 通过；产物 `dist/ClassFlow-Android-1.2.0-build114-preview.apk`（SHA-256 `23d3cc3b20d898cb5d8562ae2ccf1190b7170b7f3b29d57bbc983ed35e852fa8`）、`dist/classflow-1.2.0-144-x86_64.pkg.tar.zst`（SHA-256 `25d51ece0febdd2209f6887cfd0d187ddffcab9f2f9cd05ffc1573082f8a46ca`）与 `dist/classflow-1.2.0-145-x86_64.pkg.tar.zst`（SHA-256 `df80b3a0a3714f62aac248219b8265007f54be3922020d9de78def30d3a0b91b`）。macOS 端未改动；未 commit/push/发布。
