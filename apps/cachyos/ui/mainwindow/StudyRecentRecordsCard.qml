import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Mirrors macOS `RecentFocusRecordsCard`: compact five-row history with a
/// destructive clear action. The confirmation dialog stays at the page level.
Rectangle {
    id: root
    signal clearHistoryRequested()

    visible: (appState.pomodoroRecordsModel || []).length > 0
    width: parent.width
    height: Math.max(120, recentContent.implicitHeight + 36)
    radius: 16
    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
    border.width: 0.6
    border.color: Theme.alpha(Theme.textPrimary, 0.09)

    Column {
        id: recentContent
        x: 18
        y: 18
        width: parent.width - 36
        spacing: 14

        Item {
            width: parent.width
            height: 22

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "最近专注记录"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                color: Theme.textPrimary
            }

            Text {
                anchors.right: clearHistoryButton.visible ? clearHistoryButton.left : parent.right
                anchors.rightMargin: clearHistoryButton.visible ? 8 : 0
                anchors.verticalCenter: parent.verticalCenter
                text: "共记录 " + (appState.pomodoroRecordsModel || []).length + " 次专注"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.textSecondary
            }

            Item {
                id: clearHistoryButton
                visible: (appState.pomodoroRecordsModel || []).length > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: clearHistoryLabel.implicitWidth + 8
                height: 22

                Text {
                    id: clearHistoryLabel
                    anchors.centerIn: parent
                    text: "清空历史"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: Qt.rgba(1, 0.23, 0.19, 0.85)
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearHistoryRequested()
                }
            }
        }

        Column {
            width: parent.width
            spacing: 8

            Repeater {
                model: (appState.pomodoroRecordsModel || []).slice(0, 5)

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool hasCourse: !!(modelData.courseName || "").length
                    width: parent.width
                    height: hasCourse ? 46 : 34
                    radius: 11
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.56)
                    border.width: 0.5
                    border.color: Theme.alpha(Theme.textPrimary, 0.05)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        AppIcon {
                            Layout.alignment: Qt.AlignVCenter
                            name: "circle-check"
                            iconSize: 14
                            color: Theme.accent
                        }

                        Column {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            Text {
                                text: modelData.taskTitle || "自由专注"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                width: parent.width
                            }
                            Text {
                                visible: hasCourse
                                text: modelData.courseName || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            width: modeText.implicitWidth + 12
                            height: 18
                            radius: 9
                            color: Theme.alpha(Theme.textPrimary, Theme.darkMode ? 0.10 : 0.06)

                            Text {
                                id: modeText
                                anchors.centerIn: parent
                                text: modelData.focusMode || "番茄钟"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: Theme.textSecondary
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            text: (modelData.durationMinutes || 0) + " 分钟"
                            font.family: Theme.monoFamily
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                        }

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            text: modelData.timeText || ""
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            color: Theme.textSecondary
                        }
                    }
                }
            }
        }
    }
}
