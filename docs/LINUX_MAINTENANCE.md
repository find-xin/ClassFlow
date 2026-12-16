# CachyOS / Linux 维护与开发指南

本文件面向后续维护 CachyOS/Arch 客户端的人，覆盖构建、测试、打包、Plasma 小部件、数据路径、性能排查和清理。

## 1. 目录结构

| 路径 | 内容 |
| :--- | :--- |
| `apps/cachyos/app` | AppState（按职责拆分为核心状态、Models、Mutations、SyncIO）、VariantHelpers、CloudSyncTasks、进程入口与启动逻辑 |
| `apps/cachyos/core` | 数据模型、存储、同步、时间线、日历投影 |
| `apps/cachyos/platform` | D-Bus 通知、托盘、Keychain、Waybar、Widget 数据 |
| `apps/cachyos/ui` | Qt Quick/QML UI |
| `apps/cachyos/ui/components` | Theme、FormRow、ValueField、DatePickerField、WeekMatrixPicker、WeekdayChipPicker 等基础组件 |
| `apps/cachyos/ui/settings/SettingsSyncTab.qml` | 设置中心云同步标签（懒加载，包含 `SyncStatusCard.qml`） |
| `apps/cachyos/ui/mainwindow/StudyStatsPanel.qml` | 学习专注统计与热力图面板（懒加载） |
| `apps/cachyos/packaging` | PKGBUILD、desktop、systemd、Plasma Applet |
| `apps/cachyos/tests` | GoogleTest 单元/集成测试 |
| `scripts/package_cachyos.sh` | 构建并打包 `.pkg.tar.zst` |
| `dist/` | 历史安装包；只保留最近版本即可 |

## 2. 构建依赖

主要依赖：

```text
qt6-base qt6-declarative qt6-svg qt6-wayland
kirigami kstatusnotifieritem kwindowsystem layer-shell-qt
qtkeychain-qt6 libzip openssl curl libsecret
cmake ninja pkgconf nlohmann-json
```

Plasma 小部件额外依赖运行时：`plasma-workspace`（optdepend）。

## 2.1 线程与响应性约定

Linux 端最容易造成“窗口无响应”的三类操作：

| 操作 | 位置 | 处理方式 |
| :--- | :--- | :--- |
| WebDAV / S3 网络请求 | `app/cloud/CloudSyncTasks.cpp` | 放到 `std::thread` 工作线程 |
| KWallet / Secret Service 读取 | `app/cloud/CloudCredentialStore.cpp`、`SecretStore::readSecretAsync()` | 在 GUI 线程用 QtKeychain 异步 Job，不阻塞事件循环 |
| 大文件导入导出 | 目前仍在 UI 线程 | 后续如遇到大文件卡顿，优先拆到工作线程 |

不要在工作线程里创建 QtKeychain Job。QtKeychain 的 `JobExecutor` 是主线程亲和的，实测在工作线程读取后再删除凭据会导致 `QObject::disconnect` 崩溃，表现为应用过一段时间突然退出/重启。

同步流程：

1. `AppState::triggerCloudSync()` / `forcePullCloudSync()` / `testCloudSyncConnection()` 只做配置检查并立即返回。
2. 若内存中没有凭据，先通过 `CloudCredentialStore` 在 GUI 线程异步读取钥匙串，状态显示「正在读取系统钥匙串…」。
3. 凭据只缓存在内存中；启动工作线程时通过临时 `_secret` 字段传给 `CloudSyncTasks`，不会写入 `cloud_sync.json`，也不会出现在 `syncConfig()` 返回值里。
4. 工作线程复制当前 `DatabasePayload`，执行网络同步；绝不访问钥匙串。
5. 结果通过 `QMetaObject::invokeMethod(..., Qt::QueuedConnection)` 回到 UI 线程。
6. `finishCloudSyncSuccess()` 检查 `revision_`：同步期间若课程/日程被修改，保留本地数据并提示重新同步；否则合并同步结果。
7. 设置更新不改 `revision_`，因此调整主题或标签不会让正在进行的同步误判为内容冲突。
8. 同步只覆盖共享实体，设置、专注会话、日历映射、当前课表配置等设备本地状态从当前 payload 保留。

超时与代际：

- 读取钥匙串 30 秒、连接测试 45 秒、完整同步 120 秒。
- `syncWatchdogTimer_` 超时后会清空 `syncInProgress_`、取消凭据等待并显示错误，不会永远停在「云同步」。
- 每次操作有 `syncGeneration_`；超时后迟到的旧结果会被丢弃，不会覆盖新一次同步。
- S3 `pathPrefix` 比较要去掉尾部 `/` 再判断，避免 `listObjects(configPathPrefix)` 二次拼接；`SyncEngine` 按 revision 文件名的 6 位序列号跳过 `<= lastSeenSeq` 的旧对象，避免数千条历史 revision 拖垮同步。
- GUI 用 `QLockFile` 限制单实例，防止两个 ClassFlow 同时写同一设备快照。

MCP 邮箱注意：

- `MCPMailboxReceiver::drain()` 由 `QSocketNotifier` 在 UI 线程调用，执行器回调也在 UI 线程。
- 不要在回调里对 `AppState` 使用 `Qt::BlockingQueuedConnection`，否则会自锁；直接调用即可。
- `trigger_cloud_sync` 现在直接启动后台同步并立即返回。

设置更新：

- `updateSettings()` 只更新内存中的设置并刷新 `settingsMap`，通过 250ms 防抖定时器合并落盘（析构、导出、同步或实体保存前自动立即 flush），避免拖动外观滑杆时高频同步 `fsync` 阻塞 UI 线程。
- 只有 `showWeekends` / `showSaturday` / `showSunday` / `showNonCurrentWeekCourses` 会额外发出 `dataChanged`，因为课表布局依赖它们；只有变更 `autoSyncInterval` 时重排自动同步定时器。
- 外观、主题、卡片透明度等高频调整不再触发全量缓存重建。

主界面与弹窗懒加载：

- 日程页、学习页以及学习统计页（`StudyStatsPanel.qml`）由 `Loader` 在首次切换时创建。
- 主窗口全部 11 个二级弹窗/设置页（`CourseEditDialog`、`ScheduleItemDialog`、`SettingsDialog` 等）以及 `SettingsDialog` 非默认分类均由 `Loader` 首次打开时按需实例化，大幅减少冷启动解析与实例化开销。
- 新增重型页面或弹窗时优先使用同样模式，避免启动时实例化所有 Canvas、图表和表单。

## 3. 构建与测试

GUI 构建：

```bash
cd apps/cachyos
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j$(nproc)
ctest --test-dir build --output-on-failure
```

Headless（核心 + MCP）：

```bash
cmake -S . -B build-headless -G Ninja \
  -DCLASSFLOW_BUILD_GUI=OFF -DCMAKE_BUILD_TYPE=Release
cmake --build build-headless -j$(nproc)
ctest --test-dir build-headless --output-on-failure
```

只检查 QML 加载：

```bash
XDG_DATA_HOME=/tmp/opencode/cfdemo \
QT_QPA_PLATFORM=offscreen QT_ASSUME_STDERR_HAS_CONSOLE=1 \
timeout 5 ./build/classflow
```

正常退出码会是 124（timeout），关键是没有 QML 错误或 warning。

## 4. 打包

```bash
bash scripts/package_cachyos.sh
```

脚本会：

- 使用 `makepkg` 构建
- 写入 `/dist/classflow-1.2.0-<build>-x86_64.pkg.tar.zst`
- 生成 `.sha256`
- 解包检查 desktop、图标、systemd 服务
- 运行包内 MCP stdio 传输测试

打包本身不会安装或发布。

## 5. 数据与日志路径

数据库：

```text
$XDG_DATA_HOME/classflow/database.json
默认 ~/.local/share/classflow/database.json
```

开发时建议隔离：

```bash
export XDG_DATA_HOME=/tmp/opencode/cfdemo
```

白色/深色主题、当前课表、同步配置都保存在数据库 `settings` 中。

## 6. Plasma 小部件

源文件：

```text
apps/cachyos/packaging/plasmoids/org.classflow.ClassFlow/
```

安装路径：

```text
/usr/share/plasma/plasmoids/org.classflow.ClassFlow/
```

更新后（本机已配置免密更新 wrapper，校验相邻 `.sha256` 后安装）：

```bash
sudo -n /usr/local/bin/classflow-update
kquitapp6 plasmashell
sleep 2
nohup plasmashell >/tmp/plasmashell.log 2>&1 &
```

不需要移除并重新添加旧小部件；重启 plasmashell 后 Applet-103 会直接加载新 QML。数据源：

```bash
classflow --widget-data
```

`--widget-data` 同时输出当前周 `weekSchedule` 与下周 `nextWeekNumber` / `nextWeekSchedule`（共 14 天）；小部件每 **5 分钟**拉取一次 `--widget-data`；本地按墙钟分钟重算倒计时/进行中状态，午夜额外刷新一次，并用预载数据直接跨日/跨周翻转。默认 7 日 `focusedGrid`，桌面 Applet 尺寸与时间窗会自动适配。

常见错误：

- `Invalid property assignment: int expected`：`PlasmaComponents.Label.font.pixelSize` 必须是整数，不要写 `10.5`。
- `Cannot assign to non-existent property "toolTipSubText"`：应直接写在 `PlasmoidItem`，不要写 `Plasmoid.toolTipSubText`。
- 小部件不更新：先确认 `classflow --widget-data` 输出已更新（含 `nextWeekSchedule`），等待最多 5 分钟；展开/点击小组件会立即刷新，若仍不更新重启 plasmashell。
- 不要在小部件里依赖 `Qt.rect` 等 scripting API 不存在的类型。

## 7. 性能排查

- 优先使用 `Release` 构建，不要用 Debug 配置做日常体验测试。
- 不要用 `ps %CPU` 判断空闲占用，它是进程生命周期平均值。用 `/proc/<pid>/stat` 的 tick 差值：

```bash
pid=$(pgrep -n classflow)
read u1 s1 < <(awk '{print $14,$15}' /proc/$pid/stat)
sleep 5
read u2 s2 < <(awk '{print $14,$15}' /proc/$pid/stat)
echo "CPU% = $(( (u2+s2)-(u1+s1) )) / 5"
```

- 截图、切换窗口会触发重绘，测量前先让窗口静置几秒。
- 时间线只有 30 秒时钟、专注计时器；小部件数据 5 分钟拉取、本地分钟时钟只重算轻量快照，不应持续高 CPU。
- 统计页趋势/环形图只在数据变化时重绘；如果发现持续重绘，检查 Canvas 的 `requestPaint`。
- 大列表（课表、日程、统计）必须使用 `SlimScrollBar`，不要实例化全部隐藏行。
- 小部件 CLI 每次只读取一次数据库，开销很小；不要改成每秒轮询。
- 如果同步按钮点击后窗口卡住，先确认 `CloudSyncTasks` 是否仍在 UI 线程执行；网络和钥匙串都不能出现在 `AppState` 的调用栈里。

## 8. 清理

清理旧 CachyOS 包，仅保留 build 64 与最新版（示例按需调整）：

```bash
# 查看
ls dist/classflow-1.2.0-*.pkg.tar.zst | sort -V

# 示例：保留 build 46 和 47（先确认最新 build）
find dist -maxdepth 1 -name 'classflow-1.2.0-*.pkg.tar.zst*' \
  ! -name 'classflow-1.2.0-46-*' ! -name 'classflow-1.2.0-47-*' -delete
```

清理构建目录（需要重新构建）：

```bash
rm -rf apps/cachyos/build apps/cachyos/build-headless
```

不要删除：

- `dist/.cachyos_build_number`（打包版本计数器）
- `apps/cachyos/build/ClassFlow` 仅在需要重新构建时可删
- `docs/`、`packaging/`、`tests/`

## 9. 提交前检查

```bash
git diff --check
ctest --test-dir apps/cachyos/build --output-on-failure
ctest --test-dir apps/cachyos/build-headless --output-on-failure
bash scripts/package_cachyos.sh
```

同时更新：

- `docs/PROJECT_HANDOVER.md` 的最新包名与 SHA-256
- `docs/CACHYOS_MACOS_PARITY.md` 的界面/交互变更
- 如果改动小部件，更新 `docs/PLASMA_WIDGET.md`

## 10. Widget QML 结构（build 125+）

`contents/ui/` 保持以下分层，新增尺寸/布局时优先拆组件而不是继续扩大 `WidgetCard.qml`：

- `main.qml`：Plasma Applet 数据源、60s→5 分钟拉取与分钟本地时钟。
- `WidgetCard.qml`：数据归并/午夜翻转、颜色与几何状态、卡片背景；用 `Loader` 按 `layoutMode` 只实例化一个布局组件。
- `WidgetLargeView.qml` / `WidgetSmartXlView.qml` / `WidgetFocusedGridView.qml` / `WidgetMediumView.qml` / `WidgetSmallView.qml`：五个尺寸族视图，均以 `property Item host` 读取 `WidgetCard` 的状态与回调。
- `WidgetHeaderBar.qml`、`WidgetWeekGrid.qml`、`WidgetTodayList.qml`：单行紧凑头部、7 日时间网格（52/70pt 字号分档）与今日列表。
- 回归：`tests/ui/widget_rollover_test.qml`（跨日/跨周/本地分钟）、`tests/ui/widget_typography_test.qml`（字号分档与紧凑头部）。
