# ClassFlow CachyOS (Arch Linux x86_64) 原生客户端架构方案与开发流程

> **文档用途**：本方案面向在 **CachyOS x86_64** 真机环境中运行的 **Antigravity CLI (`agy`)** 或人类开发者，作为从零实现 `apps/cachyos/` 原生客户端的权威技术蓝图与分阶段执行手册。
>
> **代码基线**：`main` 分支 `@ cab6632`（v1.2.0，macOS build26 / Android build27 预览基线）  
> **技术栈决定**：**方案 A — C++20 + Qt 6 (QML / Kirigami 6) + CMake/Ninja**  
> **目标桌面环境**：CachyOS x86_64，原生支持 **KDE Plasma 6 (Wayland)** 与 **Hyprland (Wayland)**

---

## 1. 给 `agy` CLI 的强制执行约束

在 CachyOS 机器上开始任何编码前，必须先完整阅读并遵守仓库中的：
- `AGENTS.md`（十步工程流程、状态标记 `[VERIFIED]` / `[UNVERIFIED]` / `[BLOCKED]`、打包规范）
- `docs/ARCHITECTURE.md`、`docs/DATA_MODEL.md`、`docs/DESIGN_SYSTEM.md`、`docs/SYNC_PROTOCOL.md`、`docs/RECURRING_EVENT_CLEANUP.md`、`docs/CHATGPT_INTEGRATION.md`、`docs/ANTIGRAVITY_INTEGRATION.md`、`docs/PROJECT_HANDOVER.md`
- `packages/schemas/*.schema.json` 与 `packages/fixtures/*`

不可违背的红线：
1. **Native First**：严禁使用 Electron、Tauri、CEF、QtWebEngine 或任何网页套壳。主界面必须由纯原生 Qt 6 Quick / QML / Kirigami 6 渲染。
2. **Local First & Offline First**：本地 JSON 原子持久化是交互唯一真理源，断网 100% 可用。
3. **Clean Domain Separation**：`Course / CourseSchedule / ScheduleException` 与 `CalendarEvent` 严格分离，统一通过时间轴投影引擎输出 `TimelineItem`。
4. **BYOC 设备隔离**：严禁单文件 Last-Write-Wins 覆盖；必须遵循 `devices/{deviceId}/revisions/...` 与 `device_manifest.json` 协议。
5. **Privacy & Security First**：云端 AK/SK / WebDAV 密码严禁明文写入配置、数据库、备份、日志或命令行参数；必须通过 `qtkeychain-qt6` 走 D-Bus `org.freedesktop.secrets`（自动适配 KWallet 6 / GNOME Keyring）。
6. **No Fake Implementations**：任何未在当前 CachyOS 桌面会话实测验证的 OS 集成能力必须标注 `[UNVERIFIED]` 或 `[BLOCKED]`，禁止用假数据或空壳函数冒充完成。
7. **分阶段提交与汇报**：严格按本手册 **M0 → M5** 顺序推进，每个里程碑结束必须按 `AGENTS.md` 规定格式（`Completed / Files Changed / Tests / Limitations / Next`）汇报，并通过该阶段全部自动化测试后再进入下一阶段。

---

## 2. 总体架构与目录结构

采用与 `docs/ARCHITECTURE.md` 一致的四层隔离架构，并将无 GUI 依赖的纯 C++20 核心库与 Qt 桌面层解耦，确保单元测试与 `classflow-mcp` 可在无图形会话（headless/CI）下极速编译和运行：

```text
apps/cachyos/
├── CMakeLists.txt                       # 顶层构建配置（C++20, Qt6, CTest）
├── CMakePresets.json                    # debug / release / headless-test 预设
├── core/                                # 静态库 libclassflow_core（纯 C++20，零 QtGui/QML 依赖）
│   ├── models/                          # Semester, Course, CourseSchedule, ScheduleException,
│   │                                    # CalendarEvent, TimelineItem, TimetableProfile,
│   │                                    # PomodoroTask, PomodoroRecord, FocusSession, AppSettings
│   ├── storage/                         # LocalDatabase (原子 JSON 读写 + 0700/0600 维护备份)
│   ├── engine/                          # WeekCalculator, TimelineEngine, CalendarEventRecurrence,
│   │                                    # CalendarEventProjector, ConflictDetector,
│   │                                    # ScheduleMutationCoordinator, TaskRecurrence,
│   │                                    # CalendarCancellationCleanup, AgendaTimelinePolicy,
│   │                                    # MenuBarTimelinePolicy
│   ├── io/                              # ClassFlowBackup (v1/v2 ZIP + SHA-256),
│   │                                    # ICSImporter / ICSExporter (含 X-CLASSFLOW-CALENDAR-EVENT),
│   │                                    # OpenFormatCourseImporter (WakeUp 兼容)
│   └── sync/                            # StorageProvider 抽象, S3SignatureV4, S3StorageProvider,
│                                        # WebDAVStorageProvider, SyncModels, LocalSyncRebase,
│                                        # SyncEngine (含墓碑防复活与 UUID 轮换)
├── mcp/                                 # 本地 MCP 服务（30 项工具 stdio JSON-RPC 2.0）
│   ├── MCPServer.{h,cpp}                # JSON-RPC 2.0 传输层 (protocolVersion: 2025-06-18)
│   ├── MCPSchemas.{h,cpp}               # 30 项工具 Schema + annotations (readOnlyHint 等)
│   ├── MCPValidation.{h,cpp}            # 写入参数严格校验
│   ├── MCPHandlers.{h,cpp}              # 课程/时段/日程/待办/专注/清理/批量编辑执行器
│   └── MCPMailbox.{h,cpp}               # 同用户 0700 本地目录 + Linux inotify 实时监听（非轮询）
├── platform/                            # Linux 桌面系统集成（Qt Core / DBus / Keychain）
│   ├── SecretStore.{h,cpp}              # qtkeychain-qt6 (org.freedesktop.secrets)
│   ├── NotificationService.{h,cpp}      # D-Bus org.freedesktop.Notifications + 7天简报/提醒计划
│   ├── TrayCompanionController.{h,cpp}  # StatusNotifierItem (SNI) 托盘 + 伴侣弹窗控制
│   ├── WaybarStatusFormatter.{h,cpp}    # CLI `--waybar-status` JSON 输出
│   └── WallpaperCache.{h,cpp}           # 异步降采样解码（最长边 <= 4096px）+ LRU 内存缓存
├── app/                                 # 主应用入口、AppState 桥接（QObject / Q_PROPERTY）
│   ├── main.cpp                         # 支持 GUI、`--mcp`、`--waybar-status`、`--notify-daemon`
│   ├── AppState.{h,cpp}                 # 响应式状态管理、周/伴侣快照缓存、变更日志发布
│   └── Models/                          # QAbstractListModel 适配器（课表网格/日程/待办/统计）
├── ui/                                  # Qt 6 Quick / QML / Kirigami 6 原生界面
│   ├── MainWindow.qml                   # 全宽课表主窗口 + 底部三标签（日程 / 课程 / 学习）+ 快捷键
│   ├── toolbar/                         # 原生顶部工具栏（学期切换、周次矩阵选择器、今、周/日切换、+、设置）
│   ├── timetable/                       # TimetableGrid.qml, SectionAxis.qml, CourseCard.qml, CoursePopover.qml
│   ├── agenda/                          # TodayAgendaTimeline.qml
│   ├── study/                           # StudyFocusView.qml, PomodoroStatsHeatmap.qml
│   ├── companion/                       # TrayCompanionPopup.qml (1:1 对齐 macOS MenuBarCompanionView)
│   ├── dialogs/                         # CourseEditDialog, ScheduleItemDialog, SemesterManageDialog,
│   │                                    # TimetableProfileDialog, AppearanceDialog, ImportPreviewDialog,
│   │                                    # UnifiedEntityManagerDialog
│   └── settings/                        # SettingsWindow.qml (通用/外观/日历与清理维护/云同步/通知/AI MCP)
├── tests/                               # CTest 自动化测试套件（含 packages/fixtures 黄金数据测试）
└── packaging/                           # Arch / CachyOS 原生打包资产
    ├── PKGBUILD                         # 生成 .pkg.tar.zst（含 classflow 与 classflow-mcp）
    ├── org.classflow.ClassFlow.desktop  # Freedesktop 桌面入口
    ├── classflow-notify.service         # 可选 systemd --user 后台提醒服务
    └── icons/                           # 原创矢量 SVG 与多尺寸 PNG 图标
```

---

## 3. 核心契约与 macOS 真理源对齐清单

实现每个模块时，**必须直接对照**对应的 macOS / core-engine 源码，确保字段名、JSON 序列化、边界条件与行为 100% 一致。

### 3.1 本地持久化（`DatabasePayload` & `AppSettings`）
- **参考源码**：`apps/macos/Sources/Storage/LocalDatabase.swift`、`apps/macos/Sources/Storage/AppSettings.swift`
- **文件路径**：
  - 数据文件：`$XDG_DATA_HOME/classflow/database.json`（未设置时回退 `~/.local/share/classflow/database.json`）
  - 维护恢复备份：`$XDG_DATA_HOME/classflow/maintenance-backups/`（目录权限 `0700`，备份文件权限 `0600`）
  - 写入方式：先写同目录 `.database.json.tmp.<pid>` → `fflush` + `fsync` → `rename` 原子替换；自动化/MCP 读取遇到损坏 JSON 时必须 **fail closed**（返回错误，严禁静默覆盖为默认数据）。
- **`DatabasePayload` 16 个字段（键名完全一致）**：
  1. `semesters`: `[Semester]`
  2. `courses`: `[Course]`
  3. `exceptions`: `[ScheduleException]`
  4. `settings`: `AppSettings`
  5. `calendarMappings`: `[CalendarMapping]`
  6. `timetableProfiles`: `[TimetableProfile]`（默认含 `standardDefault()` 与 `earlyDefault()`）
  7. `activeProfileId`: `UUID?`
  8. `pomodoroTasks`: `[PomodoroTask]`（解码兼容 `completedMinutes` 与 `totalFocusMinutes`）
  9. `pomodoroRecords`: `[PomodoroRecord]`
  10. `calendarEvents`: `[CalendarEvent]`
  11. `tombstones`: `[SyncTombstone]`
  12. `syncDeviceId`: `String?`
  13. `syncSequence`: `Int?`
  14. `syncPeerSequences`: `[String: Int]?`（设备本地，不进入 `DeviceSnapshot` 与业务导出）
  15. `focusSession`: `FocusSession?`（设备本地，不进入云同步负载）
  16. `calendarImportReceipts`: `[String: CalendarImportReceipt]?`（设备本地，不进入云同步与备份）

### 3.2 领域引擎、重复规则与避让规则
- **参考源码**：
  - `packages/core-engine/Sources/ClassFlowCore/Engine/TimelineEngine.swift`
  - `packages/core-engine/Sources/ClassFlowCore/Engine/CalendarEventRecurrence.swift`
  - `packages/core-engine/Sources/ClassFlowCore/Engine/CalendarEventProjector.swift`
  - `packages/core-engine/Sources/ClassFlowCore/Engine/CalendarCancellationCleanup.swift`
  - `packages/core-engine/Sources/ClassFlowCore/Engine/ScheduleMutationCoordinator.swift`
  - `packages/core-engine/Sources/ClassFlowCore/Engine/ConflictDetector.swift`
  - `packages/core-engine/Sources/ClassFlowCore/Engine/TaskRecurrence.swift`
  - `apps/macos/Sources/UI/MainWindow/TimetableGridView.swift`（`computeDayLayout`）
  - `apps/macos/Sources/UI/MainWindow/AgendaTimelinePolicy.swift`
  - `apps/macos/Sources/App/MenuBarTimelinePolicy.swift`
- **关键行为铁律**：
  1. **课程优先避让日程**：在周课表、日课表、今日日程与托盘伴侣中，若某时间段存在本周有效且未停课的课程（`isCurrentWeek && status != cancelled`），则该时间段重叠的 `calendarEvent` 自动隐藏；若课程被删除、本次停课或为非本周课程，重叠日程自动恢复显示。
  2. **永久单日排除（`excludedDates`）**：`CalendarEvent.excludedDates` 存储排重排序的重复实例**原始开始日期**（`YYYY-MM-DD`）。投影时先按原规则计算重复次数上限，再过滤 `excludedDates`，最后做跨天切片并保留 `TimelineItem.recurrenceOriginDate`。新建单次删除直接写入 `excludedDates`，不再制造新的 `CANCEL` 例外。
  3. **跳过日期恢复与防复活**：编辑日程中清除已跳过日期（「恢复全部」）时，必须自动轮换事件 UUID 并为旧 UUID 写入 `calendarEvent` 墓碑，防止云同步合并旧快照时复活旧的 `excludedDates`；普通保存与同 UUID 同步对 `excludedDates` 取并集。
  4. **兼容读规则**：历史数据中 `customWeeks`/`customDaysOfWeek` 为空数组 `[]` 等价于 `null`（不加额外过滤），但 MCP/UI 新建写入校验仍要求 `customWeeks`/`customDays` 模式提供非空列表；`reminderConfigured` 缺失时表示旧版本写入，不得覆盖本机已配置的提醒意图。
  5. **重复日程取消记录维护**：预览不写盘；提交前重新核对快照防止预览过期；提交前先写 `0600` 恢复备份，失败即中止；仅清理归属唯一重复 `CalendarEvent`、日期有效、无调动字段且同日无其他类型例外的 `CANCEL`，严格保护课程时段、`reschedule`/`makeup`/`room_change` 及未知类型例外。

### 3.3 备份导入导出（`.classflow` / `.ics` / WakeUp）
- **参考源码**：`ClassFlowBackup.swift`、`ZipArchive.swift`、`ICSImporter.swift`、`ICSExporter.swift`、`CalendarEventICSMetadata.swift`、`OpenFormatCourseImporter.swift`
- **`.classflow` formatVersion 2 规范**：
  - ZIP 内含 `manifest.json`、`semesters.json`、`courses.json`、`exceptions.json`、`settings.json`、`calendarEvents.json`。
  - 校验和为按顺序拼接 `semesters.json` + `courses.json` + `exceptions.json` + `calendarEvents.json` 原始字节的 SHA-256 十六进制小写字符串。
  - 导入同时兼容 v1（无 `calendarEvents.json`，校验和覆盖前三个文件）与 v2；缺失必需文件、校验和不匹配或 `calendarEventsCount` 不一致必须报错拒绝导入。
- **ICS 往返规范**：普通 `VEVENT` 仅导出经过投影且未取消的实例；同时用可折行的 `X-CLASSFLOW-CALENDAR-EVENT` 属性保留原始系列 JSON，重新导入时无损还原原系列 UUID 与 `excludedDates`。

### 3.4 BYOC 云同步协议与密钥存储
- **参考源码**：`SyncEngine.swift`、`SyncModels.swift`、`S3SignatureV4.swift`、`S3StorageProvider.swift`、`WebDAVStorageProvider.swift`、`apps/macos/Sources/Sync/LocalSyncRebase.swift`
- **存储提供方**：
  - WebDAV（RFC 4918：`PROPFIND` / `MKCOL` / `GET` / `PUT` / `DELETE`）
  - 通用 S3（AWS S3 / Cloudflare R2 / MinIO，支持 Path-Style 与 Virtual-Host-Style，AWS Signature V4）
  - 七牛云 Kodo S3（适配区域 Endpoint 与 SigV4）
- **合并与防复活规则**：
  - 写入仅限本机路径 `devices/{deviceId}/revisions/...` 与 `devices/{deviceId}/device_manifest.json`（超过 100 条操作生成紧凑快照 `snapshots/snapshot_seq{N}.json`）。
  - 解码 `DeviceSnapshot` 时兼容 Android 别名：`calendarEvents`/`schedules`、`pomodoroTasks`/`studyTasks`、`pomodoroRecords`/`focusRecords`。
  - 网络等待期间的本地修改经 `LocalSyncRebase` 按 UUID 做顶层字段级合并（本地并发改动优先、独立远端字段保留、`excludedDates` 取并集），不按标题/时间合并不同 UUID 的日程。
  - 实体墓碑与课程时段墓碑严格大小写无关匹配 UUID，支持「全量覆盖（Force Pull）」。
- **密钥隔离**：通过 `qtkeychain-qt6` 访问 `org.freedesktop.secrets`（服务名 `org.classflow.credentials`），支持 KDE KWallet 6 与 GNOME Keyring；凭据绝不落盘至 `database.json` 或任何导出文件。

### 3.5 本地 MCP 服务（30 项工具）与 Waybar CLI
- **参考源码**：`apps/macos/Sources/MCP/*.swift`、`scripts/test_mcp_transport.py`
- **传输契约**：
  - 支持 `classflow --mcp` 与独立命令 `classflow-mcp`（可为软链接或独立无 GUI 二进制，建议独立无 GUI 二进制 `classflow-mcp` 以实现毫秒级冷启动，同时让 `classflow --mcp` 转发执行）。
  - JSON-RPC 2.0 over stdio，`initialize` 返回 `protocolVersion: "2025-06-18"`，支持 `notifications/initialized`、`tools/list`、`tools/call`、`ping`，未知方法返回错误码 `-32601`，stdin EOF 后退出码 `0`。
  - 与运行中 GUI 进程通过同用户 `0700` 本地目录（`$XDG_RUNTIME_DIR/classflow-mcp/`）+ Linux **`inotify`** 实时监听通信（不轮询）；GUI 未运行时可直接对 `database.json` 以文件锁安全执行并记录变更日志。
- **必须完整实现的 30 项 MCP 工具**（含 `inputSchema.type == "object"` 与 `annotations.readOnlyHint` 布尔标注）：
  - **状态与查询（6 项）**：`get_status`、`query_timetable`、`list_courses`、`list_calendar_events`、`list_tasks`、`get_focus_statistics`
  - **编辑上下文与批量（2 项）**：`get_editing_context`（分页，不含设置与凭据）、`batch_edit_items`（私有临时事务原子提交 + 本地回放回执）
  - **课程与独立时段管理（4 项）**：`add_course`、`update_course`、`delete_course`、`manage_course_schedule`
  - **日程管理与历史取消维护（6 项）**：`add_calendar_event`、`update_calendar_event`、`delete_calendar_event`、`import_calendar_events`（单次上限 500 展开项 + 幂等回执）、`preview_calendar_cancellation_cleanup`、`apply_calendar_cancellation_cleanup`（10 分钟单次令牌绑定预览）
  - **待办任务管理（4 项）**：`add_task`、`update_task`、`complete_task`、`delete_task`
  - **专注计时管理（5 项）**：`start_focus_timer`、`pause_focus_timer`、`resume_focus_timer`、`stop_focus_timer`、`reset_focus_timer`
  - **应用与同步控制（3 项）**：`trigger_cloud_sync`、`switch_semester_or_week`、`open_app`
- **Waybar / Hyprpanel CLI**：
  - `classflow --waybar-status`：基于 `MenuBarTimelinePolicy` 实时计算今日状态并向 stdout 输出单行 JSON：
    ```json
    {"text":"高等数学 · 剩25分","alt":"ongoing","tooltip":"进行中：高等数学 (08:00-09:35 · 东九楼 D102)\n下一项：大学物理 (10:05-11:40 · A201)","class":"ongoing","percentage":73}
    ```
  - 无进行中课程时自动切换为 `"alt":"next"`（显示距下一项时间）或 `"alt":"idle"`（今日已结束/无安排）。

### 3.6 原生 UI、托盘伴侣与桌面通知
- **主窗口（1:1 对齐 `MainWindowView` / `TimetableGridView` / `CourseCardView`）**：
  - 全宽 7 列（可隐藏周六/周日）课表画布，无永久侧边栏；左侧为带节次号与起止时间的作息节次轴（支持多 `TimetableProfile` 切换与编辑）。
  - 底部三标签：**日程（Agenda） / 课程（Timetable） / 学习（Study，可配置隐藏）**。
  - 顶部原生工具栏：学期下拉切换、周次导航（`[<]` / 周次矩阵选择器 / `[>]`）、`今` 定位当天并高亮列、周/日视图切换、`+` 快速新建（课程/日程/待办）、导入导出、外观自定义、设置入口。
  - 快捷键：`Ctrl+T`（今天）、`Ctrl+[` / `Ctrl+]` 及 `Alt+Left` / `Alt+Right`（切换周）、`Ctrl+N`（新建课程）、`Ctrl+,`（设置）。
  - 卡片交互：点击弹出非模态详情浮层（教师、地点、周次、临时调课、单次停课、撤销异常、一键专注、完整编辑、三级删除：仅本次 / 本次及以后 / 全部）；支持 12 色高对比语义色板（见 `docs/DESIGN_SYSTEM.md`）+ 自定义 Hex、非本周半透明占位/隐藏、自定义壁纸（最长边 ≤4096px 异步降采样缓存）与自适应明暗对比度毛玻璃卡片。
- **今日日程与专注学习**：
  - `TodayAgendaTimeline.qml` 按 `AgendaTimelinePolicy` 严格依据真实时钟排序，区分进行中、即将到来、已结束。
  - `StudyFocusView.qml` 完整实现番茄钟 / 正向计时 / 定目标倒计时（仅计时运行态开启 1Hz 刷新）、待办管理（关联课程、优先级、周期任务完成自动生成下一次）与专注热力图统计。
- **系统托盘伴侣（1:1 对齐 `MenuBarCompanionView`）**：
  - 通过 `KStatusNotifierItem`（KDE Plasma 6 / Hyprland Waybar Tray 均原生兼容）常驻系统托盘，左键切换 300px 宽紧凑伴侣弹窗。
  - 简洁信息层级：**不堆砌冗余顶部日期副标题**；从上到下依次为：进行中专注倒计时条（独立 1Hz 刷新）→ 全天事项条 →「已结束 N 项」折叠条 →「进行中」高亮卡片（剩余分钟 + 进度条 + 一键专注）→「下一项 / 即将开始」卡片 →「稍后还有 N 项」折叠条 → 底部工具栏（「打开主课表」「+」「⚙」「退出」）。
- **桌面通知**：
  - 复用 `CourseNotificationPlan` / `CalendarAlertPlan` 规则（排除非本周幽灵课程，7 天一次性每日简报，队列上限 27 课程 + 27 日程 + 7 简报），通过 D-Bus `org.freedesktop.Notifications` 派发，并支持专注结束提醒；提供可选 `classflow-notify.service`（`systemd --user`）在主窗口关闭后持续后台提醒。

---

## 4. 分阶段开发与验收流程（供 `agy` CLI 顺序执行）

### 阶段 M0：CachyOS x86_64 环境准备与骨架初始化
1. 安装系统原生开发依赖：
   ```bash
   sudo pacman -S --needed base-devel cmake ninja pkgconf \
     qt6-base qt6-declarative qt6-svg qt6-wayland \
     kirigami kstatusnotifieritem kwindowsystem qtkeychain-qt6 \
     nlohmann-json libzip openssl curl libsecret gtest python
   ```
2. 校验本地仓库分支与基线：`git status -sb && git log -n 3 --oneline`。
3. 建立 `apps/cachyos/` 目录结构与顶层 `CMakeLists.txt`（划分 `classflow_core`、`classflow-mcp`、`classflow`、`classflow_tests` 四个目标，支持 `-DCLASSFLOW_BUILD_GUI=OFF` 用于无头快速测核心与 MCP）。
4. **验收**：`cmake -B apps/cachyos/build -G Ninja && cmake --build apps/cachyos/build` 空骨架通过。

### 阶段 M1：核心引擎、原子持久化与导入导出（Headless `[VERIFIED]`）
1. 在 `apps/cachyos/core/` 完整实现全部领域模型、`LocalDatabase`（16 字段 `DatabasePayload` + 原子写入 + fail-closed 自动化读取）、`AppSettings`。
2. 实现 `WeekCalculator`、`TimelineEngine`、`CalendarEventRecurrence`、`CalendarEventProjector`、`ConflictDetector`、`ScheduleMutationCoordinator`、`TaskRecurrence`、`CalendarCancellationCleanup`、`AgendaTimelinePolicy`、`MenuBarTimelinePolicy`。
3. 实现 `.classflow` v1/v2 备份打包与 SHA-256 校验、`ICSImporter`/`ICSExporter`（含 `X-CLASSFLOW-CALENDAR-EVENT`）、`OpenFormatCourseImporter`（WakeUp 兼容）。
4. **必写自动化测试**：
   - 使用 `packages/fixtures/` 全部 6 个黄金夹具做反序列化与边界验证；
   - 覆盖全部重复频率与次数上限、`excludedDates` 排除与跨天 `recurrenceOriginDate`、**课程优先避让日程**（含停课/非本周/删除后日程恢复）；
   - 覆盖 `CalendarCancellationCleanup` 预览不写盘、两阶段迁移/清理、1000 系列/2000 CANCEL 性能、课程与调课保护、过期预览拒绝与 `0600` 备份；
   - 覆盖 `.classflow` v1/v2 互导与篡改校验失败、ICS 原系列往返不重复。
5. **验收命令**：`ctest --test-dir apps/cachyos/build --output-on-failure` 全部通过。

### 阶段 M2：BYOC 云同步引擎与安全密钥（`org.freedesktop.secrets`）
1. 在 `apps/cachyos/core/sync/` 实现 `StorageProvider`、`MockStorageProvider`、`S3SignatureV4`、`S3StorageProvider`（AWS/R2/MinIO/七牛 Kodo）、`WebDAVStorageProvider`、`LocalSyncRebase`、`SyncEngine`。
2. 在 `apps/cachyos/platform/SecretStore.{h,cpp}` 实现基于 `qtkeychain-qt6` 的凭据读写删。
3. **必写自动化测试**：
   - 基于 `MockStorageProvider` 测试多端 `devices/{deviceId}/revisions/...` 双向同步、`DeviceSnapshot` Android 别名兼容、`LocalSyncRebase` 并发字段合并与 `excludedDates` 并集；
   - 测试实体墓碑、课程时段墓碑、清除跳过日期触发 UUID 轮换 + 墓碑防复活、Force Pull 全量覆盖；
   - 测试 AWS SigV4 签名标准测试向量与 WebDAV XML 解析。
4. **验收**：CTest 同步套件全部 `[VERIFIED]`；在 CachyOS 桌面会话中实测 KWallet / Secret Service 读写凭据并确认 `database.json` 与日志零明文泄漏。

### 阶段 M3：本地 MCP 服务（30 项工具）与 Waybar CLI
1. 实现 `apps/cachyos/mcp/` 全部 30 项工具 Schema、参数校验、处理器、`batch_edit_items` 私有事务与历史取消 10 分钟单次预览令牌，以及基于 `inotify` 的 `0700` 本地 mailbox。
2. 实现 `apps/cachyos/platform/WaybarStatusFormatter.{h,cpp}` 并在 `main.cpp` 挂载 `--waybar-status` 与 `--mcp`。
3. **必写自动化测试 & 协议验收**：
   - 为全部 30 项 MCP 工具编写集成测试（隔离临时 `database.json`，不触碰用户真实数据）；
   - 执行仓库官方传输测试脚本：
     ```bash
     python3 scripts/test_mcp_transport.py apps/cachyos/build/classflow-mcp
     python3 scripts/test_mcp_transport.py apps/cachyos/build/classflow
     ```
     必须输出 `PASS: initialize, notification, 30 tool schemas, annotations, ping, JSON-RPC error, clean EOF`。
   - 测试 `apps/cachyos/build/classflow --waybar-status` 输出合法 JSON 并覆盖进行中/即将开始/已结束三种状态。

### 阶段 M4：Qt 6 / QML / Kirigami 原生界面、托盘伴侣与桌面通知
1. 实现 `AppState`（预计算日期/节次时间/颜色缓存、缓存当前周与伴侣快照，避免 UI 帧内重复解析与全量扫描）与 `WallpaperCache`（最长边 ≤4096px 异步降采样）。
2. 实现全部 QML 界面：
   - 主窗口与全宽 7 列课表网格、左侧节次轴、底部三标签、顶部原生工具栏与快捷键；
   - 课程/日程详情非模态 Popover（含调课、停课、恢复、三级删除、一键专注）、编辑弹窗（含「已单独跳过 N 个日期」与「恢复全部」）、统一实体管理、多作息方案、课表外观与壁纸设置；
   - 今日日程时间线、专注学习（三种模式 + 待办 + 专注热力图统计）；
   - 设置窗口（含「重复日程取消记录维护」预览/清理入口、BYOC 云同步配置与测试连接、通知、AI/MCP 配置路径复制）。
3. 实现 `TrayCompanionController`（SNI 托盘 + 300px 紧凑伴侣弹窗）与 `NotificationService`（D-Bus `org.freedesktop.Notifications`）。
4. **CachyOS 真机验收**：
   - 在 KDE Plasma 6 (Wayland) 和/或 Hyprland 下实测冷启动、高 DPI 缩放、壁纸渲染、课程避让日程、Popover 三级删除、SNI 托盘伴侣弹窗展开折叠、D-Bus 通知弹出；
   - 将实测通过项标 `[VERIFIED]`，未测试的桌面环境或云端实测项明确标 `[UNVERIFIED]`。

### 阶段 M5：Arch / CachyOS 原生打包与交付产物
1. 完善 `apps/cachyos/packaging/`：
   - `PKGBUILD`（支持 `arch=('x86_64')`，安装 `/usr/bin/classflow`、`/usr/bin/classflow-mcp`、`/usr/share/applications/org.classflow.ClassFlow.desktop`、`/usr/share/icons/hicolor/...`、`/usr/lib/systemd/user/classflow-notify.service`）；
   - 提供 `examples/antigravity/mcp_config_linux.json` 示例（指向 `/usr/bin/classflow-mcp`）与 Waybar 自定义模块配置片段。
2. 新增 `scripts/package_cachyos.sh`：
   - 调用 `makepkg -f` 构建 `.pkg.tar.zst`；
   - 使用独立递增 build 号，将 `.pkg.tar.zst` 及对应 `.sha256` 校验文件输出至 `dist/`（参考 `AGENTS.md` 打包规范，仅构建与校验，不擅自安装或发布）；
   - 对打包产物内的 `classflow-mcp` 二进制复跑 `python3 scripts/test_mcp_transport.py`。
3. 同步更新文档：`docs/PROJECT_HANDOVER.md`、`docs/ARCHITECTURE.md`、`README.md`（新增 CachyOS 安装、Waybar 集成与 Antigravity Linux MCP 配置说明）。
4. 运行 `git diff --check` 与 `python3 scripts/test_foundation.py`，按 `AGENTS.md` 模板输出最终交付报告。

---

## 5. 给 `agy` CLI 的开场执行提示词（可直接复制）

```text
请先完整阅读 AGENTS.md 与 docs/CACHYOS_CLIENT_PLAN.md，严格按方案 A（C++20 + Qt 6 / QML / Kirigami 6）在当前 CachyOS x86_64 环境中从阶段 M0 开始逐步推进 apps/cachyos/ 的设计与开发。
规则：
1. 每完成一个里程碑（M0 -> M1 -> M2 -> M3 -> M4 -> M5）先运行对应编译、CTest 及脚本测试验证，再按 AGENTS.md 模板汇报（明确标注 [VERIFIED] / [UNVERIFIED] / [BLOCKED]）。
2. 所有数据模型、JSON 字段、课程优先避让日程规则、excludedDates 永久排除、墓碑防复活、.classflow v2 校验和与 30 项 MCP 工具必须直接核对 apps/macos/ 与 packages/core-engine/ 最新源码，不得凭猜测简化。
3. 严禁引入 WebView/Electron/Tauri，严禁明文保存云端凭据，未实测能力不得虚报完成。
现在请从 M0 开始执行。
```
