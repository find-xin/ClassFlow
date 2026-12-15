import QtQuick
import QtQuick.Controls
import ClassFlow

Column {
    objectName: "aiContent"
    spacing: 10

                            Text {
                                text: "本地 MCP 服务"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Rectangle {
                                width: parent.width
                                height: aiGroupColumn.implicitHeight + 20
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: aiGroupColumn
                                    x: 16
                                    y: 14
                                    width: parent.width - 32
                                    spacing: 10

                                    Text {
                                        text: "ClassFlow MCP · stdio JSON-RPC 2.0 · 30 项工具 · inotify 邮箱"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                    }

                                    Item {
                                        width: parent.width
                                        height: 30

                                        Text {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 150
                                            text: "服务器路径"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            color: Theme.textPrimary
                                        }

                                        ValueField {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 160
                                            anchors.right: parent.right
                                            height: 30
                                            readOnly: true
                                            text: appState.mcpBinaryPath()
                                        }
                                    }

                                    Text {
                                        text: "Antigravity / Claude 桌面配置"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Theme.textPrimary
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 116
                                        radius: 8
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.72)
                                        border.width: 0.5
                                        border.color: Theme.separator

                                        ScrollView {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            clip: true
                                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                            ScrollBar.vertical: SlimScrollBar { autoHide: true }
                                            TextArea {
                                                readOnly: true
                                                wrapMode: TextArea.Wrap
                                                text: appState.generateAntigravityMcpJson()
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 10
                                                color: Theme.textPrimary
                                                selectByMouse: true
                                                background: Item {}
                                            }
                                        }
                                    }

                                    Row {
                                        spacing: 8
                                        PillButton {
                                            text: "复制 MCP 配置"
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: appState.copyToClipboard(appState.generateAntigravityMcpJson())
                                        }
                                        PillButton {
                                            text: "复制 Waybar 配置"
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: appState.copyToClipboard(appState.generateWaybarConfigSnippet())
                                        }
                                        PillButton {
                                            text: "发送测试通知"
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: appState.sendDiagnosticNotification()
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "Waybar / Hyprpanel 状态模块"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: 128
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                ScrollView {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    clip: true
                                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                    ScrollBar.vertical: SlimScrollBar { autoHide: true }
                                    TextArea {
                                        readOnly: true
                                        wrapMode: TextArea.Wrap
                                        text: appState.generateWaybarConfigSnippet()
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 10
                                        color: Theme.textPrimary
                                        selectByMouse: true
                                        background: Item {}
                                    }
                                }
                            }
                        
}
