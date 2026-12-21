# ClassFlow macOS 维护与架构开发手册

本文档面向 ClassFlow macOS 客户端维护者与双端对齐贡献者，覆盖 Build 60 模块结构、测试、打包、`ClassFlowWidgets.appex` 单源构建、跨天/跨周桌面小组件翻转、高度感知卡片排版、课程优先通知过滤、性能/功耗护栏、视觉展示图库导出及常见故障排查。

- 最低系统要求：**macOS 15.8 (Sequoia)**（Apple Silicon `arm64`）
- 语言与 UI 栈：**Swift 6（Strict Concurrency）+ SwiftUI 6 + AppKit**
- 核心共享包：`packages/core-engine`（`ClassFlowCore`）

---

## 1. 目录与模块映射

```text
apps/macos/
├── Package.swift
├── Sources/
│   ├── App/
│   │   ├── MainEntry.swift                       # SwiftUI 入口与 `--export-showcase` / `--mcp` CLI 模式分发
│   │   ├── ClassFlowApp.swift                    # AppDelegate 生命周期、MenuBarExtra、单实例主窗与原生 Settings 窗
│   │   ├── AppState.swift                        # @Observable 状态容器、指纹计算、CoalescingDatabaseWriter 与 deinit 清理
│   │   ├── AppState+Automation.swift             # 本地 MCP 邮箱分发器与分布式通知同步
│   │   ├── AppState+CloudSync.swift              # S3 / WebDAV 增量云同步、Low Power Mode 降频、密钥联动
│   │   ├── AppState+Focus.swift                  # App 级专注生命周期、单次提醒快路径 (syncFocusCompletionNotification)
│   │   ├── AppState+NotificationsAndWindows.swift# 主窗可见性与显示休眠/唤醒门控、后台通知重构、Settings 窗唤醒
│   │   ├── AppState+Timetable.swift              # 当前周发生项缓存、天级菜单栏缓存、调课/停课事务
│   │   ├── AppState+WidgetsAndIO.swift           # 小组件快照异步写盘、.classflow / ICS / 教务 JSON 导入导出
│   │   ├── MenuBarTimelinePolicy.swift           # DayMaterializedSchedule + O(N) partition 纯函数切片
│   │   ├── MenuBarExtraController.swift          # 菜单栏伴侣视图（关闭即空视图）
│   │   ├── MenuBarCompanionSubviews.swift        # 专注倒计时横幅、紧凑列表行与底栏按钮子视图
│   │   ├── ShowcaseExporter.swift                # 无头 `--export-showcase` 渲染协调器与 README 生成
│   │   ├── ShowcaseDemoFixtures.swift            # 隔离沙箱演示数据源（零用户数据侵入）
│   │   └── ShowcaseCatalog.swift                 # 全应用截图目录与尺寸规格
│   ├── Calendar/                                 # EventKit 系统日历读写与取消清理维护
│   ├── MCP/                                      # stdio JSON-RPC 2.0 MCP Server (30 项工具) 与 Desktop Bridge
│   ├── Notifications/                            # UserNotifications 调度、课程优先冲突过滤、非抢焦点 HUD 与单 1Hz TimelineView 悬浮胶囊
│   ├── Storage/                                  # LocalDatabase 原子 JSON 持久化、Keychain、SyncTombstone
│   ├── Tunnel/                                   # Secure MCP Tunnel 子进程管理、共享 ephemeral URLSession 与指数退避
│   ├── UI/
│   │   ├── Components/                           # ClassFlowDesignSystem、ScheduleRecurrenceSection、Color+Hex、WallpaperBackgroundView
│   │   ├── CourseDetail/                         # CoursePopoverView、CourseAddSheet、CourseEditSheet 等详情与编辑弹层
│   │   ├── MainWindow/                           # MainWindowView、TimetableLayoutEngine、TimetableGridView、TimetableGridSubViews、
│   │   │                                         # CourseCardView、TodayAgendaTimelineView/Subviews、StudyFocusView/Subviews、
│   │   │                                         # ScheduleItemCreateSheet (+ Event/TaskFormView)、UnifiedEntityManagerSheet/Rows、
│   │   │                                         # PomodoroStatisticsView/Charts、WakeUpHeaderView、WakeUpWeekAndTimetableDrawer、WakeUpTabBar
│   │   └── Settings/                             # SettingsView (530×530)、AISettingsTab、CalendarSettingsTab、
│   │                                             # NotificationSettingsTab、SyncSettingsTab、WidgetSettingsTab 等
│   ├── Utilities/
│   │   ├── SharedFormatters.swift                # 线程安全 DateFormatter (`yyyy-MM-dd`/`HH:mm`/ISO) 静态缓存与时钟解析
│   │   ├── TimelineItemOverlap.swift             # 非隔离时间/节次重叠规则（画布与通知共用）
│   │   ├── SectionTimeValidator.swift            # 节次时间 HH:mm / 顺序校验
│   │   └── ScheduleImportHelper.swift            # 统一 NSOpenPanel 文件选择与 .classflow / ICS 导入触发器
│   └── Widgets/                                  # 主 App 预览与 ClassFlowWidgets.appex 共用的唯一真源
│       ├── WidgetModels.swift                    # Payload / 课程 / 天 / 时间窗模型与 WidgetGridCardTypography
│       ├── WidgetDataStore.swift                 # 主 App / 扩展容器去重原子读写（0600、移除 /tmp 回退）与合并写盘
│       ├── WidgetWeekLayoutEngine.swift          # 跨周翻转、时间线过渡、比例布局与高度感知字号/行数预算
│       ├── WidgetWeekGridView.swift              # Large / ExtraLarge 共用周网格与自适应标题/页脚渲染
│       ├── ClassFlowWidgetExtension.swift        # 零点钳位 TimelineProvider 与 WidgetBundle（`#if WIDGET_EXTENSION`）
│       ├── WidgetSharedComponents.swift          # 统一卡片渲染（课程/日程区分、磨砂背景、节次标签）
│       ├── NextAndTodayWidgetViews.swift         # Small / Medium 小组件视图（含 `%`-编码 `classflow://occurrence/...` 深链）
│       └── WeekOverviewWidgetView.swift          # Large / ExtraLarge 智能双视图入口与今日侧栏
└── Tests/                                        # Swift Testing 套件（198 项自动化测试）
```

> 注：历史遗留的重复目录 `apps/macos/WidgetExtension/` 与设计系统前旧卡片组件已在 Build 47 彻底移除，桌面微件、设置页实时预览与 `--export-showcase` 图库全部直接复用 `Sources/Widgets/` 单一真源。

---

## 2. 编译与测试

当前环境使用 Xcode Command Line Tools，单元测试全部基于 **Swift Testing**（`import Testing`，不使用 `XCTest`）。

```bash
# 核心业务包测试（98 项）
CLANG_MODULE_CACHE_PATH=/tmp/clang-cache \
SWIFTPM_MODULECACHE_OVERRIDE=/tmp/clang-cache \
swift test --disable-sandbox --package-path packages/core-engine

# macOS 客户端与扩展测试（198 项）
CLANG_MODULE_CACHE_PATH=/tmp/clang-cache \
SWIFTPM_MODULECACHE_OVERRIDE=/tmp/clang-cache \
swift test --disable-sandbox --package-path apps/macos
```

### Swift 6 Strict Concurrency 约定
- `@Observable` 类的全部存储属性必须声明在 `AppState.swift` 主类体中；按领域拆分的 `AppState+*.swift` 文件仅承载计算属性与方法扩展。
- 非 `Sendable` 锁保护的静态格式化器（如 `ISO8601DateFormatter`、`NSObjectProtocol` 观察者令牌）使用 `nonisolated(unsafe)` 配合 `NSLock` 或 `deinit` 显式回收。
- 后台图像解码使用可 `Sendable` 封装结构跨越并发边界返回至 `@MainActor`。

---

## 3. 打包、`ClassFlowWidgets.appex` 与校验

`scripts/package_macos.sh` 从 `packages/core-engine/Sources/ClassFlowCore/ClassFlowVersion.swift` 读取语义版本号（`1.2.0`），结合脚本内置 `BUILD_NUMBER` 构建包含嵌入式 WidgetKit 扩展的签名包与 DMG 镜像。

```bash
# 安全打包到 dist/（绝不覆盖 /Applications/ClassFlow.app）
CLASSFLOW_SKIP_INSTALL=1 bash scripts/package_macos.sh
```

### 扩展单源编译机制
- `Package.swift` 中主目标编译 `Sources/Widgets/`（不定义 `WIDGET_EXTENSION`，不触发 `@main`）。
- 打包脚本第 `[4/6]` 步直接以 `swiftc` 配合 `-DWIDGET_EXTENSION`、`-application-extension`、`-e _NSExtensionMain` 与 `-framework WidgetKit` 编译：
  - `apps/macos/Sources/UI/Components/Color+Hex.swift`
  - `apps/macos/Sources/Widgets/WidgetModels.swift`
  - `apps/macos/Sources/Widgets/WidgetDataStore.swift`
  - `apps/macos/Sources/Widgets/WidgetWeekLayoutEngine.swift`
  - `apps/macos/Sources/Widgets/WidgetWeekGridView.swift`
  - `apps/macos/Sources/Widgets/WidgetSharedComponents.swift`
  - `apps/macos/Sources/Widgets/NextAndTodayWidgetViews.swift`
  - `apps/macos/Sources/Widgets/WeekOverviewWidgetView.swift`
  - `apps/macos/Sources/Widgets/ClassFlowWidgetExtension.swift`
- **关键 Mach-O 入口校验**：打包脚本自动检查 `otool -l` 的 `LC_MAIN entryoff` 是否与 `nm -nm` 的 `_NSExtensionMain` stub 地址一致，防止扩展主入口退化导致 `pluginkit` 无法识别。

### 产物核验命令

```bash
plutil -lint dist/ClassFlow.app/Contents/Info.plist \
             dist/ClassFlow.app/Contents/PlugIns/ClassFlowWidgets.appex/Contents/Info.plist
plutil -extract CFBundleVersion raw dist/ClassFlow.app/Contents/Info.plist
plutil -extract CFBundleVersion raw dist/ClassFlow.app/Contents/PlugIns/ClassFlowWidgets.appex/Contents/Info.plist

codesign --verify --deep --strict --verbose=2 dist/ClassFlow.app
hdiutil verify dist/ClassFlow-1.2.0-macOS-arm64.dmg
(cd dist && shasum -a 256 -c ClassFlow-1.2.0-macOS-arm64.dmg.sha256 ClassFlow-1.2.0-macOS-arm64.zip.sha256)
python3 scripts/test_mcp_transport.py dist/ClassFlow.app/Contents/MacOS/ClassFlow
```

---

## 4. 性能、功耗与内存护栏

1. **零轮询空闲调度与休眠门控**：
   - `AppState+NotificationsAndWindows.swift` 监听 `NSWorkspace` 屏幕休眠/唤醒与主窗口遮挡事件；锁屏或关屏期间同步暂停 `ReminderCoordinator` 菜单栏滴答与 `TunnelManager` 云端就绪探测。
   - `MenuBarTimelinePolicy.materializeDay(_:...)` 仅在天次、`dataVersion` 或时区变化时计算一次；每分钟翻转仅执行 O(N) `partition(_:at:calendar:)` 划分。
2. **后台写盘与线程隔离**：
   - 运行期数据库保存统一走 `CoalescingDatabaseWriter` 串行异步防抖落盘；通知重排与 `WidgetDataStore.saveAsync` 在 `Task.detached(priority: .utility)` 离主线程执行。
   - `syncFocusCompletionNotification` 直接通过 `upsertFocusCompletionNotification` / `cancelNotifications(withIdentifiers:)` 定向增删专注兜底提醒，避免全量重建 60+ 系统通知。
3. **视图隔离与渲染预算**：
   - `TimetableGridView` 周视图与日视图共用 `TimetableLayoutEngine`；空槽点击/悬停每列仅用单个 SwiftUI `Canvas`；`FocusTrendChartSection` 与热力图采用 `Canvas` 替代多余 `GeometryReader`；`SubjectDonutChartSection` 改用紧整数 `dataSignature` 触发重算。
   - 专注 1Hz `TimelineView` 被隔离在 `FocusLiveClockView`（`StudyFocusSubviews.swift`）和 `FocusFloatingHUDController` 共享单一 `TimelineView`（受 `store.isDisplayAwake` 与暂停态双重门控）；`MenuBarCompanionView` 关闭弹窗时渲染空视图；`ReminderHUDController` 面板清空后即刻释放 `NSPanel` 与 `NSHostingView`。
   - `TimetableGridView` 启用 macOS 15 `.scrollPosition($scrollPosition)` 与 `.onScrollGeometryChange`，点击小组件晚间卡片深链时经 `TimetableScrollRequest`（含 `nonce`）平滑自动滚动至目标位置并展开弹窗。
   - `WallpaperImageCache` 限制总成本 `24 MB`（最大边 2048px 缩略解码），响应 `DispatchSourceMemoryPressure` 警告及无窗口 5 秒后自动回收。
4. **核心引擎与云同步优化**：
   - `SyncEngine` 已按职责拆分为 `SyncEngine.swift`、`SyncEngine+Merge.swift` 与 `SyncEngine+Consolidation.swift`，共享静态 `URLSession`（S3/WebDAV），启用文件前缀序号跳过与 `lastPublishedStateFingerprint` 状态指纹防空闲乒乓上传，同时 `AppState+CloudSync` 捕获内存快照消除 `@MainActor` 同步前 `flushSync()` 阻塞。
   - `FastISODate` / `SharedFormatters` 提供锁保护静态格式器消除每行 `DateFormatter` 分配；`CalendarEventRecurrence` 对非计数重复日程启用 `fromDay` 跳过与 `maxResults` 提前终止；`TaskRecurrence.next` 改用纯整数日历算术。
5. **跨天/跨周小组件与低电量门控**：
   - Build 60：通知重建增加实际提醒内容/触发时间签名，计划未变时跳过清空并重新添加系统通知；专注兜底 upsert 等待异步移除完成，即时完成通知使用独立请求标识；隧道健康文件在后台任务读取；WidgetDataStore 移除世界可读 `/tmp` 副本、文件权限 0600、多候选按修改时间选择最新有效快照；小组件区块布局移出 GeometryReader 并以按列二分查找替代 O(n²) 扫描，密集课程链接总数封顶 36。
   - 设置页小组件预览统一由 `AppState.makeWidgetTimelinePayload(now:)` 从内存实时课表构建，并叠加当前 L/XL 显示配置；`applyWidgetDisplayPreferences()` 在保存设置后强制刷新快照与本地预览，不再读取可能与异步写盘竞态的 `widget_data.json`，避免切换显示模式后预览回退为旧/示例课表。
   - `WidgetTimelinePayload` 携带预计算 `nextWeekNumber` / `nextWeekSchedule`，`WidgetWeekLayoutEngine.upcomingTransitionDates` 恒定包含次日 `00:00` 并经 `ClassFlowWidgetExtension` 钳位至零点 +5s；`recomputeLivePayload` 在周一零点即使 App 未唤醒也自动晋升下周课表；主 App 通过 `AppState.handlePotentialDayRollover(now:)` 同步刷新周次/星期与小组件。
   - WidgetKit 预渲染多条目时间线时统一把 `entry.date` 作为 `referenceDate` 传入视图，`WeekOverviewWidgetView` 不再于 body 内直接读取 `Date()`；跨午夜预渲染的日期、星期与当前分钟线均与条目时间一致。
   - Large / ExtraLarge 课卡不再使用 `height >= 44 ? 2 : 1` 的硬编码行数：`WidgetWeekLayoutEngine.gridCardTypography(...)` 依据卡片高度、列宽、课程/日程类型与 footer 预留动态计算 `titleLineLimit` 与 `minimumScaleFactor`，行数按实际可用高度严格向下取整以避免“预算 2 行、实际只画 1 行”的幽灵行；当 footer 挤占标题时，若去掉 footer 能增加标题行数则优先标题，footer 只在不牺牲标题排版时显示。40–96pt 卡片可展开多行标题；高度达到 52pt / 70pt 时标题字号分档 +1pt（宽布局 8.5→9.5→10.5pt，密集列 8.0→9.0→10.0pt），footer 同步 +0.5pt，行高按 `字号 × 1.2` 计算。
   - 小组件顶部使用紧凑单行 `WidgetWakeUpHeaderBar`（周次/星期 + 内联日期范围/学期 + 状态胶囊），日表头徽章 15–16pt、月列 9–9.5pt、网格顶部间距 3pt；三个 Widget 配置启用 `.contentMarginsDisabled()`，避免系统默认内容边距叠加，真实桌面组件与 Showcase 预览统一使用 12pt 内边距，把纵向空间归还课表网格。
   - 巨幕智能双视图（ExtraLarge Smart）右栏通过 `showsHeaderBar: false` 复用左侧今日面板的日期 + 周次标题，不再重复显示「第 N 周 · 周 X / 日期范围」；左栏宽 232pt、双栏间距 9pt、列表行距与内边距收紧，把空间让给右侧周网格与今日列表。
   - WidgetKit 时间线覆盖当天剩余全部课程/日程起止时间与零点（上限 48 条），不再被 6 小时视界或旧 `maxCount: 8` 截断；`nextTimelineRefreshDate` 将刷新锚点设为“15 分钟后”与“次日 00:00:05”中较早者，避免刷新被拖到午夜导致晚上仍停留在下午 entry。`getSnapshot` 对非空快照始终按当前时间重算 `isOngoing` / 倒计时。
   - `AppState+CloudSync.swift` 监听 `NSProcessInfoPowerStateDidChange`，在启用系统低电量模式时延长自动云同步间隔以减少后台网络唤醒。
6. **通知与画布的课程优先一致性**：
   - `Utilities/TimelineItemOverlap.swift` 提供非隔离的时间/节次重叠规则，`TimetableGridView.itemsOverlap` 与 `Notifications/CourseEventConflictResolver.swift` 共用同一实现。
   - `CalendarAlertPlan.make` 与 `CourseNotificationPlan.unifiedBriefings` 均接收 `courseOccurrences` + `sections`：同一天与当前周课程重叠的定时日程不生成提醒、也不计入每日概览；全天日程、相邻不重叠、跨天与空闲时段日程保留。
   - Android `ReminderPlan.build` 使用相同的“课程优先、冲突日程不提醒”规则；关闭课程提醒时无冲突来源，日程提醒照常生成。
7. **Build 55 可靠性与数据完整性护栏**：
   - `ZipArchive` 解压校验 CRC-32、deflate 完整结束与精确长度，限制单条目 128MB / 累计 256MB / 4096 条目，创建归档按文件名排序保证确定性；`Semester`/`CourseSchedule`/`WeekPattern` 解码钳制周数与节次范围。
   - ICS 导出过滤非活跃周幽灵课表并按学期时区生成 VTIMEZONE；`CalendarSyncPlanner` 按学期时区解析；重复规则兼容 `workday`/`until_date`；`SyncEngine` 同 UUID 课时优先按身份合并。
   - 专注兜底通知通过 `focusNotificationTask` 串行链处理；Agenda 回到今日调用 `AppState.selectToday()`；`SectionTimeValidator` 拦截非法/重叠节次；云同步设置保存双驱动字段并串行 Keychain 写入；MCP 日期校验复用 `SharedFormatters`；提醒/Agenda 使用 WCAG 相对亮度选择前景色。

---

## 5. 无头 UI 视觉回归图库 (`--export-showcase`)

使用已签名 Release 应用导出全套界面与小组件参考图，供回归验收及 CachyOS 双端对齐（隔离临时库，不读写用户真实数据库与钥匙串）：

```bash
rm -rf docs/showcase/macos/*
find docs -name ".DS_Store" -delete
dist/ClassFlow.app/Contents/MacOS/ClassFlow --export-showcase docs/showcase/macos
```

若更新并发布展示图压缩包：

```bash
(cd docs/showcase && rm -f ../../dist/ClassFlow-1.2.0-macOS-Showcase.zip && \
  zip -r -X ../../dist/ClassFlow-1.2.0-macOS-Showcase.zip macos -x "*/.DS_Store" "*.DS_Store")
(cd dist && shasum -a 256 ClassFlow-1.2.0-macOS-Showcase.zip > ClassFlow-1.2.0-macOS-Showcase.zip.sha256)
```

---

## 6. 数据路径与常见问题排查

- **用户数据目录**：`~/Library/Application Support/ClassFlow/database.json`（损坏自动隔离备份至 `database.corrupted.<timestamp>.json`）。
- **App Group 共享小组件快照**：`~/Library/Group Containers/group.com.classflow.shared/widget_data.json`（无签名扩展回落读取 App Support）。
- **本地 MCP 桌面邮箱**：`~/Library/Application Support/ClassFlow/automation`（`0700` 权限，`DispatchSource` 监控，无定时轮询）。
- **小组件未更新 / 系统列表未出现**：先核对 `dist/ClassFlow.app` 内 `ClassFlowWidgets.appex` 的 Mach-O 检查输出与签名完整性；安装到 `/Applications/ClassFlow.app` 后可在设置页「小组件」点击「立即刷新小组件」触发 `WidgetCenter.shared.reloadAllTimelines()`。
- **沙箱编译/测试权限报错**：在受限沙箱运行 `swift test` 时附加 `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache SWIFTPM_MODULECACHE_OVERRIDE=/tmp/clang-cache swift test --disable-sandbox ...`；执行 `scripts/package_macos.sh` Release 构建需允许系统模块缓存写入。
