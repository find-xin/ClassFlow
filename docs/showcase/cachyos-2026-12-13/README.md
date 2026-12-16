# CachyOS 离屏/实机截图对照（build 125 · 2026-12-16）

这些截图来自真实运行的 CachyOS Qt 6 客户端或本轮新增的离屏渲染（隔离 `XDG_DATA_HOME` + 独立 `XDG_RUNTIME_DIR`，载入当前数据库副本），用于与 `../macos/` 的 48 张参考图逐屏比对。build 54 起偏好设置为独立无边框窗口；43b–49c 为 Plasma Widget Small/Medium/Large/XL、深色、全宽网格；build 124 新增 49d 为 656×368 的离屏渲染，build 125 新增 49f 为当前实际 Applet 656×336 的离屏渲染；Large/XL 使用 macOS focusedGrid；49b 为 656×320 离屏渲染（上午 08–16 时间窗，外框留白 + 去竖向表格线），49c 为 648×308 macOS 参考与 QML 离屏渲染对照。

build 89 刷新了 01 课表（轴宽/表头字号）、04 日程（14pt 头部/卡片/行高）、06 学习（默认高度）、10 托盘伴侣（蓝色胶囊页脚/紧凑字号）、12 课程详情 popover（箭头指向卡片/中性灰底/字号）、20 设置 General（标题/分类/一屏显示），并新增 50 最近专注记录（临时把窗口高度调到 1100 逻辑像素以完整展示卡片；正常 920 高度可滚动到达）。build 89 新截图使用当前用户数据库副本，课程/记录数量与旧演示数据不同。

build 90 为颜色专项：强调色改为 macOS 系统蓝、课程卡去阴影与默认描边、卡片文字对比度、今日列强调底、日程星期胶囊实心选中、设置窗口 `#ECECEC`/`#FCFCFC`、统计页热力图蓝阶与 macOS 图表调色。01/04/06/20 已用 KWin `ScreenShot2.CaptureWindow` 重新抓取（仅窗口内容，不含 KDE 标题栏）。

build 91–123 为材质、性能与逐屏精修专项（build 92 修正 QML `palette` 覆盖告警；build 93 修正磨砂 tint 层级；build 94 补磨砂边框、修复 KDE Wayland blur 探测并新增页面/弹窗卸载回归测试；build 95 继续拆出统计指标/热力图、最近专注记录、日程 Hero 卡片；build 96 拆出待办清单/日程待办列并对齐待办行与专注模式选中态；build 97 拆出计时环/模式切换/日程课程行并修复 Repeater delegate 的 modelData 遮蔽 bug；build 98 拆出整张 StudyFocusClock；build 99 对齐设置页主题选项/行布局/清空历史按钮并消除滚动条；build 100 对齐通知设置页并引入滚动条自动隐藏；build 101 对齐设置「关于」页（实际应用图标/信息卡/GitHub/复制版本按钮/版权）；build 102 新增卸载后 `malloc_trim` 堆内存归还；build 103 拆分设置页 AI/日历/通知/关于标签；build 104 拆分通用标签并验证弹窗卸载回收；build 105 通知设置页接入真实「打开系统通知设置」按钮；build 106 对齐云同步驱动选择器并改善 AI 代码预览；build 107 隐藏主内容常驻滚动条；build 108 将剩余弹窗滚动条默认自动隐藏并刷新 10 伴侣；build 109 将分钟定时器对齐墙钟分钟；build 110 补分钟延迟边界测试并重拍 08/12；build 111 整合分钟清理 Timer 并刷新 01；build 112 补 QTimer 重新排程测试；build 113 通知页读取真实 KDE 弹窗/声音状态并刷新 24；build 114 为 DND 配置解析补单测并刷新 50；build 115 修复 WebDAV 表单并重拍 25；build 116 对齐云同步标题并重拍 25；build 117 抽离伴侣专注横幅、修复卡片副标题；build 118 抽离下一项卡片、补齐宽度绑定并重拍 10；build 119 抽离伴侣时间线行组件；build 120 抽离伴侣底栏并重拍 10；build 121 抽离进行中卡片并重拍 10；build 122 抽离全天/空状态组件并重拍含全天条目的 10；build 123 抽离完成/稍后列表并重拍 10，04/06 已重拍）：新增应用内 `FrostedMaterial`（标签栏/课程 popover/周与快速操作弹层）和独立窗口 KWin blur-behind（托盘伴侣/HUD/专注胶囊）；统计页趋势与环形图改为 QML Shapes 并拆成独立组件，08 已刷新为可正常显示的新图表；12 刷新为磨砂 popover，01/04/06 同步刷新磨砂标签栏。


build 129 刷新 `49g_plasma_widget_smart_656x368_offscreen.png`（当前 Applet 656×368）与 `49e_plasma_widget_smart_656x432_offscreen.png`：新增 `contentLayer` 卡片圆角安全区（左上「12月…」不再被圆角截断）、Smart XL 响应式左栏与行 delegate 复用；build 128 新增 49g（修复中文行高重叠与 macOS compact 今日列表排版）；build 126–127 为桌面小部件右键新增「智能双视图 / 仅课程 / 聚焦周表 / 时间轴」快捷菜单与即时刷新，无新增截图；build 125 对齐 macOS Build 52–53 并精修 Widget：`49b_plasma_widget_compact.png`（656×320）与 `49d_plasma_widget_656x368_offscreen.png` 更新为单行紧凑头部、收紧表头与 52/70pt 字号分档；新增 `49e_plasma_widget_smart_656x432_offscreen.png`（Smart XL 去重右栏头部）与 `49f_plasma_widget_656x336_offscreen.png`（当前实际 Applet 几何 656×336）。

build 124 新增三张 **离屏** 补充图（不启动可见窗口）：`04b_agenda_task_duration_offscreen.png` 为 1700×1150 的日程页，隔离数据库中注入两条示例待办，显示 macOS 风格的「时钟 + 25m」时长胶囊；`16b_reminder_hud_subtitle_offscreen.png` 为 376×161 的提醒 HUD 卡片，倒计时徽标与副标题同时显示；`49d_plasma_widget_656x368_offscreen.png` 为 656×368 尺寸快照（build 124），49f 为 build 125 当前 656×336 Applet 快照。原有 04/16 保留桌面级旧图，便于对比数据与采集环境。

说明：为展示待办行布局，build 96/97 的 04/06 截图使用隔离测试库中的两条示例待办；未写入用户主数据库。build 100/103/105 通知设置页（24）、build 101/103 关于页（26）、build 104 通用页（20）与 build 106 AI/日历/云同步页（22/23/25）均已按 530 设置窗口重拍；10 托盘伴侣在 build 123 以焦点会话重拍（含完整进度条、右对齐按钮、进行中专注胶囊、全天条目/下一项卡片）；08/12 在 build 110 重拍、01 在 build 111 刷新、24 在 build 113 刷新、50 在 build 114 刷新、25 在 build 116 以 WebDAV 态刷新、10 在 build 123 刷新；六个设置页截图完整，但 AI/日历/云同步的 mac 参考包含 CachyOS 尚未实现的功能集。

- build 89 及更早截图包含 KDE 窗口标题栏（Linux 原生窗口装饰）；build 90 的 01/04/06/20 使用 KWin ScreenShot2 抓取窗口内容，不含标题栏。
- build 89 新截图载入当前数据库副本，其余旧截图为审查用演示数据；课程/专注记录数量与颜色差异不代表组件样式差异。
- 本目录只保存本轮重点修改且能稳定截图的页面；其余页面的状态见 `docs/CACHYOS_PARITY_AUDIT_2026-12-13.md`。
- HUD 截图为屏幕右上角裁剪；真实 Wayland 下 HUD 会在专注胶囊可见时自动下移到 118px。
