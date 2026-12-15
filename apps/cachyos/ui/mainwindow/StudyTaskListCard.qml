import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Task list card split from StudyFocusView. Data/filtering stay with the page;
/// this card owns the row visuals and reports filter/add/start intent.
Rectangle {
    id: root

    property var tasks: []
    property string taskFilter: "inProgress"
    property bool isRunning: false

    signal filterChanged(string filter)
    signal addTaskRequested()
    signal startTaskRequested(var task)

    width: parent.width
    height: Math.max(170, taskCardContent.implicitHeight + 36)
    radius: 16
    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
    border.width: 0.6
    border.color: Theme.alpha(Theme.textPrimary, 0.09)

    Column {
        id: taskCardContent
        x: 18
        y: 18
        width: parent.width - 36
        spacing: 14

        Item {
            width: parent.width
            height: 28

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "待办清单"
                font.family: Theme.fontFamily
                font.pixelSize: 16
                font.weight: Font.Bold
                color: Theme.textPrimary
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                SegmentedControl {
                    options: ["进行中", "全部", "已完成"]
                    currentIndex: root.taskFilter === "inProgress" ? 0
                                  : (root.taskFilter === "all" ? 1 : 2)
                    segmentWidth: 58
                    segmentHeight: 24
                    fontSize: 11
                    onActivated: function(index) {
                        root.filterChanged(index === 0 ? "inProgress" : (index === 1 ? "all" : "completed"))
                    }
                }

                PillButton {
                    text: "新建待办"
                    iconName: "plus"
                    iconSize: 10
                    variant: "material"
                    fontSize: 12
                    horizontalPadding: 12
                    verticalPadding: 5
                    onClicked: root.addTaskRequested()
                }
            }
        }

        Column {
            width: parent.width
            spacing: 9

            Repeater {
                model: root.tasks

                delegate: Rectangle {
                    id: studyTaskRow
                    required property var modelData

                    width: parent.width
                    height: 68
                    radius: 12
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.54)

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        Item {
                            width: 20
                            height: 20
                            anchors.verticalCenter: parent.verticalCenter
                            AppIcon {
                                anchors.centerIn: parent
                                name: modelData.isCompleted ? "circle-check" : "circle"
                                iconSize: 20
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
                            width: parent.width - 20 - 10 - 10 - 70 - 160
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            RowLayout {
                                width: Math.min(parent.width, implicitWidth)
                                spacing: 6

                                Text {
                                    Layout.fillWidth: false
                                    Layout.minimumWidth: 60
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
                                    width: taskCourseTag.implicitWidth + 12
                                    height: 16
                                    radius: 8
                                    color: Theme.alpha(Theme.accent, 0.12)
                                    Text {
                                        id: taskCourseTag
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
                                    width: taskPriorityTag.implicitWidth + 10
                                    height: 16
                                    radius: 8
                                    color: Theme.alpha(Theme.priorityColor(modelData.priority), 0.12)
                                    Text {
                                        id: taskPriorityTag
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
                                    spacing: 3

                                    AppIcon {
                                        name: "calendar-days"
                                        iconSize: 11
                                        color: Theme.textSecondary
                                        iconOpacity: 0.7
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: modelData.dueDate || ""
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 11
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
                            width: focusBadge.implicitWidth + 14
                            height: 22
                            radius: 11
                            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                            anchors.verticalCenter: parent.verticalCenter

                            Row {
                                id: focusBadge
                                anchors.centerIn: parent
                                spacing: 3
                                AppIcon {
                                    name: "clock"
                                    iconSize: 10
                                    color: Theme.textSecondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: (modelData.totalFocusMinutes || 0) + "/"
                                          + (modelData.targetMinutes || 45) + "m"
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        PillButton {
                            visible: !modelData.isCompleted
                            text: (appState.activeTaskId === modelData.id && root.isRunning)
                                  ? "计时中" : "开始"
                            iconName: (appState.activeTaskId === modelData.id && root.isRunning)
                                     ? "timer" : "play"
                            iconSize: 9
                            variant: (appState.activeTaskId === modelData.id && root.isRunning)
                                     ? "primary" : "material"
                            fontSize: 11
                            horizontalPadding: 10
                            verticalPadding: 4
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: root.startTaskRequested(modelData)
                        }

                        GhostIconButton {
                            iconName: "trash-2"
                            iconSize: 12
                            buttonSize: 26
                            iconColor: Theme.textSecondary
                            iconOpacity: 0.55
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: appState.deleteTask(modelData.id)
                        }
                    }
                }
            }

            Item {
                visible: root.tasks.length === 0
                width: parent.width
                height: 110

                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    AppIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "check"
                        iconSize: 28
                        color: Theme.textSecondary
                        iconOpacity: 0.4
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.taskFilter === "completed"
                              ? "暂无已完成待办"
                              : "暂无待办任务，点击上方新建添加"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.textSecondary
                    }
                }
            }
        }
    }
}
