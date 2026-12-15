import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Mirrors macOS agenda task column. Hover/edit/add logic stays page-driven via
/// signals; completion toggles and the focus shortcut operate on AppState.
Rectangle {
    id: root

    property var tasks: []
    property string taskFilter: "inProgress"

    signal filterChanged(string filter)
    signal editTaskRequested(string taskId)
    signal addTaskRequested()

    width: (parent.width - 18) / 2
    height: Math.max(300, taskListColumn.implicitHeight + 40)
    radius: 16
    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
    border.width: 0.6
    border.color: Theme.alpha(Theme.textPrimary, 0.09)

    Column {
        id: taskListColumn
        x: 18
        y: 18
        width: parent.width - 36
        spacing: 14

        Item {
            width: parent.width
            height: 24

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "学期待办"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                color: Theme.textPrimary
            }

            SegmentedControl {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                options: ["待办中", "全部", "已完成"]
                currentIndex: root.taskFilter === "inProgress" ? 0
                              : (root.taskFilter === "all" ? 1 : 2)
                segmentWidth: 54
                segmentHeight: 24
                fontSize: 11
                onActivated: function(index) {
                    root.filterChanged(index === 0 ? "inProgress" : (index === 1 ? "all" : "completed"))
                }
            }
        }

        Column {
            width: parent.width
            spacing: 9

            Repeater {
                model: root.tasks

                delegate: Rectangle {
                    id: taskRow
                    required property var modelData

                    width: parent.width
                    height: 68
                    radius: 12
                    color: taskHover.containsMouse
                           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.84))
                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.56))
                    border.width: 0.6
                    border.color: taskHover.containsMouse
                                 ? Theme.alpha(Theme.textPrimary, 0.10)
                                 : Theme.alpha(Theme.textPrimary, 0.06)
                    clip: true
                    Behavior on color { ColorAnimation { duration: 90 } }

                    MouseArea {
                        id: taskHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.editTaskRequested(modelData.id)
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        Item {
                            width: 20
                            height: 20
                            anchors.verticalCenter: parent.verticalCenter
                            AppIcon {
                                anchors.centerIn: parent
                                name: modelData.isCompleted ? "circle-check" : "circle"
                                iconSize: 19
                                color: modelData.isCompleted ? Theme.tealAccent : Theme.textSecondary
                                iconOpacity: modelData.isCompleted ? 1.0 : 0.55
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: appState.toggleTaskCompleted(modelData.id)
                            }
                        }

                        Column {
                            width: parent.width - 36 - (taskDurationPill.visible ? taskDurationPill.width : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            RowLayout {
                                width: parent.width
                                clip: true
                                spacing: 5

                                Text {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 40
                                    Layout.alignment: Qt.AlignVCenter
                                    text: modelData.title || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    color: modelData.isCompleted ? Theme.textSecondary : Theme.textPrimary
                                    font.strikeout: !!modelData.isCompleted
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: !!(modelData.courseName || "").length
                                    Layout.alignment: Qt.AlignVCenter
                                    width: courseTag.implicitWidth + 10
                                    height: 16
                                    radius: 8
                                    color: Theme.alpha(Theme.accent, 0.12)
                                    Text {
                                        id: courseTag
                                        anchors.centerIn: parent
                                        text: modelData.courseName || ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }
                                }

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    width: priorityTag.implicitWidth + 8
                                    height: 16
                                    radius: 8
                                    color: Theme.alpha(Theme.priorityColor(modelData.priority), 0.12)
                                    Text {
                                        id: priorityTag
                                        anchors.centerIn: parent
                                        text: modelData.priority || ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: Theme.priorityColor(modelData.priority)
                                    }
                                }

                                Row {
                                    visible: !!(modelData.dueDate || "").length
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 2

                                    AppIcon {
                                        name: "calendar-days"
                                        iconSize: 10
                                        color: Theme.textSecondary
                                        iconOpacity: 0.7
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: modelData.dueDate || ""
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 10
                                        color: Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                Text {
                                    visible: (modelData.frequency || "none") !== "none"
                                    Layout.alignment: Qt.AlignVCenter
                                    text: Theme.frequencyLabel(modelData.frequency)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.textSecondary
                                }
                            }

                            Text {
                                visible: !!(modelData.notes || "").length
                                width: parent.width
                                text: modelData.notes || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            id: taskDurationPill
                            objectName: "agendaTaskDuration"
                            visible: !modelData.isCompleted
                                     && appState.settingsMap.enableStudyModule !== false
                            readonly property int minutes: Math.max(1, Number(modelData.targetMinutes) || 25)
                            width: durationContent.implicitWidth + 12
                            height: 22
                            radius: 11
                            anchors.verticalCenter: parent.verticalCenter
                            color: durationMouse.containsMouse
                                   ? Theme.alpha(Theme.accent, 0.14)
                                   : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08)
                                                     : Qt.rgba(0, 0, 0, 0.045))

                            Row {
                                id: durationContent
                                anchors.centerIn: parent
                                spacing: 2

                                AppIcon {
                                    name: "clock"
                                    iconSize: 10
                                    color: durationMouse.containsMouse ? Theme.accent : Theme.textSecondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: taskDurationPill.minutes + "m"
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 11
                                    color: durationMouse.containsMouse ? Theme.accent : Theme.textSecondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: durationMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: appState.startFocusForItem(modelData.title, modelData.id)
                            }
                        }
                    }
                }
            }

            Item {
                visible: root.tasks.length === 0
                width: parent.width
                height: 230

                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    AppIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "list-checks"
                        iconSize: 36
                        color: Theme.textSecondary
                        iconOpacity: 0.4
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.taskFilter === "completed" ? "暂无已完成的任务" : "今日暂无待办任务"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }
                    PillButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "新建待办目标"
                        iconName: "plus"
                        iconSize: 10
                        variant: "material"
                        fontSize: 12
                        onClicked: root.addTaskRequested()
                    }
                }
            }
        }
    }
}
