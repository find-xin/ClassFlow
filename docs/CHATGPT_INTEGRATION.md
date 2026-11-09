# ClassFlow 与 ChatGPT 接入

更新时间：2026-10-21。目标为 macOS 的本地 Work/Codex 和普通 ChatGPT 云端聊天。

## 两条连接路径

| 入口 | 连接方式 | 要求 |
| --- | --- | --- |
| 本地 Work / Codex | 本地插件 → stdio MCP → ClassFlow App | 当前版 ClassFlow.app、支持本地执行的会话 |
| 普通 ChatGPT 聊天 | Secure MCP Tunnel → 本机 stdio MCP → ClassFlow App | 隧道、运行凭据、对应组织与 ChatGPT 工作区权限、本机隧道进程在线 |

模型是否在云端与工具在哪里执行是两个不同的问题。本地插件不能仅通过名称、SKILL.md 或任意 `ChatGPT/mcp.json` 配置文件，使云端会话获得本机执行能力。
Google Antigravity 可在同一台 Mac 上直接使用 stdio MCP，参见 [Antigravity 接入指南](ANTIGRAVITY_INTEGRATION.md)。

官方参考：
- [Secure MCP Tunnel](https://developers.openai.com/api/docs/guides/secure-mcp-tunnels)
- [ChatGPT 自定义 MCP](https://developers.openai.com/api/docs/guides/custom-mcp-server)
- [本地桌面插件的适用范围](https://developers.openai.com/plugins/deploy/desktop-only)

本地插件在公开目录发布需要官方相应资格；本仓库安装脚本用于用户自己的本地安装。
隧道用于私有连接；不把本地数据库或云存储密钥搬到外部服务器。工具查询和操作的参数、结果会进入所连接的 ChatGPT 会话。

## 安装本地插件

1. 下载并安装 Release 中的 macOS 版 ClassFlow.app，打开一次。
2. 下载 `ClassFlow-Local-Plugin-1.2.0.zip`，解压后在其 `ClassFlow-Local-Plugin` 文件夹内运行 `bash scripts/install_mcp.sh`；源码仓库内也可直接运行同一脚本。需要 Python 3 与支持插件的 `codex` CLI。脚本依次检查 `CLASSFLOW_CODEX_BIN`、终端 PATH，以及用户／系统 Applications 中 ChatGPT 内置 CLI；通常无需手动修改 PATH。
3. 新建本地 Work / Codex 会话并选用 ClassFlow 插件。
4. 调用 `get_status`，确认返回的是自己的学期和日期；再查询课表。

脚本通过 Codex CLI 注册插件，不吞掉错误，不手写插件缓存，不调整用户审批策略。
所有启动命令显式带 `--mcp`，不依赖二进制文件名识别。不要同时保留多个版本的 ClassFlow MCP 连接。
若之前通过 `codex mcp add classflow` 单独注册过同名服务，可在客户端的 MCP 设置中停用旧连接，保留插件连接。

## 连接普通 ChatGPT 聊天

1. 从 [官方发布页](https://github.com/openai/tunnel-client/releases/latest) 安装适合本机的 `tunnel-client`，执行 `tunnel-client help quickstart` 核对当前 CLI。
2. 在 [Platform 隧道设置](https://platform.openai.com/settings/organization/tunnels) 创建私有隧道，关联实际使用的 Platform 组织和 ChatGPT 工作区。
3. 为隧道客户端准备专用运行凭据，赋予 Tunnels Read + Use；创建或编辑隧道另需 Tunnels Read + Manage。不要把管理员密钥提供给常驻运行进程。
4. 打开 ClassFlow → 设置 → AI / ChatGPT →「ChatGPT 聊天接管」，填写 Tunnel ID 和专用运行密钥，点击「保存连接配置」。已安装客户端路径会自动检测，也可在高级选项中选择。旧终端 profile 中的 Tunnel ID 会自动填入；密钥需要在 App 内保存一次，不读取其他进程的环境。
5. 如果旧终端仍在运行同一隧道，先在该终端按 Ctrl+C 停止一次，再点击 App 内「连接 ChatGPT」。显示「隧道已就绪」后，客户端已通过本机健康检查且控制平面轮询状态正常。可开启「打开 ClassFlow 时自动启用」，默认关闭。
6. 在 ChatGPT 插件中添加自定义 MCP，Connection 选择 Tunnel，再选择同一个隧道；已有插件通常可继续使用。网页设置由用户完成。在**普通聊天会话**中调用 `get_status` 和 `query_timetable`，拿到真实工具结果才算该入口通过。

### App 后台连接的生命周期

- 无需终端窗口。App 持有官方客户端进程，提供连接、停止、状态及分类错误提示；关闭设置窗口不停止连接，退出 App 则停止其拥有的客户端。自动启用随 App 启动生效，不是系统登录启动项。
- Mac 休眠、离线或 App 退出后，云端无法操作该 Mac。网络恢复时由官方客户端尝试重连；进程已退出则需要重新连接。
- Tunnel ID、客户端路径和启动开关仅存本机 UserDefaults，不进入数据库、BYOC 同步或备份；运行密钥仅存 macOS Keychain，在启动时进入客户端环境，不进入参数、配置文件或日志。
- App 使用私有 `~/Library/Application Support/ClassFlow/Tunnel/profiles/classflow-app.yaml`，配置只引用 `CONTROL_PLANE_API_KEY`。原终端 profile 保留。进程锁防止多个 App 副本重复管理同一运行目录。
- 健康检查只允许本机 `127.0.0.1` HTTP 端口；客户端原始输出仅排空并分类，不写入日志或展示可能包含凭据的文本。

### 可选：手动终端方式

高级排错时可运行 `python3 scripts/connect_chatgpt.py --tunnel-id <隧道 ID>`。脚本隐藏读取运行密钥，仅放入子进程环境；此方式必须保持终端进程运行，不要与 App 同时连接同一隧道。`--prepare-only` 不连接，不能视为验收通过。

如果 `init` 报已有配置，不自动覆盖；先检查已有 profile。已有正确 profile 可用 `tunnel-client doctor --profile classflow --explain` 和 `tunnel-client run --profile classflow` 复用，运行密钥仍来自环境引用。账户或工作区功能不可用时记录 `[BLOCKED]` 及实际错误，不伪装成已连接。

## 28 个工具的覆盖范围（编辑接口 v1.2）

| 领域 | 能力与入口 |
| --- | --- |
| 完整读取 | `get_editing_context` 返回各类总数与分页的学期、作息、课程/独立时段、日程、待办、异常、当前专注；`kind/offset/limit` 分页，默认每类 50 项。保留原状态/课表/列表查询。 |
| 课程 | `add_course/update_course/delete_course`：名称、学分、备注、颜色；多时段完整替换、逐时段教师/教室、节次/具体时间、任意周次。`schedules=[]` 清空时段；省略不变，null 清空可选字段。 |
| 时段 | `manage_course_schedule`：新增、修改、删除独立时段；三级作用域调课/停课；单次恢复；target_date 支持跨周调课。单次异常使用节次和教室，自定义时间使用时段编辑或后续规则拆分；不接受未实现的单次教师/自定义时间覆盖。 |
| 日程 | `add_calendar_event/update_calendar_event/delete_calendar_event`：标题、颜色、地点、备注、全天、跨天、具体时间/节次跟随、全部重复频次、自定义星期/周次、间隔、结束日期/次数、独立提醒（null 无提醒，0 开始时）。修改/删除支持三级范围，后两者必须 occurrence_date，单次拆出独立日程，后续拆出系列并保留历史。 |
| 待办 | `add_task/update_task/complete_task/delete_task`：标题、备注、关联/解除课程、三级优先级、开始日期、截止日期时间、精确分钟/番茄数、全部重复字段。完成重复任务在 Mac 生成下次，稳定 UUID 避免重复完成重复生成；统计由真实专注产生。 |
| 专注 | `start_focus_timer` 支持 pomodoro/count_up/countdown，关联待办或课程，可指定时段绑定教室；暂停/继续/停止/重置、统计。reset 丢弃本次。暂停不计时；停止不接受伪造时长。 |
| 批量 | `batch_edit_items` 每批 1–1000 项混合编辑，内存事务校验后单次提交；一项失败整批不写入；dry_run；固定 batch_id+内容安全重放。`import_calendar_events` 保留每批 1–2000 条展开日程迁移和去重。 |
| 导航/同步 | `open_app/switch_semester_or_week/trigger_cloud_sync`；凭据仍在 App/Keychain 中配置。 |

所有编辑通过 Mac App 主线程执行并记录 BYOC 增量同步。Android 保留新字段并使用同样的重复次数、跨天、节次与调课投影；Mac 的运行中专注会话不会同步成手机上的远程计时器。新增工具需要在 ChatGPT 连接设置刷新工具发现，本地客户端重连 MCP；仅更新技能文字不会更新已缓存的工具列表。

界限：本版本覆盖上述三类业务编辑与专注操作，不代表系统授权、钥匙串、所有设置页、学期创建或备份导入导出都有自动化接口。课程/待办备注是当前 App 的文本字段；优先级三档；历史补全和配色面板属于界面交互。不能把这些界面名称误报为额外领域能力。

日程提醒使用真实 UNUserNotificationCenter，需系统授权；课程最多 30 条、日程最多 30 条加每日简报，保留系统队列余量。滚动计划随 App 启动、保存和自动化写入刷新；退出 App 后仅已提交的通知能继续触发，不承诺无限期后台排程。真实系统通知送达与 Android 真机同步标记为 `[UNVERIFIED]`，不能仅据单元测试宣称已经验收。

## 执行与数据规则

- stdio MCP 使用 JSON-RPC；常规输出仅包含协议数据。
- App 内的主线程执行课程、日程、待办和专注操作。stdio 进程通过同用户私有 mailbox 请求操作，等待结果确认。
- mailbox 位于 Application Support/ClassFlow/automation，目录权限 0700。通过执行器 PID 标识判断图形 App 是否在线，并在启动锁内冷启动，避免把 stdio 进程或挂载的旧 App 当成执行器。超期请求不再执行；请求 UUID 防止同一请求重复执行。超时后先查询结果，不自动重试有副作用的请求。
- 写操作完成后 App 重新载入，记录同步操作与序列号，再返回确认。发生损坏的数据库不允许自动化使用样例数据覆盖。
- 专注使用独立本地 `focusSession`，不复用课表配置 ID；UI 与 MCP 共用会话。该运行状态不进入 BYOC 同步或备份包。
- 密钥存于 Keychain；旧 UserDefaults 凭据仅在 Keychain 保存成功后移除。两种执行入口共用 App 的偏好域。
- 隧道只承担传输，仍须在 ChatGPT 按实际账户权限完成认证与授权。

## 验收与状态

运行：

```bash
swift test --package-path apps/macos
python3 scripts/test_mcp_transport.py apps/macos/.build/debug/ClassFlow
```

自动化用临时数据库，禁止在真实课表中通过随意新增、删除课程完成测试。

分别记录：
1. 本地处理函数、数据兼容和 App 执行器测试。
2. 真实 stdio 初始化、工具发现、协议错误与 EOF。
3. 安装后的 App 通过跨进程 MCP 返回真实只读结果。
4. 本地 Work 会话实际工具调用。
5. 隧道 doctor / readiness。
6. 普通 ChatGPT 聊天实际工具调用。

后两步依赖账户授权和运行凭据，未实际通过前必须标记 `[UNVERIFIED]`，不能以第 1–3 步代替。

### 本机验收记录（2026-10-21）

- `[VERIFIED]` macOS 自动化与原有界面模型测试；核心引擎 57 项测试。
- `[VERIFIED]` 真正的 stdio 进程握手、23 项工具发现、错误响应与 EOF。
- `[VERIFIED]` 独立签名的 App 验证副本成功冷启动，显示实际课表，并通过 mailbox 返回实际学期、周次和课程数量。
- `[VERIFIED]` MCP 启动真实 UI 的 25 分钟倒计时，暂停、继续及结束生效；短于一分钟的测试未生成虚假专注记录。
- 修复原生进程用自己的 bundle ID 创建 UserDefaults suite 返回 nil 时的启动崩溃；GUI 使用 `.standard`，伴随进程显式打开共享域，失败时安全回退。
- `[UNVERIFIED]` 普通 ChatGPT 云端会话：仍需最终隧道授权、运行凭据及目标会话实际调用。

开发构建的签名变化后，macOS 可能弹出 ClassFlow 钥匙串访问授权。用户需在系统窗口亲自核对并允许；不要把电脑密码或任何凭据发送到聊天。首次授权期间启动就绪检查可能超时，授权完成后再做只读状态查询。

- `[VERIFIED]` 最终 Release 已安装到 `/Applications/ClassFlow.app`，系统钥匙串授权后正常显示实际课表，并通过安装版跨进程状态查询。macOS 测试共 44 项通过，核心引擎 57 项通过。

### 原生隧道设置（2026-10-21）

- `[VERIFIED]` macOS 共 56 项测试通过，其中新增 12 项连接管理测试：安全保存、启停、自动启动、重复实例、取消竞态、健康检查及真实子进程清理。
- `[VERIFIED]` 原生 App 验证副本正常打开课表及连接设置；正确导入已有 Tunnel ID，默认关闭自动启动，缺少密钥时显示明确错误。官方 tunnel-client v0.0.16 实际生成私有 profile 成功，保留环境变量凭据引用及随机 loopback 健康端口；真实 stdio 23 项工具协议检查通过。
- `[UNVERIFIED]` App 托管连接的最终云端调用：需要用户将专用运行密钥保存到本机钥匙串，并在目标聊天实际调用；旧终端连接成功不替代此次验收。

- `[VERIFIED]` 含原生隧道设置的 Release 已安装至 `/Applications/ClassFlow.app`，签名及安装版 23 项 stdio 工具检查通过。安装版首次 GUI 启动曾等待已有云同步凭据的 macOS 钥匙串授权；堆栈位于 `SecItemCopyMatching`，不是启动崩溃。用户授权后已验证实际课表正常打开，AI / ChatGPT 设置显示安装版路径、已有 Tunnel ID、默认关闭的自动启用开关。运行密钥尚未保存；App 托管云端调用仍需单独验收。

- `[VERIFIED]` 用户保存运行密钥并开启自动启用后，安装版设置实际显示 App 管理的隧道已就绪；这验证了 App 内后台连接，普通云端聊天的实际工具调用仍为独立验收项。

## Release 附件打包

`python3 scripts/package_chatgpt.py` 从明确文件清单生成本地插件 ZIP、独立接入说明及各自的 SHA-256 文件，不读取用户配置、隧道 profile 或钥匙串。隐藏的插件 manifest 与 `.mcp.json` 包含在 ZIP 中；无需克隆源码仓库即可运行其中的安装脚本。普通 ChatGPT 聊天使用 App 中的隧道连接，本地插件附件不表示已上架官方公共目录。简明用户说明见 [CHATGPT_RELEASE_SETUP.md](CHATGPT_RELEASE_SETUP.md)。

## Batch calendar migration

Historical batch-import milestone (24 tools; superseded by the 28-tool editing interface above). import_calendar_events accepts a stable batch_id, 1-500 expanded occurrences and optional dry_run=true (no writes). Convert times to the Mac local timezone first; end_date supports cross-day events and is inclusive for all-day events. Recurrences must be expanded. Identity deduplication uses title, start/end, all-day, location and recurrence; it preserves existing notes/colors. The same batch ID/content replays its original receipt, even after later edits or deletions; changed content with the same ID is rejected. Receipts are device-local, excluded from BYOC and backups. Cloud chat must refresh tool discovery after updating the App; old 23-tool connections do not acquire a new tool automatically. Platform call/context limits still apply.

[VERIFIED] Installed App batch import: preview and acknowledged commit completed; an independent MCP read verified 258 unique occurrences, 223 newly inserted, all 35 prior records preserved, and exact identity coverage against the source manifest. This verifies App/stdio execution; cloud-chat discovery of the new tool still needs a connection refresh. Private migration data is stored outside the repository.


### macOS 系统代理与连接状态（2026-10-22）

GUI 启动的 `tunnel-client` 不会自动读取 macOS 系统代理。ClassFlow 在每次连接时读取系统静态 HTTPS / SOCKS 代理，将控制平面代理通过环境变量引用传给官方客户端；显式 HTTPS_PROXY / ALL_PROXY / HTTP_PROXY 优先。代理地址及认证信息不写入配置文件、日志或命令行。仅控制平面使用该代理，本机 stdio MCP 与健康探针不经代理。修改系统代理后在 App 内停止并重新连接。PAC 自动配置暂不支持解析。

连接指示同时检查本地 `/health?details=true` 的 ready 与 control-plane.status=ok，避免 `/readyz` 返回成功而云端轮询持续超时的假就绪。`Session terminated` 本身也可能来自旧的云端会话；先恢复隧道连通，再刷新 ChatGPT 连接并在新对话中测试只读工具，不能仅凭本地进程存活判定云端验收成功。


### 大批量与执行性能（macOS build 4）

`batch_edit_items` 同时支持两种模式（互斥）：

```json
{"batch_id":"unique-delete-id","selection":{"kind":"events","all":true},"action":"delete"}
```

上述示例删除 ClassFlow 日程实体/完整重复系列，不修改课程、待办或 Google Calendar。selection需显式all=true或至少一个筛选；可按ids、title_contains、semester_id、date_from/date_to（闭区间）筛选。日期针对日程基础开始日期，待办用截止日期（无截止则开始日期），不展开重复实例。待办另支持course_id与is_completed。全部标记和其他筛选不能混用。统一update通过changes传可编辑字段；complete只用于待办。单次或未来实例的作用域操作继续使用operations。

operations上限1000项；selection匹配最多5000项，超过限制整批报错不部分执行；import_calendar_events上限2000条且原有4MiB请求限制保留。批量编辑请求8MiB上限。批次保留回滚、dry_run和持久化重放回执；兼容旧版回执。范围已明确且已授权可直接提交，不要求每批先预检；大批默认摘要，result_mode=full可返回逐项结果。selection返回matched/count及最多20个sample_ids。相同batch_id重试返回原结果，不会对提交后新建的项目再次执行“全部删除”。

get_editing_context支持最多1000/页和selection过滤，matching_totals是过滤后总数，totals仍是原始总数。App所有本地MCP请求使用内存工作副本，业务变更及同步元数据最后一次持久化，批量内部不逐项写临时文件。同步变更对比改为UUID索引；避免重复微件刷新，待办与专注操作不重排无关课程/日程通知。ChatGPT思考、网络延迟、平台每轮调用配额与用户配置的确认策略不由App控制。

## Android 独立连接（2026-10-23，待真机云端验收）

Android 已新增原生四工具执行器、连接设置与出站隧道服务，Mac可以离线。
这与本文原有Mac的28工具入口分开，需使用专用Tunnel ID。完整配置、支持范围和
验证边界见 [Android独立连接](ANDROID_CHATGPT.md)；不得以Mac云端成功替代Android验收。

### 日期查询与提醒一致性修复（2026-10-23，build8本地）

list_calendar_events省略date继续返回系列；指定date使用共享投影器查询重复实例，id保留
系列UUID，date为匹配日期，新增可空alert_minutes_before输出。10分钟与自定义提醒不再在
编辑器中被映射为无提醒；普通同步保留网络等待期间已确认的本地修改。没有批量恢复既有
提醒值。复现、兼容性及独立验收边界见[MCP修复报告](MCP_REPAIR_REPORT_2026-10-23.md)。

### 历史提醒恢复与旧端兼容（2026-10-23）

旧端缺失提醒字段与用户显式选择无提醒通过可选reminderConfigured标记区分，Mac持久化
本机已处理的同步序号，避免重启重放旧快照。原19系列按Google原规则逐项恢复，不是全部
设10分钟；实际重启和UI验收见[MCP剩余问题报告](MCP_REMAINING_REPAIR_2026-10-23.md)。
get_status增加可选notification_status诊断，不改变28工具名称或原请求参数。

通知诊断进一步区分plannedCalendarAlertCount、acceptedCalendarAlertCount与calendarAlertCount；add回调接受不等于系统持续保留，缺失时不得报告所有提醒已成功调度。

### 重复日程永久排除（2026-11-04）

新版 CalendarEvent 的 `excludedDates` 保存原始实例日期，`get_editing_context(kind="events")`
会返回此字段。Mac 原有 `delete_calendar_event(scope="this_only", occurrence_date=...)`
直接增加排除日期；查询、提醒和桌面投影共同过滤，不依赖保留 CANCEL 例外。未来范围
拆分的 count 计算仍包含已排除日期，避免延长系列。编辑单次实例生成的独立副本不继承
原系列的排除日期。工具数量与参数 Schema 不变。

历史记录迁移使用两端原生设置中的预览/提交维护入口；不能将“删除所有例外”当作清理。
课程 CANCEL、RESCHEDULE 及冲突例外保留。所有参与设备应更新后再迁移；旧版本自身不
理解排除日期，不能宣称其显示已兼容。具体机制及验证边界见
[重复日程维护](RECURRING_EVENT_CLEANUP.md)。

### MCP 接管历史取消维护

新版 Mac 提供 30 项工具，Android 独立执行器提供 6 项。先调用
`preview_calendar_cancellation_cleanup`，展示受影响系列、日期、数量与保留规则。
默认迁移并清理；传 `remove_redundant: false` 只迁移。取得用户明确确认后，
用返回的 `preview_token` 和 `confirmed: true` 调用
`apply_calendar_cancellation_cleanup`。令牌在当前执行器内有效十分钟、仅能使用一次；
重新预览会替换令牌，数据变化会拒绝写入。提交复用原生备份和原子维护流程，
不会自动触发云同步。需要升级应用并刷新 ChatGPT 的工具列表。
