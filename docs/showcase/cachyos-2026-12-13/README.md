# CachyOS 实机截图对照（build 88 · 2026-12-15）

这些截图来自真实运行的 CachyOS Qt 6 客户端（隔离 `XDG_DATA_HOME`，窗口 1620×1110），用于与 `../macos/` 的 48 张参考图逐屏比对。build 54 起偏好设置为独立无边框窗口；43b–49c 为 Plasma Widget Small/Medium/Large/XL、深色、全宽网格与当前 656×320 桌面 7 日网格（build 88 更新了 49b/49c）；Large/XL 使用 macOS focusedGrid；49b 为最新 656×320 离屏渲染（上午 08–16 时间窗，外框留白 + 去竖向表格线），49c 为 648×308 macOS 参考与最新 QML 离屏渲染对照。

- 截图包含 KDE 窗口标题栏，属于 Linux 原生窗口装饰。
- 示例课程、专注记录与待办数量来自审查用演示数据；颜色与内容差异不代表组件样式差异。
- 本目录只保存本轮重点修改且能稳定截图的页面；其余页面的状态见 `docs/CACHYOS_PARITY_AUDIT_2026-12-13.md`。
- HUD 截图为屏幕右上角裁剪；真实 Wayland 下 HUD 会在专注胶囊可见时自动下移到 118px。
