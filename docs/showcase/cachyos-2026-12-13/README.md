# CachyOS 实机截图对照（build 102 · 2026-12-15）

这些截图来自真实运行的 CachyOS Qt 6 客户端（隔离 `XDG_DATA_HOME` + 独立 `XDG_RUNTIME_DIR`，载入当前数据库副本），用于与 `../macos/` 的 48 张参考图逐屏比对。build 54 起偏好设置为独立无边框窗口；43b–49c 为 Plasma Widget Small/Medium/Large/XL、深色、全宽网格与当前 656×320 桌面 7 日网格（build 88 更新了 49b/49c）；Large/XL 使用 macOS focusedGrid；49b 为最新 656×320 离屏渲染（上午 08–16 时间窗，外框留白 + 去竖向表格线），49c 为 648×308 macOS 参考与最新 QML 离屏渲染对照。

build 89 刷新了 01 课表（轴宽/表头字号）、04 日程（14pt 头部/卡片/行高）、06 学习（默认高度）、10 托盘伴侣（蓝色胶囊页脚/紧凑字号）、12 课程详情 popover（箭头指向卡片/中性灰底/字号）、20 设置 General（标题/分类/一屏显示），并新增 50 最近专注记录（临时把窗口高度调到 1100 逻辑像素以完整展示卡片；正常 920 高度可滚动到达）。build 89 新截图使用当前用户数据库副本，课程/记录数量与旧演示数据不同。

build 90 为颜色专项：强调色改为 macOS 系统蓝、课程卡去阴影与默认描边、卡片文字对比度、今日列强调底、日程星期胶囊实心选中、设置窗口 `#ECECEC`/`#FCFCFC`、统计页热力图蓝阶与 macOS 图表调色。01/04/06/20 已用 KWin `ScreenShot2.CaptureWindow` 重新抓取（仅窗口内容，不含 KDE 标题栏）。

build 91–102 为材质、性能与逐屏精修专项（build 92 修正 QML `palette` 覆盖告警；build 93 修正磨砂 tint 层级；build 94 补磨砂边框、修复 KDE Wayland blur 探测并新增页面/弹窗卸载回归测试；build 95 继续拆出统计指标/热力图、最近专注记录、日程 Hero 卡片；build 96 拆出待办清单/日程待办列并对齐待办行与专注模式选中态；build 97 拆出计时环/模式切换/日程课程行并修复 Repeater delegate 的 modelData 遮蔽 bug；build 98 拆出整张 StudyFocusClock；build 99 对齐设置页主题选项/行布局/清空历史按钮并消除滚动条；build 100 对齐通知设置页并引入滚动条自动隐藏；build 101 对齐设置「关于」页（实际应用图标/信息卡/GitHub/复制版本按钮/版权）；build 102 新增卸载后 `malloc_trim` 堆内存归还，04/06 已重拍）：新增应用内 `FrostedMaterial`（标签栏/课程 popover/周与快速操作弹层）和独立窗口 KWin blur-behind（托盘伴侣/HUD/专注胶囊）；统计页趋势与环形图改为 QML Shapes 并拆成独立组件，08 已刷新为可正常显示的新图表；12 刷新为磨砂 popover，01/04/06 同步刷新磨砂标签栏。

说明：为展示待办行布局，build 96/97 的 04/06 截图使用隔离测试库中的两条示例待办；未写入用户主数据库。build 100 通知设置页（24）与 build 101 关于页（26）已按 530 设置窗口重拍；22/23/25 仍为旧窗口尺寸，且 AI/日历/云同步的 mac 参考包含 CachyOS 尚未实现的功能集。

- build 89 及更早截图包含 KDE 窗口标题栏（Linux 原生窗口装饰）；build 90 的 01/04/06/20 使用 KWin ScreenShot2 抓取窗口内容，不含标题栏。
- build 89 新截图载入当前数据库副本，其余旧截图为审查用演示数据；课程/专注记录数量与颜色差异不代表组件样式差异。
- 本目录只保存本轮重点修改且能稳定截图的页面；其余页面的状态见 `docs/CACHYOS_PARITY_AUDIT_2026-12-13.md`。
- HUD 截图为屏幕右上角裁剪；真实 Wayland 下 HUD 会在专注胶囊可见时自动下移到 118px。
