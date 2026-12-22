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

    background: SheetBackground { sheetColor: Theme.windowBg }

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            SheetHeader {
                width: parent.width
                title: "粘贴导入教务脚本 JSON"

                PillButton {
                    text: "取消"
                    variant: "material"
                    fontSize: 13
                    horizontalPadding: 14
                    verticalPadding: 5
                    onClicked: dlg.close()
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
                x: 20
                width: parent.width - 40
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
                height: 40

                PillButton {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "从剪贴板粘贴"
                    variant: "material"
                    fontSize: 13
                    horizontalPadding: 14
                    verticalPadding: 6
                    onClicked: {
                        editor.forceActiveFocus()
                        editor.paste()
                    }
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "解析并导入"
                    variant: "primary"
                    fontSize: 13
                    horizontalPadding: 14
                    verticalPadding: 6
                    enabled: editor.text.trim().length > 0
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
