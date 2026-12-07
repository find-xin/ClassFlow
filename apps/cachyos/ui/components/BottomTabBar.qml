import QtQuick
import ClassFlow

/// Minimal bottom navigation bar matching macOS WakeUpTabBar.
Item {
    id: root

    property var tabs: [
        { id: "schedule", label: "日程" },
        { id: "timetable", label: "课程" },
        { id: "study", label: "学习" }
    ]
    property string selectedTab: "timetable"

    signal selected(string id)

    implicitHeight: 58

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop {
                position: 0.45
                color: Theme.darkMode ? Qt.rgba(0.06, 0.07, 0.09, 0.72)
                                      : Qt.rgba(0.92, 0.95, 0.99, 0.72)
            }
            GradientStop {
                position: 1.0
                color: Theme.darkMode ? Qt.rgba(0.06, 0.07, 0.09, 0.94)
                                      : Qt.rgba(0.92, 0.95, 0.99, 0.94)
            }
        }
    }

    Row {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 4
        spacing: 64

        Repeater {
            model: root.tabs

            delegate: Item {
                id: tabItem
                required property var modelData

                readonly property bool selected: (modelData.id || modelData) === root.selectedTab
                readonly property string tabLabel: modelData.label !== undefined ? modelData.label : String(modelData)

                width: Math.max(36, label.implicitWidth)
                height: 40

                Text {
                    id: label
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 2
                    text: tabItem.tabLabel
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: tabItem.selected ? Font.DemiBold : Font.Medium
                    color: tabItem.selected ? Theme.textPrimary : Theme.textSecondary
                    opacity: tabItem.selected ? 1.0 : 0.82
                }

                Rectangle {
                    width: tabItem.selected ? 20 : 0
                    height: 3
                    radius: 1.5
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    opacity: tabItem.selected ? 1.0 : 0.0
                    color: Theme.textPrimary

                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selected(tabItem.modelData.id !== undefined ? tabItem.modelData.id : String(tabItem.modelData))
                }
            }
        }
    }
}
