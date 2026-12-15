import QtQuick
import ClassFlow

/// Focus mode switcher split from StudyFocusView. Selection visuals live here;
/// the page owns `hasSession` locking and the effective mode.
Rectangle {
    id: root

    property string effectiveMode: "pomodoro"
    property bool locked: false

    signal modeSelected(string mode)

    width: modeRow.implicitWidth + 6
    height: 32
    radius: 16
    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.60)

    Row {
        id: modeRow
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: [
                { id: "pomodoro", label: "番茄钟", icon: "timer" },
                { id: "countup", label: "正向计时", icon: "alarm-clock" }
            ]

            delegate: Item {
                id: modeItem
                required property var modelData
                readonly property bool selected: root.effectiveMode === "count_up"
                                                ? modelData.id === "countup"
                                                : modelData.id === "pomodoro"

                width: modelData.id === "countup" ? 100 : 86
                height: 28

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: modeItem.selected ? Theme.alpha(Theme.accent, 0.14) : "transparent"
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 5

                    AppIcon {
                        name: modeItem.modelData.icon
                        iconSize: 11
                        color: modeItem.selected ? Theme.accent : Theme.textSecondary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: modeItem.modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: modeItem.selected ? Font.DemiBold : Font.Medium
                        color: modeItem.selected ? Theme.accent : Theme.textSecondary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !root.locked
                    cursorShape: root.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: root.modeSelected(modeItem.modelData.id)
                }
            }
        }
    }
}
