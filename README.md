# ClassFlow

> **Native First, Local First, Bring Your Own Cloud.**  
> 一款专为 **macOS、Android 与 CachyOS / Arch Linux** 打造的高颜值、本地离线优先、原生跨平台课程表与时间规划应用，内置 **AI 管理接口（30 项 MCP 工具，支持 ChatGPT、Codex、Claude 与 Google Antigravity）**、Waybar 状态集成与小米手环腕上快应用。

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)
[![macOS 15.8+](https://img.shields.io/badge/macOS-15.8%2B%20%28Apple%20Silicon%29-black?logo=apple)](#target-platforms)
[![CachyOS / Arch Linux](https://img.shields.io/badge/Linux-CachyOS%20%2F%20Arch%20%28Qt6%20%2B%20Kirigami%206%29-1793D1?logo=archlinux)](#cachyos--arch-linux-客户端构建与打包)
[![Android API 26+](https://img.shields.io/badge/Android-API%2026%2B%20%2F%20HyperOS-green?logo=android)](#target-platforms)
[![MCP Server: 30 Tools](https://img.shields.io/badge/MCP%20Server-30%20Tools%20Ready-purple?logo=openai)](#chatgpt--ai-全功能接管套件)
[![Release: v2.0.1](https://img.shields.io/badge/Release-v2.0.1-orange)](https://github.com/find-xin/ClassFlow/releases/tag/v2.0.1)

---

## 📖 目录

- [1. 核心设计理念](#1-核心设计理念)
- [2. 当前项目状态与验证矩阵](#2-当前项目状态与验证矩阵)
- [3. 平台与架构概览](#3-平台与架构概览)
- [4. 核心功能亮点](#4-核心功能亮点)
  - [🍏 原生 macOS 客户端](#-原生-macos-客户端)
  - [🤖 原生 Android 客户端](#-原生-android-客户端)
  - [🧠 ChatGPT / AI 全功能接管套件](#-chatgpt--ai-全功能接管套件)
  - [☁️ 自建云同步 (BYOC) 与离线优先](#️-自建云同步-byoc-与离线优先)
  - [⌚️ 小米手环 9 / 10 腕上快应用](#️-小米手环-9--10-腕上快应用)
- [5. 下载与安装](#5-下载与安装)
- [6. 快速开始与编译构建](#6-快速开始与编译构建)
- [7. 项目文档导航](#7-项目文档导航)
- [8. 开源协议](#8-开源协议)

---

## 1. 核心设计理念

1. **Native First（原生优先）**：
   - macOS 采用 Swift 6 + SwiftUI + AppKit 深度融合构建；
   - Android 采用 Kotlin + Jetpack Compose + Room 原生构建；
   - 主要界面使用平台原生组件。
2. **Local First & Offline First（本地离线优先）**：
   - macOS 采用 LocalDatabase JSON 原子持久化；Android 已有 Room 架构，主要界面业务仍由 CourseDataManager 等 JSON 路径持久化；
   - 断网离线完全可用，网络同步异步解耦，绝不阻塞用户主界面。
3. **Bring Your Own Cloud（BYOC 自建云）**：
   - 无官方中心化账号，无强制商业云绑定；
   - 支持主流对象存储（AWS S3、七牛云 Kodo）与标准 WebDAV（坚果云、自建 NAS、Nextcloud）跨端增量漫游。
4. **Clean Domain Separation（清晰领域模型分离）**：
   - 课程与周期排课模型（`Course` / `CourseSchedule`）与通用日历日程（`CalendarEvent`）严格分层解耦，运行时统一投影至 `TimelineItem`。
5. **Privacy & Security First（隐私安全第一）**：
   - 云存储密钥（AK/SK）与 AI 隧道凭证绝不以明文形式写入配置文件或日志；
   - 强制使用 macOS Keychain 与 Android KeyStore 进行硬件级安全保护。
6. **No Fake Implementations（真实规范，绝不伪造）**：
   - 严禁使用系统顶层悬浮窗伪造系统级灵动岛等未授权功能；未验证能力明确标记，保障系统稳定性与合规性。

---

## 2. 当前项目状态与验证矩阵

本项目遵循严格的自动化测试与平台规范验证（Status Tracking Tags）：

| 模块 / 特性 | 实现栈 | 测试覆盖 | 验证状态 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| **Core Engine** | Swift 6 Package | 119 单元测试通过 | `[VERIFIED]` | 覆盖冲突检测、周次计算、纯整数 `FastISODate` 投影（含历史跳过与早退）、ICS 编解码、ZIP 备份包、共享 `URLSession` S3/WebDAV 协议与指纹增量 3-way 合并 |
| **macOS Client** | SwiftUI + AppKit | 220 全量通过 | `[VERIFIED]` | macOS 15.8 Sequoia 原生运行（v2.0.1 build 66），完成多端审计安全/性能/内存/CPU/UI 修复、关于页移除 Build 号、Core 125 / macOS 220 全量测试通过，并同步更新 [48 屏完整 UI 展示图库](docs/showcase/macos/README.md) |
| **CachyOS / Arch Client** | C++20 + Qt 6 Quick / Kirigami 6 | GUI 78 + Headless 57 项 CTest + `.pkg.tar.zst` | `[VERIFIED]`（钥匙串与物理机通知待真机复核） | 本地 Build 143 已安装（1.2.0-143，详情确认弹窗与课程专注联动修复）；Build 130–143 已推送并更新 Release（小部件右键切换显示模式/时间轴，Smart XL 排版与圆角安全区）；详见 [macOS ↔ CachyOS 对照与同步清单](docs/CACHYOS_MACOS_PARITY.md#13-macos-build-2749-迭代变更总览与-cachyos-双端对齐清单) |
| **macOS Widget** | WidgetKit Extension | 已嵌入并本地签名 | `[VERIFIED]` | 独立 `.appex` 扩展，支持系统桌面与通知中心课表微件 |
| **MCP AI Server** | Model Context Protocol | 自动化测试通过 | `[VERIFIED]` | 30 个标准工具覆盖课程、日程、待办、番茄专注、云同步与学期切换 |
| **ChatGPT 安全隧道** | Swift Native Subprocess | 进程与钥匙串测试通过 | `[VERIFIED]` | 管理 `tunnel-client` 进程，同时检查本地健康与云端控制平面，密钥存入 Keychain |
| **Android Client** | Jetpack Compose + Material 3（JSON 本地存储；Room 脚手架保留） | app 239 + adapter 2 项测试及 R8 APK 构建（build 114） | `[VERIFIED]`（联想 Y900 11 横屏真机与 2×2/4×2/4×4 Glance 小组件真实桌面宿主，浅色与深色均已真机核对；自由窗口/窄窗/软键盘已真机复验，系统大字体/真实旋转竖屏/通知送达/手机小组件待验收） | build 47–58 按 48 张 macOS 参考图逐屏重做并多轮精修（自然行高、530×530 偏好设置、各弹窗精确参考尺寸、完整通知分区与真实开关、详情/编辑/作息/小组件/快捷菜单细修）：居中 530dp 偏好设置窗口与横向胶囊标签六分类、主课表 10/44/4/4 网格几何 + 当前时间线 + 并排重叠 lane + 事件卡/冲突徽章、日程与学习单列/并排结构、macOS 表单规格的课程/日程/专注待办/外观/方案/节次/学期/粘贴 JSON/小组件设置弹窗、快捷六宫格与详情贴卡、Glance 小组件与时间轴范围；build 54 将周次弹层/快捷六宫格/课程日程详情改为对照 macOS `.popover` 的锚定非模态浮层（点击外部或返回关闭、无暗幕，详情按卡片/行边界定位）；build 55–56 对照 macOS 源码与 48 张参考图继续逐屏精修：课程卡片边界锚定、日程顶栏周选择器锚定 Popover、日程待办两行结构与点击编辑/独立勾选、Hero 对比色与节段条件、学习页暂停/继续与 4 番茄长休息/跳过休息状态机、深色卡片中性底色与中性标签、目标/课程/偏好/云同步/关于/通知等设置页文案与控件、事项管理空态与删除确认、课程/日程/作息/节次/学期/导入弹窗尺寸与密度、Glance 排版等；build 57 继续按 macOS 全量对齐可点击入口与交互：导入菜单直开系统文件选择器、重叠课程卡片直接打开详情、＋ 菜单/空槽 Popover 文案图标对齐、颜色选择器改锚定 Popover（含表头颜色）、设置快捷定制先关闭偏好设置再打开外观/作息、事项管理添加课程/日程/待办分别进入对应模式且删除为单一确认、学习任务行点击编辑/勾选完成/专注按钮开始-暂停-继续切换与删除/清空确认、目标与模式在专注中禁用、事件详情不再显示节次/空地点等；build 58 对齐 macOS 材质与平板专注功能：Android 12+ 模态弹窗使用公开跨窗口模糊 API 实现毛玻璃背景（不可用自动降级），Popover 使用半透明 .ultraThinMaterial 风格填充/高光描边，底部悬浮胶囊与 material 胶囊按钮改为竖向玻璃渐变+白高光+发丝边；移除了平板学习页无意义的 macOS 桌面“悬浮计时”胶囊按钮（Android 无桌面悬浮窗，专注常驻通知仍由设置→通知真实控制）；课程三级调课与已停/调课状态、作息方案 BYOC snapshot 合并保留；build 59–60 统一新建待办：学习页“新建专注待办”（480×560）与日程/事项管理“添加待办/编辑待办/添加日程”（480×580）改为共用与 mac `ScheduleTaskFormView` 等价的完整表单（9 项重复含每两周、自定义星期/周次矩阵、从不/按日期/按次数终止与垂直步进器、预计专注时长 52×26 等宽输入 + 垂直上下 Stepper、mac 白底深勾复选框、提醒含提前 10 分钟与保留自定义值、非重复全天结束日期、通用任务默认截止当前时间/专注待办 +4 小时），并修复任务频次标签显示自定义日期/自定义周次/每两周；build 61 对照 mac 源码精修学习计时详情（formatCompactDuration/1–360 分钟/暂停当前任务主色“继续”/记录卡 HH:mm）与日程页（节次无空格且仅课程/节次模式日程显示、任务行移除频率标签/勾选圈居中/专注胶囊与长按菜单对齐 mac）；build 62 对齐跨端专注记录与偏好持久化：FocusRecord 补齐 taskId/focusMode/tag 并写入可被 macOS 解析的 `yyyy-MM-dd HH:mm` 时间，记录卡显示真实模式标签；专注模式与时长按 macOS `preferredFocusMode/preferredFocusMinutes` 持久化（1–360）并在重启后恢复；build 63–65 继续按 macOS 源码精修并补齐功能：统计页“共 N 个番茄钟”改用真实专注记录数、学科分布无课程名时按 mac `tag` 归类、热力图提示适配为点击查看；事项管理待办番茄数改用 mac 向上取整公式 `(target+24)/25`、截止标签冒号与课程单双周摘要对齐，并补齐日程/待办 Tab 截图；课程详情节次使用 mac `sectionRangeLabel(spaced:true)`、仅课程或 `timeMode=="sections"` 日程显示节次、元信息行间距/字号对齐；导入预览恢复 mac 480×480 与“合并导入 / 覆盖导入（高风险）”双策略（合并保留现有并合并排除日期；覆盖替换并写入 `semester/course/schedule/exception/calendarEvent` 墓碑，v1 保留原日历事件），新增 `ClassFlowImportPlanner` 4 项回归；build 66 Android 云同步凭据改存 Android Keystore / EncryptedSharedPreferences（`classflow_sync_prefs_secure`，自动迁移并删除旧明文 prefs）；已把本机 CachyOS 的 S3 云同步配置与 AK/SK 写入平板加密存储（保留 Android 独立 deviceId，不覆盖 CachyOS 设备序列状态）；build 67 修复课程卡全部显示“!”：冲突检测按 macOS 语义只作用于课程实例并按日期分组，定时日程不再参与/触发冲突标记；性能与耗电优化（1Hz 专注计时仅重组时钟叶子，任务/记录/统计不随秒数重组；未开启专注通知时不创建每秒通知更新；当前周投影复用；冲突检测 O(n²) 限定课程并按日期分组）；代码结构化拆分 `MainScreenHost`、`ImportExportDialogs`、`StudyStatistics`、`EntityManagerDialog`、`WidgetsAndAppearanceDialogs`、各设置分页与 `docs/ANDROID_CODE_STRUCTURE.md`；build 68 继续精修 UI 与优化：日程列表/今日 Hero 改用 macOS `AgendaTimelinePolicy` 按实际开始/结束时间排序并每分钟更新（优先进行中项，其次下一项，无则空态）；学习页再拆出 1Hz `FocusClockLeaf`（卡片其余控件、任务、记录、统计不随秒数重组）；自定义壁纸按最大 2048px 采样解码并复用两次流检查尺寸，降低大图内存峰值；移除 MainScreenHost 中重复的启动全量 JSON 写盘；build 69–84 对齐上游 macOS Build 60 Core 语义并继续按 macOS 小组件参考图精修：异常优先级与未知类型/MAKEUP（`TimelineProjection`/`CalendarEventProjection`）、ICS 解折叠/VALARM 隔离/UTC 与 TZID 时区转换/文本转义/按学期窗口 DST VTIMEZONE、同步合并后 manifest/修订序列推进与快照/修订/清单构造去重；小组件设置页实时预览改读真实课表（无数据才回退示例），更新选择器静态预览图；Glance 小组件按控件实际尺寸自适应字号（2×2 标题约 19sp、4×2 行标题/日期列放大），刷新调度覆盖三类小组件并统一边界+15 分钟回退与午夜跨周；周表 Smart XL 双栏改左栏日期+周次+今日计数单行头、状态胶囊、最多 4 条+后续提示，右栏仅课程比例时间轴（自动 08:00–20:00）+两小时刻度/整点网格线/当前红线，WCAG 前景色；build 84 对照 48 屏审计继续精修：弹层玻璃改为接近不透明避免底层文字透出；周/日课表今日列改为逐槽轻底并移除蓝色圆角描边、深色网格参考线降到 5%；学习页目标选择胶囊底与内边距、移除当前任务行多余高亮；偏好设置窗口固定 530×530、紧凑按钮 24dp、开关取消描边并缩小、浅色绿色对齐、输入值字号/行高对齐，通知页“通知横幅提醒”开关真正路由 HIGH/DEFAULT 渠道并新增“测试与队列”（待发送数量/最近提醒/测试通知 2 秒触发/刷新排期/取消全部），云同步新增“云同步凭据”保存卡与 WebDAV 默认目录尾斜杠，关于页一屏显示；课程表单字段去掉灰底、清除/下拉图标对齐并可隐藏普通输入清除叉、卡片间距 16 与纵向 20；课表管理列表白底斑马纹且页脚贴底；新建/编辑课表日期 yyyy/MM/dd 与竖向周数 Stepper；时间表编辑白底时间与单箭头下拉、标题旁编辑/删除按钮位置对齐；事项管理搜索框 30dp、待办行垂直居中、长描述/备注宽度放宽；粘贴 JSON 头部/底栏收紧；小组件新增周课表 (L) 与巨幕周表 (XL) 独立显示设置与副标题（XL 宽屏组件读取 XL 字段，旧配置自动继承）。小组件卡片材质与 macOS 小组件/主课表统一：课程网格卡使用 `cardOpacity` 半透明色底 + 顶部白色高光 + 同色描边，日程网格卡为淡色底 + 左侧饱和色条 + 描边，列表行卡带描边（进行中以课程色描边）、等宽时间列、进行中圆点并移除“已结束/日程”多余徽章，支持 `cardOpacity`/`cardCornerRadius`/`showAtPrefixForRoom` 设置；Today/XL 左栏仅展示进行中/待开始项并抑制与课程重叠的日程；网格窄列按宽度缩放字号避免标题截断；设置页预览与实机同步新卡片样式并重新绘制选择器静态预览图；周课表 (L) 智能双视图改为 macOS Large 的“周条+今日列表”，巨幕 (XL) 智能双视图去掉多余全局头（左今日列表/右仅课程网格），仅课程/聚焦周表为全宽网格并支持并排 lane 与“与课程重叠日程抑制”，聚焦周表按 macOS 当前 8 小时时段（上午–午后/午后–傍晚/傍晚–夜间）显示；真机验证 2×2/4×2/4×4 浅色与 4×4 聚焦周表桌面显示；build 85 颜色统一大修：新增 `WidgetPalette` 共享调色板，Glance 小组件与 App 内预览统一为 macOS 中性色（浅 #FEFEFE / 深 #1C1C1E，主文字 #1F1F1F/白，次文字 #8A8A8E/#98989D，分隔线 primary 8%，今日列 3.5%/其他列 1.4% 轻底，网格线 6%/边缘 10%，当前红线 #FF3B30，深色徽章 #E86C62），全宽网格表头只保留今日徽章；重绘 3 张静态预览图并同步示例课程色为官方预设色；App 主题 error 改 #FF3B30/#FF453A、surfaceVariant 改 #F2F2F7/#2C2C2E（浅色绿色保持 macOS App 源码的 #1E8E3E，深色 #30D158），13 个 UI 文件清理 Tailwind 蓝灰为中性的苹果色 (#1D1D1F/#6E6E73/#8E8E93/#E5E5EA/#F2F2F7/#2C2C2E)，旧 Material 靛蓝 #4F46E5 改系统蓝 accent、emerald #10B981 改主题绿、#E5484D 改主题 error、调课橙改用 palette.amber，纯色背景浅色改 #ECECEC，7 个皮肤/壁纸预设与 macOS 渐变逐项对齐（修复星空/薰衣草深色与缺失中间色阶）；Y900 桌面保留的 2×2/4×2/4×4 小组件在浅色与深色下均真机核对；build 86 继续 macOS 对齐与功能补齐：课程页文字居中根因是持久化设置了“格子文字水平/垂直居中”（macOS 默认均为关），已在真机关闭恢复左对齐；学习页“最近专注记录”改时钟+勾选徽章图标（14dp Canvas）、行圆角 11dp、清空历史改用系统错误红；小组件修复下节过滤与课程重叠的日程（macOS `suppressingEventsOverlappingCourses`）并新增第四个可添加组件「巨幕周表 (XL)」独立 provider/6×4 预览图，周课表 (L) 真正采用 Large 的周条+今日列表布局、XL 使用双栏 Smart/全宽仅课程与聚焦周表，所有四类组件监听共享 revision 立即响应主题/设置变更（修复切换主题后小组件仍停留旧主题），并针对手机宽度压缩头部/周条字号与高度、缩小最小缩放比、按高度限制今日列表行数；通知补齐“日程与待办”（日程开关/默认提前/全天提醒时:分、待办截止开关/提前）、“每日早间摘要”（7 天汇总/时间）、“上课准点二次提醒”、系统提示音/静音选择器与按声音隔离的渠道、通知动作（稍后 5/10 分钟、查看）与贪睡保留、通知点击 tab 路由、预览提醒按钮与分类队列统计；专注通知改为 ViewModel 驱动常驻进度通知（系统 chronometer/暂停继续/结算动作）、完成兜底闹钟与完成通知，并新增应用内顶部专注条（对应 mac 菜单栏伴侣）；真机复验深色主界面 4 页、6 个设置标签、快捷菜单/课表外观/事项管理，并补拍 XL Smart 浅/深色与 `coursesOnly + fullDay` 组合截图；build 87 按真机反馈继续修正：修复课程/日程卡片“文字水平/垂直居中”仅作用于文本对齐、标题行仍左对齐的 bug（标题行随居中设置使用 Center 排列并保留冲突/状态徽章）；小组件深链/通知跳转详情统一等待目标卡片 bounds 完成后再打开并复用同一锚点（不再落到窗口中心或旧卡片），boundsById 改为快照状态；日程 Hero 与列表行拆分为 hero:/list 独立键消除锚点覆盖，Hero 对齐“查看详情”按钮下方、列表行固定侧边、全天胶囊固定下方、日视图按上下半区翻转；日程周选择器居中锚定、颜色选择器按 macOS arrowEdge:.top 优先上方并在空间不足时翻下；顶栏周次与快捷六宫格改用按钮实测 bounds；切换 Tab 时关闭详情弹层；通知设置“测试通知/预览提醒/刷新排期/取消全部”改为四按钮单行横排，“打开系统设置”移到精确闹钟状态行右侧；状态栏倒计时通知纳入日程，按时间选出当前/下一个日程或课程（“上课中/进行中/下一节/下个日程”）并显示倒计时；最近专注记录行圆角改为 mac 源级 10dp、暗色卡片中性底 #1E1E1E、图标加徽章镂空环、标题允许两行；本地 build 87 预览包见 `dist/ClassFlow-Android-1.2.0-build87-preview.apk`（未 push/发布）；build 88 继续对照 macOS 48 张参考图与源码精修表单/设置细节：课程添加/编辑弹窗统一为 mac 表单底色（页面 #ECECEC、卡片 #FCFCFC、白色 52dp 头部）、基础信息行纵向 12dp、时段卡片 14dp 内边距/12dp 间距、卡片边框减淡至 #E2E2E7、占位符 #8E8E93、教室/教师改描边图标；周次矩阵面板改近白半透明底、白色预设胶囊与 12dp 内边距/10dp 间距；课表外观改用紧凑缩放开关与 44dp 行高、头部白底、表头颜色改为 macOS ColorPicker 双层边框样式的色井；新建课表/编辑课表/时间表编辑/课表管理等表单头部恢复白底（54dp 表单头/52dp 编辑头），开学日期改为带边框日期控件+双箭头，周数步进器改一行白底双箭头并恢复主文字 14sp；时间表编辑弹窗页底改 #ECECEC、紧凑开关、双箭头下拉；时间表列表/课程编辑宽度保持 mac 500/480/440/520/600 等比尺寸；粘贴 JSON 页底 #ECECEC/头部白底/输入区 #FCFCFC，禁用态“解析并导入”改白底描边黑字（对齐 mac）；导入预览弹窗修正为 mac 480dp 宽（522×0.92）与同色系页面/卡片；新建日程默认时间模式改回 mac 的“按作息节次”（节次范围）；最近专注记录图标改为 SF `clock.badge.checkmark.fill` 同款实心时钟+镂空指针+分离勾选徽章，并修复深色模式徽章镂空底色（#1E1E1E）；本地 build 88 预览包见 `dist/ClassFlow-Android-1.2.0-build88-preview.apk`（未 push/发布）；build 89–90 继续按 mac 表单/设置样式精修：设置表单分类（AI/日历/通知/云同步）的分组标题改为 mac SwiftUI Form 的 14sp 粗体主文字（通用/备份保留 13sp 次级灰标题）、设置输入框浅色底改透明（与 #F2F2F2 卡片同底 + 14% 主文字描边，对齐 mac roundedBorder 输入框）；关于页应用图标 64→68dp 对齐 mac 72 框内 68 图标；导入预览概览行固定 17dp 行高、内部 0.5dp 分隔线，6 行概览高度与 mac 一致，“合并导入”卡片说明完整露出；真机用临时 `.classflow` 文件实测导入预览（未确认导入、未改用户数据，测试文件已删除）；本地 build 90 预览包见 `dist/ClassFlow-Android-1.2.0-build90-preview.apk`（未 push/发布）；build 91 继续按 macOS 48 屏与源码精修小组件/设置细节：桌面小组件对齐 macOS 源码——今日 (M) 组件星期改用完整中文「星期一…星期日」并拆分星期/月份主次字号（月份 10.5 次级色）、左日期列比例 24%（上限 108dp）贴近 mac 86/360，L/M 组件的「+ 后续还有 N 节课 / N 项(日程)」文案与 mac 区分，「12/21 – 12/27」日期范围补空格，时间轴刻度按 mac 区分密集宽度（Large/XL Smart 右栏 23dp、两位小时、8sp Medium 等宽；XL 全宽 33dp、HH:mm、8.5sp Medium 等宽、右对齐）；应用内小组件预览尺寸恢复 mac 精确规格（今日 344×164、周课表 344×344、巨幕 560×274，S 164×164；预览舞台水平 4dp 以容纳 560），L 头部/列表/后续文案与 XL 头部字号对齐 mac WidgetSettingsTab；偏好设置表单输入框改为 mac roundedBorder 尺寸（高 22dp、宽 250dp、圆角 6，行高 31dp）。真机核对桌面现有 M/L/S/XL 小组件、小组件设置四类预览与 AI 设置输入框；build 91 预览包 `dist/ClassFlow-Android-1.2.0-build91-preview.apk` 已推送并随 Release 发布；本地工作区 build 96 第二轮深度审计+跨端审计落地+逐页真机验收预览（build 94 修复专注会话持久化/完成闹钟、云同步并发与强拉排除日期、ICS 课程/RRULE/稳定 UUID、ZIP 累计上限、JSON null、CalendarContract 全天 UTC 与日历迁移、通知倒计时边界/预览 snooze/提醒深链及 R8 精简；build 95–96 落地 CachyOS 审计指出的 9 项 Android 问题：THIS_AND_FUTURE 兼容 ODD/EVEN 周模式、课程/课表级联删除补例外墓碑、显式 targetMinutes=45 保留、专注新建任务写 updatedAt、S3 XML 单次数字实体解码、历史取消清理频次归一化、小组件预览只读真实缓存且移回示例回退、旧同步包周次/自定义时间/大小写兼容、空白 due 与后继时间戳、提醒课程重叠节次回退；逐页验收发现并修复偏好设置切换标签滚动位置残留、预览异步加载；app 222 + adapter 2 项单测通过，Y900 已安装 build 96，未推送/发布；build 97 第三轮深度审计落地后台通知/专注/日历同步/长重复投影/Glance 分块/ChatGPT 状态/MCP untilDate/提醒深链定位与通知队列刷新，并精修课程详情滚动、日程/学习响应式顶栏与大字体时钟/时长输入、周次 Popover 高度/25 周上限与课表实测宽度滑动判定；app 227 + adapter 2 项单测通过，build 97 安装 Y900 冒烟正常，产物 `dist/ClassFlow-Android-1.2.0-build97-preview.apk`，未推送/发布；build 98 统一 Android 周次/提醒/小组件/MCP/系统日历为设备本地时区（对齐 macOS TimelineEngine/Calendar.current，仅 ICS 交换保持学期时区），拆分课表当前时间线/日程 Hero 分钟 ticker 为局部叶子，事项管理/目标选择惰性列表，提升底部胶囊/专注条/日程学习课表关键触控目标并真机复验深色三页、667×767 自由窗口（Rail）、430×700 窄窗（底栏+横向滚动）、添加课程弹窗浮窗键盘，app 229 + adapter 2 单测通过，产物 `dist/ClassFlow-Android-1.2.0-build98-preview.apk`，未提交/推送/发布；build 99 移除竖屏左侧 NavigationRail，平板 Medium/Expanded 横竖屏统一复用横屏底部悬浮胶囊（仅 Compact 保留 Material 底栏），Medium 表头改为标题/工具两行防止 40dp 触控按钮挤出“更多”，真机竖屏全屏与 667dp 自由窗口复验通过，产物 `dist/ClassFlow-Android-1.2.0-build99-preview.apk`，未提交/推送/发布） |
| **Xiaomi Band 快应用** | Vela QuickApp (`.rpk`) | 真机安装与互联推送通过 | `[VERIFIED]`（视觉/震动待复核；右滑小部件 `[BLOCKED]`） | 目标为小米手环 9/10，1.1.11 正式包名 `org.classflow`；手机推送、异常同步与自动推送已真机联动，右滑小部件入口不接受第三方侧载卡片 |
| **Xiaomi Super Island** | HyperOS Adaptation | 架构设计完成 | `[BLOCKED]` | 需小米开放平台官方 App ID 审批与白名单资质，已优雅降级为常驻通知卡片 |

---

## 3. 平台与架构概览

```
ClassFlow Repository
├── packages/
│   ├── core-engine/         # 跨平台核心业务逻辑 (Swift Package: 调度、同步引擎、冲突检测)
│   ├── schemas/             # 官方数据 JSON Schema 规范 (Course, Semester, Backup)
│   └── fixtures/            # 跨端兼容性与导入测试用例
├── apps/
│   ├── macos/               # macOS 原生客户端 (SwiftUI 6 + AppKit + WidgetKit .appex)
│   ├── cachyos/             # CachyOS / Arch Linux 原生客户端 (C++20 + Qt 6 / QML + Kirigami 6)
│   └── android/             # Android 原生客户端 (Jetpack Compose + Room + Glance)
├── plugins/
│   └── classflow/           # 本地 Work/Codex 插件、MCP 入口与技能说明
├── dist/                    # 正式发布打包镜像 (DMG, ZIP, APK, RPK)
├── docs/                    # 完整架构规范、同步协议与 ADR 记录
└── scripts/                 # 构建与自动化安装脚本 (package_macos.sh, install_mcp.sh)
```

---

## 4. 核心功能亮点

### 🍏 原生 macOS 客户端
- **WakeUp 唯美课表美学**：流动渐变背景壁纸、高斯磨砂顶栏、悬浮时间轴与优雅马卡龙色卡；
- **智能联想输入（WakeUp Style）**：添加课程时实时匹配已有课程库、教师与教室名称，点击一键填入；
- **学分管理与精准排课**：支持单独设置课程总学分、课号、不同时间段的独立教师与教室，并提供周次冲突检测；
- **原生桌面小组件**：内置独立构建并签名的 `ClassFlowWidgets.appex`，原生支持通知中心中号/大号课程预览卡片；
- **系统日历自动同步**：基于 EventKit 安全双向增量同步，在系统日历中清晰规划学期课程。

### 🤖 原生 Android 客户端
- **Android 自适应平板架构**：Material 3 WindowSizeClass 驱动紧凑底部导航与平板全方向统一的悬浮底部胶囊（日程/课程/学习；已移除竖屏左侧导航轨，材质/比例/选中胶囊按 macOS `WakeUpTabBar` 重做）；日程为时间线 + 待办双栏（竖屏平板宽度 ≥760dp 同样双栏，顶栏日期 → 周选择 → 七日条 → 新建与 macOS 一致），学习为专注 + 任务双栏，设置为手机分类进二级页 / 平板侧栏 + 内容；ViewModel 保留旋转/进程重建状态与选中周次，专注计时切 tab 不中断；
- **macOS 视觉层级 + Android 交互**：系统蓝 `#007AFF` / `#0A84FF`、卡片与文字对比度、课程/日程/学习/统计视觉对齐；保留 edge-to-edge、系统 Insets、ripple、拖拽 sheet 与预测式返回；
- **四类桌面小组件**：2×2 下节 (S)、4×2 今日 (M)、4×4 周课表 (L) 与 6×4 巨幕周表 (XL)，支持 `smart` 智能双视图、`coursesOnly` 仅课程与 `focusedGrid` 聚焦周表及 `auto` / `fullDay` 时间轴；L/XL 显示设置独立，卡片材质/配色/预览对齐 macOS；2×2 按真实时间推进并带 15 分钟回退刷新；
- **三级调课与作息同步**：课程详情/编辑支持全课程与“仅临时调课本次”，可一次/后续/整学期调整星期、节次与教室，原课时显示“已停”+删除线、目标日显示“调课”；作息方案随 S3/WebDAV 设备快照合并并支持墓碑删除；
- **跨平台教务快速导入**：支持粘贴教务解析脚本、WakeUp 课程表 JSON、AISchedule 格式及 `.classflow` 备份包（v2/v1，严格 ZIP 校验），导入前显示数据概览与同名冲突预览；
- **系统通知与课前提醒**：课程优先冲突过滤、提前提醒、全天/早间摘要、Android 独立 4 工具 ChatGPT 连接与系统日历同步。

### 🧠 ChatGPT / AI 全功能接管套件
ClassFlow 提供本地 stdio MCP 与云端 Secure MCP Tunnel 两种连接方式，可通过自然语言管理课程、日程、待办和专注。系统授权、钥匙串及所有设置页面不属于业务编辑接口。

#### 30 个标准 MCP 工具支持
1. **完整读取**：状态、课表与列表查询，以及 `get_editing_context` 分页读取完整字段和独立时段 UUID。
2. **课程与时段**：课程元数据、多时段、独立教师/教室、节次/具体时间和任意周次；`manage_course_schedule` 提供三级范围调课/停课和单次恢复。
3. **日程**：完整编辑标题、时间模式、跨天/全天、重复规则与结束日期/次数、提醒、颜色与备注；支持三级范围修改和删除。
4. **待办**：课程关联、三级优先级、起止日期、精确分钟数、备注与重复规则；支持完成、恢复及周期任务后续生成。
5. **专注**：番茄钟、正向计时、目标倒计时，暂停、继续、结束、`reset_focus_timer` 重置和真实统计。
6. **批量与同步**：`batch_edit_items` 每批 1–1000 项混合原子编辑，或按条件一次修改/删除/完成最多5000项，无需逐条调用；`import_calendar_events` 每批最多 2000 条展开实例迁移；保留 App 导航、学期切换与已配置 BYOC 同步。
7. **重复日程维护**：预览并确认清理历史单次取消记录，保留已取消日期。

更新 App 后，请在 ChatGPT 原 ClassFlow 连接点击“刷新工具”，再新建聊天。本地客户端重连 MCP。详见 [完整接口及限制](docs/CHATGPT_INTEGRATION.md)。

#### 架构与安全特性
- **本地 IPC 桌面邮箱**：位于 `~/Library/Application Support/ClassFlow/automation`（0700 权限），按目录变化通知 AppState，等待执行结果回执；
- **安全云端隧道 (Secure MCP Tunnel)**：ClassFlow 内置安全子进程守护与健康探测，配合 `tunnel-client` 使云端 ChatGPT 调用本地 MCP；端到端加密尚未独立验收；
- **硬件级凭证保险箱**：隧道 Token 与云存储秘钥严格存入 macOS Keychain，杜绝明文泄露。

### ☁️ 自建云同步 (BYOC) 与离线优先
- **零中心化账户依赖**：支持私有 S3（MinIO、Cloudflare R2、AWS）与 WebDAV（坚果云、NAS）；
- **逻辑删除与防复活机制 (Tombstone)**：删除操作生成墓碑并同步，结合永久排除日期防止取消实例在清理后复现；
- **三方字段级合并 (3-Way Merge)**：支持多设备并发修改不同字段时的无损平滑合并。

### ⌚️ 小米手环 9 / 10 腕上快应用
- 基于快应用规范（Vela RPK）深度轻量化定制；
- 抬腕即看正在进行中与即将开始的课程，支持脱离手机独立离线显示与震动提醒。

---

## 5. 下载与安装

### v1.2.0 最新修订（macOS build 63 / CachyOS build 153 / Android build 114 / 小米手环 1.1.11）

> 最新交付：**v2.0.1 多端审计修复与关于页精简**（macOS `2.0.1` Build 66 已打包并附 48 屏 Showcase；Android `2.0.1`/116、CachyOS `2.0.1`、小米手环 `2.0.1`/15 源码与共享脚本已修复并升级版本号，目标工具链二进制包待在对应环境构建；详见 [v2.0.1 发布说明](RELEASE_NOTES_v2.0.1.md) 与 [历史 v2.0.0](RELEASE_NOTES_v2.0.0.md)）。以下保留历史 v1.2.0 交付记录。

| 下载 (`v2.0.1`) | 版本与用途 |
| --- | --- |
| [macOS DMG](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/ClassFlow-2.0.1-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/ClassFlow-2.0.1-macOS-arm64.zip) | 2.0.1 build 66，Apple Silicon，macOS 15.8+ |
| [macOS UI 展示图库 ZIP](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/ClassFlow-2.0.1-macOS-Showcase.zip) | Build 66 全部 48 屏高分视觉截图与索引（关于页仅显示 `v2.0.1`） |
| [本地 Work / Codex 插件](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/ClassFlow-Local-Plugin-2.0.1.zip) | 插件 2.0.1，工具由已安装 App 提供 |
| [小米手环源码 ZIP](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/ClassFlow-2.0.1-xiaomi-band.zip) | 2.0.1 源码模板（`.rpk` 待 `aiot-toolkit` + 证书环境编译） |
| [CachyOS / Android / 手环 RPK 上一预编译包 (`v1.2.0`)](https://github.com/find-xin/ClassFlow/releases/tag/v1.2.0) | CachyOS 1.2.0-153 / Android 1.2.0 build 114 / 手环 1.1.11 RPK（`2.0.1` 二进制包待对应工具链编译） |

校验文件见 [SHA256SUMS.txt](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/SHA256SUMS.txt)，同名附件也提供单独的 `.sha256` 文件。macOS 沿用本地开发签名。

> 历史记录（v1.2.0）：**macOS build 63**（Core 119/119、macOS 218/218；补齐学习自定义专注目标、单卡 BYOC 云同步与关闭驱动、日视图去今日列高亮、跨端同步墓碑与 MCP 修复，并完成全应用窗口/偏好设置/弹窗设计统一）、**CachyOS build 153**（修复提醒 HUD / 桌面伴侣 / 偏好设置 / 悬浮专注条的圆角外圈模糊或阴影残留，收紧桌面伴侣弹窗高度与顶部间距，修复课程/日程详情弹窗与卡片居中对齐及箭头错位，本机已安装 1.2.0-153）、**Android build 114**（学习页自定义专注目标输入，app 239 + adapter 2 = 241 项测试通过）、**小米手环 1.1.11**（真机安装并完成互联推送；右滑小部件 `[BLOCKED]`）。完整历史变更见 [RELEASE_NOTES_v1.2.0.md](RELEASE_NOTES_v1.2.0.md)。

前轮 **v1.2.0 build 60** 修订（macOS build 61 及本轮 Android/CachyOS 最新内容见上方与 `RELEASE_NOTES_v1.2.0.md`）：本轮面向潜藏 Bug、性能/耗电/内存、UI 对比度与代码结构做了系统加固——通知计划增加内容签名，唤醒/周期/跨日刷新在计划未变化时跳过“清空全部 + 重新添加”系统通知，专注兜底通知 upsert 等待异步移除完成且即时通知使用独立请求标识避免被取消竞态误删；小组件当前时间线改用真实 entry 时间、优先保留刷新窗口内全部近邻 transitions、过期快照清空旧周课表、密集课程网格链接总数硬上限 36、区块布局移出 GeometryReader 并以按列二分查找替代 O(n²) 扫描、快照存储移除 `/tmp` 回退并限制 0600 权限和写入失败上报；MCP 周次改用与 App 一致的周一 `WeekCalculator` 且修正当前时区；组件深链按 occurrence 日期只生成目标教学周；隧道健康文件后台读取不阻塞主线程；学习页休息态点击任务“开始”会直接开启专注而不是启动休息计时；浮层转弹窗统一延迟关闭时序；课程卡片/提醒/菜单栏/暗色表头/浅色网格指导线改用 WCAG 相对亮度前景色并补全预设色对比度回归；同步页凭据新增防抖自动保存、显式“保存配置”按钮并支持清空后从钥匙串删除；统计缓存签名纳入完整记录分布，修复同总数但分布变化时图表不刷新。Core 端同步发布使用实际上传批次序号（上传期间新增操作不再被提前广播）、瞬时快照/列表读取失败不推进 peer 游标并下次重试、重启后检测持久化 sequence 领先并发布本地编辑快照；异常解析以 cancel/单次删除 > reschedule > room_change > makeup 的确定性优先级合并，未知/未来异常类型不再被误当作停课；ICS 导入解析 UTC `Z` 与 `TZID` 转换、忽略嵌套 VALARM 描述，导出按学期窗口生成含 DST 双偏移的 VTIMEZONE 并修复描述换行转义。同时包含 Build 59：修复切换周课表 (L) / 巨幕周表 (XL) 显示设置时设置页预览偶发回退成旧数据或示例课表的问题——预览现直接复用 `AppState.makeWidgetTimelinePayload` 的实时内存课表，不再从磁盘读取与异步写盘存在竞态的 `widget_data.json`，并在配置变更后强制刷新小组件快照；今日课程 (M) 保持原有左侧日期单列布局（未发布的 Build 58 双列实验设置已移除）。同时包含 Build 57 周课表 (L) 与巨幕周表 (XL) 的显示模式（智能双视图 / 仅课程 / 聚焦周表）和时间轴范围（智能适配 / 全天）可分别设置，设置页拆为两张独立卡片，旧版共享配置自动继承给 XL 并在保存后迁移；同时包含 Build 56 修复聚焦周表（focusedGrid）在巨幕 XL / 周表 L 卡在 WidgetKit 占位骨架的问题（时间线 entry 从最多 48 条降至短视界 ≤4 条，15 分钟刷新重建；高密度周表 >36 张卡时仅课程保留深链、日程静态绘制以降低归档开销）；同时包含 Build 55 的 Core 修复 ZIP CRC/严格解压与累计上限、Semester/CourseSchedule 解码越界、ICS 幽灵课表与时区偏移、workday/until_date 重复别名、SyncEngine 同 UUID 课时迁移；macOS 修复专注提醒取消竞态、Agenda 回到今日状态不同步、节次时间非法保存、云同步凭据跨驱动丢失与低对比度按钮；小组件优先列表不再夹带已结束条目、时间线覆盖次日早间并保留 15 分钟回退刷新。CachyOS / Arch Linux 已合入 Build 52–55 并更新至 **build 130**（本地已安装、尚未 push/发布；Build 55 Core 修复已移植：ZIP CRC/256MB 累计/4096 条上限、ICS 学期时区与非活跃周跳过、重复规则别名与 until_date、模型越界收敛、同 UUID 课时原位更新）：Widget 对齐紧凑头部、表头收紧、52/70pt 字号分档与 Smart XL 去重；`WidgetCard` 拆分为 Large/SmartXL/FocusedGrid/Medium/Small 五个视图组件并由 Loader 只实例化当前布局；Companion 分钟快照按 revision/日期缓存模板，分钟 tick 只重分区；托盘伴侣隐藏 5 分钟后卸载内容并回收；新增 macOS 风格毛玻璃材质——应用内 `FrostedMaterial` 对标签栏、课程 popover、周/快速操作弹层做实时背景模糊采样，独立窗口（托盘伴侣、提醒 HUD、专注胶囊）通过 `KWindowEffects` 请求 KWin 背景模糊；将统计页趋势图/环形图从 Canvas 改为 QML Shapes 并拆分为独立组件，修复懒加载下空白图表，移除 Canvas FBO；关闭的懒加载弹窗 60 秒后自动释放，固定材质不做实时重绘以保持空闲 0% CPU（build 92 修正 QML `palette` 属性覆盖告警；build 93 修正磨砂 tint 绘制层级；build 94 修复 KDE Wayland blur 探测假阴性、标签栏刷新时序、磨砂边框与空趋势折线，并新增关闭弹窗/非活跃页卸载的 GUI 回归测试；build 95 继续把统计指标卡/热力图、最近专注记录、日程 Hero 卡片拆成独立 QML 组件，并给学习页加载/卸载补回归测试；build 96 拆出待办清单与日程待办列组件，待办行改为 mac 风格的“标题+标签+到期日 / 第二行备注”，专注模式选中态改为浅蓝；build 97 拆出计时环、模式切换与日程课程行，并修复自定义 Repeater delegate 的 `modelData` 覆盖问题；build 98 拆出完整的 `StudyFocusClock`（目标选择、时长预设、引语、会话操作），`StudyFocusView` 进一步缩到 323 行；build 99 按 macOS 设置页对齐主题选项文案、去掉菜单栏图标多余副标题、把清空历史改成带描边的白色胶囊按钮，并收紧设置内容高度消除常驻滚动条；build 100 对齐通知设置页（系统权限/通知授权、去掉提醒行副标题）、为设置滚动条增加悬停/滚动时显示的自动隐藏模式；build 101 将设置「关于」页对齐 macOS（实际应用图标、平台/引擎/数据模式/协议信息卡、GitHub 与复制版本按钮、版权）；build 102 新增 `ProcessMemory.trim()`，在非活跃页、关闭弹窗和统计面板卸载后归还 glibc 堆页并减少 `Private_Dirty`；build 103 将设置页的 AI/日历/通知/关于四个标签拆成独立 QML 模块；build 104 继续将通用标签拆为 `SettingsGeneralTab.qml`，`SettingsDialog` 从 1362 行降到 260 行，六个设置标签全部独立成模块，测试覆盖全部标签加载；同时验证关闭设置弹窗后 60 秒卸载并 trim 能完整回收（测试中临时缩短至 15 秒）；build 105 在通知设置页加入真实的「打开系统通知设置」按钮，调用 KDE `systemsettings kcm_notifications`（缺失时禁用）；build 106 将云同步驱动选择改为 macOS 风格弹出选择器、AI 代码预览自动换行并隐藏横向滚动条，刷新 22/23/25 设置截图，并复测空闲 60 秒 CPU 约 0.0%、RSS 约 301MB；build 107 将主窗口日程/学习/课表及托盘伴侣弹窗的滚动条改为悬停或滚动时显示的自动隐藏模式，刷新 04/06 截图；build 108 将 `SlimScrollBar` 默认行为改为自动隐藏（覆盖所有剩余弹窗/表单），并刷新 10 托盘伴侣截图；build 109 将 AppState 分钟定时器改为对齐墙钟分钟的单次定时器，可见状态约每分钟 1 次唤醒（原 30 秒轮询），隐藏仍 15 分钟，空闲 60 秒复测 RSS 298,208 kB、CPU 约 0.017%；build 110 抽取 `nextMinuteDelayMs` 并新增 6 个边界断言（GUI CTest 53/53），同时用当前数据重拍 08 统计与 12 课程 popover；build 111 移除独立的 60 秒 QML 弹窗清理 Timer，改由 `AppState.minuteTick` 统一驱动，并在窗口隐藏时立即清理关闭的弹窗，空闲 60 秒复测 RSS 302,892 kB、CPU 约 0.017%，刷新 01 课表截图；build 112 增加测试专用短间隔，验证生产 QTimer 会重新排程（300ms 内至少 2 次 `minuteTick`）；build 113 通知设置页新增真实 KDE 状态：弹窗样式（D-Bus `Inhibited` / `plasmanotifyrc`）与系统提示音（KDE DND 静音标记），只读显示、不修改系统配置，24 号截图重拍；build 114 为 KDE DND 配置解析新增独立单测（GUI CTest 54/54），并重拍 50 最近专注记录截图；build 115 修复 WebDAV 模式仍显示 S3 Path-Style 行的串显问题，补齐 WebDAV 分区标题、mac 风格字段标签与输入框宽度，25 号截图改以 WebDAV 配置态重拍；build 116 将云同步页区块标题对齐 mac 参考（连接测试 / 自动同步），25 号截图再次更新；build 117 将托盘伴侣专注横幅抽出为 `CompanionFocusBanner.qml`，并修复「下一项/进行中」卡片副标题未计入高度导致与稍后区块重叠的问题；build 118 继续抽出 `CompanionNextCard.qml`（父文件 999→786 行），补齐抽离时遗漏的宽度绑定（专注进度条、标题省略、按钮右对齐），并为下一项卡片高度补自动回归测试，10 号截图在焦点会话下重拍；build 119 再抽出 `CompanionTimelineRow.qml` 并补 QML 解析测试，父文件降至 724 行；build 120 抽出 `CompanionFooter.qml` 并补组件测试，父文件降至 636 行，10 号截图在包含「进行中/下一项」的当前状态重拍；build 121 抽出 `CompanionOngoingCard.qml`（父文件降至 488 行），补齐抽离时丢失的宽度绑定并补组件测试；build 122 再抽出 `CompanionAllDayStrip.qml` 与 `CompanionEmptyState.qml`，父文件降至 396 行，补齐组件测试并稳定通知配置单测，10 号截图加入全天条目；build 123 再抽出 `CompanionCompletedSection.qml` 与 `CompanionLaterSection.qml`，父文件降至 241 行，组件测试覆盖展开后的行；build 124 进一步修复提醒 HUD 倒计时不刷新与副标题被 countdown 隐藏、日程待办补回 macOS 时长胶囊并修复窄宽溢出、学习页引语计时仅在可见专注页运行；ProcessMemory 改为等待 Loader 延迟删除后执行 QML GC + `malloc_trim`；Widget 改为本地墙钟分钟更新并由 60 秒轮询降为 5 分钟，午夜立即刷新；云同步新增持久化状态指纹，空闲同步不再递增序号或重写 snapshot/manifest；`CalendarEventProjector` 对开放重复日程跳过投影窗口之前的历史日期（计数型仍从原点计数），并修复 WebDAV collection 变体、S3 空前缀与通知状态 DBus 阻塞读取等潜在问题；build 125 完成 Widget 对齐与 Companion 缓存；build 126–127 为桌面小部件新增右键 `contextualActions`（智能双视图 / 仅课程 / 聚焦周表 / 时间轴）及 `--set-widget-display-mode` / `--set-widget-time-range` CLI 与独立设置 IPC，切换后立即刷新 `--widget-data`；build 128 按 macOS XL Smart 参考精修左侧今日列表 compact 字号/行高/状态胶囊，修复中文行高导致的网格标题与位置 footer 重叠；build 129 新增 `contentLayer` 卡片安全区修复左上「12月…」被圆角截断，Smart XL 左栏响应式、行 delegate 复用与今日切片缓存降低每分钟开销；build 130 将 Build 54–55 Core 修复移植到 Qt/C++ 并补 GUI 65 + Headless 44 项 CTest）。完整变更与对比参见 [发布说明](RELEASE_NOTES_v1.2.0.md) 与 [双端对齐清单](docs/CACHYOS_MACOS_PARITY.md)。

| 下载 | 版本与用途 |
| --- | --- |
| [macOS DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) | 1.2.0 build 63，Apple Silicon，macOS 15.8+ |
| [macOS UI 展示图库 ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip) | Build 61 全部 48 屏高分视觉截图与索引 |
| [CachyOS / Arch Linux `.pkg.tar.zst`](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-153-x86_64.pkg.tar.zst) | 1.2.0 build 153，Qt 6 + Kirigami 6 (`x86_64`) |
| [Android 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build114-preview.apk) | 1.2.0 build 114 预览，API 26+ |
| [Android 正式 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-android.apk) | 1.2.0，沿用已有开发签名 |
| [本地 Work / Codex 插件](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Local-Plugin-1.2.0.zip) | 插件 1.2.0，工具由已安装 App 提供 |
| [小米手环 RPK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.rpk) · [源码 ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.zip) | 1.1.11，手机推送/异常同步已真机验证；右滑小部件 `[BLOCKED]` |

校验文件见 [SHA256SUMS.txt](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/SHA256SUMS.txt)，同名附件也提供单独的 `.sha256` 文件。macOS 沿用本地开发签名，Android 预览包沿用已有开发签名。

> Android 预览已推进到 **build 114**（`dist/ClassFlow-Android-1.2.0-build114-preview.apk`，SHA-256 `23d3cc3b20d898cb5d8562ae2ccf1190b7170b7f3b29d57bbc983ed35e852fa8`，versionCode 114 / versionName 1.2.0，MinSdk 26 / targetSdk 35，沿用开发签名）：学习页番茄钟 / 正向计时目标新增「自定义目标…」输入并复用/创建待办；手机与联想 Y900 11 已安装预览构建。CachyOS 最新为 build 153（`dist/classflow-1.2.0-153-x86_64.pkg.tar.zst`，SHA-256 `7b3fc2dbc27e7d64eedb393aa41a1a0031d9cf9198648c2d63bf8de2bd94f5f8`）：修复提醒 HUD、桌面伴侣、偏好设置与悬浮专注条的圆角外圈残留，修正桌面伴侣高度/位置与课程/日程详情弹窗居中及箭头对齐；macOS 最新为 build 63。`[UNVERIFIED]` 自定义目标专注结算/同步、手环异常投影/震动提醒实际显示、Android 分屏/大字体/IME/通知实际送达、BYOC 实连与系统日历写入等仍需真机复核。历史真机截图归档 `docs/showcase/android-2026-12-20/`；详细记录见 `docs/PROJECT_HANDOVER.md` 与 `docs/ANDROID_MACOS_PARITY.md`。

`[VERIFIED]` 核心引擎 119/119、macOS 218/218（Build 63，Release + WidgetKit `LC_MAIN` + strict codesign 校验通过）、Android app **239** + hyperos-adapter **2**（共 **241** 项，build 114，`testDebugUnitTest`）单元测试通过、CachyOS GUI CTest **78/78** + Headless CTest **57/57**（build 133，`qmllint` 与包内校验通过，本机已安装 1.2.0-133）；30 工具 MCP 协议校验与 48 屏视觉导出此前已通过。`[UNVERIFIED]` macOS Build 63 浅/深色全弹窗实机视觉复核、macOS 桌面小组件实机跨天交互、Android 竖屏/分屏/大字体/IME/通知实际送达与手机小组件、手环硬件安装、Android BYOC 实连（测试环境校园网 captive portal 拦截）等仍需真机复核。

---

## 6. 快速开始与编译构建

### macOS 客户端开发与打包
```bash
# 1. 运行所有单元与自动化测试
swift test --package-path packages/core-engine
swift test --package-path apps/macos

# 2. 一键编译并打包包含 Widget 扩展的 DMG 镜像
CLASSFLOW_SKIP_INSTALL=1 bash scripts/package_macos.sh
```

### CachyOS / Arch Linux 客户端构建、打包与 Waybar / MCP 集成
```bash
# 1. 配置并编译（完整桌面端 + 无头核心/MCP）
cmake -B apps/cachyos/build -S apps/cachyos -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build apps/cachyos/build -j
ctest --test-dir apps/cachyos/build --output-on-failure

# 2. 验证本地 MCP 传输（30 项工具 / stdio JSON-RPC 2.0）
python3 scripts/test_mcp_transport.py apps/cachyos/build/classflow-mcp

# 3. Waybar 状态输出测试
apps/cachyos/build/classflow --waybar-status

# 4. 生成 Arch / CachyOS pacman 安装包（输出 .pkg.tar.zst 与 .sha256 至 dist/）
bash scripts/package_cachyos.sh
```
- **Antigravity Linux MCP 配置**：参见 [examples/antigravity/mcp_config_linux.json](examples/antigravity/mcp_config_linux.json)（指向 `/usr/bin/classflow-mcp`）。
- **Waybar 自定义模块片段**：参见 [apps/cachyos/packaging/waybar-custom-classflow.jsonc](apps/cachyos/packaging/waybar-custom-classflow.jsonc)。
- **可选后台提醒服务**：安装包附带 `classflow-notify.service`，可通过 `systemctl --user enable --now classflow-notify.service` 在主窗口关闭后维持提醒。

### 接入 ChatGPT / Work / Codex / Antigravity (MCP)

| 入口 | Release 下载 | 安装方式 |
| --- | --- | --- |
| 普通 ChatGPT 聊天 | macOS App + [接入说明](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/ClassFlow-ChatGPT-Setup.md) | 安装官方 tunnel-client，在 App 的 AI / ChatGPT 设置填写 Tunnel ID 和专用运行密钥，再在 ChatGPT 添加同一 Tunnel 连接 |
| 本地 Work / Codex | macOS App + [本地插件包 2.0.1](https://github.com/find-xin/ClassFlow/releases/download/v2.0.1/ClassFlow-Local-Plugin-2.0.1.zip) | 解压插件包，在其目录运行 `bash scripts/install_mcp.sh`，新建本地会话选用插件 |
| 本地 Google Antigravity | macOS App | 添加 ClassFlow stdio MCP，见 [Antigravity 接入指南](docs/ANTIGRAVITY_INTEGRATION.md) |

本地插件包不等于普通云端聊天的连接方式，也不代表已上架 ChatGPT 官方公共目录。插件版本与 App 版本分别编号。详见 [简明接入说明](docs/CHATGPT_RELEASE_SETUP.md)。

---

## 7. 项目文档导航

新开 AI 对话时，复制 [项目接手提示词](docs/AI_HANDOFF_PROMPT.md)，并填写最后一行的具体任务。

- **桌面展示与双端对照图库**：[macOS Build 66 完整 48 屏 UI 视觉图库 (`docs/showcase/macos/`)](docs/showcase/macos/README.md)（随 Release 附带 `ClassFlow-2.0.1-macOS-Showcase.zip` 离线打包，供效果展示及 CachyOS 双端逐项对齐）。
- 🍏 [macOS 维护与架构开发手册 (MACOS_MAINTENANCE.md)](docs/MACOS_MAINTENANCE.md)
- 🐧 [CachyOS / Linux 维护手册 (LINUX_MAINTENANCE.md)](docs/LINUX_MAINTENANCE.md)
- 📘 [系统架构设计 (ARCHITECTURE.md)](docs/ARCHITECTURE.md)
- 🧠 [ChatGPT 与 AI 接管集成指南 (CHATGPT_INTEGRATION.md)](docs/CHATGPT_INTEGRATION.md)
- 📋 [跨平台测试计划与验收报告 (TEST_PLAN.md)](docs/TEST_PLAN.md)
- 📦 [版本发布记录 (RELEASE_NOTES_v2.0.1.md)](RELEASE_NOTES_v2.0.1.md) · [历史 v2.0.0](RELEASE_NOTES_v2.0.0.md) · [历史 v1.2.0](RELEASE_NOTES_v1.2.0.md)
- 🤝 [贡献者与开发规范 (AGENTS.md)](AGENTS.md)
- 📐 [架构决策记录 (docs/ADR/)](docs/ADR/)

---

## 8. 开源协议

ClassFlow 遵循 [Apache License 2.0](LICENSE) 开源协议。
Copyright © 2026 ClassFlow Contributors. All rights reserved.

## Plasma 6 桌面小组件

安装包会同时安装 `org.classflow.ClassFlow` Plasma Applet。右键桌面 →「添加小组件」→ 搜索 `ClassFlow` 即可添加；面板中显示紧凑表示。详细步骤见 [`docs/PLASMA_WIDGET.md`](docs/PLASMA_WIDGET.md)。

## Linux 维护

构建、测试、打包、Plasma 小部件和清理流程见 [`docs/LINUX_MAINTENANCE.md`](docs/LINUX_MAINTENANCE.md)。
