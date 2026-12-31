# ClassFlow v2.0.0 - Native Cross-Platform

发布日期：2026-12-31

本次发布将 **macOS、Android、CachyOS / Arch Linux、小米手环快应用与本地 Work/Codex 插件** 的版本号统一升级至 **`2.0.0`**（含各端「关于」界面显示、同步与备份清单版本及 MCP 服务信息），并随附 **macOS Build 64**（修复小组件跨周深链与旧弹窗残留、同步统一弹窗设计进 48 屏 Showcase、修复胶囊按钮边框离屏渲染瑕疵）。

---

## 一、全端版本号统一（2.0.0）

| 平台 / 组件 | 新版本 / Build | 「关于」界面与清单说明 | 本轮构建状态 |
| :--- | :--- | :--- | :--- |
| **macOS** (`ClassFlowCore` + App + WidgetKit) | `2.0.0` (`Build 64`) | 关于页动态读取 `CFBundleShortVersionString` 与 `ClassFlowVersion.version`，显示 `v2.0.0 (Build 64)` 与 `ClassFlowCore 2.0.0`；同步/备份/MCP 统一使用 `ClassFlowVersion.version` | `[VERIFIED]` 已编译、签名并附 DMG / ZIP / 48 屏 Showcase |
| **Android** | `versionName 2.0.0` (`versionCode 115`) | 关于页与回退默认均读取 `2.0.0`，显示 `v2.0.0 (Build 115)` 与 `ClassFlow Android 2.0.0`；备份、同步、`AndroidAutomation` 与 `ChatGPTService` 同步更新（MCP/隧道标为 `2.0.0-android.1`） | `[UNVERIFIED]` 源码已更新；本机无可用 JDK/Gradle，APK 需在 Android 构建环境打包 |
| **CachyOS / Arch Linux** | `2.0.0` (`pkgver=2.0.0`) | `CoreVersion.h`、`CMakeLists.txt`、`PKGBUILD`、Plasma metadata、备份、同步与 smoke test 均更新为 `2.0.0`；关于页动态读取 `appState.appVersion` 显示 `v2.0.0` 与 `ClassFlowCore 2.0.0` | `[UNVERIFIED]` 源码已更新；本机无 Qt6/makepkg，`.pkg.tar.zst` 需在 CachyOS 构建环境打包 |
| **小米手环快应用 (Vela)** | `versionName 2.0.0` (`versionCode 14`) | `src/manifest.json` 与 `package.json` 更新为 `2.0.0`（该快应用无独立「关于」界面） | `[UNVERIFIED]` 源码 ZIP 已打包；本机无 `aiot-toolkit` 与签名证书，`.rpk` 需在对应环境编译签名 |
| **本地 Work / Codex 插件** | `2.0.0` | `plugins/classflow/.codex-plugin/plugin.json` 更新为 `2.0.0` | `[VERIFIED]` 已打包并附说明与校验文件 |

> 在 Android `2.0.0` APK、CachyOS `2.0.0` `.pkg.tar.zst` 与小米手环 `2.0.0` `.rpk` 完成目标环境构建前，可继续从 [v1.2.0 Release](https://github.com/find-xin/ClassFlow/releases/tag/v1.2.0) 获取对应上一代预编译包（Android build 114、CachyOS build 153、小米手环 1.1.11 RPK）。

---

## 二、macOS v2.0.0 Build 64 更新内容

- **小组件跨周深链与旧弹窗残留修复（对齐 CachyOS build 154）**：
  - `AppState+WidgetsAndIO.swift`：`handleDeepLink` (`host == "occurrence"`) 的 UUID 回退匹配优先在嵌入日期 `_YYYY-MM-DD` 对应的 `targetWeekOccurrences` 中查找（优先 `embeddedDate ?? todayStr`），未命中再回退 `currentWeekOccurrences`。
  - 深链完全未命中时清空 `clearPendingOccurrenceNavigation()` 与 `selectedOccurrence = nil`，避免残留上一个日程弹窗。
  - 新增回归测试：`Widget deep link resolves occurrences across weeks and clears stale selection on miss`。
- **CachyOS build 146–153 同源排查结论**：
  - KWin 模糊区域溢出、Wayland layer-shell 高度 0 崩溃、伴侣空副标题占位、独立透明窗阴影弧线裁切、弹窗高度收缩后垂直锚点偏移均为 Linux/KWin/Wayland 特定问题；macOS 使用原生 `NSPanel` / `NSPopover` / SwiftUI `.popover` 与固定高度下限，不存在同类问题。
- **统一弹窗界面同步进 48 屏 Showcase 与视觉精修**：
  - 修复 macOS 15 SwiftUI `Capsule().strokeBorder` / `Capsule().stroke` 在 `NSHostingView` 离屏渲染下的左右垂直 1px 残影，改用 `ClassFlowPillBorderRing`（`.circular` 同心双层圆角矩形 + `FillStyle(eoFill: true)`），`.classFlowPill` 全分支统一 `Capsule(style: .circular)`。
  - `.classFlowPill` 新增 `isEnabled: Bool = true` 中性灰禁用样式（替换低对比 `.opacity(0.45)`）。
  - `SyncSettingsTab` 统一 WebDAV/S3 输入框宽度并对齐；`ImportPreviewSheet` 与 `ShowcaseCatalog` 调整高度确保两条导入策略卡片完整展示。
  - 导出最新 **48 屏高分视觉展示图库**（含 `v2.0.0 (Build 64)` 关于页截图）。

---

## 三、附件与 SHA-256 校验

| 文件 | SHA-256 | 说明 |
| :--- | :--- | :--- |
| `ClassFlow-2.0.0-macOS-arm64.dmg` | `54edf3cf805f449ba3058e33fbc90a152ab2ef8bffb6f04944f623cae4b41278` | macOS `2.0.0` Build 64 安装镜像（Apple Silicon，macOS 15.8+） |
| `ClassFlow-2.0.0-macOS-arm64.zip` | `b947d7b729fb29fdd742b5c156616af709541182b6bf0ea1c268fc16e87710fd` | macOS `2.0.0` Build 64 应用归档（含 `ClassFlowWidgets.appex`） |
| `ClassFlow-2.0.0-macOS-Showcase.zip` | `8569a5b35f7b649370515ae94cbc8901d701b5b3d09fcaba27261c23947fba71` | macOS Build 64 全部 48 屏高分 UI 展示图库（统一弹窗设计） |
| `ClassFlow-Local-Plugin-2.0.0.zip` | `fbdf9122feb87f88888b1937de190159c9e4eeb051a314ff638cee5994ec26a8` | 本地 Work / Codex 插件包 `2.0.0` |
| `ClassFlow-ChatGPT-Setup.md` | `9b9a874d4ea5b125ff1c2d5c08529441ac71f625c637565b8574cbda2c09787a` | ChatGPT 安全隧道接入说明 |
| `ClassFlow-2.0.0-xiaomi-band.zip` | `d34584a9b0533cb1d12b578c6392fe1d5834a70a2c88881428950d91fd06ce31` | 小米手环快应用 `2.0.0` 源码包（空课表模板，不含签名密钥） |
| `SHA256SUMS.txt` | — | 以上全部 `v2.0.0` 附件校验汇总 |

---

## 四、验证状态

- `[VERIFIED]` Core Engine 针对性测试（`ClassFlowVersionTests|ClassFlowBackupTests|SyncEngineTests`）：**18/18 通过**。
- `[VERIFIED]` macOS 针对性测试（`NotificationExperienceTests|MacOSParityAndAuditTests`）：**44/44 通过**。
- `[VERIFIED]` ChatGPT 插件打包测试（`scripts/test_chatgpt_package.py`）：**4/4 通过**。
- `[VERIFIED]` macOS `2.0.0` Build 64 打包与签名：`ClassFlow.app` 与 `ClassFlowWidgets.appex` 均为 `CFBundleShortVersionString=2.0.0`、`CFBundleVersion=64`，WidgetKit `LC_MAIN` 与 `codesign --verify --deep --strict` 通过；`CLASSFLOW_SKIP_INSTALL=1` 未覆盖本机 `/Applications/ClassFlow.app`。
- `[VERIFIED]` 48 屏 Showcase 导出与视觉复核：全部 48/48 屏导出完成；已检查 `20_settings_general.png`、`23_settings_calendar.png`、`26_settings_about.png`、`38_section_time_edit_sheet.png`、`41_import_preview_sheet.png`，关于页准确显示 `v2.0.0 (Build 64)` 与 `ClassFlowCore 2.0.0`，胶囊边框垂直残影已消除。
- `[UNVERIFIED]` Android `2.0.0` APK、CachyOS `2.0.0` `.pkg.tar.zst`、小米手环 `2.0.0` `.rpk` 尚未在对应工具链机器编译验证；macOS 桌面实机交互、真实 EventKit、tunnel-client、BYOC 与桌面小组件点击跳转仍需实机复核。
