# ClassFlow Android build 92 窄窗复验截图（2026-12-21）

设备：联想 Y900 11（`HA2KJP88` / TB711FU，Android 17 / SDK 37，ZUXOS 2.5.11.118，2560×3840 @ 480dpi，横屏逻辑 1280×853dp），已安装 build 92（versionCode 92）。测试仅使用设备现有示例课程数据，通过 `am task resize` 调整本应用任务窗口，未修改系统分辨率/DPI/字体/旋屏设置，未修改用户数据或桌面小组件；验证后已恢复全屏。

- [01_compact_430dp_week_start.png](01_compact_430dp_week_start.png)：Compact 430×700dp 自由窗口周视图首屏（底部导航 3 项 + 周课表最小列宽 88dp × 字体缩放；显示约 4 日列，列宽可读、标题/时间正常换行或省略）。
- [02_compact_430dp_week_scrolled.png](02_compact_430dp_week_scrolled.png)：在同一窗口横向滑动后的状态：表头日期与网格同步横向滚动显示周四至周日，节次轴与月列固定，周次仍为“第17周”（未误触整周滑动切换）。
- [03_medium_653dp_week_start.png](03_medium_653dp_week_start.png)：Medium 653×780dp 自由窗口横屏/竖窗类布局：左侧 NavigationRail（日程/课程/学习 + 设置）、主区域周课表；可用宽度不足 7 列最小宽度时同样进入横向滚动并保持卡片可读，周次保持“第17周”。

[VERIFIED] 上述三种窗口均在本机 Y900 真机实际操作并截图；新增 `WeekGridColumnsTest` 5 项与 `assembleRelease` 通过；横屏 1280×853dp 全屏主界面、课程详情 Popover、日程详情 Popover 检查无回归；新增课程标题输入聚焦后候选弹层正常、未保存退出。

[UNVERIFIED] 系统大字体 font_scale（未改系统全局设置）、真实竖屏 853×1280dp 全屏（未改旋屏设置，仅以 653dp Medium 自由窗口近似）、软键盘弹出（当前测试设备输入法未渲染软键盘）、Android 手机真机。
