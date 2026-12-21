# ClassFlow Android 真机截图（2026-12-21 · build 65）

设备：联想拯救者 Y900 11（`TB711FU_PRC`），Android 17 / SDK 37，ZUXOS 2.5.11.118，物理 2560×3840，密度 480dpi（3×），逻辑约 853×1280dp 竖屏 / 1280×853dp 横屏；当前横屏。截图由 `adb exec-out screencap` 从已安装的 Release APK（build 50–65，最终包 build 65）实际抓取（02/07/51/52 已用 build 63 重拍，反映课程详情节次/行距、统计真实番茄数与事项管理日程/待办 Tab；04/05 沿用 build 61 截图，反映日程节次/任务行与学习页计时进度/暂停继续按钮精修；16/25/43/48/50 沿用 build 60 的共享待办/日程表单截图；其余沿用 build 58 及更早同布局截图）；测试数据仅为本机示例课程、临时 ICS 测试事件与一次演示调课记录（测试前设备未安装 `org.classflow`）。所有截图按 1920×1280 缩放保存。

## 主窗口
- [01_timetable_landscape_light.png](01_timetable_landscape_light.png)：周课表浅色（默认极光渐变、20sp 标题/非本周不带周X/Monospace 日期范围、细线图标 + 水平 More、周/日 88×28 分段、10/44/4/4 网格几何、今日列、干净空槽、毛玻璃悬浮胶囊 + 浅蓝选中 pill/下划线；演示单次调课“已停/调课”状态）
- [02_course_detail_sheet.png](02_course_detail_sheet.png)：课程详情贴卡 Popover（build 63：348dp 宽，按卡片实测边界锚定在来源外侧、无暗幕；节次用 mac `sectionRangeLabel(spaced:true)` 显示“第 1-2 节 / 第 5 节”且仅课程或节次模式日程显示；信息行 8dp 间距/32dp 标签列、日程绿标 10sp、专注渐变按钮、删除/临时调课/本次停课/编辑）
- [03_course_edit_dialog.png](03_course_edit_dialog.png)：编辑课程（全课程与所有时段 / 仅临时调课本次分段、填充式教室/教师容器、课程 8 色、时段卡与周次矩阵）
- [04_agenda_landscape_light.png](04_agenda_landscape_light.png)：今日日程浅色（build 61：14sp 日期头与上/下周箭头、第 N 周胶囊、条件显示“回到今日”、352dp 七日条；Hero 对比色与课程/节次日程节次标签统一为 mac `sectionRangeLabel` 无空格格式；课程/日程行 48dp 时间列 + 4×42 色条 + 标题/标签/地点/教师/节次；待办行与 mac 一致不再显示频率标签、勾选圈垂直居中、完成后仍显示专注分钟胶囊、长按菜单顺序 编辑/标为/开启专注/删除 且受学习模块开关控制）
- [05_study_focus_landscape_light.png](05_study_focus_landscape_light.png)：学习专注浅色（build 61：左对齐分段、专注卡/锚定目标 Popover/阶段徽章/220dp 中性色圆环与 15/25/45/60 预设+自定义分钟输入（1–360）、玻璃渐变结算/重置/新建待办胶囊；计时详情按 mac `formatCompactDuration` 显示“已专注 X · 还剩 Y/距目标还差 Y”，倒计时/正向计时任务行标签间距 8dp、暂停当前任务“继续”使用主色实心胶囊；移除了平板无用的“悬浮计时”桌面 HUD 开关）
- [07_study_statistics_landscape_light.png](07_study_statistics_landscape_light.png)：统计浅色（build 63：4 指标卡，累计番茄数取真实专注记录数而非计时器默认值、热力图提示改为“点击任意方格查看当日专注详情”、趋势 196dp 分段与虚线频次折线、学科环形 188dp 分段/中心总投入与空态 minHeight 180 饼图图标；无课程名记录按 `tag` 归类）
- [08_settings_landscape_light.png](08_settings_landscape_light.png)：偏好设置 · 通用（530dp 窗口、横向胶囊标签六分类、上下 20dp 留白；build 58 起弹窗背后使用 Android 12+ 公开跨窗口模糊 API 毛玻璃背景）
- [10_timetable_landscape_dark.png](10_timetable_landscape_dark.png)：周课表深色
- [12_day_view_landscape_light.png](12_day_view_landscape_light.png)：日视图（单日全宽网格 + 表头/全天行/当前时间线；表头读取 headerColorHex）
- [13_settings_calendar_landscape_light.png](13_settings_calendar_landscape_light.png)：偏好设置 · 日历（实心状态图标、默认“ClassFlow 课程表”、提醒菜单、备注开关、灰底禁用按钮与对齐的确认/维护文案）
- [14_entity_manager_landscape_light.png](14_entity_manager_landscape_light.png)：事项管理（560dp 弹窗、分段 Tab、搜索、课程行拆分等宽时段 + • + @教室、隐藏空教师、删除走确认弹窗）
- [15_widgets_landscape_light.png](15_widgets_landscape_light.png)：桌面与通知中心小组件（舞台圆角 14、小号 164×164、数据状态两行、显示模式 + 时间轴范围、立即刷新、如何添加）
- [16_study_new_task_landscape_light.png](16_study_new_task_landscape_light.png)：新建专注待办（build 60：与日程/事项管理共用 mac `ScheduleTaskFormView` 等价表单，480×560；名称卡、关联课程/优先级/开始/截止、9 项重复频次含每两周与自定义星期/周次/终止条件、预计专注时长 52×26 等宽输入 + 垂直上下 Stepper ±15（5..480）、6 个胶囊预设、备注白卡；创建后自动设为当前专注目标）
- [17_timetable_appearance_landscape_light.png](17_timetable_appearance_landscape_light.png)：课表外观（mac 渐变皮肤卡片、恢复默认/完成、padding 20 与 #FAFAFA 分组卡、整体界面与课程格子）
- [18_settings_about_landscape_light.png](18_settings_about_landscape_light.png)：偏好设置 · 关于（72dp 图标、版本胶囊 `v1.2.0 (Build 56)`、元数据卡、12dp 按钮间距、页脚）
- [19_section_time_landscape_light.png](19_section_time_landscape_light.png)：上课时间设置（build 54：34dp 行高/26dp 字段、圆角交替行底、同屏约 9–10 节（本机 13 节数据可滚动）、当前课表页脚）
- [20_timetable_profiles_landscape_light.png](20_timetable_profiles_landscape_light.png)：设置时间表列表（480×560 弹窗、新建/关闭胶囊、卡片 padding 16/间距 4、选中圆）
- [21_timetable_profile_edit_landscape_light.png](21_timetable_profile_edit_landscape_light.png)：编辑时间表（固定时长联动、浅灰时间输入、45分钟下拉、红色减号）
- [22_semester_manage_landscape_light.png](22_semester_manage_landscape_light.png)：课表管理（固定 600×440、淡蓝新建/实心完成、原生交替底色列表行、实心选择圆、上课时间/编辑/删除按钮）
- [23_semester_create_landscape_light.png](23_semester_create_landscape_light.png)：新建课表（固定 440×340、周数 −/＋ Stepper、高校标准/早八模板下拉、单行说明）
- [24_settings_notifications_landscape_light.png](24_settings_notifications_landscape_light.png)：偏好设置 · 通知（权限/渠道状态、提醒方式 5 行、课程提醒关闭提前时间显隐、精确提醒；macOS 其余 3 分区因后端未支持暂未添加）
- [25_schedule_add_landscape_light.png](25_schedule_add_landscape_light.png)：新建日程（build 60：480×580、参考图同款灰色选中日程/待办分段；15sp 标题、12/13sp 标签与 13sp 正文、72dp 白色描边时间字段、非重复全天显示“结束日期”、9 项重复频次、提醒含提前 10 分钟与保留自定义值、圆角 12 卡片/行高 14×10 对齐 mac 32）
- [26_quick_actions_landscape_light.png](26_quick_actions_landscape_light.png)：快捷功能 3×2 Popover（锚定右上角 ⋯ 下方无暗幕；300dp、项高约 76dp、主题按钮明暗直切；build 58 半透明玻璃底 + 顶部高光/发丝边）
- [27_course_edit_temporary_reschedule.png](27_course_edit_temporary_reschedule.png)：临时调课设置（生效范围单选、星期/起止节/教室）
- [28_timetable_reschedule_state.png](28_timetable_reschedule_state.png)：单次调课结果（原日期“已停”+删除线、目标日“调课”胶囊）
- [30_timetable_landscape_dark.png](30_timetable_landscape_dark.png)：深色课表
- [31_agenda_landscape_dark.png](31_agenda_landscape_dark.png)：深色今日日程（中性 #1E1E20 卡片/行底、深色标签与胶囊、玻璃渐变日期条/新建/悬浮胶囊）
- [32_study_focus_landscape_dark.png](32_study_focus_landscape_dark.png)：深色学习专注空闲（中性深色卡片、无悬浮计时按钮、玻璃胶囊）
- [33_statistics_landscape_dark.png](33_statistics_landscape_dark.png)：深色统计与热力图（中性卡片）
- [34_settings_general_landscape_dark.png](34_settings_general_landscape_dark.png)：深色偏好设置 · 通用（移除重复显示周末行；build 58 背景毛玻璃模糊）
- [35_settings_ai_landscape_light.png](35_settings_ai_landscape_light.png)：偏好设置 · AI / ChatGPT（无卡片内分隔线、Tunnel/密钥输入、真实自动启用开关、状态“App 管理的连接已停止”、禁用态连接按钮、折叠高级选项）
- [36_settings_sync_landscape_light.png](36_settings_sync_landscape_light.png)：偏好设置 · 云同步（WebDAV 默认、浅灰卡片、无框右对齐配置输入、完整性校验禁用态、连接测试、自动同步、多端同步）
- [37_paste_json_import_landscape_light.png](37_paste_json_import_landscape_light.png)：粘贴导入教务脚本 JSON（480×420、头部 20/14、白底等宽输入区、无占位文案、底部按钮行）
- [38_course_add_landscape_light.png](38_course_add_landscape_light.png)：添加课程（500×600、基本卡、填充式教室/教师、28dp 下拉、时段卡与周次快捷预设/矩阵；build 58 弹窗背景真实毛玻璃模糊）
- [39_week_popover_landscape_light.png](39_week_popover_landscape_light.png)：周次与学期弹层（锚定顶栏周标题下方无暗幕；轨道 28/滑块 44×26、全部周次、78×52 学期卡）
- [40_agenda_detail_popover_landscape_light.png](40_agenda_detail_popover_landscape_light.png)：日程列表行详情 Popover（按列表行边界锚定右侧、无暗幕；348dp 宽/28dp 按钮；事件时间仅显示 09:00 ~ 10:30，空地点隐藏）
- [41_agenda_week_picker_popover_landscape_light.png](41_agenda_week_picker_popover_landscape_light.png)：日程顶栏周选择 Popover（230dp、“跳转至周次”、36×32 格、当前周圆点）
- [42_study_paused_landscape_light.png](42_study_paused_landscape_light.png)：学习专注已暂停态（橙色“已暂停”徽章、继续专注/结算/重置、隐藏预设）
- [43_schedule_task_edit_landscape_light.png](43_schedule_task_edit_landscape_light.png)：编辑待办弹窗（build 60：480×580、标题“编辑待办”+“保存”；与新建待办共用同一表单，垂直上下 Stepper ±15、mac 白底深勾复选框、完整 9 项重复/自定义周次/终止条件）
- [44_color_picker_popover_landscape_light.png](44_color_picker_popover_landscape_light.png)：课程颜色自定义 Popover（锚定 + 色块下方，220dp、HSB 色板/彩虹色相条/HEX/取消保存，非模态；build 58 半透明玻璃底 + 高光）
- [45_timetable_slot_menu_landscape_light.png](45_timetable_slot_menu_landscape_light.png)：课表空槽点击 Popover（锚定槽位，132dp，accent 线性图标，添加课程/添加日程）
- [46_plus_menu_landscape_light.png](46_plus_menu_landscape_light.png)：顶部 ＋ 菜单（锚定按钮下方，188dp，“添加课程.../添加日程 / 待办...”）
- [47_manager_delete_confirm_landscape_light.png](47_manager_delete_confirm_landscape_light.png)：事项管理课程删除确认（macOS 单一文案“确定要删除这门课程吗？/删除 课程名”）
- [48_study_task_edit_landscape_light.png](48_study_task_edit_landscape_light.png)：学习页点击任务行进入编辑待办（build 60：与 43 相同共享表单，480×580，学习页背景保留）
- [49_appearance_header_color_popover_landscape_light.png](49_appearance_header_color_popover_landscape_light.png)：课表外观·表头颜色锚定 HSB 颜色 Popover（取消/保存；build 58 玻璃底）
- [50_schedule_task_create_landscape_light.png](50_schedule_task_create_landscape_light.png)：事项管理添加待办（build 60：对照 mac 33，480×580 顶部待办选中分段；默认勾选截止时间为当前时间，其余字段与学习页新建专注待办完全一致）
- [51_entity_manager_events_landscape_light.png](51_entity_manager_events_landscape_light.png)：事项管理·日程 Tab（build 63：标题+绿色频次胶囊、时间行 `第1-2节 (09:00 ~ 10:30)` 与地点图标、起始/范围日期及指定周次行、28dp 圆形编辑/删除按钮、搜索框与添加日程头部按钮）
- [52_entity_manager_tasks_landscape_light.png](52_entity_manager_tasks_landscape_light.png)：事项管理·待办 Tab（build 63：勾选圈切换完成、标题/课程胶囊、截止标签 `截止: yyyy-MM-dd HH:mm`、专注时长按 mac 向上取整显示 `45 分钟 (2 番茄)`、编辑/删除圆形按钮）

[VERIFIED] 上述页面均已在 Y900 横屏真机打开并截图（build 50–65；最终安装包 build 65）。实测：浮层锚定卡片/行/按钮/色块、点击外部/返回关闭（设置窗口外部点击不关闭）、导入直开系统文件选择器、空槽/＋菜单、课程与表头颜色 Popover、快捷菜单“上课时间”进入设置时间表、设置快捷定制关闭设置再打开外观/作息、事项管理三 Tab 添加正确模式与删除确认、课程详情编辑/临时调课、待办行点击编辑/勾选/专注按钮暂停继续/删除确认、专注开始/暂停/继续/结算、主题明暗直切、表单弹窗外部点击不关闭；build 58 真机验证模态弹窗背景跨窗口模糊（dumpsys 可见 blurBehindRadius）、玻璃 Popover/胶囊浅深色显示、学习页无“悬浮计时”按钮；build 59–60 真机验证学习页“新建专注待办”、事项管理“添加待办”、任务行编辑与新建日程共用同一共享表单（480×560/580），9 项重复含“每两周”、自定义星期/周次保留周次矩阵、按次数终止垂直步进器、提醒顺序含“提前 10 分钟”、非重复全天“结束日期”、默认截止时间（通用任务当前时间 / 专注待办 +4 小时）、创建专注待办后自动成为当前目标，并修复任务行频次标签显示“自定义日期/自定义周次/每两周”而非原始代码；build 61 真机验证：日程 Hero/课程行节次显示“第1-2节”无空格、当前日无“回到今日”按钮，学习页正向计时运行/暂停显示“已专注 4秒/11秒”动态进度、番茄钟暂停当前任务后行内按钮为主色“继续”、重置后恢复空闲且不写入专注记录；build 62 真机验证专注模式/时长在进程重启后恢复（选 45m 与正向计时 → 强停重启 → 仍为正向计时；切回番茄钟显示 45:00，随后恢复 25m 番茄钟），且已由专注记录字段/同步序列化单测覆盖；build 63 真机验证统计页“共 0 个番茄钟”、事项管理待办“45 分钟 (2 番茄)”、课程详情“第 1-2 节 (10:00 ~ 11:00)”与节次模式显示逻辑，并补齐 51/52 事项管理日程/待办 Tab 截图；build 64–65 真机走通导入预览文件选择→480×480 弹窗→合并/覆盖切换→覆盖确认弹窗→取消（未对设备数据执行覆盖），并用 `ClassFlowImportPlannerTest` 4 项验证合并/覆盖/墓碑/v1 事件保留语义。完整 48 屏对照状态见 [ANDROID_MACOS_PARITY.md](../../ANDROID_MACOS_PARITY.md)。

[UNVERIFIED] 竖屏 NavigationRail、分屏/自由窗口、系统大字体、IME 键盘弹出、桌面小组件真实宿主（2×2/4×2/4×4 浅深色与三模式对比）、事项管理器日程/待办 Tab 单独截图、导入预览真机 SAF 截图、课程详情日程态单独截图、系统日历实际写入、BYOC 云同步实际连通、ChatGPT 隧道与后台存活、通知页日程与待办/每日早间摘要/测试与队列分区（后端未支持）尚未验收/实现。
