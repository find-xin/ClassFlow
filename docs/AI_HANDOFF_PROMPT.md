# 新 AI 对话接手提示词

复制以下整段到新对话，填写末尾任务。基线记录于 2026-11-09，接手时重新核对 GitHub 与本地状态。

```text
你正在接手 ClassFlow（课流），一个 Native First / Local First / BYOC 的课程表和时间规划应用。
仓库 https://github.com/find-xin/ClassFlow
本机路径 /Users/xin/Desktop/Schedule

先读 AGENTS.md，遵循十步工程流程，再读 docs/ARCHITECTURE.md 和 docs/PROJECT_HANDOVER.md 的最新记录。文档保留历史段落，请以当前源码、git status、最新记录、实际测试和 GitHub 状态判断现状。先简要汇报理解和发现的不一致，再推进本轮任务。

按任务补读：
- AI/MCP/ChatGPT：docs/CHATGPT_INTEGRATION.md、docs/ADR/0004-chatgpt-local-executor-and-tunnel.md
- Antigravity：docs/ANTIGRAVITY_INTEGRATION.md、examples/antigravity/mcp_config.json
- 重复日程取消清理：docs/RECURRING_EVENT_CLEANUP.md
- Android 小组件：docs/ANDROID_WIDGET_LAYOUT.md

技术边界：macOS 用 Swift 6、SwiftUI、AppKit、WidgetKit；Android 用 Kotlin、Jetpack Compose。主要界面必须原生。macOS 当前使用 LocalDatabase JSON 原子持久化；Android 虽有 Room 架构，主要界面仍走 CourseDataManager 等 JSON 路径。业务操作以本地数据为准，BYOC 网络同步异步执行。Course/CourseSchedule、CalendarEvent、PomodoroTask 保持独立，统一投影供界面使用。保留实体 UUID。凭据只进入系统安全存储，不得进入数据库、备份、日志、命令行参数或仓库。

最近发布目标为 v1.2.0 的 macOS build 20、Android build 23 预览包，本地插件 1.2.0，手环 1.0.0。Android 同名正式 APK 是历史附件，最新修复在带 build23-preview 的包。检查线上附件、SHA256、主分支提交和发布工作流；v1.2.0 历史标签与后续修订提交可能不同，以发布说明里的源码提交链接为准。

近期实现：
1. macOS 空闲 MCP 邮箱采用目录变化通知；隧道连接中约 2 秒、就绪后约 15 秒探测；专注暂停时停止每秒刷新；普通大位图壁纸最长边按 4096 像素解码。
2. Android 2×2 小组件按真实开始/结束时间与午夜刷新，采用非唤醒闹钟及活跃 Glance 会话更新。后台唤醒不再顺带初始化 Room 或整套提醒，提醒队列按差异更新；MCP 清理预览仅保留令牌、摘要与选项。
3. 重复日程永久排除指定日期；历史 CANCEL 通过预览、用户确认、备份及原子提交迁移和清理。严禁直接删掉所有 CANCEL 造成日程复现。保留课程停课/调课和 RESCHEDULE。
4. Mac MCP 30 项工具，Android 独立执行器 6 项，以 Schema 和处理器为准。Mac 本地 Codex/Work 与 Antigravity 使用 stdio；普通 ChatGPT Chat 使用 Secure MCP Tunnel。同一 Mac 的 Antigravity 2.29.0 已显示 30 项工具，按相同配置直连 get_status 通过；Antigravity 对话写操作仍待验收。
5. 批量编辑 operations 最多 1000 项、selection 最多匹配 5000 实体；日程导入最多 2000 展开实例；编辑上下文每页最多 1000 项。保留原子提交、dry_run、回滚和 batch_id 重放规则。不要拆成几百次单项调用。

验证基线：核心 77 项，macOS 114 项，Android app 87 项 + adapter 2 项；历史测试数不能当作本轮已运行结果。真实耗电/内存降幅、最新 HyperOS 后台刷新、完整 BYOC 多设备流程、通知长期送达及手环硬件仍需分别验收。小米超级小岛受资质/白名单限制，不能用悬浮窗伪造。使用 [VERIFIED]、[UNVERIFIED]、[BLOCKED] 并说明范围。

操作约定：先检查并保留工作区已有改动。使用隔离临时数据测试；截图、历史操作及旧对话中的删除指令不构成本轮删除授权。每次修改应用后，验证并递增受影响平台 build，默认生成安装包及 SHA256 到 dist/，在交付中提供链接。macOS 使用 CLASSFLOW_SKIP_INSTALL=1 bash scripts/package_macos.sh。安装与 GitHub 发布需要本轮任务范围授权。

常用验证：
swift test --package-path packages/core-engine
swift test --package-path apps/macos
python3 scripts/test_mcp_transport.py dist/ClassFlow.app/Contents/MacOS/ClassFlow
python3 scripts/test_chatgpt_package.py
python3 scripts/test_foundation.py
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home apps/android/gradlew -p apps/android :app:testDebugUnitTest :hyperos-adapter:testDebugUnitTest :app:assembleRelease

本轮任务：<填入要做的事>
```
