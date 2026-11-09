# ClassFlow 与 Google Antigravity 接入

Antigravity 在同一台 Mac 上以当前 macOS 用户启动 ClassFlow 的 stdio MCP，复用 AppState、权限和同步逻辑。普通 ChatGPT 聊天继续走 OpenAI Secure MCP Tunnel。Antigravity 本地接入无需隧道 ID、运行密钥或本地插件 ZIP。

## 配置

1. 将当前 ClassFlow.app 安装到 `/Applications`，首次使用时先打开一次。若安装在其他目录，使用实际 App 内可执行文件的绝对路径。
2. 在 Antigravity 桌面 App 打开 **Customizations → Installed → MCP Servers**，点 **Copy Config File Path** 查看配置文件路径。标准全局路径为 `~/.gemini/config/mcp_config.json`。如只需在一个本地项目使用，可在该项目的 `.agents/mcp_config.json` 配置。IDE 可从 **MCP Servers → Manage MCP Servers → View raw config** 打开配置，CLI 可在 `/mcp` 重新加载。
3. 将 [配置模板](../examples/antigravity/mcp_config.json) 的 `classflow` 条目合并到 `mcpServers`。如果文件为空，可直接使用完整模板。保存后，在 MCP 列表检查 `classflow`，需要时重启该连接或重新打开客户端。
4. 在新的本地对话中输入「用 ClassFlow MCP 的 `get_status` 核对连接。只读，不要修改事项。」收到实际工具结果后，可用 `query_timetable` 查课表，再按需要管理课程、日程、待办或专注。

配置格式及客户端差异见 [Google Antigravity MCP 文档](https://antigravity.google/docs/mcp)。

## 范围

- 工具列表由当前安装的 ClassFlow 提供。macOS 1.2.0 build 20 提供 30 项工具，包括批量编辑以及重复日程取消记录的预览和确认清理。清理要先预览，再用有效预览令牌提交。
- 数据由本机 App 执行，跨设备业务数据仍通过已配置的 BYOC 同步。远程工作区或另一台设备上的 Antigravity 无法通过这个本地命令直连该 Mac。
- 工具参数和结果会进入调用它们的 Antigravity 对话。应用内系统授权和云凭据继续由 ClassFlow 与 macOS 管理。

## 验证

`python3 scripts/test_mcp_transport.py /Applications/ClassFlow.app/Contents/MacOS/ClassFlow` 检查真实 stdio 握手和工具发现。Antigravity 显示服务器已连接与对话实际执行工具是两个验收步骤。
