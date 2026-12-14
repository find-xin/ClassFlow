import QtQuick
import QtQuick.Controls
import ClassFlow

/// Paste AISchedule / WakeUp JSON and hand it to the normal staged-import flow.
Dialog {
    id: dlg

    width: 480
    height: 380
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    signal importStaged()

    background: SheetBackground {}

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            Item {
                width: parent.width
                height: 64

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "粘贴导入教务脚本 JSON"
                    font.family: Theme.fontFamily
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "取消"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    color: Theme.textSecondary
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.close()
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Theme.separator
                }
            }

            Text {
                x: 20
                width: parent.width - 40
                topPadding: 12
                bottomPadding: 8
                text: "支持小爱课程表 (AISchedule) 开源适配规范与 WakeUp 课程表 JSON 格式。"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                color: Theme.textSecondary
                elide: Text.ElideRight
            }

            Item {
                x: 20
                width: parent.width - 40
                height: 220

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                    border.width: 0.5
                    border.color: Theme.separator

                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 2
                        clip: true
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        ScrollBar.vertical: SlimScrollBar {}

                        TextArea {
                            id: editor
                            padding: 12
                            placeholderText: "粘贴 AISchedule / WakeUp / 小爱课程表 JSON..."
                            font.family: Theme.monoFamily
                            font.pixelSize: 12
                            color: Theme.textPrimary
                            placeholderTextColor: Theme.textSecondary
                            wrapMode: TextArea.Wrap
                            selectByMouse: true
                            background: Item {}
                        }
                    }
                }
            }

            Text {
                id: errorLabel
                visible: text.length > 0
                x: 22
                width: parent.width - 44
                topPadding: 4
                text: appState.importPreview.valid === false ? (appState.importPreview.error || "") : ""
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.redAccent
                elide: Text.ElideRight
            }

            Item {
                x: 20
                width: parent.width - 40
                height: 32

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "从剪贴板粘贴"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textPrimary
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            editor.forceActiveFocus()
                            editor.paste()
                        }
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "解析并导入"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: editor.text.trim().length > 0 ? Theme.accent : Theme.textSecondary
                    opacity: editor.text.trim().length > 0 ? 1.0 : 0.55
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        enabled: editor.text.trim().length > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (appState.stageImportText(editor.text)) {
                                dlg.importStaged()
                                dlg.close()
                            }
                        }
                    }
                }
            }
        }
    }
}
