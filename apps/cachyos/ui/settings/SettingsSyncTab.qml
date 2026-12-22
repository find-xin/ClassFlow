import QtQuick
import QtQuick.Controls
import ClassFlow

/// Cloud sync settings tab, lazy-loaded when opening the Sync category.
Column {
    id: syncTab
    objectName: "syncContent"

    property var settings: appState.settingsMap
    property string syncProvider: "none"
    property string syncEndpoint: ""
    property string syncRegion: "cn-east-1"
    property string syncBucket: ""
    property string syncPathPrefix: "classflow-sync/"
    property string syncUsername: ""
    property string syncAccessKey: ""
    property bool syncUsePathStyle: true
    property string syncSecretInput: ""

    function loadSyncForm() {
        var cfg = appState.syncConfig || ({})
        syncProvider = cfg.provider || "none"
        syncEndpoint = cfg.endpoint || ""
        syncRegion = cfg.region || "cn-east-1"
        syncBucket = cfg.bucket || ""
        syncPathPrefix = cfg.pathPrefix || "classflow-sync/"
        syncUsername = cfg.username || ""
        syncAccessKey = cfg.accessKey || ""
        syncUsePathStyle = cfg.usePathStyle !== false
        syncSecretInput = ""
    }

    function providerIndex() {
        if (syncProvider === "s3") return 2
        if (syncProvider === "webdav") return 1
        return 0
    }

    function setProviderIndex(index) {
        syncProvider = index === 2 ? "s3" : (index === 1 ? "webdav" : "none")
    }

    Component.onCompleted: loadSyncForm()

    spacing: 16

    Text {
        text: "云同步服务 (BYOC)"
        font.family: Theme.fontFamily
        font.pixelSize: 14
        font.weight: Font.DemiBold
        color: Theme.textPrimary
        leftPadding: 2
    }

    Rectangle {
        objectName: "syncServiceCard"
        width: parent.width
        height: syncServiceColumn.implicitHeight
        radius: 12
        color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

        Column {
            id: syncServiceColumn
            width: parent.width

            SettingRow {
                width: parent.width
                leftPadding: 18
                rightPadding: 18
                title: "同步驱动"
                SelectField {
                    width: 210
                    fieldHeight: 28
                    fontSize: 12
                    options: ["关闭", "WebDAV (标准协议)", "S3 兼容"]
                    currentIndex: syncTab.providerIndex()
                    onActivated: function(index) { syncTab.setProviderIndex(index) }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider !== "none"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            SettingRow {
                objectName: "syncEndpointRow"
                visible: syncTab.syncProvider !== "none"
                width: parent.width
                leftPadding: 18
                rightPadding: 18
                title: syncTab.syncProvider === "webdav" ? "服务器地址 (Server URL)" : "Endpoint 服务地址"
                ValueField {
                    width: 220
                    text: syncTab.syncEndpoint
                    placeholderText: syncTab.syncProvider === "webdav"
                                     ? "https://example.com/dav/" : "https://..."
                    onTextEdited: function(value) { syncTab.syncEndpoint = value }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider === "s3"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            SettingRow {
                visible: syncTab.syncProvider === "s3"
                width: parent.width
                leftPadding: 18
                rightPadding: 18
                title: "Region 区域代号"
                ValueField {
                    width: 220
                    text: syncTab.syncRegion
                    onTextEdited: function(value) { syncTab.syncRegion = value }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider === "s3"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            SettingRow {
                visible: syncTab.syncProvider === "s3"
                width: parent.width
                leftPadding: 18
                rightPadding: 18
                title: "存储桶 Bucket"
                ValueField {
                    width: 220
                    text: syncTab.syncBucket
                    onTextEdited: function(value) { syncTab.syncBucket = value }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider !== "none"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            SettingRow {
                visible: syncTab.syncProvider !== "none"
                width: parent.width
                leftPadding: 18
                rightPadding: 18
                title: syncTab.syncProvider === "webdav" ? "同步目录 (Path)" : "存储路径前缀"
                ValueField {
                    width: 220
                    text: syncTab.syncPathPrefix
                    onTextEdited: function(value) { syncTab.syncPathPrefix = value }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider !== "none"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            SettingRow {
                visible: syncTab.syncProvider !== "none"
                width: parent.width
                leftPadding: 18
                rightPadding: 18
                title: syncTab.syncProvider === "webdav" ? "账号 / 邮箱 (Username)" : "Access Key (AK)"
                ValueField {
                    width: 220
                    text: syncTab.syncProvider === "webdav" ? syncTab.syncUsername : syncTab.syncAccessKey
                    onTextEdited: function(value) {
                        if (syncTab.syncProvider === "webdav") syncTab.syncUsername = value
                        else syncTab.syncAccessKey = value
                    }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider !== "none"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            SettingRow {
                visible: syncTab.syncProvider !== "none"
                width: parent.width
                leftPadding: 18
                rightPadding: 18
                title: syncTab.syncProvider === "webdav" ? "应用授权密码 (App Password)" : "Secret Key (SK)"
                subtitle: appState.keychainAvailable
                          ? "已存入系统钥匙串；留空保留原密钥"
                          : "系统钥匙串不可用"
                ValueField {
                    width: 220
                    password: true
                    text: syncTab.syncSecretInput
                    placeholderText: appState.keychainAvailable ? "留空保留原密钥" : "输入凭据..."
                    onTextEdited: function(value) { syncTab.syncSecretInput = value }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider === "s3"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            Item {
                objectName: "pathStyleEndpointRow"
                visible: syncTab.syncProvider === "s3"
                width: parent.width
                height: 48

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Text {
                        text: "Path-Style Endpoint (MinIO / 七牛 Kodo 推荐)"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.textPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    ToggleSwitch {
                        checked: syncTab.syncUsePathStyle
                        anchors.verticalCenter: parent.verticalCenter
                        onToggled: syncTab.syncUsePathStyle = checked
                    }
                }
            }

            Rectangle {
                visible: syncTab.syncProvider !== "none"
                x: 18
                width: parent.width - 18
                height: 1
                color: Theme.separator
            }

            Item {
                objectName: "syncActionRow"
                visible: syncTab.syncProvider !== "none"
                width: parent.width
                height: visible ? 56 : 0

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PillButton {
                        text: "保存连接配置"
                        variant: "material"
                        fontSize: 12
                        onClicked: {
                            appState.saveCloudSyncConfig({
                                provider: syncTab.syncProvider,
                                endpoint: syncTab.syncEndpoint,
                                region: syncTab.syncRegion,
                                bucket: syncTab.syncBucket,
                                pathPrefix: syncTab.syncPathPrefix,
                                username: syncTab.syncUsername,
                                accessKey: syncTab.syncAccessKey,
                                usePathStyle: syncTab.syncUsePathStyle,
                                allowInsecureTls: false
                            }, syncTab.syncSecretInput)
                            syncTab.syncSecretInput = ""
                        }
                    }
                    PillButton {
                        text: "测试云端连接"
                        variant: "material"
                        fontSize: 12
                        enabled: syncTab.syncProvider !== "none"
                        onClicked: appState.testCloudSyncConnection()
                    }
                    PillButton {
                        text: "清除钥匙串凭据"
                        variant: "material"
                        fontSize: 12
                        onClicked: appState.clearCloudCredentials()
                    }
                }
            }
        }
    }

    Text {
        text: "自动同步"
        font.family: Theme.fontFamily
        font.pixelSize: 14
        font.weight: Font.DemiBold
        color: Theme.textPrimary
        leftPadding: 2
        topPadding: 4
    }

    Rectangle {
        width: parent.width
        height: syncPolicyColumn.implicitHeight
        radius: 12
        color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

        Column {
            id: syncPolicyColumn
            width: parent.width

            SettingRow {
                width: parent.width
                title: "第一步：启动时同步"
                subtitle: "启动应用时自动进行双向云同步"
                ToggleSwitch {
                    checked: !!settings.syncOnStartup
                    onToggled: appState.updateSettings({ syncOnStartup: checked })
                }
            }

            Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

            SettingRow {
                width: parent.width
                title: "第二步：定时自动同步"
                subtitle: "应用运行期间按指定间隔在后台静默双向同步"
                SegmentedControl {
                    options: ["关闭", "15 分钟", "30 分钟", "60 分钟"]
                    currentIndex: settings.autoSyncInterval === "15m" ? 1
                                  : (settings.autoSyncInterval === "30m" ? 2
                                     : (settings.autoSyncInterval === "60m" ? 3 : 0))
                    segmentWidth: 60
                    segmentHeight: 26
                    fontSize: 10
                    onActivated: function(index) {
                        appState.updateSettings({
                            autoSyncInterval: index === 1 ? "15m"
                                              : (index === 2 ? "30m"
                                                 : (index === 3 ? "60m" : "off"))
                        })
                    }
                }
            }
        }
    }

    Text {
        text: "多端同步"
        font.family: Theme.fontFamily
        font.pixelSize: 14
        font.weight: Font.DemiBold
        color: Theme.textPrimary
        leftPadding: 2
        topPadding: 4
    }
    SyncStatusCard {
        width: parent.width
        providerConfigured: syncTab.syncProvider !== "none"
    }
}
