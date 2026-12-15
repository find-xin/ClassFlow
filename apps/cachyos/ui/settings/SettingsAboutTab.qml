import QtQuick
import QtQuick.Controls
import ClassFlow

Column {
    objectName: "aboutContent"
    spacing: 12

                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    source: "qrc:/app/org.classflow.ClassFlow.svg"
                                    sourceSize: Qt.size(112, 112)
                                    width: 56
                                    height: 56
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }

                                Column {
                                    width: parent.width
                                    spacing: 4
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "ClassFlow for CachyOS"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 22
                                        font.weight: Font.Bold
                                        color: Theme.textPrimary
                                    }
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: versionText.implicitWidth + 20
                                        height: 24
                                        radius: 12
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                                        Text {
                                            id: versionText
                                            anchors.centerIn: parent
                                            text: "v" + appState.appVersion
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.textSecondary
                                        }
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "CachyOS 原生课程表与日程管理"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: aboutInfoColumn.implicitHeight
                                    radius: 12
                                    color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                    Column {
                                        id: aboutInfoColumn
                                        width: parent.width
                                        Repeater {
                                            model: [
                                                { label: "运行平台", value: "CachyOS / Arch Linux · x86_64" },
                                                { label: "核心引擎", value: "ClassFlowCore " + appState.appVersion },
                                                { label: "数据模式", value: "本地离线优先 · 可选 WebDAV / S3" },
                                                { label: "开源协议", value: "Apache License 2.0" }
                                            ]
                                            delegate: Item {
                                                required property var modelData
                                                required property int index
                                                width: parent.width
                                                height: 42

                                                Text {
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: 18
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: modelData.label
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 13
                                                    color: Theme.textSecondary
                                                }
                                                Text {
                                                    anchors.right: parent.right
                                                    anchors.rightMargin: 18
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: modelData.value
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 13
                                                    font.weight: Font.Medium
                                                    color: Theme.textPrimary
                                                }
                                                Rectangle {
                                                    visible: index < 3
                                                    anchors.bottom: parent.bottom
                                                    x: 18
                                                    width: parent.width - 18
                                                    height: 1
                                                    color: Theme.separator
                                                }
                                            }
                                        }
                                    }
                                }

                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 12

                                    PillButton {
                                        text: "GitHub 主页"
                                        iconName: "external-link"
                                        iconSize: 12
                                        fontSize: 12
                                        variant: "material"
                                        fillColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08)
                                                                  : Qt.rgba(1, 1, 1, 0.92)
                                        borderWidth: 1
                                        borderColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14)
                                                                    : Qt.rgba(0, 0, 0, 0.10)
                                        onClicked: Qt.openUrlExternally("https://github.com/find-xin/ClassFlow")
                                    }

                                    PillButton {
                                        text: "复制版本信息"
                                        iconName: "clipboard"
                                        iconSize: 12
                                        fontSize: 12
                                        variant: "material"
                                        fillColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08)
                                                                  : Qt.rgba(1, 1, 1, 0.92)
                                        borderWidth: 1
                                        borderColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14)
                                                                    : Qt.rgba(0, 0, 0, 0.10)
                                        onClicked: {
                                            versionClipboard.selectAll()
                                            versionClipboard.copy()
                                        }
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Copyright © 2026 ClassFlow Contributors"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    opacity: 0.85
                                }

                                TextEdit {
                                    id: versionClipboard
                                    visible: false
                                    text: "ClassFlow " + appState.appVersion + " (CachyOS, Qt 6 Quick)"
                                }
                            
}
