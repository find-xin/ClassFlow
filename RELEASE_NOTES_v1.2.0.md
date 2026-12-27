## 2026-12-27 追加修订（CachyOS build 146–153；macOS build 63 / Android build 114 / 小米手环 1.1.11 未改动）

- **下载**：
  - CachyOS / Arch Linux 最新：[build 153 安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-153-x86_64.pkg.tar.zst)（SHA-256 `7b3fc2dbc27e7d64eedb393aa41a1a0031d9cf9198648c2d63bf8de2bd94f5f8`，Qt 6 + Kirigami 6，`x86_64`）；同时保留 build 146–152 与历史版本。
  - macOS 保持 [build 63](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg)，Android 保持 [build 114 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build114-preview.apk)，小米手环保持 [1.1.11 RPK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.rpk)，本轮均未改动。
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`。
- **CachyOS 独立浮窗去外圈残留与弹窗定位精修（build 146–153）**：
  - **提醒 HUD（build 146–148）**：`WindowEffects.setBlurRegion()` 支持按圆角矩形区域请求 KWin 背景模糊，HUD 仅模糊卡片区域，去掉窗口为圆角/阴影预留的透明边距与 `RectangularShadow`，消除外围模糊色边；窗口宽度收紧到 368，高度下限钳制为 1，修复 Wayland layer-shell 首次显示高度 0 导致的闪退。
  - **桌面伴侣弹窗（build 149–151）**：移除顶部 8px 边距与阴影、面板贴合窗口并改用圆角区域模糊；进行中/下一项卡片副标题为空时不再保留 16px 占位，弹窗高度随内容收缩并对齐 macOS；layer-shell 上边距由 28 调整为 36，与顶部栏保留约 8px 间距。
  - **偏好设置与悬浮专注条（build 152）**：独立透明窗口 `SettingsDialog` 关闭 `SheetBackground` 的圆角阴影，消除窗口圆角处被裁切的阴影弧块；`FocusPillWindow` 由整窗模糊改为圆角区域模糊，避免圆角外出现模糊方块。窗口内 Dialog 阴影可正常向主窗口延伸，保持原样。
  - **课程/日程详情弹窗锚点（build 153）**：`MainWindow` 记录锚点矩形，在弹窗打开及高度/宽度变化（含布局稳定后的收缩）时重新按被点卡片中心居中，修复弹窗偏高、左侧箭头指向空白的问题。
- **验证与产物**：
  - build 146–153 均经 `scripts/package_cachyos.sh` 构建，桌面文件与打包内 MCP 30 工具校验通过；`qmllint` 通过；相关 GUI 回归（`M4AppStateTest.DomainMutations*`、`M4ReminderHudTest.*`）2/2 通过。
  - 本机安装为 `classflow 1.2.0-153`，各版本包与 `.sha256` 及更新后的 `SHA256SUMS.txt` 已随 Release 附件提供。
  - `[UNVERIFIED]` build 153 修复后的最终实机视觉复核（提醒 HUD、桌面伴侣、偏好设置圆角、悬浮专注条与详情箭头对齐）需重启应用后目视确认。

---

## 2026-12-25 追加修订（macOS build 62–63，对齐 CachyOS/Android 近期功能、跨端审计修复与统一窗口设计；CachyOS / Android / 小米手环未改动）

- **下载**：
  - macOS 最新（build 63）：[DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg)（SHA-256 `67d6bc2e34aba2d46ac225492c8548ae159a12c0c3c53f44b218d494e0fb0f04`）· [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)（SHA-256 `666f9df84e1de4de352262e3a21200a2fba31d1acf2f1d7cbcfa6a37d8bfa7cc`）
  - CachyOS / Arch Linux 保持 [build 145 安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-145-x86_64.pkg.tar.zst)，Android 保持 [build 114 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build114-preview.apk)，小米手环保持 [1.1.11 RPK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.rpk)，本轮均未改动。
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`。
- **macOS build 62（功能补齐与跨端审计修复，对齐 CachyOS 134–145 / Android 93–114）**：
  - **学习专注自定义目标**：新增 `AppState.setFocusTargetTitle(_:)` 与 `StudyCustomTargetSheet`，番茄钟 / 正向计时目标菜单新增「自定义目标…」（trim + 80 字符限制，优先复用当前学期未完成同名待办，否则创建 2 番茄日常重要待办插首位并激活）。
  - **云同步设置与关闭态**：合并为单张「云同步服务 (BYOC)」卡片，驱动新增「关闭 (`none`)」并保持保存按钮可用；修改任意草稿输入即清除陈旧测试与凭据状态提示；`resolveConfiguredStorageProvider` 与 MCP `triggerCloudSync` 安全处理关闭态。
  - **课表与交互细节**：日视图移除周视图今日列透明高亮与描边（当前时间线保留）；菜单栏伴随弹窗显示时主动同步刷新状态栏倒计时；修复非番茄 `.countdown` 到期误进休息与计番茄数；启动自动选定 `activePomodoroTaskId` 限定在当前学期未完成待办内。
  - **同步墓碑与 MCP 完整性**：`.classflow` REPLACE 导入为保留课程被移除 `CourseSchedule` 补写墓碑与 `DELETE` op；停课 / 调课 / 取消日程按 `(scheduleId, originalDate)` 去重覆盖旧例外并写墓碑；`deleteCalendarEvent` 全量与 `.thisAndFuture` 补齐关联例外墓碑；编辑日程移除排除日期轮换 UUID 迁移例外后补记 `UPDATE exception` op 并清理墓碑；MCP `update_task` 与 schema 支持 `target_minutes` 传 `null` / `0` 清除。
- **macOS build 63（窗口与弹窗设计全量统一，对齐 CachyOS 137–140 / Android 105）**：
  - **`ClassFlowDesignSystem` 统一顶栏与胶囊规范**：`ClassFlowSheetHeader` / `ClassFlowFormHeader` 彻底移除 `.background(.bar)` 顶部白条，统一固定 48pt 透明顶栏 + 底部分隔线 + 20pt 左右边距；`ClassFlowFormHeader` 右侧确认升级为实心主色胶囊、左侧取消视觉左缘精确对齐 20pt，支持 `subtitle` 与 `customCenter`；新增 `ClassFlowPillTone.danger` 与 `ClassFlowSheetHeader.dismissTone`。
  - **偏好设置全 6 页统一**：将 AI/隧道、日历、通知、云同步 4 个 `Form(.grouped)` 分页迁移为统一的 `ScrollView + 20pt + .classFlowFormCard` 卡片流，切换分类零背景与边距跳变；`SettingsView` 顶栏统一 48pt 与完成胶囊字重；外观设置「恢复默认」与通用页「清空历史」改用 `.danger` 胶囊；小组件设置外边距修正为 20pt。
  - **全应用弹窗统一**：`ScheduleItemCreateSheet` 接入 `ClassFlowFormHeader(customCenter:)` 替代手写顶栏；`ImportPreviewSheet` 与 `PasteJSONImportSheet` 取消按钮改 `.material` 胶囊、粘贴 JSON 边距修正为 20pt 并胶囊化底栏按钮；`SectionTimeEditSheet` 与 `SemesterManageSheet` 移除 `.bar` 底栏与 `List(.inset)` 斑马纹，统一为透明底栏 + 卡片流；`TimetableProfilesSheet` 统一「完成」按钮；补齐主窗口 3 处无学期/失效预览兜底 Sheet 顶栏与底色，并统一搜索框、自定义目标输入框与颜色 Popover 胶囊按钮。
- **验证与产物**：
  - `[VERIFIED]` macOS `swift test` **218/218** 通过（新增 `MacOSParityAndAuditTests` 7 项）；Core Engine **119/119** 沿用 build 61（本轮未修改 `packages/core-engine`）；`CLASSFLOW_SKIP_INSTALL=1 bash scripts/package_macos.sh` 产出 Build 63（主程序与 `ClassFlowWidgets.appex` `CFBundleVersion = 63`），`LC_MAIN` 与 `codesign --verify --deep --strict` 通过。
  - `[UNVERIFIED]` Build 63 浅/深色全弹窗视觉实机验收、自定义目标实机交互、真实 EventKit / 隧道 / BYOC / 小组件实机交互仍需本机 GUI 复核。

---

## 2026-12-23 追加修订（CachyOS build 144–145、Android build 113–114；macOS / 小米手环未改动）

- **下载**：
  - CachyOS / Arch Linux 最新：[build 145 安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-145-x86_64.pkg.tar.zst)（SHA-256 `df80b3a0a3714f62aac248219b8265007f54be3922020d9de78def30d3a0b91b`，Qt 6 + Kirigami 6，`x86_64`）；同时保留 build 143–144 与历史版本。
  - Android 最新：[build 114 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build114-preview.apk)（SHA-256 `23d3cc3b20d898cb5d8562ae2ccf1190b7170b7f3b29d57bbc983ed35e852fa8`，versionCode 114 / versionName 1.2.0，minSdk 26 / targetSdk 35，沿用开发签名）；同时保留 build 112 与历史预览包。
  - 小米手环保持 [1.1.11 RPK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.rpk)，macOS 保持 build 61，本轮均未改动。
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`。
- **学习专注目标支持自定义输入（CachyOS / Android）**：
  - 番茄钟与正向计时的目标选择新增「自定义目标…」：输入名称后，优先复用当前学期未完成同名待办；没有则创建新待办目标（预计 2 个番茄、日常重要优先级）并设为当前专注目标。
  - CachyOS：新增 `AppState.setFocusTargetTitle(title)`；`StudyFocusView` 目标菜单加入「自定义目标…」与弹窗（`ValueField` 回车/确定提交，`qmllint` 通过）；后续 build 145 修正弹窗内容列宽度，修复说明文字与输入框超出窗口右侧。
  - Android：`StudyScreen` 目标下拉加入「自定义目标…」与 `ClassFlowFormDialog` 输入框（自动聚焦、回车提交）；抽离纯函数 `resolveCustomFocusTarget()`；自定义项与「自由专注 (不绑定任务)」统一单行高度。
- **验证与产物**：
  - CachyOS：相关 GUI 回归 **5/5** 通过；`dist/classflow-1.2.0-145-x86_64.pkg.tar.zst`（SHA-256 `df80b3a0a3714f62aac248219b8265007f54be3922020d9de78def30d3a0b91b`）打包、桌面文件与 MCP 30 工具校验通过并安装为 `classflow 1.2.0-145`。
  - Android：`:app:testDebugUnitTest` app **239** + hyperos-adapter **2**（共 **241** 项）通过；`:app:assembleRelease` 成功，产物 `dist/ClassFlow-Android-1.2.0-build114-preview.apk`（SHA-256 `23d3cc3b20d898cb5d8562ae2ccf1190b7170b7f3b29d57bbc983ed35e852fa8`）；预览构建已覆盖安装到红米 K90 至尊版与联想 Y900 11（版本 114，数据保留）。
  - `[UNVERIFIED]` 自定义目标输入后的实际专注结算/多端同步与其他机型仍需后续真机复核。

---

## 2026-12-23 追加修订（CachyOS build 143；Android / 小米手环 / macOS 未改动）

- **下载**：
  - CachyOS / Arch Linux 最新：[build 143 安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-143-x86_64.pkg.tar.zst)（SHA-256 `457e045c653c4870bb5d058a774750e7c62e7990d6546044a1053df8f7169251`，Qt 6 + Kirigami 6，`x86_64`）；同时保留历史版本。
  - Android 保持 [build 112 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build112-preview.apk)（SHA-256 `464fa3e1452600a2a30ee2808973afd377cdd205efdfc463a531bdba26cb3150`），小米手环保持 [1.1.11 RPK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.rpk)，macOS 保持 build 61，本轮均未改动。
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`。
- **CachyOS build 143（课程/日程详情交互修复）**：
  - **删除 / 停课确认弹窗无响应**：`ConfirmDialog.qml` 重写后内部 `Text` 的 `id: messageText` 与根对象 `property string messageText` 重名，导致 `openConfirm()` 抛错、`open()` 未执行；重命名内部 id 为 `messageLabel`，修复详情左下角垃圾桶、本次停课及所有走 `showConfirm` 的确认弹窗。
  - **「开启课程专注」对齐 macOS**：新增 `AppState.startFocusForCourse(courseId, courseTitle)`；在当前学期未完成待办中按 `courseId` 或 `courseName` 复用，否则创建「`课程名` 课前预习与复习」待办（关联课程 ID/名称、预计 2 个番茄、优先级「日常重要」、插入列表首位），设为当前目标并跳转学习页，不再直接启动无关联番茄钟。
- **验证**：
  - GUI 回归：`M4ConfirmDialogTest.OpensFromAnActiveNonModalPopup`、`M4FocusParityTest.StartFocusForCourseLinksOrCreatesTaskAndJumpsToStudy`、`DetailTextAndPreferredModeMinutesPersist`、`M4FocusHistoryTest.ClearWritesTombstonesToPreventResurrection` 共 **4/4** 通过；`qmllint` 通过。
  - `scripts/package_cachyos.sh` 构建、桌面文件与 MCP 30 工具校验通过；本机已安装 `classflow 1.2.0-143`（重启应用后生效）。`[UNVERIFIED]` 确认弹窗实际点击删除/停课写入与学习页交互需重启后真机点击复核。

---

## 2026-12-23 追加修订（Android build 111–112、小米手环 1.1.11；macOS build 61 / CachyOS build 142 未改动）

- **下载**：
  - Android 最新：[build 112 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build112-preview.apk)（SHA-256 `464fa3e1452600a2a30ee2808973afd377cdd205efdfc463a531bdba26cb3150`，versionCode 112 / versionName 1.2.0，minSdk 26 / targetSdk 35，沿用开发签名）；同时保留 build 111 与历史预览包。
  - 小米手环 10 / Vela：[1.1.11 快应用 RPK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.rpk)（SHA-256 `1ace99978e58394b81e7e2ba4bc69a1692326cf50bbbe2176b2d58d27527fedc`，正式包名 `org.classflow`，versionCode 13，空课表快照，由手机推送实时写入；与 Android APK 同开发签名证书）；[源码 ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.1.11-xiaomi-band.zip)（SHA-256 `f76517e7c47c0dd5261f9615baee833d3bcf824c5f0efcd15f39df4c6841f370`，不含个人课表）。
  - CachyOS / Arch Linux 保持 [build 142 安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-142-x86_64.pkg.tar.zst)（SHA-256 `3d7b9ca61ec56f07caacd5c4b063953e91c6407110ef8522da360a341b71dfa1`）；macOS 保持 build 61，本轮未改动。
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`。
- **Android build 111–112（手机 → 小米手环真实课表推送）**：
  - 新增 `BandSyncManager.serializeScheduleData`：序列化学期、节次、课程周次矩阵、重复日程、日程 ID 与 `ScheduleException` 单次异常（停课/删除、换教室、调课、补课）。
  - 新增 `BandWearableBridge` 与 `xms-wearable-lib_1.4_release.aar`：通过官方小米 Wearable SDK 完成蓝牙权限检查、`DEVICE_MANAGER` 授权、`/pages/index` 拉起、`__hs__` 握手、分片发送 `band_schedule` 与回执超时处理；AndroidManifest 声明 `BLUETOOTH_CONNECT`/`SCAN`（API 31+）与旧版蓝牙/定位权限。
  - 偏好设置 → 通用新增「小米手环 / 推送课表到手环」，首次请求蓝牙权限；`MainScreenHost` 在课表/异常/日程/学期变动后 1.5s 防抖自动推送，手动推送与自动推送共用同一链路；`versionCode` 升至 112。
- **小米手环 1.1.11**：
  - 改为标准 Vela `src/` 工程：`@system.interconnect` 接收分片课表并持久化到 `classflow_schedule_v1`，应答 `band_schedule_ack`；空课表快照（不提交个人数据）作为离线兜底，手机推送后实时覆盖。
  - 手环端投影支持异常（停课/调课跳过原实例、换教室覆盖地点、调课/补课在目标日期生成新实例并标记）、最多 2 条后续大卡片；每 30 秒检查今日安排，课前 10 分钟与开始时刻触发 3 次短震 + 8 秒横幅（仅快应用前台运行有效）。
  - **右滑小部件 `[BLOCKED]`**：1.1.9–1.1.10 实测旧式 JS 卡片、带 `minCardPlatformVersion`/`sizes`/`deviceTypeList`/`targetManufacturers` 的 JS 卡片与 `type: "lite"` 轻卡（含 `schedule.js`/`.template.json`/`.css.json`）均未出现在小米手环 10「小部件」列表；判定该入口不接受第三方侧载快应用卡片，需平台侧支持/白名单。仓库保留标准 `router.widgets/schedule` 源码，不声称已实现。
- **验证与边界**：
  - Android `:app:testDebugUnitTest`：app **238** + hyperos-adapter **2**（共 **240** 项）通过；`:app:assembleRelease`（R8 + 资源收缩，versionCode 112）成功，产物 `dist/ClassFlow-Android-1.2.0-build112-preview.apk`。红米 K90 至尊版（`M332BF`/`96f15296`）调试预览包实机验证手动/自动推送，均显示「已推送到手环（第17周）」并收到手环回执 `[VERIFIED]`。
  - 手环 1.1.11 经 AstroBox 2.2.6 实机安装（进度 100%）并切回小米运动健康显示已连接；异常数据发送与回执链路 `[VERIFIED]`；手环端异常投影显示、震动/横幅实际触发与前台限制效果仍 `[UNVERIFIED]`；右滑小部件 `[BLOCKED]`。
  - CachyOS build 142 与 macOS build 61 延续前轮验证记录，本轮未改动。

---

## 2026-12-23 追加修订（Android build 108–110、CachyOS build 142；macOS 未改动）

- **下载**：
  - Android 最新：[build 110 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build110-preview.apk)（SHA-256 `9878913882c75671834bf4f436761612e55a210d1770f16b88d6dbf6e8e1d1dc`，versionCode 110 / versionName 1.2.0，minSdk 26 / targetSdk 35，沿用开发签名）；同时保留 build 108–109 与历史预览包。
  - CachyOS / Arch Linux 最新：[build 142 安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-142-x86_64.pkg.tar.zst)（SHA-256 `3d7b9ca61ec56f07caacd5c4b063953e91c6407110ef8522da360a341b71dfa1`）；同时保留历史安装包。
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`。
- **Android build 108–110**：
  - **日视图字号**：修复手机端调整“字体大小”时日视图卡片不跟随的问题；`CourseCard(isSingleDayView)` 在单日视图使用完整 `cardFontSize` 不再套用竖屏周视图 10.5sp 上限，恢复完整起止时间显示并按卡片高度限制标题行数。
  - **周/日切换重做**：重新设计 macOS/CachyOS 风格分段控件并移除 Material 默认黑色 ripple；改为 `animateDpAsState` 白色滑块平滑移动，平板轨道 88×28dp/滑块 38×20dp，手机轨道 64×26dp/滑块 26×18dp，保留 48dp 触控高度；Y900 11 平板已安装 build 108–110 截图确认。
  - **审计修复**：`MainActivity.onStart/onStop` 直接同步 ViewModel 前后台状态；自动同步循环延迟后检查前台状态；专注计时 `SavedStateHandle` 按字段差异写入并每 15 秒节流；编辑日程移除排除日期轮换 UUID 时迁移关联异常并清理墓碑；云同步设置修改草稿时清除陈旧保存/测试提示，手机端“多端同步”改上下布局；弹窗禁用态按钮提高对比度，确认/选项弹窗正文与选项支持滚动。
- **CachyOS build 142**：
  - 修复合并云同步卡片后选择“关闭”驱动时保存/操作行被隐藏、无法保存关闭状态的问题；`syncActionRow` 始终可见。
  - 周期任务完成后生成后继前按 ID 去重，避免“完成→取消完成→再完成”生成重复后继任务。
  - 主窗口显示伴随弹窗及托盘伴随弹窗可见时主动 `refreshLiveSnapshots()`，减少主窗口隐藏后剩余/下一项倒计时滞后。
  - 验证：增量构建通过；周期任务与设置 QML 加载针对性 ctest 2/2 通过；安装包打包、桌面文件与 MCP 30 工具校验通过并安装为 `classflow 1.2.0-142`。
- **验证与边界**：
  - Android build 108/109/110 release 构建成功并已安装到联想 Y900 11（`TB711FU`/`HA2KJP88`）核对新分段切换；手机端日视图字号修复与手机实机复验因当前无手机连接标记为 `[UNVERIFIED]`。
  - CachyOS 针对性测试 2/2 通过；macOS 端本轮未改动（无 Mac 真机验证条件）。

---

## 2026-12-22 追加修订（Android build 104–107、CachyOS build 137–141；macOS 未改动）

- **下载**：
  - Android 最新：[build 107 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build107-preview.apk)（SHA-256 `0f2c49b112fb9b6e8ffafd9ac5e7341eb8002f257c9816c4d3b68a46f43de8ad`，versionCode 107 / versionName 1.2.0，minSdk 26 / targetSdk 35，沿用开发签名）；同时保留 build 104–106 与历史预览包。
  - CachyOS / Arch Linux 最新：[build 141 安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-141-x86_64.pkg.tar.zst)（SHA-256 `2a152b48dc438f1fd8ebb5b5d8e04f3a482870c73b5c08474a8add7a5c79524e`）；同时保留 build 137–140 与历史安装包。
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`。
- **Android build 104–107（手机端统一与精修）**：
  - build 104：手机端统一悬浮胶囊底部导航并移除竖屏侧栏；日程/学习页紧凑降噪与 48dp 触控热区；编辑类弹窗保持居中并按键盘/系统栏收缩；手机端隐藏巨幕周表 (XL) 入口。
  - build 105：新增 `ClassFlowDialogChrome.kt` 统一全部弹窗框架、标题栏、胶囊操作、确认/选择/表单弹窗与下拉菜单，移除白色顶部条；手机端组件设置仅保留 下节/今日/周课表 预览，周次弹窗与日程日期弹窗统一 280dp 左对齐。
  - build 106：手机课表卡片启用“格子内显示上课时间”（紧凑卡片显示开始时间，宽屏保留完整起止时间）；日视图不再绘制周视图的今日列透明高亮；云同步服务、WebDAV/S3 配置、访问密钥、保存与连接测试合并为单张“云同步服务 (BYOC)”卡片。
  - build 107：修复手机横屏课表顶栏与平板不一致——横屏窗口约 853dp 宽时改用平板单行顶栏（标题左侧、周/日切换与工具右侧），移除 `< 本周 >` 内联步进器与两行堆叠，控件统一平板尺寸。
  - 真机验证：红米 K90 至尊版（`M332BF` / `96f15296`）安装隔离预览包 `org.classflow.preview` build 106/107（保留真实云端数据）并截图核对周/日视图、云同步单卡片与横屏顶栏；旧 `org.classflow` build 25 保持未动。
- **CachyOS build 137–141（弹窗统一与细节修复）**：
  - build 137–140：统一弹窗标题栏、背景、圆角与胶囊操作；修复 `ScrollView` 滚动条导致的标题/内容错位与 `SheetBackground` 圆角边框覆盖；恢复设置时间表中编辑/新建入口；相关 QML 加载与交互测试通过。
  - build 141：云同步设置合并为单张 `syncServiceCard`（同步驱动、WebDAV/S3 字段、保存/测试/清除凭据按钮同卡）；日视图移除今日列透明底色与描边；相关 UI 测试与打包校验通过，已安装为 `classflow 1.2.0-141`。
- **验证与边界**：
  - Android：build 104/105 记录 app 238 + adapter 2（240 项）JUnit 通过及 R8 release 构建成功；build 106/107 完成 debug/release 构建与上述真机截图验证，未重跑全量单元测试。`[UNVERIFIED]` 长期后台通知送达、Doze、系统日历写入、其他 Android 设备与横竖屏全量弹窗复验。
  - CachyOS：build 137–140 记录 GUI CTest 83/83 通过；build 141 运行设置/QML 加载针对性 ctest 通过；安装包内置桌面文件与 MCP 30 工具校验通过。
  - macOS 端本轮未改动（无 Mac 真机验证条件），后续单独提交与验收。

---

## 2026-12-22 追加修订（Android build 103：设置输入草稿跨进程保存）

- **下载**：Android build 103 [预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build103-preview.apk)（SHA-256 `1c4f1f6ab5f25dedab119d8db518e50728a327a3ab7c0db21da75c926a8dec22`，versionCode 103 / versionName 1.2.0）；历史 build 92–102、CachyOS build 134–136 与 macOS build 61 继续保留；完整校验见 `SHA256SUMS.txt`。
- **变更**：
  - 偏好设置/课表外观/小组件设置：`MainActivity.onStop` 调用 `ClassFlowViewModel.flushSettings()`，取消 250ms 设置防抖并立即保存 `AppSettings`、刷新小组件，进程被回收后恢复最新设置。
  - 云同步设置页：输入即时更新内存镜像并加密写 `EncryptedSharedPreferences`，`onStop` 强制 flush 内存草稿，重开/进程重建后恢复最新输入。
  - AI/ChatGPT 设置页：Tunnel ID/运行密钥草稿保存在加密存储 `connection_draft_json`，编辑防抖写入 + `onStop` 强制 flush，重开后回填未保存草稿；保存/移除密钥清理草稿。
  - 设置时间表编辑：编辑目标与名称、固定时长、单节分钟数、各节起止时间通过 `rememberSaveable` Saver 恢复，进程重建后继续编辑。
  - 验证：app 238 + adapter 2（240 项）JUnit 通过；R8 release 构建成功并在 Y900 安装 build 103 冒烟无崩溃/ANR。`[UNVERIFIED]` 外部网络/系统日历/ChatGPT 隧道/Doze/系统字体缩放/物理旋转/软键盘/手机端小组件。

---

## 2026-12-22 修订（Android build 102 + CachyOS build 136 + macOS build 61，三端同步）

- **下载**：
  - macOS build 61：[DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [48 屏展示包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)
  - CachyOS / Arch Linux build 136：[安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-136-x86_64.pkg.tar.zst)（SHA-256 `38ada8eaa5161f315cc1267f19e6254688292b7e67c8dbab3737364eae3ed151`；同时保留 build 133–135）
  - Android build 102：[预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build102-preview.apk)（SHA-256 `e13ad6b945f40d35905af8911fc9f9eb30b1793171c917556375b8f2e09267d4`，versionCode 102 / versionName 1.2.0，minSdk 26 / targetSdk 35，沿用开发签名；同时保留 build 92–101 预览包）
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`；历史 preview / 安装包继续保留在 Release 中。
- **Android build 92–102（平板 UI 精修、双代理深度审计、性能/功耗/安全加固与工程项收尾）**：
  - **macOS 视觉与交互**：底部悬浮胶囊按 `WakeUpTabBar.swift` 重做（移除白色 sheen 条/重影，`regularMaterial` 近似色、发丝边、accent 14% 选中胶囊与下划线、外 48dp/内 40dp 全胶囊圆角）；全局 `.material` 胶囊与弹层/菜单清除多余白色渐变；日程页顶栏按 macOS 顺序（日期 → 周选择 → 弹性空白 → 回到今日 → 七日条 → 新建），Y900 竖屏/≥760dp 有效宽度启用课程/待办双栏；竖屏左侧栏移除并复用底部胶囊；页头文字、胶囊、分段控件与系统栏图标按整图+scrim 的壁纸明暗双向适配；共享 WCAG gamma 2.4 前景色（黑 88%/白）用于课表卡片、表头、全天行与日程 Hero；学习页/日程页/课程卡片/小组件颜色与空态文案继续对齐 macOS 48 屏。
  - **工程项收尾（build 102）**：`Course/CalendarEvent/StudyTask/TimelineItem` 编辑目标通过 `DraftSavers` 与 `ScheduleDraftListSaver` 跨进程恢复，`ScheduleAddDialog`/`CourseAddDialog`/`CourseEditDialog` 全部字段跨进程保存；Study 外层与 Agenda 两栏/单栏改为完整 `LazyColumn` 逐行虚拟化，配合 `SectionCardSegment` 保持卡片圆角/发丝边无缝；课程详情操作条、学习/日程任务勾选与筛选、日程顶栏等紧凑控件扩展 48dp 触控热区（视觉尺寸保持 macOS 参考）；`configChanges` 增加 `fontScale|locale|layoutDirection`，配置变化不再重建丢弹窗；`SaveableStateHolder` 保留各 Tab 筛选/滚动；`FocusTopBar` 改为 Shell 内容流顶部条不遮挡页头。
  - **数据/同步/通知/小组件/自动化审计修复**：`StudyTask` 时间戳整秒 UTC 兼容 Swift；`.classflow` REPLACE 为保留课程内被替换 schedule 写墓碑、MERGE/重载保留旧 `dailyMinutes`；强制拉取空学期保留本地/云端学期；macOS 扁平 `settings.json` 导入合并；`reloadAllAsync` IO 读取并保留恢复周次；active 学期节次时间同步；`TimelineProjection` 非 CUSTOM 超范围课程 ghost 对齐 mac；系统日历同步校验外部事件/提醒；专注后台通知动作按墙钟补算、手动结算不误进休息/多计番茄、休息结束 Alarm 清理通知；提醒队列缓存元数据避免 3 秒全量重建；自动同步/通知轮询前台门控；Glance 四类 Receiver `goAsync()` 等待统一合并刷新队列、时钟广播共用队列、`saveAndUpdate` 不再递归触发；ChatGPT 服务退避/204 让步/保留启动失败状态；自动化 Store 与 `CourseDataManager` 共享锁+基线冲突检测；Keystore fail-closed 捕获/恢复与同步凭据内存镜像；备份/设备迁移排除加密凭据；学习统计 DST 安全；大 JSON 导入 16M 字符、IO 解析落盘；下载/导入/壁纸/列表/刷新等多项性能与耗电优化。
- **CachyOS build 134–136（本地提交已推送）**：
  - build 134：专注暂停/继续双重累计修复、任务 `targetMinutes`、通知刷新补齐、学期/课程/日程级联删除与墓碑、云同步并发/安全加固、ICS 导出过滤与导入 TZID/UTC、S3 分页保护、日程分钟模型隔离，以及课表/专注/小部件视觉精修。
  - build 135：课表布局性能、Agenda Popover 锚点、统计与 ICS 时区对等修复。
  - build 136：同步持久化 sequence 领先 manifest 时重新发布本地快照。
- **验证**：Android app **238** + adapter **2**（240 项）JUnit 通过；R8 release 构建成功并在联想 Y900 11（HA2KJP88）安装 build 102 验证横屏主课表/日程/学习、课程详情与竖屏宽度自由窗口日程，无 FATAL/ANR；CachyOS build 134–136 为本地既有提交与已打包产物（相关验证记录见 `docs/CACHYOS_MACOS_PARITY.md`，本轮未改动 CachyOS 代码）。`[UNVERIFIED]` 真实 BYOC 往返、系统日历写入、ChatGPT 隧道云端、锁屏 Doze、系统字体/语言切换、真机物理旋转、软键盘与手机端小组件仍待真机验收。

---

## 2026-12-21 修订（Android build 91 + CachyOS build 133 + macOS build 61，三端统一发布）

- **下载**：
  - macOS build 61：[DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [48 屏展示包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)
  - CachyOS / Arch Linux build 133：[安装包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-133-x86_64.pkg.tar.zst)（SHA-256 `a2487e395e7d5fd63859929903c715224096a93e10e64c062359a7214fd5cf7d`）
  - Android build 91：[预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build91-preview.apk)（SHA-256 `cb169057d1154fd25d2822cc6a63d3fbfca9999338ca678ae6284735183eef99`，versionCode 91 / versionName 1.2.0，minSdk 26 / targetSdk 35，沿用开发签名）
  - 完整校验清单见 `SHA256SUMS.txt`，各附件另附独立 `.sha256`；历史 preview / 安装包继续保留在 Release 中。
- **Android build 30–91（本轮主体：平板 UI 与交互重建，按 macOS 48 屏逐项对齐）**：
  - **自适应壳与导航**：使用 Material 3 WindowSizeClass 与可用窗口宽高/字体缩放分级；Compact 底部 NavigationBar、Medium/Expanded 竖屏 NavigationRail、Expanded 横屏全宽画布 + 悬浮底部毛玻璃胶囊（日程/课程/学习）+ 独立设置按钮；`ClassFlowViewModel` + `SavedStateHandle` 持久化 tab/学期/周次/视图/设置分类，`FocusTimerState` 让专注计时跨 tab、旋转与进程重建保持；保留 edge-to-edge、系统 Insets、ripple、Android 预测式返回 / `BackHandler`；弹层按宽度在锚定非模态 Popover 与模态 Dialog / BottomSheet 之间切换（Android 12+ 跨窗口模糊，不可用时安全降级）。
  - **macOS 视觉与信息层级**：主题 token 对齐系统蓝 `#007AFF`/`#0A84FF`、中性表面/分隔/文字与错误红；课程/日程卡片、网格几何（10/44/4/4dp）、今日列、当前时间线及“已停/调课”状态；偏好设置固定 530×530 与七页分类；课程详情/编辑、日程与待办统一表单、作息方案、上课时间、学期管理、课表外观与皮肤、事项管理、导入预览、粘贴 JSON、颜色/周次/目标选择器、快捷六宫格等按 macOS 参考尺寸、文案、层级与锚定位置重做；修复课程/日程文字水平/垂直居中及标题行对齐；学习页“最近专注记录”、统计指标/趋势/热力图/学科环形与空态对齐；移除平板无意义的 macOS 桌面“悬浮计时”按钮。
  - **桌面小组件**：四类 Glance 组件——2×2 下节 (S)、4×2 今日 (M)、4×4 周课表 (L)、6×4 巨幕周表 (XL)，支持智能双视图 / 仅课程 / 聚焦周表与智能适配 / 全天时间轴，L/XL 独立显示设置并兼容迁移旧配置；`WidgetPalette` 统一 macOS 中性配色，卡片半透明填充 + 顶部高光 + 描边，时间轴刻度分档、日期范围排版与课程/日程卡形态对齐；设置页实时预览恢复 macOS 精确规格；修复下节过滤与课程重叠的日程、主题/设置变更即时刷新、15 分钟回退刷新与午夜跨周，小组件深链等待目标卡片定位后按与主界面相同的位置打开详情。
  - **通知**：补齐课程/日程/待办提醒、全天提醒、每日早间摘要、上课准点二次提醒、系统提示音/静音渠道、稍后 5/10 分钟与查看动作、分类队列统计、测试通知与预览；新增专注常驻进度通知（计时/暂停/继续/结算、完成兜底提醒）与应用内顶部专注条；状态栏静音倒计时纳入日程并按时间选择当前/下一项。
  - **数据、同步与导入**：`.classflow` v2/v1 严格 ZIP 校验与导入预览（合并保留 / 覆盖生成墓碑）、ICS / WakeUp / AISchedule 导入；Kotlin 侧对齐 Build 54–61 Core 语义——ZIP CRC/单条 128MB·累计 256MB/4096 条目/STORE 大小/确定性顺序回归、重复规则 `workday` 别名与 `until_date`/`until`/`untildate` 归一化、`TaskRecurrence` 与后继日期严格大于原点、`Semester.totalWeeks` 1–60、`CourseSchedule` day 1–7 与节次钳制、`WeekPattern` 合法化、ICS `VTIMEZONE`/非活跃周跳过、同步同 UUID 课时原位更新与字段级合并、作息方案快照合并与墓碑；BYOC 云同步凭据迁移到 Android Keystore / EncryptedSharedPreferences 并删除旧明文；保留 Android 独立 4 工具 ChatGPT 隧道、系统日历同步、提醒与小组件刷新链路。
  - **性能、功耗与代码结构**：1Hz 专注计时隔离到时钟叶子（`FocusClockLeaf` / `FocusTimerSummary`，切 tab 与二级页不重建任务/记录/统计）、周投影复用、冲突检测仅作用于课程实例并按日期分组（修复全部卡片显示“!”）、自定义壁纸按最大 2048px 采样解码、移除启动重复写盘、未启用通知时不创建每秒通知更新；拆分 `MainScreenHost`、`FocusTimerState`、`FocusNotificationController`、`NextScheduleItem`、`StudyStatistics`、`EntityManagerDialog`、`WidgetsAndAppearanceDialogs`、导入预览与设置分页，结构见 `docs/ANDROID_CODE_STRUCTURE.md`。
  - **验证与产物**：`testDebugUnitTest` app **182** + hyperos-adapter **2**（184 项）全部通过；`:app:assembleRelease` 成功并直接安装至联想 Y900 11（TB711FU，Android 17 / SDK 37，ZUXOS 2.5.11.118），横屏主窗口、偏好设置七页、编辑弹层、学习/统计、通知布局、四类小组件设置预览与桌面现有四类小组件、导入预览浅/深色已真机截图核对；`dist/ClassFlow-Android-1.2.0-build91-preview.apk`（14,754,699 字节），历史真机截图归档 `docs/showcase/android-2026-12-20/`（README 记录 build 50–65 截图与验收边界）。
  - `[UNVERIFIED]` 竖屏 NavigationRail 逐屏、分屏/自由窗口长时间使用、系统大字体、IME 键盘、手机端小组件重做、通知后台实际送达与贪睡、BYOC 实际连通（测试时校园网 captive portal 拦截）、ChatGPT 隧道云端调用、系统日历真实写入，以及当前桌面仍为 focusedGrid 的 XL Smart 实机截图。
- **CachyOS build 130–133（对齐上游 macOS Build 54–61）**：
  - build 130：移植 Build 54–55 Core 修复（ZIP CRC/累计上限/STORE、ICS 学期窗口与 DST `VTIMEZONE`、重复别名与模型越界钳制、同 UUID 课时原位更新）。
  - build 131：拆分周课表 (L) 与巨幕周表 (XL) 显示模式/时间轴设置（`AppSettings`、v2 IPC、plasmoid、独立设置卡片与旧配置自动继承迁移）。
  - build 132：plasmoid 使用 FolderListModel 监听 `database.json`（300ms 防抖 + 刷新排队）并保留 5 分钟轮询兜底，数据库/设置写入后桌面小组件立即刷新。
  - build 133：移植 macOS Build 61 Core 修复——`PomodoroTask.updatedAt` 与字段级任务合并、单调保护专注统计/完成状态与课程绑定成对补全；`WeekPattern` 规范化与 `canMergeOverlappingSchedules` 双重约束、课程 UPDATE 字段合并、`pomodoroRecord` DELETE 墓碑；`ScheduleMutationCoordinator` 空 `futureWeeks`、`TaskRecurrence` 前缀日期、ICS 属性参数解析与单遍反转义；peer 修订读取失败保留游标重试、S3 分页保护。
  - **验证与产物**：GUI CTest **78/78**、Headless CTest **57/57**、`qmllint` 与包内校验通过；本机已安装 `classflow 1.2.0-133`；`dist/classflow-1.2.0-133-x86_64.pkg.tar.zst`（5,212,818 字节）。
- **macOS build 61**：上游最新构建原样保留，完整说明见下方既有 build 61 章节（ClassFlowCore 119/119、macOS 211/211、针对性复测 24/24）。

---

## 2026-12-21 修订（macOS build 61，P0/P1 全面收尾、潜藏 Bug 修复、性能与能耗优化、UI 精修及代码结构化重构）

- **macOS build 61**：[DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)
- **本轮整体收尾**：
  - 完成全部 P0、P1 任务，覆盖潜藏 Bug 修复、性能与资源优化、UI 精修、代码结构化拆分及跨模块稳定性加固。
  - 对核心逻辑、macOS 客户端与 Widget Extension 进行集中复查，清理已发现的问题并完善相关实现。
  - P2 任务本轮未实施：备份包 v3 checksum 纳入 settings、CachyOS / Android 行为同步。
- **稳定性与正确性**：
  - 针对本轮发现的潜藏 Bug 进行修复，重点覆盖核心逻辑、客户端交互、状态更新与模块协作路径。
  - 完成 P0/P1 范围内的针对性回归检查，避免修复引入新的行为回归。
- **性能、功耗与内存优化**：
  - 完成通知、小组件及相关数据处理路径的性能与资源使用优化。
  - 减少不必要的重复计算、对象构建与状态更新，改善后台运行及界面刷新效率。
  - 对高频执行路径和资源管理进行进一步整理，降低不必要的 CPU、内存及后台活动开销。
- **UI 与代码结构**：
  - 完成 macOS 界面细节与交互体验精修，统一相关视觉和行为表现。
  - 推进代码结构化拆分，降低模块耦合，改善职责边界与后续维护性。
  - 完成 Neon 终审及相关问题收尾。
- **验证与打包**：
  - ClassFlowCore 测试 **119/119** 通过。
  - macOS 测试 **211/211** 通过。
  - 针对性复测 **24/24** 通过。
  - 合计 **330 项测试**通过；针对性复测为额外专项复核，不重复计入上述测试总数。
  - macOS Build 61 打包成功，主程序与 Widget Extension 的 `CFBundleVersion` 均为 **61**。
  - `codesign --verify --deep --strict` 验证通过。
  - 成功生成 macOS arm64 DMG、ZIP 与 `.app` 安装产物。

`[VERIFIED]` Core Engine **119/119**、macOS **211/211** 测试通过；专项复测 **24/24** 通过；Build 61 App / Widget 打包及 strict codesign 验证通过。

`[UNVERIFIED]` 真实 EventKit 写入与清理场景、真实 tunnel-client 子进程运行与清理、长期息屏后台功耗曲线、小组件实机交互及长期运行表现仍需实际设备验证；CachyOS / Android 对应行为同步及 P2 项目尚未完成。

---

## 2026-12-21 修订（macOS build 60，潜藏 Bug 修复、通知/小组件性能功耗优化、WCAG UI 精修与 Core 同步加固）

- [macOS build 60 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（CachyOS build 129 安装包与 Android build 28 预览 APK 保留，校验见 `SHA256SUMS.txt`）
- **通知与专注（降功耗 + 可靠性）**：
  - `AppState.rebuildNotifications` 依据实际提醒 ID/时间/内容/选项计算计划签名；唤醒、4 小时周期、跨日刷新在计划未变化时跳过“清空全部待发通知再重新添加”，仍刷新应用内 HUD 调度；`scheduleReminders` 返回是否实际完成调度，未授权时不误标已应用。
  - `upsertFocusCompletionNotification` 等待异步移除完成后再添加；HUD 关闭时的即时完成通知使用独立请求标识，避免被并发 fallback cancel 误删；`CalendarAlertPlan.make` 预计算活跃课程一次，移除逐事件重复过滤分配。
- **小组件正确性、归档性能、能耗与隐私**：
  - 周课表当前时间线改用真实 entry 时间（不再被 `yyyy-MM-dd` 午夜日期固定为 00:00），L/XL 与设置预览恢复红色当前时刻线。
  - `upcomingTransitionDates` 在 4 条上限内优先保留最近 transitions，不再被午夜锚点挤掉密集刷新窗口内切换；`prioritizeTodayItems` 对全部已结束 schedule 返回空态而非回显旧课；过期 >14 天快照同时清空旧 `weekSchedule`/`nextWeekSchedule`。
  - 密集网格链接总数硬上限 36（课程优先，超限课程也降级静态卡），保留 Build 56 的归档稳定策略；区块车道布局移出 `GeometryReader`，next-start 改为按列二分查找替代 O(n²) 扫描；Smart XL 不再无条件构建未使用分支的布局数据。
  - `WidgetDataStore` 移除世界可读的 `/tmp/classflow_widget_data.json` 回退，App Support/容器候选去重、文件权限 `0600`、写入全失败时上报错误、读取多候选时选择修改时间最新的有效快照。
  - `WidgetSettingsTab` 在数据版本/外观变化时刷新缓存预览，显示设置变更不再重复生成/写盘两次；`makeWidgetTimelinePayload(now:)` 使用注入时间计算周次。
- **macOS 交互、UI 对比度与结构**：
  - 修复学习页休息阶段点击任务“开始”会误启动休息计时的问题；任务行“开始”现在跳过休息态直接进入专注，并在专注完成时轮换引语。
  - 快捷网格/空白槽位弹窗转 sheet/设置窗口统一通过 `ClassFlowPresentation.afterPopoverDismissal` 延迟 180ms，避免首次点击被 popover 关闭吞掉。
  - `Color.resolvedAppearance` 新增基于 WCAG 相对亮度（阈值 0.179）的 `foreground`，统一修复课程卡片、Agenda Hero、周表表头/全天胶囊、小组件课程卡、提醒 HUD 的粉彩预设低对比度；暗色表头珊瑚 fallback 徽章改用深色墨、状态徽章/菜单栏“进行中”与“即将开始”、浅色模式默认粉彩壁纸的网格指导线与槽位 hover 同步精修；新增完整预设色对比度回归。
  - 统计缓存签名改为完整记录/任务内容指纹（同数量同分钟但分布变化时趋势/环形图也会刷新）。
  - 同步设置凭据支持 500ms 防抖自动保存、新增显式“保存配置”按钮与状态提示，清空密码/AK/SK 后会从钥匙串删除（新增 `CloudSettings.deleteSecret`）。
- **潜藏 Bug、深链与性能**：
  - MCP `calculateCurrentWeek` 改用与 App 一致的周一 `WeekCalculator` 并采用当前时区，修复非周一开学日期周次相差一周；组件深链按 occurrence ID 末尾日期只生成目标教学周，不再主线程遍历整个学期。
  - 隧道健康文件读取移至后台 utility 任务；自动化取消清理过期预览在下次确认时释放；`AppState.updateWidgetData` 返回生成 payload 供刷新按钮复用。
- **Core Engine 与同步**：
  - 多异常按“单次删除 > cancel > reschedule > room_change > makeup”确定性优先级合并（与输入顺序无关），未知/未来异常类型不再被误当作停课；`TimelineEngine` 与 `CalendarEventProjector` 同步忽略无法识别的异常。
  - ICS 导入解析完整属性参数，支持 UTC `Z` 与 `TZID=` 转换到目标时区并正确计算跨日/星期，嵌套 `VALARM` 的 `DESCRIPTION` 不再覆盖 VEVENT 描述；ICS 导出按学期时间窗生成含 DST 转换（如 America/New_York 同时含 -0400 与 -0500）的 VTIMEZONE，并修复描述换行被二次转义。
  - `SyncEngine` 发布 snapshot/manifest 时使用实际上传批次最后序号（上传期间新增操作不再被提前广播）；peer 游标仅应用到实际成功读取的数据，瞬时 snapshot/list 读取失败会在下次同步重试；重启后若持久化本地序号领先自身 manifest，会发布最新本地快照而非被旧云端覆盖。
- **验证与打包**：`ClassFlowCore` **98 项**、macOS **198 项**测试通过；Build 60 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过。

`[VERIFIED]` 核心引擎 **98 项**、macOS **198 项**测试通过；Build 60 App/Widget 签名、DMG、MCP 与 48 屏导出通过。`[UNVERIFIED]` 真实 EventKit 大量映射清理耗时、长期后台功耗曲线、真实 tunnel-client 子进程清理与 CachyOS 端 Build 60 对应同步变更。

---

## 2026-12-21 修订（macOS build 59，修复切换 L/XL 显示设置时小组件预览回退旧/示例数据）

- [macOS build 59 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（CachyOS build 129 安装包与 Android build 28 预览 APK 保留，校验见 `SHA256SUMS.txt`）
- **显示设置预览回退旧/示例数据修复（build 59，本轮核心）**：
  - 根因：设置页 `WidgetSettingsTab.buildResolvedPayload()` 每次切换 L/XL 显示模式都会从磁盘读取 `widget_data.json`；配置保存触发 `updateWidgetData` 后台异步写盘，立即回读存在竞态，可能读到旧/示例课表快照，导致下节 (S)、今日 (M)、周课表 (L)、巨幕周表 (XL) 四个预览全部显示成与真实课表不符的数据。
  - 修复：新增 `AppState.makeWidgetTimelinePayload(now:)` 统一从内存实时课表生成 payload，`updateWidgetData(force:)` 与设置页预览共用同一真源；`WidgetSettingsTab` 预览直接使用实时数据并叠加当前 L/XL 显示配置，配置变更后同步强制刷新快照写入与本地预览缓存，彻底消除对共享 JSON 写盘时序的依赖。
  - 今日课程 (M) 恢复原有「左侧大号日期 + 单列优先列表」布局；撤回未发布的 Build 58 今日 M 双列紧凑实验设置，旧数据中的未知字段会被安全忽略，无需手动清理。
  - 新增回归测试 `widgetSettingsPreviewPrefersLiveScheduleOverStaleStoredSnapshot`：在隔离测试库中创建真实学期/课程，并故意向 `widget_data.json` 写入示例预览快照，断言设置页预览仍展示真实学期、无示例课程且 L/XL 独立配置生效。
- **验证与打包**：`ClassFlowCore` **93 项**、macOS **190 项**测试通过；Build 59 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过。

`[VERIFIED]` 核心引擎 **93 项**、macOS **190 项**测试通过；Build 59 App/Widget 签名、DMG、MCP 与 48 屏导出通过。`[UNVERIFIED]` 实机桌面小组件切换 L/XL 显示模式后的系统刷新时延（预览与写盘路径已通过回归测试）。

---

## 2026-12-21 修订（macOS build 57，周课表 L 与巨幕周表 XL 显示设置独立）

- [macOS build 57 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（CachyOS build 129 安装包与 Android build 28 预览 APK 保留，校验见 `SHA256SUMS.txt`）
- **L / XL 显示设置拆分（build 57）**：
  - `AppSettings` 新增 `widgetExtraLargeDisplayMode` / `widgetExtraLargeTimeRangeMode`；原 `widgetWeek*` 字段专用于周课表 (L)，XL 使用独立字段。旧版设置 JSON 未包含 XL 字段时自动继承原共享值（避免升级后外观突变），保存后写入独立字段。
  - `WidgetTimelinePayload` 新增 `extraLargeDisplayMode` / `extraLargeTimeRangeMode` 与 `resolvedDisplayMode(forExtraLarge:)` / `resolvedTimeRangeMode(forExtraLarge:)`；`WeekOverviewWidgetView` 根据当前 WidgetFamily（L 或 XL）分别选择显示模式与时间轴范围，互相不再污染。旧 `widget_data.json` 同样继承旧共享值。
  - 设置页「小组件」拆成「周课表 (L) 显示设置」与「巨幕周表 (XL) 显示设置」两张独立卡片，各自选择智能双视图 / 仅课程 / 聚焦周表与智能适配 / 全天 08:00-23:00；实时预览按所选尺寸显示对应配置；切换任一配置只更新对应尺寸。
  - `AppState` 小组件内容指纹与 payload 构建同步纳入 XL 字段，配置变更会触发快照写盘与时间线刷新。
- **验证与打包**：新增 `largeAndExtraLargeWidgetDisplayModesAreIndependent` 覆盖旧 payload/旧设置继承与 L/XL 独立序列化；`ClassFlowCore` **93 项**、macOS **188 项**测试通过；Build 57 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过。

`[VERIFIED]` 核心引擎 **93 项**、macOS **188 项**测试通过；Build 57 App/Widget 签名、DMG、MCP 与 48 屏导出通过。`[UNVERIFIED]` 实机小组件注册后的切换交互、CachyOS 端对应设置拆分（尚未同步）。

---

## 2026-12-21 修订（macOS build 56，修复聚焦周表 WidgetKit 占位骨架卡死与归档 CPU/能耗）

- [macOS build 56 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（CachyOS build 129 安装包与 Android build 28 预览 APK 保留，校验见 `SHA256SUMS.txt`）
- **聚焦周表（focusedGrid）卡在系统占位骨架修复（build 56，本轮核心）**：
  - 根因：Build 54 为修复时间线陈旧把 WidgetKit timeline 扩展到最多 48 条 entry，而 WidgetKit 在每次 reload 时会归档全部 entry；聚焦周表同时渲染当天全部课程 + 日程（含每日作息日程可达 90+ 张卡），每张卡又包裹 `Link`，48 份重型视图归档触发 `ClassFlowWidgets` 100% CPU / 超过 WidgetKit CPU 限额，扩展被超时降级，系统持续显示系统占位骨架（diag 报告 90s CPU，栈在 `_ArchivedViewHost.archiveStates`）。
  - 修复：`upcomingTransitionDates` 新增 `lookaheadMinutes`；provider 改为短视界时间线——最多 **4 条** entry（覆盖当前刷新间隔 +5 分钟内的起止切换）并始终保留零点锚点，依靠 15 分钟回退刷新持续重建，不再一次归档全天/次日几十份视图。
  - 高密度网格自适应降载：`WidgetWeekGridView` 卡片数 ≤36 时所有卡片保留深链；>36 张时仅课程卡片保留 `Link`，日程以静态卡片绘制，避免 90+ Link 的归档开销（用户当前 2 门课程 + 93 个日程的聚焦周表仅保留 2 个 Link）。
  - 实测（真实 focusedGrid widget_data，95+ 卡片）：修复前扩展 100% CPU 持续至超限并显示骨架；修复后 XL 时间线 2 条 entry 归档 ~1.0s、Large ~0.9s，`chronod` 记录 `reload: succeeded` 且 `NotificationCenter` 进入 `LIVE` 视图，下一次刷新按 15 分钟排程。
  - 保留 Build 52–55 的紧凑头部、高卡片字号、XL Smart 去重与课程优先通知/数据完整性修复；正常卡片数（≤36）的周表仍全部可点击深链。
- **验证与打包**：`ClassFlowCore` **93 项**、macOS **188 项**测试通过；Build 56 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过。

`[VERIFIED]` 核心引擎 **93 项**、macOS **188 项**测试通过；Build 56 App/Widget 签名、DMG、MCP、48 屏导出以及真实 focusedGrid 数据的 WidgetKit LIVE 视图/归档耗时验证通过。`[UNVERIFIED]` 其他桌面尺寸/长期 WidgetKit 调度与真实 Keychain 场景。

---

## 2026-12-17 修订（macOS build 55，Core/macOS 深度 Bug 修复、性能与对比度精修）

- [macOS build 55 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（CachyOS build 129 安装包与 Android build 28 预览 APK 保留，校验见 `SHA256SUMS.txt`）
- **Core 引擎潜藏 Bug 与数据安全**：
  - `ZipArchive` 解压新增 CRC-32 校验、严格 deflate 结束/长度校验、Store 大小校验、单条目 128MB 与累计 256MB 上限及 4096 条目上限；`createArchive` 按文件名排序输出确定性归档。
  - `Semester` / `CourseSchedule` / `WeekPattern` 解码时钳制 `totalWeeks`（1–60）、`dayOfWeek`（1–7）与节次区间，避免导入/同步异常数据触发闭区间崩溃。
  - `ICSExporter` 跳过非活跃周幽灵课表（`showNonCurrentWeekCourses: false`），VTIMEZONE 偏移/时区缩写按学期时区生成；`CalendarSyncPlanner` 按学期时区解析日程时间。
  - 重复规则兼容 `workday`、`until_date`/`until` 别名；`TaskRecurrence` 统一归一化频次与结束类型，`不重复` 不再生成同日后继，且防御 `nextDay <= originDay`。
  - `SyncEngine` 课时合并优先按 UUID 匹配，同 UUID 日程移动到新星期/节次会正确覆盖本地旧值，不再被重叠启发式吞掉。
- **macOS 客户端修复与 UI/性能**：
  - 专注完成兜底通知改为串行任务链：取消/暂停/结束一定会排在在途 upsert 之后，杜绝已取消专注仍弹出“专注完成”幽灵通知。
  - Agenda「回到今日」通过 `AppState.selectToday()` 同步 `selectedDayOfWeek`，修复新建日程/切换到课表日视图仍落在旧星期的问题。
  - 新增 `SectionTimeValidator`：两处作息编辑弹窗拒绝非 `HH:mm`、结束不晚于开始及节次重叠，非法时禁用保存并显示红色提示。
  - 云同步设置保存 WebDAV 与 S3 两套字段，延迟 Keychain 读取不再覆盖用户已输入密钥，Keychain 写入串行化保证最后一次编辑生效。
  - 新增 WCAG 相对亮度前景色 helper：修正浅色课程/提醒胶囊白字、倒计时徽章与 Agenda Hero「查看详情」深色对比度。
  - MCP `validateDate` 改用 `SharedFormatters` 缓存解析器，消除 2000 行批量导入时约 4000 次 `DateFormatter` 分配。
  - 小组件 `prioritizeTodayItems` 不再夹带已结束条目；WidgetKit 时间线额外包含次日开始/结束 transition，跨午夜后即使刷新延迟也能正确更新。
- **验证与打包**：`ClassFlowCore` **93 项**、macOS **188 项**、Android app **91 项 + adapter 2 项**测试通过；Build 55 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过；CachyOS build 129 安装包保持不变。

`[VERIFIED]` 核心引擎 **93 项**、macOS **188 项**、Android **91+2 项**测试通过；Build 55 App/Widget 签名、DMG、MCP 与 48 屏导出通过。`[UNVERIFIED]` macOS 实机小组件注册后的跨时段自动切换、真实 Keychain 提示场景及 CachyOS build 129 实机验收。

---

## 2026-12-16 修订（macOS build 54，修复小组件停留在 15:30 旧状态的时间线截断）

- [macOS build 54 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（CachyOS build 129 安装包见下方，校验见 `SHA256SUMS.txt`）
- **小组件时间线/状态陈旧修复（build 54，本轮核心）**：
  - 根因：`upcomingTransitionDates` 仅生成未来 6 小时且被 `maxCount: 8` 截断（前缀 7 条 + 零点），而刷新策略又把下一次刷新锚定到 timeline 最后一条（通常是零点），导致上午生成的 timeline 可能只覆盖到下午某个 entry；23:36 时 WidgetKit 仍选中 15:30 的 entry，于是左侧显示「15:30 进行中 / 17:30 还有 120 分后」。
  - 修复：`upcomingTransitionDates` 移除 6 小时视界，生成当天剩余所有课程/日程开始与结束时间 + 零点（默认上限 48 条），`getTimeline` 使用 `maxCount: 48`；新增 `nextTimelineRefreshDate`，刷新策略取「15 分钟后」与「次日 00:00:05」两者较早值，不再被最后一条 entry 推迟到午夜。
  - `getSnapshot` 在非空快照下即使图库预览也会按当前时间 `recomputeLivePayload`，避免预览/持久化快照暴露旧的「进行中/倒计时」标记；新增 `timelineCoversEveningTransitionsAndRefreshesWithinFifteenMinutes` 回归测试覆盖 23:36 场景。
- **同时包含**：build 53 的巨幕智能双视图右栏去重周次标题与智能列表收紧；CachyOS 端已由后续提交更新至 **build 129**（Smart XL 排版精修、圆角安全区、响应式左栏等，见下方）。
- **验证与打包**：macOS **181 项**、`ClassFlowCore` **87 项**、Android app **91 项 + adapter 2 项**测试通过；Build 54 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过。

`[VERIFIED]` macOS **181 项**、核心 **87 项**、Android **91+2 项**测试通过；Build 54 App/Widget 签名、DMG、MCP 与 48 屏导出通过。`[UNVERIFIED]` macOS 实机小组件注册后的跨时段自动切换（依赖 WidgetKit 刷新调度）。

---

## 2026-12-16 修订（macOS build 53 + CachyOS build 129，双端对齐与 CachyOS 性能/结构/UI 精修）

- **macOS build 53**：[DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)
  - Build 52：`WidgetWakeUpHeaderBar` 压缩为单行（周次/星期 + 内联日期范围/学期 + 状态胶囊）；日表头/月轴字号与日期徽章收紧；三个 Widget 配置启用 `.contentMarginsDisabled()`；高卡片在 52/70pt 按档放大标题与 footer 字号，行高按 `字号 × 1.2`。
  - Build 53：巨幕智能双视图（ExtraLarge Smart）右栏关闭重复周次/日期头部，复用左侧今日面板标题；左右分栏间距 11→9pt、左栏 244→232pt、列表间距与内边距收紧。
- **CachyOS build 129（最新）**：[`classflow-1.2.0-129-x86_64.pkg.tar.zst`](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-129-x86_64.pkg.tar.zst)（SHA-256 `49fd6290f822bb695a204253214bffd0f801efe6e364db0af75a79d9e12bb907`）
  - 修复 Widget 卡片圆角安全区：全部视图改在 `contentLayer { anchors.fill: card }` 内布局，左上角「12月…」不再贴近并被 20px 圆角截断，同时保持全宽 focusedGrid 几何不变。
  - Smart XL 左栏按宽度响应式 190–232 为右侧 7 日网格释放列宽；`WidgetTodayList` 整数模型保留行 delegate、视图缓存今日切片、`totalBlocks` 轻量计数与 block typography 单次计算，降低每分钟刷新与布局开销。
- **CachyOS build 128**：[`classflow-1.2.0-128-x86_64.pkg.tar.zst`](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-128-x86_64.pkg.tar.zst)（SHA-256 `a482a96904d87ff26ed4dccb74e4b8a7d821b29031862824455c0184b71ffecf`）
  - 智能双视图（Smart XL）精修：左侧今日列表对齐 macOS compact 字号/行高/状态胶囊，周次徽章与间距收紧；网格卡片标题改为固定行高并约束在 footer 之上，修复中文回退字体行高偏大导致的两行标题与位置信息重叠。
- **CachyOS build 126–127**：[`classflow-1.2.0-127-x86_64.pkg.tar.zst`](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-127-x86_64.pkg.tar.zst)（SHA-256 `bdf82cdefc67e3d00c9ef1266504edd309699e3598bf41570f4d4e58796dccc4`）
  - 桌面小部件右键新增「智能双视图 / 仅课程 / 聚焦周表」与时间轴「智能适配 / 全天 08:00-23:00」`contextualActions`，按当前模式同步勾选，点击后立即刷新 `--widget-data`，不再需要等 5 分钟轮询。
  - 新增 `classflow --set-widget-display-mode <smart|coursesOnly|focusedGrid>` 与 `--set-widget-time-range <auto|fullDay>`；运行中的新主程序通过独立 `classflow-widget-settings.sock` 落盘并回执，旧版主程序/未运行时直接更新数据库。
  - GUI CTest **60/60**、Headless **39/39**、`qmllint` 与隔离 DB/IPC 验证通过；已安装为 `1.2.0-129`，Applet-103 几何保持 656×368。
- **CachyOS build 125**：[`classflow-1.2.0-125-x86_64.pkg.tar.zst`](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-125-x86_64.pkg.tar.zst)
  - 双端对齐：`WidgetHeaderBar` 改为 Build 52 风格的紧凑单行；`WidgetWeekGrid` 收紧月轴/日表头/日期徽章与表头高度（30→26），实现 52/70pt 字号分档与 footer +0.5pt；Smart XL 右栏移除重复头部，Large/XL 智能列表按 Build 53 收紧边距与行距；通知课程优先规则已在 CachyOS 本地实现并保持回归通过。
  - 结构/内存/电池：`WidgetCard`（1189 行）拆出 `WidgetLargeView` / `WidgetSmartXlView` / `WidgetFocusedGridView` / `WidgetMediumView` / `WidgetSmallView`，主文件降至约 500 行；五个布局用 `Loader` 仅实例化当前尺寸，避免 plasmashell 同时保留全部布局树；托盘伴侣隐藏 5 分钟后卸载内容并触发 GC/堆回收。
  - 性能/CPU：`MenuBarTimelinePolicy` 新增 `MenuBarDayTemplate` + `snapshotFromTemplate`，Companion 分钟快照按 revision/当前周/日期缓存投影结果，分钟 tick 只重分区条目，不再每分钟重跑 TimelineEngine/CalendarEventProjector；`AppState` 的选中日议程列表也按 revision/周/日缓存，分钟更新不再重建 QVariant 列表。
  - 验证：CachyOS GUI CTest **60/60**、Headless CTest **39/39**、`qmllint`、offscreen 启动、包内 `--widget-data`、MCP 30 工具传输与安装校验通过；安装为 `1.2.0-125`，plasmashell 重启后 Applet-103 当前几何 **656×368**（后续 build 126–127 保持）。本轮未启动可见测试窗口，Widget 截图由 qml6 离屏渲染。
  - `[UNVERIFIED]` 真实第三方 WebDAV、物理机通知送达与桌面小组件在真实多显示器/缩放组合下的长期观感仍需后续真机复核。
---

## 2026-12-16 修订（macOS build 52，小组件紧凑头部与课表空间回收）

- [macOS build 52 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（与 Android build 28 预览 APK 共用 `SHA256SUMS.txt` 校验）
- **压缩小组件顶部占用（build 52）**：
  - `WidgetWakeUpHeaderBar` 从“标题 + 副标题两行”改为紧凑单行：左侧加粗周次/星期，中间内联日期范围与学期，右侧保留状态胶囊；字号收紧为 11.5/7.5（密集宽度）与 12.5/8.5（宽布局）。
  - `WidgetWakeUpDayHeaderCell` 星期字号 8.5–9pt、今日日期徽章 15–16pt、月列 9–9.5pt/7–7.5pt，网格顶部间距由 5pt 收紧到 3pt。
  - 三个 Widget 配置统一启用 `.contentMarginsDisabled()`，取消系统默认内容边距叠加，真实桌面小组件与 `--export-showcase` 预览使用同一 12pt 内边距，课表网格获得更多可用高度。
- **高卡片字号放大（build 52）**：
  - `WidgetWeekLayoutEngine.gridCardTypography` 在 52pt / 70pt 高度分档将标题字号逐级 +1pt（宽布局 8.5→9.5→10.5pt，密集列 8.0→9.0→10.0pt），footer 同步 +0.5pt，行高按 `字号 × 1.2` 计算，不再只是堆叠 8pt 小字号行。
  - 保留标题优先、footer 让位、严格行数预算与 Build 50 的其余规则；回归测试同步覆盖高卡片字号分档。
- **测试与打包**：macOS **180 项**、`ClassFlowCore` **87 项**、Android app **91 项 + adapter 2 项**通过；Build 52 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过。Android 本轮未改动，保持 build 28。
- **CachyOS 双端对齐说明**：CachyOS 端仍为 **build 47**；紧凑头部与系统边距策略记入 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md) 供后续 Plasma 小组件追平。

`[VERIFIED]` 核心引擎 **87 项**、macOS **180 项**、Android app **91 项 + adapter 2 项**测试全部通过；Build 52 App/Widget 签名、DMG、MCP 与 48 屏导出通过。`[UNVERIFIED]` macOS 实机桌面小组件注册后的最终视觉与跨天交互仍需真机复核。

---

## 2026-12-14 修订（macOS build 51 / Android build 28，课程冲突时通知只保留课程）

- [macOS build 51 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 48 屏截图包](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip) · [Android build 28 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build28-preview.apk)（SHA-256 校验见 `SHA256SUMS.txt`）
- **课程优先通知过滤（build 51 / Android 28）**：
  - 新增 `CourseEventConflictResolver`，通知规划复用课表画布的同一套时间/节次重叠规则：同一天内与当前周课程时间重叠的定时日程，不再生成日程提醒；课程提醒本身不受影响。
  - 每日行程概览同步过滤冲突日程，避免“页面只显示课程、早间概览却统计了被隐藏的日程”。
  - 全天日程仍保留提醒（页面将其显示在全天行，而非课程槽位）；仅相邻不重叠的日程、跨天日程与空闲时段日程正常提醒。
  - Android `ReminderPlan` 接入同一规则；关闭课程提醒时不再有课程冲突来源，日程提醒恢复。
- **回归测试**：新增 macOS `CourseEventConflictResolverTests` 4 项（重叠/相邻/跨天/全天、节次回退、通知计划与每日概览）与 Android `ReminderPlanTest.overlappingCourseSuppressesEventReminderOnly`；`ClassFlowCore` **87 项**、macOS **180 项**、Android app **91 项 + adapter 2 项**全部通过。
- **打包验证**：Build 51 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain`、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏**视觉导出通过；Android build 28 `assembleRelease`、`versionCode=28`、APK v2 签名校验通过。
- **CachyOS 双端对齐说明**：CachyOS 端仍为 **build 47**；通知课程优先规则已记入 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md) 待后续 `NotificationService.cpp` 追平。

`[VERIFIED]` 核心引擎 **87 项**、macOS **180 项**、Android app **91 项 + adapter 2 项**测试全部通过；Build 51 App/Widget 签名、DMG、MCP 与 48 屏导出通过。`[UNVERIFIED]` macOS 实机通知权限下的实际送达、Android 真机通知、CachyOS 端追平仍待真机验收。

---

## 2026-12-14 修订（macOS build 50，小组件自适应文字排版、潜藏 Bug 加固与模块拆分）

- [macOS build 50 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 全界面 48 屏高清截图包 (`ClassFlow-1.2.0-macOS-Showcase.zip`)](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（含统一单源构建的 `ClassFlowWidgets.appex`，Apple Silicon，macOS 15.8+；SHA-256 校验见 `SHA256SUMS.txt`）
- **小组件文字截断修复（build 50，本轮核心）**：
  - 删除 Large / ExtraLarge 周课表卡片沿用的 `.lineLimit(height >= 44 ? 2 : 1)` 硬编码，新增 `WidgetWeekLayoutEngine.gridCardTypography(...)`：按卡片实测高度、列宽、课程/日程类型与 footer 预留动态计算 1–9 行标题、字号、行距与 `minimumScaleFactor`；行数按实际可用高度严格向下取整避免“预算 2 行、实际裁成 1 行”，并在 footer 挤占标题时优先标题（去掉 footer 能增加标题行数即隐藏 footer）。40–96pt 卡片不再被 2 行上限截断；19–29pt 卡片优先保留 2 行标题，单列细条仍保留 1 行缩放标题，竞争分栏过窄时不再渲染可读性不足的文字。Small 小组件倒计时角标改用 `N分后` 紧凑文案并固定 intrinsic width，避免 `25分...` 截断。
  - WidgetKit 多条目时间线统一把 `entry.date` 作为 `referenceDate` 传入视图，`WeekOverviewWidgetView` / `NextAndTodayWidgetViews` 不再在 body 内直接读 `Date()`，跨午夜预渲染的日期、星期与当前分钟线与条目时间一致。
- **潜藏 Bug 加固（build 50）**：
  - `WebDAVStorageProvider` 递归逐级 `MKCOL` 创建嵌套目录（兼容 200/201/405），统一 `serverURL` + `pathPrefix` 归一化，`listObjects` 返回的 key 可直接回传 `readObject` 而不会双重前缀。
  - `SyncEngine` 在上传前快照待上传批次：上传途中新记录的操作继续留在队列，不再被 `removeAll()` 丢弃，也不会被误写为尚未上传的 `latestRevisionFile`。
  - `ZipArchive` 对 EOCD、中央目录、本地文件头补边界检查，使用 `loadUnaligned` 安全读取整数并限制单条目解压 128 MB；`WeekCalculator` 移除强制解包日历运算。
  - macOS 外观「恢复默认」改为二次确认，Esc 不再误重置；粘贴 JSON 导入独立为有界高度 Sheet；Keychain 凭证读取移出主线程。
- **性能 / 能耗 / 结构 / UI（build 50）**：
  - 专注统计 651 行 `PomodoroStatisticsCharts.swift` 拆为 `FocusTrendChartCard` / `SubjectDonutChartCard` / `FocusHeatmapCard`，继续保持单 `Canvas` 与整数 `dataSignature` 预算。
  - `CourseAddSheet` / `CourseEditSheet` 共用 `CourseFormComponents` 与 `CourseScheduleDraft`，删除重复表单约 900 行；新增 `TodayAgendaHeaderView`、`WakeUpQuickGridPopover`、`ScheduleDisplayFormatters`，统一议程顶栏、快捷周次网格与节次/重复文案。
  - `AppState` 云同步凭证解析、时区切换失效缓存、通知/专注快路径与深链 ID 解析继续收敛，降低主线程 Keychain / 投影阻塞。
- **测试与验证**：`ClassFlowCore` **87 项**、macOS **176 项** Swift Testing 全部通过；新增小组件高度分档行数、footer 让位标题、跨午夜 entry 重算、WebDAV 递归 MKCOL / 单前缀、上传途中 SyncEngine 队列、ZIP 头部越界与 128 MB 上限回归测试。Build 50 `ClassFlowWidgets.appex` 单源编译、Mach-O `_NSExtensionMain` 校验、`codesign --verify --deep --strict`、DMG `hdiutil verify`、30 项 MCP stdio 工具与 **48/48 屏** 视觉导出全部通过。
- **CachyOS 双端对齐说明**：CachyOS / Arch Linux 端仍为 **build 47** 安装包；Build 50 的小组件高度感知排版、WebDAV 递归建目录、上传批次快照与 ZIP 边界规则已并入 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md#13-macos-build-2749-迭代变更总览与-cachyos-双端对齐清单) 第 14 项，供后续 Qt 6 端逐项追平。

`[VERIFIED]` 核心引擎 **87 项**、macOS **176 项**单元测试全部通过；Build 50 `ClassFlowWidgets.appex` 单源编译与 Mach-O `_NSExtensionMain` 校验、`codesign --verify --deep --strict`、DMG `hdiutil verify`（`VALID`）、30 项 MCP stdio 工具及 **48/48 屏** 视觉导出通过。`[UNVERIFIED]` Build 50 桌面小组件系统注册后的实机跨天交互、关窗长时续航及 CachyOS 端后续追平仍待真机验收。

---

## 2026-12-14 修订（macOS build 49，涵盖 build 48–49 小组件跨周翻转/深链滚动定位与全链路性能/结构化升级）

- [macOS build 49 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 全界面 48 屏高清截图包 (`ClassFlow-1.2.0-macOS-Showcase.zip`)](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（含统一单源构建的 `ClassFlowWidgets.appex`，Apple Silicon，macOS 15.8+；SHA-256 校验见 `SHA256SUMS.txt`）
- **桌面小组件跨天/周一翻转与深链自动滚动定位（build 48–49）**：
  - `WidgetTimelinePayload` 新增向后兼容的 `nextWeekNumber` / `nextWeekSchedule` 预打包，WidgetKit `upcomingTransitionDates` 恒定安排次日 `00:00` 刷新并由时间线策略钳位至零点 +5s；`WidgetWeekLayoutEngine.recomputeLivePayload` 在周一零点即使主 App 未启动也能自动晋升下周课表（离线超 14 天清理陈旧条目），主 App 同步接入 `AppState.handlePotentialDayRollover(now:)`。
  - `TimetableGridView` 采用 macOS 15 `.scrollPosition($scrollPosition)` 与 `.onScrollGeometryChange`，点击小组件晚间卡片深链（`classflow://occurrence/...`）触发 `TimetableScrollRequest`（含 `nonce` 与隐藏周末自动回显）自动平滑滚动至目标课卡位置并锚定详情 Popover。
- **全链路性能、能耗、内存与同步优化（build 49）**：
  - `ClassFlowCore` 修复 `S3StorageProvider` / `WebDAVStorageProvider` 持久 `URLSession` 泄漏，统一为静态共享会话并预编译正则、预计算 Basic Auth 与复用 `FastISODate`；`CalendarEventRecurrence` 与 `TaskRecurrence` 引入 `maxResults` 早退与纯整数算术。
  - `SyncEngine` 拆分为 `SyncEngine.swift` / `+Merge.swift` / `+Consolidation.swift`，改用文件名前缀序号跳过与 `lastPublishedStateFingerprint` 状态指纹，彻底消除多端空闲同步乒乓上传；`AppState+CloudSync` 捕获内存快照，避免 `@MainActor` 同步前 `flushSync()` + 读盘阻塞，并去掉 `LocalDatabase.save` 的 `.sortedKeys`。
  - `FocusFloatingHUDController` 将时钟与进度条收敛进同一条受 `store.isDisplayAwake` 与暂停态门控的 1Hz `TimelineView`；`MenuBarCompanionView` 关闭弹窗即渲染空占位图；`TimetableLayoutEngine.parseTimeToMinutes` 免数组分配解析 UTF-8，`FocusTrendChartSection` 改用单 `Canvas` 替代 `GeometryReader`，`SubjectDonutChartSection` 改用整数 `dataSignature`，全应用零散 `DateFormatter` 收敛至 `SharedFormatters`（新增 `formatHHMM`）。
- **代码结构模块化与深色模式/表单精修（build 49）**：
  - 抽取跨表单共用的 `ScheduleRecurrenceSection`，拆分 `ScheduleEventFormView` / `ScheduleTaskFormView`、`TodayAgendaSubviews`（`Equatable` Hero 卡）、`StudyFocusSubviews`（时长预设与专注历史）、`MenuBarCompanionSubviews`、`UnifiedEntityRows`（共享编辑/删除热区）与 `WeekScrubberSlider` / `SemesterCardStrip`。
  - 修复周几勾选按钮与议程 Hero「查看详情」按钮在深色模式下的对比度，为 `CourseAdd/EditSheet`、`Semester*`、`TimetableAppearanceSheet`、`SectionTimeEditSheet`、`PomodoroTaskCreateSheet`、`ScheduleItemCreateSheet`、`UnifiedEntityManagerSheet` 等统一补齐 `Color(nsColor: .windowBackgroundColor)`、`.classFlowFormCard()` 与 `ClassFlowFormHeader`。
- **CachyOS 双端对齐说明**：CachyOS / Arch Linux 端仍保留下方 2026-12-07 的 **build 47** 安装包，macOS Build 27–49 完整改动对照清单及截图索引详见 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md#13-macos-build-2749-迭代变更总览与-cachyos-双端对齐清单)。

`[VERIFIED]` 核心引擎 **81 项**、macOS **169 项**单元测试全部通过；Build 49 `ClassFlowWidgets.appex` 单源构建与 Mach-O `_NSExtensionMain` 校验、`codesign --verify --deep --strict`、DMG `hdiutil verify`（`VALID`）、30 项 MCP stdio 工具及 **48/48 屏** 视觉导出通过。`[UNVERIFIED]` macOS build 49 桌面小组件系统注册实机跨天交互、关窗长时续航及 CachyOS 后续双端特性追平仍待实机验收。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-12-13 修订（macOS build 47，深度性能/能耗优化、WidgetKit 单源统一与 48 屏 UI 展示包）

- [macOS build 47 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 全界面 48 屏高清截图包 (`ClassFlow-1.2.0-macOS-Showcase.zip`)](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（含统一单源构建的 `ClassFlowWidgets.appex`，Apple Silicon，macOS 15.8+；SHA-256 校验见 `SHA256SUMS.txt`）
- **深度性能、功耗与内存优化（build 47）**：
  - `ClassFlowCore` 新增 `FastISODate` 锁保护格式器并在 `CalendarEventRecurrence` / `CalendarEventProjector` 引入非计数重复日程历史跳过（`fromDay`），按 `(semester, week)` 批量投影课表与日程提醒。
  - `MenuBarTimelinePolicy` 拆分为 `materializeDay` 天级日程缓存 + O(N) `partition`，分钟翻转零重复投影。
  - `AppState` 接入 `NSWorkspace` 显示屏休眠/唤醒门控（熄屏即停 `ReminderCoordinator` 与 `TunnelManager` 轮询）及低电量模式云同步降频；`TunnelManager` 改用共享 `.ephemeral` `URLSession`、60s 就绪轮询与指数退避探测；专注提醒改用 `upsertFocusCompletionNotification` / `cancelNotifications` 定向快路径，避免每次开始/暂停重排 60+ 系统通知。
  - `WallpaperImageCache` 增加 `24 MB` 预算、`DispatchSourceMemoryPressure` 告警清空及后台关窗 5s 自动释放；`FocusLiveClockView` 与 `ReminderHUDController` 面板退场即释放底层视图。
- **工程结构化重构与 WidgetKit 单源统一（build 41–47）**：
  - 彻底移除重复 `apps/macos/WidgetExtension/` 目录，应用内预览与 `.appex` 扩展共用 `apps/macos/Sources/Widgets/` 单一真源；拆分 `AppState+*.swift`（7 模块）、`TimetableLayoutEngine` / `TimetableGridSubViews`、`PomodoroStatisticsCharts`、`StudyFocusSubviews` 与 `Showcase*`，删除死代码与历史旧组件并补齐 `docs/MACOS_MAINTENANCE.md` 与 `apps/macos/README.md`。
- **桌面小组件与全应用 UI 精修（build 41–47）**：
  - 新增 ExtraLarge 巨幕周课表（智能双视图 / 仅课程 / 聚焦周表 3 模式 + `auto/fullDay` 时间轴），并与主窗口统一「课程优先屏蔽冲突日程」规则与日程左侧 `3pt` 竖条卡片样式；偏好设置窗口对齐 CachyOS 收紧至 `530×530` 顶部居中胶囊分类栏并恢复「显示学习 / 专注模块」开关；修复深色今日角标 `#E86C62`、浅色空槽高亮、深色非本周卡片文字及深色偏好设置窗背景对比度；导出包升级至 **48 屏**（新增 ExtraLarge 与模式对比截图）。
- **CachyOS 双端对齐说明**：CachyOS / Arch Linux 端保留下方 2026-12-07 **build 47** 安装包，macOS Build 27–47 完整改动对照清单及截图索引详见 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md#13-macos-build-2747-迭代变更总览与-cachyos-双端对齐清单)。

`[VERIFIED]` 核心引擎 **80 项**、macOS **165 项**单元测试全部通过；`ClassFlowWidgets.appex` 单源构建与 Mach-O `_NSExtensionMain` 校验、`codesign --verify --deep --strict`、DMG `hdiutil verify`（`VALID`）、30 项 MCP stdio 工具及 **48/48 屏** 视觉导出通过。`[UNVERIFIED]` macOS build 47 桌面小组件系统注册实机交互、关窗长时续航及 CachyOS 后续双端特性追平仍待实机验收。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-12-12 修订（macOS build 40，含 45 屏完整 UI 展示包与后台常驻升级）

- [macOS build 40 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip) · [macOS 全界面 45 屏高清截图包 (`ClassFlow-1.2.0-macOS-Showcase.zip`)](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-Showcase.zip)（含内置 `ClassFlowWidgets.appex`，Apple Silicon，macOS 15.8+；SHA-256 校验见 `SHA256SUMS.txt`）
- **关窗后台服务常驻与更低后台醒频（build 40）**：
  - `ClassFlowAppDelegate` 显式实现 `applicationShouldTerminateAfterLastWindowClosed -> false`，关闭主窗口后即使关闭菜单栏图标，课前/日程提醒协调器、悬浮提醒卡、App 级专注引擎、桌面悬浮专注胶囊、MCP 服务、ChatGPT 隧道及云同步依然完整运行；再次点击 Dock / 菜单栏图标或通知「查看」瞬间唤起唯一主窗口。
  - 无头后台运行（`primaryMainWindow() == nil`）时自动释放自定义壁纸位图解码缓存（`WallpaperImageCache.shared.clearCache()`）；隐藏菜单栏倒计时期间聚焦番茄钟直接按精确剩余时间一次性休眠至结束（正向计时停用后台轮询，0 唤醒）；切换离开「学习」Tab 时立即停表其 1Hz 专注圆环重绘。
- **全量 45 屏 macOS 高清视觉展示图库（`docs/showcase/macos/` & `ClassFlow-1.2.0-macOS-Showcase.zip`）**：
  - 新增 `--export-showcase` 离线高分导出器（全隔离沙箱演示数据，不触碰用户本地库与 Keychain），覆盖全部 **5 大类 45 屏** 真实界面：主窗口周/日视图、今日日程、专注时钟/统计热力图（浅/深色）、菜单栏伴侣、贴卡详情 Popover、周次与六宫格弹层、非抢焦点悬浮提醒卡、悬浮专注胶囊、6 分类偏好设置、17 张功能弹窗及 Small/Medium/Large 桌面小组件，配套 [`docs/showcase/macos/README.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/showcase/macos/README.md) 索引供效果展示与 CachyOS 双端对齐参考。
- **CachyOS 双端对齐说明**：CachyOS / Arch Linux 端仍保留下方 2026-12-07 的 **build 47** 安装包，macOS Build 27–40 完整改动对照清单及截图索引详见 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md) 第 13 节。

`[VERIFIED]` 核心引擎 79 项、macOS 152 项单元测试全部通过（Release 105.98s，0 警告）；`codesign --verify --deep --strict`、DMG `hdiutil verify`（`VALID`）、30 项 MCP stdio 工具、45/45 展示 PNG 生成校验及实机 LaunchServices 启动采样（`0.0% CPU / 18.2 MB RSS`，`SIGTERM` 干净退出）通过。`[UNVERIFIED]` macOS build 40 关窗后长时间后台提醒与跨窗口重开交互、真实多设备云同步及长时续航仍待桌面真机验收；CachyOS 端尚未追平 macOS build 27–40 改动。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-12-12 修订（macOS build 39，涵盖 build 38–39 累计升级）

- [macOS build 39 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)（亦提供 `ClassFlow-1.2.0-macOS-arm64-build39.dmg` / `.zip` 归档包；含内置 `ClassFlowWidgets.appex`，Apple Silicon，macOS 15.8+；SHA-256 校验见 `SHA256SUMS.txt`）
- **单窗口实例与关闭修复（build 39）**：主窗口由多实例 `WindowGroup` 改为单实例 `Window("ClassFlow", id: "main")` 并禁用异常状态恢复与重复拉起；重构 `MainWindowSelectionPolicy` 过滤已关闭僵尸窗、自动清理意外重复窗口；偏好设置入口统一路由至原生 `Settings` 独立窗口并补全导入预览异常兜底关闭，解决同时出现多窗口且关闭无响应的问题。
- **底部悬浮胶囊与全画布沉浸布局（build 39）**：取消底部全宽分割条，将「日程 / 课程 / 学习」胶囊升级为 `.regularMaterial` 独立悬浮于内容底端（左右两侧事件完全穿透），三主标签同步预留 72–76pt 底部滚动余量。
- **零重绘卡顿与页面瞬时切换（build 39）**：课表网格每列将 12 节独立 `Button + Popover` 合并为单组 `Canvas` + 单点悬停/点击坐标定位 `slotIndex(...)`；主界面三标签与偏好设置六分类升级为「首次访问惰性创建 + 隐藏保活 `ZStack`」（隐藏页零计时器唤醒、零 `Form`/`NSScrollView` 重建卡顿）；消除通知设置双次 `usernoted` IPC 与日历设置离开时的无效写盘；专注统计热力图与连续打卡改用纯整数 `FastISODate` 计算。
- **极低功耗与零冗余刷新（build 38）**：新增主窗遮挡/最小化/隐藏自动感知并即时挂起所有 60s/1s `TimelineView` 与释放瞬态周缓存；菜单栏倒计时关闭时 0 唤醒、夜间/空闲休眠至 6 小时、滚动通知刷新放宽至 4 小时、菜单栏弹窗关闭态零唤醒；`CoalescingDatabaseWriter.flushAsync()` 消除异步读盘竞态；拆分专注 Live 时钟与统计三子视图隔离悬停状态，修复专注模式切换未落盘与休息阶段挂钟对齐问题。
- **CachyOS 双端对齐说明**：CachyOS / Arch Linux 端仍保留下方 2026-12-07 的 **build 47** 安装包，macOS Build 27–39 完整改动对照清单见 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md) 第 13 节。

`[VERIFIED]` 核心引擎 79 项、macOS 150 项单元测试全部通过（Release 103.69s，0 警告）；`codesign --verify --deep --strict`、DMG `hdiutil verify`（`VALID`）、30 项 MCP stdio 工具及实机 LaunchServices 启动采样（`0.0% CPU / 18.5 MB RSS`，`SIGTERM` 干净退出）通过。`[UNVERIFIED]` macOS build 39 多窗收敛与单窗关闭手感、全屏壁纸底栏悬浮效果、页面切换流畅度、长时间后台降耗及跨端同步实战仍待真机桌面验收；CachyOS 端尚未追平 macOS build 27–39 新增改动。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-12-12 修订（macOS build 37，涵盖 build 27–37 累计升级）

- [macOS build 37 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)（含内置 `ClassFlowWidgets.appex`，Apple Silicon，macOS 15.8+；SHA-256 校验见 `SHA256SUMS.txt`）
- **通知体验全面重构（build 28 / 32 / 34 / 35）**：支持课前提前 + 准点二次提醒、全天日程自定义时刻、待办截止与早间每日简报、10 项系统提示音试听；新增非抢焦点磨砂悬浮提醒卡（支持「查看 / 推迟 5 分钟 / 关闭」与防重复）；点击系统通知或浮窗「查看」直接切至**课程**页对应周并贴卡弹出详情（即使日程与课程重叠也会在选中态保留定位）。
- **App 级专注引擎与桌面悬浮迷你胶囊（build 30 / 31 / 34）**：专注倒计时升级至应用级后台运行，切换页面或关闭主窗口仍可自动到期结算并仅弹出 1 条完成提醒（消除重复通知与双响提示音）；新增固定 `304×56` 可拖拽磨砂悬浮专注胶囊（位置持久化、`✕` 仅单次隐藏），顶部菜单栏与计时环同步显示「已专注 / 剩余」双指标，记忆最近专注模式与时长，正向计时暂停后保留继续/结算/重置。
- **深度性能、内存、CPU 与功耗优化（build 28 / 29 / 33 / 37）**：彻底修复 `MenuBarExtra` KVO 与主线程 100% CPU / 906 MB 内存暴涨卡死；在核心引擎新增 Howard Hinnant O(1) 纯整数公历投影 `FastISODate`（重复日程周投影提速 6×–10×），全应用热路径 `DateFormatter` 静态缓存；新增 `AppState` 域指纹去重与串行后台异步合并落盘 `CoalescingDatabaseWriter`；移除壁纸全窗 `.drawingGroup` 离屏纹理与不必要 `GeometryReader`、限制自定义壁纸 2048px 并及时回收缓存；开启系统级 `tolerance` 定时合并与自适应唤醒间隔。
- **全应用 UI 统一与交互精修（build 29 / 32 / 34–37）**：新增共享原生设计系统 `ClassFlowDesignSystem.swift`（统一材质胶囊、自适应卡片、行容器及弹窗页头，全局强调色收敛为系统 `Color.accentColor`，清理 4 个冗余遗留视图）；课表日视图与周视图统一复用顶部表头组件并去除多余 `<` `>` 步进按钮；日程顶栏单行紧凑排版；详情弹窗改为紧邻卡片智能方位 `.popover` 并带选中描边定位；修复双指滑周卡死、开机前日期崩溃、单双周分教室时段防误合并及深色模式对比度。
- **CachyOS 双端对齐说明**：CachyOS / Arch Linux 端仍保留下面 2026-12-07 的 **build 47** 安装包，macOS Build 27–37 的完整对照清单已整理至 [`docs/CACHYOS_MACOS_PARITY.md`](https://github.com/find-xin/ClassFlow/blob/main/docs/CACHYOS_MACOS_PARITY.md) 第 13 节，便于下阶段在 CachyOS 端逐项同步。

`[VERIFIED]` 核心引擎 79 项、macOS 145 项与 ChatGPT 打包 4 项测试全部通过（Release 0 警告）；`codesign` 严格签名、DMG `hdiutil verify`（`VALID`）、30 项 MCP stdio 工具及实机 LaunchServices 启动采样（`0.0% CPU / 18.7 MB RSS`，`SIGTERM` 干净退出）通过。`[UNVERIFIED]` macOS build 37 全量桌面 GUI 交互手感、长时续航、实际通知送达及真实云端多设备合并待真机验收；CachyOS 端尚未追平 macOS build 27–37 新增功能。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-12-07 修订（CachyOS / Arch Linux build 47）

- [CachyOS / Arch Linux 安装包 (`classflow-1.2.0-47-x86_64.pkg.tar.zst`)](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-47-x86_64.pkg.tar.zst) · [SHA-256](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/classflow-1.2.0-47-x86_64.pkg.tar.zst.sha256)
- **托盘伴侣独立弹出与菜单修复**：为右上角课表伴侣浮窗及 Wayland 点击遮罩层显式设置 `transientParent: null`，选择「打开主课表」时自动隐藏伴侣浮窗、左键直接点击顶部托盘图标仅独立切换伴侣浮窗；右键菜单「显示/隐藏课表伴侣」增加 DBusMenu 关闭延迟与 350ms 焦点保护，解决 KDE Plasma Wayland 下点击无反应的问题。
- **全链路性能优化（build 45–47）**：`AppState` 异步合并写盘队列、`NotificationService` 全异步 D-Bus 通知与 `NameHasOwner` 缓存、`CourseCard` 轻量投影、`StudyFocusView` GPU `QtQuick.Shapes` 专注环、`EntityManagerDialog` 虚拟化 `ListView`、`DatePickerField`/`ColorPickerDialog`/`MenuPopup` 按需懒加载，并支持 `Ctrl+1/2/3`、`Ctrl+R` / `F5` 与全弹层 Esc/点击外部关闭。

`[VERIFIED]` GUI CTest 37/38 通过（无头沙箱缺 `$DISPLAY`/D-Bus 导致 `#29 M4SecretStoreTest` 失败）、Headless CTest 25/25 通过、`qmllint` 无警告及包内 30 项 MCP 工具校验通过。`[UNVERIFIED]` 真实 KDE Plasma 会话下的 KWallet 解锁提示、物理通知送达及完整 S3/WebDAV 跨设备冲突合并待实机复核。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-12-03 修订（macOS build26、Android build27 预览）

- [macOS build26 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)
- [Android build27 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build27-preview.apk)（与同名 [Android 正式 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-android.apk) 内容一致，延用开发签名）。
- **课程时段删除云同步防复活**：macOS 与 Android 云同步引入课程时段墓碑与全量覆盖（Force Pull）对齐保护，解决删除课程部分上午时段后双端同步／全量覆盖时旧时段复活的问题。
- **macOS 菜单栏精简重设计与设置修复**：移除顶部日期/统计冗余标题，聚焦「已结束折叠条 / 进行中卡片 / 下一项 / 稍后折叠条」与底部工具栏，修复齿轮设置按钮无响应问题并降低状态栏展开卡顿。
- **macOS 与 Android 性能优化**：批量预处理日程周投影与节次索引、缓存颜色解析与日期格式器，消除主界面与小组件/状态栏视图中的重复计算。
- 源码基线提交：[ecf626f](https://github.com/find-xin/ClassFlow/commit/ecf626f)（含本次全部改动）；v1.2.0 历史标签保留，安装包校验见附件 SHA256SUMS.txt。

[VERIFIED] 核心引擎 78 项、macOS 120 项、Android app 90 项与 hyperos-adapter 2 项单元测试通过，30 项 MCP stdio 工具协议检查及 macOS build26 / Android build27 打包校验通过。

[UNVERIFIED] 实体 Android 手机最新 build27 UI 视觉、跨端 S3 同步防复活实战以及通知长期送达仍待真机验收。macOS 沿用本地开发签名，Android 延用已有开发签名。手环硬件功能仍待验收。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-12-03 修订（macOS build22、Android build25 预览）

- [macOS build22 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)
- [Android build25 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build25-preview.apk)（与同名 [Android 正式 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-android.apk) 内容一致，延用开发签名）。
- **课表课程优先避让日程**：macOS 与 Android 课表网格统一改为：若该时间段存在本周有效且未停课的课程，重叠日程自动隐藏；若无有效课程（如课程已删除、本次停课或非本周），日程自动恢复显示。
- **跳过单日可见与恢复**：macOS 与 Android 编辑日程界面新增「已单独跳过 N 个日期」与「恢复全部」按钮；清除跳过日期时自动轮换日程 UUID 并记录墓碑（Tombstone），防止旧设备快照在云同步时重新合并复活已排除日期。
- v1.2.0 历史标签保留，安装包校验见附件 SHA256SUMS.txt。

[VERIFIED] 本轮核心 77 项、macOS 116 项、Android app 88 项及 adapter 2 项测试通过，基础测试 5 组和插件打包 4 项通过。DMG/ZIP 完整性、App/Widget 签名、30 项 MCP stdio 工具协议检查及 Android build25 APK 校验通过。

[UNVERIFIED] 实体 Android 手机最新 build25 UI 视觉、跨端 S3 同步防复活实战以及通知长期送达仍待真机验收。macOS 沿用本地开发签名，Android 延用已有开发签名。手环硬件功能仍待验收。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-11-09 修订（macOS build20、Android build23 预览）

- [macOS build20 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)
- [Android build23 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build23-preview.apk)，最新 Android 改动在此预览包。原同名正式 APK 与历史预览附件保留。
- macOS 移除 MCP 邮箱每 250 毫秒的空闲扫描，改用目录变化事件；隧道就绪后降低探测频率，专注暂停后停止每秒刷新，大壁纸按显示尺寸解码并限制缓存。
- Android 2×2 小组件按真实开始/结束时间和午夜更新当前/下一项。后台唤醒按需初始化，提醒队列按差异更新，维护预览减少长期持有完整数据。
- Google Antigravity 可直接使用本地 stdio MCP。本机已显示 30 项工具，配置入口的只读 get_status 通过。插件包增加 Antigravity 文档与配置示例，插件版本仍为 1.2.0。
- [新 AI 对话接手提示词](https://github.com/find-xin/ClassFlow/blob/main/docs/AI_HANDOFF_PROMPT.md) · [Antigravity 接入](https://github.com/find-xin/ClassFlow/blob/main/docs/ANTIGRAVITY_INTEGRATION.md)
- 本次应用与集成源码对应 [提交 faa5cf0](https://github.com/find-xin/ClassFlow/commit/faa5cf01a1c61f02f27f5a73168e994063af0aad)。v1.2.0 历史标签保留，安装包校验见附件 SHA256SUMS.txt。

[VERIFIED] 本轮核心 77 项、macOS 114 项、Android app 87 项及 adapter 2 项测试通过，基础测试 5 组和插件打包 4 项通过。DMG/ZIP 完整性、App/Widget 签名、30 项 MCP stdio 工具发现及 Android build23 APK 校验通过。

[UNVERIFIED] 整机实际耗电/CPU/内存降幅、HyperOS 最新 2×2 后台刷新、通知长期送达、完整 BYOC 多设备同步、Antigravity 对话写操作仍待实测。macOS 沿用本地开发签名，Android 沿用已有开发签名。手环硬件功能仍待验收。

以下为历史记录，其中的版本、下载链接当时指向的内容及测试结果应按记录日期理解。

## 2026-11-04 修订（macOS build19、Android build21 预览）

- [macOS build19 DMG](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.dmg) · [ZIP](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-1.2.0-macOS-arm64.zip)
- [Android build21 预览 APK](https://github.com/find-xin/ClassFlow/releases/download/v1.2.0/ClassFlow-Android-1.2.0-build21-preview.apk)：课表工具栏回到日期右侧，包含通知与周课表组件改进。原正式 APK 和历史预览包保留。
- 两端支持重复日程永久排除，以及历史取消记录的预览、备份与原子清理。Mac 本地 MCP 暴露 30 项工具，Android 独立执行器暴露 6 项，新增清理预览和提交。普通 Chat 模式发现新工具仍未验收。
- 新附件对应[源码提交 774ddf7](https://github.com/find-xin/ClassFlow/commit/774ddf7b05abba042395a161b81b90aecbe5634e)。原标签及旧版插件、手环附件保留。安装前可用 SHA256SUMS.txt 校验。

以下为历史发布记录，其中的版本和验证结果不代表本次新包。

# ClassFlow v1.2.0 — 完整 AI 编辑、日程兼容与投影性能优化

本次更新补齐 ChatGPT 对课程、日程和待办的编辑能力，并修复课表卡片有空余高度却只显示两行标题的问题。macOS App、Android App 和本地插件包统一为 1.2.0；未修改的手环附件保留 1.0.0。

## 2026-10-27 修订（macOS build 17、Android build 4 预览）

- 修复 Mac 与 Android 课表深夜日程被底部裁切，日程和待办备注支持多行编辑。
- Mac 修复重复日程查询、提醒保存及旧同步快照覆盖，改善日程排序、课程提醒和通知状态诊断。历史通知来源丢弃根因及长期实际送达仍待验证。
- Android 预览版提供平板自适应布局与独立 ChatGPT 连接的初步实现，仅提供四项工具；真机连接、系统后台运行与云端端到端操作尚未验收。原安卓正式附件保留，预览包单独下载。
- Mac build17 图形界面实际滚动效果尚未验收；不代表已完成所有设备或通知场景验收。手环与本地插件附件沿用既有版本。

## 2026-10-22 修订（macOS build 5）

- 修复日程存在于事项管理、却不显示在课表的问题：兼容 Android／旧数据将未启用的星期与周次筛选保存为 `[]` 的形式，空集合按“无额外限制”处理，保留非空筛选和已有日程记录。
- 日程重复计算与周投影拆分职责，批量投影复用日期格式器、周边界和异常索引；MCP 查询不再逐条日程读取整份数据库。跨天实例只遍历当前周可见部分，小组件减少重复格式化和筛选。
- 修复切换周次时日期缓存与事项缓存共用标记引起的误命中；事项管理不再把所有带结束日期的日程无条件标为“已截止”。
- 修复本地插件安装脚本报 `Codex CLI not found`：自动检查 ChatGPT App 内置 CLI，支持 `CLASSFLOW_CODEX_BIN` 显式指定路径，无需强制修改终端 PATH。本地插件版本仍为 1.2.0，随附件提供更新后的安装脚本。
- 本修订未改变 28 项 MCP 工具的 Schema；已有连接可继续使用，新建本地聊天可加载更新后的插件说明。Android APK 与手环附件沿用此前版本，未将本轮 macOS 验收扩展为 Android／手环真机验收。

## 2026-10-22 修订（macOS build 4）

- 修复 App 启动的 Secure MCP Tunnel 未沿用 macOS 系统静态代理导致连续超时、`Session terminated` 的问题；真实云端查询已恢复验证。修正本地进程ready却云端未连通时误报就绪。
- `batch_edit_items`：混合操作扩至1000项；新增选择器，按条件统一修改/删除/完成最多5000项。“删除全部日程”一次请求即可完成，无需先读全量UUID。
- 日程导入扩至2000条；编辑查询支持1000条/页及筛选。保留批次原子性、回滚、预检和安全重试。
- 全部本地操作改为内存事务后一次保存，同步差异使用UUID索引，消除逐项临时文件写入、重复微件刷新及专注/待办触发无关通知重排。
- ChatGPT平台每轮调用次数配额无法由App调高；这些优化减少完成任务所需的调用次数。更新后刷新原ChatGPT连接的工具，再新建聊天加载新增参数。

## 新增与修复

- **28 项 MCP 工具**：新增完整编辑上下文、独立课程时段管理、原子批量编辑和专注重置。保留原有接口名称及 2000 条日程批量导入。
- **课程**：支持多时段、逐时段教师与地点、具体时间或作息节次、周次矩阵，以及单次/本次及以后/全部范围的调课、停课与删除；支持撤销单次异常。
- **日程**：可修改重复规则、重复结束日期或次数、独立提醒、全天/跨天、颜色、地点和备注；支持三级范围编辑与删除。例如，可将已有每周会议改为工作日重复，并设定结束日期和提前 10 分钟提醒。
- **待办与专注**：支持课程关联、开始日期、截止日期时间、精确目标分钟数和重复规则；周期任务完成后生成下一次。专注支持番茄钟、正向计时和目标倒计时，以及暂停、继续、结束、重置。
- **批量编辑**：每批最多 1000 项，支持预检、任一失败整批回滚和同批次安全重放，减少逐项调用。
- **正确执行规则**：统一 macOS 日程视图、MCP 查询、微件和提醒的重复次数、跨天与节次投影；修正调课日期及后续拆分保留具体时间。
- **Android**：重叠安排改用右上角精致微型红点角标（带重叠数量与 26dp 防误触扩展热区），彻底消除原大号遮挡文字；重叠选择弹窗支持点击整行卡片快速置顶。保留提醒、重复间隔、时间模式、待办课程关联等字段，完整同步快照不再遗漏重复与截止规则；修复跨周调课到达项。
- **长标题**：较高课表卡片按可用高度换行，不再硬性限制两行；短时段卡片保持紧凑显示。
- **ChatGPT 隧道网络与健康探针**：macOS GUI 子进程自动继承系统静态 HTTPS / SOCKS 代理并严格脱敏；就绪检查同时验证控制平面真实状态，防止云端断连时的虚假就绪。

## 下载与使用

- macOS：`ClassFlow-1.2.0-macOS-arm64.dmg` 或 `.zip`，适用于 Apple Silicon、macOS 15.8 及以上。
- Android：`ClassFlow-1.2.0-android.apk`，Android 8.0/API 26 及以上。延用已有开发签名，versionCode 升为 2；与上版签名一致。
- 本地 Work/Codex：下载 `ClassFlow-Local-Plugin-1.2.0.zip`，按附带说明安装或更新。
- 普通 ChatGPT：使用 Mac App 内的 Secure MCP Tunnel 配置。App 更新后，到 ChatGPT 原 Classflow 连接点击“刷新工具”，再新建聊天；应出现 28 项工具。不需要重新填写原隧道密钥。
- 下载附件后可按 `SHA256SUMS.txt` 验证完整性。手环附件是原 1.0.0，未宣称具有本次新增 AI 接口。

## 验证与边界

[VERIFIED] build 5 核心 69 项、macOS 87 项测试、5 组基础测试、4 项插件打包测试通过；App／Widget 严格签名、DMG 完整性、ZIP 解包与符号链接、28 项 MCP 工具协议均通过。本机安装版课表已实际显示恢复后的日程；本地与 ChatGPT 云端只读查询均成功，已有业务实体及字段保持不变。性能测量仅是本地 Debug 样本，不是云端端到端耗时保证。

Android 46 项测试及 APK 构建属于此前 v1.2.0 发布基线，本次未重新修改或构建 Android。此前安装版批量预检和长标题检查记录仍有效，但不代表已验证全部云端写操作。

[UNVERIFIED] Android 真机的完整 BYOC 同步、真实系统通知送达和手环硬件安装仍需分别验收。macOS 使用本地开发签名，未提供 Developer ID 公证；Android 延用开发签名。课程单次调课使用节次，具体时间变更通过时段编辑或未来规则拆分完成。

MCP 在 Mac 执行；手机通过用户已配置的 BYOC 接收业务数据，Mac 的运行中专注会话不会变成手机上的远程计时器。系统权限、钥匙串、日历分类、学期增删和所有设置页不属于此次完整业务编辑接口。提醒依赖系统授权与有限滚动队列；批量接口减少调用次数，但不会取消 ChatGPT 平台配额。
