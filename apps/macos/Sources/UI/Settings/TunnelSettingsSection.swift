import SwiftUI
import AppKit

struct TunnelSettingsSection: View {
    @Bindable private var manager: TunnelManager = .shared
    @State private var tunnelID = ""
    @State private var clientPath = ""
    @State private var runtimeKey = ""
    @State private var isConfirmingForgetKey = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ChatGPT 聊天接管")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("Tunnel ID")
                        .font(.system(size: 14))
                    Spacer(minLength: 12)
                    TextField("", text: $tunnelID, prompt: Text("tunnel_…"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 280)
                        .disabled(manager.state.isActive)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider().padding(.leading, 14)

                HStack(spacing: 12) {
                    Text("运行密钥")
                        .font(.system(size: 14))
                    Spacer(minLength: 12)
                    SecureField("", text: $runtimeKey,
                                prompt: Text(manager.hasSavedKey ? "已保存；留空保留原密钥" : "粘贴 OpenAI 隧道运行密钥"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 280)
                        .privacySensitive()
                        .disabled(manager.state.isActive)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider().padding(.leading, 14)

                HStack(spacing: 10) {
                    Button {
                        save()
                    } label: {
                        Text("保存连接配置")
                            .font(.system(size: 12.5, weight: .medium))
                            .classFlowPill(.material, horizontalPadding: 12, verticalPadding: 5)
                            .opacity(manager.state.isActive ? 0.45 : 1.0)
                    }
                    .buttonStyle(.plain)
                    .disabled(manager.state.isActive)

                    if manager.hasSavedKey {
                        Label("密钥已保存到钥匙串", systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Spacer(minLength: 4)

                        Button {
                            isConfirmingForgetKey = true
                        } label: {
                            Text("移除密钥")
                                .font(.system(size: 12.5, weight: .medium))
                                .classFlowPill(.danger, horizontalPadding: 12, verticalPadding: 5)
                                .opacity(manager.state.isActive ? 0.45 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .disabled(manager.state.isActive)
                    } else {
                        Spacer()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider().padding(.leading, 14)

                HStack {
                    Text("打开 ClassFlow 时自动启用")
                        .font(.system(size: 14))
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { manager.configuration.startWithApp },
                        set: { manager.setStartWithApp($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                Divider().padding(.leading, 14)

                HStack(spacing: 8) {
                    Circle().fill(statusColor).frame(width: 8, height: 8)
                    Text(manager.state.label)
                        .font(.system(size: 13))
                        .foregroundColor(.primary)
                    Spacer()
                    if manager.state.isActive {
                        Button {
                            manager.stop()
                        } label: {
                            Text("停止连接")
                                .font(.system(size: 12.5, weight: .medium))
                                .classFlowPill(.danger, horizontalPadding: 12, verticalPadding: 5)
                                .opacity(manager.state == .stopping ? 0.45 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .disabled(manager.state == .stopping)
                    } else {
                        Button {
                            guard !tunnelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                                manager.start()
                                return
                            }
                            if save() { manager.start() }
                        } label: {
                            Text("连接 ChatGPT")
                                .font(.system(size: 12.5, weight: .bold))
                                .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 5)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                if !manager.message.isEmpty {
                    Divider().padding(.leading, 14)

                    HStack {
                        Text(manager.message)
                            .font(.caption)
                            .foregroundColor(manager.state == .failed ? .red : .secondary)
                            .textSelection(.enabled)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }

                Divider().padding(.leading, 14)

                DisclosureGroup("高级选项") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField("客户端路径", text: $clientPath)
                                .textFieldStyle(.roundedBorder)
                                .disabled(manager.state.isActive)
                            Button {
                                selectClient()
                            } label: {
                                Text("选择…")
                                    .font(.system(size: 12, weight: .medium))
                                    .classFlowPill(.material, horizontalPadding: 12, verticalPadding: 4.5)
                                    .opacity(manager.state.isActive ? 0.45 : 1.0)
                            }
                            .buttonStyle(.plain)
                            .disabled(manager.state.isActive)
                        }
                        Link("下载官方 tunnel-client", destination: URL(string: "https://github.com/openai/tunnel-client/releases/latest")!)
                            .font(.caption)
                    }
                    .padding(.top, 8)
                }
                .font(.system(size: 13))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .classFlowFormCard(cornerRadius: 12)
        }
        .onAppear {
            tunnelID = manager.configuration.tunnelID
            clientPath = manager.configuration.clientPath
        }
        .onDisappear { runtimeKey = "" }
        .alert("移除已保存的运行密钥？", isPresented: $isConfirmingForgetKey) {
            Button("取消", role: .cancel) {}
            Button("移除密钥", role: .destructive) { manager.forgetKey() }
        } message: {
            Text("将从系统钥匙串删除 ChatGPT 隧道运行密钥，下次连接需重新粘贴。")
        }
    }

    private var statusColor: Color {
        switch manager.state {
        case .ready: return .green
        case .failed: return .red
        case .starting, .connecting, .stopping: return .orange
        case .stopped: return .secondary
        }
    }

    @discardableResult
    private func save() -> Bool {
        guard manager.save(tunnelID: tunnelID, clientPath: clientPath, newKey: runtimeKey) else { return false }
        runtimeKey = ""
        return true
    }

    private func selectClient() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "选择官方 tunnel-client 可执行文件"
        if panel.runModal() == .OK, let url = panel.url { clientPath = url.path }
    }
}
