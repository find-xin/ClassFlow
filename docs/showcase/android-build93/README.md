# ClassFlow Android build 93 深度审计复验截图（2026-12-21）

设备：联想 Y900 11（`HA2KJP88` / TB711FU，Android 17 / SDK 37，ZUXOS 2.5.11.118，2560×3840 @ 480dpi，横屏逻辑 1280×853dp）。build 93（versionCode 93，versionName 1.2.0）直接安装覆盖 build 92。截图由 `adb exec-out screencap` 抓取（1920×1280 归档），使用设备现有示例数据，未修改用户数据或桌面小组件；验证后应用停留在主界面。

- [01_timetable_landscape_light.png](01_timetable_landscape_light.png)：横屏周课表浅色（修复后主界面布局与 build 91/92 一致；日期/周次由学期起止与午夜 ticker 驱动）。
- [02_agenda_landscape_light.png](02_agenda_landscape_light.png)：日程页浅色（Hero + 今日课程日程 + 学期待办两栏；节次/实际时间排序与日期条由 `semesterStartDate` 计算）。
- [03_study_landscape_light.png](03_study_landscape_light.png)：学习页浅色（专注时钟与待办两栏；最近专注记录 count=2；默认首个番茄钟改为短休息）。
- [04_settings_landscape_light.png](04_settings_landscape_light.png)：偏好设置窗口（530dp 居中、六标签、毛玻璃背景模糊）；返回键在备份子页先返回通用页。
- [05_home_widgets_light.png](05_home_widgets_light.png)：桌面现有 ClassFlow 小组件真实宿主截图（L Smart / M 今日 / S 下节 + 另一页 XL 聚焦周表），build 93 安装启动后缓存指纹刷新正常、无 Glance 10 子项截断日志/崩溃。

[VERIFIED] build 93 真机启动主界面、日程、学习、偏好设置、快捷菜单锚定与桌面小组件显示正常，logcat crash buffer 为空；app 单元测试 202 项 + hyperos-adapter 2 项通过。

[UNVERIFIED] 真实系统日历同步写入、真实 BYOC 云同步往返/多设备游标、ChatGPT 隧道真实云端调用、锁屏/Doze 下通知送达与倒计时切换、系统大字体与真实竖屏全屏（未改系统旋屏/字体设置）、手机端小组件。
