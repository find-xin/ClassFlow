import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Sync status + manual actions for the settings page. Kept separate from the
/// large SettingsDialog so the sync workflow can be maintained and tested on
/// its own.
Rectangle {
    id: root

    property bool providerConfigured: true
    readonly property bool busy: appState.syncStateKey === "syncing"
    readonly property bool failed: appState.syncStateKey === "error"

    implicitHeight: content.implicitHeight + 28
    radius: 12
    color: Theme.groupBg

    ColumnLayout {
        id: content
        x: 16
        y: 14
        width: parent.width - 32
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "当前状态"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }

            Text {
                Layout.fillWidth: true
                Layout.maximumWidth: 320
                text: appState.syncStatusText
                font.family: Theme.fontFamily
                font.pixelSize: 12
                color: root.failed ? Theme.redAccent : Theme.tealAccent
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Item { Layout.fillWidth: true }

            PillButton {
                text: "从云端全量覆盖本地"
                variant: "material"
                fontSize: 11
                enabled: root.providerConfigured && !root.busy
                onClicked: appState.forcePullCloudSync()
            }

            PillButton {
                text: "立即双向同步"
                variant: "primary"
                fontSize: 11
                enabled: root.providerConfigured && !root.busy
                onClicked: appState.triggerCloudSync()
            }
        }

        Text {
            Layout.fillWidth: true
            text: "提示：若在某端清空了课表并希望重新从另一端拉取完整课表，请点击「从云端全量覆盖本地」。"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
    }
}
