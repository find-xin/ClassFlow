import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Staged import preview with strict fail-closed validation summary.
Dialog {
    id: dlg

    width: 480
    height: 460
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    readonly property var preview: appState.importPreview

    background: SheetBackground {}

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            Item {
                width: parent.width
                height: 54

                Text {
                    anchors.centerIn: parent
                    text: "导入预览"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "关闭"
                    variant: "plain"
                    fontSize: 13
                    onClicked: {
                        appState.cancelStagedImport()
                        dlg.close()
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

            Column {
                x: 26
                y: 24
                width: parent.width - 52
                spacing: 16

                Row {
                    spacing: 8
                    AppIcon {
                        name: dlg.preview.valid ? "circle-check" : "alert-triangle"
                        iconSize: 18
                        color: dlg.preview.valid ? Theme.greenAccent : Theme.redAccent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: dlg.preview.valid ? "文件校验通过，可以导入" : "文件校验失败"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: dlg.preview.valid ? Theme.greenAccent : Theme.redAccent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    visible: dlg.preview.valid === false
                    width: parent.width
                    height: errorText.implicitHeight + 20
                    radius: 9
                    color: Qt.rgba(1, 0.23, 0.19, 0.08)
                    Text {
                        id: errorText
                        x: 10
                        y: 10
                        width: parent.width - 20
                        text: dlg.preview.error || "未知错误"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.redAccent
                        wrapMode: Text.Wrap
                    }
                }

                Column {
                    visible: dlg.preview.valid === true
                    width: parent.width
                    spacing: 8

                    Text {
                        text: "文件类型：" + (dlg.preview.fileType || "未知")
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "学期：" + (dlg.preview.semestersCount || 0)
                              + "    课程：" + (dlg.preview.coursesCount || 0)
                              + "    日程：" + (dlg.preview.eventsCount || 0)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.textSecondary
                    }
                    Text {
                        text: "新增课程：" + (dlg.preview.newCoursesCount || 0)
                              + "    冲突课程：" + (dlg.preview.conflictingCoursesCount || 0)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.textSecondary
                    }
                    Text {
                        text: "导入将合并到当前学期；校验和、必需文件与清单数量会再次核对。"
                        width: parent.width
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                        wrapMode: Text.Wrap
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Item { width: parent.width - 200; height: 1 }

                    PillButton {
                        text: "取消"
                        variant: "material"
                        fontSize: 12
                        onClicked: {
                            appState.cancelStagedImport()
                            dlg.close()
                        }
                    }

                    PillButton {
                        text: "确认导入"
                        variant: "coral"
                        fontSize: 12
                        enabled: !!dlg.preview.valid
                        onClicked: {
                            if (appState.confirmStagedImport()) dlg.close()
                        }
                    }
                }
            }
        }
    }

    onOpened: {
        if (!preview.valid) return
    }
}
