# ClassFlow v2.0.1 - Multi-Platform Audit Fixes

发布日期：2026-12-31

本次为 **v2.0.0 之后的修订版本**，按 macOS → CachyOS → Android → 小米手环的顺序落实了多端代码审计中发现的安全漏洞、潜在 Bug、性能 / 内存 / CPU 与 UI 问题，并精简了各端「关于」界面（不再显示 Build 号）。版本号统一升级为 **`2.0.1`**（macOS Build 66 / Android versionCode 116 / 小米手环 versionCode 15）。

---

## 一、关于界面与版本号

- macOS 与 Android「关于」页仅显示 `v2.0.1`，不再附带 Build 号（CachyOS 原本即不显示；手环端无关于页）。
- Core Engine、macOS、CachyOS、Android、小米手环、本地 Work/Codex 插件版本统一为 `2.0.1`。

## 二、Core Engine + macOS（Build 66）

- **安全**：S3 恢复系统默认 TLS 校验，并拦截 HTTPS→HTTP 降级与跨源重定向；WebDAV 路径逐段编码、拒绝 `..`，写入失败返回真实状态码；打包脚本以 `NSAllowsLocalNetworking` 替代 `NSAllowsArbitraryLoads`。
- **同步正确性**：待上传操作按实体去重；校验 `peerId` / `snapshotFile`；peer 已追平时跳过对象枚举；tombstone 大小写不敏感且对 INSERT 生效；合并学期时对端默认作息不再覆盖本地自定义作息；导入 `.classflow` 记录同步操作；保留课程内删除的课时会发出 DELETE。
- **健壮性**：学期开始前的日期可正常投影与提醒；非法 `dayOfWeek` 不再越界；ICS 导出清理换行并校验时区；ISO 日期解析支持小数秒。
- **MCP / 隧道**：stdio 缓冲 16 MiB 上限、批量回执与导入记录上限；CLI 云同步持久化 peer 游标；隧道子进程释放时必定回调退出，避免 continuation 泄漏。
- **性能 / 耗电**：菜单栏 1Hz 倒计时隔离为叶子视图，不再刷新整个 App；跨日检查按分钟节流；`TimelineView` 对齐整秒；系统通知批量添加限并发；小 / 中号小组件不再携带整周课表；统计图表计算移出 `View.init`。
- **UI**：凭据输入 `.privacySensitive()` 并在离开时清空；红色状态胶囊白字；日历维护开关样式统一；作息 / 学期 / 实体管理弹窗细线边框与无障碍标签；长备注与超 20 周列表可滚动。

## 三、CachyOS / Arch Linux

- 修复 `SecretStore` 超时导致的栈上 UAF 与 `WallpaperCache` 的 `this` 悬垂与竞态。
- WebDAV / S3：响应 32 MiB 上限、仅允许 http/https、拒绝 CR/LF 头注入；以非回溯扫描替换 `std::regex` XML 解析；修复 PROPFIND href 叠加根路径造成的 404；拒绝 `..` 与百分号编码路径。
- 同步引擎校验 peer 路径，先写快照再写设备清单，INSERT/DELETE 尊重 tombstone。
- `--notify-daemon` 与 GUI 互斥；本地套接字仅限当前用户、单行 8 KiB 上限、小组件键白名单；数据库文件 `0600`；ZIP 流式解压实测字节上限。
- QML：毛玻璃材质不再常驻实时采样、专注胶囊颜色、伴侣卡片点击层级、计时模式标识、周表列宽、外观透明度下限、菜单省略号等修复；PKGBUILD 许可证与依赖补齐，Waybar 轮询降至 60 秒。

## 四、Android（versionCode 116）

- 云存储（WebDAV / S3 / 七牛）：全部请求强制 HTTPS（含 `[::1]` 本地回环）、禁止自动重定向、`finally` 断开连接、32 MiB 有界读取；S3 SigV4 正确携带端口、分页上限 100。
- 本地数据：所有保存方法加锁，云同步结果通过单次 `commit` 原子写入并在写入前复核本地签名；校验 peer ID 与快照路径。
- 备份 / ICS：ZIP 条目 16 MiB、总量 32 MiB，ICS 8 MiB 上限；RRULE 展开有步数上限；日程投影使用 floor 除法修正学期前周次。
- 凭据：仅在确认为加密损坏时重建安全存储，暂时性错误不再清空已保存凭据；云同步设置页仅在实际修改后才于退出时写回。
- 通知 / 小组件：系统广播统一由导出的 `ReminderSystemReceiver` 转发刷新小组件；`24:00` 结束课程不再抛异常；取消夜间每 15 分钟唤醒；Glance 刻度分组避免超过子节点上限并精简卡片高光层。
- 日历同步需同时具备读 / 写权限；ChatGPT 连接断开移出主线程。
- 手环推送：周次遵循 `startWeek..endWeek`；互联桥回调统一切回主线程、分片数量 / 深度 / 一致性校验；仅推送成功后记录签名，避免重复自动推送。
- UI：弹窗最大高度参数遮蔽修复、窄屏设置分类可横向滚动、通知操作按钮两行排布、壁纸解码降至 1440px、专注顶栏标题省略、同步密钥输入掩码。

## 五、小米手环快应用（versionCode 15）

- 新增共享 `common/schedule-engine.js`：整数星期计算、计数重复 O(1)、支持双周 / 每月 / 自定义周 / 跨天单次日程、严格校验推送数据、区分实际周与显示周（学期外不误报）、周日晚预览下周一。
- 主页面：运行时状态移出响应式数据；分钟对齐计时并在 `onHide` 暂停；心跳仅在握手完成后运行、收到课表即停止；分片 30 秒过期 / 128 KB / 深度上限；**写入存储成功后才回复成功**；提醒午夜重置、开始提醒窗口放宽、并发提醒合并、震动定时器可清理。
- 布局（212×520）：时间移至卡片顶部、详情全宽、提醒横幅不遮挡状态胶囊、列表显示当天全部后续项、空学期名不再出现多余分隔符。
- 小部件声明 `system.storage`，移除 `origin: "*"` 权限，返回前台时重新读取课表。
- `scripts/generate_band_schedule.py`：按当前学期过滤，完整支持单 / 双 / 自定义周及起止周，导出日程 ID、间隔周、自定义周与调课异常。

## 六、共享脚本

- `connect_chatgpt.py`：校验 profile 名称，初始化时不向子进程传递运行密钥，并去除密钥首尾空白。
- `test_mcp_transport.py`：失败时终止子进程并输出 stderr，不再挂起。
- `package_chatgpt.py`：拒绝写入符号链接，产物原子替换。

---

## 七、附件

| 文件 | SHA-256 | 说明 |
| --- | --- | --- |
| `ClassFlow-2.0.1-macOS-arm64.dmg` | `98619aa4d01a7f14fb7378cf0791a2ba332dfae464a79f655c621a34498619dc` | macOS `2.0.1` Build 66 安装镜像（Apple Silicon，macOS 15.8+） |
| `ClassFlow-2.0.1-macOS-arm64.zip` | `ec80a15aace35fbbe241c356a58386fd1857c1b319df0f3691e4de75b50fd9b4` | macOS `2.0.1` Build 66 应用归档（含 `ClassFlowWidgets.appex`） |
| `ClassFlow-2.0.1-macOS-Showcase.zip` | `305535836b0e7d8f415b2e18ecb28d821d905e6e0f8f4a67bd28ba4b57e34e04` | Build 66 全部 48 屏 UI 展示图库 |
| `ClassFlow-Local-Plugin-2.0.1.zip` | `8147b21002e998515e5fb5f0d98ad869221ea0179a964ad25d7a6549f29412a0` | 本地 Work / Codex 插件 `2.0.1` |
| `ClassFlow-ChatGPT-Setup.md` | `1674f563a75704f2172134c3307356519fe675c2fb67338434bd53538a0558ef` | ChatGPT / Work / Codex 接入说明 |
| `ClassFlow-2.0.1-xiaomi-band.zip` | `647e5f26785f1152f8373e690cd60c4e293dc6eb191a250e15029d768ed2fe4c` | 小米手环快应用 `2.0.1` 源码包（不含签名密钥） |
| `classflow-2.0.1-156-x86_64.pkg.tar.zst` | `fe7addef9dae1035e779d1cfe2755d84dff6b430183cd08aca4dc1dc1f55865c` | CachyOS / Arch Linux `2.0.1` build 156 安装包（Qt 6 + Kirigami 6，`x86_64`；含旧小组件状态徽章溢出修复） |
| `SHA256SUMS.txt` | — | 以上附件校验汇总 |

CachyOS / Arch Linux 预编译包为 build 156（`classflow-2.0.1-156-x86_64.pkg.tar.zst`，修复旧小组件实例状态徽章与标题溢出，旧实例重启 plasmashell 或重新登录后生效）。Android APK 与手环 `.rpk` 需在对应工具链环境编译，上一版预编译包见 [v1.2.0](https://github.com/find-xin/ClassFlow/releases/tag/v1.2.0)。

## 八、验证状态

- `[VERIFIED]` Core Engine 全量测试 **125/125**、macOS 全量测试 **220/220** 通过。
- `[VERIFIED]` macOS `2.0.1` Build 66：`ClassFlow.app` 与 `ClassFlowWidgets.appex` 版本号一致，WidgetKit `LC_MAIN` 校验与 `codesign --verify --deep --strict` 通过；MCP stdio 冒烟测试（30 个工具）通过；未覆盖本机 `/Applications/ClassFlow.app`。
- `[VERIFIED]` 48 屏 Showcase 重新导出，关于页显示 `v2.0.1` 与 `ClassFlowCore 2.0.1`，无 Build 号。
- `[VERIFIED]` 手环引擎与页面脚本 `node --check` 及引擎单元断言、`manifest.json` 校验、生成脚本断言、插件打包单元测试（4/4）通过；Android Manifest XML 与 Kotlin 括号 / import 静态检查通过。
- `[VERIFIED]` CachyOS `2.0.1` build 156：`qmllint` 通过，`scripts/package_cachyos.sh` 构建及桌面文件 / MCP 30 工具校验通过，本机安装为 `classflow 2.0.1-156`；重启 `plasma-plasmashell.service` 后原有 XL 小组件实例无需重新添加即正确显示「进行中 / 17分后 / 137分后 / 167分后」徽章且标题正常省略（全屏截图核对，日志无 QML 报错）。
- `[UNVERIFIED]` Android Gradle 构建、手环 `.rpk` 打包及 Android / 手环真机运行（本发布说明未在对应工具链环境复核）。
- `[UNVERIFIED]` macOS 真实 EventKit、长期后台功耗、真实 tunnel-client 与桌面小组件实机交互。
