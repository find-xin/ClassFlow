import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Staged import preview with strict fail-closed validation summary.
Dialog {
    id: dlg

    width: 520
    height: 560
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    readonly property var preview: appState.importPreview

    background: SheetBackground {}

    function rowValue(value, suffix) {
        return String(value === undefined || value === null ? 0 : value) + (suffix || "")
    }

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 64
            color: Theme.darkMode ? "#15161A" : "#F2F2F7"
            z: -1
        }

        Column {
            anchors.fill: parent
            spacing: 0

            // Header
            Item {
                width: parent.width
                height: 64

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: "导入课表文件预览"
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    Text {
                        text: dlg.preview.valid
                              ? ("检测到合法的 " + (dlg.preview.fileType || "ClassFlow 备份包"))
                              : "文件校验失败，请更换文件后重试"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.textSecondary
                    }
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "取消"
                    variant: "primary"
                    fontSize: 15
                    horizontalPadding: 18
                    verticalPadding: 6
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
                x: 20
                y: 20
                width: parent.width - 40
                spacing: 16

                // Validation error
                Rectangle {
                    visible: dlg.preview.valid === false
                    width: parent.width
                    height: errorText.implicitHeight + 24
                    radius: 12
                    color: Qt.rgba(1, 0.23, 0.19, 0.08)
                    border.width: 0.5
                    border.color: Qt.rgba(1, 0.23, 0.19, 0.18)

                    Text {
                        id: errorText
                        x: 14
                        y: 12
                        width: parent.width - 28
                        text: dlg.preview.error || "未知错误"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.redAccent
                        wrapMode: Text.Wrap
                    }
                }

                // Summary card
                Rectangle {
                    visible: dlg.preview.valid === true
                    width: parent.width
                    height: summaryColumn.implicitHeight
                    radius: 14
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                    border.width: 0.5
                    border.color: Theme.separator

                    Column {
                        id: summaryColumn
                        width: parent.width

                        Repeater {
                            model: [
                                { label: "文件类型", value: dlg.preview.fileType || "ClassFlow 备份包" },
                                { label: "包含学期", value: dlg.rowValue(dlg.preview.semestersCount, " 个") },
                                { label: "课程总数", value: dlg.rowValue(dlg.preview.coursesCount, " 门") },
                                { label: "新增课程", value: dlg.rowValue(dlg.preview.newCoursesCount, " 门") },
                                { label: "同名冲突课程", value: dlg.rowValue(dlg.preview.conflictingCoursesCount, " 门（已存在同名）") },
                                { label: "日程与待办", value: dlg.rowValue(dlg.preview.eventsCount, " 项") }
                            ]

                            delegate: Item {
                                required property var modelData
                                required property int index

                                width: summaryColumn.width
                                height: 48

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    color: Theme.textSecondary
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.value
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    color: Theme.textPrimary
                                }

                                Rectangle {
                                    visible: index < 5
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 18
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Theme.separator
                                }
                            }
                        }
                    }
                }

                // Merge mode card (single supported mode, mirrors macOS recommendation)
                Rectangle {
                    visible: dlg.preview.valid === true
                    width: parent.width
                    height: mergeColumn.implicitHeight + 24
                    radius: 12
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : "#FFFFFF"
                    border.width: 2
                    border.color: Theme.accent

                    Row {
                        id: mergeColumn
                        x: 16
                        y: 12
                        width: parent.width - 32
                        spacing: 12

                        Rectangle {
                            width: 22
                            height: 22
                            radius: 11
                            color: Theme.accent
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                anchors.centerIn: parent
                                width: 8
                                height: 8
                                radius: 4
                                color: "#FFFFFF"
                            }
                        }

                        Column {
                            width: parent.width - 34
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                text: "合并导入（推荐）"
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                                font.weight: Font.Bold
                                color: Theme.textPrimary
                            }
                            Text {
                                width: parent.width
                                text: "保留当前课表，补充新学期、课程和日程，并合并永久排除日期"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                color: Theme.textSecondary
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                // Confirm
                Row {
                    width: parent.width
                    spacing: 8

                    Item { width: Math.max(1, parent.width - 180); height: 1 }

                    PillButton {
                        text: "确认开始导入"
                        variant: "primary"
                        fontSize: 15
                        horizontalPadding: 20
                        verticalPadding: 7
                        enabled: !!dlg.preview.valid
                        onClicked: {
                            if (appState.confirmStagedImport()) dlg.close()
                        }
                    }
                }
            }
        }
    }
}
