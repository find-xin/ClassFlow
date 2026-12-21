# CachyOS 客户端代码结构（对齐 macOS 域划分）

> 目标：让 `apps/cachyos` 与 `apps/macos` 按相同业务域组织，后续双端功能可以成对定位、成对修改。
> macOS 端以 `apps/macos/Sources/` 为准；CachyOS 端在不破坏 Qt 构建与 QML 模块类型名的前提下做映射。

## 1. 顶层映射

| macOS 域 | CachyOS 对应目录 | 说明 |
| :--- | :--- | :--- |
| `App/` | `app/`、`app/state/`、`app/cloud/` | 应用入口、AppState 聚合、云同步任务与凭据 |
| `Storage/` | `core/storage/`、`core/models/` | 本地数据库、设置、实体模型 |
| `Sync/` | `core/sync/` | S3 / WebDAV / 合并与墓碑 |
| `Calendar/` | `core/engine/`、`core/io/` | 日程投影、ICS / 备份导入导出 |
| `Notifications/` | `platform/notifications/`、`ui/notifications/` | 通知计划、HUD、专注胶囊、托盘伴侣 |
| `Tunnel/` | — | CachyOS 当前使用本地 MCP，无 ChatGPT tunnel |
| `MCP/` | `mcp/transport/`、`mcp/schemas/`、`mcp/handlers/` | 传输、工具 schema、按域拆分的 handlers |
| `UI/Components/` | `ui/components/` | 通用控件与设计系统 |
| `UI/MainWindow/` | `ui/mainwindow/` | 主窗、工具栏、课表、日程、专注、底栏 |
| `UI/CourseDetail/` | `ui/coursedetail/` | 课程/日程/待办/学期/导入弹层与详情 Popover |
| `UI/SectionTime/` | `ui/sectiontime/` | 作息方案与节次时间编辑 |
| `UI/Settings/` | `ui/settings/` | 偏好设置、外观、同步、通知、AI/MCP |
| `Widgets/` | `ui/widgets/`、`platform/integrations/WidgetDataFormatter`、`packaging/plasmoids/org.classflow.ClassFlow/contents/ui/Widget*.qml` | Plasma 小组件与 Waybar/Widget 数据；`WidgetCard` = Large/XL 组合（按尺寸解析独立 L/XL 显示设置），`WidgetHeaderBar/TodayList/WeekGrid` = 子模块 |
| `Tests/` | `tests/core/`、`tests/sync/`、`tests/integrations/`、`tests/ui/` | 按域拆分测试 |

## 2. C++ 目录

```text
app/
  main.cpp
  state/        AppState.h/.cpp, AppStateModels, AppStateMutations, AppStateSyncIO, VariantHelpers
  cloud/        CloudCredentialStore, CloudSyncTasks
core/
  engine/       TimelineEngine, TimetableLayout, CalendarEventProjector, WeekCalculator, policies
  io/           ClassFlowBackup, ICS, OpenFormat, ZipArchive
  models/       Course, CalendarEvent, Semester, FocusSession, AppSettings ...
  storage/      LocalDatabase
  sync/         StorageProvider, S3, WebDAV, SyncEngine, LocalSyncRebase
  utils/        DateUtils, CryptoUtils, Uuid
platform/
  notifications/ NotificationService
  secrets/       SecretStore
  wallpaper/     WallpaperCache
  integrations/  TintedIconProvider, WaybarStatusFormatter, WidgetDataFormatter
  tray/          TrayCompanionController
mcp/
  transport/     MCPServer, MCPMailbox
  schemas/       MCPSchemas
  handlers/      MCPHandlers core + Query/Course/Calendar/Task/Focus/Management + validation/helpers
```

### MCP handler 拆分约定

- `MCPHandlers.cpp`：构造、`invoke` 分发、`saveAndNotify`。
- `MCPHandlersQuery.cpp`：状态、课表/课程/日程/待办查询、专注统计、编辑上下文。
- `MCPHandlersCourse.cpp`：课程新增/编辑/删除/时段管理。
- `MCPHandlersCalendar.cpp`：日程新增/编辑/删除、批量导入、取消例外清理。
- `MCPHandlersTask.cpp`：待办新增/编辑/完成/删除。
- `MCPHandlersFocus.cpp`：专注开始/暂停/结算/重置。
- `MCPHandlersManagement.cpp`：批量编辑、云同步、学期/周次切换、打开页面。
- `MCPHandlerHelpers.h`：handler 内部共享的解析/校验辅助函数；不对外暴露。

新增 MCP 工具时：先放对应域的 `MCPHandlers*.cpp`，再更新 `MCPSchemas.cpp` 与 `invoke` 分发，最后补 `tests/integrations/`。

## 3. QML 目录

```text
ui/
  MainWindow.qml
  Theme.qml
  components/     通用控件、表单、弹层底座、壁纸背景
  mainwindow/     MainToolbar, TimetableGridView, CourseCard, TodayAgendaView,
                  StudyFocusView, StudyStatsPanel, BottomTabBar
  coursedetail/   CoursePopover, CourseEditDialog, ScheduleItemDialog,
                  EntityManagerDialog, ImportPreviewDialog, PasteJsonDialog,
                  SemesterCreateDialog, SemesterManagerDialog
  sectiontime/    TimetableProfilesDialog, SemesterSectionsDialog
  notifications/  ReminderHudWindow, FocusPillWindow, TrayCompanionPopup
  settings/       SettingsDialog, SettingsSyncTab, SyncStatusCard, AppearanceDialog
  widgets/        WidgetDialog、WidgetDisplaySettingsCard（L/XL 独立显示设置）
  fonts/          Inter

packaging/plasmoids/org.classflow.ClassFlow/contents/ui/
  main.qml          PlasmoidItem、数据源、compact representation
  WidgetCard.qml    Large/XL 主布局
  WidgetHeaderBar.qml / WidgetTodayList.qml / WidgetWeekGrid.qml
  icons/          Lucide 图标
```

### QML 约定

- QML 类型名由**文件名**决定；移动目录不需要改 import，但必须同步更新 `CMakeLists.txt` 的 `QML_FILES`。
- 新主窗视图放 `ui/mainwindow/`；课程/日程详情与编辑放 `ui/coursedetail/`；作息相关放 `ui/sectiontime/`。
- 通知、HUD、专注胶囊、托盘伴侣统一放 `ui/notifications/`。
- 通用控件才放 `ui/components/`；单页专用控件跟随所属域。
- `Theme.qml` 是单例，保持在 `ui/` 根目录。

## 4. 测试

```text
tests/
  test_smoke.cpp
  core/         引擎、模型、存储、导入导出
  sync/         S3/WebDAV/合并
  integrations/ MCP、Waybar/Widget 数据
  ui/           平台 UI、QML 冒烟、通知、设置窗口
```

## 5. 新增功能时的双端落点

| 功能 | macOS | CachyOS |
| :--- | :--- | :--- |
| 新课程字段 | `Storage/Course*` + `UI/CourseDetail/` | `core/models/Course.h` + `ui/coursedetail/` |
| 新通知类型 | `Notifications/` | `platform/notifications/` + `ui/notifications/` |
| 新主窗视图 | `UI/MainWindow/` | `ui/mainwindow/` |
| 新设置页 | `UI/Settings/` | `ui/settings/` |
| 新 MCP 工具 | `MCP/MCP*Editing.swift` | `mcp/handlers/MCPHandlers*.cpp` + `mcp/schemas/MCPSchemas.cpp` |
| 新同步能力 | `Sync/` | `core/sync/` |
| 新测试 | 对应 Swift test target | `tests/<domain>/` |

## 6. 约束

- 不为了“目录好看”拆散一个业务域的完整流程；一个功能应能在对应目录内读完。
- 移动文件必须同时更新 `CMakeLists.txt`、include、QML `QML_FILES` 与文档路径。
- `apps/macos` 的 GitHub 内容为 macOS 事实来源；`apps/cachyos` 的本地实现为 Linux 事实来源，冲突时 Linux 代码保留本地行为。
- 结构变更后必须跑 GUI/headless CTest、offscreen QML、`qmllint` 与打包验证。
