import SwiftUI
import ClassFlowCore

/// Settings tab for Bring Your Own Cloud (BYOC) credentials and synchronization control,
/// supporting both WebDAV (Jianguoyun 坚果云) and S3/Qiniu Kodo.
public struct SyncSettingsTab: View {
    @Bindable public var appState: AppState

    @State private var providerType: String = "webdav"

    // WebDAV Credentials
    @State private var webdavServerURL: String = ""
    @State private var webdavUsername: String = ""
    @State private var webdavPassword: String = ""
    @State private var webdavPathPrefix: String = "ClassFlow/"

    // S3 / Qiniu Credentials
    @State private var endpoint: String = ""
    @State private var region: String = ""
    @State private var bucket: String = ""
    @State private var accessKey: String = ""
    @State private var secretKey: String = ""
    @State private var pathPrefix: String = "classflow-sync/"

    @State private var isTesting: Bool = false
    @State private var testResult: ConnectionHealth? = nil
    @State private var isSyncing: Bool = false
    @State private var isForcePulling: Bool = false
    @State private var showForcePullConfirm: Bool = false
    @State private var syncStatusMessage: String? = nil
    @State private var hasLoadedCredentials: Bool = false
    @State private var loadedWebdavPassword: String = ""
    @State private var loadedAccessKey: String = ""
    @State private var loadedSecretKey: String = ""
    @State private var credentialSaveTask: Task<Void, Never>? = nil
    @State private var debouncedCredentialSaveTask: Task<Void, Never>? = nil
    @State private var credentialStatusMessage: String? = nil

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        Form {
            Section("云同步服务 (BYOC)") {
                Picker("同步驱动", selection: $providerType) {
                    Text("WebDAV (标准协议)").tag("webdav")
                    Text("S3 兼容对象存储").tag("s3")
                }
            }

            if providerType == "webdav" {
                Section("WebDAV 服务器配置") {
                    TextField("服务器地址 (Server URL)", text: $webdavServerURL, prompt: Text("例如：https://dav.jianguoyun.com/dav/"))
                    TextField("同步目录 (Path)", text: $webdavPathPrefix, prompt: Text("ClassFlow/"))
                    TextField("账号 / 邮箱 (Username)", text: $webdavUsername)
                    SecureField("应用授权密码 (App Password)", text: $webdavPassword)
                }
            } else {
                Section("S3 对象存储配置") {
                    TextField("Endpoint 服务地址", text: $endpoint, prompt: Text("例如：https://s3.cn-south-1.qiniucs.com"))
                        .onChange(of: endpoint) { _, newEndpoint in
                            if newEndpoint.contains("cn-south-1") && (region.isEmpty || region == "cn-east-1") {
                                region = "cn-south-1"
                            } else if newEndpoint.contains("cn-north-1") && (region.isEmpty || region == "cn-east-1") {
                                region = "cn-north-1"
                            }
                        }
                    TextField("Region 区域代号", text: $region, prompt: Text("例如：cn-south-1"))
                    TextField("存储桶 Bucket", text: $bucket)
                    TextField("存储路径前缀", text: $pathPrefix, prompt: Text("classflow-sync/"))
                }

                Section("访问密钥") {
                    TextField("Access Key (AK)", text: $accessKey)
                    SecureField("Secret Key (SK)", text: $secretKey)
                }
            }

            Section("连接测试") {
                HStack {
                    Button(action: testConnectionAction) {
                        if isTesting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("测试云端连接")
                        }
                    }
                    .disabled(isTesting || !isConfigInputReady)

                    Spacer()

                    if let result = testResult {
                        let isHealthy = result.isReachable && result.bucketAccessible
                        HStack(spacing: 4) {
                            Image(systemName: isHealthy ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(isHealthy ? .green : .red)
                            Text(result.message)
                                .font(.caption)
                                .foregroundColor(isHealthy ? .primary : .red)
                        }
                    }
                }
            }

            Section("云同步凭据") {
                HStack(spacing: 10) {
                    Button("保存配置") {
                        debouncedCredentialSaveTask?.cancel()
                        saveCredentials()
                    }
                    .disabled(!hasLoadedCredentials)

                    if let credentialStatusMessage {
                        Text(credentialStatusMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Section("自动同步") {
                Toggle("启动时自动同步", isOn: $appState.settings.syncOnStartup)
                    .onChange(of: appState.settings.syncOnStartup) { _, _ in
                        appState.save()
                    }

                Picker("定时同步周期", selection: $appState.settings.autoSyncInterval) {
                    Text("关闭").tag("off")
                    Text("每 15 分钟").tag("15m")
                    Text("每 30 分钟").tag("30m")
                    Text("每 1 小时").tag("1h")
                    Text("每 2 小时").tag("2h")
                    Text("每 6 小时").tag("6h")
                }
                .pickerStyle(.menu)
                .onChange(of: appState.settings.autoSyncInterval) { _, _ in
                    appState.save()
                    appState.restartAutoSyncTimer()
                }
            }

            Section("多端同步") {
                HStack(spacing: 8) {
                    Text(syncStatusMessage ?? "就绪")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)

                    Spacer(minLength: 6)

                    if isSyncing || isForcePulling {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Button("覆盖本地") {
                        showForcePullConfirm = true
                    }
                    .buttonStyle(.bordered)
                    .disabled(isSyncing || isForcePulling || !isConfigInputReady)

                    Button("立即双向同步") {
                        triggerSync()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSyncing || isForcePulling || !isConfigInputReady)
                }
            }
        }
        .formStyle(.grouped)
        .alert("确定从云端全量覆盖本地？", isPresented: $showForcePullConfirm) {
            Button("取消", role: .cancel) {}
            Button("全量覆盖并恢复", role: .destructive) {
                triggerForcePull()
            }
        } message: {
            Text("本地所有数据将被云端最新快照替代，此操作不可逆。")
        }
        .onChange(of: providerType) { _, _ in scheduleCredentialSave() }
        .onChange(of: webdavServerURL) { _, _ in scheduleCredentialSave() }
        .onChange(of: webdavUsername) { _, _ in scheduleCredentialSave() }
        .onChange(of: webdavPassword) { _, _ in scheduleCredentialSave() }
        .onChange(of: webdavPathPrefix) { _, _ in scheduleCredentialSave() }
        .onChange(of: endpoint) { _, _ in scheduleCredentialSave() }
        .onChange(of: region) { _, _ in scheduleCredentialSave() }
        .onChange(of: bucket) { _, _ in scheduleCredentialSave() }
        .onChange(of: accessKey) { _, _ in scheduleCredentialSave() }
        .onChange(of: secretKey) { _, _ in scheduleCredentialSave() }
        .onChange(of: pathPrefix) { _, _ in scheduleCredentialSave() }
        .task {
            await loadCredentialsAsync()
        }
        .onDisappear {
            debouncedCredentialSaveTask?.cancel()
            if hasLoadedCredentials {
                saveCredentials()
            }
        }
    }

    private var isConfigInputReady: Bool {
        if providerType == "webdav" {
            return !webdavServerURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !webdavUsername.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !webdavPassword.isEmpty
        } else {
            return !endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !region.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !bucket.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !accessKey.isEmpty && !secretKey.isEmpty
        }
    }

    private func loadCredentialsAsync() async {
        // Load lightweight UserDefaults synchronously first so form fields populate immediately,
        // then fetch Keychain secrets off the main thread to avoid tab-switch hitches.
        if let savedType = CloudSettings.defaults.string(forKey: "sync_provider_type") {
            providerType = (savedType == "qiniu") ? "s3" : savedType
        }
        if let savedUser = CloudSettings.defaults.string(forKey: "webdav_user") {
            webdavUsername = savedUser
        }
        if let savedURL = CloudSettings.defaults.string(forKey: "webdav_url") {
            webdavServerURL = savedURL
        }
        if let savedWebdavPrefix = CloudSettings.defaults.string(forKey: "webdav_path_prefix"), !savedWebdavPrefix.isEmpty {
            webdavPathPrefix = savedWebdavPrefix
        }
        if let savedEndpoint = CloudSettings.defaults.string(forKey: "s3_endpoint"), !savedEndpoint.isEmpty {
            endpoint = savedEndpoint
        }
        if let savedRegion = CloudSettings.defaults.string(forKey: "s3_region"), !savedRegion.isEmpty {
            region = savedRegion
        }
        if let savedBucket = CloudSettings.defaults.string(forKey: "s3_bucket"), !savedBucket.isEmpty {
            bucket = savedBucket
        }
        if let savedPrefix = CloudSettings.defaults.string(forKey: "s3_path_prefix"), !savedPrefix.isEmpty {
            pathPrefix = savedPrefix
        }

        let secrets = await Task.detached(priority: .userInitiated) {
            (
                webdavPwd: CloudSettings.secret("webdav_pwd"),
                s3AK: CloudSettings.secret("s3_access_key"),
                s3SK: CloudSettings.secret("s3_secret_key")
            )
        }.value

        // Never clobber a secret the user typed while the off-main Keychain read was in flight.
        let storedPwd = secrets.webdavPwd ?? ""
        let storedAK = secrets.s3AK ?? ""
        let storedSK = secrets.s3SK ?? ""
        loadedWebdavPassword = storedPwd
        loadedAccessKey = storedAK
        loadedSecretKey = storedSK
        if !storedPwd.isEmpty, webdavPassword.isEmpty {
            webdavPassword = storedPwd
        }
        if !storedAK.isEmpty, accessKey.isEmpty {
            accessKey = storedAK
        }
        if !storedSK.isEmpty, secretKey.isEmpty {
            secretKey = storedSK
        }
        hasLoadedCredentials = true
        if !storedPwd.isEmpty || !storedAK.isEmpty || !storedSK.isEmpty {
            credentialStatusMessage = "凭据已从系统钥匙串载入"
        }
    }

    private func scheduleCredentialSave() {
        guard hasLoadedCredentials else { return }
        debouncedCredentialSaveTask?.cancel()
        debouncedCredentialSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveCredentials(showStatus: false)
        }
    }

    private func saveCredentials(showStatus: Bool = true) {
        guard hasLoadedCredentials else { return }
        let pType = providerType
        let wUser = webdavUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let wPwd = webdavPassword
        let wUrl = webdavServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let wPrefix = webdavPathPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
        let ak = accessKey
        let sk = secretKey
        let ep = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let reg = region.trimmingCharacters(in: .whitespacesAndNewlines)
        let bkt = bucket.trimmingCharacters(in: .whitespacesAndNewlines)
        let pref = pathPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
        let previousPwd = loadedWebdavPassword
        let previousAK = loadedAccessKey
        let previousSK = loadedSecretKey

        // Persist both provider forms so edits made before switching the driver are not lost on close.
        CloudSettings.defaults.set(pType, forKey: "sync_provider_type")
        CloudSettings.defaults.set(wUser, forKey: "webdav_user")
        CloudSettings.defaults.set(wUrl, forKey: "webdav_url")
        CloudSettings.defaults.set(wPrefix, forKey: "webdav_path_prefix")
        CloudSettings.defaults.set(ep, forKey: "s3_endpoint")
        CloudSettings.defaults.set(reg, forKey: "s3_region")
        CloudSettings.defaults.set(bkt, forKey: "s3_bucket")
        CloudSettings.defaults.set(pref, forKey: "s3_path_prefix")

        let pwdChanged = wPwd != previousPwd
        let akChanged = ak != previousAK
        let skChanged = sk != previousSK
        loadedWebdavPassword = wPwd
        loadedAccessKey = ak
        loadedSecretKey = sk
        let anySecretChanged = pwdChanged || akChanged || skChanged
        if showStatus || anySecretChanged {
            credentialStatusMessage = "配置已保存"
        }
        if !anySecretChanged { return }

        // Chain Keychain writes/deletes so rapid edit cycles apply in order and the last edit wins.
        let previousTask = credentialSaveTask
        credentialSaveTask = Task.detached(priority: .utility) {
            _ = await previousTask?.value
            if pwdChanged {
                if wPwd.isEmpty { try? CloudSettings.deleteSecret("webdav_pwd") }
                else { try? CloudSettings.saveSecret(wPwd, key: "webdav_pwd") }
            }
            if akChanged {
                if ak.isEmpty { try? CloudSettings.deleteSecret("s3_access_key") }
                else { try? CloudSettings.saveSecret(ak, key: "s3_access_key") }
            }
            if skChanged {
                if sk.isEmpty { try? CloudSettings.deleteSecret("s3_secret_key") }
                else { try? CloudSettings.saveSecret(sk, key: "s3_secret_key") }
            }
        }
    }

    private func makeStorageProvider() -> any StorageProvider {
        if providerType == "webdav" {
            let config = WebDAVStorageProvider.Configuration(
                serverURL: webdavServerURL,
                username: webdavUsername,
                password: webdavPassword,
                pathPrefix: webdavPathPrefix
            )
            return WebDAVStorageProvider(config: config)
        } else {
            let config = S3StorageProvider.Configuration(
                endpoint: endpoint,
                region: region,
                bucket: bucket,
                accessKey: accessKey,
                secretKey: secretKey,
                pathPrefix: pathPrefix
            )
            return S3StorageProvider(config: config)
        }
    }

    private func testConnectionAction() {
        saveCredentials()
        isTesting = true
        testResult = nil

        let provider = makeStorageProvider()

        Task {
            do {
                let health = try await provider.testConnection()
                await MainActor.run {
                    self.testResult = health
                    self.isTesting = false
                }
            } catch {
                await MainActor.run {
                    self.testResult = ConnectionHealth(
                        isReachable: false,
                        latencyMs: 0,
                        bucketAccessible: false,
                        message: error.localizedDescription
                    )
                    self.isTesting = false
                }
            }
        }
    }

    private func triggerSync() {
        saveCredentials()
        isSyncing = true
        syncStatusMessage = "正在连接并双向同步..."

        let provider = makeStorageProvider()

        Task {
            do {
                let summary = try await appState.executeCloudSync(storage: provider)
                await MainActor.run {
                    self.isSyncing = false
                    let timeStr = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
                    self.syncStatusMessage = "同步完成 (\(timeStr) · 共 \(summary.activeCoursesCount) 门课 · 拉取 \(summary.downloadedPeerOperationsCount) 项)"
                }
            } catch {
                await MainActor.run {
                    self.isSyncing = false
                    self.syncStatusMessage = "同步失败: \(error.localizedDescription)"
                }
            }
        }
    }

    private func triggerForcePull() {
        saveCredentials()
        isForcePulling = true
        syncStatusMessage = "正在从云端拉取全量快照并覆盖本地..."

        let provider = makeStorageProvider()

        Task {
            do {
                let summary = try await appState.executeForceCloudPull(storage: provider)
                await MainActor.run {
                    self.isForcePulling = false
                    let timeStr = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
                    self.syncStatusMessage = "全量覆盖完成 (\(timeStr) · 已恢复 \(summary.activeCoursesCount) 门课程)"
                }
            } catch {
                await MainActor.run {
                    self.isForcePulling = false
                    self.syncStatusMessage = "覆盖拉取失败: \(error.localizedDescription)"
                }
            }
        }
    }
}
