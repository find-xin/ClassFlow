# ClassFlow

> **Native First, Local First, Bring Your Own Cloud.**  
> 一款专为 **macOS、Android 与 CachyOS / Arch Linux** 打造的高颜值、本地离线优先、原生跨平台课程表与时间规划应用，内置 **AI 管理接口（30 项 MCP 工具，支持 ChatGPT、Codex、Claude 与 Google Antigravity）**、Waybar 状态集成与小米手环腕上快应用。

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)
[![macOS 15.8+](https://img.shields.io/badge/macOS-15.8%2B%20%28Apple%20Silicon%29-black?logo=apple)](#target-platforms)
[![CachyOS / Arch Linux](https://img.shields.io/badge/Linux-CachyOS%20%2F%20Arch%20%28Qt6%20%2B%20Kirigami%206%29-1793D1?logo=archlinux)](#cachyos--arch-linux-客户端构建与打包)
[![Android API 26+](https://img.shields.io/badge/Android-API%2026%2B%20%2F%20HyperOS-green?logo=android)](#target-platforms)
[![MCP Server: 30 Tools](https://img.shields.io/badge/MCP%20Server-30%20Tools%20Ready-purple?logo=openai)](#chatgpt--ai-全功能接管套件)
[![Release: v1.2.0](https://img.shields.io/badge/Release-v1.2.0-orange)](https://github.com/find-xin/ClassFlow/releases/tag/v1.2.0)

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
| **Core Engine** | Swift 6 Package | 93 单元测试通过 | `[VERIFIED]` | 覆盖冲突检测、周次计算、纯整数 `FastISODate` 投影（含历史跳过与早退）、ICS 编解码、ZIP 备份包、共享 `URLSession` S3/WebDAV 协议与指纹增量 3-way 合并 |
| **macOS Client** | SwiftUI + AppKit | 198 单元测试通过 | `[VERIFIED]` | macOS 15.8 Sequoia 原生运行（v1.2.0 build 60），修复通知唤醒全量清空重排、专注完成通知竞态、MCP 非周一对齐学期周次错误、组件深链全周扫描、隧道健康文件主线程读盘、学习页休息态“开始”失效、云同步凭据关闭丢失/无法清除；小组件修复当前时间线不显示、跨 14 天残留旧周网格、活动全部结束后回显旧课、密集课程链接超预算、近邻 transition 被午夜锚点挤掉并移除 `/tmp` 世界可读快照；课程/提醒/表头/菜单栏按 WCAG 相对亮度精修前景色、暗色表头徽章与浅色网格指导线；统计缓存按完整记录签名刷新；Core 修复多异常优先级/未知异常误停课、ICS UTC/TZID 与 VALARM 污染描述、同步上传批次序号/瞬时失败游标/重启离线编辑发布；同时包含 Build 59 修复设置页切换周课表 (L) / 巨幕周表 (XL) 显示设置时预览回退为旧/示例数据的问题（预览直接基于实时课表生成，不再读取存在异步写盘竞态的共享快照），周课表 (L) 与巨幕周表 (XL) 显示模式/时间轴范围可独立设置（旧配置自动继承迁移），聚焦周表小组件轻量化时间线（≤4 条短视界 entry + 15 分钟回退）与高密度课表 Links 自适应降载修复占位骨架卡死，ZIP CRC/解压严格校验、同步同 UUID 课时更新、ICS 幽灵课表/时区修复、专注提醒竞态/节次时间校验/凭据保存/对比度加固，小组件全天+次日时间线与 15 分钟回退刷新、紧凑单行头部/日历表头收紧/52–70pt 高卡片字号分档/XL Smart 去重头部、课程冲突时仅提醒课程、零点/周一跨周翻转、WebDAV/Sync/ZIP 加固、全链路性能/功耗优化与 [48 屏完整 UI 展示图库](docs/showcase/macos/README.md) |
| **CachyOS / Arch Client** | C++20 + Qt 6 Quick / Kirigami 6 | GUI 65 + Headless 44 项 CTest + `.pkg.tar.zst` | `[VERIFIED]`（钥匙串与物理机通知待真机复核） | 本地 Build 130 已安装（1.2.0-130，含上游 Build 54–55 Core 修复移植；未 push/发布）；Build 129 已推送并更新 Release（小部件右键切换显示模式/时间轴，Smart XL 排版与圆角安全区）；详见 [macOS ↔ CachyOS 对照与同步清单](docs/CACHYOS_MACOS_PARITY.md#13-macos-build-2749-迭代变更总览与-cachyos-双端对齐清单) |
| **macOS Widget** | WidgetKit Extension | 已嵌入并本地签名 | `[VERIFIED]` | 独立 `.appex` 扩展，支持系统桌面与通知中心课表微件 |
| **MCP AI Server** | Model Context Protocol | 自动化测试通过 | `[VERIFIED]` | 30 个标准工具覆盖课程、日程、待办、番茄专注、云同步与学期切换 |
| **ChatGPT 安全隧道** | Swift Native Subprocess | 进程与钥匙串测试通过 | `[VERIFIED]` | 管理 `tunnel-client` 进程，同时检查本地健康与云端控制平面，密钥存入 Keychain |
| **Android Client** | Jetpack Compose + Material 3（JSON 本地存储；Room 脚手架保留） | app 101 + adapter 2 项测试及 APK 构建 | `[VERIFIED]`（真机同步与平板布局待验收） | material3-window-size-class 自适应壳（底部导航/导航轨）、日程/学习/设置双栏、ViewModel + SavedStateHandle、Android 系统蓝配色、Build 55 ZIP/重复规则/ICS/同步/小组件语义回填；本地 build 29 预览包见 `dist/ClassFlow-Android-1.2.0-build29-preview.apk`（未 push/发布） |
| **Xiaomi Band 快应用** | Vela QuickApp (`.rpk`) | 规范校验通过 | `[VERIFIED]` | 目标为小米手环 9/10，硬件安装、查看与震动仍待真机验收 |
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
- **Android 自适应平板架构**：Material 3 WindowSizeClass 驱动紧凑底部导航、平板导航轨与宽屏双栏；日程为时间线 + 待办双栏，学习为专注 + 任务双栏，设置为手机分类进二级页 / 平板侧栏 + 内容；ViewModel 保留旋转与进程重建状态；
- **macOS 视觉层级 + Android 交互**：系统蓝 `#007AFF` / `#0A84FF`、卡片与文字对比度、课程/日程/学习/统计视觉对齐；保留 edge-to-edge、系统 Insets、ripple、拖拽 sheet 与预测式返回；
- **多尺寸桌面微件**：2×2 下节课、4×2 今日课表、4×4 全周时间轴网格，2×2 按真实时间推进并带 15 分钟回退刷新；
- **跨平台教务快速导入**：支持粘贴教务解析脚本、WakeUp 课程表 JSON、AISchedule 格式及 `.classflow` 备份包（v2/v1，严格 ZIP 校验）；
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

### v1.2.0 最新修订（macOS 2026-12-21 build 60 / CachyOS 2026-12-20 build 130 / Android build 29）

macOS 客户端已升级至 **v1.2.0 build 60**：本轮面向潜藏 Bug、性能/耗电/内存、UI 对比度与代码结构做了系统加固——通知计划增加内容签名，唤醒/周期/跨日刷新在计划未变化时跳过“清空全部 + 重新添加”系统通知，专注兜底通知 upsert 等待异步移除完成且即时通知使用独立请求标识避免被取消竞态误删；小组件当前时间线改用真实 entry 时间、优先保留刷新窗口内全部近邻 transitions、过期快照清空旧周课表、密集课程网格链接总数硬上限 36、区块布局移出 GeometryReader 并以按列二分查找替代 O(n²) 扫描、快照存储移除 `/tmp` 回退并限制 0600 权限和写入失败上报；MCP 周次改用与 App 一致的周一 `WeekCalculator` 且修正当前时区；组件深链按 occurrence 日期只生成目标教学周；隧道健康文件后台读取不阻塞主线程；学习页休息态点击任务“开始”会直接开启专注而不是启动休息计时；浮层转弹窗统一延迟关闭时序；课程卡片/提醒/菜单栏/暗色表头/浅色网格指导线改用 WCAG 相对亮度前景色并补全预设色对比度回归；同步页凭据新增防抖自动保存、显式“保存配置”按钮并支持清空后从钥匙串删除；统计缓存签名纳入完整记录分布，修复同总数但分布变化时图表不刷新。Core 端同步发布使用实际上传批次序号（上传期间新增操作不再被提前广播）、瞬时快照/列表读取失败不推进 peer 游标并下次重试、重启后检测持久化 sequence 领先并发布本地编辑快照；异常解析以 cancel/单次删除 > reschedule > room_change > makeup 的确定性优先级合并，未知/未来异常类型不再被误当作停课；ICS 导入解析 UTC `Z` 与 `TZID` 转换、忽略嵌套 VALARM 描述，导出按学期窗口生成含 DST 双偏移的 VTIMEZONE 并修复描述换行转义。同时包含 Build 59：修复切换周课表 (L) / 巨幕周表 (XL) 显示设置时设置页预览偶发回退成旧数据或示例课表的问题——预览现直接复用 `AppState.makeWidgetTimelinePayload` 的实时内存课表，不再从磁盘读取与异步写盘存在竞态的 `widget_data.json`，并在配置变更后强制刷新小组件快照；今日课程 (M) 保持原有左侧日期单列布局（未发布的 Build 58 双列实验设置已移除）。同时包含 Build 57 周课表 (L) 与巨幕周表 (XL) 的显示模式（智能双视图 / 仅课程 / 聚焦周表）和时间轴范围（智能适配 / 全天）可分别设置，设置页拆为两张独立卡片，旧版共享配置自动继承给 XL 并在保存后迁移；同时包含 Build 56 修复聚焦周表（focusedGrid）在巨幕 XL / 周表 L 卡在 WidgetKit 占位骨架的问题（时间线 entry 从最多 48 条降至短视界 ≤4 条，15 分钟刷新重建；高密度周表 >36 张卡时仅课程保留深链、日程静态绘制以降低归档开销）；同时包含 Build 55 的 Core 修复 ZIP CRC/严格解压与累计上限、Semester/CourseSchedule 解码越界、ICS 幽灵课表与时区偏移、workday/until_date 重复别名、SyncEngine 同 UUID 课时迁移；macOS 修复专注提醒取消竞态、Agenda 回到今日状态不同步、节次时间非法保存、云同步凭据跨驱动丢失与低对比度按钮；小组件优先列表不再夹带已结束条目、时间线覆盖次日早间并保留 15 分钟回退刷新。CachyOS / Arch Linux 已合入 Build 52–55 并更新至 **build 130**（本地已安装、尚未 push/发布；Build 55 Core 修复已移植：ZIP CRC/256MB 累计/4096 条上限、ICS 学期时区与非活跃周跳过、重复规则别名与 until_date、模型越界收敛、同 UUID 课时原位更新）：Widget 对齐紧凑头部、表头收紧、52/70pt 字号分档与 Smart XL 去重；`WidgetCard` 拆分为 Large/SmartXL/FocusedGrid/Medium/Small 五个视图组件并由 Loader 只实例化当前布局；Companion 分钟快照按 revision/日期缓存模板，分钟 tick 只重分区；托盘伴侣隐藏 5 分钟后卸载内容并回收；新增 macOS 风格毛玻璃材质——应用内 `FrostedMaterial` 对标签栏、课程 popover、周/快速操作弹层做实时背景模糊采样，独立窗口（托盘伴侣、提醒 HUD、专注胶囊）通过 `KWindowEffects` 请求 KWin 背景模糊；将统计页趋势图/环形图从 Canvas 改为 QML Shapes 并拆分为独立组件，修复懒加载下空白图表，移除 Canvas FBO；关闭的懒加载弹窗 60 秒后自动释放，固定材质不做实时重绘以保持空闲 0% CPU（build 92 修正 QML `palette` 属性覆盖告警；build 93 修正磨砂 tint 绘制层级；build 94 修复 KDE Wayland blur 探测假阴性、标签栏刷新时序、磨砂边框与空趋势折线，并新增关闭弹窗/非活跃页卸载的 GUI 回归测试；build 95 继续把统计指标卡/热力图、最近专注记录、日程 Hero 卡片拆成独立 QML 组件，并给学习页加载/卸载补回归测试；build 96 拆出待办清单与日程待办列组件，待办行改为 mac 风格的“标题+标签+到期日 / 第二行备注”，专注模式选中态改为浅蓝；build 97 拆出计时环、模式切换与日程课程行，并修复自定义 Repeater delegate 的 `modelData` 覆盖问题；build 98 拆出完整的 `StudyFocusClock`（目标选择、时长预设、引语、会话操作），`StudyFocusView` 进一步缩到 323 行；build 99 按 macOS 设置页对齐主题选项文案、去掉菜单栏图标多余副标题、把清空历史改成带描边的白色胶囊按钮，并收紧设置内容高度消除常驻滚动条；build 100 对齐通知设置页（系统权限/通知授权、去掉提醒行副标题）、为设置滚动条增加悬停/滚动时显示的自动隐藏模式；build 101 将设置「关于」页对齐 macOS（实际应用图标、平台/引擎/数据模式/协议信息卡、GitHub 与复制版本按钮、版权）；build 102 新增 `ProcessMemory.trim()`，在非活跃页、关闭弹窗和统计面板卸载后归还 glibc 堆页并减少 `Private_Dirty`；build 103 将设置页的 AI/日历/通知/关于四个标签拆成独立 QML 模块；build 104 继续将通用标签拆为 `SettingsGeneralTab.qml`，`SettingsDialog` 从 1362 行降到 260 行，六个设置标签全部独立成模块，测试覆盖全部标签加载；同时验证关闭设置弹窗后 60 秒卸载并 trim 能完整回收（测试中临时缩短至 15 秒）；build 105 在通知设置页加入真实的「打开系统通知设置」按钮，调用 KDE `systemsettings kcm_notifications`（缺失时禁用）；build 106 将云同步驱动选择改为 macOS 风格弹出选择器、AI 代码预览自动换行并隐藏横向滚动条，刷新 22/23/25 设置截图，并复测空闲 60 秒 CPU 约 0.0%、RSS 约 301MB；build 107 将主窗口日程/学习/课表及托盘伴侣弹窗的滚动条改为悬停或滚动时显示的自动隐藏模式，刷新 04/06 截图；build 108 将 `SlimScrollBar` 默认行为改为自动隐藏（覆盖所有剩余弹窗/表单），并刷新 10 托盘伴侣截图；build 109 将 AppState 分钟定时器改为对齐墙钟分钟的单次定时器，可见状态约每分钟 1 次唤醒（原 30 秒轮询），隐藏仍 15 分钟，空闲 60 秒复测 RSS 298,208 kB、CPU 约 0.017%；build 110 抽取 `nextMinuteDelayMs` 并新增 6 个边界断言（GUI CTest 53/53），同时用当前数据重拍 08 统计与 12 课程 popover；build 111 移除独立的 60 秒 QML 弹窗清理 Timer，改由 `AppState.minuteTick` 统一驱动，并在窗口隐藏时立即清理关闭的弹窗，空闲 60 秒复测 RSS 302,892 kB、CPU 约 0.017%，刷新 01 课表截图；build 112 增加测试专用短间隔，验证生产 QTimer 会重新排程（300ms 内至少 2 次 `minuteTick`）；build 113 通知设置页新增真实 KDE 状态：弹窗样式（D-Bus `Inhibited` / `plasmanotifyrc`）与系统提示音（KDE DND 静音标记），只读显示、不修改系统配置，24 号截图重拍；build 114 为 KDE DND 配置解析新增独立单测（GUI CTest 54/54），并重拍 50 最近专注记录截图；build 115 修复 WebDAV 模式仍显示 S3 Path-Style 行的串显问题，补齐 WebDAV 分区标题、mac 风格字段标签与输入框宽度，25 号截图改以 WebDAV 配置态重拍；build 116 将云同步页区块标题对齐 mac 参考（连接测试 / 自动同步），25 号截图再次更新；build 117 将托盘伴侣专注横幅抽出为 `CompanionFocusBanner.qml`，并修复「下一项/进行中」卡片副标题未计入高度导致与稍后区块重叠的问题；build 118 继续抽出 `CompanionNextCard.qml`（父文件 999→786 行），补齐抽离时遗漏的宽度绑定（专注进度条、标题省略、按钮右对齐），并为下一项卡片高度补自动回归测试，10 号截图在焦点会话下重拍；build 119 再抽出 `CompanionTimelineRow.qml` 并补 QML 解析测试，父文件降至 724 行；build 120 抽出 `CompanionFooter.qml` 并补组件测试，父文件降至 636 行，10 号截图在包含「进行中/下一项」的当前状态重拍；build 121 抽出 `CompanionOngoingCard.qml`（父文件降至 488 行），补齐抽离时丢失的宽度绑定并补组件测试；build 122 再抽出 `CompanionAllDayStrip.qml` 与 `CompanionEmptyState.qml`，父文件降至 396 行，补齐组件测试并稳定通知配置单测，10 号截图加入全天条目；build 123 再抽出 `CompanionCompletedSection.qml` 与 `CompanionLaterSection.qml`，父文件降至 241 行，组件测试覆盖展开后的行；build 124 进一步修复提醒 HUD 倒计时不刷新与副标题被 countdown 隐藏、日程待办补回 macOS 时长胶囊并修复窄宽溢出、学习页引语计时仅在可见专注页运行；ProcessMemory 改为等待 Loader 延迟删除后执行 QML GC + `malloc_trim`；Widget 改为本地墙钟分钟更新并由 60 秒轮询降为 5 分钟，午夜立即刷新；云同步新增持久化状态指纹，空闲同步不再递增序号或重写 snapshot/manifest；`CalendarEventProjector` 对开放重复日程跳过投影窗口之前的历史日期（计数型仍从原点计数），并修复 WebDAV collection 变体、S3 空前缀与通知状态 DBus 阻塞读取等潜在问题；build 125 完成 Widget 对齐与 Companion 缓存；build 126–127 为桌面小部件新增右键 `contextualActions`（智能双视图 / 仅课程 / 聚焦周表 / 时间轴）及 `--set-widget-display-mode` / `--set-widget-time-range` CLI 与独立设置 IPC，切换后立即刷新 `--widget-data`；build 128 按 macOS XL Smart 参考精修左侧今日列表 compact 字号/行高/状态胶囊，修复中文行高导致的网格标题与位置 footer 重叠；build 129 新增 `contentLayer` 卡片安全区修复左上「12月…」被圆角截断，Smart XL 左栏响应式、行 delegate 复用与今日切片缓存降低每分钟开销；build 130 将 Build 54–55 Core 修复移植到 Qt/C++ 并补 GUI 65 + Headless 44 项 CTest）。完整变更与对比参见 [发布说明](RELEASE_NOTES_v1.2.0.md) 与 [双端对齐清单](docs/CACHYOS_MACOS_PARITY.md)。

| 下载 | 版本与用途 |
| --- | --- |
| [macOS DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) | 1.2.0 build 60，Apple Silicon，macOS 15.8+ |
| [macOS UI 展示图库 ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip) | Build 60 全部 48 屏高分视觉截图与索引 |
| [CachyOS / Arch Linux `.pkg.tar.zst`](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-129-x86_64.pkg.tar.zst) | 1.2.0 build 129，Qt 6 + Kirigami 6 (`x86_64`) |
| [Android 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build28-preview.apk) | 1.2.0 build 28 预览，API 26+ |
| [Android 正式 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-android.apk) | 1.2.0，沿用已有开发签名 |
| [本地 Work / Codex 插件](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Local-Plugin-1.2.0.zip) | 插件 1.2.0，工具由已安装 App 提供 |
| [小米手环 RPK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.0.0-xiaomi-band.rpk) | 1.0.0，硬件功能待验收 |

校验文件见 [SHA256SUMS.txt](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/SHA256SUMS.txt)，同名附件也提供单独的 `.sha256` 文件。macOS 沿用本地开发签名，Android 预览包沿用已有开发签名。

> 本地已将 Android 预览推进到 **build 29**（`dist/ClassFlow-Android-1.2.0-build29-preview.apk`，未 push / 未发布 GitHub Release；真机布局与通知送达仍需 `[UNVERIFIED]` 实机验收）；GitHub Release 当前仍为 build 28。

`[VERIFIED]` 核心引擎 98 项、macOS 198 项（Build 60 Release + 嵌入式 `ClassFlowWidgets.appex` Mach-O 校验与深度签名通过）、Android app 101 项 + adapter 2 项、30 工具 MCP 协议校验与 48 屏视觉导出通过；CachyOS build 129 已推送并更新 Release，本地 build 130 已完成 GUI 65 + Headless 44 项 CTest、`.pkg.tar.zst` 打包验证并安装为 1.2.0-130（plasmashell 重启后 Applet-103 为 656×368；未 push/发布）。`[UNVERIFIED]` macOS 桌面小组件系统注册后的实机跨天交互、Android 真机通知送达及手环硬件验收仍需真机复核。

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
| 普通 ChatGPT 聊天 | macOS App + [接入说明](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-ChatGPT-Setup.md) | 安装官方 tunnel-client，在 App 的 AI / ChatGPT 设置填写 Tunnel ID 和专用运行密钥，再在 ChatGPT 添加同一 Tunnel 连接 |
| 本地 Work / Codex | macOS App + [本地插件包 1.2.0](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Local-Plugin-1.2.0.zip) | 解压插件包，在其目录运行 `bash scripts/install_mcp.sh`，新建本地会话选用插件 |
| 本地 Google Antigravity | macOS App | 添加 ClassFlow stdio MCP，见 [Antigravity 接入指南](docs/ANTIGRAVITY_INTEGRATION.md) |

本地插件包不等于普通云端聊天的连接方式，也不代表已上架 ChatGPT 官方公共目录。插件版本与 App 版本分别编号。详见 [简明接入说明](docs/CHATGPT_RELEASE_SETUP.md)。

---

## 7. 项目文档导航

新开 AI 对话时，复制 [项目接手提示词](docs/AI_HANDOFF_PROMPT.md)，并填写最后一行的具体任务。

- **桌面展示与双端对照图库**：[macOS Build 60 完整 48 屏 UI 视觉图库 (`docs/showcase/macos/`)](docs/showcase/macos/README.md)（随 Release 附带 `ClassFlow-1.2.0-macOS-Showcase.zip` 离线打包，供效果展示及 CachyOS 双端逐项对齐）。
- 🍏 [macOS 维护与架构开发手册 (MACOS_MAINTENANCE.md)](docs/MACOS_MAINTENANCE.md)
- 🐧 [CachyOS / Linux 维护手册 (LINUX_MAINTENANCE.md)](docs/LINUX_MAINTENANCE.md)
- 📘 [系统架构设计 (ARCHITECTURE.md)](docs/ARCHITECTURE.md)
- 🧠 [ChatGPT 与 AI 接管集成指南 (CHATGPT_INTEGRATION.md)](docs/CHATGPT_INTEGRATION.md)
- 📋 [跨平台测试计划与验收报告 (TEST_PLAN.md)](docs/TEST_PLAN.md)
- 📦 [版本发布记录 (RELEASE_NOTES_v1.2.0.md)](RELEASE_NOTES_v1.2.0.md)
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
