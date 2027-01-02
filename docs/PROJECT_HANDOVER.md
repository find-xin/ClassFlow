# ClassFlow 全局项目交付与交接清单 (Project Handover & Onboarding Manifest)

> **文档定位**：本文件专为新开启的 AI 协同对话、新接入的核心工程师或代码交接设计。阅读本文档后，任何 AI 或开发者均可**零延迟、全景掌控整个项目的工程规范、技术架构、核心业务模型、所有已完成功能、构建测试命令与后续待办事项**。

---

## 1. 项目基本信息与核心哲学 (Project Philosophy)

- **项目名称**：ClassFlow (课流)
- **项目定位**：高品质、开源、原生跨平台的现代化课程表与日程协同应用，涵盖 **macOS 桌面端**、**Android 移动端（含 HyperOS 深度适配）** 以及 **小米手环 / 穿戴设备轻量端**。
- **核心开发原则（Mandatory Tenets）**：
  1. **Native First**：拒绝低性能的通用 WebView 或跨端套壳。macOS 采用纯原生 Swift + SwiftUI + AppKit；Android 采用纯原生 Kotlin + Jetpack Compose + Material 3 + Glance。
  2. **Local First & Offline First**：本地持久化（macOS 为 SQLite/Local JSON，Android 为 Room/JSON Store）作为即时交互的单一真理源（Single Source of Truth），所有网络请求均为异步增量附加。
  3. **Bring Your Own Cloud (BYOC)**：尊重隐私，绝不强制官方 SaaS 中心化账户。支持用户自主配置 WebDAV、阿里云/AWS S3、七牛云 Kodo。
  4. **Clean Domain Separation**：课程（Course & Schedule）与通用日历日程（CalendarEvent）在领域层严格隔离；统一通过 `TimelineEngine` 投影为 `TimelineItem` / `Occurrence` 模型供日视图、周视图、桌面小组件消费。
  5. **Privacy & Security First**：云端 AK/SK 等敏感凭证严禁明文落地，分别采用 macOS Keychain 和 Android KeyStore / EncryptedSharedPreferences。
  6. **No Fake Implementations**：严禁伪造未经验证的系统特性（如使用 `WindowManager` 悬浮窗侵入式伪造小米超级小岛）。所有平台能力严格标记 `[VERIFIED]`、`[UNVERIFIED]`、`[BLOCKED]`。

---

## 2. 代码库拓扑与目录索引 (Codebase Architecture)

```
Schedule/
├── apps/
│   ├── macos/                     # macOS 原生应用 (Swift Package / SwiftUI / AppKit)
│   │   ├── Sources/
│   │   │   ├── App/              # ClassFlowApp 入口、AppState 全局响应式状态机
│   │   │   ├── Storage/          # LocalDatabase (JSON/SQLite)、AppSettings 用户配置模型
│   │   │   ├── UI/
│   │   │   │   ├── MainWindow/   # 课表主画布 (TimetableGridView)、日程瀑布 (TodayAgendaTimelineView)
│   │   │   │   │                 # 专注学习 (StudyFocusView)、热力图分析 (PomodoroStatisticsView)
│   │   │   │   ├── Settings/     # 卡片式偏好设置 (SettingsView)、课表外观与皮肤 (TimetableAppearanceSheet)
│   │   │   │   └── Components/   # 动态壁纸背景 (WallpaperBackgroundView)、周数选择矩阵等
│   │   │   └── Services/         # EventKitCalendarService、NotificationService、KeychainService
│   │   └── Tests/                # Swift Testing 自动化单元测试 (MacOSViewModelTests.swift)
│   ├── android/                   # Android 原生应用 (Gradle / Jetpack Compose / Glance)
│   │   ├── app/src/main/kotlin/org/classflow/
│   │   │   ├── ui/               # MainActivity, TimetableScreen, AgendaScreen, StudyScreen
│   │   │   ├── data/local/       # CourseDataManager (持久化), SettingsManager, WidgetDataManager
│   │   │   └── widgets/          # TimetableGlanceWidget, GlanceReceiver (桌面小组件系统)
│   │   └── hyperos-adapter/      # 小米 HyperOS 专用能力隔离适配模块
│   └── band-xiaomi/              # 小米手环 8/9 / Vela OS 轻量级表盘与快应用 (RPK)
├── packages/
│   ├── core-engine/              # Swift 核心计算引擎 (节次时间轴投影、冲突消歧、ICS 互导)
│   ├── schemas/                  # 全局领域协议 JSON Schema (course, schedule, semester, sync)
│   └── fixtures/                 # 跨平台一致性测试标准化测试用例集
├── scripts/                      # 构建工具集 (package_macos.sh 打包 DMG, 生成高清图标/矢量资源)
├── dist/                         # 最终制品分发目录 (.dmg, .apk, .rpk, .zip, SHA256SUMS.txt)
└── docs/                         # 架构蓝图与技术设计文档 (ARCHITECTURE, DATA_MODEL, SYNC_PROTOCOL 等)
```

---

## 3. 核心领域数据模型与统一接口 (Core Domain Models)

### (1) 领域隔离与统一投影
- **Course & CourseSchedule**：描述学期课程、教师、教室、周次模式（`WeekPattern`: 全部/单周/双周/自定义周矩阵）。
- **CalendarEvent**：描述带时间区间的日程或学习任务。
- **TimelineItem (统一投影)**：
  - 由 `TimelineEngine.project(...)` 统一生成。
  - 具备 `sourceType` (`.course` vs `.calendarEvent`)、`title`、`location`、`startSection`/`endSection`、`startTime`/`endTime`、`color`、`hasConflict`、`isCurrentWeek` 等字段。
  - 周视图、日视图、小组件均仅依赖 `TimelineItem`，彻底解耦数据源。

### (2) 数据持久化与单例统一
- **macOS**：`AppState` 托管 `LocalDatabase.DatabasePayload`，自动同步存储至 `Application Support/ClassFlow/database.json`。
- **Android**：由 `CourseDataManager` 统一管理 `courses.json`、`semesters.json`、`focus_records.json` 和 `daily_minutes.json`。所有课程与待办增删改查必须经由 `CourseDataManager`，自动触发 `WidgetDataManager.updateWidgetTimelineData(...)` 广播刷新 Glance 桌面小组件。

---

## 4. 关键已完成功能与最新设计细节 (Feature Completion State)

### (1) 课程视图与排版引擎 (Timetable Canvas)
- **无感融合壁纸**：底部导航栏、顶部表头、空白课表格子均为半透明或完全透明，壁纸全窗口无缝透出。
- **差异化重叠消歧策略（平台特性对齐）**：
  - **macOS 端**：保留类似 Google Calendar 的贪心列泳道分流（Greedy Column Allocation），同一节次若出现多门重叠课程，并排自适应排列，避免互相遮挡。
  - **Android 端**：采用**重叠聚类卡片堆叠 + 用户自主置顶**方案。当某节次出现多门重叠课程时，自动显示气泡角标（如 `2门重叠 ▾`）与物理层叠效果，点击弹出 `OverlapCoursePickerDialog`，允许用户手动选择置顶展示的课程卡片或查看详情，选择状态持久化存储于 `CourseDataManager`。
- **周视图 / 日视图无缝切换**：日视图拥有大字号、独立日程状态流；周视图支持动态隐藏周六/周日列。
- **课表外观与皮肤深度定制**：支持 6 款极光/星空/天空渐变预设、纯色模式、自定义本地图片壁纸；课程卡片文字对比度动态自适应（浅色卡片深色字、深色卡片浅色字）。
- **动态当前周计算**：基于当前学期 `startDate` 执行 ISO 规范周一基准对齐与动态教学校准计算，彻底消除静态硬编码。

### (2) 全量备份与跨平台互导服务 (Backup & Import/Export)
- **.classflow PKZip 容器标准**：macOS 与 Android 端均严格遵循标准 ZIP 容器归档与 `manifest.json` SHA-256 完整性哈希校验，完整打包 `semesters.json`、`courses.json`、`exceptions.json` 和 `settings.json`。
- **Android SAF (Storage Access Framework)**：接入系统原生文件选择器 (`ActivityResultContracts.OpenDocument` / `CreateDocument`)，杜绝假实现与 Mock Toast。
- **RFC 5545 iCalendar 标准互通**：支持生成与解析合规的 `.ics` 课表与日程文件，无缝衔接 Apple 日历、Google Calendar 与 Outlook。

### (3) 去中心化 BYOC 云同步协议 (Decentralized BYOC Protocol)
- **设备隔离日志与快照双向互通**：严格按照 `docs/SYNC_PROTOCOL.md` 规范，云端按 `devices/{deviceId}/` 隔离写入 append-only 操作日志及 `snapshots/snapshot.json`。
- **快照引导与字段兼容层**：`DeviceSnapshot` 模型提供 `calendarEvents` 与 `schedules` 别名双向兼容；macOS `SyncEngine` 遇到新 Peer 时优先读取 Snapshot 实现毫秒级快速引导，随后重放增量 Revisions。
- **Android 全量 Revisions 与 Exceptions 上报**：Android `FullSyncManager` 在 S3 与 WebDAV 同步时均写入 `revisions/{seq}_{uuid}.json` 操作日志，并完整持久化与同步 `exceptions`（调课/停课单次豁免）。
- **AWS SigV4 认证**：Android 端完整实现 `AWS4-HMAC-SHA256` 算法（`S3StorageProvider`），与 macOS `S3SignatureV4` 保持跨端互通。
- **macOS 缓存失效与单调递增版本**：`AppState` 采用全局单调递增 `dataVersion` 纪元计数器，并在所有数据突变处自动打点记录增量操作至 `SyncEngine`。

### (4) 双端高并发与渲染性能优化 (Performance Optimizations)
- **CoreEngine 日期格式化与算法降阶**：
  - `WeekCalculator`：采用 `NSLock` 保护的多时区 `DateFormatter` 实例池，彻底消除高频重复分配 `DateFormatter` 的 CPU 损耗。
  - `TimelineEngine`：在生成周投影时单次预计算该周 7 天的日期字符串，并复用于调课/补课排查，避免对每门课程每节次重复计算基准星期一。
  - `ConflictDetector`：先按 `date` 分组再检测节次重叠，将 $O(N^2)$ 的跨日期无效全量比较优化为各日期局部的低复杂度碰撞。
- **Android 渲染与重组抖动消除**：
  - `TimetableScreen`：使用 `remember(occurrences)` 缓存 `coursesByDay` 分组字典，杜绝每帧重新分配内存导致的卡片重组震荡。
  - `GoogleCalendarColorPicker`：引入 `ConcurrentHashMap` 颜色十六进制解析缓存，消除界面重绘时的重复色值字符串解析与异常处理。
  - **主线程 I/O 解耦**：`MainActivity` 中小组件数据保存 (`WidgetDataManager.saveAndUpdate`) 与专注历史落盘全面调度至 `Dispatchers.IO`。

### (5) 学习专注与番茄 ToDo (Study & Pomodoro Module)
- **双模计时**：支持经典番茄钟（25m/5m/15m）与自由正向心流计时。
- **24 周全学期 GitHub 风格热力图谱**：
  - macOS 端修复了 `@State private var cachedAnalytics` 缓存机制，实现 120Hz 丝滑悬浮预览，无掉帧。
  - Android 端引入 `StudyDateUtils`（`ThreadLocal` 缓存 `SimpleDateFormat`），消除循环 GC 抖动。
- **历史记录清理**：macOS 和 Android 端均已在“专注卡片”及“设置中心”提供【清空历史】功能。

### (6) 跨平台桌面与通知中心小组件 (Widgets)
- **macOS**：原生 WidgetKit Extension (`ClassFlowWidgets.appex`)，支持 Small、Medium、Large 尺寸，利用统一存储文件实现瞬时免重启刷新。
- **Android**：基于 `androidx.glance:glance-appwidget`，支持【日视图】与【周视图】。修复了深色模式跟随失效问题，移除了生硬的白色色块与非本周暗沉阴影。

---

## 5. 编译、验证与打包指令 (Build, Test & Packaging Guide)

### (1) macOS 端 (Swift 6.0 / macOS 14.0+)
- **运行单元测试**：
  ```bash
  cd packages/core-engine && swift test # 54 项测试全过
  cd ../../apps/macos && swift test    # 24 项测试全过
  ```
- **一键构建 Production Release 并生成 DMG 安装包**：
  ```bash
  ./scripts/package_macos.sh
  # 输出: dist/ClassFlow-1.0.0-macOS-arm64.dmg
  ```

### (2) Android 端 (JDK 17 / API 34+)
- **运行单元测试**：
  ```bash
  cd apps/android
  JAVA_HOME=/opt/homebrew/opt/openjdk@17 ./gradlew testDebugUnitTest # 全项单元测试通过
  ```
- **构建 Release / Debug APK 并同步至 dist**：
  ```bash
  cd apps/android
  JAVA_HOME=/opt/homebrew/opt/openjdk@17 ./gradlew assembleRelease
  cp app/build/outputs/apk/release/app-release.apk ../../dist/ClassFlow-1.0.0-android.apk
  ```

### (3) 校验和同步
```bash
cd dist
ls -1 ClassFlow-*.{apk,dmg,zip,rpk} | xargs shasum -a 256 > SHA256SUMS.txt
```

---

## 6. 当前状态标签与后续演进建议 (Status & Roadmap)

| 模块 / 特性 | 状态标签 | 现状与演进指引 |
| :--- | :--- | :--- |
| **macOS 主程序与课表引擎** | `[VERIFIED]` | 运行平稳，24 项单元测试通过，DMG 已发布至 `dist/` |
| **macOS WidgetKit Extension** | `[VERIFIED]` | 已嵌入 `.app/Contents/PlugIns`，支持日程全量投影与过期物理时钟过滤 |
| **日程/待办重复机制与生效周次解耦** | `[VERIFIED]` | 双端中英文频次归一化互通，周频次与周次矩阵彻底解耦，按周次重复精准生效 |
| **统一事项管理（实体管理）** | `[VERIFIED]` | 课程、日程、待办三合一检索、查看、编辑与删除，消除了旧版仅可删不可改问题 |
| **Android 课表与本地数据同步** | `[VERIFIED]` | `CourseDataManager` 与 Glance 小组件双向联动无延迟，日程事件全量投影就绪 |
| **跨端 .classflow 容器与 ICS** | `[VERIFIED]` | 跨端 SHA-256 完整性校验与 RFC 5545 互导双向通过自动化测试 |
| **BYOC 全模块多端云同步 (WebDAV/S3)** | `[VERIFIED]` | 覆盖课表、待办番茄、专注统计、作息模板全模块；快照无条件归档与增量同步均验证通过 |
| **小米 HyperOS 超级小岛** | `[BLOCKED]` | 依赖小米开放平台场景资质白名单，严禁使用悬浮窗假冒 |

---

## 7. 新对话 AI 接盘指令模板 (Copy & Paste Prompt)

打开全新 AI 对话时，直接复制下面这段即可（不要粘贴旧对话的 compact 摘要，里面有过时状态和中间过程）：

```markdown
你好，继续开发开源跨平台课表与日程应用【ClassFlow (课流)】，工作目录 /home/findxin/项目/ClassFlow（Linux / CachyOS）。

开工先读：
1. AGENTS.md（工程规范、CachyOS 目录映射、打包要求）
2. docs/PROJECT_HANDOVER.md（重点看 build 88–133 与 Android build 91 记录）
3. docs/CACHYOS_MACOS_PARITY.md 的 13.5–13.20 节
4. `git log -1 --oneline`、`git status --short`：当前应为三端发布提交（CachyOS build 133 + Android build 91，已合入上游 macOS build 61）；若有未提交改动先阅读再动

当前状态（2026-12-21）：
- 三端最新：macOS 为上游 **build 61**（Core 119/119、macOS 211/211，DMG/ZIP/Showcase 已更新 Release）；CachyOS build **133** 已移植上游 Build 54–61 Core 修复并推送发布（GUI 78/78 + Headless 57/57）；Android build **91** 已完成平板 48 屏逐项对齐、四类 Glance 小组件、通知分区、Keystore 凭据与 Core 语义对齐并推送发布（app 182 + adapter 2 单元测试通过，Y900 11 横屏真机安装核对）。历史迭代见 `docs/ANDROID_MACOS_PARITY.md`、`docs/CACHYOS_MACOS_PARITY.md` 与文末记录。 本地工作区另有 Android build 92–96 预览（build 92 窄窗周课表横向滚动；build 93 第一轮深度审计；build 94 第二轮审计 + R8 精简；build 95–96 落地 CachyOS build 134 跨端审计指出的 9 项 Android 问题并完成逐页真机验收，修复偏好设置标签滚动残留；app 222 + adapter 2 单测通过，Y900 已安装 build 96），尚未 commit/push/发布 Release。 随后 build 97 第三轮深度审计与平板精修、build 98 时区统一/局部刷新/触控与自由窗口键盘复验见文末（app 229 + adapter 2 单测通过，Y900 已装 build 98），仍未 commit/push/发布。
- 当前已安装 classflow **1.2.0-133**；最新包 `dist/classflow-1.2.0-133-x86_64.pkg.tar.zst`，SHA-256 `a2487e395e7d5fd63859929903c715224096a93e10e64c062359a7214fd5cf7d`（5,212,818 字节）。本机已推送 `main` 并更新 GitHub Release `v1.2.0`。
- GUI CTest 78/78、headless CTest 57/57 通过（build 133）；qmllint、qml6 离屏（656×336 / 656×368 / 656×320 / 648×308 / 648×648 / 656×432 smart / 560×274 / 715×354 / 364×382 / 364×170 / 170×170）、包内 --widget-data / MCP 校验通过。build 89 起另用隔离实例真机截图验证主窗口弹出层/伴侣/学习记录/设置/日程/课表。build 90 增加 KWin `ScreenShot2` 窗口抓取流程（可绕过活动窗口限制并按窗口 UUID 抓取，不含标题栏）。build 91–125 起 `FrostedMaterial` 负责应用内背景模糊，`WindowEffects`（KWindowEffects）负责独立窗口的 KWin 背景模糊。
- 桌面 Plasma applet（Applet-103）当前 656×368 逻辑像素（屏幕逻辑 2048×1152、scale 1.25，物理 820×460），显示模式值由数据库 `widgetWeekDisplayMode` 决定（当前 smart）；build 128–129 精修 Smart XL 排版、网格卡片行高与卡片圆角安全区（contentLayer）；横向宽高比 ≥1.25 使用完整 08:00 时刻轴与起止时间，方形 648×648 才走 dense Large。build 88/89 未改动该几何；build 127 重启 plasmashell 后保持 656×368。
- Widget 数据已预载 14 天：WidgetDataFormatter 输出 nextWeekNumber / nextWeekSchedule；WidgetCard.effectiveData 在本地午夜按缓存的周表跨日/跨周翻转，main.qml 的午夜 Timer 只递增 clockTick，本地分钟 Timer 更新倒计时；数据拉取为 5 分钟一次。
- build 124 额外完成：提醒 HUD 倒计时/副标题修复、日程待办时长胶囊、Widget 本地分钟时钟 + 5 分钟拉取、ProcessMemory 延迟 GC、云同步空闲写放大修复、开放重复日程窗口跳过、DBus 异步读取与 WebDAV/S3 边界修复。
- build 126–127 为桌面小部件新增右键 `contextualActions`（智能双视图/仅课程/聚焦周表/时间轴）与 `--set-widget-display-mode`/`--set-widget-time-range` CLI、独立 `classflow-widget-settings.sock` IPC（旧主程序回退直写 DB）及命令完成后即时 `--widget-data` 刷新；WidgetDialog 说明修正为 5 分钟轮询。
- build 125 合并上游 macOS Build 52–53：Widget 单行紧凑头部、日/月表头收紧、52/70pt 高卡片字号分档、Smart XL 去重头部、Large/XL 智能列表收紧；`WidgetCard` 拆成五个视图组件并用 Loader 只实例化当前布局；Companion 分钟快照按 `MenuBarDayTemplate` 缓存、选中日议程模型缓存、托盘伴侣隐藏 5 分钟卸载内容；详见下方 build 125 段。
- 已移植：Build 50 widget 自适应排版（gridCardTypography 1–9 行动态行数、footer 让位标题、窄 lane 隐藏文字、Inter 字体随包）、Build 51 课程优先通知过滤（TimelineItemOverlap.h / CourseEventConflictResolver.h）、SyncEngine 上传批次快照、ZipArchive 128MB 上限 + 129MB 回归测试、footer 阈值 / deepShade / 2.5pt 事件条等 macOS 视觉细节；build 88 按 macOS 参考对齐 7 日网格留白、去竖向表格线、4pt 轴间距与首尾时刻线；build 89 修正课程详情 popover 箭头方向与锚点、伴侣页脚/字体/间距、学习页最近专注记录、课表/日程/设置字号与卡片圆角；build 90 按 macOS 参考对齐强调色、卡片配色/描边/文字对比度、热力图/趋势/环形图配色、设置窗口背景与日程星期胶囊；build 91–94 新增毛玻璃材质、QML 趋势/环形图组件、懒加载弹窗关闭后释放，并把固定材质改为懒刷新以保持空闲 CPU 0%；build 92 修正 QML `palette` 覆盖告警；build 93 修正磨砂 tint 层级；build 94 修复 KDE Wayland blur 探测假阴性、标签栏刷新时序、磨砂边框与空趋势折线，并新增关闭弹窗/非活跃页卸载的 GUI 回归测试；build 95 拆分 `StudyMetricCards`、`StudyHeatmapCard`、`StudyRecentRecordsCard`、`AgendaHeroCard`，并把学习页加载/卸载纳入回归测试；build 96 拆分 `StudyTaskListCard`、`AgendaTaskPanel`，待办行按 mac 参考重排（标题/标签/到期日第一行，备注第二行），专注模式选中态改为浅蓝；build 97 拆出 `FocusRing`、`FocusModeSelector`、`AgendaClassRow`，并修复自定义 Repeater delegate 的 `modelData` 被组件属性遮蔽问题；build 98 拆出 `StudyFocusClock`（目标选择/时长预设/引语/会话操作），`StudyFocusView` 降到 323 行；build 99 设置页按 macOS 对齐（主题选项文案、移除菜单栏图标副标题、清空历史描边胶囊、消除常驻滚动条）；build 100 对齐通知设置页（系统权限/通知授权、去掉提醒行副标题），设置滚动条改为悬停或滚动时显示；build 101 设置「关于」页对齐 macOS（实际应用图标、信息卡、GitHub/复制版本按钮、版权）；build 102 新增 `ProcessMemory` QML 单例，在卸载页面/关闭弹窗/统计面板后调用 glibc `malloc_trim(0)` 归还堆内存；build 103 将设置页 AI/日历/通知/关于四个标签拆成独立 QML 模块；build 104 再拆出通用设置标签，`SettingsDialog` 精简到 260 行，并实测关闭设置窗口后的惰性卸载与 trim 回收；build 105 将通知设置页的「打开系统通知设置」接到 KDE `systemsettings kcm_notifications`；build 106 对齐云同步驱动选择器、改善 AI 代码预览换行，并复测空闲 CPU/RSS；build 107 将主内容与托盘伴侣滚动条改为自动隐藏；build 108 把 `SlimScrollBar` 默认改为自动隐藏，覆盖剩余弹窗与表单，并刷新 10 伴侣截图；build 109 将分钟定时器对齐墙钟分钟，减少可见空闲唤醒；build 110 为分钟延迟抽取纯函数并补 6 个边界测试，同时刷新 08/12 截图；build 111 移除 60 秒 QML 清理 Timer，改由 `minuteTick` 驱动；build 112 通过短间隔测试钩子验证 QTimer 重新排程；build 113 通知设置页读取真实 KDE 通知/声音状态；build 114 为 DND 配置解析补测试并刷新 50 截图；build 115 清理 WebDAV/S3 串显并重拍 25；build 116 对齐云同步页区块标题；build 117 抽出伴侣专注横幅并修复卡片副标题高度；build 118 抽出下一项卡片、补齐宽度绑定并新增高度回归测试；build 119 抽出时间线行组件并补 QML 解析测试；build 120 抽出底栏组件并改善测试临时目录冲突；build 121 抽出进行中卡片并补齐宽度绑定；build 122 抽出全天条目/空状态组件并稳定通知配置单测；build 123 抽出完成/稍后列表组件。

环境约定（重要）：
- 构建：cd apps/cachyos && cmake -S . -B build && cmake --build build -j$(nproc)；系统 Kirigami 已升到 6.33，旧 build 目录链接失败时先重新 cmake 配置；headless 用 build-headless。
- 打包：仓库根目录 bash scripts/package_cachyos.sh；构建号在 dist/.cachyos_build_number（当前 129）；结束后 dist/ 只保留 build 64 和最新版。
- 更新免密：sudo -n /usr/local/bin/classflow-update（先校验相邻 .sha256 再 pacman -U --noconfirm）。
- 重启桌面：kquitapp6 plasmashell; sleep 2; nohup plasmashell >/tmp/opencode/plasmashell.log 2>&1 &，再 grep "Applet-103" ~/.config/plasma-org.kde.plasma.desktop-appletsrc 确认几何（当前 656×368）。
- 已授权：构建、本机安装、重启 plasmashell、验证；本轮另获授权推送 `origin/main` 并更新 GitHub Release `v1.2.0`（已完成）。后续新增发布仍需用户明确指令。用户不想反复输密码，也不要询问密码。
- 不要让用户删除重加桌面 widget。
- 改完后的默认流程：测试通过 → 打包 → 免密安装 → 重启 → 离屏/真机截图验证 → 同步文档（README、docs/PROJECT_HANDOVER.md、docs/CACHYOS_MACOS_PARITY.md、docs/showcase/cachyos-2026-12-13/README.md 与截图）。
- 真机视觉验证技巧（不打扰用户实例）：复制 `~/.local/share/classflow/database.json` 到临时 `XDG_DATA_HOME/classflow/`，把 `XDG_RUNTIME_DIR` 指向含 `wayland-1` 软链的临时目录；用 `build/classflow --open-tab study|schedule|timetable`、`--open-item <occurrence-id>` 切换页面/弹出 popover。活动窗口截图 `spectacle -b -n -a -o out.png` 会受焦点/锁屏影响；更可靠的是 KWin 脚本列出该 PID 的 `internalId` 后用 `org.kde.KWin.ScreenShot2.CaptureWindow`（经 Gio `UnixFDList` 传管道）按窗口抓取，再用 `workspace.activeWindow = w` 激活窗口。为避免 tab 切换动画未完成，截图前建议把隔离数据库 `settings.selectedTab` 设为目标 tab 再启动，而不是运行时切换。托盘伴侣用 SNI `Activate`（`:1.xxxx /StatusNotifierItem`），设置窗口用该 SNI 的 `/MenuBar` DBusMenu id 3。

视觉目标与用户偏好：
- Plasma widget 要尽量贴近 macOS 小组件的 Small / Medium / Large / XL 四个 family；用户参考截图在 ~/.config/QQ/nt_qq_eba975cde56ffc381169d193ba762a60/nt_data/Pic/2026-12/Thumb/。
- widget 最新对照：docs/showcase/cachyos-2026-12-13/49c_reference_vs_plasma.png（648×308 macOS 参考 vs 离屏）；49b 为 build 125 656×320 离屏渲染，49d 为 656×368，49e 为 Smart XL 656×432，49f 为 build 125 656×336 离屏渲染；当前 Applet 几何 656×368。
- 主窗口最新对照（build 91–125）：`01_timetable_week_light.png`、`04_agenda_today_light.png`、`06_study_focus_light.png`、`08_study_statistics_light.png`、`12_course_detail_popover.png`、`20_settings_general.png`（01/04/06/08/12 已刷新：毛玻璃标签栏、新 QML 统计图表、磨砂 popover；08/12 在 build 110 再次更新；01 在 build 111 刷新）；`50_recent_focus_records.png` 已更新到 build 114 的当前卡片；10 在 build 123 以焦点会话重拍（含完整进度条、右对齐按钮、进行中专注胶囊、全天条目与进行中/下一项卡片），04/06 在 build 107 更新为隐藏滚动条，设置 20/22/23/24/25/26 均已更新到当前窗口（24 在 build 113 刷新，25 在 build 116 以 WebDAV 配置态刷新），22/23/25 的页面功能集仍与 mac 不同；build 124 新增 04b 日程待办时长胶囊与 16b 提醒 HUD 副标题离屏截图；build 125 更新 Widget 49b/49d 并新增 49e/49f；build 126–127 无新截图（仅交互/菜单与 CLI）；build 128 新增 49g Smart XL 656×368 离屏截图，build 129 刷新 49g 与 49e。
- 用户反复反馈目前偏“基础显示”，并自 2026-12-15 起要求整窗逐屏对照 macOS 截图（已点名课程页 popover 箭头、托盘伴侣页脚、学习页最近专注记录）；继续只调排版/间距/颜色/字体渲染，不要推翻 7 日 focusedGrid 布局方向，也不要恢复 5 日/议程替代（仅 <520×250 才回退 compactAgenda）。
- 改 QML 后跑 qmllint -I /usr/lib/qt6/qml，并用离屏 QML 在 648×308 等尺寸截图自查；widget 翻转逻辑可跑 ctest -R WidgetRolloverQmlTest。

已知限制：
- WidgetKit 毛玻璃材质、SF/PingFang 字体、固定 family 行为无法在 Plasma 完全复刻。
- WebDAV 已有本地严格 HTTP 回环测试（Basic Auth / 409 递归 MKCOL / PUT 重试 / PROPFIND），真实第三方 WebDAV 服务器仍未验证。
- 菜单栏关闭态空视图、SyncEngine 三模块拆分仍未移植；跨午夜翻转已改为预载数据本地切换。
- 2026-12-15 验证 build 90 时用户会话一度锁定，08/12 未及时重拍；build 91–123 已解锁并重拍 08/12，08 的图表在懒加载/启动参数路径下均正常。
- 关闭弹窗/非活跃页面卸载逻辑：GUI 测试已覆盖“打开设置→关闭→unloadClosedLazyDialogs→item 为空”和“切到日程→切回→unloadInactivePages→agenda Loader 清空→再切回可重新加载”；build 100 无 trim 实测非活跃页 5 分钟卸载后 RSS 从 373,680 kB 回落至 303,404 kB（PSS 273,273→237,490 kB），但 `Private_Dirty` 未明显下降；build 102 增加 `ProcessMemory.trim()`，30 秒临时 Timer 验证中 `Private_Dirty` 163,808→135,220 kB、RSS 365,924→331,860 kB，`malloc_trim` 返回 true；build 104 用临时 15 秒弹窗卸载 Timer 验证关闭设置窗口后 RSS 323,404→301,768 kB、`Private_Dirty` 131,120→115,648 kB（正式仍 60 秒）。剩余 Qt/QML 缓存仍使页面卸载后的私有内存高于启动约 18MB。
- 应用内磨砂材质是打开时快照（`liveBackdrop: false`），popover 打开期间背后内容滚动不会实时更新；这是为功耗做的取舍。
- 桌面 Widget 卡面仍为不透明材质；Plasma 小组件内部毛玻璃未做（需 Plasma 主题/合成器配合）。

接下来可做的事（按优先级）：
1. 继续按 macOS 48 屏参考逐页复查主窗口（build 89 已修课程 popover、伴侣、最近专注记录、日程/设置/课表排版；build 90 按颜色专项对齐系统蓝/热力图/环形图/卡片对比度）；等待用户对剩余页面的具体反馈。
2. 对 widget 做不同字体/缩放下的截图回归。
3. 真实第三方 WebDAV 服务器兼容性验证。
4. 若继续对齐上游，先 fetch 最新 origin/main，再按 13.5–13.16 的映射增量移植。

请先读上述文档并核对仓库当前状态，简要复述你的理解和计划，不要立即改代码。
```

### ChatGPT 接入修复（2026-10-21）

本地 Work/Codex 与普通 ChatGPT 云端聊天使用不同连接路径，共用 23 项 Swift MCP 工具。
新增 App 端命令确认执行器、日程/待办修改、可持久化的真实专注计时与暂停/继续；
修复课表配置 ID 被任务覆盖、同步操作遗漏、安装失败被隐藏及凭据明文存储。
接入步骤和独立验收要求见 [CHATGPT_INTEGRATION.md](CHATGPT_INTEGRATION.md)。
云端验收需用户的隧道授权及运行凭据，未实际完成目标聊天调用前不得记为已验证。

### App 内隧道设置（2026-10-21）

设置 → AI / ChatGPT 新增 ChatGPT 聊天接管：Tunnel ID、Keychain 运行密钥、客户端路径、
手动启停、就绪状态和默认关闭的随 App 启动开关。TunnelManager 管理官方客户端，
退出时清理自有进程；外部终端连接需用户 Ctrl+C 停止一次。单独私有 profile，不改
旧终端配置，不导入其进程凭据。新增 12 项生命周期与安全测试；App 内保存密钥后的
真实云端调用仍需单独验收。

### AI 设置页精简（2026-10-21）

按用户要求移除宣传信息、客户端配置复制/写入入口、工具清单、指令示例及 OpenAPI 导出入口；
页面仅保留原生隧道连接设置。删除对应未使用的 UI 辅助方法，不修改 MCP 工具、已安装插件、
隧道生命周期或已有连接配置。高级接入步骤继续保留在 CHATGPT_INTEGRATION.md。

`[VERIFIED]` 精简版 Release 已安装并通过签名校验，56 项 macOS 测试及安装版 23 项 MCP 协议检查通过。
修正连接诊断测试被周期性就绪消息覆盖的断言时序，仅调整测试隔离条件，未修改运行时逻辑。
用户完成系统钥匙串授权后，已实际核对安装版页面仅保留连接设置，高级选项默认收起；自动启用保持开启，App 托管隧道自动恢复就绪。

### ChatGPT Release 附件（2026-10-21）

新增明确文件清单的可复现插件打包脚本、独立用户接入说明及安装包测试；Release 工作流自动附带插件 ZIP、说明和 SHA-256，重跑保留已有 Release。修正文档中 URL/Actions 与本地插件适用入口的混淆。发布版 macOS ZIP 的 SHA-256 与在线附件一致，并实际通过 23 项 MCP 工具协议检查。

### 纯净版 Release 与线上发布（2026-10-21）

`[VERIFIED]` 彻底清空所有平台首启预置课程、日程、待办、专注历史及虚构图谱，默认仅保留标准 12 节作息网格骨架；彻底置空 S3/WebDAV 默认云端地址与区域代号（转为浅灰 Placeholder 提示），确保用户下载获得绝对纯净的应用。
`[VERIFIED]` 源码及 Release v1.0.0 标签已成功推送到远程仓库，通过 GitHub Actions 自动化工作流已在线发布最新的干净版本 DMG、ZIP、APK、RPK、本地插件包及 SHA256SUMS.txt 校验清单。全部 15 项 Release 线上附件哈希经 API 实测核验一致。

### Batch calendar import (2026-10-21)

Added import_calendar_events, tool 24: 1-500 rows, full validation, atomic save, occurrence deduplication, dry-run and persistent replay receipts. Old databases decode without the optional local receipt field. AppState preserves receipts; BYOC and backup do not include them. Refresh ChatGPT tool discovery after installing the updated App. Platform tool quotas cannot be increased by ClassFlow.

[VERIFIED] 66 macOS tests and 24-tool installed-release protocol smoke checks passed; three portable plugin packaging checks passed. Updated Release installed with a pre-update App/database backup. After user completed native Keychain authorization, a real App-executed batch preview confirmed the expected duplicate/new counts, then a single commit inserted 223 events. A separate read verified 258 unique occurrences matching the prepared source manifest and all 35 prior records unchanged. Google Calendar was read only; no Google writes were issued. Cloud-chat discovery of tool 24 still needs a connection refresh. Migration source and prepared request are private local application-support files, excluded from the repository.

## 2026-10-22: Complete editing contract (MCP v1.2, 28 tools)

[VERIFIED] Added get_editing_context (paginated, credential-free), manage_course_schedule, batch_edit_items (1–100 sequential edits in a private staging database, atomic rollback, dry-run and stable batch replay), and reset_focus_timer. Existing tools retain their names and now expose complete course/schedule, CalendarEvent and PomodoroTask editing schemas with unknown-field/type validation. Course metadata, multiple slots, slot teacher/room, precise time or sections, arbitrary week selections, scoped reschedule/cancel/delete/restore, calendar recurrence/reminder/end conditions/scoped detachment and future splitting, task linkage/start/deadline/precise minutes/repeat rules, and three real focus modes are covered. The original 500-row occurrence import remains available.

[VERIFIED] Shared CalendarEventProjector handles count termination, custom days/weeks, monthly/biweekly recurrence, multi-day clipping and optional section binding. Native Mac views, MCP reads, widget generation and reminder planning share it. Schedule mutation fixes retain custom times on future splits and place moved lessons on the correct date. Completing a repeating task generates a stable-ID successor without duplicating focus statistics. Focus sessions may retain optional course name/ID and classroom; count-up/countdown do not invent completed pomodoros.

[VERIFIED] Android codecs preserve timeMode, alertMinutesBefore, intervalWeeks and task courseId; full snapshots use complete codecs instead of dropping recurrence/deadline fields. Android projection matches count/day clipping/section binding and projects rescheduled arrivals across weeks. This does not provide a remote Android process controller: the MCP executor and active focus session remain on the Mac.

[VERIFIED] Source validation: 75 macOS tests, 62 core tests, 46 Android unit tests, 3 portable plugin-kit tests, and the real debug executable's 28-tool protocol smoke check passed. Tests use private temporary data. The local plugin kit is version 1.2.0. No GitHub Release publication is implied by generating the local kit.

[UNVERIFIED] Actual system notification delivery requires notification authorization; Android physical-device BYOC/notification delivery and refreshed ChatGPT cloud discovery require separate runtime checks. Reminders use UNUserNotificationCenter and a bounded rolling queue, not a simulated success. Single-occurrence course exceptions support target date, sections and classroom; precise-time changes use slot edits or future rule splits, matching the native sheet. Rich text, four-quadrant task priority, arbitrary settings/backup/system permission control must not be claimed: the native models have text notes and three priority values. See CHATGPT_INTEGRATION.md for the exact contract and refresh steps.

[VERIFIED] Installation/runtime follow-up: release build completed, staged and installed App passed strict deep signature verification and the real 28-tool stdio protocol smoke check. Native installed App reopened to the existing timetable. Its actual App executor returned paginated editing context with 258 events and completed batch_edit_items dry-run successfully; database bytes before/after those runtime checks were identical, and a final per-UUID comparison confirmed the pre-install inventory and every business field were unchanged (4 courses, 258 events, 0 tasks, 5 exceptions). App startup reordered the course array, so the final preservation check compares entities by UUID rather than relying on array-sensitive hashes. Prior App and database were preserved in a private local backup directory. Installed MCP reports version 1.2.0. Existing cloud connection still needs user-performed tool refresh; no browser was controlled and this change was not published to GitHub Releases.

## 2026-10-22: Cloud discovery refreshed

[VERIFIED] At the user's request, refreshed the existing Classflow custom MCP connection from ChatGPT's plugin settings. The cloud plugin's own tool inspector now shows Write 21 + Read 7 = 28 tools, including get_editing_context, manage_course_schedule, batch_edit_items and reset_focus_timer, and the expanded calendar editing descriptions. This supersedes the previous pending cloud-metadata-refresh note. No course/calendar/task data or plugin permission mode was changed by the refresh.

## 2026-10-22: Timetable long titles use available card height

[VERIFIED] CourseCardView no longer caps titles at two lines on cards at least 55 points tall. SwiftUI wraps within the available card height; compact cards retain one line. The existing long research-event titles now display completely across three lines in the installed Mac App, verified against the same native timetable before/after. The Release build, deep strict signature verification and installed 28-tool protocol smoke check passed. Per-UUID business records, including all 258 calendar events, were unchanged. Previous App and database were backed up locally. This is a presentation-only change; no new domain tests were added.

## 2026-10-22: v1.2.0 release preparation

Core/App and local plugin versions are 1.2.0; Android versionCode and macOS bundle build number are 2. The macOS packager derives filenames and bundle versions from ClassFlowVersion, preserves symlinks in ZIPs, targets macOS 15.8, and supports CLASSFLOW_SKIP_INSTALL=1 for packaging without replacing a running installation. The release workflow reads the unchanged band's own 1.0.0 version instead of relabeling old band artifacts as a new build. Android release APK was rebuilt and its signing certificate matches the previous release. See RELEASE_NOTES_v1.2.0.md for verified behavior and runtime limitations.

[VERIFIED] v1.2.0 release artifacts rebuilt: macOS App/Widget bundles report 1.2.0 (2), ZIP preserves the MCP symlink, both the bundle and ZIP-extracted executable pass strict signing and the 28-tool protocol check, and the DMG verifies successfully. Re-ran 62 core and 75 macOS tests, 46 Android unit tests with assembleRelease, 5 foundation suites and 3 portable plugin-package tests. README download hashes and the release checksum manifest are generated from these artifacts. Publishing uses the repository's existing GitHub Actions release workflow.


### 隧道代理与真实连通性修复（2026-10-22）

[VERIFIED] 77 项 macOS 测试通过。GUI 启动的隧道继承 macOS 静态 HTTPS / SOCKS 代理（显式代理环境变量优先），通过 env 引用传给 control-plane.http-proxy，不在命令行或配置文件中保存代理凭据。就绪探针改为同时检查本地 ready 与控制平面 status=ok，覆盖本地 ready=true、云端连续 timeout 的假就绪场景。PAC 解析未实现。

[VERIFIED] 修复安装后，实际云端 ClassFlow get_status 调用成功；control-plane、proxy、MCP 均为ok，轮询失败计数为0。本地 stdio 协议28项工具通过检查。


### MCP 批量扩容与事务性能（2026-10-22，v1.2.0 build 4）

[VERIFIED] 84项macOS测试、62项核心测试通过；新增独立临时数据库测试覆盖5000项删除、1000项混合编辑、2000条导入、选择器隔离、预检不写、整批回滚、提交后新实体不被旧批次重放误删、课程/时段/异常墓碑和App同步日志。开发环境并行测试实测：5000项删除约0.33秒，1000项混合编辑约0.53秒，App执行258项删除含日志与UI刷新约0.54秒；这些不是云端端到端耗时保证。

batch_edit_items保留原名及旧回执兼容，operations扩到1000；新增selection+action+changes一次处理最多5000个实体/完整系列，避免LLM列全量UUID再逐条调用。日程导入2000条、查询1000/页及过滤。无新工具名称。LocalDatabase仅为自动化增加显式内存工作区，最终业务数据与同步元数据一次原子持久化，本地数据库仍是唯一真理源。App变更对比用UUID索引，去除重复微件刷新，待办/专注不重排无关课表与日程通知。selection的日期范围是实体基础开始日期（待办截止/开始日期），不是循环实例；实例级作用域仍用operations。系统代理和云端配额边界见集成说明。

[VERIFIED] 发布前安装版为1.2.0 (4)，28项工具协议、App/Widget签名、ZIP解压与符号链接、DMG完整性检查通过。实际安装版选择器预检一次匹配170条日程，本地App通道约0.07秒，数据库字节保持一致；更新前后课程、日程、任务、异常与专注记录按UUID完全一致。隧道控制平面与代理均为ok；无真实删除测试。

### 日程投影性能与职责整理（2026-10-22，未发布源码变更）

[VERIFIED] 拆分 CalendarEventRecurrence（重复规则与日期枚举）和 CalendarEventProjector（周范围裁剪与 TimelineItem 构造），新增批量 project(events:semester:week:exceptions:)；保留原单项接口。每批复用日期格式器、周边界及异常索引，重复异常仍取首项。跨天实例只遍历本周可见部分；重复次数仍从系列原点计算，不承诺历史重复枚举为常数时间。

[VERIFIED] macOS 课表、微件与深链切换采用批量投影；MCP 课表查询/微件构建复用同一 payload，移除逐日程完整数据库读取。日期缓存与事项缓存使用独立周次/学期标记，防止切周缓存误命中；缓存命中前不再筛选课程，微件复用日期格式器并一次按星期分组。持久化格式、MCP Schema 与 Android 代码未修改。

[VERIFIED] 本轮实际运行：核心67项、macOS86项、debug可执行文件28工具协议检查、Foundation 5组及插件打包3项通过。新增测试覆盖批量顺序/UUID/异常隔离、首条异常优先、次数结束后的跨周尾段、夏令时/午夜结束、并发隔离、长跨天裁剪、500项查询数据库字节不变和切周缓存。

[VERIFIED] 同机Debug隔离单次样本：500项日程的queryTimetable从2.560秒降到0.105秒；20条2010年至2026年长跨天日程的周投影从0.454秒降到0.009秒（输出均为60个可见日片段）。基线为本轮修改前95361c6源码加同一测试数据；新投影调用改用批量入口。耗时不含编译，无时间阈值断言，不代表统计基准、Release性能或云端端到端保证。可用以下命令复测：

```bash
swift test --package-path apps/macos --filter largeTimetableQuery
swift test --package-path packages/core-engine --filter longSpan
```

[UNVERIFIED] 本轮未重新执行Android测试、GUI交互验收、云端调用、真机同步或通知送达；未打包、安装、发布或触碰用户真实业务数据库。

### 空重复筛选兼容与插件更新修复（2026-10-22，v1.2.0 build 5，本地未发布）

[VERIFIED] 用户报告事项管理保留日程、课表却不显示。只读备份检查发现19条日程的customWeeks均为[]，普通daily日程的customDaysOfWeek也为[]；Android将空集合解释为无额外限制，Swift此前却将其当作无匹配日期。对同一私有数据库副本独立运行HEAD旧投影器与修复后投影器，第8周旧结果0条、修复后60个实例（10月22日至25日每天15条）。该判断在性能优化前的HEAD已存在；上一轮性能测试未覆盖此跨端空数组形态，不能用测试通过代替实际数据兼容验收。

[VERIFIED] CalendarEventRecurrence读取兼容null/[]，非空星期和周次筛选仍生效；MCP写入对空customDays/customWeeks的校验保持不变。未迁移或重写已有日程。新增8种频次的参数化测试、非空筛选约束测试，以及与报告相同的学期起点/第8周/空数组原生AppState测试。顺带移除事项管理日期范围无条件标注“已截止”的错误文字。

[VERIFIED] install_mcp.sh支持CLASSFLOW_CODEX_BIN，PATH未找到时自动检查用户和系统Applications中的ChatGPT内置CLI。脚本在真实PATH=/usr/bin:/bin条件下注册成功；CLI返回ClassFlow插件1.2.0安装目录，缓存的manifest、技能和启动器与源码一致。安装测试覆盖显式路径、带空格的内置CLI路径、无效覆盖时不写客户端配置。不是通过直接改插件缓存或降低审批实现更新。

[VERIFIED] 核心69项、macOS87项、Foundation 5组、插件打包4项通过。build 5 Release已构建并安装；App/Widget严格签名、DMG完整性、ZIP解包版本/符号链接/签名、打包及解包可执行文件28工具协议通过。插件套件与本地SHA256SUMS已重新生成；未推送GitHub或替换线上Release。旧App和数据库已备份至用户私有Application Support目录，未进入仓库。

[VERIFIED] 新安装版首次GUI启动曾等待macOS钥匙串授权，进程采样确认AppState.init → KeychainService.readSecret → SecItemCopyMatching。用户在系统窗口亲自授权后，安装版真实第8周课表已显示早餐、科研、午休、技术学习等日程，截图与辅助功能树均核对通过。本地ClassFlow插件与ChatGPT云端Classflow插件分别实际调用query_timetable(week:8,day_of_week:4)，均返回16项（15条日程实例、1条课程）；云端get_status确认19条日程实体与第8周状态。未修改连接权限或凭据，未执行云端写操作。

[VERIFIED] 更新前后按UUID及全部业务字段比较，学期1、课程4、日程19、异常5、任务0、专注记录0均保持；其中一条日程的Set<Int>星期数组在重编码后顺序变化，按集合语义归一化后内容完全一致，不是用户规则被修改。更新后的本地插件已注册至1.2.0且原有只读调用已成功；新会话可加载新版技能文件。

[UNVERIFIED] 云端写操作、Android真机同步及通知送达仍不属于本轮验收；本轮产物仅在本机更新，未替换GitHub线上发布。

### v1.2.0 build 5 发布准备（2026-10-22）

按用户要求更新现有v1.2.0 Release，沿用原发布地址；修复源码、macOS build 5、README下载哈希及发布说明一并提交，v1.2.0标签随修复提交更新。发布工作流重新生成便携插件及校验清单，并覆盖现有同名附件；Android和手环附件保持原内容。线上完成状态需核对本次GitHub Actions结果及15个附件的实际摘要，不能以本地打包成功代替发布成功。

### Android 平板布局与独立 ChatGPT 执行（2026-10-23，本地预览）

用户明确要求11英寸Android平板借鉴Mac布局、保留Android业务，并选择“Mac关机也能独立管理平板课表”。Compose按可用窗口宽度840dp及系统字体缩放切换顶部导航/周次操作；窄分屏保留手机布局，日期栏与网格共享轴宽及边距，编辑/设置窗口限制宽度。旋转后保存页面、学期、周次及周/日模式，Activity重建不再重放启动导航。

Android新增四项独立MCP工具（非Mac28工具移植声明）：get_status、get_editing_context、query_timetable、batch_edit_items。批量支持课程/日程完整系列create/update/delete，最多1000操作；严格Schema、离线快照校验、一次SharedPreferences提交业务/墓碑/回执、dry_run与同ID同内容重放。常规持久化不再按名称/时间隐式合并UUID；云同步及强制拉取期间暂拒自动化，主界面监听回执刷新。当前不含单次/未来实例作用域、待办写入、专注控制或后台微件/提醒送达验收。

原生AI设置保存独立Tunnel ID及Android安全存储的运行密钥，Kotlin服务实现官方公开poll/response协议，固定HTTPS出站，无公网监听、原始响应日志或Mac凭据复制。用户手动启动specialUse前台服务，通知可停止；不自动开机启动。系统自动备份禁用，显式.classflow备份仍保留。Google Play前台服务用途审核尚未进行。连接配置和验证说明见ANDROID_CHATGPT.md。

[VERIFIED] 实际执行JAVA_HOME=/opt/homebrew/opt/openjdk@17 apps/android/gradlew -p apps/android testDebugUnitTest :app:assembleRelease成功；app54项、hyperos-adapter2项共56项测试，无失败。新增批量预检/回滚/重放/非法日期字段/UUID/课表投影/同步门禁测试与窗口宽度/字体策略测试。APK签名校验成功，打包内含4工具Schema；本地版本1.2.0 (versionCode3)。预览产物dist/ClassFlow-Android-1.2.0-build3-preview.apk，SHA256=6b4692bf730115ed32633bf3e6a9c82632a24ade3b649b6fe413d0cbae10d0ab。本轮未修改线上Release或原发布附件。

[UNVERIFIED] adb无已连接设备；未做联想11英寸真机布局/旋转验收、前台服务生存与安全存储运行检查，也未配置平板专用隧道或实际从ChatGPT调用Android。网络传输实现通过编译但尚无真实控制平面验收。不能以已有Mac云端连接成功或上述JVM测试代替。下一步安装预览APK、配置独立隧道，先执行只读get_status/query_timetable，再在隔离数据中验收写操作；不得用用户真实数据做破坏性测试。

### Mac 日程页实际时间排序修复（2026-10-23，build 6 本地准备）

用户截图显示23:30睡觉出现在上午事项之间，并显示第1–14节。原因是日程页与推荐卡片按startSection排序；时钟日程投影到网格的节次仅为绘图坐标，超出作息范围时的回退不能当作实际时间或业务节次。另有推荐使用开始时间减20分钟、全部结束后回退首项的问题。

新增AgendaTimelinePolicy：按具体日期、全天标记、起止时间与稳定ID排序；推荐仅考虑今天、本周有效、未取消、未结束的非全天实例，用结束时间识别仍在进行的长事项；无匹配返回空。视图每30秒刷新推荐，普通时钟日程不显示网格节次，课程/明确sections日程仍显示节次；日程卡片使用“开始时间”而非“开课时间”。不修改业务数据或持久化Schema。

[VERIFIED] 本轮macOS90项测试通过，新增晚间日程排序、长事项进行中、已全部结束、其他日期/取消/非本周排除和节次标签回归。build6安装包构建中，最终产物验证及GUI安装状态仍需分别记录，不能以测试通过冒充已安装或发布。

[VERIFIED] build6本地DMG/ZIP已生成，App/Widget严格签名校验、DMG完整性与产物28工具协议检查通过；核心69项和macOS90项测试通过。dist校验清单已与新产物同步。未覆盖/重启已安装App，尚未GUI验收，未发布GitHub；用户真实业务数据库未作任何修改。

### 通知错误课程与过期摘要修复（2026-10-23，build7本地准备）

用户报告非本周课程触发提醒，以及已不存在的大学物理反复出现在摘要。源码确认：课前提醒投影默认包含非本周占位，服务只排除取消项；早间摘要把某一天的课程正文设为repeats=true，后续可能每天复用旧正文，并且关闭摘要/无学期时不清理旧请求。不能据截图认定当前数据库仍包含大学物理。

生成提醒显式showNonCurrentWeekCourses=false，服务再次校验course/isCurrentWeek/noncancelled，按日期时间排序。按真实当前日期生成跨周7天窗口，摘要每个具体日期独立一次性调度、不重复；每轮完整替换待发送队列，无学期/关闭开关也清理旧请求。课前27+日程27+摘要7共最多61条，保留系统余量。AppState串行化重建，避免await交错让旧任务重新写入过期请求。主窗口启动时清理本App历史已送达通知，运行期间每小时刷新滚动窗口；退出后仅已提交队列可送达。

[VERIFIED] macOS92项测试通过，新增非本周/取消排除、逐日期摘要内容隔离、上午时间已过不调度今日、空日期不复用昨日课程。未修改用户实际课程数据。build7本地安装包准备中，系统授权、实际送达及通知中心清理效果尚未验收；不能以单元测试替代。

[VERIFIED] build7本地DMG/ZIP已完成，App/Widget严格签名、DMG完整性、28工具协议校验通过；最终源码复跑macOS92项测试通过。dist校验清单已更新。本轮未替换安装版或修改用户业务数据、未更新GitHub Release；系统通知清理与真实送达仍为[UNVERIFIED]，需启动新版执行迁移清理。

### MCP实测报告修复（2026-10-23，build8本地）

[VERIFIED] 按任务书先运行失败测试：每日重复26/27日查询缺失、10分钟提醒映射nil；另复现普通云同步网络等待期间MCP已确认提醒写入随后被旧快照清空。修复日期查询复用投影、提醒10分钟/自定义值保留、双周映射、同步按UUID/顶层字段重合并本地并发修改并重新入队。未改业务Schema或重置用户数据。详细报告见MCP_REPAIR_REPORT_2026-10-23.md。

[VERIFIED] 最终核心69项、macOS101项、插件打包4项、Foundation5组通过；debug、dist及ZIP解包可执行文件28工具协议检查通过。build8 App/Widget及ZIP解包签名、DMG完整性通过，校验清单已更新；未安装到Applications或发布GitHub。回归包含App执行器跨领域操作每步磁盘读取、重新构造App/MCP、提醒多值/三作用域和内存云存储交错同步及后续同步。

[UNVERIFIED] CF-004初始化错误未稳定复现；真实隧道重连、真实BYOC多设备冲突、编辑窗口实际交互和通知送达需分别验收。确认的丢失路径不证明此前19条提醒一定由同一路径清空，也不自动恢复历史值。本轮不修改用户业务数据库。

### 历史提醒恢复及真实重启验收（2026-10-23，build12已安装）

[VERIFIED] 用户明确授权按原Google提醒恢复。只读Google原系列后按标题/时间/拆分系列对应，19个原UUID一次批量恢复：0分钟2个、10分钟13个、无提醒4个；短暂休息和晚餐的10分钟也由源系列明确确认。先备份至私有Backups/reminder-recovery-20261023-152841，计划和回执不入仓库。

[VERIFIED] build9重启时再次真实复现全部提醒消失，进一步定位旧端快照无提醒字段整条覆盖，以及peerSequences仅内存导致重启重放。新增可选reminderConfigured表达明确提醒意图（含nil），快照/UPDATE兼容保护；Mac本机syncPeerSequences持久化已消费序号。Android编解码及编辑/自动化保留标记。新增CalendarEditorPreservation，保存时不再回写隐藏默认节次/次数和未变的表示格式。源数据不需删库迁移，旧客户端明确清空提醒需升级。

[VERIFIED] 最终核心69、macOS104、Android56项测试通过；Foundation5组及插件打包4项通过。build10实际连续两次退出重启后19条提醒保持，build12安装后再读仍全正确；指定科研整理系列实际编辑器显示提前10分钟，保存后云端MCP仍为10。0分钟曾实际显示日程开始时。按UUID/集合语义核对19条除提醒/兼容标记外业务字段与恢复前一致。首次旧UI试保存产生的无关字段已按备份在App退出时恢复。

[VERIFIED] build12已安装到Applications，App/Widget严格签名、DMG完整性及安装版28工具协议检查通过；本地校验清单更新。get_status新增只读notification_status。真实App返回已授权、当前队列23条（日程18条），最近17:20、17:50、18:50等符合提前10分钟规则。原生通知设置的独立测试通知实际得到系统deliveredNotifications回执，UI显示系统已确认测试通知送达；测试不新增业务日程，仅删除自己的诊断通知。云端get_status及23/26日查询实际成功（各15项）。

[UNVERIFIED] CF-004历史初始化错误未稳定复现，不宣称根除。CF-006自然日程全天/多日实际送达及完整队列覆盖仍需继续验收：独立纯计划计算27个日程请求与系统观测18个待发日程数不同，本轮不把发送测试通知成功等同于完整计划全部进入系统队列。CF-007本机重启/旧快照及内存并发已验证，全部跨设备并发/休眠/长离线组合未完成。用户真实云存储未用于破坏性测试，未发布GitHub。详见MCP_REMAINING_REPAIR_2026-10-23.md。

### 通知队列差异继续定位（2026-10-23，build15已安装）

[VERIFIED] 新增NotificationSnapshotTests先复现失败：已提交提醒10、滞后视图缓存nil时调度收到nil。AppState.rebuildNotifications现一次读取LocalDatabase持久化快照；macOS105项通过。通知状态增加计划数/系统add接受数，原生更新按钮不再无条件宣称全部完成。19条历史提醒再次逐UUID匹配恢复计划，除提醒及兼容标记外其他字段不变（customDaysOfWeek/customWeeks按集合语义核对）。

[VERIFIED] build14/15实际记录计划27、add成功27，但build15系统待发仅日程4/总7。usernoted日志明确“Too many requests, dropping”，涉及同App多个旧source和旧重复摘要。定向清理和removeAllPending等待均未解决；源码修复与系统队列完整性不能混为一谈。多来源与ad-hoc更新的因果关系仍未证实，不放宽签名、不修改系统通知数据库。已请求用户允许短暂关闭重开ClassFlow系统通知，尚待答复。当前CF-006未完成。

[VERIFIED] build15已安装；App/Widget严格签名、DMG完整性、安装版28工具协议、插件4项、Foundation5组通过。核心69/Android56的既有本轮测试结果仍有效，本次新增改动仅Mac。dist校验清单已更新；未发布GitHub。

### 2026-10-27 用户授权通知开关复验

[VERIFIED] 系统ClassFlow通知on→off→on，原生立即更新后计划27/系统接受27/实际日程27、总33；独立测试通知得到系统送达回执。最近3分钟未观测ClassFlow请求过多丢弃。database.json前后SHA256一致，19条恢复提醒仍全匹配。build15保持，不重构建或发布。

[UNVERIFIED] 开关操作前队列已经27/27，不将恢复归因于开关切换；历史多来源丢弃根因仍未最终证实，长期自然日程/休眠恢复送达仍待验收。详细证据见MCP_REMAINING_REPAIR_2026-10-23.md追加章节。

### 2026-10-27 课表末尾裁切与多行备注（本地构建）

安卓buildEffectiveSectionTimes原来把晚间结束时间向整点转换并封顶23:00，23:30–23:40末尾日程因而落在网格滚动内容之外。改为保留实际结束分钟（包括24:00），网格滚动内容末尾增加24dp留白。TimetableExtentTest覆盖23:40/23:59/24:00，验证晚间区间正向及卡片底部不越过内容高度。

安卓ScheduleAddDialog的日程/待办备注改为3–8行的可滚动多行BasicTextField；macOS ScheduleItemCreateSheet及独立PomodoroTaskCreateSheet采用vertical TextField，自动折行、3–8行纵向编辑。Mac事项管理日程备注从标题行单行胶囊移至独立完整折行文本，可选取复制。无持久化模型或业务数据变更。

[VERIFIED] macOS105项测试通过；Android app55项及适配2项无失败。最终包及构建状态见下方后续记录。[UNVERIFIED] 当前无可用adb真机连接，尚未在用户手机验证手势滚动、输入法及多行编辑；不将编译通过冒充设备UI验收。未替换运行中的安装版或发布GitHub。

[VERIFIED] 最终Android测试/assembleRelease成功（57项、versionCode4），APK签名校验通过；预览包dist/ClassFlow-Android-1.2.0-build4-preview.apk及独立SHA256。macOS build16 DMG/ZIP打包成功，App/Widget严格签名、DMG完整性、产物28工具协议通过；dist校验清单同步。本轮未安装至Applications、未发布GitHub；真实业务数据未修改。

### 2026-10-27 macOS课表末尾裁切（build17本地）

用户确认Android滚动已修复，同时提供Mac末尾睡觉卡片裁切截图。Mac TimetableGridView.effectiveSections同样把晚间结束整点封顶23:00，导致23:30之后时间映射到网格同一底边；上一轮遗漏了Mac对应路径。本次抽取expandedSections供视图和回归测试共用，保留实际结束分钟（含24:00），滚动内容增加24pt底部留白。只改显示布局，不改变日程时段、节次或持久化数据。

[VERIFIED] 新TimetableExtentTests先在旧逻辑下复现9处断言失败；修正后macOS106项全部通过，覆盖23:40/23:59/24:00结束时间、正向时段及映射边界。[UNVERIFIED] 新包尚未安装及执行GUI滚动验收。Android本轮不改，未发布GitHub。最终打包验证见后续记录。

[VERIFIED] build17 DMG/ZIP已生成；App/Widget严格签名、DMG完整性、产物28工具协议通过，dist校验清单更新。未覆盖运行中的安装版，需安装新版查看实际滚动效果；不把旧安装版画面当作新版验收。

### 2026-10-27 Android提醒与小组件（本地构建）

安卓原通知设置只存于Compose内存，缺少日程与课程的后台提醒调度，开启系统通知权限不会产生业务提醒。本轮新增ReminderPlan、ReminderScheduler、ReminderReceiver与系统广播接收器：以本地课程/日程及例外投影生成未来一周提醒，区分无提醒、0分钟及正数提前量，按实体独立投影避免同名事项被合并；保存相关数据后、启动、开机、时区/时间及授权变化时重建，每日补充后续计划。触发时重新读取本地数据核验，防止修改或删除后的旧提醒继续显示。课程提醒设置与提前量存储在本地；权限缺失时提示用户在系统设置启用，精确闹钟不可用时使用系统非精确闹钟，可能延迟。系统限制和省电策略可能影响送达。

小组件条目携带实例ID与周次，启动App后定位并展示原生课程/日程详情；周课表由Glance LazyColumn按整行滚动，时间轴及七天一同移动，拉高可显示更多节次，重叠卡片分别提供点击区域。依赖桌面启动器对可滚动Glance组件的支持。

[UNVERIFIED] 没有已连接的Android设备，尚未验证真实通知送达、重启/休眠/设备省电策略、权限授予状态变化、组件手势和详情点击；不得将本地单元测试或编译结果视为真机验收。Android真机与不同桌面启动器兼容性仍待验收。Super Island仍为[BLOCKED]。本轮不修改用户课表，不发布线上Release。

[VERIFIED] Android本轮最终`testDebugUnitTest :app:assembleRelease`成功：app56项、hyperos-adapter2项，共58项；新增ReminderPlanTest覆盖0/10分钟、无提醒、非上课周、单次取消及同名独立日程。build5预览APK已生成并通过签名校验，证书摘要与build4预览包一致。运行设备列表为空；以上仅为本机编译及自动化验证。产物dist/ClassFlow-Android-1.2.0-build5-preview.apk，未安装或发布。

### 2026-11-02 Android小组件显示与尺寸修订（本地准备）

用户报告HyperOS无法堆叠、周组件漏事项、长事项呈哑铃、颜色和文字难辨。代码确认同名同时间的不同UUID日程、同名课程及重叠时段此前在投影中按名称/位置合并，会丢失日期范围和身份；现只按UUID去重，避免跨系列覆盖。WidgetDataManager在当前学期周次与缓存不一致时重投影；写入时按当前日期计算周次，避免长时间运行后继续显示旧周。没有执行用户业务数据测试或数据迁移。

周组件使用事项原始颜色绘制高对比度黑/白文字；跨节片段只有整体首尾圆角，中段平直，避免逐格圆角造成哑铃；使用小尺寸位图减少RemoteViews开销。Glance根视图标记系统widget背景，Android 12+默认格数声明为2x2、4x2、4x4，4x4允许纵向缩到4x2；同时使用小米文档建议的minWidth/minHeight。新增WidgetProjectionTest覆盖分日期同名系列、重叠同名实例、真实颜色和对比度。

[UNVERIFIED] 本机无连接Android设备；长卡片拼接、显示密度、滚动、点击和深浅模式需在HyperOS真机及实际桌面验证。尺寸和背景声明不代表HyperOS堆叠已验证；小米专属小部件与Android原生组件不同，可能涉及其规范与平台审核，目前未冒充已实现。此前build5的提醒调度也仍需真机验收。详见小米开发者平台小部件技术规范、审核与上传说明。

[VERIFIED] 最终Android testDebugUnitTest与:app:assembleRelease成功：app59项、hyperos-adapter2项，共61项，APK签名验证通过且证书摘要与build5预览版相同。build6预览包及SHA256已生成；没有设备连接，未安装、发布或进行真机验收。新增样式构建和61项自动化不证明HyperOS堆叠或跨段位图实际渲染结果。

### 2026-11-02 HyperOS周小组件空白复现反馈（build7本地准备）

用户在build6真机截图反馈：日期标题可见，周组件节次轴和内容完全空白；2×2 ClassFlow组件无法堆叠到同等外观的小米钱包组件。截图只能确认列表区域未呈现，尚无法判断是Glance LazyColumn/ListView宿主兼容、远程集合、位图还是其它原因，也不能判断两者实际网格规格或桌面内部堆叠判定。

为消除对远程列表集合的依赖，周组件改用普通Glance静态行和实例独立的上一页/下一页状态；根据可用高度计算每页行数，遵守Glance Column最多10子项限制，翻页覆盖全部节次，页面边界处为跨节事项绘制圆角并重复标题。此兼容方案暂用点击翻页代替手势滚动；保留build6的原色/对比度、业务实例点击和build5通知实现。WidgetPaginationTest覆盖缩放、节次覆盖和最大10行。

[UNVERIFIED] 没有连接Android或HyperOS真机；不能声称空白问题或堆叠已在用户设备解决。2×2默认规格已按Android声明，用户钱包组件是否采用小米专属小部件、以及两者能否堆叠仍待实机/官方能力核实。小米官方区分安卓原生组件和需平台规范/审核的小米小部件；不伪造通过审核或宣称堆叠能力。

[VERIFIED] build7最终Android testDebugUnitTest与:app:assembleRelease成功，app60项、hyperos-adapter2项，共62项；APK签名校验成功且证书摘要与build6一致。预览包dist/ClassFlow-Android-1.2.0-build7-preview.apk及SHA256已生成，未安装和发布。没有连接真机，静态行及翻页在HyperOS上的显示和交互仍为[UNVERIFIED]。

### 2026-11-02 Android 周组件恢复滚动（build8 本地预览）

用户明确要求撤销 build7 分页并保留 build5 的上下滚动。周组件恢复 Glance LazyColumn 和完整节次数组，移除分页状态与控件，拉高组件可显示更多行；保留同名系列区分及单项点击。为降低 build6 空白重现风险，长事项按节次使用固定 XML 图形资源绘制连续矩形，颜色采用高对比度近似调色板；build6 空白原因尚未证实，不能断言已根治。删除 build7 专属分页代码及其测试。

[VERIFIED] 本地 :app:testDebugUnitTest 60 项通过，:app:assembleRelease 成功，build8 APK 与 build7 使用同一调试签名。无已连接 Android 设备，未安装或发布。[UNVERIFIED] 实际小米桌面的滚动、绘制、点击、尺寸变化及堆叠均须真机验证。

堆叠调查：现有组件为普通 Android AppWidget，分别声明 2×2、4×2、4×4，并非按小米专属组件规范接入的组件。小米公开文档区分两种组件并要求其专属组件遵守标识、进程和提交审核等规则；所查文档未明确普通与小米组件跨应用堆叠的判定或开放接口。无法仅凭截图确认钱包组件实际网格或堆叠失败原因，也不能声称小米未开放堆叠或专属组件审核能保证堆叠。

### 2026-11-02 HyperOS 真机周组件空白排查

用户连接 Android 17 / HyperOS 4 真机。build8 周组件只显示标题；系统日志曾在周组件更新附近报告 TransactionTooLargeException 和桌面宿主失联，但不足以证明它是唯一根因。尝试固定列表高度及单文本诊断时，桌面仍显示旧空白画面，故不能据此判断列表本身不受支持。重新添加周组件后画面恢复；恢复 LazyColumn 后，用户确认可以滚动至底部。build13 使用卡片外层间距与按空间限制标题行数，真机重新添加后相邻日期色块分离；尝试将 Glance 列表 dividerHeight 设零，但真机跨节细白线仍可见，未解决，标题狭窄时仍会省略。此前安装更新未及时刷新宿主画面，重新添加后才能观察新内容；不能宣称刷新稳定或长期卡顿解决。

[VERIFIED] build13 已通过 USB 覆盖安装；实际组件可见，用户确认前一相同滚动实现可滚动；最终 :app:testDebugUnitTest 60 项及 :app:assembleRelease 通过。build13 产物为本地预览包，未发布。未更改用户课程日程数据。[UNVERIFIED] 跨节白线、长标题完整显示、长期流畅度与再次升级后的刷新可靠性尚未解决或验收。

### 2026-11-02 周组件布局实验回退（build15）

build14 尝试将所有节次放入一个滚动列表项并将标题拆分到多节，真机重新添加后出现空白和严重卡顿；该尝试已撤回，手机已覆盖安装 build15 并重新添加组件，真机截图确认恢复到 build13 的逐节列表外观。build15 不包含标题拆分和单列表项实验。此前 build13 用户确认可滚动，build15 恢复同一实现，但本轮未重新验证滚动及长时间流畅度。[UNVERIFIED] 色块内白线、标题省略以及性能问题仍未修复；不得称为已解决。无需修改课表数据。

### 2026-11-02 周组件拼接实验（build16，尚未完成验收）

建立独立包 org.classflow.widgetlab，使用虚构事项真机对照，未读取用户课表。把连续相同事项在每组最多四节内合并成一个色块后，隔离组件的四节样例不再出现内部横线，标题能换行；不同事项或重叠处保留独立项。正式实现新增 WidgetRunPlanner，并保留实例点击 Intent，61 项安卓应用测试通过；build16 覆盖安装、用户重加正式组件后，真机画面仍显示类似原来的细线及省略文字，重新打开应用后仍如此。原因未确认，不能宣称正式组件修复或流畅性、点击完成验收；跨组、重叠及桌面缓存仍需排查。设备仍保留独立测试应用，用户可自行移除；未发布线上版本。

[VERIFIED] 用户随后在 build16 正式周组件真机确认上下滚动及点击事项详情均正常；这不等于白线、标题显示和性能问题已解决。

### 2026-11-02 周组件连续色块真机验证（build17）

隔离测试中核实：旧测试组件未实际移除，重建新实例后才显示包含重叠事项的最新布局。正式 build17 同样加载成功；连续四节分组内单一事项合为同一色块，事项重叠时仍分段，后续连续块重复完整标题；照片确认长标题可换行、连续部分没有逐节白线。重叠和分组边界仍可见细线，部分短而重叠的标题仍可能省略，无法认定完全消除。合并计算由 WidgetRunPlanner 单元测试覆盖空白、重叠和不同事项边界；本机安卓 app 61 项与 release 构建通过，用户数据未修改。build17 已在手机安装并生成本地预览包，未发布 GitHub。正式 build17 的滚动、点击和长期流畅性仍待单独验收；旧 build16 曾由用户确认滚动、点击正常。独立测试应用仍在手机上，可自行卸载。

[VERIFIED] 用户在 build17 真机复测确认周组件滚动和事项详情点击均正常；不等于长期卡顿问题完成验收。

### 2026-11-02 周组件统一时间轴重做（build18，待真机验收）

用户反馈 build17 仍有细线、科研标题重复、运动颜色混杂，以及相同开始时间显示不同高度。源码确认：四节分组与重叠分段重复创建同一实例标题；按节内事项数量分配垂直高度没有遵循真实起止时间；五色近似调色板改变原始颜色。

新增 WidgetWeekLayout 纯布局模型：以实际开始/结束时间为全周共用锚点（课程缺少显式时间时按配置节次回退），重叠事项横向分栏；每个实例只有一个 Card。列表只在没有卡片跨越的位置切分，不把卡片按节次或固定四节组拆开。WeekTimelineGrid 以单一原色背景和单个标题渲染每张卡片，保留原有实例详情 Intent。移除旧 WidgetRunPlanner、近似调色板及失败尝试留下的 cf_widget 图形和 Glance 列表资源覆盖；未修改业务模型或用户数据。新布局说明见 ANDROID_WIDGET_LAYOUT.md。

[VERIFIED] app 单元测试 71 项通过，release 构建成功，签名证书与此前预览包一致；build18 本地 APK 及 SHA256 已生成。新增测试覆盖实例不分段、同刻跨日对齐、两项/三项重叠、相接不重叠、颜色保留、去重、无效时段及周次、课程节次回退、午夜边界、时间解析和 2000 条密集实例无丢失/复制。

[UNVERIFIED] 独立 org.classflow.widgetlab 已安装新布局及虚构示例，已请求用户重建测试组件，目前手机锁屏、仍是旧组件实例，尚未检查新布局真机画面。正式 org.classflow 仍保持 build17，未覆盖安装 build18；不得宣称细线、标题、配色和实际时间对齐已完成真机验收。未发布 GitHub。

### 2026-11-02 build18 完成目标真机复验

[VERIFIED] 独立测试组件加载新实例后，实际截图确认长卡片完整、内部无拼接线且标题只出现一次；20:30 同时开始而结束时间不同的每日规划/力量训练跨天顶部对齐、原始红绿颜色保持。短卡片初次测试文字被裁，已将时间锚点间最小高度调为26dp并为窄重叠栏优先显示事项名称，复验短卡片文字可见。

[VERIFIED] 正式 org.classflow 已覆盖安装 build18；正式课表上午截图确认科研A标题单次且无内部细线，晚间截图确认实际每日复盘开始位置跨天一致、每个运动事项独立保持原色、卡片连续。用户复测确认滚动与科研详情点击均正常。自23:21到本次核验的目标日志未见 ClassFlow TransactionTooLarge 或 RemoteViews 加载异常；这是有限观察窗口，不是长期无故障保证。app 71 项测试/assembleRelease/签名和diff检查通过，本地 build18 APK 与 SHA256 已同步；未发布GitHub。

临时 org.classflow.widgetlab 测试应用已卸载，仅移除其虚构数据及测试组件；正式应用、课表与同步配置保留。本轮未修改业务持久化数据。[UNVERIFIED] 其他桌面/设备、长时间休眠及高密度重叠界面仍未真机全面验收，极窄或短事项标题仍可能省略并通过详情查看。

### 2026-11-04 macOS / Android 重复日程取消记录迁移与安全清理

本轮仅处理重复 CalendarEvent 的取消维护链路，保留此前周课表组件等未提交修改。未操作用户真实日程、未覆盖安装、未发布 GitHub。

根因：单次删除的事实仅存在于 CANCEL 例外，清掉例外即恢复原始重复规则。新增 CalendarEvent.excludedDates，默认空、排序去重，按原始实例日期排除；先计算重复次数，再过滤排除日期，跨天投影保留 recurrenceOriginDate。新单次删除直接保存日期；MCP 单次编辑产生的副本清空继承的排除日期，未来拆分按未过滤的原始次数计算。

两端新增纯 CalendarCancellationCleanup 预览/迁移计划和原生设置入口，支持批量、只迁移、迁移后清理、重复 CANCEL 去重与幂等重试。仅清理归属唯一重复日程、日期有效、无调动字段且同日没有其他类型的 CANCEL；保护课程时段、RESCHEDULE/MAKEUP/ROOM_CHANGE、未知类型、孤立/冲突例外。保留原 UUID，不拆分大量单独日程。

提交前检查预览是否过期，先做应用私有恢复备份，再将日程、例外和 tombstones 原子写入；备份失败停止，Android 检查 commit 结果并在失败时尝试恢复。Mac 通过既有变更日志发布同步更新/删除，随后刷新 UI、组件和提醒计划。普通编辑、同步及 rebase 合并同 UUID 排除日期，避免旧快照丢字段；同步不再用同名/同起始时间合并不同 UUID 的日程。UUID tombstone 大小写兼容。

顺带修复本功能依赖的备份缺口：两端新 .classflow 导出升级 formatVersion 2，包含并校验 calendarEvents.json，继续读 v1；Android 恢复读取 exceptions，校验错误或缺失组件拒绝导入。ICS 仅导出有效投影，ClassFlow X 属性保留完整原系列，重新导入不误建课程或拆分实例；Mac 课程 ICS 不再推断补齐缺少的周次。外部软件若移除 X 属性，不保证无损系列往返；完整备份仍用 .classflow。参与同步的客户端应全部更新后再做清理。

[VERIFIED] 本轮最终执行：
- `swift test --package-path packages/core-engine`：77 项通过。
- `swift test --package-path apps/macos`：112 项通过。
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home apps/android/gradlew -p apps/android :app:testDebugUnitTest :app:assembleRelease`：app 78 项、0 失败/错误/跳过，Release APK 构建成功。
- `python3 scripts/test_foundation.py`：5/5 组通过（含 JSON 语法检查）。
- `python3 scripts/test_mcp_transport.py apps/macos/.build/debug/ClassFlow`：实际可执行文件初始化、28 工具 Schema/注解、ping、错误协议和 EOF 退出通过，没有调用业务写工具。
- `git diff --check`：通过。

新增自动化验证包含：各重复频率与结束次数、跨天起点、预览不修改、两阶段迁移/清理、重复记录、重复执行、1000 系列/2000 CANCEL 批量、课程和调课保护、未知类型保留、清理备份/过期预览/备份 I/O 失败、重启读取、MCP 日期查询、旧编辑器字段保护、旧快照与并发排除日期并集、备份 v1/v2 与篡改校验、ICS 原系列往返及再次导入不重复。共同 JSON fixture 位于 packages/fixtures/sample_calendar_exclusions.json。

[UNVERIFIED] 尚未进行两端维护界面的人工点击验收、Android 真机磁盘故障注入、真实 BYOC 跨设备端到端、实际系统通知送达。本轮没有为用户执行迁移，没有重新生成 DMG，没有安装或发布新包。Android APK 位于本地常规 Gradle 输出；dist 仍为此前发布/打包基线。完整规则、文件/函数和入口见 docs/RECURRING_EVENT_CLEANUP.md。

### 2026-11-04 重复日程维护修复包构建（macOS build18 / Android build19）

按用户「打包构建」请求保持应用版本 1.2.0，macOS package_macos.sh 的 BUILD_NUMBER 从17升至18，Android versionCode从18升至19。沿用原有业务修复与此前组件改动，本轮没有追加业务功能。旧 macOS build17 DMG/ZIP已按带build编号文件名另存，原Android build18预览包保留。

[VERIFIED] `CLASSFLOW_SKIP_INSTALL=1 bash scripts/package_macos.sh` 退出0：Release主程序、原生WidgetKit扩展、DMG与ZIP生成。主程序与扩展均为1.2.0/build18，codesign严格校验通过（沿用ad-hoc签名，未进行Developer ID公证）；DMG hdiutil完整性校验通过。实际只读挂载DMG，包内主程序哈希与dist一致，挂载App/Widget签名与版本正确；dist App及DMG内实际可执行文件均通过28工具MCP传输测试，没有业务工具写调用。ZIP完整性、包内版本和主程序哈希校验通过。脚本确认跳过安装与组件注册。

[VERIFIED] `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home apps/android/gradlew -p apps/android :app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功：app78项、adapter2项，共80项，0失败/错误/跳过。APK包名org.classflow、versionName1.2.0/versionCode19、minSdk26/targetSdk35；apksigner验证通过，签名证书与build18一致（沿用项目现有debug签名配置，不是新建正式发布密钥）。

本轮产物：
- dist/ClassFlow-1.2.0-macOS-arm64-build18.dmg
- dist/ClassFlow-1.2.0-macOS-arm64-build18.zip
- dist/ClassFlow-Android-1.2.0-build19-preview.apk

各产物的.sha256及dist/SHA256SUMS.txt已更新；macOS不带build编号的DMG/ZIP与build18内容相同。`git diff --check`通过。此前核心77项/macOS112项结果属于上一修复轮，本打包轮未重复执行这两组单元测试，不混写成本轮执行。

[UNVERIFIED] 尚未覆盖安装、人工点击维护界面、执行真实取消迁移、验证真实BYOC跨设备及系统通知送达；未推送源码或更新GitHub Release。插件工具Schema未变化，本轮未重打插件附件。请先更新参与同步的两端，再在维护入口预览清理。

### 2026-11-04 MCP 历史取消维护

Mac 桌面执行器及 Android 独立执行器新增只读预览和确认提交，工具分别为 30、6 项。10 分钟单次令牌绑定当前预览，提交沿用原生过期检查、备份和原子保存。确认参数由调用方声明，不是系统级确认。不自动同步。
[VERIFIED] macOS 113 项、Android app 79 项通过，Mac stdio 30 工具协议通过。测试使用隔离数据，未执行真实清理。
[UNVERIFIED] 未重新打包、安装或进行 ChatGPT 云端验收；此前安装包不包含新接口。

### 2026-11-07 Android 2×2 小组件按时间推进（build22）

2×2 原先只在重绘时按节次筛选未结束事项，且 15 分钟的宿主刷新配置低于平台支持的最小周期。改为从当前学期的本地数据投影，按真实时间选择进行中和下一项，并用一个非唤醒闹钟在开始、结束或午夜请求更新；活跃 Glance 会话订阅刷新信号。宿主定时更新作为后备。说明见 ANDROID_WIDGET_LAYOUT.md。

[VERIFIED] Android app 83 项、hyperos-adapter 2 项测试通过，assembleRelease 成功；build22 APK 已写入 dist/，签名证书与 build21 一致，SHA256 验证通过。
[UNVERIFIED] 未覆盖安装、未发布；HyperOS 真机后台时点刷新仍待观察。

### 2026-11-07 Android 后台资源优化（build23）

小组件或提醒唤醒进程时不再顺带构造 Room 或触发整套提醒重排。首次进入界面、重启、应用升级、系统时间/时区或精确权限变更仍恢复必要闹钟。提醒队列记录本机实例 ID 和触发时间，普通业务编辑仅更新变动的条目；收到一条提醒后只消费该条并核对本地数据，其他闹钟保留。每日补排不会因普通编辑而推迟，没有启用提醒的事项时取消补排。业务数据格式和通知规则保持原样。

Android MCP 清理预览仅保留令牌、摘要及选项，不长期持有完整课表；提交重新读取、校验和计算。独立 ChatGPT 服务保持现有隧道轮询协议，空闲轮询不再来回更新“正在连接/已就绪”状态。自动同步和专注定时语义未改动。

[VERIFIED] Android app 87 项、adapter 2 项，共 89 项通过；Release 构建、APK 版本码 23、签名证书与 build22 一致、SHA256 校验通过。build23 包含 build22 的 2×2 小组件修复。
[UNVERIFIED] 未安装或发布；真机的后台内存、耗电变化和系统通知送达尚未测量。

### 2026-11-08 macOS 后台资源优化（build20）

桌面 MCP 执行器移除了每 250 毫秒扫描一次私有命令目录的定时器，改用目录变更事件。启动时检查已有请求，每条命令完成后继续检查队列，保留分布式通知作为兼容入口；执行结果写回失败时，本进程不会重放该请求。MCP 协议和工具列表未变。

隧道尚未就绪时沿用约 2 秒的探测间隔，已就绪后约 15 秒检查一次，不重复写入相同的 UI 状态。进程退出仍由回调立即处理。学习页只在计时运行时刷新时钟；普通位图壁纸通过 ImageIO 以最长边 4096 像素解码并限制缓存数量，原图文件不改动。

[VERIFIED] 核心 77 项、macOS 114 项、Foundation 5 组通过，覆盖 MCP 冷启动与连续提交、过期拒绝、避免重放、隧道掉线检测和壁纸缩放比例。`CLASSFLOW_SKIP_INSTALL=1 bash scripts/package_macos.sh` 生成 `dist/ClassFlow-1.2.0-macOS-arm64-build20.dmg` 和同名 ZIP，已核对 SHA256、DMG/ZIP 完整性、主 App 与 WidgetKit 的签名和版本，并对两份包中的主程序验证了 30 项 MCP 工具的 stdio 握手与发现。
[UNVERIFIED] 未进行整机长时间待机功耗、CPU 或常驻内存对比，也未复测真实 ChatGPT 云端连接。未安装或发布。

### 2026-11-09 Google Antigravity 本地接入

提供 `examples/antigravity/mcp_config.json` 和 `docs/ANTIGRAVITY_INTEGRATION.md`。Antigravity 直接启动已安装的 ClassFlow `--mcp`，复用 Mac 桌面执行器，无需新增服务或重打包 App。普通 ChatGPT 的 Secure MCP Tunnel 独立配置。

[VERIFIED] 本机 Antigravity 2.29.0 全局注册 `classflow` 后，界面显示 30 项工具已启用。以同一配置直连已安装的 macOS build 20，真实 stdio 工具发现及桌面执行器的只读 `get_status` 通过，未打印业务数据。
[UNVERIFIED] 尚未从 Antigravity 对话发起业务工具调用，未测试由模型发起的编辑。

### 2026-11-09 v1.2.0 发布准备

本次整理 macOS build20、Android build23 预览包、Antigravity 集成说明和 AI_HANDOFF_PROMPT.md。应用源码提交为 faa5cf0。README 更新当前 JSON 持久化、30 项 Mac MCP、测试边界与最新附件入口。Release 工作流改为上传 build23 预览包，插件 ZIP 同步携带 Antigravity 指南和模板。

[VERIFIED] 本轮重新运行核心 77 项、macOS 114 项、Android app 87 项 + adapter 2 项，基础 5 组与插件打包 4 项均通过。现有 build20 安装包完整性、签名及 30 工具 stdio 测试通过；Android assembleRelease 通过，其输出与 dist/build23 APK 一致。包内容对应已提交源码。

线上完成状态以本次 GitHub CI、Release 工作流和附件摘要核验为准。历史 v1.2.0 标签保留，后续 AI 应读取发布说明中的源码提交链接，不能仅按标签判断修订版本。

### 2026-12-03 课表日程动态避让与跳过日期恢复（macOS build22、Android build25）

macOS (`TimetableGridView.computeDayLayout`) 与 Android (`TimetableScreen.clusterDayCourses`) 课表网格改为：当时间段内存在本周有效且未停课的课程（`isCurrentWeek && status != cancelled`）时，自动隐藏同时间段重叠的日程（`calendarEvent`）；当课程被删除、本次停课或为非本周课程时，日程自动显示。

macOS (`ScheduleItemCreateSheet`) 与 Android (`ScheduleAddDialog`) 编辑日程弹窗新增「已单独跳过 N 个日期」状态提示与「恢复全部」操作，保存清除排除日期时自动轮换事件 UUID 并写入 `calendarEvent` 墓碑，确保 BYOC 云同步中不会因旧快照合并而复活已清除的排除日期；旧版仅保留 `excludedDates` 的调用路径（`preserveExclusions: true`）保持兼容。

[VERIFIED] 核心 77 项、macOS 116 项、Android app 88 项 + hyperos-adapter 2 项、基础 5 组、插件打包 4 项通过；macOS build22 DMG/ZIP 与 30 项 MCP stdio 传输检查通过，Android build25 assembleRelease 编译与 SHA-256 校验通过。
[UNVERIFIED] Android 真机 build25 渲染与跨设备 S3 云同步防复活端到端验收需实机确认。

### 2026-12-03 CachyOS x86_64 原生桌面客户端（M0-M5 build 2 / `classflow 1.2.0-2`）

在 `apps/cachyos/` 完成方案 A（C++20 + Qt 6 Quick / Kirigami 6 + CMake/Ninja）全量客户端开发与打包：
- **核心引擎与持久化（`apps/cachyos/core/`）**：完整移植 16 字段 `DatabasePayload`、`LocalDatabase`（原子写 + `flock` + `0700`/`0600` 备份与 fail-closed 自动化读取）、课程优先避让重叠日程布局（`TimetableLayout`）、`excludedDates` 永久单日排除及 UUID 轮换墓碑防复活、`.classflow` v1/v2 校验和备份、`ICS` 原系列往返、WakeUp/AISchedule 解析、以及 S3（AWS/R2/MinIO/七牛 SigV4）与 WebDAV（RFC 4918）BYOC 双向增量同步与 3-way `LocalSyncRebase`。
- **安全与桌面服务（`apps/cachyos/platform/`）**：`SecretStore`（`qtkeychain-qt6` 访问 `org.freedesktop.secrets`）、`WallpaperCache`（最长边 ≤4096px 异步降采样）、`NotificationService`（`org.freedesktop.Notifications` + 27/27/7 队列上限 + `--notify-daemon`）、`TrayCompanionController`（`KStatusNotifierItem` 托盘 + 300px 紧凑伴侣浮窗）及 `WaybarStatusFormatter`（`classflow --waybar-status`）。
- **本地 MCP 服务（`apps/cachyos/mcp/`）**：独立无 GUI 二进制 `classflow-mcp` 与 `classflow --mcp` 暴露完整 30 项 MCP 工具、Linux `inotify` `0700` 本地 mailbox、`batch_edit_items` 私有事务与 10 分钟单次清理预览令牌；同步新增 `examples/antigravity/mcp_config_linux.json`。
- **原生 UI 与系统打包（`apps/cachyos/ui/`, `apps/cachyos/packaging/`, `scripts/package_cachyos.sh`）**：7 列课表画布、今日日程、学习专注（3 模式时钟 + 热力图统计）、课程非模态 Popover 三级删除、完整日程/课程编辑与取消维护设置；`makepkg -f` 构建生成 `dist/classflow-1.2.0-2-x86_64.pkg.tar.zst`（SHA-256: `5489c2133a572ddef7a4fd0b0e77e25b4e159d02fc387714137df140396ff70b`），包含 `org.classflow.ClassFlow.desktop`、SVG 图标、`classflow-notify.service` 与 Waybar 片段（未擅自安装至系统目录）。

#### 2026-12-13 Plasma 小组件与 macOS WidgetKit 对齐（build 62）

- **小组件重做**：`packaging/plasmoids/.../ui/main.qml` 只保留 PlasmoidItem/数据源/紧凑表示；新增 `WidgetCard.qml`（Large/XL 主布局）、`WidgetHeaderBar.qml`、`WidgetTodayList.qml`、`WidgetWeekGrid.qml`。Large 采用 macOS Large 的「周标题 + 7 日周条 + 今日优先列表」；XL 采用「左侧今日列表 + 右侧时间比例周网格」，不再把 7 列课程压成小色块。
- **Widget 数据**：`WidgetDataFormatter` 现在把当前周日历事件投影进 `weekSchedule`/`today`，带 `isEvent` 字段；课程与事件重叠时课程优先隐藏事件，和主窗/WidgetKit 规则一致。
- **耗电/CPU**：Widget 数据轮询 15s→60s，且 Timer 移入 `fullRepresentation`，仅在完整桌面小组件实例化时运行；移除未使用的 `WallpaperBlurProvider` 与 `wallpaperblur` image provider。
- **UI 细节**：今日卡使用课程色 0.12/0.22 半透明底 + 3pt 强调竖条；今日无课时显示「今日暂无课程或日程」，有已完成记录时显示「今日安排已结束」；周条显示每日课程色点；XL 网格按 8:00–22:00 时间比例排布课程块。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`（Plasma 组件逐文件）、fresh-data offscreen、`--widget-data`、包内 offscreen、MCP 30 工具传输与 SHA-256 均通过；Widget Large/XL 已用真实 widget JSON 在离屏 QML 中渲染验证。
- **交付包**：`dist/classflow-1.2.0-62-x86_64.pkg.tar.zst`（SHA-256 `0359c7932aaabf0ad7db67bfca6b47ff7fbf42a6a5e6f87c43aa44ee8744d733`），未安装、未发布。

#### 2026-12-15 毛玻璃材质、统计图重构与内存/功耗优化（build 91–123）

- **用户目标**：实现 macOS 毛玻璃、性能/内存/耗电优化、按 macOS 模块拆分 QML，并继续逐屏精修 UI。
- **应用内毛玻璃**：新增 `ui/components/FrostedMaterial.qml`：对 `ShaderEffectSource` 采样下方页面 → `MultiEffect` GPU 高斯模糊 → 圆角遮罩 + 半透明 tint；标签栏、课程 popover、周/快速操作弹层、`MenuPopup` 全部接入。背景源由 `MainWindow.contentHost` 提供；固定材质 `liveBackdrop: false`，打开时 60ms 后刷新一次，标签栏在切换 tab 后 180ms 刷新，避免常驻重绘。
- **独立窗口毛玻璃**：新增 `platform/integrations/WindowEffects.{h,cpp}`（QML 单例，基于 KF6 `KWindowEffects`），托盘伴侣、提醒 HUD、专注胶囊在显示时启用 KWin blur-behind + background contrast；伴侣/HUD/胶囊表面 alpha 改为 0.84–0.90。临时把伴侣 alpha 降到 0.35 做全屏截图确认 KWin 确实模糊了其后的 Konsole/桌面，再恢复。
- **统计图重构**：新增 `StudyTrendChart.qml`（QML 矩形柱 + `Shape` 折线 + 数值/图例）和 `StudySubjectDonut.qml`（`Shape` 描边圆环 + 调色 + top5 图例），替换 `StudyStatsPanel` 中的 Canvas；修复懒加载/启动路径下趋势图/环形图空白，移除 Canvas FBO。`StudyStatsPanel` 只保留数据聚合与布局，趋势/环形图拆成独立组件（对齐 macOS `FocusTrendChartCard` / `SubjectDonutChartCard`）。
- **内存/功耗**：`MainWindow.unloadClosedLazyDialogs()` 每 60s 把已关闭（`visible === false`）的懒加载弹窗 Loader 置为非 active，回收设置/事项管理等树的 QML 内存；移除 `PillButton` 的 85ms 颜色动画，避免合成器暂停动画时出现“25m 仍选中”的假状态；固定磨砂材质不在渲染循环中更新。实测新进程空闲 10s CPU **0.0%**、RSS 约 **298MB**（build 90 为 292MB，毛玻璃标签栏约 +6MB）；打开设置约 +21MB，关闭后由新 Timer 回收（GUI 测试覆盖逻辑；真实 RSS 回落于 build 100 采样，见下）。
- **测试/结构**：新增 GUI 测试在 offscreen 下直接实例化 `StudyStatsPanel`，覆盖拆出的趋势/环形图 QML 加载；GUI **52/52**、headless **34/34**、`qmllint`、包内 MCP 校验通过。截图刷新 01/04/06/08/12；08 图表已正常显示。
- **build 92–93 收尾**：build 92 修复 `StudySubjectDonut` 的 `palette` 属性覆盖 QQuickItem 内置属性的 QML 告警（改名 `chartPalette`）；build 93 修正 `FrostedMaterial` 中 tint 层位于模糊层之后的绘制顺序（此前 tint 被 MultiEffect 完全覆盖，弹层/标签栏偏透明），并重拍 01/04/06/12。GUI **52/52**、headless **34/34** 通过。
- **build 94 隐藏 bug 修复**：
  - `WindowEffects.blurBehindAvailable()` 在 KDE Wayland 下被 KF6 报为 false（但 `enableBlurBehind` 实际有效）；若不修，新的 fallback 会让伴侣/HUD/胶囊变回不透明。现对 KDE Wayland 假定可用（已用临时日志确认返回 true），其他合成器才回退不透明表面；offscreen/minimal 平台直接跳过 KWindowEffects 调用。
  - 新增 GUI 回归：注册 `icon` image provider（消除测试的 Invalid image provider 噪声）；MainWindow 经 `openSettingsRequested` 打开设置→关闭→清理；日程页卸载→重新加载；验证非活跃页与关闭弹窗真正释放/重载。
  - `BottomTabBar` 的刷新 Timer 在初次绑定 `selectedTab` 时可能尚未创建，增加存在性保护；`GlassPanel`/标签栏在磨砂层之上补画边框（此前被材质覆盖）；`StudyTrendChart` 少于 2 个点时不绘制空 `PathPolyline`。
- **内存/功耗**：新增 5 分钟非活跃 tab 页面卸载（`unloadInactivePages`，来源仍是 `MainWindow`）；统计面板离开 2 分钟后卸载；原有 60 秒关闭弹窗卸载保留。页面/弹窗卸载均有 GUI 回归测试。
- **build 95 QML 结构拆分**：
  - `StudyStatsPanel`（414 → 169 行）只保留数据聚合/布局，拆出 `StudyMetricCards.qml`、`StudyHeatmapCard.qml`；热力图选中日期通过 `dateSelected` 信号回传，颜色/日期格式化留在卡片内。
  - `StudyFocusView` 拆出 `StudyRecentRecordsCard.qml`（最近 5 条专注记录 + 清空历史入口，确认框仍留在页面层）；`TodayAgendaView` 拆出 `AgendaHeroCard.qml`（下一节日程横幅、颜色推导前景色、查看详情/空态添加事件信号）。
  - GUI 测试新增学习页真实加载/卸载路径（feature gate 打开后切到 study），覆盖拆出的卡片与页面回收。
- **build 96 QML/UI 精修**：
  - 拆出 `StudyTaskListCard.qml`（待办清单，筛选/新建/开始/删除沿用页面信号）与 `AgendaTaskPanel.qml`（学期待办列，悬停/点击编辑/新建/专注快捷沿用页面信号）。
  - 两处待办行对齐 macOS 参考：第一行“标题 + 课程/优先级标签 + 日历图标到期日 + 重复周期”，第二行备注；行高 68/圆角 12，标题 15、课程 11、优先级 10、到期日 11、备注 12。
  - 学习页模式选择（番茄钟/正向计时）选中态改为 `accent@0.14` 浅蓝底 + accent 文字/图标，未选中为 textSecondary，贴近 mac 截图。
  - 04/06 截图使用隔离测试库中的两条示例待办以展示行样式（未写入用户主数据库）。
- **build 97 结构与隐藏 bug**：
  - 新增 `FocusRing.qml`（Shape 计时环 + 时间/阶段展示）、`FocusModeSelector.qml`（番茄钟/正向计时切换）；`StudyFocusView` 从 731 行降到 600 行。
  - 新增 `AgendaClassRow.qml`（日程课程行：时间列、颜色条、标题/标签/地点/教师/节次、悬停与选中边框）；`TodayAgendaView` 从 657 行降到 507 行。
  - 修复自定义组件作为 Repeater delegate 时 `modelData` 被组件自有 `property var modelData` 遮蔽的 bug：所有行字段变成 undefined、只显示标签。`AgendaClassRow` 改为 `required property var modelData`，并新增 Repeater delegate 回归测试（objectName 依赖 modelData.title）。
  - 04/06 截图改用含示例待办的隔离数据，04 重新抓取确认课程行完整。
- **build 98 结构收尾**：新增 `StudyFocusClock.qml`，将目标选择、模式/时长预设、引语、开始/结算/重置等整张专注时钟卡片从 `StudyFocusView` 里拆出；交互通过属性/信号连接，`StudyFocusView` 600 → 323 行。GUI 测试中的学习页加载路径覆盖该组件。
- **build 99 设置页逐屏精修**：
  - 主题外观选项改为 mac 参考的「跟随系统 / 浅色 / 深色」；移除「菜单栏常驻图标」多余副标题并把行高降到 46。
  - 为 `PillButton` 增加可选 `borderColor` / `borderWidth`；设置页「清空历史」改为带细描边的白色胶囊按钮（字号 12）。
  - 设置内容高度从 `contentColumn + 44` 收紧为 `+32`，消除右侧常驻滚动条；实测 20 设置页与 mac 参考更接近。
  - 排查了设置窗口是否会被 `unloadClosedLazyDialogs` 误卸载：Timer 在窗口可见时读到 `visible=true`，不会释放；调试探针已移除。
- **build 100 通知设置页**：按 mac 24 截图对齐「系统权限 / 通知授权 / 已允许」；去掉桌面悬浮提醒卡片、高优先级时性通知、菜单栏实时倒计时、专注悬浮胶囊、提示音行的副标题，令设置页更紧凑；`SlimScrollBar` 增加 `autoHide`，设置窗口滚动条只在悬停/滚动时出现（mac overlay 风格）。
  - build 100 当时未伪造 mac 专属的「弹窗样式」「系统提示音」；build 113 起改为读取 KDE 的真实通知状态（只读，不修改系统配置）；「打开系统通知设置」在 build 105 用 KDE `systemsettings kcm_notifications` 实现。
- **build 101 关于设置页**：
  - 设置「关于」页按 mac 26 重排：实际 `org.classflow.ClassFlow.svg` 应用图标、标题、版本胶囊、平台说明，替换原来的圆形日历占位图标与设计原则大段文本。
  - 信息卡改为四行：运行平台 `CachyOS / Arch Linux · x86_64`、核心引擎 `ClassFlowCore 1.2.0`、数据模式 `本地离线优先 · 可选 WebDAV / S3`、开源协议 `Apache License 2.0`。
  - 新增真实按钮「GitHub 主页」（`Qt.openUrlExternally`）与「复制版本信息」（QML `TextEdit.copy()`）；新增 `ui/icons/clipboard.svg` 并加入图标资源。尾部补版权字样。
  - 收紧图标/信息行/间距，使 530 窗口内完整显示版权，无滚动条；GUI 测试新增 About 页加载断言。
- **内存/页面卸载实测（build 100）**：隔离实例（复制 `build/classflow` 与数据库副本、独立 XDG 目录），通过 `--open-tab` 依次 timetable→schedule→study→timetable，静置 5 分钟后采样：
  - RSS：启动 304,676 kB → 日程 334,684 → 学习 373,668 → 切回课表 373,680 → 5 分钟 303,404 kB（峰值回落 70,276 kB，约回到启动水平）。
  - PSS：212,504 → 239,959 → 273,264 → 273,273 → 237,490 kB（峰值回落 35,783 kB）。
  - `Private_Dirty` 在卸载后仍为 171,704 kB（峰值 171,740），说明 glibc arena/Qt 缓存并未把所有堆内存归还内核；后续可评估 `malloc_trim` 或 Qt 缓存策略。关闭设置弹窗的 RSS 仍需单独采样。
  - 该数据验证了 build 100 的 5 分钟非活跃页卸载对进程 RSS/PSS 有明显回收效果；CPU 空闲 0.0% 为先前实测。
- **build 102 堆内存归还**：
  - 新增 `platform/integrations/ProcessMemory.{h,cpp}`（QML 单例，glibc `malloc_trim(0)`）；`MainWindow.unloadClosedLazyDialogs()` / `unloadInactivePages()` 和 `StudyFocusView` 统计面板卸载后通过 `Qt.callLater` 调用 `trim()`。
  - 验证时把页面卸载 Timer 临时从 300000ms 缩短到 30000ms 并加临时日志（正式仍为 5 分钟，日志已移除）：启动 RSS 304,572 kB / `Private_Dirty` 117,284 kB → 学习页峰值 365,844 / 163,728 → 卸载后 331,860 / 135,220 kB；RSS 回落 34,064 kB，`Private_Dirty` 回落 28,588 kB，日志 `CF_TRIM true`。剩余私有内存仍比启动高约 18MB（QML/Qt 缓存），关闭弹窗 RSS 尚未单独采样。
  - GUI 测试新增 `ProcessMemory` QML 单例解析断言；GUI 52/52、headless 34/34。
- **build 103 设置页模块化**：将四个懒加载标签拆成独立 QML 模块：`SettingsAiTab.qml`（152 行）、`SettingsCalendarTab.qml`（150 行）、`SettingsNotificationsTab.qml`（467 行）、`SettingsAboutTab.qml`（160 行）；`SettingsDialog.qml` 1362→470 行（`SettingsSyncTab.qml` 原本独立，353 行）。Loader 传入 `settings` 与 `notifAvailable`，保留 `objectName` 供测试定位；通知/关于界面重拍后与拆分前一致。
  - GUI 测试现在逐一 `openCategory` AI/日历/通知/关于并断言根对象加载，防止组件迁移后漏 import 或属性缺失；GUI **52/52**。
- **build 104 通用设置标签**：
  - 新增 `SettingsGeneralTab.qml`（225 行），将外观/主题、菜单栏图标、学习模块、课表外观/作息入口、清空历史入口从 `SettingsDialog` 拆出；通过 `settings` / `recordCount` 属性和 `openAppearanceRequested` / `openProfilesRequested` 信号回传。`SettingsDialog.qml` 从 470 行进一步降到 260 行；六个设置标签（通用/AI/日历/通知/同步/关于）全部独立成模块。GUI 测试新增 `generalContent` 加载断言。
  - **关闭设置弹窗内存实测**：临时 15 秒弹窗卸载 Timer + 测试自动关闭（正式仍 60 秒，测试钩子已移除），基线 RSS 305,568 kB → 打开 322,920 → 关闭 323,404 → 卸载后 301,768 kB（较关闭时降 21,636 kB）；`Private_Dirty` 118,592 → 130,624 → 131,120 → 115,648 kB（较关闭时降 15,472 kB）；PSS 242,591 → 254,875 → 255,720 → 239,735 kB。KWin 窗口列表确认弹窗已关闭。说明关闭窗口后的 60 秒卸载 + `malloc_trim` 能完整回收该弹窗内存。
- **build 105 系统通知设置入口**：
  - 新增 `platform/integrations/SystemSettingsLauncher.{h,cpp}`（QML 单例），`canOpenNotificationSettings()` 检查 `systemsettings` / `kcmshell6`，`openNotificationSettings()` 用 `QProcess::startDetached` 打开 `kcm_notifications`。
  - 通知设置页「系统权限」卡片底部新增真实「打开系统通知设置」按钮；环境缺少 KDE 系统设置时按钮禁用。本机已确认 `systemsettings --list` 与 `kcmshell6 --list` 都列出 `kcm_notifications`。
  - 24 号通知设置页重拍；GUI 测试新增按钮对象存在断言。build 113 起「弹窗样式」「系统提示音」由 KDE 真实状态读数补齐，均为只读展示。
- **build 106 设置页视觉与空闲测量**：
  - 云同步页「同步驱动」从三段式按钮改为 macOS 风格 `SelectField`（关闭 / WebDAV (标准协议) / S3 兼容），保留全部三种 provider。
  - AI 页 MCP 配置与 Waybar 配置代码块设为自动换行并关闭横向滚动条，去掉小卡片里显眼的横向滚动条。
  - 刷新 22 AI、23 日历、25 云同步截图；六个设置页目前都已按 530 窗口重拍。
  - 空闲 CPU/RSS 复测（build 106 隔离实例，主窗口 timetable、60 秒）：`user=1 sys=0` ticks，约 **0.017%**（视为 0.0%），RSS 301,556 kB、PSS 257,874 kB、`Private_Dirty` 116,832 kB。
- **build 107 主内容滚动条**：`TodayAgendaView`、`TimetableGridView`、`StudyFocusView` 与 `TrayCompanionPopup` 的 `SlimScrollBar` 设为 `autoHide: true`，未滚动时完全隐藏，只有悬停或滚动时显示；04 日程与 06 学习重新抓取确认右侧常驻滚动条消失，主内容留白更接近 mac overlay 滚动条。
  - 04 截图使用隔离测试库示例待办；06 为隔离数据库的当前学习页。设置、弹窗和 AI 代码块已有独立 autoHide 覆盖。
- **build 108 滚动条默认行为**：`SlimScrollBar.autoHide` 默认由 `false` 改为 `true`，所有剩余弹窗/表单（外观、课程编辑、实体管理、学期、粘贴 JSON、导入、Widget 等）也采用悬停/滚动时才显示的 overlay 行为；与 build 107 主内容一致。10 托盘伴侣截图已更新，显示当前“已结束 3 项/进行中/下一项/稍后 10 项”结构。
- **build 109 分钟定时器对齐**：
  - `AppState.minuteTimer_` 改为单次 QTimer，始终排程到下一个墙钟分钟（加 150ms 余量）；超时后重新排程。主窗口可见时约 **1 wake/min**（原 30 秒轮询约 2 wake/min），隐藏时仍按 15 分钟检查。`setUiSurfaceVisible()` 只负责重排 timer。
  - 空闲测量（build 109 隔离实例，DB selectedTab=timetable，主窗口可见，60 秒）：`user=1 sys=0` ticks，约 0.017%；RSS 298,208 kB、PSS 254,907 kB、`Private_Dirty` 115,064 kB。CPU 指标与 build 106 同量级，主要收益是唤醒次数的减少。
- **build 110 测试与截图**：
  - 抽取 `AppState::nextMinuteDelayMs(qint64)` 纯函数，新增 `AppStateMinuteTimerTest` 6 个边界断言（0 / 30000 / 59000 / 59850 / 59900 / 59999 ms），GUI CTest 从 52 增到 **53/53**；实际的 QTimer 重排仍未做 60 秒长等待测试。
  - 用当前数据重拍 08 统计与 12 课程 popover（认证与访问控制）；08 中任务完成率为当前 33%（1/3），12 由 `--open-item` 打开真实课程发生项。50 最近专注记录仍为旧截图。
- **build 111 弹窗清理定时器整合**：
  - 移除 `MainWindow` 的独立 60 秒 QML Timer；`AppState.minuteTimer_` 每次触发新增 `minuteTick` 信号，QML 的 `Connections` 在收到信号后调用 `unloadClosedLazyDialogs()`。主窗口隐藏时 `onVisibilityChanged` 立即清理一次关闭的弹窗；隐藏期间的 minute 信号为 15 分钟一次。
  - GUI 测试改为真实 `emit state.minuteTick()` 触发弹窗清理，验证信号→QML→Loader 卸载链路；GUI **53/53**。
  - 空闲测量（build 111，DB timetable，60 秒）：`user=0 sys=1` ticks，约 0.017%；RSS 302,892 kB、PSS 194,844 kB、`Private_Dirty` 117,568 kB。独立 60 秒 QML Timer 已移除，但 CPU tick 仍在同量级。
  - 01 课表截图刷新，确认主内容常驻滚动条不再可见。
- **build 112 分钟定时器重新排程验证**：
  - 新增测试专用 `AppState::setMinuteTimerIntervalForTest(ms)`；生产不调用。测试将间隔临时缩短为 50ms，连接 `minuteTick` 并运行 300ms 事件循环，断言至少 2 次触发，再恢复生产排程。历史限制"只验证了延迟计算，未验证 QTimer 重新排程"现已由实际定时器触发覆盖。
  - GUI **53/53**、headless **34/34** 仍通过；未改变生产 60 秒/15 分钟策略。
- **build 113 KDE 系统通知状态**：
  - 新增 `platform/integrations/SystemNotificationState.{h,cpp}` QML 单例（只读）：读取 `org.freedesktop.Notifications` 的 `Inhibited`、`plasmanotifyrc` 的 `[DoNotDisturb] NotificationsMuted` / `NotificationSoundsMuted`；监听 D-Bus `PropertiesChanged` 与配置目录变更；不改写任何系统设置。`classflow_qml_ui` 新增链接 `Qt6::DBus`。
  - 通知设置页「系统权限」卡片新增「弹窗样式」（提醒 / 不显示 / 不可用）与「系统提示音」（已开启 / 已静音 / 不可用）两行，颜色与 mac 参考对齐；现有 GUI 测试断言两行对象存在。
  - 24 号通知设置页重拍，当前隔离系统状态显示「提醒 / 已开启」；另用临时隔离 `XDG_CONFIG_HOME` 写入 DND 配置验证读取与刷新路径，未修改用户配置。KDE 的弹窗是瞬时提醒，不冒充 mac 的「持续显示」样式。
- **build 114 测试与 50 截图**：
  - 抽取 `SystemNotificationState::readMutedState(configPath)` 纯 KDE 配置读取函数；新增 `SystemNotificationStateTest.ParsesKdeDoNotDisturbFlags`，覆盖 `NotificationsMuted` / `NotificationSoundsMuted` 组合与空文件默认值。GUI CTest 增至 **54/54**。
  - 用临时 `--study-records` 视觉钩子隐藏专注时钟与待办卡，按当前库重拍 50 最近专注记录卡片并裁切；正式代码已移除钩子。截图无旧版黑边与常驻滚动条。
- **build 115 WebDAV 表单修正**：
  - WebDAV 分支此前仍显示 S3 专用的 Path-Style Endpoint 行与分隔线；已按 `syncProvider === "s3"` 条件隐藏。
  - 新增「WebDAV 服务器配置」分区标题，补齐 mac 参考风格的字段标签（服务器地址 (Server URL)、同步目录 (Path)、账号 / 邮箱 (Username)、应用授权密码 (App Password)）。
  - 收窄表单输入宽度并从长标签/钥匙串提示中释放空间，避免 530 窗口下标签被省略；缩短留空保留密钥等提示。
  - 25 号截图改用隔离 WebDAV 配置（空端点、路径 ClassFlow/）重拍；GUI 测试设置 provider=webdav 时断言 S3 的 Path-Style 行隐藏、S3 时显示；WebDAV 配置分支的标题对象也纳入检查。GUI **54/54**。
- **build 116 云同步标题精修**：
  - 将「连接诊断与授权验证」改为 mac 参考的「连接测试」，将「云同步策略 (Remote Save 两步选择)」改为「自动同步」。
  - 25 号截图以 WebDAV 配置态重拍，保留 WebDAV 字段与空端点示例；未修改同步逻辑。
  - GUI **54/54**、headless **34/34**。
- **build 117 托盘伴侣结构与副标题布局**：
  - 将 `TrayCompanionPopup.qml` 顶部的专注横幅抽出为 `ui/notifications/CompanionFocusBanner.qml`（141 行）；父文件 999→约 869 行，横幅只通过 `focusSubtitle` 属性与 `openStudyRequested` 信号与父窗口通信，保持 mac MenuBarCompanionView 的子视图层级。
  - 修复「下一项」与「进行中」卡片：副标题原本用 `visible` 动态出现，但卡片高度只按 `implicitHeight` 计算，导致新数据下副标题与「稍后」区块重叠。副标题改为始终占据 16px 行高，卡片高度重新包含该行；10 截图确认无重叠。
  - GUI 测试新增 `CompanionFocusBanner` 独立 QML 组件解析断言；GUI **54/54**、headless **34/34**。
  - 10 号截图使用隔离数据库临时注入一个 25 分钟焦点会话（10 分钟前开始）并在「即将开始」状态下捕获；用户数据库已恢复原样。
- **build 118 下一项卡片与宽度绑定回归**：
  - 继续从伴侣抽出 `CompanionNextCard.qml`（96 行）；`TrayCompanionPopup.qml` 降至 786 行。
  - 发现并修复 build 117 抽离专注横幅时遗漏的多个 `width: parent.width` 绑定：进度条背景、标题/副标题省略宽度、按钮行宽度；下一项卡片补回标题/副标题/头行宽度。10 截图确认进度条完整、隐藏浮窗按钮右对齐、下一项副标题不再被稍后区块覆盖。
  - 新增下一项卡片高度回归断言（含副标题的模拟 entry，副标题底部必须在卡片内），GUI **54/54**、headless **34/34**。
- **build 119 伴侣时间线行组件**：
  - 抽出 `ui/notifications/CompanionTimelineRow.qml`（74 行），替代 `TrayCompanionPopup` 内联 `Component { id: companionRow }`；`TrayCompanionPopup.qml` 降至 **724 行**。
  - 行组件使用 `required property var modelData` 与 `activated(var item)` 信号，完成/稍后列表复用同一委托；10 截图无视觉变化，仍为 build 118 的焦点态。
  - GUI 测试新增 `CompanionTimelineRow` 独立 QML 组件解析断言；GUI **54/54**、headless **34/34**。
- **build 120 伴侣底栏组件**：
  - 抽出 `ui/notifications/CompanionFooter.qml`（107 行），将「打开主课表」、快速添加、设置、退出四个动作改为独立信号；`TrayCompanionPopup.qml` 降至 **636 行**。
  - 将通知配置单测的临时目录名改为按进程 PID 唯一，避免并行/重跑时的偶发冲突；GUI **54/54** 连续两次通过。
  - 10 号截图在隔离焦点会话下重拍，当前包含进行中卡片（认证与访问控制）与下一项卡片，底栏动作保持可见。
- **build 121 伴侣进行中卡片**：
  - 抽出 `ui/notifications/CompanionOngoingCard.qml`（165 行），替代父文件中 inline 的进行中卡片；`TrayCompanionPopup.qml` 降至 **488 行**。
  - 补齐抽离时丢失的宽度绑定（顶部 Row、标题/时间 Row、标题/副标题 Text、进度条背景），修复了专注标题/副标题与进行中「专注」胶囊被压缩消失的问题；10 截图确认二者恢复。
  - 卡片点击和「专注」胶囊均通过 `openRequested`/`focusRequested` 信号交给父窗口处理；测试新增 `CompanionOngoingCard` 及 `ongoingFocusPill` 解析断言。GUI **54/54**、headless **34/34**。
- **build 122 全天条目与空状态组件**：
  - 抽出 `ui/notifications/CompanionAllDayStrip.qml`（70 行）和 `CompanionEmptyState.qml`（58 行）；`TrayCompanionPopup.qml` 降至 **396 行**。
  - 新增两个组件的 QML 解析断言；通知配置单测改用进程唯一临时目录并为三种配置使用独立文件，全量 GUI CTest 连续三次 **54/54**（修复偶发失败）。
  - 10 号截图使用隔离数据库注入焦点会话与全天事件，显示「全天 期中项目里程碑提交日」；截图后已恢复测试数据库。
- **build 123 完成/稍后列表组件**：
  - 抽出 `ui/notifications/CompanionCompletedSection.qml`（109 行）和 `CompanionLaterSection.qml`（92 行）；`TrayCompanionPopup.qml` 降至 **241 行**。
  - 列表组件接收 `entries`、`count`、`expanded`，通过 `toggleRequested`/`openRequested` 信号与父窗口连接；父文件继续持有 `showCompleted`/`showLater` 状态。
  - GUI 测试为两个组件各构造含多行数据的展开状态并断言解析；GUI **54/54**、headless **34/34**。
  - 10 截图重拍确认完成/稍后折叠头、进行中/下一项与底栏布局未变。
- **第 30/30 轮最终复核（2026-12-15，安装前）**：build 123 全量 GUI CTest **54/54**、headless **34/34** 通过；空闲 60 秒 CPU `0` ticks（**0.000%**），RSS 301,148 kB、PSS 254,477 kB、`Private_Dirty` 115,884 kB。当时最新包 123 仍未安装，已安装仍为 1.2.0-93；用户 `sudo pacman -Syu`（PID 1271933/1271955）自 11:13 起持有 `/var/lib/pacman/db.lck`，安装与重启验收在 30 轮内始终无法执行。该外部阻塞随后在用户结束系统升级后解除（见下一条）。
- **安装与重启验证（2026-12-15 18:19，安装后）**：`sudo -n /usr/local/bin/classflow-update` 成功将 classflow 从 1.2.0-93 升级到 **1.2.0-123**；用户服务已重启并处于 active，MainPID 1606677。对已安装的 `/usr/bin/classflow-mcp` 与 `/usr/bin/classflow --mcp` 运行 MCP 传输校验均通过（initialize/notification/30 tool schemas/annotations/ping/JSON-RPC error/clean EOF），安装后 journal 仅见正常启停。锁文件当时已消失。
- **最新包**：`dist/classflow-1.2.0-123-x86_64.pkg.tar.zst`（SHA-256 `b2b4cfc7f5479d4866f84ad861aeda6889c66ca01e72bc496e3d7890a837cc50`），已安装为 1.2.0-123（用户服务 PID 1606677 运行中）。
- **后续**：AI/日历/云同步设置页的功能集仍与 mac 不同（当前只对齐已有功能样式，未伪造缺失能力）；评估剩余 Qt/QML 缓存与长期私有内存；继续逐屏复核剩余 UI 细节。

#### 2026-12-20 合入上游 Build 54–55 并移植 Core 修复（build 130）

- **上游同步**：本地 fast-forward 至 `05498c5`（macOS Build 55 / Android 28），包含 Build 54 小组件时间线陈旧修复与 Build 55 Core/macOS 修复；保留本地 build 129 提交线，随后移植 Core 修复为 build 130。
- **ZIP 完整性**：`ZipArchive.cpp` 解压增加 4096 条目、128MB 单条目与 256MB 累计上限，STORE 条目大小一致性、已读长度校验、显式 CRC-32 校验与 `zip_fclose` 错误检查；`std::map` 顺序保证归档确定性；新增损坏 payload、确定性归档与 4097 条目拒绝回归。
- **重复与模型**：`CalendarEventProjector::normalizedFrequency` 增加 trim 与 `workday` 别名；新增 `normalizedEndRepeatType`（`until_date`/`until`/`untildate` → `untilDate`），`TaskRecurrence` 与 `normalizeEventRecurrence` 使用归一化规则；`Semester.totalWeeks` 解码限制 1–60，`CourseSchedule` 的 day 1–7、startSection ≥1、endSection ≥startSection；新增别名任务与越界解码回归。
- **ICS / 同步**：`ICSExporter` 按学期时区（`std::chrono::locate_zone` 1970 参考时刻）输出 `TZOFFSETFROM/TZOFFSETTO/TZNAME`，周循环 `1..max(1,totalWeeks)` 且 `showNonCurrentWeekCourses=false` 跳过非活跃周幽灵课表；`SyncEngine` 同 UUID peer 课表原位更新（保留本地非空教室/教师与缺失 customWeeks 回退），不再被重叠启发式吞掉；新增 ICS 时区/幽灵与同 UUID 更新回归。
- **范围说明**：Build 54 的 WidgetKit 时间线 6 小时视界/8 条截断修复不适用于 CachyOS（已有 5 分钟轮询 + 墙钟分钟/午夜本地重算）；macOS 专属提醒/凭据/节次校验改动未移植，CachyOS 保留既有本地实现。
- **验证**：GUI CTest **65/65**、Headless CTest **44/44** 通过；`build 130` 包内 MCP 30 工具传输校验通过；`1.2.0-130` 已安装并重启 plasmashell，Applet-103 几何保持 656×368。
- **交付包**：`dist/classflow-1.2.0-130-x86_64.pkg.tar.zst`（SHA-256 `33dc8dd04c0e700d4bedd5a14790952c5e6b41afdd77f11c834481d20cdf0131`），已本机安装；本地 commit，未 push/未发布。

#### 2026-12-16 build 129：修复小部件卡片圆角安全区、Smart XL 响应式左栏与布局/性能精修

- **用户反馈**：智能双视图左上角「12月…」紧贴卡片圆角并被圆弧截断；希望整体做到 macOS 的干净观感，而不是单独把文字右移。
- **根因**：build 88 给卡面增加 8px 外边距（阴影留白）后，各视图 Loader 仍直接锚定 applet 根节点且内部 padding 只有 10/14px，导致内容实际距卡片边缘仅 2/6px，落在 20px 圆角安全区之外。
- **结构修复**：`WidgetCard` 将全部 Loader 移入 `contentLayer { anchors.fill: card }`，视图 padding 现在从卡片边缘起算（SmartXL/Large 10px、Medium/Small 14px）；`FocusedGridView` 边距相应 28/26→20/18 以保持全宽网格几何不变。新增 `contentLayer` 结构也集中管理五类视图的实例化。
- **macOS 对齐（Smart XL）**：左侧栏宽度按 0.34×宽度响应式收敛（190–232，656 宽约 223），给右侧 7 日网格留出更多列宽；卡片标题/位置 footer 与今日行继续使用 1.2× 固定行高避免中文回退字体撑高重叠；Smart XL 网格间距 3、传入 `fullGridScale`；左侧列表字体/状态胶囊/徽章沿用 build 128 compact 规格。
- **性能/CPU/耗电**：`WidgetTodayList` 由数组 slice 模型改为整数模型 + `items[index]` 查找，分钟刷新时 6 个行 delegate 不再整批销毁重建，仅更新绑定；`WidgetSmartXlView` / `WidgetLargeView` / `WidgetMediumView` 缓存 `visibleToday` 与 `hiddenToday`，避免 `prioritizedToday()`/`remainingToday()` 每分钟重复切片；`WidgetWeekGrid.totalBlocks` 改为轻量计数，不再为判断空状态整表构建两次 block 车道布局；网格卡片 `typography` 每次布局只计算一次（标题/页脚像素由同一结果派生）。
- **截图**：刷新 `49g_plasma_widget_smart_656x368_offscreen.png` 与 `49e_plasma_widget_smart_656x432_offscreen.png`（qml6 离屏、当前用户数据库副本、无可见窗口）。
- **验证**：GUI CTest **60/60**、Headless **39/39**、qmllint 全部 plasmoid QML 通过；离屏 656×368 与 656×432 Smart XL、656×368 focusedGrid 无裁切/无重叠；安装 **1.2.0-129**，重启 plasmashell 后 Applet-103 几何保持 656×368，日志无 ClassFlow QML 错误。
- **交付与限制**：`dist/classflow-1.2.0-129-x86_64.pkg.tar.zst`（SHA-256 `49fd6290f822bb695a204253214bffd0f801efe6e364db0af75a79d9e12bb907`）已本机安装并推送/更新 GitHub Release `v1.2.0`；widget 卡面仍为不透明材质，应用内/独立窗口毛玻璃与真实第三方 WebDAV 等限制不变。

#### 2026-12-16 build 128：智能双视图（Smart XL）排版精修与网格行高修复

- **用户反馈**：切换为「智能双视图」后桌面小部件显示效果不佳。
- **对照 macOS XL Smart 参考（46/47/53）**：
  - 左侧今日列表此前忽略 compact 字号（标题 12、时间 10/9、状态胶囊 9px/18 高、行高上限 44），比 macOS compact 规格偏大；现按 macOS 收至标题 11、时间 10/8（compact）、meta 9、状态胶囊 8px/15 高、内边距 4/5、行高上限 38（Medium 共用 compact 同步受益）；左侧「第 N 周」徽章 18→16、今日计数 10px、行距 4。
  - 中文标题使用系统 CJK 回退字体行高约 1.375×，此前网格卡片标题两行高度超出预算，位置信息 footer 与第二行标题重叠；为卡片标题/左侧行标题与 meta 设置 `Text.FixedHeight` 行高（1.2×/13/11），并给网格卡片标题加底部约束（锚定 footer 顶部 + clip + elide），标题与 footer 不再重叠。
  - 网格根间距 2→3、Smart XL 右侧网格透传 `host.fullGridScale`，与 macOS XL 间距规则一致；右侧网格其余字号/留白按 macOS dense 规格保持。
- **截图**：新增 `docs/showcase/cachyos-2026-12-13/49g_plasma_widget_smart_656x368_offscreen.png`（当前 Applet 656×368、当前用户数据库副本、qml6 离屏渲染，无可见窗口）。
- **验证**：GUI CTest **60/60**、Headless **39/39**、qmllint 全部 plasmoid QML 通过；安装 **1.2.0-128**，重启 plasmashell 后 Applet-103 几何保持 656×368。
- **交付与限制**：`dist/classflow-1.2.0-128-x86_64.pkg.tar.zst`（SHA-256 `a482a96904d87ff26ed4dccb74e4b8a7d821b29031862824455c0184b71ffecf`）已本机安装并推送/更新 GitHub Release `v1.2.0`；右侧网格在 1x 离屏下沿用 macOS dense 8pt 规格，真实高 DPI 缩放效果以桌面合成器为准。

#### 2026-12-16 build 126–127：桌面小部件右键切换显示模式与即时刷新

- **用户反馈**：桌面上无法像 macOS 那样选择「智能双视图 / 仅课程 / 聚焦周表」；此前模式与时间轴设置只藏在主程序「更多 → 桌面小组件」弹窗，Plasma 小部件右键菜单没有入口，且主程序修改后需等待 5 分钟轮询才会更新。
- **右键直接切换**：plasmoid `main.qml` 新增 `Plasmoid.contextualActions`（「智能双视图」「仅课程」「聚焦周表」+ 分隔符 +「时间轴：智能适配」「时间轴：全天 08:00-23:00」），`contextualActionsAboutToShow` 时按当前 `widget-data` 同步勾选态；选择后调用新增 CLI，并在命令完成后立即以 `refresh(true)` 重新拉取 `--widget-data`，不必重启 plasmashell 或等待轮询。
- **CLI 与 IPC**：新增 `classflow --set-widget-display-mode <smart|coursesOnly|focusedGrid>` 与 `--set-widget-time-range <auto|fullDay>`（非法值返回 2）。build 126+ 主程序监听独立的 `classflow-widget-settings.sock`，收到 `settingsPatch` 后 `updateSettings` + `flushPendingWrites()` 落盘再回 `ok`；若独立 socket 不存在（主程序未运行或仍是旧版），直接原子更新 `database.json`，避免向旧版 `classflow-gui.sock` 发送未知请求而触发主窗口弹出。
- **文案**：`WidgetDialog` 更新说明为每 5 分钟轮询并提示可在桌面小部件右键直接切换并立即生效，修正旧文案“每 60 秒”。
- **验证**：GUI CTest **60/60**、Headless **39/39**、`qmllint` 通过；隔离环境验证直写 DB、新版 IPC 新 socket+ack、仅旧 socket 时不发送请求并回退直写 DB；安装 **1.2.0-127**，重启 plasmashell 后 Applet-103 几何保持 **656×368**，plasmashell 日志无 ClassFlow QML 错误；未弹出可见测试窗口。
- **交付与限制**：`dist/classflow-1.2.0-127-x86_64.pkg.tar.zst`（SHA-256 `bdf82cdefc67e3d00c9ef1266504edd309699e3598bf41570f4d4e58796dccc4`）已本机安装并推送/更新 GitHub Release `v1.2.0`。用户主程序 PID 200419（16:26 启动）仍为升级前旧进程；旧进程运行期间右键切换走直写 DB 回退路径，主程序重开后使用独立 socket IPC 与更新后的 WidgetDialog 文案。旧版主程序在 WidgetDialog 中改模式仍需等下一次 5 分钟轮询或右键切换。

#### 2026-12-16 build 125：同步上游 macOS Build 52–53、Widget 精修与拆分、Companion 缓存及内存/功耗优化

- **上游合并**：合并 `origin/main`（`63ca175` macOS Build 52、`ce0bca5` macOS Build 53），更新 macOS Swift 小组件、测试、48 屏截图与 dist 中的 macOS build 53 产物；上游旧 CachyOS 并行补丁（旧路径 `platform/NotificationService.cpp` 等）已被本地 `platform/notifications/` 架构覆盖，保留本地实现并确认课程优先通知/每日摘要过滤回归通过。
- **macOS Build 52–53 对齐（Widget）**：
  - `WidgetHeaderBar` 改为单行紧凑布局（周次/星期 + 内联日期范围/学期 + 小号状态胶囊），高度 22/19（compact）。
  - `WidgetWeekGrid` 表头高度 30→26，月轴 9/9.5pt 与 7/7.5pt、星期 8.5/9pt、日期徽章 15/16px 圆角 5，网格间距与标题行收紧；`gridCardTypography` 按栈对齐 Build 52：52/70pt 高度分档 +1pt 标题字号，footer +0.5pt，行高 `字号 × 1.2`，保留 footer 让位与 1–9 行预算。
  - Smart XL 右栏移除重复的周次/日期头部（与 macOS Build 53 `showsHeaderBar: false` 等价），左栏 244→232、双栏间距 11→9、内边距 14→10、列表间距收紧；Large 智能列表同步收紧 Header/周条/今日行边距与行高。
- **代码结构**：`WidgetCard.qml` 从 1189 行拆为约 500 行的数据/主题壳 + `WidgetLargeView`、`WidgetSmartXlView`、`WidgetFocusedGridView`、`WidgetMediumView`、`WidgetSmallView` 五个独立视图组件；五个 Layout 均通过 `Loader` 只实例化当前激活尺寸，减少 plasmashell 中同时存在的 QML 树/绑定与 delegate。
- **性能/CPU/耗电**：`MenuBarTimelinePolicy` 新增 `MenuBarDayTemplate` + `snapshotFromTemplate()`；`AppState` 的 Companion 快照按 `revision:currentWeek:today` 缓存当天投影/事件/冲突过滤结果，分钟 tick 只按 `nowMinutes` 重分区条目；选中日议程模型也按 `revision:week:day:date` 缓存，分钟更新不再重建 QVariant 列表。新增 `CompanionDayTemplateMatchesFullBuildAcrossMinuteTicks`。
- **内存**：托盘伴侣弹层隐藏 5 分钟后将 `contentLoaded` 置 false 并调用 `ProcessMemory.scheduleCleanup()`（延迟删除 + QML GC + `malloc_trim`）；保留快速重开时的即时加载路径。
- **测试/验证**：新增 `WidgetTypographyQmlTest` 覆盖 30/52/70pt 宽/密字号分档与单行头部高度；GUI CTest **60/60**、Headless CTest **39/39**、`qmllint` 全部 QML、离屏启动无 QML 错误；qml6 离屏覆盖 focusedGrid 656×320/656×336/656×368/648×308、smart 656×432/648×648、Smart XL 去重与 Medium/Small 回退。Widget 截图已更新/新增（49b/49d/49e/49f）。
- **交付与安装**：`dist/classflow-1.2.0-125-x86_64.pkg.tar.zst`（SHA-256 `1406b45b5b52d994563202152107e76e07dc35d10767c4ed81039be0a3ee1775`）已通过包内 `--widget-data`/MCP 校验并本机安装为 **1.2.0-125**；重启 plasmashell 后 Applet-103 当前几何为 **656×336**（用户已调整；未擅自修改几何）。未启动可见测试窗口；Widget 截图由 qml6 离屏渲染。
- **运行与发布状态**：`main` 已推送至 `origin/main`（合并 `1ca956f`、build 125 `7890361`、包产物 `8d46f86`）；`7890361` 的 ClassFlow CI run `49715899252` 成功，`8d46f86` 的 CI run `49717065022` 成功（Swift 4m42s + Foundation 14s）。首次 Release run `49715899139` 因 `dist/classflow-1.2.0-125-x86_64.pkg.tar.zst` 被 `.gitignore` 忽略未入 checkout 而失败；`8d46f86` 以 `git add -f` 补入包与 `.sha256` 后，手动 `gh workflow run release.yml --ref main -f tag=v1.2.0`（run `49717301535`）成功更新 `v1.2.0` Release：新增 build 125 包（5,174,944 字节）与 `.sha256`，并刷新 macOS build 53 DMG/ZIP/Showcase、Android build 27 预览、ChatGPT 插件及 `SHA256SUMS.txt`；下载发布 `.sha256` 校验与本地 `1406b45b5b52d994563202152107e76e07dc35d10767c4ed81039be0a3ee1775` 一致，发布正文含 build 125 段。同步将本地 `dist/SHA256SUMS.txt` 对齐为发布版（不再含旧 build 47/28 行）。
- **后续**：当前用户主程序 PID 77792（2026-12-16 00:07 启动，安装 125 前启动，仍是旧内存版本；未擅自重启）。用户方便时重开应用加载 125；真实第三方 WebDAV 与 macOS 实机 WidgetKit 仍为 `[UNVERIFIED]`。

#### 2026-12-16 build 124：功耗/内存、云同步空闲写放大修复与提醒/待办 UI 精修

- **提醒 HUD 修复**：`ReminderHudWindow.qml` 的倒计时文本此前只调用 `Date.now()`，15 秒 Timer 递增 `hud.tick` 没有形成 QML 依赖，导致徽标不会从“15 分钟后”更新到“现在开始”；现在函数读取 `hud.tick` 作为响应式依赖。副标题也不再因存在 countdown 徽标而隐藏，与 macOS 16/17 的“标题 + 副标题 + 正文 + 倒计时”结构一致。离屏截图见 `docs/showcase/cachyos-2026-12-13/16b_reminder_hud_subtitle_offscreen.png`。
- **日程待办 UI**：`AgendaTaskPanel.qml` 右侧裸计时图标改为 macOS 风格的「时钟 + 25m」时长胶囊，点击开始专注；任务行改为裁剪式布局，标题 `fillWidth` + elide，避免窄窗口时标签/胶囊溢出卡片。更新后的真实离屏 1700×1150 截图见 `04b_agenda_task_duration_offscreen.png`。
- **学习页功耗**：`StudyFocusView` 新增 `pageActive`，由 MainWindow 按当前 tab、窗口可见/最小化状态传入；引语 45 秒 Timer 只在学习页可见且处于「专注时钟」子页时运行，不再在后台页面空转。
- **内存回收**：`ProcessMemory.scheduleCleanup()` 在 0ms Timer 中先执行 `QEvent::DeferredDelete`，再调用 `QQmlEngine::collectGarbage()`，最后 `malloc_trim(0)`；替换关闭弹窗/非活跃页/统计面板卸载路径中的立即 trim。GUI 测试覆盖该单例调用；不再在 Loader 对象尚未真正析构时过早 trim。
- **Widget 功耗与跨日**：`WidgetCard.recomputeLiveData` 对同一天也按当前 `nowMinutes` 重算 `today/ongoing/next/completed`，并保留 allDay；`main.qml` 新增墙钟分钟对齐 Timer，只递增 `clockTick`，Widget 数据拉取从 60 秒降为 **5 分钟**，`onExpandedChanged` 仍即时刷新，午夜 Timer 额外调用 `root.refresh()` 让全天事件及时更新；tooltip/compact 使用 `effectiveData` 快照而非上次拉取值。qml6 离屏 656×368 / 656×320 / 648×308 / 648×648 / 560×274 无裁切，656×368 实际尺寸截图见 `49d_plasma_widget_656x368_offscreen.png`。
- **云同步空闲写放大修复**：新增持久化 canvas 状态指纹（`cloud_sync.json` 的 `stateFingerprint`）；`SyncEngine` 仅在上传本地操作、首次 bootstrap、或检测到未走 `recordOperation` 的直接变更时发布 snapshot/manifest。普通空闲同步不再 `++localSequence_`、不再每轮重写 snapshot/manifest，也不会因为下载 peer 快照而触发跨设备序号乒乓；远端 endpoint/bucket/pathPrefix 改变时清空指纹与 peer 序号，强制一次 bootstrap 发布。新增 `IdleSyncKeepsSequenceAndSnapshotStable` 回归。
- **递归投影性能**：`CalendarEventProjector::occurrenceDates` 新增 `fromDate` 参数；对非 count 限制的重复日程从投影窗口（含跨天天数）开始枚举，避免从数年前逐日遍历；count 限制仍从系列原点计数，多日跨周尾段不会漏项。新增长历史 weekly/customDays 与 count 终止回归，headless 测试 37 项。
- **其它潜在 bug**：`SystemNotificationState` 的 `Inhibited` 改为异步 `Properties.Get`，避免通知设置窗口被无响应 daemon 阻塞；S3/WebDAV libcurl 增加 `CURLOPT_NOSIGNAL`；WebDAV PROPFIND 识别带命名空间/属性/显式闭合标签的 collection 与尾部 `/`，S3 `listObjects("/")` 避免空字符串 `back()` UB；`WallpaperCache.setActivePath` 清理亮度缓存，壁纸 `Image` 不再重复写入 Qt pixmap 缓存；AppState 午夜刷新补充 `recomputeAnalyticsCache()`，热力图/趋势跨日不再陈旧。
- **验证与交付**：GUI CTest **58/58**、headless CTest **37/37**、`qmllint` 全部 QML 通过；离屏 `classflow` 启动无 QML 错误；qml6 widget 五尺寸离屏渲染通过；安装包 `dist/classflow-1.2.0-124-x86_64.pkg.tar.zst`（SHA-256 `24a40e16466faac50ac406e26181e4e153df287fc51af8cfc741170712ba1e95`）已安装为 1.2.0-124；plasmashell 重启后 Applet-103 几何仍为 656×368。为遵守用户“不再弹测试窗口”的要求，本轮截图通过 offscreen `grabWindow`/qml6 完成，未由本轮启动可见主程序；用户主程序 PID 51603 自 22:52 运行（安装 124 前启动），未擅自重启。
- **限制**：Plasma widget 卡面仍不透明；应用内 FrostedMaterial 仍为打开时快照；Qt/QML 缓存使卸载后私有内存仍高于启动；真实第三方 WebDAV 仍为 `[UNVERIFIED]`；本轮无可见主程序会话截图，旧 04/16 的桌面级截图保留，新增 04b/16b/49d 为离屏补充。

#### 2026-12-15 颜色专项对齐：macOS 系统蓝、卡片对比度与统计配色（build 90）

- **用户反馈**：要求按 macOS 48 图逐屏再精修，并明确指出 CachyOS 颜色显示明显不如 macOS。
- **强调色**：`Theme.accent` 不再跟随 KDE Breeze `#3DAEE9`，改为 macOS 系统蓝（浅色 `#007AFF` / 深色 `#0A84FF`），`accentPressed` 相应调整；`Theme.greenAccent` 改为 macOS 自适应绿（浅色 `#1E8E3E` / 深色 `#30D158`），`amberAccent` 改为 `.orange` `#FF9500`；所有标签/胶囊/开关/选中态随之更新。
- **课程/日程卡**：`CourseCard` 去掉投影与默认彩色描边（`cardBorderColorMode = none` 时透明，仅 `subtle`/`cardColor` 才画）；卡片填充、`cardTextColor` 的 `isLight` 阈值（0.74→0.62）、暗/浅色文字、当前/非本周透明度、日程卡强调条与事件标签底色/文字全部按 macOS `CourseCardView` 公式；卡片 `center` 偏好保持用户设置不变。`TodayAgendaView` 的 hero 改为 `color → color@0.85` 渐变、按颜色亮度选深色/白色前景与「查看详情」按钮文字；日程星期胶囊选中态改为实心强调蓝 + 白字，容器/胶囊尺寸与日期字号对齐。
- **统计页**：热力图由红色阶改为 macOS 的强调蓝四级（0.32/0.58/0.82/1.0）；环形图/图例采用 macOS 调色（accent、#5B7FB5、#56A3A6、#C47A45、#9B59B6、#3498DB）；趋势图柱与折线改为系统蓝/琥珀色，当前项使用强调蓝；四张指标卡改为 macOS 数值色、单位拆分、圆角 14/内边距 15/描边 `primary@0.09`；Canvas 调色板预计算以避开 Qt 6 Canvas 上下文对 Theme 单例的解析问题（`palette` 重命名为 `chartPalette` 避免覆盖 QQuickItem 属性）。
- **设置与弹层**：新增 `Theme.windowBg`（浅 `#ECECEC` / 深 `#1E1E1E`），`SheetBackground` 支持 `sheetColor`；设置窗口背景与内容区改为 `windowBg`，卡片 `#FCFCFC`，`AppearanceDialog`/`CourseEditDialog`/`SettingsSyncTab` 同步；灰色/白色规则与 macOS AppKit 背景色一致。
- **其余**：底部标签栏对齐 macOS（胶囊 40、标签 32、字号 13、间距 6）；课表今日列改为 `accent@0.045` 填充 + `accent@0.16` 描边，今日空槽 `white@0.04`；工具栏标题间距/图标大小、学习子标签字号；`WeekdayChipPicker` 选中填充 accent + 白字与 macOS 顺序；`focusDetailText` 去掉任务标题、改用 macOS compact duration 与倒计时目标文案，并为 `FocusSession` 补测试；明亮模式壁纸 `aurora`/`midnight` 预设改为 macOS 的浅色渐变并统一 0.5 stop；小组件状态绿标签文字改为 `#1E8E3E`。
- **验证**：GUI CTest **52/52**、headless CTest **34/34**；`qmllint` 全部改动的 QML；隔离实例通过 KWin ScreenShot2 抓取 01 课表、04 日程、06 学习、20 设置并刷新 showcase；安装 `1.2.0-90`，重启主程序用户服务与 plasmashell，Applet-103 仍为 656×320，无需删除重加。
- **限制**：验证期间用户会话已锁定，无法真实点击统计子页与课程 popover 重新截图（08/12 暂保留 build 89 图片）；已通过离屏/启动路径确认颜色代码与卡片样式，待解锁后补截。
- **交付包**：`dist/classflow-1.2.0-90-x86_64.pkg.tar.zst`（SHA-256 `9779c9ac8be1e3f63599b2cb97f39584b80971609aa543117205c972513a3e72`），已本机安装，未发布。

#### 2026-12-15 主窗口逐屏视觉对齐：popover 锚点/箭头、托盘伴侣、最近专注记录（build 89）

- **用户反馈**：2026-12-15 指出课程页 popover 箭头位置不对、托盘伴侣页脚与整卡过大且粗糙、学习页「最近专注记录」与 macOS 不一致，并要求按 macOS 截图逐页复查。
- **课程详情 popover**：修正 `arrowEdge` 语义与背景箭头方向（弹出层在卡片右侧时箭头画在左缘），`cardRectForItem` 改为 `gridCanvas.mapToItem(null, …)` 返回窗口坐标并计入滚动；`placePopoverForItem` 改为 `Qt.callLater` 等 Popup 内容完成布局后再定位，避免高度为 0/错位；切换底部 tab 时关闭 popover。
- **popover 视觉**：宽 348 / 内边距 16，标题 16、明细正文/标签 12、图标 12、标签列 32、明细行距 8、备注行顶部对齐；事件色条 8×28；专注按钮 32px 并加渐变；底部按钮 28px / 圆角 6；取消/冲突提示 28px 并移除卡片内多余的「恢复上课」链接；卡面改中性灰 `#F2F2F3`（深色 `#1D1D1F`）。
- **托盘伴侣**：页脚重做为 macOS 样式：蓝色胶囊「打开主课表」、24×24 图标按钮（+ / 设置）、退出按钮自适应宽度；主字体降到 11–13、下一项/进行中卡片内边距 10、焦点横幅 86px/按钮 22px、空状态 56px、紧凑行 34px 并隐藏空副标题；面板改中性灰；`打开主课表` 不再占用整行文本。
- **最近专注记录**：按 macOS `StudyRecentRecordsCard` 重写：卡片圆角 16/内边距 18/列距 14，标题 15、计数用 records 数量并补红色「清空历史」及确认弹窗；记录行使用 `RowLayout`，模式胶囊、13pt 等宽粗体时长、11pt 时间、无课程时行高 34（有课程 46）、圆角 11 + 细边框；行数仍取前 5 条。
- **其他同步对齐**：课表轴宽 52→44、月/星期/日期字号 14/13/12→13/12/11、节次字号 14→13；日程页头部 20→14、周胶囊 13→12、日选择 13/10→11/9、卡片圆角 18/20→16/18、标题 17→15、行高 68→62；设置窗口标题 20→16、分类栏 48→44/字号 13→12、内容滚动区高度与分组标题调整并保证 General 页一屏显示；快速操作 popover 320×244→300×232、图标圆 42→44；卡片冲突角标改橙底白感叹号；弹层背景统一中性灰；学习/统计卡片圆角 20/18→16。
- **验证**：GUI CTest **52/52**、headless CTest **34/34**；`qmllint`；隔离实例真机截图确认课程 popover 箭头指向卡片、popover 在切 tab 后关闭、伴侣页脚为蓝色胶囊、最近专注记录四行紧凑显示、设置 General 页一屏显示、日程/课表表头字号对齐；安装 `1.2.0-89` 并重启 plasmashell，Applet-103 仍为 656×320；同时重启了用户级 `app-org.classflow.ClassFlow@….service`，让运行中的主程序加载新版本（此前进程自 2026-12-14 09:48 起未重启）。
- **交付包**：`dist/classflow-1.2.0-89-x86_64.pkg.tar.zst`（SHA-256 `a6c61472b50a76da3d81ccc65961cbdbbe5c2e7847988ed02895d343588de526`），已本机安装，未发布。

#### 2026-12-15 小组件视觉留白与 7 日网格对齐（build 88）

- **用户反馈**：build 87 安装到桌面后的 widget 仍显得偏「基础显示」；本轮只调整排版、间距与网格观感，不改变 7 日 `focusedGrid`、四尺寸映射和 Applet 几何。
- **外框留白**：`WidgetCard.qml` 卡面从贴边 2px 改为 8px 外边距（给软阴影留出空间）、圆角 24→20；全宽网格内容改为左/右 28、上/下 26 留白。648×308 下标题、周条、08:00 线、16:00 线与 7 列宽度均与 macOS 参考对齐（内容区从 14px 扩到 26–28px，列宽约 75–76px）。
- **网格重排（`WidgetWeekGrid.qml`）**：移除 7 列之间的 1px 竖向表格线，只保留圆角日列底色与水平小时线；补上 macOS 的 4pt 时间轴/日列间距；时间范围映射到完整网格高度（移除上下 7px 内缩），首尾小时线贴网格边缘，时间标签按 macOS 方式在顶/底裁剪；日列圆角 5→4；网格头部高度统一 30、垂直间距减为 2/4，保证加留白后 648×308 / 656×320 仍完整显示 08:00–16:00。
- **回归**：Small / Medium / Large / XL 与 648×648 dense Large 全部复测；648×308、656×320、656×432、560×274、715×354 均无溢出或裁切。
- **验证**：GUI CTest **52/52**、headless CTest **34/34**；`qmllint` 5 个 Plasma QML；qml6 离屏 648×308 / 656×320 / 656×432 / 560×274 / 648×648 / 715×354 / 364×382 / 364×170 / 170×170；安装 `1.2.0-88` 后重启 plasmashell，真实桌面 Applet-103 仍为 656×320（2048×1152 逻辑 @1.25，物理 820×400），未删除重加。
- **交付包**：`dist/classflow-1.2.0-88-x86_64.pkg.tar.zst`（SHA-256 `dd3259d14a8faabcb3b7bbe26d2ee57678c69d714ee5c9c3ac6852c3b807fc9d`），已本机安装，未发布。

#### 2026-12-15 小组件 14 天预载与跨午夜翻转、视觉细节对齐和 WebDAV 真 HTTP 回环测试（build 85–87）

- **14 天预测载荷**：`WidgetDataFormatter` 新增 `nextWeekNumber` / `nextWeekSchedule`，结构与当前周 `weekSchedule` 一致；周表生成改为按当前学期过滤课程与日历事件，避免多学期数据库互相串课，并复用 `CourseEventConflictResolver` 的课程优先规则。
- **跨午夜/跨周无刷新翻转**：`WidgetCard.qml` 移植 macOS `WidgetWeekLayoutEngine.recomputeLivePayload`：同周内按日期从 `weekSchedule` 切换 `today` 与进行中/下一项；周日→周一提升 `nextWeekSchedule` 并清空 `nextWeekNumber`；离线超过 14 天时清空过期今日数据，避免把昨天的课当成今天。`main.qml` 增加本地午夜 Timer，只递增 `clockTick`，不再等待 60 秒的 `classflow --widget-data` 轮询。
- **Widget 视觉细节**：按 macOS `WidgetWeekGridView` 对齐 footer 阈值（教室 ≥24pt、时间 ≥28pt、起止区间 ≥66pt）、课程 `deepShade` 文本、课程 Bold / 日程 DemiBold、2.5pt 事件强调条、课程顶部高光与 0.5pt 描边、数值等宽字体；横向宽高比 ≥1.25 的 XL slot（含当前 656×432）使用完整 `08:00` 时刻轴与起止时间，方形 648×648 仍走 dense Large。
- **WebDAV 真 HTTP 回环验证**：新增 `M2WebDAVTest.LiveHttpServerRecursiveMkcolAndPathPrefixRoundtrip`，在回环地址启动严格 WebDAV 服务器，覆盖 Basic Auth、409 → 递归 MKCOL（405 容错）→ PUT 重试、GET/HEAD/PROPFIND/DELETE 与嵌套 `pathPrefix` 归一化，走真实 libcurl；第三方 WebDAV 服务仍需 `[UNVERIFIED]`。
- **自动化回归**：新增 `M3WaybarTest.WidgetPayloadPreloadsNextWeekForLocalMidnightRollover` 与 `WidgetRolloverQmlTest`（qml6 离屏，覆盖同周跨日、跨周提升、14 天外清空）；GUI CTest **52/52**、headless CTest **34/34**。
- **验证**：`qmllint` 5 个 Plasma QML 文件；qml6 离屏 560×274 / 648×308 / 648×648 / 656×432；安装后 `plasmawindowed` 656×432；包内 `--widget-data`（含 nextWeek 7 天）、offscreen、MCP 30 工具、SHA-256 均通过。桌面已安装 `1.2.0-87` 并重启 plasmashell，无需移除重加。
- **交付包**：`dist/classflow-1.2.0-87-x86_64.pkg.tar.zst`（SHA-256 `e2b71ca1324c7df8952af7b31be0feaa084731d739d826caa5160ab64c60852f`），已本机安装，未发布。

#### 2026-12-14 同步 macOS Build 50–51：小组件自适应排版、同步/ZIP 加固与课程优先通知（build 84）

- **上游基线**：`origin/main` 快进至 `126f2c6`（macOS Build 51 / Android 28），包含 Build 50 `adaptive widget typography / latent-bug hardening / module split` 与 Build 51 `course conflicts suppress event reminders`。
- **Widget 高度感知排版（Build 50 核心）**：在 `WidgetWeekGrid.qml` 移植 `WidgetWeekLayoutEngine.gridCardTypography`：按卡片实测高度、列宽、课程/日程类型与 footer 预算动态计算 1–9 行标题；行数严格向下取整；footer 挤占标题时优先标题（去掉 footer 能多显示标题行即隐藏 footer）。648×308 下 `科研深度工作 A` 与 `技术学习与实践` 不再被固定 2 行截断。Small 倒计时角标改为 `N分后`。
- **字体**：Inter Regular/Medium/SemiBold/Bold 随 plasmoid 打包到 `contents/fonts/`，数字、日期、时间和英文标题使用 Inter，中文自动回退 Noto Sans CJK；避免依赖 plasmashell 字体环境。
- **Build 51 课程优先通知**：新增 `core/engine/TimelineItemOverlap.h` 与 `CourseEventConflictResolver.h`；`NotificationPlanner::buildCalendarAlerts` 与 `buildDailyBriefings` 过滤与当前周课程同日重叠的定时日程，全天日程保留。新增 `M4NotificationParityTest.CourseSuppressesOverlappingTimedEventReminder`。
- **Build 50 同步/IO 加固**：`ZipArchive` 新增 129MB 回归用例；`SyncEngine` 上传前快照 pending batch，上传期间新操作留在队列，manifest 只声明已上传的 `publishedSequence`；失败时批次回队列。`ZipArchive` 单条目 128 MB 解压上限并新增 129MB 回归用例；`WebDAVStorageProvider` 已有递归 MKCOL 与 pathPrefix 归一化，保持并通过测试。
- **验证**：GUI CTest 49/49（新增通知冲突 + 129MB ZIP 上限用例）、headless CTest 31/31；`qmllint`、qml6 648×308/560×274/648×648、plasmawindowed 真实 656×304、129MB ZIP 拒绝、包内 `--widget-data`/offscreen/MCP 30 工具/SHA-256 通过。桌面已安装 `1.2.0-84` 并重启 plasmashell，无需移除重加。
- **交付包**：`dist/classflow-1.2.0-84-x86_64.pkg.tar.zst`（SHA-256 `607ec13ba6a1ac218e135ec2ae8cae2fc587939faee079669d1aba5db4766075`），已本机安装，未发布。

#### 2026-12-14 按 macOS 四尺寸 Widget 真源重写 + 紧凑自适应（build 82）

- **对照真源**：macOS `ClassFlowWidgetExtension.swift` 注册 3 个 Widget kind，但实际呈现 4 个 family：`NextClassWidget`（systemSmall）、`TodayClassesWidget`（systemMedium）、`WeekOverviewWidget`（systemLarge + systemExtraLarge）。`WeekOverviewWidgetView` 再按 `weekDisplayMode` 分 `smartLargeView`、`smartExtraLargeView` 与 `proportionalGridView`。Linux 单 Plasma applet 按内容区尺寸映射这 4 个 family。
- **用户截图对应的模式**：4 个 widget 是 Small / Medium / Large / XL，其中 Large 与 XL 都是 **focusedGrid** 全宽 7 日网格（右上是「上午–午后」），不是默认 smart 双栏。build 82 默认 `focusedGrid`；`proportionalGridView` 在 Large 和 XL 都生效。
- **桌面白卡**：WidgetCard 改为不透明 `#FFFFFF → #F8F9FB`（深色 `#1E1F23 → #141518`）大圆角卡片，去掉壁纸透底；事件淡色底 + 3pt 强调条 + 主题深色文字，课程实色底 + 白/深色文字。
- **紧凑自适应（解决 Plasma 上 7 列缩小后不可读）**：
  - 桌面实际尺寸固定为 macOS XL 比例：约 `656×304`（参考图为 `648×308`），完整 7 日时间网格，不再用 5 日/议程替代。
  - 按 macOS 密度收紧字号/间距：XL 时间标签 `08:00`，Large 为 `08`，事件卡标题 8–9，短事件只显示标题，长事件显示标题 + 时间/地点。
  - 只有小于 `520×250` 才回退到议程，避免真正不可读的尺寸。
  - 截图：`docs/showcase/cachyos-2026-12-13/49b_plasma_widget_compact.png`。
- **Medium / Small**：Medium 保持左侧日期柱 + 3 条今日卡；Small 保持下一节/进行中卡片；今日列表按 `prioritizeTodayItems` 从进行中/下一项开始取窗口并自适应行高。
- **数据/设置**：`itemJson` 输出 `isOngoing`、`isEvent`、`startsInMinutes`、`remainingMinutes`；顶层输出 `headerColor`、`cardOpacity`、`cardCornerRadius`、`showAtPrefixForRoom`。`widgetWeekDisplayMode` 默认 `focusedGrid`，`WidgetDialog` 可切「智能双视图 / 仅课程 / 聚焦周表」与时间轴范围。
- **验证**：GUI CTest 47/47、headless CTest 30/30；5 个 Plasma QML 文件 `qmllint` 通过；qml6 渲染 640×360（5 工作日）、816×448（7 日）、560×274、500×250（议程回退）零 warning；真实桌面安装 1.2.0-77 后 plasmashell 重启自动加载，无需移除重加；包内 `--widget-data`、offscreen、MCP 30 工具、SHA-256 通过。
- **交付/安装**：`dist/classflow-1.2.0-82-x86_64.pkg.tar.zst`（SHA-256 `78378d1319b58e35416e1c58bb74c86c30982b97863e56b851639383a70bf207`）已在本机安装为 `classflow 1.2.0-82` 并重启 `plasmashell`；桌面 applet 几何调整为 656×304。未发布。

#### 2026-12-14 同步 macOS Build 49、Widget 深链与滚动定位（build 64）

- **上游更新**：`origin/main` 到 `a6ec37a`（macOS Build 49，48 屏）。保留 CachyOS 本地代码，合并上游 macOS/文档/截图；`docs/CACHYOS_MACOS_PARITY.md` 合并模块 13 与本地 13.1–13.5。
- **Plasma Widget 重做为 macOS Large/XL**：新增 `WidgetCard/WidgetHeaderBar/WidgetTodayList/WidgetWeekGrid`；Large = 周标题 + 7 日周条（课程色点）+ 今日列表；XL = 左侧今日列表 + 右侧 8:00–22:00 时间比例周网格。Widget 数据包含当前周日历事件，课程优先屏蔽同槽事件。
- **Widget 点击深链**：`WidgetTodayList`/`WidgetWeekGrid` 支持按 occurrence id 点击；点击后执行 `classflow --open-item <id>`，主程序通过 `QLocalServer` 接收并切周/切日、滚动到卡片、贴卡弹窗。点击空白/标题则唤起主窗口。
- **单实例 IPC**：`main.cpp` 增加 `QLocalServer/QLocalSocket`；第二次启动把 `--open-item`/`--open-tab` 转发给已运行实例，不再静默退出。新增 `AppState::openOccurrenceById()` 与 `TimetableGridView::scrollToCardById()`；`AppState::showMainWindowRequested` 现在真正显示/置前主窗口。
- **性能/耗电**：Widget 数据轮询 15s→60s，Timer 移入 fullRepresentation；移除未使用 `WallpaperBlurProvider`；减少 Widget delegate 数量。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`（Plasma 组件逐文件）、fresh-data offscreen、Widget Large/XL 真实数据渲染、包内 `--widget-data`、offscreen 启动、MCP 30 工具传输、IPC 二次启动转发与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-64-x86_64.pkg.tar.zst`（SHA-256 `1e1096a428943cfc2630900713ee28f3d00e6cfd08c16bdd0ac01b32b1743804`），未安装、未发布。

#### 2026-12-13 同步 macOS Build 47 / 48 屏视觉基准（build 61）

- **拉取上游**：`origin/main` 更新到 `7dfb2a3`（macOS Build 47，48 屏 Showcase）。处理冲突时保留 CachyOS 本地实现，macOS 源码/文档/截图以上游为准；`docs/CACHYOS_MACOS_PARITY.md` 手工合并上游模块 11–12 与本地 13.1/13.2。
- **偏好设置**：窗口从 660×600 收紧到 **530×530**（与 macOS Build 41–47 一致），标题 20、完成 15；“主题色彩→主题外观”“系统托盘伴侣常驻→菜单栏常驻图标”“数据与历史管理→数据管理”“专注成果历史记录→专注记录”；行高/间距压缩后 530×530 内完整显示全部通用设置。
- **今日角标**：深色模式默认角标改为 macOS Build 47 的 `#E86C62` 珊瑚红（自定义表头色仍优先），浅色仍为 `#1F1F1F`。
- **日程卡样式**：日历事件改为 macOS Build 47 的淡色半透明卡（浅色 0.16 / 深色 0.30）+ 左侧 3pt 强调竖条 + 事件专用文字色；课程卡保持饱和色，事件标题为 DemiBold。
- **弹层尺寸**：课程编辑 500×600、日程/待办 480×580、粘贴 JSON 480×380、小组件 640×640，接近 Build 47 参考；粘贴 JSON 改为顶部说明 + 白色文本卡 + 左下“从剪贴板粘贴”/右下“解析并导入”。
- **文档**：合并上游 `docs/MACOS_MAINTENANCE.md`、`DESIGN_SYSTEM.md` 的 Build 41–47 视觉规范；`docs/CACHYOS_PARITY_AUDIT_2026-12-13.md` 更新到 48 屏。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`、fresh-data offscreen、包内 Plasma 小组件 lint、`--widget-data`、offscreen 启动、MCP 30 工具传输与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-61-x86_64.pkg.tar.zst`（SHA-256 `73bed7b997e14294dcd258803265cb2c40e35679f3daec0dc3c1cce684453d6d`），未安装、未发布。

#### 2026-12-13 CachyOS 代码结构对齐 macOS（build 60）

- **目录域划分**：`app/` 拆为 `state/`（AppState 聚合与模型/变更/同步 IO）和 `cloud/`（凭据与云任务）；`platform/` 拆为 `notifications/`、`secrets/`、`wallpaper/`、`integrations/`、`tray/`；`mcp/` 拆为 `transport/`、`schemas/`、`handlers/`；`ui/` 拆为 `components/`、`mainwindow/`、`coursedetail/`、`sectiontime/`、`notifications/`、`settings/`、`widgets/`；测试拆为 `tests/core/`、`sync/`、`integrations/`、`ui/`。
- **MCP handler 域拆分**：原 2361 行 `MCPHandlers.cpp` 拆为 Query / Course / Calendar / Task / Focus / Management 六个域文件 + 共享 `MCPHandlerHelpers.h`；`invoke` 分发、构造与 `saveAndNotify` 保留在核心文件，公开 API 不变。
- **QML 域拆分**：`MainWindow.qml`、工具栏、课表、日程、专注、底栏归入 `ui/mainwindow/`；详情/编辑/导入/学期弹层归入 `ui/coursedetail/`；作息方案与节次编辑归入 `ui/sectiontime/`；提醒 HUD、专注胶囊、托盘伴侣归入 `ui/notifications/`；WidgetDialog 归入 `ui/widgets/`。
- **文档**：新增 `docs/CACHYOS_CODE_STRUCTURE.md`（macOS ↔ CachyOS 域映射、QML/ MCP/测试约定、新增功能落点）；`AGENTS.md` 增加 CachyOS 代码组织章节；`apps/cachyos/README.md` 说明构建与目录。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`、fresh-data offscreen、包内 Plasma 小组件 lint、`--widget-data`、offscreen 启动、MCP 30 工具传输与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-60-x86_64.pkg.tar.zst`（SHA-256 `7f5f6be300cda4e4aee0961dcf11ea5a8288e1e409533b6553df69d15ca7a8dc`），未安装、未发布。

#### 2026-12-13 GitHub macOS 同步核对

- `git fetch origin`：`origin/main` 仍为 `e291a8be25268e4f26e8e36223d702530d01da43`（macOS build 40，2026-12-12 17:38）。
- GitHub Release `v1.2.0` 最新展示包 `ClassFlow-1.2.0-macOS-Showcase.zip` 已下载核对：45/45 张 PNG 与本地 `docs/showcase/macos/` 的 SHA-256 完全一致。
- 仓库没有新的 macOS 分支、tag、commit 或截图/文档变更，因此本轮没有需要合并的上游冲突；Linux 本地修改保持不变。

#### 2026-12-13 移除顶部灰罩、自适应文字色与 build 59

- **根因**：build 55 的全窗 58% 白罩是“整个 app 灰蒙蒙”的直接原因；build 58 去掉了全窗罩，但仍保留顶部/节次轴的局部磨砂条，顶部仍然偏灰。build 59 彻底移除所有灰色磨砂条与节次轴轨道，顶部只显示壁纸本身。
- **自适应文字色**：新增 `WallpaperCache::luminance()` 与 `AppState::customWallpaperLuminance()`；读取自定义壁纸顶部三分之一亮度，低于 0.46 时工具栏标题/副标题、图标、星期/日期、月份、节次轴数字/时间、日程页日期标题自动切换为白色/浅灰文字；亮壁纸仍使用深色文字。默认壁纸不受影响。
- **悬浮计时**：关闭时灰色文字/图标 + 10% 灰底，打开时才使用蓝色强调色与浅蓝胶囊；不再一直蓝色。
- **日程页**：星期条与周次胶囊改为接近不透明的浅色底，深色照片上仍清晰；左右卡片/待办卡透明度提升到 0.96。
- **专注页**：三张卡透明度提升到 0.95，底部导航不再压住记录文字。
- **偏好设置分类栏**：按用户要求保留 Linux 紧凑样式（48px、13pt、深色选中胶囊），不向 macOS 大号分类栏靠拢。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`、fresh-data offscreen、默认/自定义壁纸三页截图、伴侣专注横幅截图、包内 Plasma 小组件 lint、`--widget-data`、offscreen 启动、MCP 30 工具传输与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-59-x86_64.pkg.tar.zst`（SHA-256 `27abfcf0d3155f6c81656ef4c060a940b78d8812929540c6d8b8abeb2cbfe1af`），未安装、未发布。

#### 2026-12-13 背景观感修正、星期表头与伴侣收口（build 58）

- **去掉整窗灰罩**：build 55 为了在用户自选深色壁纸上保证可读性，给自定义壁纸叠了全窗 58% 白罩，导致“整个 app 灰蒙蒙”。build 58 已移除全窗遮罩，恢复壁纸本来的颜色；默认壁纸下与 macOS 参考一致，彩色课程卡、浅蓝底和底栏不再发灰。
- **局部磨砂玻璃**：新增 `WallpaperBlurProvider`（24px 下采样 + 96px 平滑放大）。自定义壁纸时只在顶部工具栏/星期表头与左侧节次轴使用局部磨砂玻璃，不再洗白整个界面；默认壁纸不显示玻璃条。
- **星期表头**：星期字号 12→13、日期 12→13 且 Medium、透明度 0.68→0.80 / 0.62→0.74；月份 13→14、月字 11→12。默认壁纸下星期和日期明显更接近 macOS 参考。
- **菜单栏伴侣**：高度改为按内容自适应（去掉 188px 最小高度造成的空白）；顶部箭头移除；底部「打开主课表」改回参考图的纯文字，＋/设置/退出改为灰色圆角按钮；下一项时间右对齐并完整显示；专注横幅标题/详情/时间/按钮整体放大，暂停/结算/隐藏浮窗在 300px 宽度内完整排布。
- **日程页**：Hero 改为颜色渐变 + 投影；左右日程/待办卡透明度提升到 0.93/0.72，深色壁纸上不再透出过多照片；保留「学期待办」标题。
- **专注页**：底部增加 60px 滚动余量，底部悬浮导航不再压住「最近专注记录」最后一行。
- **偏好设置分类栏**：按你的要求**保留 Linux 当前的紧凑样式**（48px、13pt、深色选中胶囊），不再向 macOS 的大号分类栏靠拢；独立设置窗口、白卡内容区和字号调整保留。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`、fresh-data offscreen、真实默认壁纸/自定义壁纸截图、伴侣专注横幅截图、包内 Plasma 小组件 lint、`--widget-data`、offscreen 启动、MCP 30 工具传输与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-58-x86_64.pkg.tar.zst`（SHA-256 `282b091b55e15ef47a3b2bfcc510b84adaba190a4f7402243f29c04dc679bd33`），未安装、未发布。

#### 2026-12-13 导入链路收口与 build 55

- **粘贴教务 JSON 导入**：新增 `ui/coursedetail/PasteJsonDialog.qml`，支持从剪贴板粘贴 AISchedule / WakeUp / 小爱课程表 JSON，提供清空与导入预览；新增 `AppState::stageImportText()`，先写临时 `.json` 再复用统一 `stageImportFile()` 预检，成功后打开导入预览，失败显示真实错误；工具栏导入菜单增加「粘贴教务脚本 JSON 快速导入...」。
- **导入预览重做**：`ImportPreviewDialog` 改为 macOS 参考图布局：20pt 标题 + 副标题 + 取消主按钮；灰底白卡汇总文件类型/学期/课程/新增/冲突/日程；蓝框「合并导入（推荐）」卡；右下「确认开始导入」。真实 `.classflow` 与 AISchedule JSON 均截图验证。
- **单元测试**：新增 `stageImportText()` 断言（合法 JSON 预检通过、1 门课程、取消后不改库）；设置窗口 QML 冒烟测试继续覆盖 `open()`/`openCategory("sync")`。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`、fresh-data offscreen、真实导入截图、包内 Plasma 小组件 lint、`--widget-data`、offscreen 启动、MCP 30 工具传输与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-55-x86_64.pkg.tar.zst`（SHA-256 `286acd6e9223ba3442cb21c6ed0d7db3b4718cd2503c0d13bc2839e949fb8124`），未安装、未发布。

#### 2026-12-13 逐屏收口、独立设置窗口与 build 54

按 `docs/CACHYOS_PARITY_AUDIT_2026-12-13.md` 继续处理所有 `[PARTIAL]` 页面，并补充真实 Wayland 截图验证：

- **独立偏好设置窗口**：`SettingsDialog` 从应用内模态 `Dialog` 改为 660×600 无边框独立 `Window`，可拖动、Esc/完成关闭、屏幕居中；保留侧栏分类、灰色内容底与白色分组卡。新增 QML 冒烟测试验证 `open()`、`openCategory("sync")` 与 `visible` 状态。
- **菜单栏伴侣 HUD**：移除与 macOS 不符的顶部箭头；卡面改为暖白；专注横幅增加「暂停/继续 / 结算 / 隐藏浮窗」与 3px 进度条，详情改为「已专注 3 秒 · 还剩 24 分钟」；空状态文案改为「今日暂无安排」；下一项时间改为右对齐并省略，避免越界。
- **外观/作息表**：外观页改为「恢复默认」+ 居中标题 + 完成；内容改灰底、白色分组卡；实现恢复默认外观设置（壁纸、表头色、辅助线、周六日、卡片字号/圆角/透明度等）。作息表页改为左侧标题 + 新建/关闭按钮，内容灰底、白色方案卡。
- **节次时间/作息编辑**：标题 18、取消/保存胶囊 13、行高 50、节次标签 14、时间输入 32/13、删除按钮 30，模板栏与页脚同步放大；学期节次编辑与作息表内编辑共用同一套尺寸。
- **事项管理**：标题 20/副标题 13、完成按钮改实心主按钮、搜索框 38、卡片标题 17、教师/时段 13、时间行 12、编辑/删除按钮 32、彩色左条 6×56；卡片密度接近 macOS 参考图 27–29。
- **课程/日程/待办弹层**：课程页灰底 + 白色基础信息卡 + 白色时段卡；日程/待办页灰底 + 整块白色表单卡；输入框/表单行统一 34/54–62。
- **设置同步页**：`SettingsSyncTab` 分组卡改白底、分隔线 18、行内边距 18、分组标题 14 主文字色；同步配置在灰底上恢复卡片层次。
- **只读路径显示修复**：`ValueField` 只读状态下光标回到开头，MCP 服务器路径不再从中间截断显示。
- **验证**：GUI CTest 47/47（含新设置窗口冒烟）、headless CTest 30/30；`qmllint`、fresh-data offscreen、真实 Wayland 设置窗口/HUD/伴侣截图、包内 Plasma 小组件 lint、`--widget-data`、offscreen 启动、MCP 30 工具传输与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-54-x86_64.pkg.tar.zst`（SHA-256 `01f200a238979fba02679d969e9d3a7cfbcb1d86d8370e9f470a574b6fc6d80e`），未安装、未发布。

#### 2026-12-13 45 屏逐项视觉审查与 build 53

按 `docs/showcase/macos/` 的 45 张参考图逐组启动真实 Qt 客户端、截图并对比，详细逐屏结论见 `docs/CACHYOS_PARITY_AUDIT_2026-12-13.md`：

- **通知 HUD 对齐**：确认 macOS 确实有 X 关闭按钮；关闭按钮 30→22px、卡片圆角 18→14、操作按钮由胶囊改为 7px 圆角矩形、稍后按钮改灰色填充、查看/知道了使用卡片强调色、卡片宽度 360→368、新增投影；专注完成卡不再显示多余的「现在开始」倒计时；HUD 在专注胶囊可见时仍自动下移到 118px。
- **专注胶囊对齐**：左侧改三横线拖拽柄，时间 18→15、模式徽章 10pt、详情 10.5、按钮 32→26px，底部增加半透明进度轨道；暂停/正向计时分别使用琥珀/青色强调；详情改为「已专注 10 分钟 · 任务名」。
- **主窗口顶栏与表头**：删除 macOS 没有的常驻云同步图标；操作顺序改为「本周/今天 → 周/日 → ＋/导入/导出/更多」，图标间距/右边距按参考；节次轴字号 18/10→14/9；日程页右侧标题改为「学期待办」，空 Hero 圆角 18。
- **课程详情 Popover 重排**：宽度 340、暖白卡面、16px 行图标、14px 正文、38px 标签列、地点/时间/学分/日期/备注行、实心强调色专注按钮、40×34 删除按钮与 32px 操作按钮。
- **快捷六宫格**：320×244，图标圆 42、图标 18、间距 12、暖白卡面；周次弹层背景由强粉渐变改为暖白/深灰。
- **学习页**：增加「悬浮计时」快捷开关、圆环下「计划专注 N 分钟」胶囊；时长选中态改为实心强调色；修复 `localMode`/`selectedMinutes` 绑定循环。
- **编辑弹层**：课程/日程/待办弹层宽度提升到 560，表头 56、标题 18、表单行 54/62、输入框 34；课程基础信息改为白色圆角分组卡；修复 `DatePickerField` 打开时的 `calendarPopup is not defined` ReferenceError。
- **设置**：分类栏加高、字号/图标/选中胶囊放大，浅色分组卡改白底，SettingRow 行高与字号按 macOS 提升；「AI / MCP」改为「AI / ChatGPT」。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`、fresh-data offscreen QML、真实截图对比、包内 Plasma 小组件 lint、`--widget-data`、offscreen 启动、MCP 30 工具传输与 SHA-256 校验通过。
- **交付包**：`dist/classflow-1.2.0-53-x86_64.pkg.tar.zst`（SHA-256 `34655121dca59e35d038ada21729f3e7e217e9b5fd5a1fc15eeff97a859620cf`），未安装、未发布。

#### 2026-12-12 macOS Build 27–40 双端对齐（build 52）

按 `docs/CACHYOS_MACOS_PARITY.md` 第 13 节清单逐项对齐 Linux 客户端：

- **通知升级**：`AppSettings` 新增 `enableClassStartAlert`、`enableCalendarAlerts`、`defaultCalendarAlertMinutes`、`allDayAlertHour/Minute`、`enableTaskDueAlerts`、`taskAlertMinutes`、`notificationSoundName`、`enableTimeSensitiveAlerts`、`enableFloatingReminderHUD`、`enableFloatingFocusPill`、`preferredFocusMode/Minutes`；planner 增加准点二次提醒、全天日程 08:30 锚点、旧日程默认兜底/显式静音、待办截止提醒、课程+日程+待办统一早间摘要、36/32/12/7/63 预算；新增 10 个提示音、试听、D-Bus sound-name/urgency/默认点击/snooze action 与 15 秒/120 秒 HUD 队列。启动时立即重建通知计划，30 秒时钟负责跨日恢复，poll 增加 300 秒唤醒宽限。
- **通知直达与提醒浮窗**：新增 `ui/notifications/ReminderHudWindow.qml`，右上角非抢焦点卡片，支持查看/稍后 5/10 分钟/知道了、120 秒自动关闭和 `id+fireEpoch` 去重；`openReminderPlan()` 自动切 Tab、周次、星期并打开对应 Popover；选中的重叠日程不被课程压制，并显示 2pt 强调描边。
- **App 级专注**：有托盘时关闭主窗不再退出；新增 `ui/notifications/FocusPillWindow.qml` 304×56 悬浮胶囊（LayerShell 右上角）、暂停/结算/本次隐藏、双指标 `focusDetailText`；托盘专注条同步展示已专注/剩余并提供按钮；持久化首选模式/时长，Pomodoro 模式才累计次数，停止不足 1 分钟不写记录仍给出反馈。
- **性能**：壁纸 2048px 上限、缓存 2 张、active-path/generation 防旧解码回填；切回预设/纯色释放缓存；数据库紧凑 JSON；主窗隐藏时 UI 时钟 30 秒降为 15 分钟；设置快路径/异步落盘保持。
- **课表与日程顶栏**：日/周视图复用单一表头（双行月份、圆角日期徽章、58px、悬停），删除日视图箭头；工具栏增加「本周/今天」tinted 胶囊；日程页「回到今日」移到 7 日栏左侧并按选中日期显示标题；Popover 智能分边并翻转箭头；待办悬停/点击编辑；触控板水平 WheelHandler 切周/切日。
- **设计系统**：`Theme.accent` 改为 `SystemPalette.highlight`，全界面 chrome 的 coral 收敛到系统强调色；底部导航改为居中悬浮磨砂胶囊；关于页读取动态版本。
- **数据安全**：`SyncEngine` 合并加入教室/教师/自定义时间/周次交集校验；`LocalDatabase` 解码失败写 `database.corrupted.<ts>.json`；日程编辑清理非重复 endDate/until/count；课程周矩阵按 odd/even/all 展开有效周次；清空专注历史写墓碑；schedule 墓碑统一类型；`WeekCalculator` 支持斜杠日期与非法开学日回落。
- **修复提醒重复与 HUD 布局**：开启桌面悬浮提醒卡时，定时通知只走 HUD，不再同时发送 D-Bus 系统通知；专注完成同样只显示一种提醒。HUD 标题去掉「日程提醒：」等分类前缀；操作行改为 `RowLayout`，`知道了` 不再越出卡片；关闭按钮/圆角/字号按 showcase 对齐；HUD 默认上移到距顶部 52px，专注胶囊可见时自动下移到 118px，避免两张卡重叠。
- **同步 GitHub Build 38–40 文档与 45 屏视觉基准**：拉取 macOS Build 38/39/40 更新与 `docs/showcase/macos/` 45 张真实截图，保留本地 Linux 实现；对照 showcase 校准 HUD、专注胶囊、主课表表头、日程顶栏、底部胶囊与通知设置。
- **验证**：GUI CTest 47/47、headless CTest 30/30；`qmllint`、offscreen QML、真实数据桌面截图、HUD/专注胶囊截图、包内 MCP 30 工具传输通过。
- **最终 HUD 收口**：操作按钮改为 `RowLayout`，`知道了` 不再超出卡片；HUD 默认上移至 52px，专注胶囊出现时自动下移至 118px；标题/正文/操作字号、18px 圆角、28px 关闭按钮按 `docs/showcase/macos/02_popovers_and_huds` 对齐；专注胶囊按钮改为 32px 圆形底、底部导航字号/胶囊尺寸同步放大。
- **课表日/周表头修正**：日视图仍显示完整 7 天表头（与 macOS 一致），选中日填充深色徽章、今天未选中时使用描边徽章；表头高度/22px 徽章/字体间距按 showcase 校准；顶部改为渐变过渡，不再使用整条实色带。
- **云同步可靠性**：修复 `S3StorageProvider::sanitizeKey` 对尾部 `/` 前缀的二次拼接，`listObjects(configPathPrefix)`/连接测试现在真正列出对象；`SyncEngine` 按 revision 文件名数字跳过 `<= lastSeenSeq` 的旧 revision，避免 5000+ 历史 revision 导致同步超时。真实七牛 S3 写入、列出、清理与真实设备同步（上传 0、拉取 2）已验证。
- **单实例门禁**：`main.cpp` 使用 `QLockFile` 防止多个 ClassFlow GUI 同时写同一设备路径，减少云同步互相覆盖。
- **设置通知**：新增菜单栏实时倒计时开关；每日摘要改为“课程 + 日程 + 待办”描述；同步错误文本允许两行显示，不再被 220px 截断。
- **交付包**：`dist/classflow-1.2.0-52-x86_64.pkg.tar.zst`（SHA-256 `b7d23784b47f1461257861d5bfb09893d7a9a3f7665a57e9ae1f9a056053027d`），未安装、未发布。

#### 2026-12-07 托盘伴侣独立弹出与菜单交互修复（build 47）

- **解耦主窗口与右上角伴侣浮窗**：`TrayCompanionPopup.qml` 为 `companionWindow` 与 `companionDismissLayer` 显式设置 `transientParent: null`，不再隐式挂载为 `MainWindow` 的瞬态子窗口；`main.cpp` 与 `MainWindow.qml` 在触发 `showMainWindowRequested` / `openSettingsRequested`（包括托盘右键点击「打开主课表」/「偏好设置」）时显式隐藏 `companionWin`，彻底消除选择「打开主课表」时伴侣浮窗同时出现或互相拉起的问题；直接左键点击顶部系统托盘图标仅独立切换右上角课表伴侣。
- **修复托盘右键「显示/隐藏课表伴侣」无响应**：将右键菜单文案统一为「显示/隐藏课表伴侣」，并在 `TrayCompanionController.cpp` 中对该菜单项的 `triggered` 通过 `QTimer::singleShot(80ms)` 延迟发出 `toggleCompanionRequested`，避开 KDE Plasma DBusMenu 关闭瞬间的 Wayland 焦点回退抢占；同步在 `TrayCompanionPopup.qml` 的 `onActiveChanged` 增加 `350ms` 激活稳定期保护（`openedAtMs`），防止刚弹出即被焦点切换误关，外部点击与 `Esc` 仍可即时关闭。
- **验证与交付**：GUI CTest 37/38 通过（在 `DomainMutationsUuidRotationTaskRecurrenceCleanupAndQmlEngineLoad` 中补充验证 `companionWindow` 初始隐藏、`transientParent == nullptr`、`toggleCompanionWindow` 独立切换及 `showMainWindowRequested` 互斥隐藏；仅 `#29 M4SecretStoreTest` 因无 `$DISPLAY`/D-Bus session 失败）、Headless CTest 25/25 通过、`qmllint` 通过、`package_cachyos.sh` 生成并校验 `dist/classflow-1.2.0-47-x86_64.pkg.tar.zst`（SHA-256 `2b982fe753911ebaeb1a54dcc5ada98581980328613e701487f97f7c771853d7`）。

#### 2026-12-07 全链路渲染、内存与交互精修（build 46）

- **GPU 着色器与 Canvas FBO 消除**：`CourseCard.qml` 移除每张课程卡片的 `QtQuick.Effects.RectangularShadow` 离屏高斯模糊节点，改用轻量化双层柔和边缘投影与即按即缩（`110ms OutCubic`）；`StudyFocusView.qml` 专注倒计时圆环由每 1 秒重绘的 `Canvas`（220×220 FBO + 软件栅格）替换为原生矢量 GPU `QtQuick.Shapes`（`Shape` + `ShapePath` + `PathAngleArc`，`Shape.CurveRenderer`），消除专注计时每秒图像重传。
- **课表网格、弹窗懒加载与错误修复**：`TimetableGridView.qml` 修复日列 `MouseArea.onEntered` 引用未定义 `mouseY` 的 QML 运行期隐患（改为 `colMouse.mouseY`），未开启参考线且非今日列时不再实例化隐藏网格框 `Rectangle`（`model: ... ? sections.length : 0`），并将空槽位弹出菜单 `slotPopup` 内容改由 `Loader` 在 `onAboutToShow` 时按需实例化。
- **C++ 读取、排序与统计零冗余分配**：`LocalDatabase.cpp` 的 `readWholeFile()` 改用 `ate` + `seekg` 一次性预分配精准缓冲区，消除 `ostringstream` 二次拷贝；`AppStateModels.cpp` 将专注记录前 20 条排序改为索引下标 `std::partial_sort`（零 `PomodoroRecord` 字符串深拷贝），对各类模型 `QVariantList` 预 `reserve`，并将 `recomputeAnalyticsCache()` 中每日打卡统计读查询由插入式 `operator[]` 替换为 `find()`（消除 ~550 个多余 `std::map` 节点分配）。
- **交互、快捷键与关闭一致性精修**：`MainWindow.qml` 新增 `Ctrl+1/2/3`（课表/日程/学习标签切换）与 `Ctrl+R`/`F5`（云同步或定位本周）快捷键及视图切换渐变过渡；`WallpaperBackground.qml` 为自定义壁纸增加平滑淡入；`TodayAgendaView.qml` 列表项增加悬停高亮反馈；非破坏性弹层与确认窗（`SettingsDialog`、`AppearanceDialog`、`WidgetDialog`、`TimetableProfilesDialog`、`EntityManagerDialog`、`SemesterManagerDialog`、`ImportPreviewDialog`、`ConfirmDialog`）统一支持 Esc 与点击外部遮罩关闭。
- **实测与验证**：offscreen 空载常驻内存降至 `VmRSS 137,428 kB / RssAnon 49,852 kB`（首次将 `RssAnon` 压至 50MB 以下），3 秒静置 `/proc/<pid>/stat` CPU ticks `user=0 sys=0`；GUI CTest 37/38 通过（新增 `Top20FocusHistorySortedNewestFirstAndAnalyticsValid`；第 29 项 `M4SecretStoreTest.AsyncReadReturnsStoredValue` 仍仅因无头沙箱缺 `$DISPLAY` / D-Bus session 失败）、headless CTest 25/25 与 Foundation 5/5 通过；`qmllint`、`git diff --check`、offscreen QML 加载与包内 30 工具 MCP 传输检查通过。
- **交付包**：`dist/classflow-1.2.0-46-x86_64.pkg.tar.zst`（SHA-256 `eb5b5d832f26cb0a2ec10a48a4479bc6b9817042b43737f28c8ea0236be73d83`），未安装、未发布。

#### 2026-12-07 交互流畅度、异步落盘与轻量弹窗（build 45）

- **异步合并本地写盘**：`AppState` 新增专用单工作线程写盘队列（`DbWriteState`），将 `enqueueDbSave()` 放入后台执行 `db_.save(snapshot)`；快速连击专注按钮、完成待办或调整滑杆时自动合并最新快照，点击按钮不再在 GUI 线程同步执行 `nlohmann::json::dump(2)` + `fsync(fd)` / `fsync(dirFd)` 阻塞主线程；析构、`reloadFromDatabase()`、MCP 邮箱调用前、清理维护和云同步前自动 `flushPendingWrites()`（单元测试内存工作区保持同步语义）。
- **消除 D-Bus 阻塞与卡顿**：移除 `NotificationService` 中同步构造 `QDBusInterface` 的 XML introspection 阻塞；`isDBusDaemonAvailable()` 改为读取异步 `NameHasOwner` 探测缓存并附 `daemonAvailabilityChanged` 信号（`SettingsDialog` 打开时触发 `refreshNotificationsAvailability()` 非阻塞刷新）；`dispatchViaDBus()` 改为 `QDBusMessage::createMethodCall` + `bus.asyncCall()`，避免桌面通知发送卡住界面线程 5 秒超时。
- **弹窗内部按需懒加载**：`DatePickerField.qml` 的日历弹层与 `CourseEditDialog.qml` / `ScheduleItemDialog.qml` 的 `ColorPickerDialog`（含 HSV `Canvas` 与 `RectangularShadow`）改为点击时由 `Loader` 创建（`ScheduleItemDialog` 打开时少实例化 6 个隐藏模态日历弹窗）；`MenuPopup.qml` 与 `SelectField.qml` 在未打开时不再创建行项目与菜单项；课程/日程/待办编辑器的历史建议列表改为打开时缓存，不再反复全表扫描。
- **列表虚拟化与触控响应细节**：`EntityManagerDialog.qml` 从 `ScrollView + Column + Repeater` 改为按当前标签虚拟化的 `ListView` 并仅对激活页执行搜索过滤；`PillButton.qml`、`GhostIconButton.qml` 与 `SelectField.qml` 增加即时按压缩放与悬停反馈。
- **实测与验证**：offscreen 空载常驻内存进一步降至 `VmRSS 137,456 kB / RssAnon 50,536 kB`，3 秒静置 `/proc/<pid>/stat` CPU ticks `user=0 sys=0`；GUI CTest 36/37 通过（新增 `AsyncDbCoalescingFlushesCleanlyToDisk` 验证异步合并落盘；第 29 项 `M4SecretStoreTest.AsyncReadReturnsStoredValue` 因无头沙箱缺 `$DISPLAY` / D-Bus session 失败，与前一致）、headless CTest 25/25 通过；`qmllint`、`git diff --check`、offscreen QML 加载、`--version`、`--waybar-status` 与包内 30 工具 MCP 传输检查通过。
- **交付包**：`dist/classflow-1.2.0-45-x86_64.pkg.tar.zst`（SHA-256 `73c1a14ce92207410953eecf8075af887c28e161f51152f5acff0f30c73addd1`），未安装、未发布。

#### 2026-12-07 内存/CPU 深度优化与 UI 精修（build 44）

- **专注与待办快路径**：新增 `AppState::saveFocusStateOnly()` 与 `AppState::saveTasksOnly()`，番茄钟启停/暂停/重置与待办打卡不再触发全量周课表重算、D-Bus 通知重建或课表网格 `revision` 刷新；`recomputeLiveClockCaches()` 增加 `lastCompanionKey_`，切周或切换选中星期时不再重复调用 `MenuBarTimelinePolicy::build()` 和刷新 D-Bus 托盘摘要。
- **零分配布局与 SVG 遮罩缓存**：`TimetableLayout::computeDayLayout()` 预计算节次与时间区间后以纯整数比较重叠，消除嵌套循环内的临时 vector 分配、排序与重复时钟解析；`TintedIconProvider` 新增 `std::mutex` 保护、按字节上限管理的 `QCache`（2MB 染色缓存 + 1MB SVG 遮罩缓存），换色或切换深浅模式不再重解析 XML；`AppIcon.qml` 固定 `sourceSize` 为 `iconSize * 2` 并在不可见时跳过加载，消除 `1×1` 首帧误解码。
- **弹窗与伴侣浮窗懒加载**：`MainToolbar.qml` 周次弹层/快捷菜单、`TodayAgendaView.qml` 周次弹层、`CoursePopover.qml` 以及 `TrayCompanionPopup.qml` 内部 750 行视图树均改用按需 `Loader`，同时将 `weekPopup` 与 `TrayCompanionPopup` 的顶部三角形由 `Canvas` 替换为旋转 `Rectangle`（消除 FBO 分配并修复周次弹层暗色模式三角颜色）。
- **UI 精修与 Toast 修复**：修复 `MainWindow.qml` 未连接 `appState.onToastChanged()` 导致保存/同步/复制提示不显示的问题，移除冗余背景矩形防止暗色模式首帧闪白；`Theme.qml` 优化色彩计算避免重复字符串解析；`CourseCard.qml` 为冲突警告角标增加半透明底衬提升橙/黄卡片可读性；`CoursePopover.qml` 与 `TodayAgendaView.qml` 替换硬编码宽度占位为响应式锚点，并统一日程页 Hero 圆角与左右分组卡片材质；`BottomTabBar.qml` 为选中指示条增加平滑动画。
- **实测与验证**：offscreen 空载常驻内存由 build 43 基线 `VmRSS 144,040 kB / RssAnon 55,220 kB` 降至 `VmRSS 138,096 kB / RssAnon 50,920 kB`（`VmSize` 降约 23.6 MB），3 秒静置 `/proc/<pid>/stat` CPU ticks `user=0 sys=0`；GUI CTest 35/36 通过（新增 `TaskAndFocusMutationsKeepTimetableRevisionUnchanged` 与 `RendersAndCachesTintedSvgIcons`；第 29 项 `M4SecretStoreTest` 因无 `$DISPLAY` / D-Bus session 失败，与前一致）、headless CTest 25/25 通过；`qmllint`、`git diff --check` 与包内 30 工具 MCP 传输检查通过。
- **交付包**：`dist/classflow-1.2.0-44-x86_64.pkg.tar.zst`（SHA-256 `e0d15564e2a392e92777a5252bd09bbcdbdd41d337dd3efeae7d6565e9ae2bf5`），未安装、未发布。

#### 2026-12-06 结构化与性能优化（build 43）

- **C++ 状态层模块拆分**：将原 2850 行的 `AppState.cpp` 按职责拆分为 `AppState.cpp`（生命周期/导航/设置/学期作息）、`AppStateModels.cpp`（缓存投影与布局）、`AppStateMutations.cpp`（课程/日程/待办/专注变更）与 `AppStateSyncIO.cpp`（云同步/导入导出/清理维护/系统集成），并抽取公共 `app/VariantHelpers.h` 消除 `AppState` 与 `CloudSyncTasks` 间的重复解析代码。
- **增量缓存失效与布局优化**：拆分 `recomputeWeekCaches()` 与 `recomputeEntityCaches()`，切周/回到本周仅重算周投影与有效节次，不再重建全部课程/日程/待办/历史模型；缓存 `cachedEffectiveSections_` 避免窗口缩放与布局计算重复调用 `expandSections()`；`computeTimetableLayout()` 改为单次遍历按星期分桶；`recomputeAnalyticsCache()` 仅在待办或专注记录变化时执行，并使用 `std::partial_sort` 取最近 20 条记录；30 秒时钟在分钟与修订未变化时跳过重复投影。
- **设置持久化防抖与时区缓存**：`AppState::updateSettings()` 对外立即刷新 `settingsMap` 保证滑杆 60fps 响应，磁盘落盘通过 250ms 防抖合并并在析构/保存/同步/导出前自动 flush；`DateUtils::resolveTimeZone` 增加 `thread_local` 最近时区缓存；`app/main.cpp` 补齐 `--version` / `-v` 与 `--help` / `-h` 处理。
- **QML 启动懒加载与组件复用**：`MainWindow.qml` 全部 11 个弹窗/设置页改由 `Loader` 按需实例化；`SettingsDialog.qml` 拆分 `SettingsSyncTab.qml` 并懒加载非通用分类；`StudyFocusView.qml` 拆分并懒加载 `StudyStatsPanel.qml`；抽取 `WeekMatrixPicker.qml` 与 `WeekdayChipPicker.qml` 消除课程/日程/待办编辑器中的重复周次与星期矩阵代码。
- **Canvas 与课表网格渲染优化**：`WallpaperBackground.qml` 的渐变背景改为固定 `128×128` `Canvas` 缩放渲染，消除窗口缩放时的全屏重绘与大尺寸 FBO 分配；`TimetableGridView.qml` 将 7×14 个空槽位 `AppIcon` + `MouseArea` 合并为每列 1 个共享悬停指示器与 `MouseArea`。
- **验证**：GUI CTest 33/34 通过（新增切周布局与设置防抖落盘 2 项回归测试；`M4SecretStoreTest.AsyncReadReturnsStoredValue` 因无头沙箱环境无 `$DISPLAY` / D-Bus session 失败，与交接前一致）、headless CTest 25/25 通过；`qmllint`、`git diff --check`、offscreen QML 加载、`--version`、`--help`、`--waybar-status`、`--widget-data` 与包内 30 工具 MCP 传输检查通过。
- **交付包**：`dist/classflow-1.2.0-43-x86_64.pkg.tar.zst`（SHA-256 `93fda9be623efa63e122daf1b83d33f23e5ea7addd385bd3b30cdba604e1d4a3`），未安装、未发布。

#### 2026-12-06 性能与响应性（build 42）

- **云同步彻底移出 UI 线程**：新增 `apps/cachyos/app/cloud/CloudSyncTasks.h/.cpp`，把 WebDAV/S3 网络请求、同步/强拉/连接测试统一放进工作线程；`AppState` 只负责状态切换和结果合并。同步进行时拖动窗口、切换页面不再卡死。
- **修复 QtKeychain 工作线程崩溃**：实际复现了在 `std::thread` 里创建 QtKeychain Job、再在主线程删除凭据时的 `QObject::disconnect` SIGSEGV；改为新增 `CloudCredentialStore`，在 GUI 线程用异步 `SecretStore::readSecretAsync()` 读取并仅在内存缓存，工作线程只接收临时 `_secret` 副本，不再访问钥匙串。这修复了“同步一段时间后 classflow 突然退出/重启”。
- **同步看门狗与代际号**：读取凭据 30 秒、连接测试 45 秒、完整同步 120 秒超时；超时后清空「同步中」状态并提示，迟到的旧结果按 `syncGeneration_` 丢弃，不会永远卡在「云同步」。
- **curl 全局初始化**：在第一个网络任务前用 `std::call_once` 执行 `curl_global_init`，避免多线程下懒初始化与 OpenSSL 状态竞争。
- **启动不再读钥匙串**：`loadCloudSyncConfig()` 只读取非敏感元数据，KWallet/Secret Service 只在后台同步任务里访问；钥匙串响应慢时不会再阻塞首屏。
- **同步结果安全合并**：后台同步期间如果本地修改了课程/日程，`finishCloudSyncSuccess()` 会保留较新的本地 payload 并提示再次同步；设置、专注会话、日历映射、当前课表配置、导入回执等设备本地字段不会被云端快照覆盖。
- **修复 MCP 云同步自锁**：`MCPMailboxReceiver::drain()` 本身运行在 UI 线程，旧的 `Qt::BlockingQueuedConnection` 会让 `trigger_cloud_sync` 永久等待；改为直接启动后台同步并立即返回。
- **设置更新快路径**：`updateSettings()` 只保存设置并刷新 `settingsMap`，不再每次主题/透明度/选中标签变化都重建时间线、统计和通知计划；仅周末显示等影响布局的设置会额外触发 `dataChanged`。
- **主界面懒加载**：日程页和统计页改由 `Loader` 首次切换时创建，避免启动时实例化全部 Canvas/图表；实测常驻 RSS 从约 397MB 降到约 354MB。
- **设置页结构整理**：多端同步卡片拆分为独立 `ui/settings/SyncStatusCard.qml`，状态、按钮和提示各自布局，并新增同步中禁用按钮；`SettingsDialog.qml` 只保留页面结构。
- **重复代码清理**：上一周/下一周统一走 `selectWeek()`；MCP 数据库变更统一走 `reloadFromDatabase()`，避免两套缓存刷新逻辑漂移。
- **性能文档**：`docs/LINUX_MAINTENANCE.md` 增加线程约定、同步流程、MCP 回调注意事项、设置快路径、懒加载和 `/proc` CPU 测量方法。
- **验证**：GUI CTest 32/32、headless CTest 25/25；新增云同步任务配置失败、后台执行、异步钥匙串读取和凭据缓存测试；`qmllint`、`git diff --check` 通过；包内 `--widget-data` 与 offscreen QML 加载通过。
- **交付包**：`dist/classflow-1.2.0-42-x86_64.pkg.tar.zst`（SHA-256 `15b8e83fdbce0b20c205fda48911d8734df3431e624bd27aadf1f1f5e0c42967`），未安装、未发布。

#### 2026-12-04 UI detail pass（build 37）

- **对照 `截图2` 继续逐页收口**：课表每节固定 `gridHeight` 并滚动；今日日期改为深色圆角徽标；课程卡片中间色自动白字；日程页放大标题/星期条/课程卡/待办卡，Hero 卡时间右对齐、查看详情改为红字。
- **修复周次弹层明显透底/悬浮按钮**：弹层改为不透明粉蓝材质，底层课表文字不再穿透；移除标题背后的灰色悬停矩形；弹层放大到 396×490，周次格 34px、学期改回大号方牌，并补上指向标题的三角箭头。
- **继续收口编辑页**：课程学分不再贴右边缘，回到标签后的自然位置；色板选中圆点增加可见外环；所有 Sheet 打开时压暗主视图。
- **补齐编辑功能**：新增 macOS 风格日历日期选择器（月切换、今天、日期网格、步进），替换日程/待办/学期中的手输日期；课程名称、教师、教室、日程标题/地点、待办标题增加历史建议下拉，并在底部字段自动向上展开；日程和待办支持「自定义每周某几天 / 按周次重复」、周次矩阵与重复终止条件；任务自定义重复字段已接入 C++ 持久化并增加回归测试。
- **学习页与输入体验**：专注页名言按 macOS 行为在计时中轮换；任务自定义分钟输入框修正宽度；“25 m”不再被挤压。
- **学习统计页功能化**：趋势图「近7天 / 按周趋势 / 按月趋势」与学科分布「近7天 / 近30天 / 按年查看 / 全部」不再是空控件；学科环形图补齐总投入小时、学科图例、百分比与分钟数。
- **课表“上课时间”落位**：新增 520×480 `SemesterSectionsDialog`，从课表管理直接编辑当前学期节次时间并立即应用；后端增加时间格式/结束晚于开始的校验与测试。
- **状态栏伴侣改造**：通过 LayerShellQt 将托盘伴侣固定到 Wayland 屏幕右上角、位于系统栏下方，加入顶部箭头与阴影；新增全屏透明 dismiss 层，点击外部或 Esc 即关闭，不再出现“独立窗口飘在屏幕中间/关不掉”。
- **菜单与弹层交互**：工具栏添加/导入/导出菜单自动限制在窗口内；新增窗口级点击遮罩，点击空白处会关闭工具栏菜单、周次弹层、课程详情、空槽位菜单和专注目标菜单。
- **细节补丁**：日期选择器增加年份快速前后跳转（« / »）、月份选择面板和十年年份网格（点击年份标题进入）；暗色模式下今日日期徽标自动使用珊瑚色，避免黑底黑徽标。
- **暗色模式核对**：实机截图检查暗色课表、日程页、云同步设置、日程编辑 Sheet；卡片、分段控件、Toggle、文本输入和颜色面板对比度正常。
- **状态栏伴侣细节**：已结束/稍后列表限制最大高度并支持滚动条；未启用学习模块时隐藏“专注”入口；伴侣内容随分钟刷新，位置固定在状态栏下方。空态改为 macOS 横向图标+双行文案卡片；底栏改为“打开主课表”主按钮 + 添加/设置 + 退出；进行中卡片标题最多两行、专注胶囊使用事项色。
- **页头左边距**：主课表、日程、学习页左边距从 24 调整为 40，标题/日期副标题不再贴窗口左沿；日程与学习的卡片内容同步对齐，课表周标题与 chevron 间距放大。
- **点击空白与工具栏**：课程/日程编辑 Sheet 增加空白点击失焦，历史建议下拉自动收起；日期/取色弹层支持点击外部关闭；工具栏图标放大到 17px、间距增加，周/日分段略微增大。
- **状态栏伴侣跳转**：点击进行中/下一项/已结束/稍后/全天条目时，不只打开主窗口，而是切到对应周与星期并定位打开该事项详情 Popover，和 macOS `jumpToOccurrence` 行为一致。
- **Plasma 6 小部件**：新增真实 KPackage Applet `org.classflow.ClassFlow`，随包安装到 `/usr/share/plasma/plasmoids/`；新增 `classflow --widget-data` 丰富 JSON 数据源，小部件每 60 秒刷新，支持桌面/面板紧凑表示、进行中/下一项卡片、稍后/已结束计数和打开主程序。KDE 中称「小部件（Plasmoid）」，macOS 中称「小组件」，应用内已统一说明。详见 [`docs/PLASMA_WIDGET.md`](PLASMA_WIDGET.md)。
- **Plasma 小部件修复**：`toolTipMainText` / `toolTipSubText` 改为直接设置在 `PlasmoidItem` 上，修复 Plasma 6 报 “Cannot assign to non-existent property toolTipSubText”。
- **Plasma 小部件视觉重做**：放弃 Plasma 默认灰色面板，改为 macOS 小组件式渐变圆角卡片；空态使用图标+标题+副标题，去掉整宽“打开 ClassFlow”大按钮；课程卡使用事项色、地点/教师胶囊、节次与时间底栏；大尺寸不再出现整块空白灰面板。按尺寸自适应 S/M/L：S 下一节卡片、M 左侧日期+今日课程列表、L/XL 学期周课表网格；`--widget-data` 增加 `weekSchedule` 与 `today`。
- **课程编辑模式修复**：时段编辑改为每次克隆并重新赋值 schedule 数组，修复“按节次”选中但下方仍显示时间字段；保存时 `timeMode=section` 会清除 customStartTime/customEndTime，后端解析同步尊重 timeMode，并增加回归断言。
- **Plasma 运行时修复**：将 Plasma 小部件中的 `font.pixelSize` 小数改为整数，修复 “Invalid property assignment: int expected”（main.qml 310/512 行）。
- **课程时间输入焦点修复**：`updateSchedule` 对教室/教师/自定义时间等文本字段改为原地更新，避免每输入一个字符就重建 delegate 导致焦点丢失；节次/周次/模式切换仍走克隆重排。Plasma 小部件补 `implicitWidth/implicitHeight`，避免首次添加时缩成过小卡片；S/M/L 按尺寸切换。
- **Plasma 外壳清理**：设置 `Plasmoid.backgroundHints: NoBackground`，去掉 Plasma 默认灰色外框；内部按 S/M/L 使用 360×260 / 620×320 / 660×410 的固定卡片并居中，背景改为更接近 macOS 小组件的深灰蓝渐变，不再铺满整个容器。
- **Plasma M/L 布局修复**：M 的左侧日期列固定 86px，不再被 RowLayout 拉宽；L/XL 的 7 天列改为显式等宽 `Row`，课程块不再横跨整周；去掉空列的虚线小方块。课程时间输入改为文本字段原地更新，连续输入不再掉焦点。
- **同步设置 UI 修复**：多端同步卡片改为 RowLayout 单行状态 + 右对齐操作按钮 + 提示行，移除固定 92px 高度和固定 spacer；按钮不再被挤出卡片。
- **顶部栏**：新增云同步状态图标，错误时红色、同步中半透明，点击直接打开云同步设置。
- **Plasma 刷新性能**：小部件轮询从 60 秒改为 15 秒，展开面板时立即刷新；云同步后最多 15 秒内更新。同步后如仍未更新，可移除重加小部件或等待下一次轮询。
- **维护文档**：新增 `docs/LINUX_MAINTENANCE.md`，覆盖构建、测试、打包、Plasma 小部件、数据路径、性能排查、清理旧包和提交前检查。
- **编辑弹层按 macOS frame 收紧**：课程 500×600、日程/待办 480×580、课表管理 600×440、新建课表 440×340、学期编辑 420×280、上课时间设置 520×480；课程/日程字段改为 plain 无边框输入，选择器、日期步进、教室/教师图标字段与截图一致。
- **新增系统级交互细节**：macOS 风格确认弹窗（停课/删除分级按钮）、HSV 自定义取色面板（色域、色相条、HEX、蓝色保存）、日程/待办页头内嵌分段、专注页“新建专注待办”独立标题、来源日历行；所有 Sheet 增加 18% 背景遮罩，嵌套取色/编辑面板再加深一层。
- **构建验证**：GUI CTest 28/28、headless CTest 25/25 通过；`--preview` 临时钩子与调试输出已移除；`git diff --check` 通过。
- **交付包**：`dist/classflow-1.2.0-37-x86_64.pkg.tar.zst`（SHA-256 `779ffb8b096526daa793707c48a0af7b19045b39669c59aaa8b563d314b75b51`）。

#### 2026-12-03 UI parity rebuild（对照 macOS 截图 1:1 重构）

原 M4 的通用 Qt Controls 界面已整体替换为与 macOS SwiftUI 客户端一致的 WakeUp 视觉系统：
- **设计令牌与外壳**：`Theme.qml` 统一色板、字体、卡片对比度与 12 色语义色板；主窗口采用 CachyOS/KDE 原生窗口装饰与系统关闭/最小化/最大化按钮，内容区保留 macOS 排版密度；`WallpaperBackground` 使用与 macOS 相同的 `#B7D2EC → #CFE1F6 → #B9CCE6` 对角渐变、纯色与异步壁纸。
- **课表画布**：`MainToolbar` + `TimetableGridView` + `CourseCard` 对齐 macOS `WakeUpHeaderView` / `TimetableGridView` / `CourseCardView`；支持动态节次扩展、真实时间纵向定位、重叠分栏、课程优先避让日程、当前时间线、全天行、周/日双视图、空槽位添加 Popover、周次滑块/矩阵与学期卡片切换。
- **日程 / 学习 / 伴侣**：今日日程（日期翻页、今日/本周徽标、未来/进行中 Hero、当日课程与待办双栏）、专注时钟（番茄钟/正向计时、目标待办、动态圆环、结算重置）、统计热力图（26 周、趋势图、学科环形分布）与 300px SNI 托盘伴侣均按 macOS 信息层级与尺寸重写。
- **设置与编辑器**：偏好设置六个分类（通用/AI-MCP/日历/通知/云同步/关于）、外观皮肤轮播与完整格子参数、时间表预设、事项管理（课程/日程/待办搜索与增删改）、课程/日程/待办编辑 Sheet、导入预览与学期管理全部使用一致的圆角分组、胶囊按钮、分段控件和开关。课程编辑器重做为 macOS FormRow 行式布局，含「全课程与所有时段 / 仅临时调课本次」双标签、多上课时段（独立教师/教室/按节次或具体时间）、周次矩阵快捷操作（全选/单周/双周/前八周/后八周/清空）与自定义颜色；日程/待办使用同一 Sheet 的「日程 / 待办」切换，含按作息节次或具体时间、重复终止、生效星期、提醒、专注时长快捷胶囊；时间表预设可逐节编辑并应用模板；学期创建支持作息模板。
- **图标、字体与系统集成**：内置 Lucide 单色 SVG 图标与 Inter 字体（OFL，QML 资源内加载，中文回退 Noto Sans CJK），通过 C++ `TintedIconProvider` 在运行时按主题色渲染图标；自动同步定时器、启动时同步、托盘启用/关闭、重建通知计划与清空专注历史均接入真实 AppState 逻辑，未引入假实现。所有长内容 Sheet、日程、学习统计、课表网格和编辑器均提供右侧可拖动细滚动条（`SlimScrollBar`），同时保留滚轮/触控板滚动。
- **验证**：完整 GUI 构建 28 项 CTest 全部通过（含 GUI QML Engine 加载）；新增 `TimetableLayout::expandSections` 与“相邻课程/日程不误分栏”回归测试；无头构建 25 项通过；在 CachyOS Wayland 桌面完成暗色/亮色、周/日视图、日程、学习、设置、外观、事项管理、预设、伴侣与小组件的实际截图冒烟检查。
- **交付包**：`dist/classflow-1.2.0-11-x86_64.pkg.tar.zst`（SHA-256 `75ed1b1a4bb3803670a8a8e8a016551f45208df1dd99cb1d11875caf8920a301`），已解包验证 desktop 文件、图标、systemd 服务及包内 `classflow` / `classflow-mcp` 的 30 项 MCP 传输。
- **状态**：界面与交互为 `[VERIFIED]`（本机 CachyOS Wayland）；KWallet/真实 S3/WebDAV 端到端、Hyprland 托盘点击与 SNI 宿主差异仍为 `[UNVERIFIED]`。逐项对照表见 [`docs/CACHYOS_MACOS_PARITY.md`](CACHYOS_MACOS_PARITY.md)。

[VERIFIED]
- 完整 GUI 构建 `apps/cachyos/build` CTest 47/47 通过（含 6 个黄金夹具、`TimetableLayout`、`LocalDatabase`、1000 系列/2000 CANCEL 性能、AWS SigV4 官方向量、BYOC 同步、全部 30 项 MCP 工具、跨线程 `inotify` 通信、`WallpaperCache` 2048px 降采样、`NotificationPlanner` 队列上限、`AppState` 领域变异，以及 `QT_QPA_PLATFORM=offscreen` 下 `QQmlApplicationEngine` 加载 `MainWindow.qml`）。
- 无头核心/MCP 构建（`-DCLASSFLOW_BUILD_GUI=OFF`）`apps/cachyos/build-headless` CTest 30/30 通过。
- 真实七牛 S3 端点（`s3.cn-south-1.qiniucs.com`）使用系统钥匙串中的凭据完成只读 `listObjects` 连接验证，确认异步凭据读取、S3 SigV4 签名和网络工作线程链路可用。
- `python3 scripts/test_mcp_transport.py` 对构建产物及打包解包产物内的 `classflow-mcp` 与 `classflow` 均返回 `PASS`，`classflow --waybar-status` 输出合法 JSON，`desktop-file-validate` 无报错，Foundation 5/5 组与 `git diff --check` 通过。

[UNVERIFIED]
- 真实 S3/WebDAV 的写入、跨设备冲突合并和断网恢复仍未做端到端实测；KDE KWallet / GNOME Keyring 的解锁提示交互、SNI 托盘鼠标点击、Hyprland 宿主差异和 D-Bus 弹窗视觉送达也仍待实机验证。

---

### macOS 课程与日程通知系统重构与启动卡死修复（2026-12-11，v1.2.0 build 28，本地未安装/未发布）

- **底层通知中心补齐与 Bug 修复**：
  - `NotificationService` 实现 `UNUserNotificationCenterDelegate`（`willPresent` 保障前台必显/必响、`didReceive` 支持点击直达对应标签与“稍后 5/10 分钟”操作按钮），且延迟到 `applicationDidFinishLaunching` 注册代理，避免在 `App.init()` 阶段过早访问 `UNUserNotificationCenter`。
  - 统一使用 `Locale(identifier: "en_US_POSIX")` 解析课程与日程时间，避免系统 12 小时制解析失败；修复全天日程在 23:45 触发的问题，改为当日早间可配置时间触发；修复通知设置页修改后未调用 `appState.save()` 导致磁盘快照覆盖设置的 Bug。
  - 日程通知支持区分“显式无提醒（`reminderConfigured == true && alertMinutesBefore == nil`）”与未配置提醒的旧版/导入数据；MCP `add_calendar_event` 与 `import_calendar_events` 缺省写入 `settings.defaultCalendarAlertMinutes`（显式 `null` 仍关闭提醒）。
  - 新增待办截止提醒（`TaskAlertPlan`）、上课准点二次提醒，并将早间摘要升级为同时汇总课程、日程与到期待办（`CourseNotificationPlan.unifiedBriefings`）。
- **强感知提醒体验、App 级生命周期与启动卡死根治**：
  - 新增 `ReminderModels.swift`、`ReminderHUDController.swift`、`ReminderCoordinator.swift`：原生非抢焦点悬浮磨砂提醒卡片（`NSPanel`）、系统提示音选择与试听（`Glass` / `Hero` / `Ping` / `Submarine` 等 10 项）、`.timeSensitive` 时效性通知级别与 `Info.plist` `NSUserNotificationAlertStyle=alert`。
  - 通知排期、唤醒恢复（`NSWorkspace.didWakeNotification`）、跨日刷新（`NSCalendarDayChanged`）与 30 分钟滚动补全移至 App 级生命周期，关闭主窗口仅留菜单栏图标时仍持续运行。
  - 修复 build 27 启动无响应（`.hang` / `.cpu_resource.diag` 确认主线程卡死在 `MenuBarExtraHost.requestUpdate → Update.dispatchActions → NSStatusBarButton setImage:`）：移除 `MenuBarExtra.label` 中的 `TimelineView`，改为后台 30 秒定时器更新纯字符串 `AppState.menuBarCountdownText`；为 `AppState` 全部内部 `_cached*` 缓存属性补齐 `@ObservationIgnored`，杜绝读取快照时触发 `@Observable` 失效重绘。

[VERIFIED]
- `swift test --disable-sandbox --package-path packages/core-engine`：78 项测试通过。
- `swift test --disable-sandbox --package-path apps/macos`：130 项测试通过（含新增 10 项 `NotificationExperienceTests`，覆盖课前/准点二次提醒、全天日程早间触发、旧版兜底 vs 显式静音、待办截止、综合早间摘要、MCP 默认提醒、HUD 去重与唤醒宽限、Snooze 调度、设置持久化、菜单栏倒计时及 `@Observable` 快照只读不失效回归测试）。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (28) 通过；`codesign --verify --deep --strict dist/ClassFlow.app`、`Info.plist` (`CFBundleVersion=28`, `NSUserNotificationAlertStyle=alert`)、`hdiutil verify` (`VALID`)、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机通过 LaunchServices（`open -n -g dist/ClassFlow.app`）启动 build 28 冒烟验证：进程正常进入事件循环、CPU 稳定 0.0%（同期旧 build 27 进程 PID 2345 卡在 98.4% CPU）、`SIGTERM` 干净退出。
- 产物位于 `dist/ClassFlow-1.2.0-macOS-arm64-build28.dmg`（SHA-256 `8c21d9a495d26798be27ac9c79b5c5ef840b09911db1a9652305ab0815778f99`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build28.zip`（SHA-256 `8f69f26686c3157c29b82d1fe1492e9015ffaab52ddce9a25678f21a8b7439e1`）；已删除故障 build 27 产物，未自动安装覆盖 `/Applications/ClassFlow.app`，未推送远端或发布 Release。

[UNVERIFIED]
- 本轮未在桌面 GUI 中交互点击实测系统 `usernoted` 真实弹窗、锁屏/专注模式穿透、提示音扬声器输出及悬浮提醒 `NSPanel` 视觉呈现（请先强制退出仍在后台占用 98% CPU 的旧 build 27 进程后，安装 build 28 并在「设置 → 通知」点击“预览悬浮提醒”与“测试系统通知”实机验收）。

---

### macOS 性能/功耗/内存优化、设置切换卡顿与触控板点击修复、关于页更新（2026-12-11，v1.2.0 build 29，本地未安装/未发布）

- **性能、内存、CPU 与耗电优化**：
  - `AppState.save()` 新增通知指纹比对（`notificationFingerprint`）与 200ms 防抖合并：纯视觉配置（深色模式、卡片透明度、壁纸、菜单栏倒计时开关等）保存不再触发 `usernoted` IPC 重建；`updateWidgetData()` 增加载荷内容去重，避免无效磁盘写入与 `WidgetCenter.reloadAllTimelines()` 唤醒。
  - `ReminderCoordinator` 全面启用自适应定时与 Timer Coalescing（`Task.sleep(for:tolerance:)`）：距离提醒超过 90 秒时按最长 30 分钟粗粒度合并休眠（仅在最后 60 秒切回亚秒级精度），菜单栏倒计时对齐整分边界并在空闲时自动降频至 15 分钟，大幅减少后台唤醒与耗电。
  - `WallpaperBackgroundView` 按当前屏幕物理分辨率（上限 2880px）解码壁纸位图，降低自定义壁纸内存占用，并移除无意义的 `.id(...)` 视图重建；`MainWindowView` 复用 `appState.currentWeekDates` 消除每帧重复分配 `WeekCalculator`；`TodayAgendaTimelineView` 将 `TimelineView` 收缩至仅包裹倒计时卡片且降为 60 秒周期。
- **根治设置页切换卡顿与全应用触控板点击不顺畅**：
  - `SettingsView` 移除外层 `ScrollView` 对 `.formStyle(.grouped)` 的嵌套包裹（避免 macOS 双重 `NSScrollView` 布局抖动与滚轮/点击吞噬），移除切换分类的 `.spring` 过渡动画；`SyncSettingsTab` 将钥匙串读取移入 `.task` 后台线程，消除切到云同步页的主线程卡顿。
  - 为 `SettingsView` 分类胶囊与整行按钮、`WakeUpTabBar` 底部标签、`WakeUpHeaderView` 快捷网格、`TimetableGridView` 日视图切换/导航/全天条/空槽菜单、`CourseCardView`（并改用轻量悬停高亮替代 spring 缩放与阴影重绘）、`TodayAgendaTimelineView` 周次箭头与日期胶囊、`StudyFocusView` 模式切换补齐完整 `.contentShape(...)` 点击热区；移除 `TimetableGridView` `ScrollView` 上与触控板点击冲突的冗余 `DragGesture`。
- **精简无意义提示文案 & 重写「关于」页面**：
  - 精简通知、云同步、AI 隧道、日历维护页中的冗长说明与重复引导文案。
  - 重写 `SettingsView` 的「关于」页面：动态读取 `ClassFlowVersion.version` 与 `CFBundleVersion`（彻底替换写死的 `1.0.0`），展示真实应用图标、运行平台与协议信息、GitHub 链接及一键复制版本诊断信息。

[VERIFIED]
- `swift test --disable-sandbox --package-path apps/macos`：132 项测试全部通过（含新增自适应休眠区间测试与纯视觉保存免重排通知/关于版本号防回归测试）。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (29) 成功；`codesign --verify --deep --strict`、`Info.plist` (`CFBundleVersion=29`, `NSUserNotificationAlertStyle=alert`)、`hdiutil verify` (`VALID`)、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机 `open -n -g dist/ClassFlow.app` 启动冒烟测试：主进程 CPU 0.0%、RSS 约 18.8 MB、`SIGTERM` 干净退出。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build29.dmg`（SHA-256 `11af5d219b9f396996a02b15eb9c2ef7c04635eb6c4cd5a7ab30c3e24937d5b6`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build29.zip`（SHA-256 `a7b3629343d019ffa2594e327ce177bf22ecbcbbd5191bb05361857acec729d6`）。

[UNVERIFIED]
- 设置页触控板点按手感、各页视觉间距、通知系统弹窗/浮窗交互需安装 build 29 后实机体验验收；未自动覆盖安装 `/Applications/ClassFlow.app` 或推送 GitHub。

---

### macOS 全应用交互精修与桌面级专注计时体验升级（2026-12-11，v1.2.0 build 30，本地未安装/未发布）

- **App 级专注引擎 + 顶部菜单栏实时计时 + 桌面悬浮迷你专注胶囊**：
  - `FocusSession.swift` 补齐 `remainingSeconds(at:)`、`progress(at:)`、`isCompleted(at:)`、`expectedCompletionDate()`、`menuBarStatusText(at:)`（`🍅 MM:SS` / `⏱ MM:SS` / `⏸ MM:SS`）与 `detailedProgressText(at:targetMinutes:)`，同时清晰表达“已专注时长 / 剩余时长”。
  - `AppState.swift` 将专注计时从单页面视图提升至 App 级生命周期：专注进行中时自动将菜单栏倒计时刷新节拍切换为 1 秒（采用等宽数字 `.monospacedDigit()`，避免菜单栏文字抖动）；即使关闭主窗口或切换至课表/日程页，番茄钟到期仍会在后台自动结算、记录专注历史，并触发 `ReminderCategory.focusComplete` 系统通知与悬浮提醒卡片 + 提示音；在空闲态自动降回低功耗合并定时。
  - 新增 `FocusFloatingHUDController.swift`：原生非抢焦点可拖拽桌面悬浮迷你专注胶囊（`NSPanel` 磨砂材质），实时显示专注标题、已专注/剩余双指标、进度条以及内联暂停/继续、结束并记录、回主界面、隐藏按钮，并在 `AppSettings.enableFloatingFocusPill` 持久化开关（默认开启，向后兼容旧版配置）。
  - `MenuBarExtraController.swift` 升级 `MenuBarFocusBannerView`：菜单栏弹出面板内直接展示进度条、已专注与剩余时间，支持一键暂停/继续、结束记录及显隐悬浮胶囊。
  - `StudyFocusView.swift` 新增悬浮胶囊快捷开关与计时环下方“已专注 / 剩余”双指标胶囊，修复阶段胶囊背景缺失 `.clipShape(Capsule())` 导致的直角外溢，使用静态 `DateFormatter` 消除重复分配，移除会引起视觉跳动的随机名言切换。
- **全应用 macOS 快捷键、细节修复与编译零警告清理**：
  - `ClassFlowApp.swift` 为主窗口补充原生菜单栏快捷键 `⌘1`（课表）/ `⌘2`（日程）/ `⌘3`（专注）；`MainWindowView.swift` 移除与菜单命令冲突的重复隐藏 `⌘T`/`⌘N` 按钮，并修复 `handleTabSelection` 中 `"courses"` 拼写错误导致的标签切换失效（修正为 `"timetable"`）。
  - `CoursePopoverView.swift` 区分课程与普通日程，日程详情不再误标为“教室”（改显示“地点”），并补齐弹出框及 `UnifiedEntityManagerSheet.swift` 顶部按钮的 `.contentShape(...)` 点击热区；`WakeUpTabBar.swift` 补充悬停高亮反馈与完整圆角点击区域。
  - 修复 `CourseAddSheet.swift` 与 `CourseEditSheet.swift` 中 3 处 macOS 14+ `.onChange(of:)` 废弃告警，达成 Release 构建 0 警告。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：134 项测试全部通过（含新增 `focusSessionDualMetricsAndMenuBarText` 与 `appLevelFocusTimerCompletesAndNotifiesInBackground` 2 项专注引擎回归测试），0 警告。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (30) 通过（Release 0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`Info.plist`（`CFBundleVersion=30`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机 `open -n -g dist/ClassFlow.app` 启动冒烟测试：主进程 CPU 0.0%、RSS 约 18.9 MB（19,312 KB）、`SIGTERM` 干净退出。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build30.dmg`（SHA-256 `e89207dad7e3f78df99fcd7e7c8d5de1025a2214b9ceb162f7faa6a0c526c2b4`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build30.zip`（SHA-256 `771071e7710bb014f7bc075973afb1c21694d70b948f32c6b8bcdac78798db87`）。

[UNVERIFIED]
- 桌面悬浮专注胶囊的拖拽手感、菜单栏实时跳秒视觉效果、番茄钟自然到期声音与悬浮弹窗联动，以及全应用触控板点按/快捷键体验，仍需用户安装 build 30 后在桌面 GUI 实机验收；未自动覆盖安装 `/Applications/ClassFlow.app`，未提交或推送 GitHub。

---

### macOS 悬浮专注胶囊右移截断、高度畸变与点击失效修复（2026-12-11，v1.2.0 build 31，本地未安装/未发布）

- **根因**：
  1. `FocusFloatingHUDController` 此前通过 `NSHostingController`（默认 `sizingOptions` 会自动改写 `NSWindow` 尺寸）托管含 `GeometryReader` 与空视图分支的 `FocusMiniPillView`，导致会话显隐或内容变化时窗口宽/高漂移并向右伸出屏幕外（`⏸`/`✅`/`✕` 被截断、且文本折行导致高度增高）。
  2. 无边框 `.nonactivatingPanel` 同时设置了 `canBecomeKey = false` 与 `isMovableByWindowBackground = true`，导致 AppKit 吞噬 SwiftUI 按钮的首击事件，使悬浮胶囊上的按键点击无响应。
- **修复**：
  - `FocusFloatingHUDController.swift` 改用自定义 `FirstMouseFocusHostingView`（`sizingOptions = []`、`acceptsFirstMouse = true`、`mouseDownCanMoveWindow = false`）直接作为 `panel.contentView`，严格锁定面板尺寸为固定 `304 × 56`，并通过纯函数 `defaultFrame(in:)` / `clampedFrame(_:in:)` 每次展示、同步、拖拽及屏幕参数变化时强制钳制在可见屏幕边界内。
  - 面板 `canBecomeKey = true`（保留 `.nonactivatingPanel` 与 `canBecomeMain = false`，不抢占当前前台应用焦点）且关闭 `isMovableByWindowBackground`；左侧拖动区与右侧 `⏸/▶`、`✅`、`✕` 按钮组完全分离并赋予按钮组 `.fixedSize().layoutPriority(2)`，移除 `GeometryReader` 进度条改用 `scaleEffect` 零布局漂移实现。
  - `ReminderHUDController.swift` 同步升级为 `FirstMouseReminderHostingView` + `canBecomeKey = true` + 固定尺寸面板，保障提醒悬浮卡按钮首击必响应；`AppState.startReminderServices()` 补齐启动时同步恢复未结束专注会话的悬浮胶囊。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：135 项测试全部通过（0 警告），含新增 `focusFloatingPillGeometryAndClamping` 几何尺寸与越界钳制回归测试。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (31) 通过（Release 0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`Info.plist`（`CFBundleVersion=31`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机 `open -n -g dist/ClassFlow.app` 启动冒烟测试：CPU 0.0%、RSS 46,240 KB、`SIGTERM` 干净退出。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build31.dmg`（SHA-256 `b9ed1933eea43023b57d710fba72155ac2269c9ab035d856a533e13bacd1fd82`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build31.zip`（SHA-256 `67000a5f778df75431db3e431515b9ce65518b07ae48b7ef28d8f7f2a293f46b`）。

[UNVERIFIED]
- 悬浮专注胶囊与提醒悬浮卡在桌面 GUI 中的首击响应、拖拽手感与多屏/切换空间下的视觉边界仍需安装 build 31 后实机验收；未自动覆盖安装 `/Applications/ClassFlow.app` 或推送 GitHub。

---

### macOS 全量代码审计修复与全模块体验精修（2026-12-12，v1.2.0 build 32，本地未安装/未发布）

- **P0/P1 严重 Bug 与数据安全修复**：
  - **开学前日期崩溃根治**：`CalendarAlertPlan` 与 `CourseNotificationPlan` 对 `weekIndex < 1` 钳制保护并归一化 `event.frequency`，消除 `now < semester.startDate` 时触发 `WeekCalculator` `precondition(weekNumber >= 1)` 崩溃。
  - **单双周/分教室时段防丢失**：修复 `SyncEngine.consolidateSchedules` 无条件合并不同教室/教师/互不重叠单双周时段的 Bug，并停止在本地每次 `AppState.save()` 中强制执行破坏性合并；`LocalDatabase.load()` 解码异常时自动隔离备份 `database.corrupted.<ts>.json`。
  - **系统日历与设置持久化安全**：`AppSettings` 显式编码 `calendarReminderMinutes = null` 以保留“不提醒”；`EventKitCalendarService` 改为 `commit()` 之后再读取 `eventIdentifier` 且 `clearMappedEvents` 仅删除 ClassFlow 映射日程（不误删用户自有日历）；`SyncSettingsTab` 补齐 `hasLoadedCredentials` 门禁防止切页覆盖空凭据、修复 WebDAV 401 误显绿勾并校验 S3 `region`。
  - **专注引擎与窗口生命周期**：`AppState.finishFocusSession()` 改为原生实现（新记录置顶至 `index 0`、15 分钟番茄正常计次、自动取消残留到期通知、清除历史写入墓碑防云端复活）；补齐 `applicationShouldHandleReopen`、`bringMainWindowToFront()` 及 `Settings`/`MenuBarExtra` 的 `.preferredColorScheme`；`FocusFloatingHUDController.hide()` 清理会话停止后台 1Hz `TimelineView` 唤醒，`ReminderHUDController` 避让悬浮胶囊并复用宿主视图；`ReminderCoordinator` `firedIds` 纳入 `fireDate` 避免同日改期被吞。
  - **表单与编辑器数据保真**：修复 `ScheduleItemCreateSheet` 编辑待办清空重复规则与伪造截止日期、编辑日程重置 `endRepeatCount = 10`、非重复日程污染 `endRepeatUntil` 及 `endSection < startSection`；修复 `CourseEditSheet` 打开单双周课程被覆盖为全周与教师字段无法清空；修复 `SemesterManageSheet` 同级 `.sheet` 冲突与空名保存；修复 `UnifiedEntityManagerSheet` “添加待办”错开日程页、重复日程删除传 `Date()` 与任务勾选跳过下次重复生成；修复 `WeekMatrixPickerView` 越界崩溃、`CompactColorPickerRow` 色彩空间漂移及 `WidgetViews` URL 强解包崩溃。
- **全应用 macOS 交互体验精修**：
  - **触控板双指滑周根治**：修复 `TrackpadSwipeCaptureView` 首次滑动后 `.ended/.cancelled` 因 `dx == 0` 永不复位卡死的问题，忽略惯性滚轮与弹窗覆盖层。
  - **深色模式与可读性全覆盖**：修复 `SettingsView`、`StudyFocusView`、`ScheduleItemCreateSheet`、`PomodoroTaskCreateSheet` 深色模式白字白底；优化 `WallpaperBackgroundView` 浅色模式极光/星空梯度并移除自定义壁纸双重暗层；`CourseCardView` 补齐 `.clipped()` 防止文字溢出、修复叠加色隐身与浅色卡片对比度、`dimNonCurrentWeekCourses` 生效。
  - **课表/日程/专注/统计打磨**：`TimetableGridView` 固定星期表头与全天条不随网格滚出视野、开启原生滚动条、动态时间线每分钟刷新且越界隐藏、区分“本周无课”与“无课表”；`WakeUpHeaderView` 新增直接 `<` / `>` / `本周` 按钮、显示选中周真实日期范围并修复系统深色下夜间模式开关；`TodayAgendaTimelineView` 重排响应式双行顶栏（780pt 不溢出）、英雄卡片始终基于真实今日日程、支持点击待办直接编辑；`StudyFocusView` 保留休息阶段不被清空、统一 `H:MM:SS` 时钟并增加清空/删除确认；`PomodoroStatisticsView` 修正按周趋势为真实周一–周日区间、修复 `0/1` 任务分母与热力图悬停跳动；`TimetableAppearanceSheet` 防抖 250ms 落盘、移除冲突重复开关、修正错别字并新增“恢复默认”；全部核心 Sheet 补齐 `Esc`/`⌘S` 快捷键与完整 `.contentShape` 点击热区。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：78 项测试通过（0 警告）。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：139 项测试通过（0 警告），含新增开学前日期防崩、`calendarReminderMinutes = nil` 持久化、单双周防误合并、日视图周边界防回绕及原生专注结算/墓碑回归测试。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (32) 通过（Release 0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`Info.plist`（`CFBundleVersion=32`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机 `open -n -g dist/ClassFlow.app` 启动冒烟测试：CPU 0.0%、RSS 19,424 KB（约 19.0 MB）、`SIGTERM` 干净退出；`git diff --check` 无异常。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build32.dmg`（SHA-256 `de343fc95c72f362adff3590e19e8f69058a45ed48cc36887460606bf3efda89`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build32.zip`（SHA-256 `b58e0aef816c2e8d631d73ed97627c6ec1c893f32ed4dad7bf15a785f12ca377`）。

[UNVERIFIED]
- 触控板连续滑周、深色/浅色模式全页视觉对比、固定表头滚动、悬浮胶囊与提醒卡联动、各弹窗快捷键与触控板点按手感，需用户安装 build 32 后在桌面 GUI 实机体验验收；未自动覆盖安装 `/Applications/ClassFlow.app`，未提交或推送 GitHub。

---

### macOS 严重卡顿根因定位与 CPU / 内存 / 耗电深度性能优化（2026-12-12，v1.2.0 build 33，本地未安装/未发布）

- **实机 `sample` 火焰图定位的两大根本瓶颈**：
  1. **主线程 100% CPU + 906 MB 内存暴涨死循环（P0，Build 32 引入）**：实机采样运行中的 Build 32（`/Applications/ClassFlow.app`）发现进程持续占满 **100.0% CPU** 且 RSS 飙升至 **906 MB**。`sample` 栈追踪（425/504 样本）证实：`ClassFlowApp.swift` 将 `MenuBarExtra(isInserted:)` 改为自定义 `Binding(get:set:)` 并调用 `appState.save()`，而在 macOS 15 上 `AppGraph.graphDidChange -> MenuBarExtraController.updateConfiguration -> _NSSetBoolValueAndNotify` 每次视图图更新都会无条件回调 `Binding.set(true)`，从而触发 `save() -> dataVersion += 1 -> database.save() -> updateWidgetData() -> graphDidChange()` 死循环。
  2. **日期投影 ICU 瓶颈（占 `AppState.save()` / 小组件投影 95%+ CPU）**：`CalendarEventProjector` 与 `CalendarEventRecurrence` 对每次重复日程历史展开都反复调用 `NSDateFormatter.date(from:)` / `.string(from:)`，触发数千次 `icu::SimpleDateFormat::clone() -> DecimalFormat::clone() -> ucurr_forLocale` 高开销堆分配。
- **核心优化清单**：
  - **彻底斩断 KVO 死循环 & 清理冗余保存**：`ClassFlowApp.swift` 将 `MenuBarExtra(isInserted:)` 恢复为只读 `.constant(appState.settings.enableMenuBarExtra)`（并标注不可写回归注释）；`TimetableAppearanceSheet.swift` 与 `CalendarSettingsTab.swift` 移除颜色选择器与无变化 `Binding.set` 内的冗余直接 `save()`，并改为静态 `DateFormatter`。
  - **零分配 `FastISODate` 纯整数公历投影引擎（>10× 提速）**：在 `packages/core-engine` 新增 `FastISODate.swift`（Howard Hinnant O(1) 公历算法 + 零堆分配严格 `YYYY-MM-DD` 解析/格式化）；重写 `CalendarEventProjector.swift`、`CalendarEventRecurrence.swift` 与 `WeekCalculator.swift`，以纯 `Int` 纪元日完成周边界裁剪与重复展开，仅对当前可见周（≤ 7 天）输出日期字符串。核心测试套件 `Calendar recurrence and task successors` 耗时从 `0.152s` 降至 `0.014s`（>10× 提速），`batchCleanupKeepsUUIDsAndEveryOtherDate` 从 `0.433s` 降至 `0.074s`（~6× 提速）。
  - **保存域指纹去重 & 序列化减负**：`AppState.swift` 引入 `computeScheduleDomainFingerprint()`，纯外观/UI 设置保存不再递增 `dataVersion`、不再清空周投影缓存、也不再重复触发 `updateWidgetData()`；`updateWidgetData()` 以整数分钟替代 `ISO8601DateFormatter` 解析；`LocalDatabase.swift` 移除 `.prettyPrinted`（保留 `.sortedKeys`），降低 `database.json` 体积与编解码开销约 40%。
  - **渲染 / GPU / 壁纸显存与耗电优化**：`WallpaperBackgroundView.swift` 实现 `Equatable`（`nonisolated static func ==` 仅比较 4 个壁纸字段，搭配 `MainWindowView` `.equatable()`）、将自定义壁纸解码上限降至 `2048px`（RGBA 位图内存减半）并对静态渐变预设启用 `.drawingGroup(opaque: true)`；`CourseCardView.swift` 移除每卡片高斯模糊 `.shadow(radius: 3)` 消除滚动期 20–30 路离屏模糊合成；`TimetableGridView.swift` 复用已算好的 `sections` 避免重复扫描；`TodayAgendaTimelineView.swift` 的 `TimelineView` 改走 O(1) 缓存 `menuBarSnapshot(at:)` 消除每分钟全量重投影；`ReminderCoordinator.swift` `clockFormatter` 静态化。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：78 项测试通过（0 警告），重复日程投影基准提速 6×–10×。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：140 项测试全部通过（总计 1.75s，0 警告），含新增 `fastISODateAndVisualOnlySaveAvoidsCacheInvalidation` 回归测试。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (33) 通过（Release 0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`Info.plist`（`CFBundleVersion=33`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机连续 8 秒启动采样对比（`open -n -g dist/ClassFlow.app`）：
  - **Build 32（旧，`/Applications/ClassFlow.app`）**：`100.0% CPU`、`906 MB RSS`（持续增长）
  - **Build 33（新，`dist/ClassFlow.app`）**：`t=2s: 0.0% CPU / 18.6 MB RSS`，`t=5s: 0.0% CPU / 18.6 MB RSS`，`t=8s: 0.3% CPU / 19.8 MB RSS`，`SIGTERM` 干净退出；`git diff --check` 无异常。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build33.dmg`（SHA-256 `2025e2f09fb52544d7cbcb1c3e5b5bf3bd73fe849414481afa5788db4d956645`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build33.zip`（SHA-256 `3958098ea44e1e345f0938bdfc30a5bdc421dd1118909cf1b7f6922e6c90d547`）。

[UNVERIFIED]
- 替换安装 Build 33 后（需先强制退出卡死在旧循环中的 Build 32 进程），主窗口长时间停留、多周快速翻页、高频编辑与外观调色时的实际帧率/触控板流畅度与电池续航表现需实机验收；未自动覆盖安装 `/Applications/ClassFlow.app`，未提交或推送 GitHub。

---

### macOS 全模块体验回正、重复专注通知根治与防崩省电加固（2026-12-12，v1.2.0 build 34，本地未安装/未发布）

- **界面排版与窗口交互回正**：
  - **日程页单行顶栏恢复（`TodayAgendaTimelineView.swift`）**：将星期选择器（`周一`~`周日` 竖排日期）放回顶部 `第 X 周` 右侧，并将“回到今日”紧邻放置在星期条左侧，同时针对 `780pt` 最小窗口宽度精简内边距保证单行零溢出。
  - **课表顶栏精简（`WakeUpHeaderView.swift`）**：移除左侧冗余的 `<` / `>` 步进按钮；保留切周后显示的“本周 / 今天”提示胶囊并迁移至右侧 `周 | 日` 分段选择器左侧。
  - **课程/日程详情窗内居中展示（`CoursePopoverView.swift` + `MainWindowView.swift`）**：将此前易溢出主窗口外的原生 `.popover` 替换为带背景点击遮罩与右上角 `✕`（`Esc`）关闭按钮的窗内居中浮层，点击详情、调课、停课与编辑始终保持在主窗口内部。
- **专注通知去重与悬浮/正向计时记忆完善**：
  - **严格单次专注完成提醒（`NotificationService.swift` + `AppState.swift`）**：统一使用 `focusCompletionNotificationId(for:)`，`rebuildNotifications()` 仅保留 `+3s` 离线兜底通知并从 `ReminderCoordinator` 轮询队列中剔除 `.focusComplete`；应用前台运行完成专注时通过 `notifiedFocusSessionIds` 去重并发出 1 条提示/提示音，同时立即取消离线兜底请求，彻底消除重复弹窗与双响提示音。
  - **正向计时暂停操作完善（`StudyFocusView.swift`）**：暂停专注后清晰切换为“继续专注”与 `已暂停` 状态徽标，并在任意专注时长下始终保留「结算」与「重置」按钮；休息阶段提供「跳过休息」与「重置」按钮。
  - **专注偏好与悬浮胶囊记忆（`AppSettings.swift` + `NotificationSettingsTab.swift` + `FocusFloatingHUDController.swift` + `AppState.swift`）**：新增持久化字段 `preferredFocusMode` 与 `preferredFocusMinutes`（向后兼容旧版 JSON）；修复设置页 `enableFloatingFocusPill` 开关绑定未调用 `save()` 的 Bug；区分胶囊上的单次隐藏（`✕` 仅本次会话隐藏，下次开专注仍按记忆开关自动恢复）与系统开关关闭；用 `UserDefaults` 持久化胶囊拖拽位置；为 `FocusFloatingHUDController` 增加无变化短路并移除 `refreshMenuBarCountdown` 每秒高频冗余同步。
- **防崩溃、内存与续航加固**：
  - `WeekCalculator.swift` 移除 `mondayOfFirstWeek` 中的 `fatalError` 与强解包，支持 `/` 分隔与非法日期安全兜底。
  - `LocalSyncRebase.swift` 移除 3 处 `as! [String: Any]` 强转崩溃隐患。
  - `AppState.swift` 为 `restartAutoSyncTimer()` 启用带 `tolerance` 的系统合并休眠；`CalendarAlertPlan.swift` 将 `WeekCalculator` / `CalendarEventProjector` 提升至循环外复用。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：79 项测试通过（0 警告），含新增 `testMalformedSemesterStartDateResilience`。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：142 项测试全部通过（总计 1.65s，0 警告），含新增 `focusCompletionFiresExactlyOnceAndCancelsFallback` 与 `focusPreferencesAndTemporaryPillHidePersistCleanly`。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (34) 通过（Release 0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`Info.plist`（`CFBundleVersion=34`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机连续 8 秒启动采样（`open -n -g dist/ClassFlow.app`）：`t=2s: 0.0% CPU / 18.6 MB RSS`，`t=5s: 0.0% CPU / 18.6 MB RSS`，`t=8s: 0.0% CPU / 18.6 MB RSS`，`SIGTERM` 干净退出；`git diff --check` 无异常。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build34.dmg`（SHA-256 `bfbd64b9740078b03b0c20ab2ab07d0214a5897b6f76b64df2f53bd2078ae990`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build34.zip`（SHA-256 `f7969a2fa663f3b89f7cb84e9cc7d5a77ecc9aa4350669aa62c883008b7431bf`）。

[UNVERIFIED]
- 日程顶栏单行间距、课表详情窗内居中遮罩与确认弹窗兼容、悬浮胶囊重启后位置与开关记忆、正向计时暂停结算与番茄钟自然到时单条提醒需用户替换安装 Build 34 后在桌面 GUI 实机验收；未自动覆盖安装 `/Applications/ClassFlow.app`，未提交或推送 GitHub。

---

### macOS 日视图精简、卡旁精准详情弹窗、通知直达课表详情与 UI 精修（2026-12-12，v1.2.0 build 35，本地未安装/未发布）

- **日视图与详情弹窗体验精修**：
  - **日视图「今」上方按钮清理（`TimetableGridView.swift`）**：移除「今」上方多余的 `<` / `>` 切天按钮，恢复与周视图一致的堆叠月份数字排版并修复浅色模式下近白色选日圆环与当日高光列对比度不足的问题（统一切换为高对比自适应 `Color.accentColor` 配色）。
  - **详情弹窗紧邻卡片精准弹出（`CoursePopoverView.swift` + `CourseCardView.swift` + `TimetableGridView.swift` + `TodayAgendaTimelineView.swift` + `MainWindowView.swift`）**：移除窗内正中央遮罩层，改为在每个课表卡片、全天条胶囊及日程页英雄卡/列表行上直接挂载原生 `.popover(isPresented:arrowEdge:)`；周视图按左右半区智能选择 `.trailing` / `.leading` 弹出方向、日视图按上下半区选择 `.bottom` / `.top`，确保弹窗既贴在所点击日程/课程身旁又始终处于主窗口安全区域内；通过 `CourseDetailPopoverContent` 复用回调逻辑，并在卡片选中时显示 `2pt` `Color.accentColor` 选中描边及 `ScrollViewReader` 自动滚动居中定位。
- **日程/课程通知“查看”直达课表详情页**：
  - **统一路由与精确匹配（`ReminderModels.swift` + `CalendarAlertPlan.swift` + `NotificationService.swift` + `ReminderCoordinator.swift` + `AppState.swift` + `MenuBarExtraController.swift`）**：将 `ReminderCategory.calendarEvent.defaultTargetTab` 与 `CalendarAlertPlan` 的 `targetTab` 统一改为 `"timetable"`；`NotificationService`、`ReminderCoordinator` 与 `ReminderInteraction.open` 完整透传 `sourceId`、`reminderId` 与 `eventDate`；`AppState.openFromReminder(...)` 与 `openOccurrenceInTimetable(...)` 自动切换至“课程”页并跳转到对应教学周与星期、激活主窗口并自动弹出与直接点击该日程/课程完全一致的详情浮窗；即使该日程与当前正常课程重叠，处于通知选定状态时也会保留展示以正确锚定详情弹窗。
- **额外 Bug 修复、UI 美化与性能加固**：
  - **空待办目标入口模式修复 & 行悬停反馈（`TodayAgendaTimelineView.swift`）**：修复空待办卡片“新建待办目标”按钮误打开日程模式表单的问题（改为直开 `.task` 模式），并为日程与待办行增加触控板悬停高亮。
  - **抽屉弹窗切表单防丢失（`WakeUpWeekAndTimetableDrawer.swift`）**：对“新建课表”“管理”按钮增加关闭气泡后 `120ms` 再拉起 `.sheet` 的时序保护，防止 macOS 15 吞掉表单。
  - **底部悬浮磨砂胶囊导航栏（`WakeUpTabBar.swift`）**：升级为自适应壁纸与深浅色模式的悬浮磨砂胶囊导航栏；**`CourseNotificationPlan.swift`** 按时区以 `NSLock` 缓存 `DateFormatter` 实例，消除每次通知规划时的 ICU 重复分配。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：79 项测试通过（0 警告）。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：144 项测试全部通过（总计 1.70s，0 警告），含新增 `reminderOpenRoutesToTimetableAndSelectsOccurrence` 与 `selectedOverlappingCalendarEventRemainsVisibleForPopover` 回归测试。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (35) 通过（Release 0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`Info.plist`（`CFBundleShortVersionString=1.2.0`, `CFBundleVersion=35`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机连续 8 秒启动采样（`open -n -g dist/ClassFlow.app`）：`t=2s: 0.0% CPU / 17.8 MB RSS`，`t=5s: 0.0% CPU / 17.8 MB RSS`，`t=8s: 0.1% CPU / 19.3 MB RSS`，`SIGTERM` 干净退出；`git diff --check` 无异常。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build35.dmg`（SHA-256 `88418db140b05d64cbf8a5f017c45aad1144294bc8cfc1c3cf06b32ae972d785`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build35.zip`（SHA-256 `087916b4096a4bfa8a26c73e2125a01075a9be661f9fab8f3fb670b244467ff5`）。

[UNVERIFIED]
- 日视图顶部取消 `<` `>` 后的对齐观感、课表/日程各边界方位弹出详情卡片（含跨 tab 延迟打开与删除/调课弹出框）、日程通知浮窗/系统通知点击「查看」后自动切周并弹出卡旁详情、磨砂导航栏在浅色/深色壁纸下的质感均需用户安装 Build 35 后实机 GUI 验收；未自动覆盖安装 `/Applications/ClassFlow.app`，未提交或推送 GitHub。

### 2026-12-12 补充：macOS UI 风格统一与组件复用治理（Build 36）

- 新增统一设计系统 [ClassFlowDesignSystem.swift](file:///Users/xin/Desktop/Schedule/apps/macos/Sources/UI/Components/ClassFlowDesignSystem.swift)（`ClassFlowDesign`、`ClassFlowPillTone`、`.classFlowPill`、`.classFlowCard`、`.classFlowInnerRow`、`ClassFlowSheetHeader`），在保持原有三栏极简布局的基础上统一圆角、材质胶囊、卡片层级、行容器及顶部导航对齐。
- 课表日视图与周视图彻底复用同一套顶部表头组件 `timetableHeaderRow` + `timetableDayHeaderCell`（统一 `headerOverhead = 58`，相同双行月份左轴与 `headerColorHex` 圆角日期徽章），并同步对齐 `WakeUpHeaderView`、今日日程、学习专注、统计与热力图、课表详情 Popover、学期/周数抽屉、偏好设置（含小组件设置）及课程/日程管理表单的强调色与容器风格（统一使用系统 `Color.accentColor` 替代局部硬编码 `#FF5A5F`）。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：79 项测试通过（0 警告）。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：144 项测试全部通过（1.690s，0 警告）。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (36) 通过（Release 114.21s，0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`plutil`（`CFBundleShortVersionString=1.2.0`, `CFBundleVersion=36`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机连续 8 秒启动采样（`open -n -g dist/ClassFlow.app`）：`t=2s: 0.0% CPU / 18.8 MB RSS`，`t=5s: 0.0% CPU / 18.8 MB RSS`，`t=8s: 0.0% CPU / 18.8 MB RSS`，`SIGTERM` 干净退出（`after SIGTERM: []`）。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build36.dmg`（SHA-256 `bc6ee88d5ce0fbd9ed9c19286e8e9a9ed452f227424f5e56691c96ac4d37d5f3`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build36.zip`（SHA-256 `11ad34549c274603f4ecfb7f7794a215fa7ee176c70785fcee88ba16ffc65fc5`）。

[UNVERIFIED]
- 日视图与周视图统一样式后的实机视觉观感、各 Tab（日程/课表/学习/统计）与弹窗表单（设置、小组件、课程/日程管理）的材质胶囊及强调色视觉一致性需用户安装 Build 36 后实机 GUI 验收；未自动覆盖安装 `/Applications/ClassFlow.app`，未提交或推送 GitHub。

### 2026-12-12 补充：macOS 异步落盘/壁纸内存/日期缓存与全表单 UI 统一（Build 37，已推 GitHub & Release）

- **性能、内存与耗电进一步优化**：
  - `AppState.swift` + `LocalDatabase.swift` + `ClassFlowApp.swift`：新增串行后台工具队列异步合并写入器 `CoalescingDatabaseWriter`（App 运行期间 `@MainActor` `AppState.save()` 不再同步阻塞 JSON 编码与原子 `fsync`，多次连续保存合并为一次最新快照；同步前及 `applicationWillTerminate` 自动调用 `flushPendingSaves()`，测试与内存事务路径保持同步确定性）。
  - `WallpaperBackgroundView.swift`：移除静态渐变壁纸上的 `.drawingGroup(opaque: true)`（节省全窗口 Retina 离屏 Metal 纹理内存）与 `GeometryReader`，并在切回纯色/预设皮肤时立即调用 `WallpaperImageCache.shared.clearCache()` 释放原自定义壁纸解码位图。
  - `CalendarAlertPlan.swift`、`ClassFlowWidgetViews.swift`、`WidgetExtension/WidgetViews.swift`、`ScheduleItemCreateSheet.swift`、`PomodoroTaskCreateSheet.swift`、`SemesterManageSheet.swift`、`SemesterCreateSheet.swift` 与 `MCPCalendarEditing.swift`：消除循环/渲染热路径内重复 `DateFormatter()` 实例化，统一转为静态 / `NSLock` 缓存实例。
  - `MenuBarExtraController.swift`：`MenuBarFocusBannerView` 移除 1Hz 计时条内的 `GeometryReader`，改用 `scaleEffect(x:y:anchor:)` 零几何重算渲染。
- **全应用设计系统收敛与冗余清理**：
  - `ClassFlowDesignSystem.swift` 新增 `ClassFlowFormHeader` 与 `.classFlowFormCard()`；`CourseAddSheet.swift`、`CourseEditSheet.swift`、`ImportPreviewSheet.swift`、`SemesterManageSheet.swift`、`SemesterCreateSheet.swift`、`TimetableProfilesSheet.swift`、`TimetableProfileEditSheet.swift`、`WeekMatrixPickerView.swift`、`TimetableGridView.swift`、`FocusFloatingHUDController.swift`、`ClassFlowWidgetViews.swift` 及 `WidgetExtension/WidgetViews.swift` 统一迁移至共享页头/卡片及系统 `Color.accentColor`。
  - 核查零引用后删除 4 个历史遗留视图文件：`DayHeaderView.swift`、`UserProfileView.swift`、`MainWindowToolbar.swift`、`WakeUpQuickMenuDrawer.swift`。
- **双端对齐清单沉淀**：在 [CACHYOS_MACOS_PARITY.md](file:///Users/xin/Desktop/Schedule/docs/CACHYOS_MACOS_PARITY.md) 新增第 13 节，完整对照总结 macOS Build 27–37 改动与后续 CachyOS 端对应待更新文件。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：79 项测试通过（1.180s，0 警告）。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：145 项测试全部通过（1.908s，0 警告），含新增 `coalescingDatabaseWriterPersistsLatestPayload` 测试。
- `python3 scripts/test_chatgpt_package.py`：4 项打包测试通过。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (37) 通过（Release 110.05s，0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`plutil`（`CFBundleShortVersionString=1.2.0`, `CFBundleVersion=37`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机连续 8 秒启动采样（`open -n -g dist/ClassFlow.app`）：`t=2s: 0.0% CPU / 18.7 MB RSS`，`t=5s: 0.0% CPU / 18.7 MB RSS`，`t=8s: 0.0% CPU / 18.7 MB RSS`，`SIGTERM` 干净退出（`after SIGTERM: []`）。
- 产物：
  - Release 规范包：`dist/ClassFlow-1.2.0-macOS-arm64.dmg`（SHA-256 `992ce6dc86d0592a83b353a3e71810cfc1c64be90b051320eb9807f0f9cfbd8f`）与 `dist/ClassFlow-1.2.0-macOS-arm64.zip`（SHA-256 `a5868a2f1f53d61d71420a72d077772a47adcfabd7a4c2807cb7f842f8aae9e1`）
  - 独立归档包：`dist/ClassFlow-1.2.0-macOS-arm64-build37.dmg` 与 `dist/ClassFlow-1.2.0-macOS-arm64-build37.zip`

[UNVERIFIED]
- Build 27–37 全部 macOS GUI 实机交互（表单弹窗、桌面悬浮专注胶囊、通知悬浮卡片及“查看”直达课表详情、触控板滑周与深浅色主题切换视觉效果）尚需用户安装 Build 37 后桌面实机验收；未自动覆盖安装 `/Applications/ClassFlow.app`。CachyOS 端尚未同步 macOS Build 27–37 新增交互特性，需在 CachyOS 实机继续迭代。

### 2026-12-12 补充：macOS 极低功耗后台引擎、窗口遮挡感知与全视图零冗余重绘架构升级（Build 38，本地未安装/未发布）

- **P0 并发竞态与状态持久化 Bug 修复**：
  - `AppState.swift`：`CoalescingDatabaseWriter` 新增 `flushAsync()`；`rebuildNotifications()` 与 `applyCalendarCancellationCleanup()` 读取磁盘前先异步排空待写队列，彻底消除快速编辑紧接通知重建或清理时读到旧盘数据的竞态。
  - `StudyFocusView.swift`：修复在空闲态点击切换“番茄钟 / 正向计时”模式仅改内存未调用 `appState.save()` 导致重启或切标签丢失偏好的隐藏 Bug；休息阶段改为基于真实挂钟截止时刻（`breakEndDate`）与暂停剩余秒数计时，切换标签页或休眠恢复后不再停滞或漂移。
- **大幅降低耗电、后台唤醒、内存占用与 GPU 离屏合成**：
  - **窗口遮挡/最小化/隐藏自动感知与后台省电（`AppState.swift`）**：监听 `NSWindow.didChangeOcclusionStateNotification`、最小化、关闭与 App 隐藏事件，动态维护 `isMainWindowVisible`；窗口不可见时自动调用 `trimTransientCachesOnBackground()` 释放每周瞬态投影数组缓存（不破坏 `dataVersion`），并将主界面全部 60s/1s `TimelineView`（`TimetableGridView` 当前时间线、`TodayAgendaTimelineView` 英雄卡、`StudyFocusView` 专注钟）立即停表挂起，后台不可见状态实现近零主动 UI 重绘。
  - **后台定时唤醒大幅削减（`AppState.swift` + `ReminderCoordinator.swift`）**：新增 `AppState.computeMenuBarSleepSeconds(...)`——关闭菜单栏图标或关闭菜单栏倒计时时直接返回 `nil` 停止后台 tick 任务（0 唤醒）；当日已无剩余安排时最长可一次性对齐次日凌晨并休眠 6 小时；30 分钟滚动刷新放宽至 4 小时（`tolerance: 600s`），大幅减少空闲磁盘读取与 `usernoted` IPC。
  - **菜单栏弹出面板零后台唤醒（`MenuBarExtraController.swift`）**：为 `MenuBarCompanionView` 与 `MenuBarFocusBannerView` 增加 `isPopoverVisible` 门禁，仅在用户实际展开菜单栏弹窗时启动 60s/1s `TimelineView`（关闭期间 0 后台唤醒）。
  - **Leaf 视图与悬停隔离、惰性列表与去阴影减显存**：
    - `CourseCardView.swift` 引入窄切片 `CourseCardStyle` + `Equatable` 并在课表网格使用 `.equatable()`，非卡片视觉变化零重绘；`TimetableGridView.swift` 抽出独立 `TimetableDayHeaderCellView` 隔离悬停状态（悬浮星期表头不再整网重算），`MainWindowView.swift` 复用 `timelineEngine.weekCalculator` 并统一空态按钮样式。
    - `StudyFocusView.swift` 移除根级 `.task` 1Hz 状态重写，抽出独立 `FocusLiveClockView`（仅重绘圆环与数字，待办列表/按钮/统计零失效）与 `StudyTaskRowView`，列表全面改为 `LazyVStack`。
    - `PomodoroStatisticsView.swift` 拆出独立 `HeatmapCardSection`、`FocusTrendChartSection` 与 `SubjectDonutChartSection` 并缓存图表序列及扇区数组（指针在同日格或同扇区内移动零状态写入，消除双倍记录过滤与跨卡重绘）。
    - `ClassFlowDesignSystem.swift` 移除 `classFlowCard` 高斯模糊阴影，消除各主标签页多路离屏 Shadow Backing Store 显存开销；`TodayAgendaTimelineView.swift` 与 `UnifiedEntityManagerSheet.swift` 列表容器全部升级为 `LazyVStack`。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：79 项测试通过（1.123s，0 警告）。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：148 项测试全部通过（1.649s，0 警告），含新增 `coalescingDatabaseWriterFlushAsyncGuaranteesFreshDiskRead`、`menuBarSleepIntervalDropsToZeroWhenDisabledAndSleepsLongWhenIdle` 与 `backgroundCacheTrimReleasesTransientWeekCachesWithoutBreakingQueries`。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (38) 通过（Release 109.87s，0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`plutil`（`CFBundleShortVersionString=1.2.0`, `CFBundleVersion=38`, `NSUserNotificationAlertStyle=alert`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）全部通过。
- 实机连续 8 秒启动采样（`open -n -g dist/ClassFlow.app`）：`t=2s: 0.0% CPU / 18.7 MB RSS`，`t=5s: 0.0% CPU / 18.7 MB RSS`，`t=8s: 0.0% CPU / 19.7 MB RSS`，`SIGTERM` 干净退出（`after SIGTERM: []`）。
- 产物：`dist/ClassFlow-1.2.0-macOS-arm64-build38.dmg`（SHA-256 `86b58324561f8936b9c452df2ae85bae333cdb1aafa14b98c6de5cb8e7a3cd98`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build38.zip`（SHA-256 `1cb75360739ed6d4eaa4d2679662e992c2bd6f11cfb7b0e538b3e42f67c7b213`）。

[UNVERIFIED]
- 长时间后台最小化/遮挡休眠功耗曲线、专注计时与休息挂钟恢复精度、统计图表与热力图实机顺滑度及菜单栏弹窗开合响应需安装 Build 38 后在桌面 GUI 实机验收；未自动覆盖安装 `/Applications/ClassFlow.app`，未推送至 GitHub。

### 2026-12-12 补充：macOS 单窗口治理、Canvas 空槽、惰性页签与直接悬浮胶囊（Build 39，已打包验证）

- **单窗口实例与防卡死关闭修复（`ClassFlowApp.swift`、`AppState.swift`、`MainWindowView.swift`、`WakeUpHeaderView.swift`、`MenuBarExtraController.swift`）**：
  - 将主窗口从 `WindowGroup(id: "main")` 迁移为单实例 `Window("ClassFlow", id: "main")` 并禁用 `.restorationBehavior(.disabled)` 与外链兜底 `.handlesExternalEvents(matching: ["*"])`。
  - 修复 `applicationShouldHandleReopen` 返回值与 `primaryMainWindow()` 误选已关闭僵尸窗口的问题，新增可测试纯逻辑 `MainWindowSelectionPolicy`（剔除 `!isVisible && !isMiniaturized` 僵尸窗、`NSPanel` 浮窗及 `Settings` 窗）及 `closeDuplicateMainWindowsIfNeeded()`。
  - 将快捷网格、MCP `open_app(tab: "settings")` 及深链接的设置入口统一路由至 `AppState.openSettingsWindow()`（原生独立 Settings 窗，延长菜单栏 `180ms` 检测防竞态回退模态 sheet），并为导入预览空态兜底关闭按钮。
- **渲染重绘、切页卡顿与冗余 IPC/IO 消除**：
  - `TimetableGridView.swift`：以每列单个 `DayEmptySlotTrackView`（1 个 `Canvas` + 单 `.onContinuousHover` + 单 `.onTapGesture` 经 `nonisolated static func slotIndex` 精确定位）替换全网格 84+ 独立空槽 Button/Popover 实例。
  - `MainWindowView.swift` & `TodayAgendaTimelineView.swift` & `SettingsView.swift`：主界面三标签与设置六分类升级为首次访问惰性创建 + 隐藏保活 `ZStack`，非激活标签挂起 `TimelineView`，切页/切设置零 `Form`/`NSScrollView` 销毁重建卡顿。
  - `NotificationSettingsTab.swift`：去掉触发双次 `usernoted` IPC 的 `appState.scheduleNotifications()` 重复调用，仅依赖 `appState.save()` 防抖管线并延迟刷新诊断状态。
  - `CalendarSettingsTab.swift`：记录 `lastSavedCalendarName`，仅当名称实际变更时才在 `.onDisappear` 写盘；用 `NSLock` 缓存 `ISO8601DateFormatter`。
  - `PomodoroStatisticsView.swift`：连续打卡计算与 24 周（168 格）热力图全面改用 `FastISODate.daysFromCivil` / `formatDayNumber` / `weekdayISO` 纯整数运算，零 `DateFormatter` 及循环 `Calendar.date(byAdding:)` 分配。
- **底部全宽条拆除与直浮胶囊导航（`WakeUpTabBar.swift`、`MainWindowView.swift`、`TimetableGridView.swift`、`TodayAgendaTimelineView.swift`、`StudyFocusView.swift`）**：
  - `MainWindowView` 改用 `ZStack(alignment: .bottom)` 满屏承托内容，`WakeUpTabBar` 去除外层全宽透明包装并使用 `.regularMaterial` 直接悬浮在窗口底端（左右区域点击/滚轮完全穿透），三主页面滚动底部留白扩展至 `72pt` / `76pt`。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：79 项测试通过（1.177s，0 警告）。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：150 项测试全部通过（1.635s，0 警告），含新增 `mainWindowSelectionPolicyExcludesZombiePanelSettingsAndFindsDuplicates` 与 `timetableGridSlotIndexMapping` 回归测试。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (39) 通过（Release 103.69s，0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`plutil`（`CFBundleShortVersionString=1.2.0`, `CFBundleVersion=39`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）及 SHA-256 校验通过。
- 实机 LaunchServices 启动采样（`open -n -g dist/ClassFlow.app`）：轻量主进程采样 `0.0% CPU / 18.5 MB RSS`（18896 KB），`SIGTERM` 后干净退出（`Cleanly exited`）。
- 产物：
  - Release 规范包：`dist/ClassFlow-1.2.0-macOS-arm64.dmg` 与 `dist/ClassFlow-1.2.0-macOS-arm64.zip`
  - 独立归档包：`dist/ClassFlow-1.2.0-macOS-arm64-build39.dmg`（SHA-256 `9f6888e1eef7085bf22b7bf9caef7abe764cad8b21225dee8880d40bc79b41d8`）与 `dist/ClassFlow-1.2.0-macOS-arm64-build39.zip`（SHA-256 `36f8fd6a2d7160ad799bae596cdddf8491d2b850b0a4ebb7b2cbe2a55630fcb0`）

[UNVERIFIED]
- Build 39 单窗口关闭行为、底部胶囊悬浮视效、Canvas 空槽点按/右键与悬浮、设置/主界面各页切换体感需用户安装 Build 39 后桌面 GUI 实机验收；未自动覆盖安装 `/Applications/ClassFlow.app`。

### 2026-12-12 补充：macOS 关窗后台常驻、功耗继续打磨与全应用 45 屏视觉展示包（Build 40）

- **关窗后台服务保活与更细粒度省电（`ClassFlowApp.swift`、`AppState.swift`、`StudyFocusView.swift`、`MainWindowView.swift`）**：
  - `ClassFlowAppDelegate.applicationShouldTerminateAfterLastWindowClosed` 显式返回 `false`，即使关闭唯一主窗口且未开启菜单栏图标，系统提醒协调器、悬浮提醒卡、App 级专注倒计时、桌面悬浮专注胶囊、MCP 本地桥接、ChatGPT 隧道及云同步仍全部常驻运行。
  - `AppState.trimTransientCachesOnBackground()` 在主窗口真正关闭（`primaryMainWindow() == nil`）时释放自定义壁纸解码位图；`computeMenuBarSleepSeconds` 支持在菜单栏图标隐藏时按番茄专注剩余秒数单次休眠至完成（正向计时 `nil` 零唤醒）；`StudyFocusView` 增加 `isTabActive` 门禁，切换离开「学习」页立即停表 1Hz 专注环。
- **全套 45 屏 macOS 界面展示包（`ShowcaseExporter.swift`、`MainEntry.swift`、`docs/showcase/macos/`）**：
  - 新增 `--export-showcase <dir>` 隔离沙箱离屏高分渲染器（屏蔽真实用户库、Keychain 与 `~/.config` 配置文件），导出 **5 大类共 45 张** PNG（主窗口周/日/日程/专注/统计浅深色、菜单栏伴侣、贴卡 Popover、周次与六宫格、悬浮提醒 HUD、悬浮专注胶囊、6 分类偏好设置、17 张管理/编辑弹窗及桌面小组件全家桶）与索引 [`docs/showcase/macos/README.md`](file:///Users/xin/Desktop/Schedule/docs/showcase/macos/README.md)，并打包至 `dist/ClassFlow-1.2.0-macOS-Showcase.zip` 纳入 GitHub Release `v1.2.0`。

[VERIFIED]
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path packages/core-engine`：79/79 通过（0 警告）。
- `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache TMPDIR=/tmp swift test --disable-sandbox --package-path apps/macos`：152/152 通过（1.656s，0 警告，含新增后台保活与免轮询聚焦测试）。
- `CLASSFLOW_SKIP_INSTALL=1 ./scripts/package_macos.sh` 构建 v1.2.0 (40) 通过（Release 105.98s，0 警告）；`codesign --verify --deep --strict dist/ClassFlow.app`、`plutil`（`CFBundleShortVersionString=1.2.0`, `CFBundleVersion=40`）、`hdiutil verify`（`VALID`）、`python3 scripts/test_mcp_transport.py`（30 工具）及 SHA-256 校验通过。
- 实机 LaunchServices 启动采样（`open -n -g dist/ClassFlow.app`）：`t=3s: 0.0% CPU / 18.2 MB RSS`（18608 KB），`t=8s: 0.0% CPU / 18.2 MB RSS`，`SIGTERM` 后干净退出（`Cleanly exited`）。
- `--export-showcase docs/showcase/macos`：19s 完整生成 45/45 有效 PNG，经 `file` 校验及多类截图人工视觉抽检无空白/截断；打包 `ClassFlow-1.2.0-macOS-Showcase.zip`（SHA-256 `f07b034efe2a01a1d8ddf7288879a3905bd49d1fe7446f81d17562cc21a4d89f`）。
- 产物：
  - Release 规范包：`dist/ClassFlow-1.2.0-macOS-arm64.dmg`（`0add754d211bd9008f49fc943c698b4ed117da3c8216a5d2b232658d6a62ecaf`）与 `dist/ClassFlow-1.2.0-macOS-arm64.zip`（`b639a7732c3a2d4101c6222c9742f2938a0a81d869a78f5fe252a0e5cced336b`）
  - 独立归档包：`dist/ClassFlow-1.2.0-macOS-arm64-build40.dmg`、`dist/ClassFlow-1.2.0-macOS-arm64-build40.zip`、`dist/ClassFlow-1.2.0-macOS-Showcase.zip`

[UNVERIFIED]
- Build 40 关窗后长时间后台提醒送达与唤醒重开、多设备真实云同步合并及实机续航尚待用户安装 Build 40 后桌面实机验收；未自动覆盖安装 `/Applications/ClassFlow.app`。

### 2026-12-20 Android 平板自适应重构与 Build 55 Kotlin 语义回填（build 29 本地预览）

- **范围与边界**：保留 Android 既有业务层与数据格式（CourseDataManager SharedPreferences JSON、FullSyncManager、ClassFlowBackupManager、Reminder*、Glance widgets、AndroidAutomation/ChatGPT 前台服务、KeyStore、CalendarContract 同步、hyperos-adapter），不迁移 Room，不修改线上同步/备份协议；仅重建 UI/导航/状态管理/自适应壳。
- **新架构**：新增 `ui/theme/ClassFlowTheme.kt`（macOS 系统蓝浅 `#007AFF` / 深 `#0A84FF`、绿/琥珀、windowBg/card/separator 语义 token 映射 Material 3）；`ui/components/AdaptiveLayout.kt` 使用 `WindowWidthSizeClass` 与可用窗口尺寸/字体缩放/高度推导 `Compact/Medium/Expanded`；`ui/navigation/AdaptiveAppShell.kt` 在紧凑屏使用底部 NavigationBar，平板竖屏/横屏使用 NavigationRail（含设置入口）；`ui/state/ClassFlowViewModel.kt` 持有业务数据列表、设置与 `SavedStateHandle` 导航状态（tab/学期/周次/课表模式/日程周与日/学习子页/设置分类）；MainActivity 启用 edge-to-edge、Insets、深浅色状态栏图标、`enableOnBackInvokedCallback` 与 `BackHandler`，移除旧 MacStyleTabBar。
- **页面自适应**：日程页在 Expanded 展开为时间线（Hero/课程）+ 待办双栏，日期/周切换状态改由 ViewModel 保存，周次上限使用开学信息而非硬编码 25，日期/周/新建按钮触控区至少 48dp；学习页在 Expanded 拆为专注时钟 + 待办/最近记录双栏，计时器/目标/子页使用 rememberSaveable/ViewModel，切 tab 不丢失；设置改为全屏自适应页（宽屏分类侧栏 + 内容双栏，紧凑屏分类列表进入二级页 + 返回），分类状态保存到 ViewModel，使用系统蓝与 `#ECECEC`/卡片 token；课程/日程详情底部 sheet 在大屏限制最大宽度 560dp，课程/日程/待办编辑器补充 IME 与导航栏 padding；课程表今日角标按浅/深色改用 macOS Build 47/90 的 `#1F1F1F`/`#E86C62`，中等及以上平板显示周步进按钮。
- **Build 54–55 Kotlin 语义**：
  - `ClassFlowBackupManager` 严格导入：4096 条目、128MB 单条、256MB 累计上限、STORE 大小一致性、读取长度校验、CRC-32、重复条目拒绝、确定性固定时间戳/固定条目顺序；manifest appVersion 修正为 1.2.0。
  - 重复规则：`normalizeFrequency` 支持 `workday`/`每两周`/别名；`normalizeEndRepeatType` 归一化 `until_date`/`until`/`untildate` → `untilDate`、`不重复` → `never`；`CalendarEventProjection`、`ScheduleAddDialog`、`CourseDataManager` 接入；新增 `TaskRecurrence` 归一化任务频次/结束类型并在完成重复任务时生成严格晚于原点的后继。
  - 模型解码：Semester.totalWeeks 1..60、CourseSchedule dayOfWeek 1..7/startSection≥1/endSection≥start、WeekPattern start/endWeek 1..60、日程 start/end 节次与 customDays/customWeeks 过滤排序。
  - ICS：按学期时区生成 `VTIMEZONE`（含标准/夏令时偏移与缩写）并写入 `DTSTART;TZID=...`；新增 `generateSemesterICSCalendar` 遍历 1..max(1,totalWeeks) 有效周、`showNonCurrentWeekCourses=false` 跳过幽灵周；主界面导出改用整学期导出。
  - 同步：`FullSyncManager.mergeCourseSchedules` 先按同 UUID 原位更新（保留本地非空教室/教师、缺失 customWeeks/自定义时间回退），再走重叠启发式，避免移动课时被吞并。
  - 小组件：`NextClassWidgetPlan` 保留 `refreshAt` 下一开始/结束/午夜边界并新增 `fallbackAt`（不晚于 15 分钟），`NextClassWidgetRefresh` 按 `fallbackAt` 排程非唤醒闹钟；全天/跨午夜/DST 行为沿用现有测试。
- **验证**：
  - 工具链：本机无系统 java/adb；使用 JDK17 `/home/findxin/.gradle/jdks/eclipse_adoptium-17-amd64-linux.2`；Gradle 8.10.2；AGP 自动补齐 Android SDK `/home/findxin/下载/android-sdk` 的 `platforms/android-35`、`build-tools/34.0.0`、`platform-tools`（adb 37.0.3），未提交 local.properties。
  - `:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest`：app **101** 项 + adapter **2** 项全部通过（新增 `Build55ParityTest` 8 项与 `AdaptiveLayoutTest` 2 项）；`:app:assembleRelease` 成功；`apksigner verify` 通过，沿用项目 debug 签名；aapt badging 确认 `org.classflow` versionCode **29** / versionName **1.2.0** / minSdk 26 / targetSdk 35，包内含 `assets/android_mcp_tools.json`。
  - 产物：`dist/ClassFlow-Android-1.2.0-build29-preview.apk`（14,188,719 字节，SHA-256 `812dbf121055d11a2c07ea913c119bd7d8cffcfb433f232991c90c1f892d749c`）及 `.sha256`；`dist/SHA256SUMS.txt` 已同步。未 push、未发布、未覆盖安装真机。
- **限制 / [UNVERIFIED]**：当前 `adb devices` 无连接设备，联想 Y900 11 寸真实分辨率/DPI/Android/ZUI 版本、横竖屏、分屏/自由窗口、大字体、键盘弹出、真实点击手感与视觉截图均未实测；未新增 Compose UI/Robolectric 仪器测试；Room 仍为未使用脚手架；真实 BYOC/WebDAV、通知送达与 ChatGPT 云端调用保持既有未验收边界。


### 2026-12-20 Android 横屏悬浮胶囊导航（build 30 本地预览）

- **方案确认**：用户选择方向 A：Expanded 横屏采用 macOS 式全宽画布 + 悬浮底部胶囊导航（日程 / 课程 / 学习），Medium 竖屏继续使用 NavigationRail，Compact 保持底部 NavigationBar；业务层、存储与同步/备份协议不变。
- **实现**：
  - `ui/components/AdaptiveLayout.kt` 增加 `isPortrait`、`isTabletLayout`、`usesFloatingCapsule`；`usesNavigationRail` 调整为仅 Medium 或 Expanded 竖屏使用；`forWindow` 与 `fromWindowSizeClass` 保留字体缩放/高度降级逻辑。
  - `ui/navigation/AdaptiveAppShell.kt` 新增 `AdaptiveFloatingCapsuleShell`：底部居中圆角胶囊（选中蓝色 pill、图标 + 文字、每项 ≥48dp 高触控区）与独立 48dp 设置圆钮；内容避开状态栏/导航栏 Insets。
  - `WakeUpHeaderView` 平板头部判定改用 `isTabletLayout`；课表网格/日视图、日程、学习页在悬浮胶囊模式下增加 88dp 底部内容留白，避免最后一项被胶囊遮挡。
  - `apps/android/app/build.gradle.kts` versionCode 29 → 30。
- **验证**：
  - `JAVA_HOME=/home/findxin/.gradle/jdks/eclipse_adoptium-17-amd64-linux.2 ANDROID_HOME=/home/findxin/下载/android-sdk apps/android/gradlew -p apps/android :app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease --rerun-tasks`：app **102** 项（`AdaptiveLayoutTest` 5 项）+ adapter **2** 项全部通过；`:app:assembleRelease` 成功。
  - 产物：`dist/ClassFlow-Android-1.2.0-build30-preview.apk`（14,188,715 字节，SHA-256 `014faacdfc8ffec280c2cf5e4f82ad27f362fd338cef4161ce7e472efade54a9`）及 `.sha256`；aapt 确认 `org.classflow` versionCode 30 / versionName 1.2.0 / minSdk 26 / targetSdk 35；apksigner debug 签名校验通过；`assets/android_mcp_tools.json` 仍打包；`dist/SHA256SUMS.txt` 已追加并排序。
  - 更正：build 29 条目中的 APK 字节数应为 14,172,335（原记录 14,188,719），SHA-256 与文件本身一致。
- **限制 / [UNVERIFIED]**：本机无连接 Android 真机/模拟器；联想 Y900 11 寸实际分辨率/DPI/Android/ZUI、横屏胶囊视觉与触控、竖屏 rail、分屏/自由窗口、大字体、键盘弹出均未实测；学习计时器切 tab 状态丢失问题仍未修复（后续单独处理）；未新增 Compose UI/Robolectric 仪器测试；未 push、未发布、未覆盖安装真机或用户数据。


### 2026-12-20 Android 专注计时状态提升与跨 Tab 保持（build 31 本地预览）

- **根因**：`StudyScreen` 的 `rememberSaveable` 计时状态和 `LaunchedEffect` ticker 随 composable 离开组合销毁；主界面按 tab `when` 切换页面，切到其他 tab 后计时停止且状态丢失（此前 build 29 记录的“切 tab 不丢失”不准确）。
- **实现**：
  - 新增 `ui/state/FocusTimerState.kt`：集中定义 `StudyFocusMode` / `TimerPhase` 与纯函数状态机（模式切换、时长设置 1..180、暂停/继续、每秒 tick、番茄完成进入 5 分钟短休息并返回完成分钟数、结算、重置、绑定/启动任务）；仅运行中禁止切换模式和时长。
  - `ClassFlowViewModel` 持有 `focusTimer`，通过 `SavedStateHandle` 持久化模式/阶段/时长/剩余秒数/正向秒数/运行状态/完成番茄数/当前任务 ID；`viewModelScope` 驱动 1 秒 ticker，切换 tab 时计时继续，旋转/进程重建恢复；番茄完成或提前结算会写入专注记录、每日专注分钟并更新当前任务进度，避免重复记录。
  - `StudyScreen` 改为消费 `FocusTimerState` 和回调，移除页面内计时器与完成写库逻辑；`MainActivity` 接入 ViewModel 回调，课程/日程一键专注改由 ViewModel 创建/查找任务并启动。
  - 新增 `FocusTimerStateTest` 5 项纯状态回归。
- **验证**：
  - `JAVA_HOME=/home/findxin/.gradle/jdks/eclipse_adoptium-17-amd64-linux.2 ANDROID_HOME=/home/findxin/下载/android-sdk apps/android/gradlew -p apps/android :app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease --rerun-tasks`：app **107** 项（新增 `FocusTimerStateTest` 5 项）+ adapter **2** 项全部通过，`:app:assembleRelease` 成功。
  - 产物：`dist/ClassFlow-Android-1.2.0-build31-preview.apk`（14,188,715 字节，SHA-256 `cb23d21430f4d507428da474b85acc01c4aef3386534f0a985c8c9f88a1f8140`）及 `.sha256`；aapt 确认 versionCode 31 / versionName 1.2.0 / minSdk 26 / targetSdk 35；apksigner debug 签名校验通过；`assets/android_mcp_tools.json` 仍打包；`dist/SHA256SUMS.txt` 已追加排序。
- **限制 / [UNVERIFIED]**：本机无连接 Android 真机/模拟器，跨 tab 计时、锁屏/后台/进程重建后的恢复与倒计时到达完成、任务进度写入和通知行为未真机实测；进程被杀期间流逝的墙钟时间尚未补偿（恢复后从保存的剩余秒数继续）；未新增 Compose UI/Robolectric 仪器测试；未 push、未发布、未覆盖安装真机或用户数据。


### 2026-12-20 Android 导入预览与大屏编辑器（build 32 本地预览）

- **导入预览**：新增 `ui/import/ImportPreviewDialog.kt`，选择 `.classflow` / `.ics` 文件后先解析并弹出预览，展示来源格式、包含学期、课程总数、日程系列（含永久排除日期数量）、例外规则数量及同名课程冲突；确认后沿用既有导入规则（`.classflow` 替换学期/课程/例外并合并同 UUID 日程，`.ics` 追加课程/日程并合并排除日期），解析后统一 `vm.reloadAll()` 刷新学期选择与投影；按钮与卡片遵循 macOS 41 参考层级。
- **大屏编辑器**：课程添加/编辑、日程/待办编辑器在 Expanded 使用 760×720dp 上限，其余窗口保持 680×680dp，继续保留 IME 与导航栏 padding。
- **测试**：新增 `ImportPreviewSummaryTest` 1 项覆盖概览计数、冲突去重与排除日期统计。
- **验证**：
  - `JAVA_HOME=/home/findxin/.gradle/jdks/eclipse_adoptium-17-amd64-linux.2 ANDROID_HOME=/home/findxin/下载/android-sdk apps/android/gradlew -p apps/android :app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease --rerun-tasks`：app **108** 项 + adapter **2** 项全部通过。
  - 产物：`dist/ClassFlow-Android-1.2.0-build32-preview.apk`（14,205,099 字节，SHA-256 `d77520d1f32058a097c474f22a97fcb11b17e0db31a72e6bad8d04c922e3bcc9`）及 `.sha256`；aapt 确认 versionCode 32 / versionName 1.2.0 / minSdk 26 / targetSdk 35；apksigner debug 签名校验通过；`dist/SHA256SUMS.txt` 已追加排序。
- **限制 / [UNVERIFIED]**：无连接 Android 真机/模拟器，导入预览视觉、文件选择器回传、真实大文件导入、编辑器横屏布局均未真机实测；未新增 Compose UI/Robolectric 仪器测试；未 push、未发布、未覆盖安装真机或用户数据。


### 2026-12-20 Android Y900 11 真机验收与后续修复（build 33–35，最终 build 35 本地预览）

- **设备实测**：`adb devices` 识别 `HA2KJP88`，型号 `TB711FU_PRC`（联想拯救者 Y900 11），Android 17 / SDK 37，ZUXOS 2.5.11.118，物理 2560×3840，密度 480dpi（3×），逻辑 853×1280dp 竖屏 / 1280×853dp 横屏；测试时设备处于横屏。`org.classflow` 测试前未安装，先安装 build 32 验证，再升级到 build 35；测试数据仅含本机示例课程与一条临时 ICS 事件（测试前执行过一次 `pm clear`，当时数据均为本轮刚创建的测试数据）。
- **真机验证 `[VERIFIED]`**：
  - 横屏课表：7 日全宽网格、左侧节次轴、顶部日期/周次/周步进/周-日切换/添加导入导出/更多，底部悬浮胶囊（日程/课程/学习）+ 独立设置圆钮；浅色与深色模式均截图确认（`docs/showcase/android-2026-12-20/`）。
  - 课程点按底部 sheet（横屏限宽 560dp）；详情内“编辑”打开课程编辑对话框（Expanded 760×720dp 上限），“取消”正常返回。
  - 日程页横屏双栏：左侧 Hero + 当日课程时间线，右侧今日待办；学习页横屏双栏：左侧专注时钟，右侧待办清单。
  - 专注计时：点击开始专注后 25:00 → 24:56；切到日程页 2 秒再切回学习页显示 24:51，状态未丢；暂停按钮可停止计时。
  - 统计页：4 个指标卡在 Expanded 横排，蓝色热力图/今日蓝框、蓝色趋势柱与环形分布卡片入口；设置页宽屏侧栏 + 内容双栏；主题切换深色/跟随系统正常。
  - 导入：粘贴 JSON 导入示例课程后可在课表显示；通过 SAF 文件选择器选中 `/sdcard/Download/classflow_test.ics`，弹出导入预览（概览数据、策略、取消/确认开始导入），确认后返回课表并显示导入的“期中项目里程碑”课程卡。
- **本轮修复**：
  - 默认学期 ID 为 `sem_main`，但粘贴 JSON、ICS 导入与示例数据曾硬编码 `semesterId = "sem_1"`，导致导入课程不在当前学期显示；`MainActivity` 与 `PasteJSONImportDialog` 改为使用当前激活学期 ID，ICS 导入课程映射到激活学期，并在导入后 `vm.reloadAll()`；同时修复 `AgendaScreen` 下一周箭头仍按硬编码 25 周判断的问题。
  - 学习统计页对齐 macOS 配色：热力图改为 `#E8ECF4/#BFD8FF/#7FB6FF/#3B8FF5/#007AFF` 蓝色阶、今日蓝框；Expanded 4 指标卡横排（其余 2×2）；趋势当前项使用系统蓝。
  - 导入预览策略卡片修正 `palette.fill.copy(alpha=0.7f)` 导致的高饱和蓝底与低对比度问题；`FileImportDialog` 主按钮由旧紫色改为主题蓝。
  - 新增 `ImportPreviewSummaryTest`（1 项）覆盖概览计数/冲突/排除日期统计；当前总测试 app 108 + adapter 2。
- **产物**：最终本地包 `dist/ClassFlow-Android-1.2.0-build35-preview.apk`（14,205,099 字节，SHA-256 `6c814d8e887f959111d25623635304bc8aa31af7147a6d99ebed058a8955090a`）及 `.sha256`；versionCode 35 / versionName 1.2.0 / minSdk 26 / targetSdk 35；同目录保留 build 30–34 中间预览包（未发布）。
- **限制 / `[UNVERIFIED]`**：竖屏 NavigationRail 布局、分屏/自由窗口、系统大字体、IME 键盘弹出、横滑切周与边缘返回手势、通知/小组件、云同步与 ChatGPT 隧道后台存活未在真机完成验收（当前设备横屏且未修改系统旋转/字体等全局设置）；未新增 Compose UI/Robolectric 仪器测试；未 push、未发布 GitHub Release。


### 2026-12-20 Android 48 屏差距审计与核心视觉修正（build 36 本地预览）

- **诚实结论**：build 35 并非“48 屏 1:1 完成”，仅完成自适应壳与核心屏真机验收；新增 `docs/ANDROID_MACOS_PARITY.md` 逐条审计 48 张 macOS 参考图（✅ 对齐 / ◐ 部分 / ❌ 未实现 / ➖ 平台专有）。当前约 6 项达到真机核对，其余仍为部分或缺失；主要缺口：设置「日历」页、作息方案管理、小组件实时预览/Smart 模式、事项管理全屏 sheet、课程编辑作用域、学习页番茄待办字段、提醒/专注 HUD（Android 用通知/组件替代）。
- **核心视觉修正**：
  - 课表头部改为 macOS 风格：`第16周 · 周日` + `12/14 — 12/20 · 2026-2027 秋季学期`（来自学期开始日计算周范围），点击仍打开周次/课表抽屉。
  - 日程页日期条选中项改为实心系统蓝 + 白字（对齐 macOS 04）。
  - 学习页“番茄钟/正向计时”和时长胶囊选中态由黑底改为系统蓝底白字（对齐 macOS 06）。
  - 设置→通用新增「作息时间表」快捷行并打开节次时间编辑；关于页版本改为读取真实包版本（1.2.0），新增运行平台/核心引擎/数据模式/开源协议真实信息行，去掉过时的 1.0.0 文案。
- **真机验证**：Y900 11 横屏截图刷新头部/日程/学习/设置通用/关于（`docs/showcase/android-2026-12-20/`）；build 36 已安装。
- **验证与产物**：
  - app **108** 项 + adapter **2** 项单测通过；`:app:assembleRelease` 成功。
  - `dist/ClassFlow-Android-1.2.0-build36-preview.apk`（14,205,099 字节，SHA-256 `639d0afc4bc338688e8b4050449c45baa262f09fa5e6cecf8ccf892dce790cd4`）及 `.sha256`；versionCode 36 / 1.2.0 / minSdk 26 / targetSdk 35。
- **限制 / `[UNVERIFIED]`**：其余 48 屏差距见 `docs/ANDROID_MACOS_PARITY.md`；竖屏 rail、分屏/自由窗口、大字体、IME、通知/组件真机送达、云同步/ChatGPT 后台仍未验收；未 push/发布。


### 2026-12-20 Android 48 屏逐批对齐（build 37–39，最终 build 39 本地预览）

- **日视图与全天行**：`TimetableScreen` 的日视图改为复用 `TimetableCanvas` 的单日全宽课表（可点选顶部七日日表头切换日期）+ `AllDayEventsRow` 全天事件行；`WakeUpDayHeaderRow` 支持高亮指定日期与点击；头部标题随日视图显示所选星期。
- **设置补全**：
  - 新增 `data/local/CalendarMappingStore.kt`（设备本地 SharedPreferences 映射/最近同步时间），`AndroidCalendarSyncService` 支持自定义日历名与 `deleteEvents`。
  - 新增 `ui/settings/CalendarSettingsView.kt` 并在设置侧栏加入「日历」分类（与 macOS 23 一致顺序）：日历权限请求、目标日历、提醒 0/5/15/30m、已同步数量/最近时间、同步到系统日历、清空已同步日程；build 38 修复其嵌套 verticalScroll 导致崩溃（外层设置页已滚动）。
  - 设置通用页新增「数据管理」专注记录条数 + 清空历史；关于页加入应用图标、v1.2.0 胶囊、四行信息卡、GitHub 主页/复制版本与版权；作息时间表快捷入口保留。
- **弹层与页面（并行子任务）**：
  - 事项管理 `UnifiedItemManagerDialog` 重做为 960×760dp 级别自适应 Dialog：学期副标题/添加课程/完成、三 Tab、搜索、macOS 风格课程/日程/待办卡片与 42dp 编辑删除；MainActivity 已接线添加课程。
  - 小组件弹窗 `WidgetsInfoDialog` 重做为自适应大屏 Dialog，含 2×2/4×2/4×4 规格预览、添加步骤和入口说明。
  - 学习页新建专注待办改为自适应 Dialog（名称/课程/优先级/起止/重复/15–120m 时长预设/备注）。
  - 课表外观弹窗按 CachyOS 35 重排三组卡片与头部；节次时间编辑按 CachyOS 38 重做为 Dialog + 快捷模板（标准作息/早八作息）+ 逐节时间输入。
  - 快捷功能六宫格文案对齐 macOS：偏好设置/桌面小组件/夜间模式。
- **真机验收**：Y900 横屏截图验证日视图（周二含课程全宽卡片）、设置日历/通用/关于、事项管理、小组件预览、新建专注待办、课表外观、上课时间设置；`docs/showcase/android-2026-12-20/` 已更新（截图来自 build 39）。build 37 曾出现日历页嵌套滚动崩溃，build 38 修复并重新截图。
- **测试/产物**：app **108** 项 + adapter **2** 项全部通过；最终包 `dist/ClassFlow-Android-1.2.0-build39-preview.apk`（14,287,019 字节，SHA-256 `900cc9ee2316f7456d08c7b28e9a0bbda8383298d7eba3841ac5471a6139bd34`）及 `.sha256`；保留 build 30–38 中间包；versionCode 39 / 1.2.0 / minSdk 26 / targetSdk 35。
- **仍未 1:1**：作息时间表多方案（profiles 36/37）、小组件 ExtraLarge/Smart 显示模式（46–48）、部分编辑弹层（31 作用域、32/33/39/40 细节）、通知页完整项、桌面专有 HUD/伴侣（按 Android 通知/组件替代）；详见 `docs/ANDROID_MACOS_PARITY.md`。竖屏/分屏/大字体/IME/真实通知与云同步后台仍 `[UNVERIFIED]`。


### 2026-12-20 Android 作息方案与学期管理对齐（build 40–41，最终 build 41 本地预览）

- **作息时间表方案（36/37）**：
  - 新增 `TimetableProfile` 模型（与 Mac/CachyOS 共享默认 UUID `...1101` / `...1102`、字段名 id/name/sections/fixedDuration/sectionDurationMinutes、默认“默认”13 节与“早读作息 (08:00 开始)”12 节）。
  - `CourseDataManager` 新增 `timetable_profiles_json` / `active_profile_id` 持久化与 JSON 解析；`ClassFlowViewModel` 加载/选择/保存/删除方案，选择或保存当前方案时把 sections 应用到 `sectionTimes` 与当前学期（保留既有 semester 数据兼容）。
  - 新增 `ui/settings/TimetableProfilesDialog.kt`：自适应大屏方案列表（新建/选择/编辑/删除/当前主课表标记）与 `TimetableProfileEditDialog`（名称、固定时长联动、时长下拉、逐节 HH:mm 输入与校验、添加/删除、保存）；设置→通用“作息时间表”改为打开方案管理；快捷功能“上课时间”仍打开当前学期节次编辑。
  - 新增 `TimetableProfileTest` 2 项（默认 UUID/节数 + JSON 往返/排序/字段保持）。
- **课表管理/新建课表（39/40）**：
  - 通过子任务重做 `WakeUpHeaderView` 的学期管理与新建对话框：自适应 Dialog、学期卡片/当前主课表/日期范围/周数/节数、设为主课表/编辑/删除、新建课表表单（名称/开学日期/总周数 1–35/作息模板、按周数计算 endDate 并写入 sections）；`TimetableScreen` 传入当前 `sectionTimes` 作为 initialSections。
- **真机验收**：Y900 横屏截图验证设置时间表列表、编辑时间表（含固定时长/逐节时间）、课表管理、新建课表；选择“默认”方案后课表节次轴从 08:00 更新为 08:30（真机确认方案应用链路）；截图更新到 `docs/showcase/android-2026-12-20/`（20–23）。
- **测试/产物**：app **110** 项 + adapter **2** 项全部通过；build 40 初版测试因测试 ID 非合法 UUID 失败已修正并重新构建；最终包 `dist/ClassFlow-Android-1.2.0-build41-preview.apk`（14,319,787 字节，SHA-256 `2813569e173ce0db181e1691a961a680a6436dc654ec428ee5f8671581c4a13f`）及 `.sha256`；保留 build 30–40 中间包；versionCode 41 / 1.2.0 / minSdk 26 / targetSdk 35。
- **限制 / 仍未 1:1**：作息方案目前仅本地持久化，未接入 BYOC snapshot/`.classflow` 的 timetableProfiles 字段合并（Mac/CachyOS 已有该字段，需后续补兼容测试）；小组件 ExtraLarge/Smart 显示模式（46–48）、课程编辑作用域（31）、日程/待办编辑器细节（32/33）、通知页完整项（24）、平台专有 HUD（16–19）仍未完成；竖屏/分屏/大字体/IME/通知组件真实宿主与云同步后台仍 `[UNVERIFIED]`。


### 2026-12-20 Android 核心视觉与通知/日程弹窗对齐（build 42 本地预览）

- **主界面视觉**：默认浅色壁纸改为蓝青渐变（`#D6E4FF → #E1ECFF → #DDF3F2`），深色默认改深蓝青；Expanded 横屏底部悬浮胶囊改为文字版（日程/课程/学习，选中系统蓝底白字，保留独立设置圆钮）；Expanded 课表头隐藏上一周/本周/下一周步进按钮，与 macOS/CachyOS 一致（点击标题仍打开周次抽屉）。
- **日程页头部**：日期标题改为 `M月d日 星期X`；Expanded 横屏把日期+周切换+七日日期条+新建按钮合并为单行（宽度 ≥1180dp 460dp 日期条，否则 370dp），窄屏保留上下两行布局；选中日期实心蓝底白字。
- **通知设置（24）**：重做为“课前提醒与通知”：系统权限卡（通知授权状态、请求授权、打开系统通知设置、精确提醒/闹钟状态与系统设置）、提醒方式卡（开启上课提醒、提前 5/10/15/20/30 分钟、系统渠道说明与入口），全部接入真实权限/prefs/ReminderScheduler；Y900 截图验证。
- **日程/待办弹窗（32/33）**：`ScheduleAddDialog` 重做头部与四组卡片（标题+颜色、日期/全天/时间模式/节次或起止时间、重复/提醒、地点备注；待办模式含优先级/起止/重复/15–120m 时长预设/备注），保留原字段与保存逻辑；日程模式 Y900 截图验证。
- **截图/文档**：更新 `docs/showcase/android-2026-12-20/` 01/04 及新增 24/25；`docs/ANDROID_MACOS_PARITY.md` 更新 01/04/15/24/32/33 状态。
- **测试/产物**：app **110** 项 + adapter **2** 项全部通过；最终包 `dist/ClassFlow-Android-1.2.0-build42-preview.apk`（14,336,171 字节，SHA-256 `4c260f3b52e7308b16a82ba1644233a11362710bf5d5ed064335077a0b308f24`）及 `.sha256`；versionCode 42 / 1.2.0 / minSdk 26 / targetSdk 35；保留 build 30–41 中间包。
- **仍未 1:1**：课程编辑作用域（31）、小组件 ExtraLarge/Smart 显示模式（46–48）、平台专有 HUD（16–19）、快捷操作 Popover 形态（15）；作息方案未接入 BYOC snapshot；深色多屏、竖屏/分屏、大字体/IME、系统通知/组件真实宿主与云同步后台仍 `[UNVERIFIED]`。


### 2026-12-20 Android 日程页结构精修（build 43 本地预览）

- **用户反馈**：日程界面仍明显不像 macOS/CachyOS；审计确认主要结构错误：Hero 卡被放在左栏内、右侧待办栏固定 380dp，导致左右不等宽且 Hero 不横跨整页。
- **重做日程页**：
  - Expanded 横屏：Hero 卡移到两栏上方横跨整页；下方 `Row` 左右两栏改为等宽 `weight(1f)`，分别承载课程日程与学期待办。
  - Hero 卡按 macOS/CachyOS 04 重排：状态行、22sp 标题、地点/教师/节次图标行；右侧“开课时间：HH:mm”+ 白色“查看详情”胶囊（替换原“专注”按钮；专注仍可从课程详情进入）。
  - 课程/日程行：白色卡片 + 时间列（全天或起止时间）+ 4dp 色条；日程显示绿色“日程”标签，非本周/停课显示对应标签；副信息合并为 `@地点  教师  第X-Y节`，右侧箭头；去掉原先蓝色节次胶囊。
  - 学期待办行：标题 + 关联课程/优先级标签（重要且紧急/日常重要/普通备忘）+ 日历图标到期时间 + 重复标记；备注独占一行；右侧改为时钟 + 目标分钟胶囊（点击开始专注），保留删除按钮；卡片标题由“今日待办”改为“学期待办”。
  - 已用设备上临时示例日程/待办截图验证完整布局；`docs/showcase/android-2026-12-20/04_agenda_landscape_light.png` 更新。
- **测试/产物**：app 110 + adapter 2 项全部通过；`dist/ClassFlow-Android-1.2.0-build43-preview.apk`（14,336,171 字节，SHA-256 `78f3418c11806047785978e5955809d5d44d2ce6b9312ee6fffc6ebaf5a2d220`）及 `.sha256`；versionCode 43；保留 build 30–42 中间包。
- **限制**：日程页深色模式、竖屏布局、Hero/任务在真实多课程数据下的极端文字长度仍未真机逐项验证；其余 48 屏缺口见 parity 文档。


### 2026-12-20 Android 全页视觉精修（build 44 本地预览）

- 用户反馈“没有一个界面像 macOS”，本轮按页并行精修（子任务）：
  - **主题/背景/导航**：默认浅色背景改 `#CBDFFB → #DDEBFC → #D5F3F0`，深色默认深蓝青；悬浮胶囊圆角 26、半透明底、选中系统蓝底白字；NavigationBar/Rail 配色统一；浅色 card 纯白、深色 windowBg #1C1C1E。
  - **主课表/日视图**：头部周/日分段灰底白选中、日表头 14sp 星期/11sp 日期、今日徽章、节次轴 13sp/9.5sp、今列淡蓝背景高亮、网格圆角辅助线；CourseCard 改为左上对齐（尊重居中开关）、圆角 ≥8dp、颜色纵向渐变+顶部高光、按高度分级隐藏次要信息。
  - **日程页**：半透明白卡片/细描边去灰感、Hero 渐变/等高/查看详情胶囊、左右等宽两栏 18dp 间距、课程/日程行与学期待办行精修（中性色分钟胶囊、优先级/到期标签）。
  - **学习页**：顶部子标签、专注卡半透明 18dp、模式/阶段/目标胶囊、220dp 蓝色计时环、时长胶囊、主/结算/重置按钮、任务行/最近专注记录（CachyOS 50 风格）、统计指标/蓝色热力图/趋势/环形分布全部精修。
  - **设置页**：侧栏 #FCFCFC、内联主题分段、统一白卡细描边、完成胶囊；Calendar 页三段式、Notifications 页权限卡/提醒卡、About 图标+信息卡+按钮、Sync/AI 统一卡片与输入框样式。
  - **课程/导入弹窗**：CourseAdd/CourseEdit 头部/信息卡/课程安排卡/周次范围与矩阵；CourseDetailBottomSheet 信息行/蓝色渐变专注按钮/底部胶囊；ImportPreviewDialog 头部/数据概览/策略卡/确认按钮。
  - **作息/外观/快捷操作**：Profile 列表与编辑弹窗字号/按钮/输入框精修；Appearance 预设卡/灰底/分段控件/滑块/开关；ThreeDotsMenuDialog 改圆角 Popover 3×2 宫格 + 56dp 圆形图标 + 按压反馈。
- **真机验收**：Y900 横屏截图更新 01/04/05/08 及新增 26 快捷功能；实际打开设置通用页与快捷功能 Popover 无崩溃。曾修复 StudyScreen `BorderStroke.color` 编译错误与 CourseCard `BoxWithConstraints.maxHeight` 接收者错误。
- **测试/产物**：app **110** + adapter **2** 全部通过；最终包 `dist/ClassFlow-Android-1.2.0-build44-preview.apk`（14,352,555 字节，SHA-256 `9b51981088728f9bb6cf7913df6629fb02f33151e3a409b864d7236fe22b4a19`）；保留 build 30–43 中间包；versionCode 44。
- **仍未 1:1**：课程编辑作用域（31）、小组件 ExtraLarge/Smart 模式（46–48）、平台专有 HUD（16–19）、作息方案 BYOC 同步；深色多屏/竖屏/分屏/大字体/IME 真机验收仍 `[UNVERIFIED]`。

### 2026-12-20 Android 课程调课作用域、作息方案快照同步与小组件显示模式（build 45–46 本地预览）

- **课程编辑作用域（31）**：
  - 新增纯 Kotlin `data/local/ScheduleMutationCoordinator.kt`，对齐 macOS `ScheduleMutationCoordinator.swift`：`THIS_ONLY` 生成 `RESCHEDULE` / 仅教室变化 `ROOM_CHANGE` 例外并按星期差平移 `targetDate`；`THIS_AND_FUTURE` 按活跃周截断原 schedule 并追加新 UUID 后继（保留教师/自定义时间）；`ALL` 原位更新并保留周次模式与自定义时间。
  - `CourseEditDialog` 新增 `occurrence` / `initialMode` / `onApplyMutation`：模式分段“全课程与所有时段 / 仅临时调课本次”，单次模式卡片含生效范围单选（仅修改本次 / 本次及后续周次 / 整学期全部）、调整星期、起止节次、调整后教室；旧全课程编辑保持原表单。
  - `CourseDetailBottomSheet`“临时调课”改为打开同一编辑对话框的单次模式，移除旧的仅改教室弹窗；`MainActivity` 课程“编辑”传 occurrence 并默认全课程、临时调课默认单次，接 `vm.updateCourse` + `vm.exceptions/saveExceptions` 并 Toast 反馈。
  - 真机验证周二“计算机网络”第 16 周调到周三 1–2 节：原周二课时显示“已停”+删除线，周三出现“调课”胶囊；新增卡片状态胶囊与 Agenda“调课”标签对齐 macOS。`ScheduleMutationCoordinatorTest` 覆盖 THIS_ONLY / ROOM_CHANGE / THIS_AND_FUTURE / ALL / 日期平移 / 例外投影。
- **作息方案接入 BYOC 快照（37 延伸）**：
  - `FullSyncManager` 在 S3/WebDAV 上传、合并后重写快照、`buildSnapshotObject` 与强制拉取中读写 `timetableProfiles`；`mergePeerSnapshot` 清理 `timetableProfile` 墓碑、按 id 合并（本地同 id 优先），`FullSyncBundle` 兼容携带该字段；`FullSyncTest` 新增 5 项覆盖合并/本地优先/墓碑/畸形容错/往返。
- **小组件显示模式（43/46–48）**：
  - `AppSettings.widgetWeekDisplayMode` + `SettingsManager` 持久化（归一化仅接受 `smart`/`coursesOnly`/`focusedGrid`）。
  - 新增纯逻辑 `widgets/WidgetDisplayMode.kt`：模式过滤（`coursesOnly` 去日程；`focusedGrid` 聚焦活跃时段并裁窗）、`focusedWindow`（活跃区间上下留白 30 分钟、最短 8h/最长 15h、钳制 07:00–23:00）、`todayItems` 精确日期优先与无日期回退。
  - `WeekTimetableGlanceWidget`：`smart` 在可用宽度 ≥320dp 时渲染左栏今日列表（日期/第N周胶囊/今日 N 项/最多 4 条+剩余提示）与右栏七日网格，窄宽回退单栏周网格；`coursesOnly` 仅课程网格；`focusedGrid` 使用窗口裁剪时间轴并显示“聚焦时段 HH:MM-HH:MM”；`WidgetWeekLayout.build` 增加可选 `minuteWindow` 保持旧行为。
  - `WidgetsInfoDialog` 新增“周课表小组件显示设置”三选一卡片，保存设置并立即 `triggerWidgetUpdate`；`WidgetDisplayModeTest` 与 `WidgetWeekLayoutTest` 窗口裁剪用例覆盖。
- **真机验收与截图**：Y900 11 横屏（Android 17 / SDK 37 / ZUXOS 2.5.11.118）安装 build 45/46，验证调课作用域与投影结果、小组件显示模式切换/回显、深色课表/日程/学习/统计/设置真机截图；`docs/showcase/android-2026-12-20/` 更新 03 并新增 27–34。
- **测试/产物**：app **137** + adapter **2** 项全绿（`build 45` 首次提交后补卡片状态胶囊，`build 46` 为最终包）；`dist/ClassFlow-Android-1.2.0-build46-preview.apk`（14,401,707 字节，SHA-256 `b7e345fec8d65c77f7c6912fabe816b5ce9daeda3c6a0cef699f296d807746bf`）及 `.sha256`；保留 build 45（`9eb21ea845263df49135cc9d8fab2540c68a309fe4ebf46cb2c1e3224e785c54`）与 build 30–44 中间包；`dist/SHA256SUMS.txt` 已追加排序；versionCode 46 / versionName 1.2.0 / minSdk 26 / targetSdk 35。
- **限制 / `[UNVERIFIED]`**：小组件未在 Y900 真实桌面宿主添加并截图（Smart 双栏宽度/宿主表现、深浅色、模式对比仅 JVM 测试与设置页验证）；竖屏 NavigationRail、分屏/自由窗口、系统大字体、IME 键盘、BYOC 云同步实际连通与 ChatGPT 隧道后台仍未真机验收；`18/19` 悬浮专注胶囊及 `10/11/16/17` 平台专有 HUD 仍按 Android 通知/组件方向评估，未伪造悬浮窗。未 commit/push/发布。

### 2026-12-20 Android 对照 48 张 macOS 参考图全量视觉重做（build 47–49 本地预览）

用户明确指出此前仍是“自己改的”而非一比一复刻（特别点名偏好设置，并指出还有很多页面）。本轮先并行审计 48 张 macOS 参考图 + CachyOS 对照 + Android 源码，再按页分六个子任务重做；保留业务层与数据兼容。

- **偏好设置（20–26）**：
  - 去掉左侧分类栏/全屏页/compactDetail，改为 macOS 风格居中 530dp 偏好设置窗口（Dialog + 30% scrim，圆角 14，浅 `#ECECEC`/深 `#323232`，卡片 `#FCFCFC`/`#212121`，0.6dp hairline，16dp 缩进分隔线）；顶部“偏好设置”16sp + 蓝色完成胶囊 + 横向胶囊标签 6 类（通用 / AI / ChatGPT / 日历 / 通知 / 云同步 / 关于；选中黑底白字 / 深色白底深字）。
  - 通用：外观与显示（主题 200×26 分段、显示周末、显示学习/专注模块）、快速定制（课表外观与壁纸、作息时间表两行；备份引导移出顶部标签，顶部导入/导出菜单仍保留全部功能）、数据管理（专注记录 + 紧凑清空历史）。
  - AI / ChatGPT：表单卡片“ChatGPT 聊天接管”（Tunnel ID/运行密钥左右输入、保存连接配置/密钥状态、状态行+连接按钮、折叠高级选项）；新增 `ChatGPTConnection.hasSavedKey/clearKey`；保留独立 Tunnel 业务。
  - 日历：授权四态、可编辑目标日历名、提醒菜单（补 10 分钟）、备注包含教师与节次开关并接入 `AndroidCalendarSyncService.syncOccurrences(includeNotes)`；上次同步/已同步日程，紧凑左对齐操作按钮；原“日程维护”并入页底“历史取消记录维护”。
  - 通知：`ReminderScheduler.ensureChannel` 暴露；系统权限卡显示真实渠道 importance/提示音状态；精确提醒独立分区；课程提醒开关 + 提前时间菜单（5/10/15/30/60 分钟，保留 20 分钟兼容）；不伪造悬浮窗。
  - 云同步：内联 Form（驱动菜单、WebDAV/S3 紧凑输入自动保存、连接测试、自动同步开关+周期菜单、多端同步状态/覆盖本地/立即双向同步）；保留全部 S3/WebDAV 与强制拉取逻辑。
  - 关于：72dp 图标+阴影、真实 `v1.2.0 (Build N)` 等宽胶囊、13sp 元数据卡、紧凑按钮与 2 秒复制状态。
- **主课表/全局壳（01–03）**：
  - 壁纸预设对齐 macOS 色值（default/aurora/lavender/midnight 等）。
  - 底部悬浮胶囊：40dp 高、20dp 圆角、半透明毛玻璃、选中浅蓝 accent 0.14 底 + accent 13sp Bold + 16×2.5dp 下划线；移除右侧齿轮（设置走快捷菜单）。
  - 网格几何：10dp 边距、44dp 轴宽、4dp 列/行距；当前时间线（7dp 圆点 + 1.5dp 线）；今日列 0.045 accent + white 0.04 空槽 + 0.8dp 描边；全天行样式；重叠课程改为并排 lane（间距 2dp，保留点击详情/OverlapPicker）；课程卡去掉强制边框/整卡渐变/桌面字号抬升，恢复 6dp 圆角与顶部高光；日历事件淡色卡 + 左侧色条；冲突橙色 `!` 与已停/调课胶囊。
  - 顶栏：20sp 标题 + Monospace 11.5sp 日期范围（en dash）+ 88×28 周/日分段 + 非本周/今天 tinted pill + 紧凑图标；周次弹层改 360dp、仅渲染 1..totalWeeks、选中 accent 蓝、78×54 学期卡片两行、移除新建卡。
  - 学期管理/编辑/新建（39/40）：600×440 列表行样式（淡蓝新建/实心完成、N 门课程、上课时间/编辑/删除小按钮）；编辑改 440×270 表单弹窗（主色保存，不再红色 AlertDialog）；新建 440×340 表单，默认高校标准作息 (08:30 开始)。
- **日程与学习（04–09）**：
  - 日程顶栏 14sp 日期、24dp 周切换箭头 + 周 pill、回到今日 pill、352dp 七日条、紧凑新建胶囊；内容 24dp 边距；Hero 18dp 圆角/彩色阴影/Monospace 时间与节次/白胶囊按钮；卡片 16dp/18dp 内边距/0.6 hairline；课程/待办行圆角与字号、Capsule 标签、长按删除菜单（去掉常驻 X）；深色绿色 #30D158。
  - 学习页改单列全宽（专注卡→待办卡→最近记录）；顶部 220×28 左对齐分段；Focus 卡单行顶栏（模式/目标 pill/悬浮计时/阶段徽章）+ 真实 NotificationCompat 常驻专注通知；主按钮渐变；待办行 11dp 圆角与开始/继续/计时中胶囊。
  - 统计页：4 指标卡（无任务显示 `—`/`暂无待办任务`）、热力图默认提示文案/固定 28dp 详情条、趋势与环形等宽并排（窄屏堆叠）；趋势用真实每日 focus session 次数；环形按 7天/30天/按年/全部过滤并移除假演示数据。
- **弹层与小组件（12–15、27–48）**：
  - 课程详情宽屏改居中 430dp 贴卡 Dialog（停课/冲突橙色横幅、专注条件、恢复本次上课图标、紧凑动作栏）；日程态无重复备注副标题。
  - 快捷六宫格 312dp、46dp 图标圆、月亮/太阳文案按实际深浅色切换、Widgets 图标。
  - 课程添加/编辑：统一表单表头；520~560dp 宽；课程 8 色色点+外环；课程/教师/教室建议下拉；时段卡去内分割线/胶囊徽标/24dp 删除/带时间节次 Picker；编辑模式分段居中并修正“全课程与所有时段”截断（264dp）。
  - 日程/待办新建：480~520dp、中间 140dp 矩形模式分段、圆角 14 卡片、去 OutlinedTextField、无边框输入/Picker、yyyy/MM/dd、移除多余结束日期；6 档时长预设与自定义输入。
  - 学习页新建专注待办（34）：480×560，无框名称卡、整行课程 Picker、220×28 矩形优先级分段、16dp 复选框、整行重复 Picker、时长步进 + 6 预设、备注白卡。
  - 课表外观（35）：恢复默认 + 完成表头、mac 浅色渐变 7 个皮肤 + 蓝勾、三组重排、补表头颜色、单行滑杆；作息方案（36/37）：480 级弹窗、无选中蓝边、无框名称/时间输入、红色实心减号。
  - 上课时间（38）：三栏表头、模板 08:30/08:00、行内等宽输入、页脚仅说明；事项管理（27–29）：620dp、26dp 分段 Tab、35dp 搜索、5×50 色条、28dp 中性灰编辑/红删除圆钮、日程纯时钟范围、待办番茄折算。
  - 粘贴 JSON（42）重做为 480×420 圆角 Dialog；导入预览（41）改为紧凑表头/6 行概览/合并单选卡（业务仅支持合并，未伪造覆盖）；小组件设置（43）改为分段即时预览、显示模式+时间轴范围（新增 `widgetWeekTimeRangeMode` auto/fullDay）、数据状态/立即刷新；Glance 2×2/4×2/周课表按 mac 结构重写（2×2 状态胶囊/地点教师胶囊/底部节次时间，4×2 大日期+右列表，周课表统一头部/今日列/标题+地点/Smart 双栏与时间窗口），受 Glance 限制不伪造模糊/边框/阴影。
- **真机验证**：Y900 11 横屏安装 build 47→48→49，验证主课表/日视图/日程/学习/统计浅深色、偏好设置全部 7 页、编辑课程（全课程/单次调课，修正分段截断）、课程详情、快捷菜单、事项管理、添加课程、新建日程、新建专注待办、课表外观、作息方案与编辑、上课时间、学期管理与新建、小组件设置、粘贴 JSON、深色设置窗口，`docs/showcase/android-2026-12-20/` 全部重拍（34 张，移除旧构建 06/09/29）。测试后主题恢复“跟随系统”。
- **测试/产物**：app **139** + adapter **2** 项全绿；`dist/ClassFlow-Android-1.2.0-build49-preview.apk`（14,500,011 字节，SHA-256 `d058d2ce84c524fbc6fca86580d7921347de6c697a9a1ca28006555bbdcd7e9c`）及 `.sha256`；保留 build 47（`ebf112c8075cb09f0b9a89801d4a784407b73ad3f9a36c82719f2f94a6b1047b`，14,483,627 字节）与 build 48（`4b79a4259da8400e73efe474353f8afc6afbec7d6e319f03e7f672e33de0779a`，14,500,011 字节）以及更早 build 30–46；`dist/SHA256SUMS.txt` 已追加排序；versionCode 49 / versionName 1.2.0 / minSdk 26 / targetSdk 35。
- **限制 / `[UNVERIFIED]`**：桌面小组件真实宿主（44–48 浅深色/三模式/时间范围）未截图；导入预览重做未重新执行 SAF 真机流程；事项管理日程/待办 Tab、新建待办、课程详情日程态未单独截图；日历实际写入、BYOC 云同步实连、ChatGPT 隧道后台、竖屏/分屏/大字体/IME 仍未真机验收；`10/11/16–19` 平台专有 HUD/聚焦胶囊继续按 Android 通知替代或标 `➖`，不伪造悬浮窗。未 commit/push/发布。

### 2026-12-20 Android 对照 48 图二次精修（build 50 本地预览）

用户反馈 build 49 仍“不大行”，要求继续一一对照精修。本轮逐张放大对比 macOS 参考图与真机截图后修正：

- **主界面/背景**：`WallpaperBackground` 移除对极光预设的 6%/25% 压暗遮罩，默认 `wallpaperPreset` 改为 `aurora` 并在 `SettingsManager` 迁移旧 `default`（通过 `wallpaperPresetVersion` 一次性映射，避免破坏之后用户主动选择“默认蓝灰”）；主课表与日程背景恢复参考图同款 `#C5D7F2→#D5E6F5→#BFEAE2`。
- **日程页**：七日条日期第二行因 `Text` 继承 Material 24sp lineHeight 被裁切，显式设置 10.5/11sp 与 8/9sp lineHeight 后日期正常显示；待办行标题与课程/优先级/到期/重复标签改为同一行（标题可省略），与 macOS 04 一致。
- **偏好设置 Form 页（AI/日历/通知/云同步）**：新增 `LocalSettingsFormMode` 与 `SettingsCard` 表单样式，内容区 `#F6F6F6`、卡片 `#F2F2F2` + 0.6dp 黑色 9% 细边（深色对应 `#2A2A2A`/`#262626`）；`SettingsInputRow`/`SettingsCompactTextField` 增加 `framed` 参数，云同步/目标日历名改无框右对齐 12sp 输入并调宽避免标签截断；同步页默认驱动改 WebDAV（新安装/无保存配置时与参考图 25 一致）。
  - 日历页：目标日历无框行、空“上次同步”行隐藏、同步/清空按钮无权限时禁用置灰（对齐参考图禁用态）。
  - AI 页：新增真实“打开 ClassFlow 时自动启用”开关（`ChatGPTConnection.isAutoStartEnabled/setAutoStartEnabled` 存于 EncryptedSharedPreferences，MainActivity 启动时校验配置后启动 ChatGPTService）；未配置时“连接 ChatGPT”按钮禁用；按钮改 secondary 风格贴合参考图。
  - 通知页：分区顺序调整为 系统权限 → 提醒方式与提示音 → 课程提醒 → 精确提醒（闹钟）。
  - 设置按钮：Primary 禁用态改为 material 灰（不再半透明蓝），更接近 macOS 禁用按钮。
- **编辑弹窗**：课程/日程弹窗 Picker 改白底 0.6dp 描边 + `UnfoldMore` 上下双箭头；`ScheduleAddDialog` 的日期/时间/重复/提醒控件统一白底描边；课程编辑模式分段宽度 240/264dp 修复标签截断（build 49 后期补丁）。
- **真机验证**：Y900 11 横屏安装 build 50，验证极光主界面/日程（日期条、待办同行）/深色套图、偏好设置 7 页（表单浅灰卡片、AI 自动启用开关与禁用连接按钮、日历禁用态、通知顺序、云同步 WebDAV 无框输入）、课程详情、课程编辑/临时调课、添加课程/日程、事项管理、课表外观（极光选中）、上课时间、新建专注待办、小组件设置、快捷菜单；`docs/showcase/android-2026-12-20/` 更新为 build 50 截图（20–23 等未变化弹窗沿用同轮 build 49 截图）。
- **测试/产物**：app **139** + adapter **2** 项全绿；`dist/ClassFlow-Android-1.2.0-build50-preview.apk`（14,500,011 字节，SHA-256 `a4b2e33781eaf24bcdf60bd1c400a888801a1d713c3fc2fbbf3a9dc8ada0a9fe`）及 `.sha256`；保留 build 47（`ebf112c8075cb09f0b9a89801d4a784407b73ad3f9a36c82719f2f94a6b1047b`）、48（`4b79a4259da8400e73efe474353f8afc6afbec7d6e319f03e7f672e33de0779a`）、49（`d058d2ce84c524fbc6fca86580d7921347de6c697a9a1ca28006555bbdcd7e9c`）及更早产物；`dist/SHA256SUMS.txt` 追加排序；versionCode 50 / versionName 1.2.0。
- **限制 / `[UNVERIFIED]`**：桌面小组件真实宿主、导入预览重做后的 SAF 截图、事项管理日程/待办 Tab 单独截图、课程详情日程态、竖屏/分屏/大字体/IME、日历实际写入、BYOC 实连、ChatGPT 隧道后台仍未真机验收；macOS 平台特有 HUD/菜单栏/悬浮专注胶囊不伪造（Android 以真实常驻通知替代），保持 `➖`。未 commit/push/发布。

### 2026-12-20 Android 对照 48 图第三轮精修（build 51–52 本地预览）

用户再次反馈“还是不大行、一一对照精修、不要改一半”。本轮放大逐张对比后定位并修复了结构性偏差：

- **全局排版根因**：`ClassFlowTheme` 中 Material3 `MaterialTheme` 提供 `bodyLarge`（lineHeight 24sp），所有只设置 `fontSize` 的自写 `Text` 都继承了 24sp 行高，导致按钮/标签/行高/卡片/弹窗普遍比 SwiftUI 参考“胖一圈”，也是日程日期条第二行被裁切的根因。在主题根通过 `CompositionLocalProvider(LocalTextStyle provides LocalTextStyle.current.copy(lineHeight = TextUnit.Unspecified))` 改用自然行高；全站页面与弹窗密度立刻贴齐 macOS 参考，按钮/标签/卡片/输入行恢复紧凑比例。
- **偏好设置窗口与弹窗尺寸严格对齐参考图**（参考 PNG 为 2x 点尺寸）：
  - 偏好设置固定 530×530（此前表单页动态撑到 760 高）；压缩 Form 行高（状态/值/菜单/输入 40、开关行 36–42、区块间距 14→8）确保通用/通知等页在一屏 530×530 内完整显示参考图所示内容。
  - 课程添加/编辑 500×600；日程/待办 480×580；节次时间 520×480；作息方案列表 480×560、编辑 480×600；事项管理 560×600；小组件设置 640×640；导入预览 480×480（max）；粘贴 JSON 480×420；外观 520×680；学习页新建专注待办 480×560。修复 `widthIn(max).fillMaxWidth(0.94f)` 顺序导致实际宽度缩水 6% 的问题（目标宽度按 0.94 反推，如 500→532 得到 500）。
  - 弹窗容器圆角统一 20/18/16→14；课程编辑模式分段 220dp；课程添加卡片/周矩阵/时段卡紧密化后可在 500×600 内像参考图一样同屏看到周次快捷按钮与 1–10 周矩阵；CourseEditorLabel 回归正常字重。
- **通知页（24）补全**：在 530×530 内完整显示“系统权限”与“提醒方式与提示音”两张卡片共 5 行：通知横幅提醒、高优先级时效性通知、状态栏实时倒计时、专注时显示常驻通知、提示音（系统默认提示音 + 试听）。全部接入真实 Android 机制：
  - `ReminderScheduler` 渠道升级为 `classflow_reminders_v2`（IMPORTANCE_HIGH，删除旧渠道），弹窗样式显示“提醒（持续显示）”；
  - 横幅提醒/高优先级时效开关写入 `classflow_reminder_state` 的 `heads_up`/`time_sensitive`，`deliver()` 对应设置 NotificationCompat priority/category/visibility；
  - `状态栏实时倒计时` 写入 `countdown`，`rebuild()` 计算下一节课并以 `setUsesChronometer(true)+setChronometerCountDown(true)` 发布低优先级常驻通知（无课/关闭/无权限自动取消）；
  - `专注时显示常驻通知` 写入 `focus_notification`（默认 false，与参考图开关一致），`StudyScreen` 启动时读取并在切换“悬浮计时”时回写；
  - 提示音“试听”通过 `RingtoneManager` 播放系统默认通知音。
- **主界面细节**：空槽底色在浅色降为 white 2%、深色 1.5%，消除深色网格明显方块；课程卡/日程/学习/统计受益于自然行高与之前极光背景（`#C5D7F2→#D5E6F5→#BFEAE2`）；日程页、Study/Stats 截图确认紧凑度与参考一致。
- **真机验证**：Y900 11 横屏安装 build 52，重新截取主课表浅/深色、日视图、日程浅/深色、学习专注浅/深色、统计浅/深色、偏好设置 7 页浅色+通用深色、课程详情、编辑课程全课程/单次调课、添加课程、新建日程、新建专注待办、事项管理、课表外观、节次时间、作息方案与编辑、学期管理/新建、小组件设置、快捷菜单；测试后主题恢复“跟随系统”；通过 `adb pm grant` 授予测试实例通知权限以核对已允许态。
- **测试/产物**：app **139** + adapter **2** 项全绿；`dist/ClassFlow-Android-1.2.0-build52-preview.apk`（14,500,011 字节，SHA-256 `002aeac2cd0a04d6e44b370c35b68237c38ed223ce6f769d8ceeb90edd5bc14c`）及 `.sha256`；保留 build 47–51 及更早产物；`dist/SHA256SUMS.txt` 已追加排序；versionCode 52 / versionName 1.2.0。
- **限制 / `[UNVERIFIED]`**：桌面小组件真实宿主（44–48）、导入预览（41）重做后 SAF 截图、事项管理日程/待办 Tab 与课程详情日程态单独截图、竖屏/分屏/大字体/IME、系统日历实际写入、BYOC 实连、ChatGPT 隧道后台仍未真机验收；macOS 专有 HUD/菜单栏继续不伪造（Android 常驻通知/状态栏倒计时替代），标 `➖`。未 commit/push/发布。

### 2026-12-20 Android 第四轮对比精修（build 53 本地预览）

用户继续反馈“还是不大行”。本轮把各弹窗按同比例与 macOS 参考图并排比较后细修：

- **课程详情（12）**：宽屏卡片从 400dp 收到参考比例 360dp；标题 17→16sp、副标题 12sp、信息行间距 8dp、标签 12sp/值 12.5sp/图标 14dp；焦点按钮 48→36dp、图标 13dp/文字 13sp/番茄钟 10sp；底部动作按钮与删除键 44→36dp、文字 12sp/图标 13–16dp。
- **课程编辑/添加（31/30）**：模式分段改回与参考图一致的全宽 28dp（上下 padding 6dp），标签 Medium；考试字段（教室/教师）背景由灰色改白底融入卡片；编辑页 body padding/间距收紧到 12dp/12dp，列表可与参考图一样露出周次快捷按钮与矩阵；基础标签恢复 Medium。
- **作息方案（36/37）**：列表卡片上下 padding 16→11dp、文字间距 4→2dp；编辑页节次时间输入由灰色底改白底（与参考图一致无可见盒子），“每节课上课时长”选择器改为占满剩余整行的带边框 Picker（值左对齐、箭头右侧）。
- **小组件设置（43）**：移除预览下的多余“规格：…”说明；预览背景渐变改为参考图蓝/紫/橙（`0x2E3B82F6 / 0x26AF52DE / 0x1AFF9500`）；内容收紧后“小组件数据状态”卡完整显示。
- **快捷六宫格（15）**：卡片最大宽 312→300dp、水平 padding 22、列间距 24、图标圆 46→44、图标 19→18、文字 11.5→11sp。
- **弹窗圆角**：课程/日程/外观/方案/导入/粘贴/事项管理/小组件等容器统一 20/18/16→14dp。
- **真机验证**：Y900 11 横屏安装 build 53，重拍课程详情、编辑课程（全课程/单次调课）、添加课程、作息方案列表与编辑、小组件设置、快捷六宫格、关于（Build 53）；其余主界面与设置沿用 build 51–52 同代码截图（已复跑构建/测试）。主题恢复“跟随系统”。
- **测试/产物**：app **139** + adapter **2** 全绿；`dist/ClassFlow-Android-1.2.0-build53-preview.apk`（14,500,011 字节，SHA-256 `30564bd0e615ee0438afae742731b00e92dc67a0aeec1ea05183983bb2cbf47e`）及 `.sha256`；保留 build 47–52 及更早产物；`dist/SHA256SUMS.txt` 追加排序；versionCode 53 / versionName 1.2.0。
- **限制 / `[UNVERIFIED]`**：桌面小组件真实宿主（44–48）、导入预览（41）SAF 截图、事项管理日程/待办 Tab、课程详情日程态、竖屏/分屏/大字体/IME、日历实际写入、BYOC 实连、ChatGPT 隧道后台仍未真机验收；平台专有 HUD/菜单栏继续以 Android 通知替代并标 `➖`。未 commit/push/发布。

### 2026-12-20 Android 第五轮操作逻辑与窗口位置精修（build 54 本地预览）

用户要求继续逐屏精修，并对照 macOS 源码的操作逻辑与 popover 出现位置，同时考虑平板触控/返回键行为：

- **锚定非模态 Popover（新增 `ui/components/MacPopover.kt`）**：实现 `MacPopoverPositionProvider`（顶部左/右锚定、点击点附近锚定、状态栏/导航栏 inset 与屏幕边缘 clamp，左半屏向右展开/右半屏向左展开，垂直按点击点 30% 对齐）与 `rememberMacPopoverPosition`。
- **周次与学期弹层**：由居中 Dialog+暗幕改为锚定顶栏周标题下方的非模态 `Popup`（360dp 宽、14dp 圆角、无 scrim，点击外部/系统返回关闭）；滑块/周网格/课表卡内容保留。
- **快捷功能六宫格**：由居中 Dialog+暗幕改为锚定右上角 ⋯ 按钮下方的非模态 `Popup`（300dp 宽、无 scrim）；主题按钮改为按当前实际深浅直接切到 dark/light（不再 system 循环）。
- **课程/日程详情贴卡**：平板宽屏改为锚定点击卡片/日程行附近的非模态 `Popup`（360dp 宽、无 scrim、点击外部/返回关闭），`MainActivity` 用根布局 `PointerEventPass.Initial` 记录最近触点作为锚点；窄屏/手机仍保留 `ModalBottomSheet`；从浮层点“编辑”可正常打开居中编辑弹窗（已真机验证）。
- **上课时间设置**：行高 44→34dp、时间字段 28→26dp、删除按钮 34→28dp 并使用 Outlined.Delete，行改为圆角交替底色、添加按钮使用 Outlined.AddCircleOutline 中性色，页脚传入当前学期名；520×480 内同屏约 9–10 节（本机 13 节数据可滚动）。
- **真机验证**：Y900 11 横屏安装 build 54，实际点击验证周次弹层（锚定标题下方/无暗幕）、快捷六宫格（锚定右上角/无暗幕）、左半屏/右半屏课程卡片详情（分别向右/向左锚定）、日程列表行详情（向右锚定）、点击外部关闭、系统返回键仅关闭浮层不退出 App、从详情浮层点“编辑”正常打开编辑课程弹窗、上课时间设置新行高与页脚；主题为跟随系统浅色。
- **测试/产物**：app **139** + adapter **2** 全绿；`dist/ClassFlow-Android-1.2.0-build54-preview.apk`（14,516,395 字节，SHA-256 `6f6d4a84a2252b5a1043e9959c5005105a4de61bfcedfd035c2e9c2be8c237ff`）及 `.sha256`；保留 build 53 及更早产物；`dist/SHA256SUMS.txt` 追加排序；versionCode 54 / versionName 1.2.0。
- **限制 / `[UNVERIFIED]`**：桌面小组件真实宿主（44–48）、导入预览（41）SAF 截图、事项管理日程/待办 Tab、课程详情日程态单独截图、竖屏/分屏/大字体/IME、日历实际写入、BYOC 实连、ChatGPT 隧道后台仍未真机验收；平台专有 HUD/菜单栏继续以 Android 通知替代并标 `➖`。未 commit/push/发布。


### 2026-12-20 第六轮全屏对照精修（build 55–56 本地预览）

用户反馈“还是有很多不一样的地方”。本轮用三个并行审计（主窗口与弹层、偏好设置、编辑弹层与小组件）逐项比对 48 张 macOS 参考图与 Swift 源码，覆盖以下改动：

- **主窗口 / 课表**：顶栏非本周标题不再带“· 周X”，下拉箭头改图标；右上功能图标改 Outlined 细线（+ / 导入 / 导出 / 水平 MoreHoriz），导入菜单补“从 AISchedule / WakeUp JSON 导入...”并接入文件选择/paste 预填，导出文案对齐；空槽去除整表底色块；表头日期徽章/深色回退改为读取 `headerColorHex`；详情浮层通过 `LocalMacPopoverAnchor` 读取卡片/全天胶囊/日程行实测边界，按左半屏右展/右半屏左展锚定在卡片外侧；详情宽 348dp、色条 8×28、隐藏空教师、按钮 28–30dp 圆角 6/8、停课文案对齐。
- **日程**：顶栏周选择器改为“跳转至周次”230dp 锚定 Popover（36×32 格、当前周圆点、选中蓝底），移除居中 Dialog；Hero 使用对比色前景与课程专属节次、始终展示今日最近项、标题可换行；课程/日程行去掉事件备注并允许标题两行；待办行改为标题 + 第二行标签/备注，勾选圈单独切换完成、点击行打开编辑弹窗、长按菜单增加“编辑待办”、尾部仅在已专注时显示静态 `Nm` 胶囊；日期条日期 8.5sp；Hero/侧栏中文节次格式带空格。
- **学习 / 统计**：`FocusTimerState` 新增 `PAUSED`、短休息 5 分钟/长休息 15 分钟（每 4 个番茄）、休息倒计时与跳过休息，持久化 phase；专注卡按阶段显示准备就绪/专注中/已暂停/休息中与“开始专注/暂停专注/继续专注/开始休息/继续休息/暂停休息/跳过休息”，暂停或休息时隐藏时长预设；常驻通知识别暂停/休息；目标选择器从 AlertDialog 改为锚定 Popover（自由专注+未完成待办、TrackChanges 图标、无“完成”按钮）；圆环底轨/详情/预设/待办胶囊/标签/热力图提示条改用 `onSurface` 中性色；深色卡片改 `#1E1E20` 0.84/0.56；统计热力图提示改“悬停/点击…”与中性底、环形空态 minHeight 180 + PieChart 图标、日均四舍五入。新增暂停/长休息/跳过休息单测，app 测试 141 项。
- **偏好设置**：内容区垂直 padding 20、分组间距 10；通用页移除重复“显示周末”行、课表外观改画笔图标；Destructive 按钮改灰底灰边仅启用红字；状态图标改实心；AI 页移除卡片内分隔线、状态默认“App 管理的连接已停止”、密钥提示“密钥已保存到安全存储”、连接中禁用输入与保存/移除；日历页授权文案、默认日历名迁移为“ClassFlow 课程表”、清空确认与维护区上下按钮/文案对齐；云同步校验补齐密码/Region/SK、S3 Endpoint 自动推导 Region、覆盖确认文案与同步完成状态对齐；通知页未知弹窗样式、课前提醒关闭时隐藏提前时间、拒绝态按钮切换（准点二次提醒与可选提示音因后端未支持未伪造）；关于页按钮间距 12dp、移除复制 Toast。
- **事项管理 / 弹层**：事项管理空态 44dp 图标 + 主色添加按钮/无结果文案；课程行拆分等宽时段/•/@教室、隐藏空教师；日程行去双空格与 Outlined 图标；待办行去备注；课程/日程/待办删除全部走确认弹窗。课程/日程/作息/外观/导入弹窗 `dismissOnClickOutside=false`；课程新增/编辑占位文案、填充式教室/教师容器、展开态 padding 20/间距 12/行 vertical 8/控件 28–30dp 与周次矩阵（padding 8/格 28/6 间距/描边预设）对齐参考；保存校验要求时段且每周次非空；日程待办模式步进 ±15（5..480）、星期实心主色、周次计数等宽与终止计数 Stepper；作息列表默认“时间表 N”、时间输入浅灰底、删除文案/卡片间距对齐；外观 padding 20 卡片 #FAFAFA；导入预览策略卡中性底 + 主色描边、概览内边距 14/8、合并副文精简；粘贴 JSON 头部 20/14、正文 20、输入白底、移除占位；学期管理/新建固定 440/340 高、列表去白卡改交替底、新建补早八模板/周数 Stepper/表头 16sp/单行说明；小组件设置数据状态两行、舞台圆角 14、小号 164、Glance 字号与等宽时间对齐。
- **真机验证**：Y900 11 横屏安装 build 56，逐项截图验证：主课表浅/深色、日视图、课程详情锚定浮层、课程编辑/临时调课/添加课程（滚动查看矩阵）、日程浅/深色、日程周 Popover、待办编辑、新建日程、学习专注空闲/暂停/深色、新建待办、统计浅/深色、偏好设置 7 页浅色+通用深色、事项管理、课表外观、作息列表/编辑、学期管理/新建、小组件设置、粘贴 JSON、快捷六宫格、周次弹层；并实测点击外部/返回关闭浮层、快捷菜单“上课时间”进入设置时间表列表、主题按钮明暗直切、暂停/继续/结算计时。
- **测试/产物**：app **141** + adapter **2** 全绿；`dist/ClassFlow-Android-1.2.0-build56-preview.apk`（14,532,779 字节，SHA-256 `166e194e2d7c80f72b7351c1ec914205469bfc4e7ba02e2e920e3666f4d9680b`）及 `.sha256`；保留 build 55 及更早产物；`dist/SHA256SUMS.txt` 追加排序；versionCode 56 / versionName 1.2.0。
- **限制 / `[UNVERIFIED]`**：通知页日程与待办/每日早间摘要/测试与队列分区因 Android 后端尚未实现对应排期，未添加假开关；提示音仍为系统默认+试听；导入预览覆盖模式未实现；桌面小组件真实宿主、导入预览 SAF 截图、事项管理日程/待办 Tab 单独截图、竖屏/分屏/大字体/IME、系统日历写入、BYOC 实连、ChatGPT 隧道后台仍未真机验收；未 commit/push/发布。


### 2026-12-20 第七轮可点击入口与交互逻辑全量对齐（build 57 本地预览）

用户要求“任何可点击的地方都要对照 macOS 端的窗口出现位置、操作逻辑、UI 界面和功能”。本轮逐项核对所有可点击入口并修正：

- **主窗口 / 课表**：导入菜单 `.classflow` / `.ics` / JSON 直接拉起系统文件选择器（移除中间的 FileImportDialog 步骤；通过 ContentResolver 显示名 + MIME 识别类型）；导出仍直接系统保存；空槽点击/顶部 ＋ 的 SlotActionMenu 改为与 mac 一致 132dp/188dp 宽、12.5sp 文案、accent 线性图标与“添加课程.../添加日程 / 待办...”表头菜单；重叠课程卡片点击不再弹出 Android 自建“重叠安排选择”对话框，直接打开对应卡片详情 Popover（与 mac 并排 lane 点击一致）；周视图表头保持不可点击、日视图表头点击切日；课程颜色 `+` 与自定义色块改为锚定 220dp 无模态 Popover（HSB 色板/彩虹色相条/HEX/取消保存）而非居中 AlertDialog。
- **日程**：Hero 卡片详情 Popover 改为整宽锚点下方弹出（不再被推到屏幕侧边）；列表行详情继续 trailing 右侧锚定；事件详情不再显示节次范围（仅课程/节次模式）和空地点；日程页 Hero/课程行/待办行点击与长按菜单（编辑/开始专注/完成/删除）保持与 mac 对应；待办行标题+标签两行、勾选圈独立完成、行点击编辑。
- **学习**：任务行点击打开编辑待办（ScheduleAddDialog 待办模式）；任务右侧专注按钮与 mac 一致——当前任务专注中点击暂停/继续，其他任务在已有会话时只切换当前任务而不重置计时，无会话时开启新专注并切换；“开始/继续/计时中”标签与阶段徽章（休息未运行显示“已暂停”、主按钮“继续休息”）对齐；专注中禁用模式切换与目标选择器并降透明度；删除待办、清空专注历史改为确认对话框（mac 文案）；设置中清空历史不再弹 Toast。
- **偏好设置**：偏好设置窗口点击外部不再关闭（与 mac 独立窗口一致，仅完成/返回关闭）；通用页“课表外观与壁纸/作息时间表”点击先关闭偏好设置再打开对应弹窗（不再叠在设置后面），关闭后回主界面；独立分区的快捷入口/开关/菜单/输入保持；关于 GitHub/复制版本按钮保持。
- **事项管理**：顶部添加按钮按当前 Tab 打开对应创建流程（课程→添加课程；日程→ScheduleAddDialog 日程模式；待办→ScheduleAddDialog 待办模式，新增 `initialMode` 参数）；待办勾选圈接回完成切换；课程/日程/待办删除统一为 macOS 单一确认文案（课程“确定要删除这门课程吗？”/按钮“删除 课程名”；日程单次或重复统一移除整列并提示去卡片删除单次；待办“确定要删除此待办吗？”）。
- **弹窗与选择器**：外观“表头颜色”由居中 AlertDialog 改为在弹窗内锚定到色块的无模态 HSB 颜色 Popover（修复 Popover 需在 Dialog 内容内组合才能正确挂到对话框窗口）；作息方案“新建”不再立即保存空白方案，而是打开编辑弹窗，保存后才写入（取消不增项）；所有表单/管理/小组件/导入/粘贴/节次弹窗禁用外部点击关闭（仅取消/完成/Esc/返回），Popover 类（周次/快捷菜单/详情/颜色/周选择/目标）保持点击外部与返回关闭。
- **真机验证**：Y900 11 横屏安装 build 57，验证：空槽 Popover 位置与样式、重叠逻辑直接详情（代码）、顶部 ＋ 菜单文案、导入项直开系统文件选择器、课程颜色与表头颜色锚定 Popover、事件详情时间行、设置快捷链接关闭设置并打开外观/作息、作息新建取消不增项、事项管理三 Tab 添加正确模式与课程删除确认、学习任务行点击编辑/删除确认/开始-暂停-继续-重置、休息/暂停文案、偏好设置外部点击不关闭。
- **测试/产物**：app **141** + adapter **2** 全绿；`dist/ClassFlow-Android-1.2.0-build57-preview.apk`（14,532,779 字节，SHA-256 `3883797654c4f2c986c42f73e7fccd3ea5627abdcec4283f90a747ff254d441b`）及 `.sha256`；保留 build 56 及更早产物；`dist/SHA256SUMS.txt` 追加排序；versionCode 57 / versionName 1.2.0。
- **仍存平台/后端差异**：通知页“日程与待办/每日早间摘要/测试与队列”后端未实现对应排期，未添加假开关；通知提示音固定系统默认+试听；ChatGPT 高级选项沿用 Android 原生隧道说明（不使用 macOS 外部 tunnel-client 二进制）；导入预览仍仅合并策略；桌面小组件仅完成代码/预览层，未在真实宿主截图；竖屏/分屏/大字体/IME/系统日历写入/BYOC 实连/隧道后台仍 `[UNVERIFIED]`；未 commit/push/发布。


### 2026-12-20 第八轮毛玻璃材质与悬浮计时适配（build 58 本地预览）

用户要求继续精修“毛玻璃设计”，并质疑平板端学习页“悬浮计时”按钮的用途，要求对照 macOS 截图和代码处理：

- **macOS 核对**：mac `ClassFlowDesignSystem.swift` 中 `.classFlowPill(.material)` 使用 `.ultraThinMaterial` + 0.6pt hairline；`classFlowCard` 为 `controlBackgroundColor.opacity(0.84)` + hairline；Form/Sheet header 用 `.bar`；今日日程七日条背景 `.ultraThinMaterial`；底部导航胶囊为半透明毛玻璃；`StudyFocusView.swift` 的“悬浮计时”按钮对应 `AppState.setFloatingFocusPillVisible` / `enableFloatingFocusPill`，控制的是 **macOS 桌面迷你悬浮专注胶囊（FocusFloatingHUDController）**，是桌面 HUD 能力，Android 平板没有对应桌面悬浮窗（且 AGENTS 禁止用悬浮窗伪造平台能力）。
- **毛玻璃实现（公开 Android API，优雅降级）**：新增 `ui/components/FrostedGlass.kt`：
  - `GlassBackdropBlur` 在 Android 12+ 且 `WindowManager.isCrossWindowBlurEnabled` 时对 Dialog 窗口使用 `FLAG_BLUR_BEHIND` + `setBlurBehindRadius` + `Window.setBackgroundBlurRadius`，给模态弹窗背后的主界面真实高斯模糊；不可用设备静默回退到原半透明/纯色。已覆盖设置、课程添加/编辑、日程/待办、节次、事项管理、小组件设置、作息方案列表/编辑、课表外观、导入预览、粘贴 JSON、学期管理/新建/编辑/删除等 Dialog（Popover 不启用窗口级模糊，避免系统把整个背景模糊）。
  - `frostPopoverColor / frostPopoverBorder / glassPillBrush / glassSheenBrush`：周次弹层、快捷六宫格、课程/日程详情 Popover、日程周选择 Popover、学习目标 Popover、课程/表头颜色 Popover、空槽/＋菜单统一改为半透明 `#F7F7FA(F7F7FA→#202126)` 玻璃底 + 顶部高光渐变 + 高光描边；导入/导出菜单同步。
  - 底部悬浮导航胶囊改为竖向玻璃渐变 + 顶部高光 + 白色发丝边 + 阴影；Agenda 日期条/新建按钮/待办空态、Study 结算/重置/跳过休息/新建待办等 material 胶囊改为玻璃渐变；学习卡片目标胶囊移除可见白底（与 mac 截图一致）。
- **移除平板“悬浮计时”按钮**：`StudyFocusView` 的悬浮计时开关在 Android 端无桌面 HUD 对应物，已从 Study 专注卡顶栏移除（连同 PictureInPicture 图标/切换逻辑）；常驻专注通知仍由 `FocusNotificationEffect` 根据 `focus_notification` 偏好真实驱动，用户可在 **偏好设置 → 通知 → 专注时显示常驻通知** 控制；进入学习页时重新读取偏好，不再保留已删除按钮。
- **真机验证**：Y900 11 横屏安装 build 58，验证：设置/添加课程等模态弹窗背景真实模糊（`dumpsys window` 可见 `blurBehindRadius`），Popover 半透明玻璃填充与描边，底部悬浮胶囊玻璃渐变，浅/深色课表、日程、学习、快捷菜单、课程详情、周次弹层、日程周选择、颜色 Popover、课程添加/颜色 Popover 页面截图，学习页不再出现“悬浮计时”按钮；主题恢复跟随系统浅色。
- **测试/产物**：app **141** + adapter **2** 全绿；`dist/ClassFlow-Android-1.2.0-build58-preview.apk`（14,549,163 字节，SHA-256 `9cfc105e5ea561af04f627bffffc41d160e796916f5b6f6f987e7b906491ad87`）及 `.sha256`；保留 build 57 及更早产物；`dist/SHA256SUMS.txt` 追加排序；versionCode 58 / versionName 1.2.0。
- **限制**：跨窗口模糊仅 Android 12+ 且系统开启时生效，低版本/关闭模糊设备自动回退为半透明材质；Popover 无真实背景模糊（Android 公开 Popup API 无圆角裁剪的 backdrop blur，使用半透明+高光材质近似）；通知页其余后端分区、CHATGPT 外部 client 等前轮未实现项保持；未 commit/push/发布。

### 2026-12-21 第九轮统一新建待办与共享表单精修（build 59–60 本地预览）

用户指出“新建待办界面怎么不统一”，要求对照 macOS 界面/代码和参考图 33/34 精修：

- **macOS 核对**：`PomodoroTaskCreateSheet.swift`（480×560、标题“新建专注待办”、确认“创建”、`ScheduleTaskFormView`，默认未勾选截止、截止 now+4h、customDays 1..5、customWeeks 1..max、endRepeatUntil now+3 个月、count 10，创建后设 `activePomodoroTaskId`）与 `ScheduleItemCreateSheet.swift`（480×580、日程/待办分段、任务默认截止 now、`ScheduleTaskFormView`/`ScheduleEventFormView`、9 项 EventFrequency 含 biweekly、9 项 AlertOption 含提前 10 分钟与保留自定义、`canSave` 校验标题/自定义周次/时间范围、保存 timeMode、dueDate=max(start,due)、结束条件仅存入对应模式）。
- **Android 实现**：
  - 新增 `ui/timetable/ScheduleFormLogic.kt`（纯逻辑：9 项频次映射/每两周/workday 别名、提醒选项与自定义分钟保留、时钟校验、`canSaveEvent/Task`、默认结束重复 +3 月/截止 now(+4h)、due=max(start,due)、任务频次展示标签对齐 macOS `ScheduleDisplayFormatters`）+ `ScheduleFormLogicTest` 8 项 JUnit 回归。
  - `ScheduleAddDialog.kt`：新增 `isPomodoroCreateSheet` / `showFocusEstimation` 参数；固定 480×560（专注待办）/480×580（其他）并按窗口夹紧；专注待办强制 TASK、无模式分段、标题/按钮“新建专注待办/创建”；通用新建分段改为参考图同款灰底白字选中；事件/任务 9 项重复、每两周保存 `biweekly`、自定义星期默认 [1..5]、编辑读取初始 task 的 customDays/customWeeks/endRepeat*/courseId；新增非重复全天“结束日期”行；写入 `timeMode`、`courseId`、due=max(start,due)、endRepeat* 按模式置空；提醒选项补提前 10 分钟/保留自定义；精修标题 15sp、标签 13/12/11sp、行 padding 14×10、卡片间距 14、位置/备注 14dp 图标与 13sp 正文、72dp 时间字段、焦点时长 52×26 等宽输入+垂直上下 Stepper（±15，5..480）与胶囊预设、按次数终止垂直 Stepper、白底深勾 macOS 复选框；事件标题/颜色行/时间模式 170dp/节次/提醒/备注字号与间距逐项对齐。
  - `StudyScreen.kt`：删除约 700 行旧的自定义简化新建待办弹窗（仅 5 项频次），改为调用共享 `ScheduleAddDialog(isPomodoroCreateSheet=true)`，新增 `semesterId/semesterCourses/availableSections/totalWeeks` 参数，创建后 `onAddTask` 并 `onSelectActiveTask` 设为当前目标；`MainActivity` 传入当前学期课程/节次/周数及 `showFocusEstimation=appSettings.enableStudyModule`；`AgendaScreen` 透传同一开关。
  - 任务频次标签：Study / Agenda / QuickActions 不再显示原始 `customDays` 等代码，改为 每天/工作日/周末/每周/每两周/每月/自定义日期/自定义周次。
- **真机验证（Y900 11 横屏，build 59 → build 60）**：安装 build 59/60 后实测：学习页“新建专注待办”为 480×560 完整表单，9 项频次可选、自定义星期 7 按钮（至少留 1 个）与按次数终止（共重复 10 次后停止 + 垂直步进）显示正确、创建后自动成为当前专注目标（目标胶囊更新），任务行频次显示“自定义日期”；事项管理“添加待办”为 480×580 待办选中分段，默认截止时间=当前时间；任务行/事项管理编辑为“编辑待办/保存”；新建日程显示非重复全天“结束日期”行，提醒菜单含“提前 10 分钟”且顺序与 mac 一致。测试创建的临时任务 P 已通过确认弹窗删除，未删除设备原有 R 任务与课程数据。
- **测试/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **149** + adapter **2** 全绿（新增 ScheduleFormLogicTest 8 项）；`dist/ClassFlow-Android-1.2.0-build60-preview.apk`（14,516,395 字节，SHA-256 `82743b250503072e3321ab468fa8b2306fbedba4e3698733c6088d6e4e2eaa8c`）及 `.sha256`，保留 build 59 中间包（`b67a3d95516324070a18540ed26f7a458223dc276af56f2ddb7902e8dcc14efe`）与更早产物；`dist/SHA256SUMS.txt` 已追加排序；versionCode 60 / versionName 1.2.0；`docs/showcase/android-2026-12-20/` 重拍 16/25/43/48 并新增 50，文档同步更新。
- **限制**：[UNVERIFIED] 竖屏/分屏/大字体/IME 键盘弹出/桌面小组件真实宿主/日历写入/BYOC 实连/通知送达仍待验收；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十轮学习与日程页源码级精修（build 61 本地预览）

用户要求继续逐项对照 macOS 界面与代码精修：

- **学习页（对照 StudyFocusView.swift / StudyFocusSubviews.swift / FocusSession.swift）**：
  - `FocusTimerState.setDuration` 与学习页自定义分钟输入上限由 180 改为 360，与 mac `max(1, min(360, ...))` 一致；新增 JUnit 断言覆盖 0/999 钳制。
  - 时钟格式化补 `H:MM:SS`（超过 1 小时）；进度详情胶囊改为 mac `formatCompactDuration` / `detailedProgressText`：番茄钟“已专注 X · 还剩 Y”，正向计时按是否绑定目标显示“已专注 X · 距目标还差 Y”/“已专注 X · 已达成 N 分钟目标”/“已专注 X”，空闲目标仍为“目标 N 分钟 · 随时可结算”，休息阶段显示“短休息 (5分钟) · 放松一下”/“长休息 (15分钟) · 放松一下”。
  - 当前任务暂停时行内按钮“继续”改为主色实心白字（此前为灰色），运行中“计时中”保持主色；任务行水平间距 12dp、标签间距 8dp、操作按钮行 16dp；最近专注记录时间只显示 HH:mm（去掉“今日 ”前缀）、图标 14dp、清空历史 11sp。
- **日程页（对照 TodayAgendaTimelineView.swift / TodayAgendaSubviews.swift / ScheduleDisplayFormatters.swift）**：
  - 新增 `ScheduleFormLogic.sectionRangeLabel(start, end, spaced)`（mac 同款 `第1-2节` / `第5节`，popover 仍用带空格 spaced 变体），Hero 与课程/日程行改用该格式；节次显示条件改为仅课程或 `timeMode == "sections"` 日程（此前所有有 startSection 的日程都显示节次）。
  - 待办行：删除 mac 不存在的频率标签；勾选圈由顶部对齐改垂直居中；专注分钟胶囊在完成任务后仍显示，并受学习模块开关控制；长按菜单顺序改为 编辑待办 → 标为待办/已完成 → 开启专注（仅未完成且启用学习模块）→ 删除待办，文案对齐 mac“开启专注”。
- **真机验证（Y900 11 横屏，build 61）**：安装 build 61 后实测：日程页 Hero/课程行显示“第1-2节”，当前日不再出现“回到今日”；学习页正向计时运行显示“已专注 4秒”，暂停后显示“已专注 11秒 · 还剩 24分钟”，番茄钟从任务行启动并暂停后该行按钮为主色“继续”；重置后回到空闲，未写入专注记录；测试结束已恢复未绑定目标的空闲状态，任务/课程数据未改动。截图 04/05 已用 build 61 重拍。
- **测试/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **151** + adapter **2** 全绿（ScheduleFormLogicTest 新增节次格式测试、FocusTimerStateTest 新增时长钳制测试）；`dist/ClassFlow-Android-1.2.0-build61-preview.apk`（14,532,779 字节，SHA-256 `9045b3764469a3624d3545943336004c08f85f2db466f778874fb6ff5004dd9c`）及 `.sha256`，保留 build 60 及更早产物；`dist/SHA256SUMS.txt` 已追加排序；versionCode 61 / versionName 1.2.0；文档同步更新。
- **限制**：[UNVERIFIED] 竖屏/分屏/大字体/IME/桌面小组件真实宿主/日历写入/BYOC 实连/通知送达仍待验收；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十一轮专注记录跨端字段与偏好持久化（build 62 本地预览）

- **FocusRecord 对齐 mac PomodoroRecord**：Android `FocusRecord` 新增 `taskId`、`focusMode`（番茄钟/正向计时/定目标）、`tag`（默认日常自习）字段并带默认值，兼容旧数据；`CourseDataManager` 与 `FullSyncManager` 本地/快照序列化读写这些字段；新建记录完成时间从“今日 HH:mm”改为 `yyyy-MM-dd HH:mm`（mac 解码可识别，旧记录仍可读取/显示），记录卡模式胶囊显示实际 `focusMode` 而非固定“番茄钟”。
- **专注偏好持久化**：`SettingsManager` 新增 `preferredFocusMode` / `preferredFocusMinutes`（1–360）读写；`ClassFlowViewModel` 在切换模式/时长时保存，在无 SavedState 会话时恢复偏好并钳制 1–360（修复 restore 路径残留 180 上限），`startFocusForTask` 等会话逻辑保持。
- **测试/验证**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **152** + adapter **2** 全绿（新增 FocusRecord 模式别名测试并扩展 CourseDataManager/FullSync 字段往返断言）；Y900 横屏 build 62 实测：选 45m + 正向计时 → 强停重启 → 学习页仍为正向计时（00:00）；切回番茄钟显示 45:00，随后恢复为 25m 番茄钟；未写入专注记录。
- **产物**：`dist/ClassFlow-Android-1.2.0-build62-preview.apk`（14,532,779 字节，SHA-256 `2b7667e48d0d4e00489192837744f94b6abbad691e4f23c87b5a818db655ccfb`）及 `.sha256`，保留 build 61 及更早产物；`dist/SHA256SUMS.txt` 追加排序；versionCode 62 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 竖屏/分屏/大字体/IME/桌面小组件真实宿主/日历写入/BYOC 实连/通知送达仍待验收；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十二轮统计/事项管理/详情与导入双策略（build 63–65 本地预览）

- **统计与热力图（对照 PomodoroStatisticsView / FocusHeatmapCard / FocusTrendChartCard / SubjectDonutChartCard）**：`累计专注时长`副标题“共 N 个番茄钟”由计时器默认 `completedPomodoroCount`（默认 3）改为真实 `FocusRecord` 数量；学科环形无课程名时按 mac `rec.tag`（默认“日常自习”）归类而非“自由专注”；热力图空提示为触屏改为“点击任意方格查看当日专注详情”。
- **事项管理（对照 UnifiedEntityRows / UnifiedEntityManagerSheet）**：待办番茄数改为 mac 向上取整 `max(1,(target+24)/25)`（45 分钟显示 2 番茄），截止标签冒号 `截止: ` 对齐；课程时段周次摘要补齐 `WeekPatternType.ODD/EVEN/CUSTOM`（单周/双周/自定义列表），课程行与日程行节次改用无空格 `sectionRangeLabel`；新增 51_entity_manager_events / 52_entity_manager_tasks 真机截图。
- **课程详情（对照 CoursePopoverView）**：`CourseDetailBottomSheet` 新增 `showsSections` 参数（MainActivity 按课程或 `timeMode == "sections"` 日程计算），时间行改用 `sectionRangeLabel(spaced=true)`（第 1-2 节 / 第 5 节），详情行间距 6→8dp、标签列 33→32dp，日程标签 10sp，教师显示条件与 mac 一致，专注按钮图标间距 6dp。
- **导入预览与合并/覆盖语义（对照 ImportPreviewSheet / commitClassFlowImport）**：恢复 480×480 固定高度（按窗口夹紧）与副标题“检测到合法的 ClassFlow 格式备份包”；新增合并/覆盖双策略卡、覆盖红色警告与确认弹窗；`ClassFlowImportPlanner` 实现 mac 语义：合并保留现有记录 ID、按 UUID 合并 schedules 永久排除日期、追加缺失 semesters/courses/exceptions；覆盖替换数据并为被移除的 semester/course/schedule/exception/calendarEvent 生成墓碑（v1 备份保留原 calendarEvents）。MainActivity 使用计划器保存并 reloadAll；修复此前“合并”会清空全部课程的问题。
- **测试/真机验证**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **156** + adapter **2** 全绿（新增 `ClassFlowImportPlannerTest` 4 项）；Y900 横屏 build 63 实测统计页“共 0 个番茄钟”、事项管理待办“45 分钟 (2 番茄)”、课程详情“第 1-2 节 (10:00 ~ 11:00)”文案与节次显示、补齐 51/52 截图；build 64–65 实测导入预览文件选择→480×480 双策略→覆盖确认弹窗→取消，未对设备数据执行覆盖（覆盖写入由单测验证）。
- **产物**：最终 `dist/ClassFlow-Android-1.2.0-build65-preview.apk`（14,532,779 字节，SHA-256 `44b04345a60f00062d90738ba37b7c3bdaf520647346d6a79c2a1dec75d06f83`）及 `.sha256`；保留 build 63（`45c19eadfd45add4fd6b2c19f003f7a42fff1a143d3767f7ee35f90854b952c4`）/ build 64（`9b2d2f0dd03ee08e235b34ff0d51d679b930446985d193cf98e897f74e81a39c`）及更早产物；`dist/SHA256SUMS.txt` 已追加排序；versionCode 65 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 竖屏/分屏/大字体/IME/桌面小组件真实宿主/日历写入/BYOC 实连/通知送达仍待验收；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十三轮 Android 云同步凭据加密与 CachyOS 配置写入（build 66 本地预览）

- **安全存储**：`SettingsManager` 的 `classflow_sync_prefs` 改为 Android Keystore 支持的 `EncryptedSharedPreferences`（新文件 `classflow_sync_prefs_secure`，AES256_SIV/GCM）；读取时自动迁移旧明文 `sync_credentials_json`、`sync_device_id`、`sync_sequence` 并在确认写入后删除旧明文 prefs；仅在 Keystore 初始化失败时回退兼容旧存储。`saveSyncCredentials` 改为同步 `commit()`。
- **写入来源**：读取本机 CachyOS `~/.config/ClassFlow/ClassFlow/cloud_sync.json` 的 S3 provider/endpoint/region/bucket/pathPrefix/accessKey，并从 KWallet `org.classflow.credentials/s3_secret_key` 读取 SK；不复制 CachyOS 的 `deviceId/localSequence/stateFingerprint/peerSequences`，避免与 Android 设备身份冲突。通过临时 debug-only helper（写入后已删除，不进入 release 包）调用 `SettingsManager.saveSyncCredentials` 写入加密存储，随后移除 debug 源码并安装 release build 66；凭据未出现在命令输出、日志或文档中。
- **真机验证**：Y900 平板 build 66（非 debuggable）打开 偏好设置→云同步，S3 驱动与 Endpoint/Region/Bucket/路径前缀/Access Key 均正确回显，Secret Key 以掩码显示；`shared_prefs` 仅存在 `classflow_sync_prefs_secure.xml`，检查确认不含明文 endpoint/AK/SK，旧 `classflow_sync_prefs.xml` 不存在；原有课程数据保留。点击“测试云端连接”返回 TLS `Trust anchor for certification path not found`：平板当前连接 HUST_WIRELESS（`CAPTIVE_PORTAL`、未 VALIDATED），校园网 TLS/认证拦截导致，与写入的配置无关；待网络正常后可再点测试或同步。
- **测试/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **156** + adapter **2** 全绿；最终 `dist/ClassFlow-Android-1.2.0-build66-preview.apk`（14,532,779 字节，SHA-256 `18f4ef4c608c1a85a935f6ba139e8d401f47058d568eec1338de599f75d789cb`）及 `.sha256`，保留 build 65 及更早产物；`dist/SHA256SUMS.txt` 已追加排序；versionCode 66 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 云端实际连通/同步因平板校园网 captive portal/TLS 拦截未完成；其余竖屏/分屏/大字体/IME/小组件宿主/日历写入/通知送达仍待验收；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十四轮冲突标记修复、性能/耗电优化与模块结构化（build 67 本地预览）

- **“!”原因与修复**：用户平板导入的密集作息日程（如科研深度工作 A 09:00–11:30、午餐与午休等）按节次近似映射后会跨越相邻课程节次；Android 此前在合并课程+日程后对全部实例做两两冲突检测，而 macOS 仅在 `TimelineEngine.generateOccurrences` 的课程实例上运行 `ConflictDetector`（随后追加 `CalendarEventProjector` 日程且不重新标记），因此所有日程/课程卡都出现橙色“!”。现改为只对 `calendarEventId == null` 的活跃课程实例按 `date` 分组检测节次重叠，再合并日程；新增 `TimelineProjectionTest.testCalendarEventsDoNotReceiveOrTriggerConflictBadges`。真机 build 67 验证页面“!”节点数量为 0，数据未被修改。
- **性能/内存/耗电**：
  - `StudyScreen` 通过 `timerStateProvider` + `FocusTimerSummary`（`derivedStateOf`，忽略秒数变化）读取低频摘要，1 Hz 完整状态只在 `FocusArenaCard` 时钟叶子读取，任务清单、最近记录、统计/热力图不再随秒数重组；未启用常驻专注通知时不创建每秒通知更新协程（仍保留启用时每秒更新与退出取消通知）。新增 `FocusTimerStateTest.summaryIgnoresHighFrequencyCountdownChanges`。
  - `MainScreenHost` 在选中周=当前周且显示非本周课程时复用 `currentOccurrences`，避免重复执行周投影与冲突检测。
  - 冲突检测从全量 N² 改为仅课程、按日期分组；日程数量不再放大比较成本。
  - 保留已有 IO 卸载（Dispatchers.IO）、500ms 提醒/小组件刷新防抖与按需启动的前台服务。
- **代码结构化**：`MainActivity.kt` 从 2088 行缩为 205 行（仅 Activity/MainApp），拆出 `MainScreenHost.kt`、`ui/import/ImportExportDialogs.kt`、`ui/study/StudyStatistics.kt`、`ui/timetable/EntityManagerDialog.kt`、`ui/timetable/WidgetsAndAppearanceDialogs.kt`、`ui/settings/{General,MacChatGPT,Sync,Notifications,Backup,About}SettingsPage.kt`；新增 `docs/ANDROID_CODE_STRUCTURE.md` 记录 domain 映射、共享控件与新增功能落点规范。
- **测试/验证**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **158** + adapter **2** 全绿；真机 build 67 验证：冲突“!”全部消失，日程/课程数据保留；学习页正向计时 1Hz 仍正常刷新（00:04/已专注 4秒），暂停/重置恢复空闲未写记录；云同步加密凭据保留。
- **产物**：`dist/ClassFlow-Android-1.2.0-build67-preview.apk`（14,549,163 字节，SHA-256 `2ce4f9eedb46522052b19298a28d51bee62a621a8da4f8f316687e2b8d9e8c1e`）及 `.sha256`，保留 build 66 及更早产物；`dist/SHA256SUMS.txt` 已追加排序；versionCode 67 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 平板校园网 captive portal/TLS 拦截下云端实连仍待网络恢复后验证；竖屏/分屏/大字体/IME/桌面小组件真实宿主/日历写入/通知送达仍待验收；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十五轮日程排序/Hero 对齐、时钟叶子与内存优化（build 68 本地预览）

- **UI 精修（AgendaTimelinePolicy 对齐）**：新增 `ui/agenda/AgendaTimelinePolicy.kt`（对应 macOS `AgendaTimelinePolicy.swift`）：按日期→全天→实际 `startTime`→`endTime`→id 排序；Hero 选择进行中项优先、其次下一项，均无则显示空态。修复此前按节次排序导致的“早餐 08:00 排在科研 A 09:00 后面”和 10:15 时忽略进行中的 09:00–11:30、错误显示 11:30 午餐 Hero 的问题；`AgendaScreen` 通过 `produceState` 每整分钟刷新当前时间，MainScreenHost 提供复用的周投影（agendaSelectedWeek 命中当前周/课表选中周时不再重复投影）。新增 `AgendaTimelinePolicyTest` 4 项。
- **性能/内存/耗电**：`FocusArenaCard` 只接收 `FocusTimerSummary`，1Hz 完整状态只在新的 `FocusClockLeaf`（时钟 Canvas、数字、进度胶囊）读取，卡片内模式/按钮/预设不再随秒数重组；自定义壁纸改为按最大 2048px `inSampleSize` 解码（等比缩放到内存上限，亮度采样 256px），URI 壁纸以两次流读取尺寸/采样而非整图字节缓冲；移除 MainScreenHost 对 studyTasks/focusRecords/dailyMinutes 的三处重复启动全量 JSON 写盘（ViewModel 负责持久化）；ViewModel 预计算计时摘要忽略秒数变化（build 67 已有）。
- **结构化**：`MainActivity.kt` 保持 205 行入口；`MainScreenHost`、`AgendaTimelinePolicy`、`StudyScreen`/`FocusClockLeaf`、`StudyStatistics`、`EntityManagerDialog`、`WidgetsAndAppearanceDialogs`、设置分页等按 domain 分离，`docs/ANDROID_CODE_STRUCTURE.md` 已更新。
- **验证/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **162** + adapter **2** 全绿；真机 build 68 验证：课表无冲突“!”；日程页 Hero 显示进行中的“科研深度工作 A（开始时间 09:00）”，列表按 08:00→09:00 等实际时间排序；学习页正向计时可正常每秒刷新、暂停与重置回空闲。`dist/ClassFlow-Android-1.2.0-build68-preview.apk`（14,549,163 字节，SHA-256 `817801e3fb9c4499ecd978e3058d31a6cb2a838c98e394e21a39f7a557637356`）及 `.sha256`，保留 build 67 及更早产物；`dist/SHA256SUMS.txt` 已追加排序；versionCode 68 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 平板校园网 captive portal/TLS 拦截下云端实连仍待验证；竖屏/分屏、大字体、IME、桌面小组件真实宿主、日历写入、通知送达仍待验收；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十六轮上游 macOS Build 60 Core 语义对齐与平板小组件精修（build 84 本地预览）

- **上游合并**：`git merge origin/main` 合入 macOS Build 56/57/59/60（`e309c2b` 等 4 提交，合并提交 `f99e9f4`），按“本地 CachyOS build 130 与 Android 改动全部保留 + macOS build 60 说明/哈希采用上游”解决 `CHANGELOG.md`/`README.md`/`dist/SHA256SUMS.txt`；上游 SHA256SUMS 漏更 build 60 的 dmg/zip/Showcase 哈希，已按真实产物校正；CachyOS/Android 源码未被上游改动。
- **Build 60 Core 语义（Android）**：`ExceptionType` 增加 `MAKEUP`；`TimelineProjection.resolveException(Index)` 与 `CalendarEventProjection` 按单次删除 > cancel > reschedule > room_change > makeup 确定性优先并忽略 `unrecognizedType`，调课/补课到达项跳过未知类型；`ClassFlowBackupManager.importICS` 解折叠、隔离 VALARM、按 `UTC Z`/`TZID` 转到目标学期时区（`MainScreenHost` 传当前学期时区）、解析 `VALUE=DATE` 与专职教师字段、展开转义文本并让课程使用实际星期；`generateICSCalendar` 转义 SUMMARY/LOCATION/DESCRIPTION、将描述改真实换行后统一转义、VTIMEZONE 按学期起止窗口生成 DST 双偏移/缩写并含 `X-LIC-LOCATION`；`FullSyncManager` 提取 `buildDeviceSnapshot/Revision/Manifest` 去重（S3 与 WebDAV 四段快照构造），合并到对端数据后以 `nextSeq+1` 同步发布快照、修订与 manifest 并持久化最终序列（原实现只重写快照、manifest 停留在旧序号）。
- **小组件（Glance）精修**：设置页“小组件实时效果预览”改由 `buildWidgetPreviewModel` 读取 `WidgetDataManager.loadWidgetData` 的真实课表/日程渲染（4 个页签：下节/今日/周课表/巨幕周表；仅无任何数据时回退示例），周表/巨幕网格与 Glance 一致（双栏时巨幕仅课程，自动时间范围）；重绘选择器 3 张静态预览图（示例数据，不含用户真实课表）；`NextClassWidgetRefresh` 统一覆盖 2×2/4×2/4×4 三类小组件，刷新时重算边界（课程开始/结束、午夜跨周）并 arm 15 分钟回退 AlarmManager，无小组件时取消；`WidgetCardStyle` 提供 WCAG 相对亮度 `relativeLuminance/preferredForegroundArgb`，周/日历头日期徽章改用对比前景色。
  - **2×2 下节**：按 `LocalSize.width` 缩放字号（标题 17sp×1–1.25、头 12sp、底栏 11.2sp、时间 12.4sp、药丸 10sp）、留白下移标题至约 40% 高度，保持头/状态/色条标题/地点教师胶囊/分隔线/节次·时间结构。
  - **4×2 今日**：日期列按宽度 27% 自适应（72–118dp），行标题/时间/元信息/状态药丸随高度缩放，日期数字约 35sp×缩放，3 行+“后续还有”布局；状态药丸与 2×2 同源逻辑（已结束/进行中/上课中/N 分后/日程/课程）。
  - **4×4 周表（Smart XL 双栏）**：左栏宽 40%（≥420dp 宽）或 34%，单行头“日期 + 第 N 周胶囊 + 今日 N项”+ 分隔线，每行右侧状态胶囊、最多 4 条 +“+ 后续还有 N 项”；右栏仅课程（对齐 macOS Smart XL），自动范围按条目取整（最早≤08:00、最晚≥20:00，向下取整 2 小时；fullDay 固定 08:00–23:00）；`WidgetWeekLayout.build(proportional=true)` 用分钟线性坐标，卡片与两小时整点刻度/整点网格线/当前红色时间线严格对齐（刻度 08:00–20:00，全部时间在控件高度内缩放，不再 LazyColumn 滚动裁切）；小屏不触发双栏时保留全宽周表。
- **测试/验证**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **169** + adapter **2** 全绿（新增 `Build60ParityTest` 6 项：异常优先级/未知类型、MAKEUP 到达、日程异常优先级、ICS 折叠+VALARM+UTC/TZID、导出转义+窗口 VTIMEZONE、小组件 WCAG 前景色；`WidgetWeekLayoutTest` 增加比例坐标断言；更新 `WidgetDisplayModeTest` 自动时间范围断言与 `CalendarCancellationCleanupTest` MAKEUP/未知类型断言）。
- **L/XL 右侧与模式对齐修复（build 80–81）**：`WidgetDisplayMode` 的聚焦周表改为 macOS `focusedWindowRange(forMinutes:)` 语义（当前 8 小时时段：`<13:00` 08:00–16:00 上午–午后、`<18:00` 12:00–20:00 午后–傍晚、否则 16:00–24:00 傍晚–夜间；独立于 auto/fullDay 选择），并在 smart/focusedGrid 非 coursesOnly 网格中抑制与课程时间重叠的日程（`suppressEventsOverlappingCourses`，对齐 mac `WidgetWeekLayoutEngine`）；设置预览的“周课表 (L)”智能双视图改为 macOS Large 布局（顶栏 + 7 日周条含课程色点/日程灰点 + 今日 4 条+后续提示），非智能模式为全宽网格；“巨幕周表 (XL)”智能双视图去掉多余全局标题栏（左栏日期+周次+今日计数单行头/分隔线/状态胶囊，右栏仅课程网格），仅课程/聚焦周表改为全宽网格；`PreviewWeekGrid` 支持并排 lane、按高度显示地点、整点刻度（非 6 等分）与当前红线；实际 Glance 周一/周表无课程时显示“本周暂无课程/当前时段暂无课程安排”空态，聚焦周表标题徽章显示时段名。`WidgetDisplayModeTest` 更新为 mac 时段断言并新增抑制重叠日程测试。
- **小组件卡片样式与主课表/macOS 统一（build 82–83）**：新增 `WidgetCardStyle.isLightColor/deepShadeArgb`（对齐 mac `Color.resolvedAppearance` 的 0.299/0.587/0.114 亮度与 0.45 深色系数）；周表网格卡按 mac `weekBlockCard`/`gridCardTypography` 重做——课程卡用 `cardOpacity`（0.75–0.92，深色上限 0.82）半透明色底 + 三段顶部白色高光近似玻璃反射 + 同色 0.5dp 描边，日程卡用 0.16/0.30 淡色底 + 左侧 2.5dp 饱和色条 + 0.16/0.28 描边，标题/元信息按 WCAG 前景与 .82 次级色，footer 在无教室时回退开始时间（宽列显示起止，等宽字体），按高度分档（≥30/≥19/≥10/<10）并与 mac 相同的内边距、圆角（`min(5.5/7, max(3.5, cardCornerRadius))`）、窄列宽度缩放（<48dp 至 0.82×）与 <58dp 去前导 emoji；列表行卡（Today Medium、XL 左栏）按 mac `WidgetTimelineRowCard` 重做——进行中 0.28/0.16、课程 0.22/0.12、日程 0.16/0.08 底色，进行中课程色 0.75dp 描边/其余 0.5dp primary 5%，圆角 `min(8, max(5, cardCornerRadius+1))`，等宽对齐时间列（32dp）、3×22dp 色条、标题/元信息字号，状态徽章仅保留进行中（含圆点）/N分后（≤180）/课程（deepShade 或深色 isLight 规则），移除“已结束/日程”徽章，meta 仅课程显示节次、教室遵循 `showAtPrefixForRoom`（不再为日程显示“日程安排/节次”）；Today/XL 左栏按 mac `prioritizeTodayItems` 仅显示进行中/待开始项并抑制与课程重叠的日程；2×2 小号组件按 mac `NextClassWidgetView` 修正状态文案（下节课/下个日程/已结束）、进行中圆点、分隔线 0.4、内容垂直居中、空态“今日安排已结束 / 享受美好的空闲时光吧 ✨”；设置页预览 `PreviewTimelineRow`/`PreviewWeekGrid` 同步新卡片材质、描边、高光、事件色条、等宽时间与状态逻辑，并重新生成选择器 3 张静态预览图。
- **48 屏审计后 build 84 精修批次**：依据三组逐屏审计（主窗口/浮层、设置、编辑弹层）落实：弹层底不透明度（`FrostedGlass` 0.985/0.97）避免无模糊 Popup 透字；周/日课表移除今日列蓝框改为逐槽 2.5%/4% 轻底（`TimetableScreen`），网格参考线深色 5%/浅色 6–8%，已停/调课胶囊黑字；学习页目标选择胶囊背景+12×5 内边距、移除当前任务行 accent 高亮；设置窗口固定 530×530（surface height+weight 滚动）、紧凑按钮 24dp/圆角 6、开关去描边并缩小（表单 0.56×/通用 0.74×）、浅色绿色 #28CD41、无框输入值 13sp/行高 36、AI 页间距收紧、关于页 64dp 图标/紧凑行一屏；通知横幅开关按 `heads_up` 选择 HIGH（v2 横幅渠道）或 DEFAULT 新渠道并即时刷新状态，`ReminderScheduler` 新增 `pendingAlerts/sendTestNotification/cancelAllKnown` 与“测试与队列”卡（待发送数/前 4 条时间标题/测试通知 2 秒/刷新排期/取消全部）；云同步新增“云同步凭据”保存卡与保存反馈，WebDAV 默认目录 `ClassFlow/`（旧值读取迁移）；课程表单字段白底（深色黑 20%）、清除改 Cancel、建议下拉改单箭头且普通输入不显示清除、卡片间距 16/纵向 20；`GoogleCalendarColorPicker` 自定义色块去掉多余蓝环；时间表列表标题旁编辑/删除紧跟标题、时间输入/时长下拉白底+单箭头；节次设置行高 32/标签 11.5sp；课表管理列表白底+交替斑马纹且列表 `weight(1f)` 页脚贴底；新建/编辑课表显示 `yyyy/MM/dd` 并用竖向 22×14 周数 Stepper；事项管理搜索框 30dp、待办卡垂直居中、日程描述 4 行、备注宽 240dp、清除改 Cancel、分段未选中主色；粘贴 JSON 头部/正文/底栏收紧；导入预览学期连接符与日程系列文案对齐；新增 `AppSettings.widgetExtraLargeDisplayMode/TimeRangeMode` 与 SettingsManager 读写（缺省继承 L 值），设置页拆为“周课表 (L) 显示设置 / 巨幕周表 (XL) 显示设置”两卡及副标题，宽屏 Glance 周表读取 XL 字段、窄屏读取 L 字段，预览按各自设置渲染。
- **真机验证（Y900 `HA2KJP88`，build 84）**：设置→桌面小组件实时预览 4 页签显示真实课表（第17周·周一、进行中科研深度工作 A、第1-4节 09:00–11:30；周课表 L 智能=周条+今日列表、巨幕 XL 智能=左右双栏无全局头、聚焦周表=上午–午后 08:00–16:00 并抑制重叠日程；仅课程/聚焦周表为全宽网格）；通过 ZUI 桌面选择器添加 2×2/4×2/4×4 小组件验证浅色渲染：2×2 标题/状态/底栏比例接近 macOS Small，4×2 日期列与三行卡片接近 Medium，4×4 左栏四行+状态胶囊+“+ 后续还有 12 项”、右栏仅课程+08:00–20:00 两小时刻度+网格线+11:18 当前红线+课程卡与时间对齐；测试完成后已移除三个测试小组件，桌面恢复原 2 页布局（appwidget 计数归零）。
- **产物**：`dist/ClassFlow-Android-1.2.0-build84-preview.apk`（14,619,811 字节，SHA-256 `d7a469a81ac5d92983fc3c686cfb7b08cd18171a8c6264cc8c659508ca7c4b4e`）及 `.sha256`；`dist/SHA256SUMS.txt` 已追加排序并移除本轮中间 build 69–83 产物；versionCode 84 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 小组件深色模式与 `coursesOnly`/`focusedGrid`/`fullDay` 设置组合、竖屏/分屏/大字体/手机端小组件（后续重做）、通知送达、云端同步实连（校园网 captive portal）；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十七轮 macOS 颜色统一大修（build 85 本地预览）

- **小组件调色板重构**：新增 `widgets/WidgetPalette.kt` 作为 Glance 小组件与 App 内实时预览共用的 Apple 中性色调色板：容器浅 `0xF8FEFEFE` / 深 `0xF01C1C1E`（原深色 `#181A24` 偏蓝 navy 已移除），主文字 `#1F1F1F` / 白，次文字 `#8A8A8E` / `#98989D`（原 Tailwind `#6B7280/#9CA3AF`），胶囊底 primary 6%，分隔线 primary 8%，行卡 hairline 5%，周条底 3%，日列轻底 1.4%、今日列 3.5%（对齐 mac `WidgetWeekGridView` `Color.primary.opacity`），网格线 6%/边缘 10%，当前红线 SwiftUI `.red` `#FF3B30` 0.85 + 原点，状态进行中/即将开始/成功圆点继续使用 mac `#34C759/#248A3D/#30D158/#FF9500/#D97706/#FFB340`，徽章浅 `#1F1F1F` / 深 `#E86C62`。`GlanceWidgets.kt` 的 2×2/4×2/4×4+ 全部接入该调色板；全宽周网格表头移除整格今日底色（仅保留日期徽章，与 mac `WidgetWeekGridView` 一致），月“月”字改用 secondary，时间轴改用 `secondary.opacity(0.85)`；`WidgetsAndAppearanceDialogs.kt` 的全部实时预览（Next/Today/Large Smart/XL Smart/FullWidth 网格/周表头/行卡/预览舞台）改用同一调色板，示例课程色从自制色改为 macOS showcase 官方预设色（`#5B7FB5/#56A3A6/#8E7DBE/#E37B75/#7BB38E/#E8A87C/#C38D9E/#457B9D`）并按 0.88 浅色不透明度混白；重绘 `res/drawable/widget_preview_*.png` 3 张选择器静态图（中性文字/分隔线、官方色 0.88 混白、非今日列 1.4%/今日 3.5%、无表头整格底色、红当前线）。
- **App 全局色值收口**：`ClassFlowTheme` 错误红对齐 Apple 系统红（浅 `#FF3B30` / 深 `#FF453A`，原 `#D32F2F/#FF6B6B`），`surfaceVariant` 改 `#F2F2F7` / `#2C2C2E`（原 `#F3F4F8/#27272A`）；浅色/深色绿色经核对 macOS App 源码 `Color(hex: "#1E8E3E") / "#30D158"` 后保持不变（构建 84 记录中的“浅色绿 #28CD41”只适用于小组件/Build60 另一处，App 语义绿保持 #1E8E3E）。5 个遗留 Material 靛蓝 `#4F46E5` 改系统蓝（重叠课程选择器按钮/描边用 `colorScheme.primary`、日历同步默认色与 `parseHexColor` fallback 改 `#007AFF`），emerald `#10B981/#059669` 改主题绿 `colorScheme.tertiary`，删除/覆盖红 `#E5484D` 改 `colorScheme.error`，日程调课橙改用 `palette.amber`。全局清理 Tailwind 蓝灰字面量（`#111827/#1F2937 → #1D1D1F`、`#6B7280 → #6E6E73`、`#9CA3AF → #8E8E93`、`#A1A3AC → #A1A1A6`、`#E5E7EB → #E5E5EA`、`#2A2E3A → #38383A`、`#181A24/#1E202B/#1E212B → #1C1C1E`、`#262838/#282B3C/#2C2E3A → #2C2C2E`、`#232532 → #242426`、`#F3F4F6/#F3F4F8/#F2F2F4 → #F2F2F7`、`#D4D4D8 → #D1D1D6`、`#E2E2E7 → #E5E5EA`、`#F9FAFB → #F5F5F7`、`#CBD5E1 → #A1A1A6`、`#4B5563 → #6E6E73`），浮层底色 `FrostedGlass` 改中性 `#202022/#F7F7F7`；纯色背景浅色对齐 macOS `windowBackgroundColor` `#ECECEC`（深色保留 mac 源码 `#0E1117`）。`skinPresets` 7 个预设逐项同步 macOS `WallpaperBackgroundView` 渐变（补全缺失中间色阶；修复“星空”深色误用极光色、“薰衣草”深色与 mac 不一致），并由回归测试锁定。
- **测试/构建**：新增 `Build85ColorParityTest`（4 项：调色板精确 ARGB、helper 中性/透明度、主题 colorScheme tokens、7 组皮肤渐变逐色断言），更新 `Build60ParityTest` WCAG 前景期望为 `#1F1F1F`；`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` app **172** + adapter **2** 全绿，`:app:assembleRelease` 成功。
- **真机验证（Y900 `HA2KJP88`，build 85，已安装覆盖 build 84）**：在应用内依次核对浅色主课表/日程/学习/偏好设置/课表外观/小组件 S·L·XL 实时预览与深色主课表/偏好设置/小组件 S·L·XL 实时预览（配色中性、正文/次级文字层次与 macOS 参考一致）；通过桌面保留的 3 个 ClassFlow 小组件（2×2 NextClass、4×2 TodayClasses、4×4 WeekTimetable focusedGrid）实机截图验证：深色容器为中性炭黑（#1C1C1E 系）无蓝偏、白主文字/灰次文字/中性分隔线与网格、珊瑚徽章；切回浅色后容器近白、官方课程色混白、灰阶文字与今日列轻底、红色当前线；验证结束已恢复主题为“浅色”，桌面三个小组件保留未移除。
- **产物**：`dist/ClassFlow-Android-1.2.0-build85-preview.apk`（14,625,899 字节，SHA-256 `f42e509f8d12939878910dd22a6a597c4014bc5055fb0f307f2c8f0c546f6518`）及 `.sha256`；保留所有既有产物（含 build 84），`dist/SHA256SUMS.txt` 追加 build 85；versionCode 85 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 竖屏/分屏/大字体/IME、手机端小组件重做、`coursesOnly`/`fullDay` 组合真机截图、通知送达、云端同步实连（校园网 captive portal）；未 commit/push/发布 GitHub Release。

### 2026-12-21 第十九轮 居中设置、弹层锚定、通知布局与倒计时修正（build 87 本地预览）

- **文字居中**：`TimetableScreen.CourseCard` 在 `cardTextHorizontalCenter` 时标题 Row 仍默认 `Arrangement.Start` 导致名称靠左；改为标题行随设置居中（`Arrangement.Center`，Text 不再强制 weight）、保留冲突/状态徽章。真机确认水平+垂直居中开关均开启时课程/日程标题与元信息真正居中。
- **小组件深链详情位置**：`MacPopoverAnchorState.boundsById` 改为 `mutableStateMapOf`；`MainScreenHost` 的 `widgetTarget` 处理只在课表 Tab 激活后执行，等待目标卡片 `onGloballyPositioned` 写入 bridge 并复制到 `bounds/point` 后再展示，锚点、下方/侧边方向与直接点击卡片一致；`CourseDetailBottomSheet` 增加 `boundsById` fallback，去掉外层 12dp + gap 的双重间距；切换底部 Tab 时清空 `selectedOccurrence` 与锚点。真机从桌面周课表小组件点击“晚餐”验证详情紧贴对应课表卡片打开。
- **弹层位置对照 macOS**：
  - 日程 Hero 与列表行此前共用 `item.id` 互相覆盖锚点；Hero 改用 `hero:${id}` 且锚定“查看详情”按钮（mac `.popover(arrowEdge:.bottom)`），列表行固定侧边（trailing），全天胶囊固定下方，课表日视图按卡片上下半区翻转、周视图固定侧边。
  - 日程周选择器改为 `BELOW_RECT_CENTER` 居中锚定；颜色选择器改为 `ABOVE_RECT_CENTER`（优先上方、空间不足翻下，对应 `.popover(arrowEdge:.top)`）；顶栏周次弹层与快捷六宫格改为读取按钮实测 bounds；`MacPopover` 新增 `NEAR_RECT_SIDE`。
- **通知设置布局**：分类统计下四个按钮改为单行横排（等宽 Box+fillMaxWidth）；精确提醒卡片把“打开系统设置”放到“精确闹钟/已开启”同一行右侧，说明文字移到下方。
- **静音倒计时通知**：`ReminderScheduler.updateCountdownNotification` 不再仅取课程提醒计划，新增纯逻辑 `NextScheduleItem`（对齐 macOS `MenuBarTimelinePolicy`：当日课程+日程、抑制与课程重叠的日程、进行中优先、15 分钟内下一项优先），标题按类型显示 `上课中/进行中/下一节/下个日程 · 标题`，时间轴指向开始/结束时刻。真机静音通知显示“下个日程 · 🍽️ 晚餐 · 倒计时 / 17:30 · 还有 23 分钟”。新增 `NextScheduleItemTest`（3 项，定向运行通过）。
- **最近专注记录**：行圆角按 mac 源码显式参数改回 10dp，暗色卡片/行底改中性 `#1E1E1E`，图标在时钟+勾选徽章之间增加背景色镂空环更接近 SF Symbol `clock.badge.checkmark.fill`，任务标题允许两行。
- **构建/产物**：`:app:assembleRelease` 成功并直接安装覆盖真机（versionCode 87）；`NextScheduleItemTest` 3/3 通过。`dist/ClassFlow-Android-1.2.0-build87-preview.apk`（14,738,315 字节，SHA-256 `bc7af7d411f66d85293628f86f6f8781e0b236ca6c74e51749f680a7ec8ff963`）及 `.sha256`，保留 build 86 及更早产物；未 commit/push/发布。
- **限制**：[UNVERIFIED] 其余弹层的深色逐屏截图、通知后台/锁屏实际送达、手机端小组件实机、竖屏/分屏/大字体；验证期间听筒/通知栏测试项留在系统通知栏可由系统清除。

### 2026-12-21 第十八轮 课程/学习/四类小组件/通知分区/专注通知平板适配（build 86 本地预览）

- **课程页文字居中**：排查真机持久化设置发现“格子文字水平居中”和“格子文字垂直居中”均被打开（`TimetableAppearanceSheet` 开关，macOS 默认均为 false），导致主课表所有课程/日程卡文字居中；通过设置 UI 关闭两项后在 Y900 上核对恢复左对齐（默认值保持 false）。
- **学习页最近专注记录**：对照 macOS `StudyRecentRecordsCard` 将图标改为 14dp Canvas 时钟+勾选徽章（`FocusRecordIcon`）、行圆角 11dp、`清空历史` 使用 `MaterialTheme.colorScheme.error.copy(alpha=.85f)`；真机截图核对记录卡（标题/计数/红色清空/模式胶囊/等宽时长/时间）与 mac/CachyOS 50 对齐。
- **小组件（四类 + 逻辑 + 刷新）**：
  - “下节 (S)”：`NextClassWidgetPlan` 增加 `suppressEventsOverlappingCourses`（与 macOS 相同语义，先过滤与当日课程重叠的日程再选进行中/下一项），修复 14:30 有课时却显示进行中日程“技术学习与实践”的问题；新增 `NextClassWidgetPlanTest` 回归。
  - 四类可添加组件：S `NextClassWidgetReceiver`（下节 2×2）、M `TodayClassesWidgetReceiver`（今日 3×2/4×2 口）、L `WeekTimetableWidgetReceiver`（周课表 4×4，新 `LargeWeekTimetableGlanceWidget`：Smart=mac Large 周条+今日列表，仅课程/聚焦=全宽网格）、XL 新增 `ExtraLargeWeekTimetableWidgetReceiver` + `extra_large_week_widget_info.xml`（巨幕周表 6×4，Smart=双栏今日+仅课程比例周表，仅课程/聚焦=全宽网格）；`strings.xml` 为四个 receiver 设置可区分的 label/description，manifest 注册；重绘/新增 4 张选择器静态预览图（L 为周条+今日列表、XL 为双栏）；设置页向导文案更新为四类。
  - 巨幕周表缺课修复：此前 XL 设置停留在 `focusedGrid`（只显示 12:00–20:00 窗口）导致周四 10:15 课程“看不见”，同时 4×4 组件宽度 ≥320dp 会误用 XL 设置/布局。拆分 provider 后 L/XL 各自读取自己的设置；真机将 XL 设为 Smart/自动后周四 10:15 与周一 14:30 课程均正常显示，并补拍 XL Smart 浅色/深色、`coursesOnly + fullDay` 深色桌面截图（`/tmp/cf86_xl_smart_light_final.png`、`/tmp/cf86_xl_smart_dark2.png`、`/tmp/cf86_xl_coursesonly_fullday_dark.png`）；验证后删除临时 XL 并恢复桌面三个原有组件（L/M/S），XL/L 恢复 Smart/自动，主题恢复浅色。
  - 小组件刷新：`ClassFlowViewModel.updateSettings` 立即触发 `WidgetDataManager.triggerWidgetUpdate`；所有四类 Glance 组件在 `provideContent` 中监听 `NextClassWidgetRefresh.revision` 并重新读取 SettingsManager/WidgetDataManager，修复切换深浅色后今日/周课表/巨幕周表仍停留旧主题（实测切换后三个桌面组件同步刷新）。
  - 手机端小组件适配：2×2/4×2 缩放因子下限放宽（0.84×/0.78×）以便小尺寸不撑破；今日 4×2 按可用高度限制行数（≥165dp 3 行、≥122dp 2 行、否则 1 行）；周课表 (L) 窄宽 (<288dp) 使用紧凑头/周条（42dp、较小日期徽章）与紧凑行字号。
- **通知剩余分区**：新增 `ReminderModels.kt`（`ReminderCategory`/`PlannedReminder`/`ReminderOptions`/`ReminderSnooze`）、`ReminderSettings.kt`（`ReminderSettingsSnapshot`/`ReminderPreferences`/`ReminderSounds` 系统铃声目录与试听）；重写 `ReminderPlan.kt`：课程课前+准点二次提醒、日程开关/默认提前兜底（`reminderConfigured != true`）/全天 `allDayHour:allDayMinute` 触发与全日偏移、待办（StudyTask + 日程任务）截止/仅日期提醒、未来 7 天每日早间摘要（课程/日程/待办计数+首项文案）与课程/日程最大条数限制；`ReminderScheduler.kt`：按 heads-up×声音生成稳定 v3 渠道（可静音）、`NotificationCompat.BigTextStyle` 正文、稍后 5/10 分钟+查看动作、`ReminderActionReceiver` 贪睡调度与 `snoozed_reminders` 保留/到期清理、点击 extras `open_tab` 路由（MainActivity 解析到课程/日程/学习 tab）、测试通知显示当前提示音、`sendPreviewReminder` 预览提醒、`pendingAlerts` 含分类统计；`ClassFlowApplication` 监听 `study_tasks_json` 触发重排。`NotificationsSettingsPage` 新增“日程与待办”“每日早间摘要”两卡、课程“上课准点二次提醒”、提示音选择 Dialog、分类队列统计与“预览提醒”按钮。新增 `Build86NotificationParityTest` 与 `ReminderPlanTest` 扩展覆盖课程准点/默认日程/全天/待办/摘要/贪睡/声音渠道键。
- **专注通知平板适配**：新增 `FocusNotificationController.kt`（纯 `FocusNotificationPlan` + 常驻通知 + `FocusActionReceiver` 暂停/继续/结算 + `FocusCompletionReceiver` 完成兜底闹钟 + 会话持久化 `classflow_focus_session`）；常驻通知使用系统 chronometer 显示倒计时/正向计时（不每秒 notify），带暂停/继续/结算动作并支持从通知栏切回学习页；完成后发“专注完成：<标题>”通知（系统提示音渠道）；ViewModel 统一同步状态并恢复会话，`StudyScreen` 移除页面绑定旧通知；新增 `ui/components/FocusTopBar.kt` 应用内顶部玻璃专注条（计时/状态/标题/暂停继续/结算，仅叶子重组）对应 mac 菜单栏伴侣，挂在 `MainScreenHost` 根浮层。真机验证：开始专注后课程页顶部条显示 24:55/专注中/自由专注并带暂停/停止按钮，通知栏出现“专注中·自由专注·24:52”常驻通知（带进度计时器与动作），结算后顶部条与通知消失。验证期间新增 1 条 3 分钟测试专注记录（原 1 条→2 条）。
- **深色与设置复验**：真机切换深色后截图核对主课表、日程、学习（专注时钟/统计）、全部 6 个设置标签（通用/AI/日历/通知/云同步/关于）、快捷六宫格、课表外观、事项管理，配色与层级正常；验证结束恢复浅色与专注常驻通知关闭。
- **测试/构建/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease` 成功，app **179** + adapter **2** 全绿（新增/扩展 NextClass、ReminderPlan、Build86NotificationParityTest）；`dist/ClassFlow-Android-1.2.0-build86-preview.apk`（14,738,315 字节，SHA-256 `96532502d7e076f30d83a291f40f07e522a52a560982047586b7b6cd01df1b40`）及 `.sha256`，保留 build 85 及更早产物，`dist/SHA256SUMS.txt` 已追加；versionCode 86 / versionName 1.2.0；未 commit/push/发布 GitHub Release。
- **限制**：[UNVERIFIED] 手机端小组件实机（无手机设备/仅代码自适应）、其余编辑弹窗的深色逐屏截图、通知在锁屏/后台/force-stop 下的实际送达与贪睡回执、云端同步实连（校园网 captive portal）、竖屏/分屏/大字体；专注记录测试新增 1 条 3 分钟记录待用户自行清理。

### 2026-12-21 第二十轮 表单与设置细节对照精修（build 88 本地预览）

- **课程添加/编辑弹窗**：`CourseAddDialog`/`CourseEditDialog` 表单底色对齐 mac 表单位：页面 `#ECECEC`、卡片 `#FCFCFC`、头部白底且高度 52dp；基础信息行纵向内边距 12dp；时段卡片内边距 14dp、元素间距 12dp；卡片/控件边框浅化为 `#E2E2E7`；占位符文字改用 `#8E8E93`（outline）；教室/教师图标改为 Outlined；保持宽屏有效宽度 500dp、最大高度 600dp。
- **周次矩阵**：`WeekMatrixPicker` 面板改近白半透明底（浅色 `White 0.6`）、预设胶囊白底细边并调为 9×4.5dp、面板内边距 12dp、区块间距 10dp，对齐 mac `WeekMatrixPickerView`。
- **课表外观**：开关改用设置页同款紧凑缩放 `SettingsSwitch`，行高回到 44dp（原 Material 默认开关使行高约 54dp）；头部白底；表头颜色由纯色块改为 macOS ColorPicker 风格双层边框色井（外框+白环+色块）。
- **新建/编辑课表与时间表编辑**：`FormHeader` 白底 54dp、`ManageSemestersDialog` 头部白底；开学日期改为带边框日期控件 + 双箭头图标；周数步进器改为白底一行双箭头控件并恢复 14sp 主文字；编辑弹窗（时间表/课程）头部白底 52dp；`TimetableProfilesDialog` 页面底色改 `#ECECEC`、时长选择双箭头、开关改紧凑样式；保留 mac 等比窗口尺寸（列表 480、编辑 480、课表管理 600×440、新建课表 440×340、外观 520×680）。
- **粘贴 JSON / 导入预览**：粘贴 JSON 页底 `#ECECEC`、头部白底、编辑区 `#FCFCFC`，禁用态“解析并导入”改为白底描边 + 主文字色（对齐 mac）；导入预览弹窗宽度修正为 480dp（`522×0.92`）并使用相同页面/卡片色。
- **新建日程默认值**：默认时间模式恢复为 mac 的“按作息节次”（此前新事件默认“按具体时间”），新建日程显示“节次范围”，编辑既有事件按 `timeMode` 正确恢复。
- **最近专注记录图标**：`FocusRecordIcon` 改为 SF Symbol `clock.badge.checkmark.fill` 同款实心时钟盘 + 镂空指针 + 分离勾选徽章，并修复深色模式下徽章镂空环使用 #2C2C2E 导致的色差（改用行底 #1E1E1E）。
- **构建/真机验证**：`:app:assembleRelease` 成功（compileReleaseKotlin + lintVitalRelease），未重跑全量单元测试（上一轮 app 179 + adapter 2 全绿保持，build 88 改动均为 UI/默认可视参数且已在真机核对）；直接安装覆盖 Y900（versionCode 88）。真机截图核对：课程添加、新建日程（默认节次范围/红色预设）、课表外观（紧凑开关/白底头部/色井）、时间表编辑（白底/紧凑开关/页面底色）、新建课表（白底头部/日期边框控件/周数步进器）、粘贴 JSON（页底/禁用按钮）、学习页最近专注记录（实心时钟+勾选徽章）。验证结束恢复浅色主题、主界面课程 Tab 周视图，未改动用户数据/设置/桌面小组件。
- **产物**：`dist/ClassFlow-Android-1.2.0-build88-preview.apk`（14,738,315 字节，SHA-256 `452002719b9782722ad2bb2c8c584713d0dc9e80d85dedc5c6ab3aca2baa98ee`）及 `.sha256`；保留 build 87 及更早产物，`dist/SHA256SUMS.txt` 追加 build 88；versionCode 88 / versionName 1.2.0。
- **限制**：[UNVERIFIED] 上述改动弹窗的深色逐屏截图、导入预览弹窗真机截图（需实际 .classflow 文件）、竖屏/分屏/大字体/IME、手机端小组件、通知后台送达与云同步实连；未 commit/push/发布 GitHub Release。

### 2026-12-21 第二十一轮 设置表单排版与导入预览校准（build 89–90 本地预览）

- **设置表单分组标题**：对照 macOS 设置截图与源码，SwiftUI Form 承载的 AI / 日历 / 通知 / 云同步四页分组标题为黑色粗体（约 14sp），通用页自定义分组标题才是 13sp 次级灰。`MacSettingsDialog.SettingsSectionHeader` 读取 `LocalSettingsFormMode`：表单分类用 14sp Bold + `textPrimary`，通用/备份保持 13sp SemiBold + `textSecondary`；真机核对 AI、日历、通知、云同步四页标题与 mac 22–25 截图一致。
- **设置输入框**：`settingsPaletteFor(light).fieldBg` 从纯白改为透明，浅色表单输入框与 `#F2F2F2` 卡片同底、保留 14% 主文字描边（实拍 mac 22/25 输入框填充与卡片同为 242–243 灰阶）；真机核对 AI 页 Tunnel ID / 运行密钥输入框与 mac 22 一致。
- **关于页**：应用图标 64dp→68dp，对应 mac `frame(width: 68, height: 68)`（真机 About 页 Build 90 / Android 17 · LENOVO TB711FU 正常）。
- **导入预览**：`ImportPreviewDialog` 概览行固定 17dp 高、13sp 文字 16sp 行高、分隔线 0.5dp（此前行距约 36dp，使“合并导入”说明被底栏遮挡）；修正后 6 行行距 33.7dp 接近 mac 33.6pt，合并导入卡片说明完整显示。用脚本生成合法 v2 测试包（1 学期 / 2 课程 / 1 同名冲突 / 0 日程 / 0 例外）经系统文件选择器在真机打开，导入预览页显示正确（包含学期/课程总数/新增课程/同名冲突/日程/例外与合并策略），未点确认导入、未改动用户数据，测试文件已从设备删除（`/sdcard/Download/classflow_preview_test.classflow`）。
- **深色复验**：真机切换深色核对课程添加弹窗（页面 `#1C1C1E` / 头部与卡片 `#2C2C2E` / 文本与占位符可读）与课表外观（头部/卡片、紧凑开关、色井、皮肤深色预设）正常；验证后恢复浅色主题与课程 Tab 周视图（未修改用户数据/设置/桌面小组件）。
- **构建/真机验证**：`:app:assembleRelease` 成功并直接安装覆盖 Y900（versionCode 90）；本轮未运行/重跑单元测试（改动仅为设置样式、图标尺寸、导入预览行高/分隔线等 UI 参数；上一轮 app 179 + adapter 2 全绿保持）。
- **产物**：`dist/ClassFlow-Android-1.2.0-build90-preview.apk`（14,738,315 字节，SHA-256 `72b1e229b612819372b577ad47dfc618ed1355fd083773bc90ab6759c47b1c89`）及 `.sha256`；保留 build 88 及更早产物，`dist/SHA256SUMS.txt` 追加 build 90；versionCode 90 / versionName 1.2.0。build 89 为本地中间版本（已安装验证、不单独打包）。
- **限制**：[UNVERIFIED] 设置表单四页在深色的逐屏截图、导入预览深色截图、竖屏/分屏/大字体/IME、手机端小组件、通知后台送达与云同步实连；未 commit/push/发布 GitHub Release。

### 2026-12-21 第二十一轮补充复验（build 90，深色与自由窗口/分屏宽度）

- **深色复验**：真机切深色截图核对设置表单四页（AI / 日历 / 通知 / 云同步）：页底 #2A2A2A、卡片 #262626、14sp 粗体白色分组标题、透明输入框 + 白色 12% 描边、开关与状态色均正常；用同一临时 `.classflow` 文件打开深色导入预览：头部 #2C2C2E、页面 #1C1C1E、卡片刻度与选中策略边框可读，底部操作栏正常。取消未导入，临时文件已删除；随后恢复浅色。
- **窗口自由缩放 / 类分屏宽度复验**（使用 `am start --windowingMode 5` + `am task resize` 仅调整本应用任务窗口，不修改 `wm size/density`、不改系统设置或字体缩放；测试后 `am force-stop` 重建全屏任务）：
  - 约 653×780dp（Medium 竖屏类）：自动切换左侧 NavigationRail，偏好设置 530dp 弹窗完整显示、六个分类标签全部可见，课程添加 500dp 弹窗正常排版与滚动。
  - 430×700dp（Compact 窄窗/手机类）：自动切换底部 3 项导航，事项管理（394dp 宽）、添加课程（404dp 宽）、偏好设置（398dp 宽，标签横向滚动）均自适应无溢出；设置表单行在窄宽下自动上下堆叠。
  - 复验后恢复全屏 1280×853dp（`Task #70 mode=fullscreen`）、浅色主题、第 17 周课程周视图；未修改用户数据与桌面小组件。
- **已知限制**：Compact 宽度（430dp）下的周课表 7 日网格列宽仅 ~50dp，课程/日程卡文字换行较密；平板横屏全屏与 Medium 宽度不受影响。大字体缩放（font_scale）因需修改系统全局设置，未在真机改动，仅由 `AdaptiveLayoutTest` 覆盖窗口分类阈值逻辑，真机 `[UNVERIFIED]`。

### 2026-12-21 第二十二轮 小组件源码对齐与设置输入框（build 91 本地预览）

- **今日 (M) 小组件**：对照 macOS `TodayClassesWidgetView`：星期改用 `星期X`（`weekdayFullChineseName`），不再用 `周X`；日期行拆为 11.5sp Bold 主文字 + 10.5sp Medium 次级月份；左侧日期列宽度从 27% 收敛到 24%（clamp 72–108dp），接近 mac 86pt/360pt 比例。应用内 `TodayWidgetPreview` 同步拆分样式。
- **小程序文案/范围**：M 组件与预览「+ 后续还有 N 节课 / N 项」、L 组件与预览「N 节课 / N 项日程」与 mac 区分；`weekRange` 统一为 `12/21 – 12/27`（补空格），覆盖 Glance L/XL 与预览。
- **小组件时间轴**：`WeekTimelineBoard` 新增 `dense`：Large 与 XL Smart 右栏用 23dp 轴宽/两位小时（08）/8sp Medium 等宽右对齐；XL 全宽用 33dp/HH:mm/8.5sp Medium 等宽右对齐（原统一 31dp/7sp 常规体左对齐）。
- **小组件设置预览**：应用内预览按 macOS `WidgetSettingsTab` 真实框恢复尺寸——S 164×164、M 344×164、L 344×344、XL 560×274（原 M 372、L 372×280、XL 488×290）；预览舞台水平内边距 12→4dp 以容纳 560dp；L 预览头部 12.5/8.5sp、徽章 8.5sp、后续文案 9.5sp；XL Smart 头部 12/9/9.5sp、后续 9sp；今日预览 12dp 内边距、86dp 左列、星期/月拆分及后续 9sp。
- **偏好设置输入框**：`SettingsCompactTextField` framed 高度 28→22dp、圆角 7→6dp、宽 240→250dp、行高 34→31dp，对照 mac `.roundedBorder` 控件（实测 mac 字段约 20.5×249.5pt、行距 31pt）。
- **真机验证**（`HA2KJP88`，build 91，直接安装覆盖）：AI 设置输入框；小组件设置四类预览（S/M/L/XL，L 方形 344、XL 560 宽正常容纳）；桌面现有 4 个小组件（L Smart、M 今日、S 下节、XL focusedGrid）实机截图核对：M 显示“星期一 12月”、日期列收窄，L/XL 范围带空格、XL 时间轴刻度更大且右对齐。
- **构建/产物**：`:app:assembleRelease` 成功；`:app:compileDebugKotlin` 通过；本轮 UI/布局参数调整未重跑单元测试（上一轮 app 179 + adapter 2 全绿保持）。`dist/ClassFlow-Android-1.2.0-build91-preview.apk`（14,754,699 字节，SHA-256 `cb169057d1154fd25d2822cc6a63d3fbfca9999338ca678ae6284735183eef99`）及 `.sha256`，保留 build 90 及更早产物，`dist/SHA256SUMS.txt` 已追加；versionCode 91 / versionName 1.2.0；未 commit/push/发布。验证后恢复应用前台浅色第 17 周课程周视图；未修改桌面小组件布局/设置与用户数据。
- **限制**：[UNVERIFIED] 桌面 XL Smart（当前设备仍为聚焦周表）真实小组件再截图、深色小组件实测本轮、竖屏/分屏/大字体/IME、手机端小组件、通知后台送达、云同步实连；`build 90` 的大字体缩放与环境限制项不变。


### 2026-12-21 第二十三轮 CachyOS build 131–133、上游 macOS build 61 合并与三端发布

- **CachyOS build 131**：拆分周课表 (L) / 巨幕周表 (XL) 的显示模式与时间轴独立设置（`AppSettings` 新字段、pc v2 IPC、plasmoid 独立解析、独立设置卡片与旧配置继承迁移），GUI 67/67 + Headless 46/46、隔离 CLI/IPC 验证通过。
- **CachyOS build 132**：plasmoid 通过 FolderListModel 监听 `~/.local/share/classflow/database.json`（300ms 防抖 + 刷新排队）并保留 5 分钟兜底，写入数据库/设置后桌面组件即时刷新；GUI 67/67 + Headless 46/46、离屏渲染验证。
- **CachyOS build 133**：移植 macOS build 61 Core 修复（`PomodoroTask.updatedAt` 与字段级任务合并、完成/专注统计单调保护与课程绑定补全；WeekPattern 规范化、`canMergeOverlappingSchedules` 双重约束、课程 UPDATE 字段合并、pomodoroRecord DELETE 墓碑；ScheduleMutation 空 futureWeeks、TaskRecurrence 前缀日期、ICS 参数解析/单遍反转义；peer 修订读取失败保留游标重试、S3 分页保护）。GUI CTest **78/78**、Headless **57/57**、`qmllint` 通过；本机已安装 `1.2.0-133`。
- **Android build 30–91**：按 macOS 48 屏逐个对齐平板 UI/弹层/表单/设置/小组件/学习统计并重构为自适应壳 + 领域分页结构；四类 Glance 小组件（S/M/L/XL）、通知全部分区与专注常驻通知/顶部条、Keystore 凭据、导入预览与 Core 语义 Kotlin 对齐。最终 **app 182 + hyperos-adapter 2** 单元测试通过，`:app:assembleRelease` 构建并在联想 Y900 11（TB711FU，Android 17/SDK 37，ZUXOS 2.5.11.118）真机安装截图核对（横屏主界面/偏好设置七页/编辑弹层/学习统计/通知布局/四类组件预览与桌面组件/导入预览浅深色）；`dist/ClassFlow-Android-1.2.0-build91-preview.apk`（SHA-256 `cb169057d1154fd25d2822cc6a63d3fbfca9999338ca678ae6284735183eef99`）与 `docs/showcase/android-2026-12-20/` 随仓库归档。
- **发布**：合并上游 macOS build 61 后推送 `main` 并更新 GitHub Release `v1.2.0`，上传 Android build 91、CachyOS build 133 与对应校验文件，保留 macOS build 61 与历史附件；限制项见 `RELEASE_NOTES_v1.2.0.md` 与 `docs/ANDROID_MACOS_PARITY.md` 的 `[UNVERIFIED]` 标注。

### 2026-12-21 第二十四轮 窄窗周课表横向滚动（build 92 本地预览）

- **问题**：Compact 430×700dp 自由窗口中周课表 7 日等分导致每列约 47dp，课程标题被压成每行 2 字并截断。
- **修复**：新增 `ui/timetable/WeekGridColumns.kt`（`computeWeekGridColumns` 最少列宽 88dp×字体缩放；宽度充足保持满铺）；`WakeUpDayHeaderRow` / `AllDayEventsRow` / `TimetableCanvas` 共享 `ScrollState` 与列宽，横向滚动时表头与网格同步、节次轴固定；网格可滚动时关闭整周左右滑动手势，顶部箭头仍可切周。
- **真机验证（Y900 `HA2KJP88`，build 92，直接安装覆盖）**：430×700dp 与 653×780dp 自由窗口（`am task resize`，未改系统设置）下卡片可读、横向滚动只滚动网格且周次不变；恢复 1280×853dp 全屏正常；课程/日程详情 Popover 锚定正常；新建课程弹窗标题聚焦候选弹层正常、未保存退出；截图见 `docs/showcase/android-build92/`。
- **测试/产物**：新增 `WeekGridColumnsTest` 5 项通过（仅定向运行，未重跑全量）；`:app:assembleRelease` 成功；`dist/ClassFlow-Android-1.2.0-build92-preview.apk`（14,754,699 字节，SHA-256 `0e42dbf486195714900d3b7b240c252eb7ed88b437417e7f2f4b05e4c026f53e`）及 `.sha256`，保留 build 91 及更早产物；本地未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 系统大字体 font_scale、真实竖屏 853×1280dp、软键盘（设备未渲染软键盘）、Android 手机真机与手机端小组件重做。

### 2026-12-21 第二十五轮 深度代码/UI 审计、隐藏 Bug 修复与性能优化（build 93 本地预览）

- **数据与 Core 对齐**：新增 `WeekPatternRules`/`SyncMergeRules`；移除 `deserializeCourses` 伪造 1..16 周的回退并让 ALL/ODD/EVEN 按 Swift 语义只受起止周约束、CUSTOM 使用显式周次；`calculateCurrentWeek/calculateDateString` 改 LocalDate 民用日计算（跨 DST 安全，支持学期时区）；`TaskRecurrence` 重写为起止锚点优先、customDays/customWeeks 生效、终止次数递减、稳定 SHA-256 后继 UUID、due 时间后缀保留；异常查找/调课大小写不敏感并替换同一 occurrence 旧异常；`StudyTask` 增加 `updatedAt` 并在新增/编辑/完成/专注进度写入，FocusRecord 兼容 Swift 参考日期数值；优先级中文/英文互认；`Semester` 删除时为课程/课表/日程/待办/例外写墓碑并清理活动专注目标。
- **备份/导入导出**：`.classflow` 导入 strict 解码并校验 manifest 各计数；ICS 导入按课程分组推导周次、识别全天/跨天/RRULE、按学期时区转换、保留日程并修复日程 semesterId；ICS 导出补 VALARM；新增 `OpenFormatCourseImporter`（AISchedule/WakeUp/数组）替换粘贴 JSON 旧解析；导入清除被恢复 ID 墓碑；导出/导入文件 IO 移至协程。
- **同步**：`FullSyncManager` 持久化 peer manifest 游标、仅读取推进的快照、同步/强制拉取 mutex 串行、合并前重载本地编辑、强制拉取验证快照后再提交且不提前清空墓碑、检查云端发布结果；同 UUID 课表原位更新、字段级课程/日程合并（保留本地 legacy 提醒意图与排除日期）、重叠合并对齐 Build 61 `canMergeOverlappingSchedules`；任务字段级合并与进度单调；WebDAV 逐级 MKCOL + PUT 重试；S3 RFC3986 canonical URI + list pagination；Settings 安全存储失败不再回退明文、迁移 commit 成功才删旧明文、设备 ID 同步创建。
- **通知/日历/专注/小组件**：`ReminderPlan` 动态窗口与多日事件首日去重；`ReminderScheduler` 倒计时状态在上下课边界/午夜动态刷新并在 deliver 后 rearm；通知设置 pendingAlerts 移出主线程；ReminderSounds cursor 关闭；`CalendarSyncRules` + 稳定映射键/按学期隔离/时区 epoch/内容哈希/提醒更新/null 插入保护；FocusTimer 默认 0 番茄、完成状态外部去重、1Hz 不写盘/不重复设闹钟、墙钟补 tick、恢复不复活过期状态；WidgetData 增加数据指纹缓存失效、过滤已停/幽灵实例、fullDay 06:00–24:00 动态起点、Glance 子项 ≤10 分块、活跃学期过滤。
- **UI/状态**：Manifest `singleTop` + `configChanges` 防通知/小组件点击重复 Activity 与旋转丢弹层；`handleIntent` 无 tab extra 不重置页面；`LocalMacPopoverAnchor` 包住全部弹层/菜单；`MacSettingsDialog` 返回键备份子页先回通用；日程页按来源区分新建日程/待办并移除假课程；课程编辑保留周次模式/起止周，表单时间模式按 `time`/`sections` 识别，槽位节次钳制到真实节次；`DateTicker` 跨午夜刷新今天/周次，课表/日程/统计接入；导入预览概览行可换行、时间表弹窗高度按屏幕限制、课程详情 Popover 限高滚动；壁纸文件唯一命名/旧文件清理/亮度缓存/IO 解码；设置持久化 250ms 防抖并在 onCleared flush；同步凭据 350ms 防抖+销毁 flush。
- **验证/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` app **202** + adapter **2** 全部通过（新增 CoreAuditRegressionTest 6、ImportAuditRegressionTest 4、SyncAuditRegressionTest 5 等）；`:app:assembleRelease` 成功并安装 Y900（versionCode 93）；真机核对主课表/日程/学习/设置/快捷菜单锚定/桌面小组件正常、无 crash；`dist/ClassFlow-Android-1.2.0-build93-preview.apk`（14,803,871 字节，SHA-256 `e65be42c8c06e76f71efa16f4fd0e9db3d7f66c465e8967bf293365d3272bd7f`）及 `.sha256`；截图 `docs/showcase/android-build93/`。本地未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实系统日历写入/提醒、真实 BYOC 云同步往返/多设备游标、ChatGPT 隧道云端、锁屏/Doze 通知送达与倒计时边界、系统大字体/真实竖屏、手机端小组件；重写后的 `ChatGPTService` 前台通知重复请求场景未做真机重复触发验收。

### 2026-12-21 第二十六轮 第二轮深度审计与优化（build 94 本地预览）

- **核心/同步**：新增 `JsonExtensions.kt` 消除 Android `org.json` 将显式 null 读成 `"null"`；`CourseDataManager` 各列表解码改为逐元素跳过坏条目（非严格）且 strict 仍抛错；同步 UUID 比较忽略大小写并去重学期/例外/专注记录；强制拉取保留本地 `excludedDates`；sync/force-pull 发布 re-publish 写入逐项检查、发布失败或同步期间本地数据变化时不覆盖本地编辑并推进序列防同序号滞留；任务 `targetMinutes` 缺省 45、`createdAt` 持久化并参与合并（min）与重复锚点；`TaskRecurrence` count 缺省终止；频率别名兼容 weekdays/workdays 且未知值保留。
- **导入导出**：`.classflow` ZIP 累计解压上限计入当前条目并跳过未使用条目；ICS 导入识别 macOS 导出 `教师/周次` 描述、展开课程 RRULE、普通事件使用稳定 UUID（`ensureValidUuid`）。
- **系统日历/通知/专注/组件**：CalendarContract 全天事件使用 UTC 零点→次日零点；映射与内容哈希加入 `calendarId`，目标日历改名时迁移旧事件；倒计时边界改用独立 Alarm 只更新倒计时并精确调度，不再触发全量 rearm；提醒预览 snooze 不写真实队列；提醒点击解析 `reminder_key/source_id/event_date` 定位周次并打开对应实例详情；专注会话持久化 `savedAtEpochMs/sessionId` 恢复时按墙钟校正，完成闹钟与常驻通知开关解耦，外部完成结果持久化并按 taskId/sessionId 幂等消费，`startForTask` 沿用当前模式/时长且休息中跳过休息；小组件 ISO 日期改用 `LocalDate`。
- **UI/性能/构建**：顶栏备份导出补传 schedules；设置页导出/导入移出主线程；导出临时文件 + `rememberSaveable` 路径防 Activity 重建丢文件；节次编辑同步 ViewModel；日视图表头横向滚动；学习统计指标按快照刷新；关闭学习模块隐藏详情专注入口；壁纸亮度异步/缓存；弹层锚点坐标改 ConcurrentHashMap 并限长；学期管理统计/节次维护预览异步；release 启用 R8 + 资源裁剪（`isMinifyEnabled/isShrinkResources`，APK 约 3.8MB）。
- **验证/产物**：app **215** + adapter **2** 单元测试通过；`:app:assembleRelease` 成功（versionCode 94）；Y900 安装 build 94 主界面/桌面小组件显示正常、crash buffer 为空；`dist/ClassFlow-Android-1.2.0-build94-preview.apk`（3,779,421 字节，SHA-256 `29e12a6a47db99810d117d3d3edb1a3fac18a14d4b4ff190fdb1f9e3b45a3d58`）及 `.sha256`，`dist/SHA256SUMS.txt` 已追加；本地未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实 BYOC 云同步/系统日历写入、锁屏/Doze 完成闹钟与倒计时边界、提醒深链各类型、系统大字体/竖屏/分屏、手机端小组件；跨多日全天日程仍按每日实例写入系统日历；触摸目标 48dp 与紧凑固定高度控件仍需逐页真机回归。

### 2026-12-22 第二十七轮 CachyOS 跨端审计落地与逐页验收（build 95–96 本地预览）

- **跨端审计 9 项**：`THIS_AND_FUTURE` 删除改走 `ScheduleMutationCoordinator.truncateBefore` 并规范化 ALL/ODD/EVEN/CUSTOM 周模式；课程/课表/日程删除与截断清理关联 exceptions 并写墓碑，新增例外去重覆盖；`StudyTask.targetMinutes` 改可空以保留显式 45 的同步优先级；专注新建任务写 `updatedAt`；S3 XML 实体单遍解码支持数字实体；历史取消清理频次归一化；小组件设置预览改读 `peekWidgetData` 只读缓存并在 IO 协程构建、移除示例数据回退及组合期快照写入；旧 `FullSyncBundle` 保留周次边界/自定义时间且 pattern 大小写不敏感；`TaskRecurrence` 空白 due 返回 null 且后继使用新时间戳；`ReminderPlan` 重叠判定补节次时间/节次范围回退。
- **逐页验收**：Y900 真机逐页检查主课表周/日、日程、学习（专注/统计/最近记录）、偏好设置六标签（含通知滚动）、快捷菜单、课表外观、时间表、事项管理三 Tab、周次 Popover、添加课程/日程、课程详情 Popover、导出菜单、小组件设置四类实时预览；发现并修复偏好设置切换标签滚动位置残留（`MacSettingsDialog` 的 `contentScrollState` 在 category/backup 变化时 `scrollTo(0)`），build 96 复验通过。
- **验证/产物**：app **222** + adapter **2** 单元测试通过；`:app:assembleRelease` 成功（versionCode 96）；Y900 安装 build 96 无 crash；`dist/ClassFlow-Android-1.2.0-build96-preview.apk`（3,779,421 字节，SHA-256 `5b14b3163f36befa70fd363b9a4ece1ed796eca0aa2f62f2ec5a0b28e2887907`）及 `.sha256`，build 94/95 保留，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实云同步/系统日历/锁屏 Doze/竖屏分屏/大字体/手机端小组件；跨多日全天系统日历仍按每日实例；触控 48dp 与紧凑固定高度控件待逐项调整。

### 2026-12-22 第二十八轮 第三轮深度审计、后台通知/组件修复与平板自适应精修（build 97 本地预览）

- **后台通知/专注/日历/组件**：修复 `ReminderReceiver` 未转发 `ACTION_COUNTDOWN_BOUNDARY`、倒计时绝对时间/DST、专注完成 Alarm 重启/改时区重排与早到重定、无 ViewModel 结算丢失分钟数（`settle()` + 待消费完成）、完成/冷启动残留常驻通知、日历同步中断丢映射（`partialFailure` + 部分映射保存 + 提醒失败不阻断）、长历史重复日程按周 O(天数) 遍历（窗口化起始/终止）、Glance 密集 band 超 10 子节点（二层分块，最多 1000 band）、小组件深链自动切回课表、ChatGPT 失败态隐藏停止连接/新凭据不热生效（`ChatGPTConnection.running`）、MCP `untilDate` schema/归一化、通知深链多时段定位错实例（`occurrenceId/scheduleId`）、通知设置队列快照陈旧（可见期定时刷新）。
- **数据/备份/同步/耗电**：`StudyTask` 补齐 Swift 番茄字段与默认 50 分钟语义、合并单调与重复后继墓碑处理；`.classflow` 可选扩展四条目独立 checksum（仅调用方提供时写入，核心六条目保持兼容）、导入校验声明一致；清空历史写墓碑；ICS 周次描述/课程默认 VALARM/解折叠元数据；同步 profile 同 ID peer 替换；legacy bundle 补 courseId；导入合并保留本地排除日期；移除明文 HTTP 并强制 https（回环例外）；dailyMinutes 由记录派生；widget 例外纳入日程 ID；导入大小上限；凭据 prefs 缓存+IO；`AppForeground` 门控全部前台 ticker 与专注 1Hz；多日全天日程合并写入 CalendarContract。
- **平板 UI**：课程详情 BottomSheet 滚动；日程/学习顶栏响应式两行与大字体收缩；时长预设横向滚动、自定义输入 48×36；时钟字号上限避免溢出 220dp 圆环；周次 Popover 72% 高度上限、快捷周格限 25 周并增至 36dp；编辑课表弹窗自适应高度、日期行可随字体增长；课表周滑动/滚动改用实测宽度。
- **验证/产物**：app **227** + adapter **2** 单元测试通过（新增 4 项回归）；`:app:assembleRelease` 成功（versionCode 97，R8，3,795,801 字节）；Y900 `HA2KJP88` 安装 build 97 冒烟主界面正常、无崩溃（未重拍 48 屏）；`dist/ClassFlow-Android-1.2.0-build97-preview.apk`（SHA-256 `101480f6e9c28aa0f5e7702001d18022e8de0b5dbf73c34d3dd5baa5d707b9a1`）及 `.sha256`，`dist/SHA256SUMS.txt` 已追加；本地未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实 BYOC/系统日历/ChatGPT 隧道/锁屏 Doze/大字体/竖屏分屏/软键盘；学期时区与设备时区混合语义保持现状；48dp 触控目标与部分紧凑固定高度未全量调整；日程/课表每分钟 ticker 整屏重组与列表 Lazy 化留待后续。

### 2026-12-22 第二十九轮 时区统一、局部刷新、触控目标与自由窗口/键盘复验（build 98 本地预览）

- **时区统一**：新增 `TimelineProjection.deviceTimeZoneId()`；周次计算（ViewModel/主界面/提醒倒计时/小组件/MCP/系统日历同步）统一设备本地时区，对齐 macOS `TimelineEngine(TimeZone.current)` 与 `Calendar.current`；`Semester.timeZone` 仅用于 ICS 导入导出与 `.classflow` 交换；修复设备时区与学期字段不一致时的周一/午夜偏差，新增 `schedulingUsesDeviceTimeZoneNotSemesterField`、`calendarSyncAllDaySpanMergesAcrossYearBoundary` 测试。
- **性能/重组**：课表当前时间线提取为 `CurrentTimeIndicator` 独立叶子；日程 Hero 分钟 ticker/选段移入 `heroSection` item；事项管理三 Tab 与学习目标下拉改 `LazyColumn` + 稳定 key；后台仍由 `AppForeground` 门控。
- **触控目标**：悬浮底部导航 48dp；FocusTopBar 按钮 48dp；日程/学习/课表/事项管理关键按钮与勾选 36–48dp 并按原 macOS 形态保留；七日条 44dp、学习自定义输入 48×40、事项操作 44dp、搜索 40dp、周数步进器 28×44dp。
- **真机复验（Y900 `HA2KJP88`）**：深色主课表/日程/学习正常；自由窗口 667×767dp 显示 NavigationRail、430×700dp 显示底部导航与两行顶栏，课表横向滚动；430dp 添加课程弹窗 + Sogou 软键盘弹出布局正常；移除自由窗口任务恢复全屏浅色，无 crash/ANR；未改系统设置/未保存测试数据；截图 `docs/showcase/android-build98/`（7 张）。
- **验证/产物**：app **229** + adapter **2** 单元测试通过；`:app:assembleRelease` 成功（versionCode 98，R8，3,795,801 字节）；`dist/ClassFlow-Android-1.2.0-build98-preview.apk`（SHA-256 `0360b42dbfa733678063efdffef15ce756f77b2254a8e66636257348b933483e`）及 `.sha256`，保留 build 97 等旧产物，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。
- **环境限制**：系统字体缩放/真实物理旋转竖屏（未修改系统全局设置）；真实 BYOC/系统日历写入/ChatGPT 隧道/锁屏 Doze；48 屏图库未全量重拍（沿用既有 48 屏 + 新 7 张）；密集设置表单与详情小胶囊保持 macOS 参考尺寸。

### 2026-12-22 第三十轮 竖屏导航改为底部胶囊（build 99 本地预览）

- **导航**：`AdaptiveLayout.usesNavigationRail = false`、`usesFloatingCapsule = windowClass != Compact`；删除 `AdaptiveRailShell` 与 NavigationRail 引用。平板竖屏/横屏/大竖屏统一使用横屏底部悬浮胶囊，仅 Compact 保留 Material 底栏。
- **表头**：`WakeUpHeaderView` 对 Medium 也使用两行表头（标题行 + 工具行右对齐），修复 667dp 竖屏自由窗口在 40dp 触控按钮下挤掉“设置与快捷功能”的问题。
- **真机复验（Y900 `HA2KJP88`，build 99 / versionCode 99）**：竖屏全屏与 667×890dp 自由窗口均无左侧栏、底部胶囊完整、周末 7 日在全屏竖屏完整显示、窄窗按 88dp 最小列宽横向滚动；移除自由窗口恢复全屏，无 crash/ANR；未改系统设置/数据；截图 `docs/showcase/android-build99/`。
- **验证/产物**：app **229** + adapter **2** 单元测试通过（AdaptiveLayoutTest 更新）；`:app:assembleRelease` 成功（versionCode 99，3,795,801 字节）；`dist/ClassFlow-Android-1.2.0-build99-preview.apk`（SHA-256 `38afef4cf93fee72df9d68ef8ea698453f4bdd8a6d639ca708f03aa0b1abd4fe`）及 `.sha256`，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。

### 2026-12-22 第三十一轮 双代理深度审计：数据/同步/通知/组件与 UI/状态恢复修复（build 100 本地预览）

- **专注/通知**：`FocusNotificationController` + `ClassFlowViewModel` 后台通知动作按墙钟补算后再 pause/settle（仅 `CMD_TOGGLE/CMD_SETTLE`，完成 alarm 不重复推进）；`FocusPendingCompletion.kind` 区分自动完成与手动 `settle`，修复通知结算后冷启动误进休息/多计番茄；`FocusNotificationController` 休息结束 alarm 清理常驻通知并通知 ViewModel `skipBreak`；`scheduleNotifications` 等价的提醒队列快照改用 `ReminderScheduler` rebuild 缓存的 `scheduled_alert_meta`（同时保留无缓存回退）；`NotificationsSettingsPage` 轮询与 `MainScreenHost` 周期自动同步加入 `AppForeground` 门控并保留上次同步间隔。四类 Glance Receiver 统一调用 `NextClassWidgetRefresh.request()`（合并进行中/排队刷新，移除 `super.onUpdate` 重复渲染）。
- **日程/导入/数据**：`ScheduleAddDialog` 兼容 `HH:mm`/ISO/日期时间统一解析（不重置 MCP/ICS 事件时间）、保留 `intervalWeeks`、全天结束日期联动/钳制、从所选周/日推导新建日期；Agenda 新建使用 `totalWeeks`；ICS 课程判定移除宽松“标题含课”规则；`StudyTask` 时间戳整秒 UTC；`.classflow` REPLACE 为保留课程内被替换 schedule 补墓碑，MERGE 保留旧 `dailyMinutes`；`readSnapshot` 合并 stored/derived 分钟；`FullSyncManager` 强制拉取空学期不覆盖本地/云端；`parseImportedSettings` 兼容 macOS 扁平设置并与当前设置合并；`reloadAllAsync()` 在 IO 读取快照并保留恢复周次；删除/切换/导入后同步 active 学期节次时间；`TimelineProjection` 非 CUSTOM 超起止周的 ghost 课程对齐 mac；系统日历同步哈希未变仍检查外部事件存在性并刷新提醒。
- **UI/性能/状态**：新增共享 `ui/theme/ContrastColors.kt`（WCAG gamma 2.4）并修正课表/日程前景色；状态栏图标与底部胶囊跟随 `isWallpaperDark`；Compact 底栏窗口去掉页面重复底部留白；StudyStatistics 热力图初始滚动当前周；PasteJSONImportDialog IO 解析 + 输入上限；MainActivity 通过 `onSaveInstanceState` 保留深链目标。
- **验证/产物**：`:app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest` app **238** + adapter **2** 全部通过（新增 `Build100AuditRegressionTest` 6 项、WCAG 测试 1 项）；`:app:assembleRelease` 成功（versionCode 100 / versionName 1.2.0，R8，3,812,185 字节）；Y900 `HA2KJP88` `adb install -r` 安装 build 100，竖屏全屏主课表/日程/学习切换无崩溃、无 ANR，截图核对主课表与日程 Hero 配色；`dist/ClassFlow-Android-1.2.0-build100-preview.apk`（SHA-256 `ac36116d48dbf6c66a6b609dd4708c9959d0ee6031252e97a8d81b146c8adce7`）及 `.sha256`，保留 build 99 及更早产物，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实 BYOC 云同步往返/系统日历写入/ChatGPT 隧道/锁屏 Doze/系统大字体/真实旋转/分屏/软键盘/手机端小组件；编辑弹窗表单草稿进程重建级恢复、Study/Agenda 任务列表彻底 LazyColumn 化、自定义壁纸下 Agenda/Study 页头文字对比度及全部小触控控件 48dp 化留待后续。

### 2026-12-22 第三十二轮 材质/日程页对齐 macOS 与第二轮双代理审计（build 101 本地预览）

- **材质/UI**：按 `WakeUpTabBar.swift`/`ClassFlowDesignSystem.swift` 重做底部胶囊（无白色 sheen 条；`regularMaterial` 近似色、发丝边、accent 14% 选中胶囊与 16×2.5 下划线，外 48dp/内 40dp 全胶囊圆角），清除 12 处 `glassSheenBrush` 叠层并把 `.material` 胶囊改平铺半透明 + 9%/12% 发丝边；`AgendaScreen` 顶栏统一 mac 顺序（日期 → 周选择 → 弹性空白 → 回到今日 → 七日条 → 新建），≥720dp 有效宽度单行，新增 `supportsWideTwoPane`（有效宽 ≥760dp）让 Y900 竖屏也显示课程/待办双栏；空态文案改“当前学期暂无待办任务”；壁纸采样改整图+scrim，header ink/胶囊/分段控件/系统栏图标按壁纸/容器亮度双向切换。
- **状态/性能/耗电/安全**：Manifest `configChanges` 加 `fontScale|locale|layoutDirection`；`SaveableStateHolder` 保留 Tab 筛选/滚动；Study/Agenda 任务 keyed rows；Study 统计热力图/环形/趋势/连续天数改民用日历步进修复 DST；JSON 导入支持至 16M 字符、大文本不进 `BasicTextField`、解析/落盘在 IO；`FocusTopBar` 改为 Shell 内容流顶部不遮挡页头；自动化 Store 与 `CourseDataManager` 共享锁+基线冲突检测；Glance Receiver `goAsync()`+统一合并刷新队列（含时钟广播），`saveAndUpdate` 不再递归触发；ChatGPTService 退避/快速 204 让步/保留启动失败状态；Keystore fail-closed 捕获与加密存储恢复、同步凭据内存镜像与 ChatGPT 草稿跨分类、设备迁移备份排除规则。
- **验证/产物**：app **238** + adapter **2**（240 项）JUnit 通过；`:app:assembleRelease` 成功（versionCode 101，R8，3,813,125 字节）；Y900 `HA2KJP88` 安装 build 101：横屏主课表/日程/学习 + 806×813dp 自由窗口竖屏日程（双栏/单行顶栏）截图核对，底部胶囊无白条/重影，FocusTopBar 顶部占用布局不拦截，无 FATAL/ANR；截图 `docs/showcase/android-build101/`；`dist/ClassFlow-Android-1.2.0-build101-preview.apk`（SHA-256 `66f2a9d33a99b25386e3a7c91432ee91727184b28099ea6059dc0005830ec294`）及 `.sha256`，`dist/SHA256SUMS.txt` 已追加；未 commit/push/发布。
- **限制**：`[UNVERIFIED]` 真实 BYOC/系统日历/ChatGPT 隧道/锁屏 Doze/系统字体缩放与语言切换/物理旋转/软键盘/手机端小组件；编辑表单进程级草稿与任务全量 LazyColumn 虚拟化、<48dp 紧凑控件热区扩展仍待后续。

### 2026-12-22 第三十三轮 工程项收尾：表单进程恢复、完整 LazyColumn 与 48dp 热区（build 102）

- **编辑表单**：新增 `ui/state/DraftSavers.kt` 与 `ScheduleDraftListSaver`；MainScreenHost 编辑弹窗开关/槽位/编辑对象/临时调课 occurrence 全部 `rememberSaveable`；`ScheduleAddDialog`/`CourseAddDialog`/`CourseEditDialog` 所有字段与 `ScheduleDraft` 行跨进程保存，进程重建后可继续编辑。
- **虚拟化**：新增 `SectionCardSegment` 分段卡片绘制；Study 外层改 `LazyColumn`（`FocusTaskListHeader`+`StudyTaskRowItem` 逐任务项），Agenda 课程/待办卡片改为逐项 `LazyColumn`（`DayCourseHeader`/`DayTasksHeader`+`AgendaCourseCard`/`TaskChecklistItem`），空态保持原整卡，卡片圆角/发丝边无接缝。
- **触控热区**：课程详情专注按钮/底部操作条、学习任务勾选/开始/删除/筛选分段、日程顶栏周箭头/周胶囊/回到今日/新建、待办勾选/筛选分段均保持 macOS 视觉尺寸并提供 48dp 命中区。
- **验证/产物**：240 项 JUnit 测试通过；R8 release 构建成功（versionCode 102，3,829,509 字节）；Y900 安装 build 102 冒烟横屏主课表/日程/学习/课程详情正常、无 FATAL/ANR；截图 `docs/showcase/android-build102/`；`dist/ClassFlow-Android-1.2.0-build102-preview.apk`（SHA-256 `e13ad6b945f40d35905af8911fc9f9eb30b1793171c917556375b8f2e09267d4`）；`dist/SHA256SUMS.txt` 补充 CachyOS 134–136、Android 92–102。本轮已按用户要求提交并推送 GitHub、更新 Release（详见下条说明）。
- **限制**：`[UNVERIFIED]` 外部网络/系统日历/Doze/系统字体与语言切换/物理旋转/软键盘/手机端小组件；偏好设置/外观/小组件/同步页的输入草稿不跨进程保存（课程/日程/待办核心编辑已保存）。

### 2026-12-22 第三十四轮 设置输入草稿跨进程持久化（build 103）

- **统一设置 flush**：`ClassFlowViewModel.flushSettings()` 立即保存防抖中的 `AppSettings`、刷新小组件并刷出同步凭据/`ChatGPT` 加密草稿；`MainActivity.onStop()` 与 `onCleared()` 调用，覆盖偏好设置、课表外观与小组件设置。
- **同步/ChatGPT/时间表表单**：`SettingsManager.flushCachedSyncCredentials` 将同步页内存草稿落在加密 prefs；`ChatGPTConnection` 新增加密 `connection_draft_json` 草稿读写/清理，AI 设置页恢复未保存 Tunnel/Key 输入并随 `onStop` 落盘；`TimetableProfilesDialog` 编辑目标与名称/时长/各节起止时间通过 `TimetableProfileDraftSaver`、`ProfileSectionDraftListSaver` 跨进程恢复。
- **验证/产物**：240 项 JUnit 通过；R8 release 构建成功（versionCode 103，3,829,509 字节）；Y900 安装 build 103，启动/页面切换无 FATAL/ANR；`dist/ClassFlow-Android-1.2.0-build103-preview.apk`（SHA-256 `1c4f1f6ab5f25dedab119d8db518e50728a327a3ab7c0db21da75c926a8dec22`）；`SHA256SUMS.txt` 追加并推送，Release 上传 build 103；截图沿用 `docs/showcase/android-build102/`（本轮无视觉变化）。
- **限制**：快捷菜单 WebDAV/S3 临时配置弹窗与其他瞬时校验提示不跨进程保留；外部网络/日历/Doze/字体缩放/旋转/软键盘/手机端小组件为 `[UNVERIFIED]`。

### 2026-12-22 第三十五轮 手机端统一悬浮胶囊与紧凑布局（build 104）

- **方向**：手机端统一悬浮胶囊、课表默认保持周视图、编辑类界面保留居中弹窗。
- **改动**：`usesFloatingCapsule` 固定 true，`AdaptiveAppShell` 移除 Compact Material 底栏，全尺寸统一悬浮胶囊并改用 `systemBars ∪ displayCutout` 安全区；日程 Compact 顶栏三行（日期/周切换/整宽 48dp 七日条）+ 短横屏两行分支 + 320dp/48dp 周次弹窗；学习页 16dp 页边距、整宽 48dp 子页签、Compact 待办行上下双层（标题两行、标签横滑、底行时长/操作/删除）、卡片 14dp、目标/时长/清空/辅助按钮 48dp 热区；课表顶栏切换/工具/周步进/周格/日期头 48dp，回到本周移至标题行；偏好设置分类/行/按钮/分段/输入框 48dp 与外观/时间表配置控件放大；日程/课程三个居中编辑弹窗包入 `BoxWithConstraints` + IME/导航/状态栏 inset 并按可用高度收缩。
- **验证/产物**：240 项 JUnit（app 238 + adapter 2）通过；R8 release 构建成功（versionCode 104 / versionName 1.2.0，3,813,125 字节）；`dist/ClassFlow-Android-1.2.0-build104-preview.apk`（SHA-256 `0103c1229e45c5075b07db8622cc6f6c05b4930fe7f8e9c80782b57a4a2c3b00`）与 `.sha256`、`dist/SHA256SUMS.txt` 已更新。
- **未完成/限制**：验证期间红米 K90 至尊版（`M332BF` / `96f15296`）从 USB 断开，`adb devices` 为空，build 104 未安装（手机仍为 build 25），手机端 UI 真机验收、竖屏/横屏/大字体/IME/深色/设置与编辑弹窗截图均为 `[UNVERIFIED]`；外部网络/系统日历/Doze/手机小组件仍 `[UNVERIFIED]`。本轮未 commit/push/发布。

### 2026-12-22 特别轮：Android 手机端弹窗统一/信息降噪 + CachyOS 弹窗统一（macOS 未改动）

- **用户要求**：所有弹出的窗口样式不统一，需要统一；macOS 端暂不改（无 Mac 难以验证），先改 CachyOS 与 Android，后续提交 GitHub 时注明；同时手机端“日程”“学习”板块信息杂乱需要降噪，并修正课程/日程周次选择弹窗宽度与左侧对齐。
- **Android（build 105）**：新增 `ClassFlowDialogChrome.kt` 统一弹窗框架/标题/胶囊按钮/确认框/选项框/表单框/下拉菜单；全部 `AlertDialog` 替换为统一确认/选项弹窗；所有自定义弹窗改为 14dp 圆角 + `windowBg` + 发丝边 + 8dp 手机边距，彻底去掉白色顶部条；手机课程详情改居中标准弹窗；删除未使用旧 `AppearanceSettingsDialog`；手机端组件页移除巨幕周表 (XL) 预览/设置/引导，并通过 `PackageManager` 在 `<600dp` 设备关闭 XL Receiver（平板保留）；周次弹窗统一 280dp、左缘对齐（实测文本左缘同为 `x=98`）；日程/学习页改为单层分隔卡片、精简标签与间距、学习专注卡缩小时钟（144dp/32sp）并去掉冗余文案。
- **CachyOS（build 137）**：新增 `SheetHeader.qml`/`EditorSheetHeader.qml`，全部弹窗改用 `SheetBackground { sheetColor: Theme.windowBg }` 与 0.18 遮罩、48px 标题、统一胶囊操作，移除白色顶栏与旧标题/底部按钮样式；`ConfirmDialog`、`ColorPickerDialog`、`DatePickerField` 日历、事项管理确认框、内嵌学期/时间表编辑弹窗一并统一；弹层圆角统一（菜单 12px/弹出面板 14px）。
- **CachyOS 对齐补丁（build 138）**：修正弹窗标题栏（20px 左边距）与正文 16/18/22/24px 内边距的 2–4px 错位：`CourseEditDialog`、`PasteJsonDialog`、`SemesterCreateDialog`、`SemesterManagerDialog`、`SemesterSectionsDialog`、`TimetableProfilesDialog` 正文/内嵌编辑列统一为 x=20、width=parent.width-40，`EditorSheetHeader` 取消文字视觉起点对齐 20px；GUI CTest 83/83 通过，`dist/classflow-1.2.0-138-x86_64.pkg.tar.zst`（SHA-256 `7fe2d0ce136f938d897f6ecb673ce06bd9c7557faa2b58fe823a49b6ce35d6e5`）已安装为 1.2.0-138。
- **CachyOS build 139 弹窗对齐补全**：修复 `ScrollView` 出现 12px 滚动条后 `availableWidth` 缩小导致卡片右缘比标题栏胶囊内缩 10–12px 的错位（`SettingsDialog`/`AppearanceDialog`/`WidgetDialog`/`TimetableProfilesDialog`/`SemesterSectionsDialog`/`CourseEditDialog`/`ScheduleItemDialog`/`SemesterManagerDialog` 内容宽度改绑 `scroll.width`）；恢复此前误删的 `openNewProfile()`/`openEditProfile()`，设置时间表铅笔编辑与新建恢复正常；隔离实例渲染截图实测外观/设置时间表左右对齐（25 raw px 内缩一致），编辑弹窗正常打开；GUI CTest 83/83，`dist/classflow-1.2.0-139-x86_64.pkg.tar.zst`（SHA-256 `f513109b3fbf636494feda7454a9552a6c45f99006b61cd5b0bfea7890b3faee`）已安装为 1.2.0-139。
- **CachyOS build 140 圆角边框覆盖修复**：用户截图确认偏好设置/设置时间表/课表外观顶部左右角存在 1px 台阶；根因为内容区 ScrollView 的方形 windowBg 背景（以及 ImportPreviewDialog 全幅背景）作为 contentItem 兄弟覆盖了 SheetBackground 的描边与圆角。已移除 `SettingsDialog`/`AppearanceDialog`/`TimetableProfilesDialog`/`CourseEditDialog`/`ScheduleItemDialog` 的 ScrollView 不透明背景与 `ImportPreviewDialog` 全幅背景；重渲染逐行核对 sheet 边缘全高一致；GUI CTest 83/83，`dist/classflow-1.2.0-140-x86_64.pkg.tar.zst`（SHA-256 `d983bde81e534f2f23b0c75dcd8d3ad0205f911572e5e42176f3ade124f309d0`）已安装为 1.2.0-140。
- **验证/产物**：
  - Android：`app 238 + adapter 2 = 240` 项单元测试通过；`:app:assembleRelease` 成功（versionCode 105 / 1.2.0，R8+LintVital，3,747,813 字节）；`dist/ClassFlow-Android-1.2.0-build105-preview.apk`（SHA-256 `510fbb8e9bab589f1c8eb4cc9ffcb71b17f02467759c1ade37c59772db35796e`）及 `.sha256`、`dist/SHA256SUMS.txt` 已更新。红米 K90 至尊版 `M332BF` / `96f15296` 通过隔离包 `org.classflow.preview`（debug 104 含全部 UI 改动）真机截图核对：设置时间表、桌面与通知中心小组件（3 项）、新建日程、偏好设置、课程/日程周次弹窗、日程页、学习页；旧 `org.classflow` build 25 数据未动。
  - CachyOS：`qmllint`、CMake 全量构建、offscreen GUI CTest **83/83** 通过；`dist/classflow-1.2.0-137-x86_64.pkg.tar.zst`（SHA-256 `545abf7f81285ef9765f68abcbe7b262e9fedbe6f2c66db25a202081d53fe236`）打包校验通过并 `sudo -n /usr/local/bin/classflow-update` 安装为 1.2.0-137；`dist/SHA256SUMS.txt` 已追加。
- **限制**：最终 Android release build105 未覆盖旧 `org.classflow` build25（签名不一致）；XL 小组件 Receiver 运行期禁用状态与其余未逐屏截图的弹窗、横屏物理旋转/大字体/IME/深色全量复测为 `[UNVERIFIED]`；CachyOS 未逐弹窗截图 `[UNVERIFIED]`；macOS 未改动（提交 GitHub 时注明）。本轮未 commit/push/发布 Release。

### 2026-12-22 第三十六轮 手机上课时间/日视图高亮 + 云同步设置合并（Android build 106 / CachyOS build 141；macOS 未改）

- **Android（build 106）**：`CourseCard` 解除手机 `showTimeInCard` 的 `!compactPhone` 屏蔽，紧凑卡片在 48dp 高度起显示开始时间并压缩标题行数避免挤出，宽屏保留完整起止时间；`TimetableCanvas` 单日视图不再绘制周视图的今日槽位透明底纹；`SyncSettingsPage` 将云同步服务、WebDAV/S3 字段、访问密钥、保存与连接测试合并到单张“云同步服务 (BYOC)”卡片。红米 K90 至尊版 `M332BF` / `96f15296` 的 `org.classflow.preview` build 106 覆盖安装（数据保留）并截图核对周视图时间、日视图无今日高亮、云同步单卡片；旧 `org.classflow` build 25 未动。发布包 `dist/ClassFlow-Android-1.2.0-build106-preview.apk`（3,731,429 字节，SHA-256 `519a3c120e026a913a244b44a769b56e92d07532d4660ce8093a2997b72a5324`）及 `.sha256`。
- **CachyOS（build 141）**：`SettingsSyncTab.qml` 合并为单张云同步服务卡片并移除独立“连接测试/服务配置”标题；`TimetableGridView.qml` 日视图取消今日列透明高亮/描边；同步更新 `test_platform_ui.cpp` 断言；相关 QML 加载测试通过，`dist/classflow-1.2.0-141-x86_64.pkg.tar.zst`（SHA-256 `2a152b48dc438f1fd8ebb5b5d8e04f3a482870c73b5c08474a8add7a5c79524e`）打包校验通过。`dist/SHA256SUMS.txt` 已更新。
- **边界**：macOS 端本轮未改（后续提交 GitHub 时注明）；未 commit/push/发布。

### 2026-12-22 第三十七轮 手机横屏课表顶栏对齐平板（Android build 107）

- **Android（build 107）**：`WakeUpHeaderView` 以 `screenWidthDp >= 840` 作为宽顶栏判定：横屏手机（约 853dp×394dp，窗口类被高度保护降为 Medium）改用与平板相同的单行标题+控件布局，移除 `< 本周 >` 内联步进器和 stackedHeader 两行分支；控件尺寸改为按 `phoneCompact` 取紧凑/平板规格，宽顶栏统一 104dp 周/日切换与 48dp 图标。真机 `cmd window user-rotation lock 1` 横屏截图核对后已恢复 `accelerometer_rotation=1/user_rotation=0/ROTATION_0`。`dist/ClassFlow-Android-1.2.0-build107-preview.apk`（3,731,429 字节，SHA-256 `0f2c49b112fb9b6e8ffafd9ac5e7341eb8002f257c9816c4d3b68a46f43de8ad`）与 `.sha256`、`dist/SHA256SUMS.txt` 已更新；未 commit/push/发布。

### 2026-12-23 第三十八轮 手机日视图字号、平板周/日切换与两端审计修复（Android build 108 / CachyOS build 142）

- **Android build 108**：`CourseCard(isSingleDayView)` 解除手机日视图 10.5sp 字号上限并恢复完整时间显示；`WeekDayViewSwitch` 重做成 macOS/CachyOS 风格的 48dp 触控 + 92×32dp 轨道 + 40×24dp 选中胶囊（Y900 11 build 108 截图确认）；`MainActivity.onStart/onStop` 直接把前后台状态同步给 ViewModel，`MainScreenHost` 自动同步循环检查前台状态；`updateFocusTimer` SavedStateHandle 差异写入+秒数 15 秒节流；`upsertScheduleFromEditor` UUID 轮换时迁移异常 scheduleId；`SyncSettingsPage` 清理陈旧保存/测试提示并在手机端将多端同步改为上下布局；`ClassFlowPillButton` 禁用态对比度与确认/选项弹窗滚动修复。产物 `dist/ClassFlow-Android-1.2.0-build108-preview.apk`（SHA-256 `1fab36f2fd13361278a8cee88f17df01298d18ab54ebffdaf37a60fcfce3ee5b`）已安装平板。手机端日视图字体真机复验 `[UNVERIFIED]`（当前无手机连接）。
- **CachyOS build 142**：同步设置操作行在 provider=none 时保持可见；周期任务后继 ID 去重；主窗口/托盘伴随弹窗显示主动刷新 live snapshot；2 项针对性 ctest 通过；`dist/classflow-1.2.0-142-x86_64.pkg.tar.zst`（SHA-256 `3d7b9ca61ec56f07caacd5c4b063953e91c6407110ef8522da360a341b71dfa1`）打包校验并安装。未 commit/push/发布。

### 2026-12-23 第三十九轮 平板周/日切换控件尺寸微调（Android build 109）

- `WeekDayViewSwitch` 进一步收紧：平板轨道 80×28dp、选中 34×20dp、字号 12.5sp，手机轨道 64×26dp、选中 28×20dp；保留 48dp 触控高度与 macOS/CachyOS 分段样式。Y900 11 平板安装 build 109 截图确认比例更轻巧。产物 `dist/ClassFlow-Android-1.2.0-build109-preview.apk`（SHA-256 `cec798416ba4c60d275420238b15bd5bc981d9b52d9ac132b863941f7df186cc`），未 commit/push/发布。

### 2026-12-23 第四十轮 周/日切换去除黑色涟漪并改为滑块动画（Android build 110）

- `WeekDayViewSwitch` 去掉 Material 默认 ripple（点击不再出现大块黑色水波纹），改为 `animateDpAsState(tween(180))` 的白色滑块平滑移动；平板轨道 88×28dp、滑块 38×20dp、字号 12.5sp，手机轨道 64×26dp、滑块 26×18dp；轨道与滑块加 0.5dp 轻描边提升层次。Y900 11 已安装 build 110 核对横屏顶栏静态与切换效果。产物 `dist/ClassFlow-Android-1.2.0-build110-preview.apk`（SHA-256 `9878913882c75671834bf4f436761612e55a210d1770f16b88d6dbf6e8e1d1dc`），未 commit/push/发布。

### 2026-12-23 第四十一轮 Android→小米手环实时课表推送（build 111）

- **Android**：新增 `BandWearableBridge`（小米 Wearable SDK 1.4 AAR）与 `BandSyncManager.serializeScheduleData`；设置通用页新增“小米手环 / 推送课表到手环”及蓝牙权限请求；AndroidManifest 增加 BLUETOOTH_CONNECT/SCAN（旧版兼容）权限；Gradle 引入 `app/libs/xms-wearable-lib_1.4_release.aar`。
- **小米手环端**：`apps/band-xiaomi` 改为标准 Vela `src` 结构并升级 1.1.2（versionCode 4），支持 `@system.interconnect` 握手、分片收包、存储 `classflow_schedule_v1` 与回执；增加 `scripts/generate_band_schedule.py`。
- **验证**：红米 K90 至尊版 + 小米手环 10 NFC 通过 AstroBox 2.2.6 安装匹配签名/包名（`org.classflow.preview`）的 RPK 1.1.2；Mi Fitness 已连接后点击推送收到手环回执并显示「已推送到手环（第17周）」`[VERIFIED]`；手环实际屏幕视觉 `[UNVERIFIED]`。产物 `dist/ClassFlow-Android-1.2.0-build111-preview.apk`（SHA-256 `f3fd0721b24838c4842c8a42bec4582b07889f5599fdcc851c236d1910ffee49`）与 `/home/findxin/下载/ClassFlow-Preview-Band-1.1.2.rpk`。未 commit/push。

### 2026-12-23 手环端排版修复（1.1.3）

- 用户实拍照片确认 `height: 100%` + `flex:1` 在 Vela 手环上导致 `<list>` 高度塌陷、内容挤在上方；`border-left` 被渲染为整圈蓝框。
- 修复：手环页面改用 `device.getInfo` 动态屏幕宽高（默认 212×520）+ 固定分区尺寸、显式 `<list>` 高度（高度-209px）、独立 4px/3px 色条替代 `border-left`、文本单行省略与固定卡片高度；保留 `@system.interconnect` 实时推送与存储。已用同 `org.classflow.preview` 包名与调试证书重建 1.1.3（versionCode 5），通过 AstroBox 安装到小米手环 10 NFC。源码包名正式版仍为 `org.classflow`。未 commit/push。

### 2026-12-23 第四十二轮 手环异常同步/自动推送/震动提醒/右滑卡片（1.1.8–1.1.11）

- 手环端：单次异常（停课/删除/换教室/调课/补课）投影；开课前 10 分钟与开始时刻震动 + 横幅提醒；新增 `widgets/schedule/schedule.ux` 卡片组件并在 manifest 注册 `router.widgets`。
- Android 端：`serializeScheduleData` 带异常与稳定 schedule/event ID；`MainScreenHost` 数据签名防抖 1.5s 自动推送（权限已有且数据变更）；预览签到 build 112 安装成功；一条手动/自动推送均显示「已推送到手环（第17周）」`[VERIFIED]`。
- 手环安装：经 AstroBox 2.2.6 依次安装 1.1.8、1.1.9（轻卡）、1.1.10（诊断三格式）与 1.1.11（清理版），LiveActivity 均到 100%；随后切回小米运动健康显示「已连接」。最终保留 1.1.11（versionCode 13），产物 `/home/findxin/下载/ClassFlow-Preview-Band-1.1.11.rpk`。
- **右滑「小部件」`[BLOCKED]`**：1.1.9 按 Vela 轻卡规范补齐 `type: "lite"`、`minCardPlatformVersion`、`sizes`、`deviceTypeList`、`targetManufacturers`、`designWidth` 数值，并修复轻卡动态 class 与 `aiot-toolkit 2.0.5` 漏拷贝 `schedule.js`（临时补丁）；1.1.10 同时注册旧式 JS 卡片、带尺寸字段 JS 卡片与轻卡三种声明。用户在小米手环 10 的「小部件」列表中均未找到任何 ClassFlow 条目，判定该入口不接受第三方侧载快应用卡片，需平台侧支持/白名单；仓库已回退到单条标准 `router.widgets` 源码并如实标注 `[BLOCKED]`，不再声称已实现。
- 验证边界：震动/到点提醒的真机触发尚未实测 `[UNVERIFIED]`；异常投影的手机推送数据与手环渲染由用户使用确认。未 commit/push。


### 2026-12-23 第四十三轮 课程详情删除/停课与课程专注联动修复（CachyOS build 143）

- **弹窗 id 冲突**：`ConfirmDialog.qml` 的内部 `Text` id `messageText` 与根属性 `messageText` 重名，导致 `openConfirm` 抛错、`open()` 未执行，详情左下角删除、本次停课等 `showConfirm` 入口全部无反应；重命名内部 id 为 `messageLabel` 修复，并补充非模态 Popover 打开时确认框弹出的回归测试。
- **课程专注联动**：新增 `AppState.startFocusForCourse(courseId, courseTitle)` 对齐 macOS `startFocusForCourse`，复用当前学期同课程未完成待办或创建「课程名 课前预习与复习」（courseId/courseName、2 番茄、日常重要），设为当前任务并跳转学习页；`CoursePopover` 不再用 `startFocusForItem` 启动无关联番茄钟。
- **验证/产物**：相关 4 项 GUI 测试通过、`qmllint` 通过；`dist/classflow-1.2.0-143-x86_64.pkg.tar.zst`（SHA-256 `457e045c653c4870bb5d058a774750e7c62e7990d6546044a1053df8f7169251`）打包、桌面文件与 MCP 校验通过；`dist/SHA256SUMS.txt` 已追加。未 commit/push/发布。


### 2026-12-23 第四十四轮 学习专注目标支持自定义输入（Android build 114 / CachyOS build 144）

- **CachyOS**：`AppState.setFocusTargetTitle()` 复用/创建自定义目标待办并设为当前目标；`StudyFocusView` 目标菜单增加「自定义目标…」弹窗，番茄钟与正向计时共用；`ValueField` 增加回车提交与聚焦辅助。
- **Android**：`StudyScreen` 目标下拉增加「自定义目标…」和 `ClassFlowFormDialog` 输入框；`resolveCustomFocusTarget()` 复用未完成同名待办或创建 `StudyTask`（2 番茄）并选中；新增单测 `customFocusTargetReusesUnfinishedAndCreatesNewTask`。
- **验证/产物**：Android app 239 + hyperos-adapter 2（241 项）单测通过、`:app:assembleRelease` 成功（`dist/ClassFlow-Android-1.2.0-build114-preview.apk`，SHA-256 `23d3cc3b20d898cb5d8562ae2ccf1190b7170b7f3b29d57bbc983ed35e852fa8`）；CachyOS 相关 GUI 测试 5/5 通过、`qmllint` 通过、`dist/classflow-1.2.0-144-x86_64.pkg.tar.zst`（SHA-256 `25d51ece0febdd2209f6887cfd0d187ddffcab9f2f9cd05ffc1573082f8a46ca`）。macOS 端未改动；未 commit/push/发布。


### 2026-12-23 第四十五轮 自定义目标弹窗越界与行高修复（CachyOS build 145 / Android build 114）

- `StudyFocusView.qml` 自定义目标弹窗内容列改用 `x:20` + `parent.width - 40`，修复说明文字与输入框超出 360px 窗口右缘。
- Android `StudyScreen` 自定义目标菜单项移除多余 `heightIn(min=48.dp)`，与「自由专注 (不绑定任务)」保持同一行高；`qmllint` 通过，CachyOS `dist/classflow-1.2.0-145-x86_64.pkg.tar.zst`（SHA-256 `df80b3a0a3714f62aac248219b8265007f54be3922020d9de78def30d3a0b91b`）打包校验并安装为 `classflow 1.2.0-145`；Android build 114 预览包已安装到手机。macOS 未改动；未 commit/push/发布。


### 2026-12-23 第四十六轮 提醒 HUD 去外圈模糊色边（CachyOS build 146）

- 根因：`ReminderHudWindow` 整窗启用 KWin 背景模糊，窗口给圆角与阴影预留的透明边距被一起模糊着色，形成矩形外框。
- 修复：`WindowEffects.setBlurRegion()` 按逻辑像素构造卡片圆角 `QRegion` 并传给 `KWindowEffects::enableBlurBehind`；HUD 在显示、尺寸变化、提醒变更时重算区域，隐藏时关闭；`qmllint` 与 `M4ReminderHudTest` 通过。
- 验证/产物：`dist/classflow-1.2.0-146-x86_64.pkg.tar.zst`（SHA-256 `19d4ebe474d35034ccc3b8f4a67ace180526bfbf05b4c194c9ed0c2d880aa031`）打包校验并安装为 `classflow 1.2.0-146`；macOS 未改动；未 commit/push/发布。


### 2026-12-23 第四十七轮 提醒 HUD 移除残留外圈（CachyOS build 147）

- 去掉 `ReminderHudWindow` 的 4/8px 外边距与 `RectangularShadow`，窗口收窄到 368 并与卡片同高，消除 build 146 后仍可见的淡色矩形边；`qmllint`、`M4ReminderHudTest` 通过，`dist/classflow-1.2.0-147-x86_64.pkg.tar.zst`（SHA-256 `0cdcf3153b598a4bffa563be70cd8fb943942606b628f47f5d6796c6543d7a86`）打包校验并安装为 `classflow 1.2.0-147`。未 commit/push/发布；macOS 未改动。


### 2026-12-23 第四十八轮 提醒 HUD 高度 0 闪退修复（CachyOS build 148）

- 根因：layer-shell 仅 anchor top/right，HUD 首次显示时 `cardColumn.implicitHeight == 0` 导致 height 0，Wayland 协议报错退出。
- 修复：`ReminderHudWindow` height 下限钳制为 1；`M4ReminderHudTest` 断言显示高度 >0；`qmllint` 通过，`dist/classflow-1.2.0-148-x86_64.pkg.tar.zst`（SHA-256 `81dbfb6fb0b2706c33c8f0053a406d884f163f1788bbaf4d3f8221ffcc295cfb`）打包校验并安装为 `classflow 1.2.0-148`。未 commit/push/发布；macOS 未改动。


### 2026-12-27 第四十九轮 桌面伴侣弹窗去外圈色边（CachyOS build 149）

- 桌面伴侣弹窗（`TrayCompanionPopup.qml`，`companionWindow`）与提醒 HUD 同因：整窗模糊叠加 `RectangularShadow` 与顶部 8px 外边距，形成外围矩形淡层。
- 修复：移除阴影与顶部外边距，面板贴合窗口；显示/尺寸变化时用 `WindowEffects.setBlurRegion()` 仅模糊面板圆角区域，隐藏时关闭；保留内容延迟加载与内存回收定时器。
- 验证/产物：`qmllint` 通过，相关 GUI 测试 2/2 通过；`dist/classflow-1.2.0-149-x86_64.pkg.tar.zst`（SHA-256 `a759ababc6ffb11423922d1b0ea33065917d8b8984f1c41332977f2d1d1392ca`）打包校验并安装为 `classflow 1.2.0-149`。未 commit/push/发布；macOS 未改动。


### 2026-12-27 第五十轮 桌面伴侣卡片空副标题占位修复（CachyOS build 150）

- 进行中/下一项卡片在无副标题时仍保留固定 16px 的副标题行，视觉上多出空白且弹窗高度偏大；对齐 macOS 仅在副标题非空时显示该行。
- 验证/产物：`qmllint` 与相关 GUI 测试通过；`dist/classflow-1.2.0-150-x86_64.pkg.tar.zst`（SHA-256 `f0b520537e17fb710aa70c978574387f806656e2e3ff99b9a0597f86aa12a270`）打包校验并安装为 `classflow 1.2.0-150`。未 commit/push/发布；macOS 未改动。


### 2026-12-27 第五十一轮 桌面伴侣弹窗顶部间距（CachyOS build 151）

- 桌面伴侣 layer-shell 上边距 28 → 36 逻辑像素，弹窗与顶部栏间留出约 8px 间距，不再紧贴顶栏；打包校验并安装为 `classflow 1.2.0-151`（`dist/classflow-1.2.0-151-x86_64.pkg.tar.zst`，SHA-256 `c202654b4788d0b3f9b408a92d05ee14292c2b2ededed1863932aa097b1e34de`）。未 commit/push/发布；macOS 未改动。


### 2026-12-27 第五十二轮 偏好设置独立窗口去圆角阴影残留与悬浮专注条圆角模糊（CachyOS build 152）

- `SettingsDialog` 关闭 `SheetBackground` 阴影（新增 `shadowEnabled`），消除透明窗口圆角处被裁切的阴影弧块；审计全部独立透明窗口，仅 `FocusPillWindow` 仍整窗模糊，改为圆角区域模糊。
- 验证/产物：`qmllint` 与相关 GUI 测试通过；`dist/classflow-1.2.0-152-x86_64.pkg.tar.zst`（SHA-256 `db27cc75d9a1bbf5a31cf0ec065fcdddac9071e2309cc47cacfaf110e07b1b16`）打包校验并安装为 `classflow 1.2.0-152`。未 commit/push/发布；macOS 未改动。


### 2026-12-27 第五十三轮 课程/日程详情弹窗锚点居中与箭头对齐（CachyOS build 153）

- `placePopoverForRect` 记录锚点矩形并在弹窗高度稳定/变化时重新居中，修复弹窗偏高、箭头指向空白的问题；`qmllint` 与相关 GUI 测试通过；`dist/classflow-1.2.0-153-x86_64.pkg.tar.zst`（SHA-256 `7b3fc2dbc27e7d64eedb393aa41a1a0031d9cf9198648c2d63bf8de2bd94f5f8`）打包校验并安装为 `classflow 1.2.0-153`。未 commit/push/发布；macOS 未改动。


### 2026-12-28 第五十四轮 小组件点击课程/日程打开错误详情修复（CachyOS build 154）

- `openOccurrenceById` 仅查当前 selectedWeek 缓存，小组件条目跨周或应用停留在其他周时找不到 ID，导致不刷新详情/沿用旧弹窗；改为从 occurrence ID 尾部日期反推所在周、切换并重建缓存后精确匹配。新增 M4WidgetDeepLinkTest 回归。
- 验证/产物：相关 GUI 测试 3/3 通过；`dist/classflow-1.2.0-154-x86_64.pkg.tar.zst`（SHA-256 `c33badcdbcc117804f9be44a896c9b4d29b20307f3881359f5218472e90dc897`）打包校验并安装为 `classflow 1.2.0-154`。未 commit/push/发布；macOS 未改动。


### 2027-01-02 第五十五轮 旧实例小组件状态徽章溢出修复（CachyOS 2.0.1 build 156）

- 旧 XL 小组件实例（元数据/状态文本按分钟变化）状态徽章显式 width 未纳入 RowLayout 重排，文字溢出被裁切；改为 implicitWidth/Layout.preferredWidth（今日列表、Small 徽章、Smart XL 周次徽章同理），标题列补 Layout.minimumWidth: 0。重启 plasmashell 即恢复，无需重新添加。
- 验证/产物：`qmllint` 通过；`dist/classflow-2.0.1-156-x86_64.pkg.tar.zst` 打包校验、安装为 `classflow 2.0.1-156`，重启 plasmashell 后原有小组件截图确认显示正常。未 commit/push/发布。
