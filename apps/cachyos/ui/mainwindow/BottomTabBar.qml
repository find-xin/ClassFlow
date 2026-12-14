import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import ClassFlow

/// Minimal floating frosted navigation capsule matching macOS WakeUpTabBar.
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
    property string hoveredTab: ""

    Rectangle {
        id: capsule
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -2
        width: tabRow.implicitWidth + 12
        height: 46
        radius: 23
        color: Theme.darkMode ? Qt.rgba(0.10, 0.11, 0.14, 0.82)
                              : Qt.rgba(1, 1, 1, 0.78)
        border.width: 0.6
        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.72)

        RectangularShadow {
            anchors.fill: parent
            radius: parent.radius
            blur: 18
            color: Qt.rgba(0, 0, 0, 0.16)
            offset: Qt.point(0, 6)
            z: -1
        }

        Row {
            id: tabRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: root.tabs

                delegate: Item {
                    id: tabItem
                    required property var modelData

                    readonly property string tabId: modelData.id !== undefined
                                                   ? String(modelData.id) : String(modelData)
                    readonly property string tabLabel: modelData.label !== undefined
                                                       ? String(modelData.label) : String(modelData)
                    readonly property bool selected: tabId === root.selectedTab

                    width: Math.max(72, label.implicitWidth + 36)
                    height: 38

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 18
                        color: tabItem.selected
                               ? Theme.alpha(Theme.accent, 0.14)
                               : (root.hoveredTab === tabItem.tabId ? Theme.hoverFill : "transparent")
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: tabItem.tabLabel
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: tabItem.selected ? Font.DemiBold : Font.Medium
                        color: tabItem.selected ? Theme.accent : Theme.textSecondary
                    }

                    Rectangle {
                        width: tabItem.selected ? 16 : 0
                        height: 2.5
                        radius: 1.25
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        opacity: tabItem.selected ? 1.0 : 0.0
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.hoveredTab = tabItem.tabId
                        onExited: if (root.hoveredTab === tabItem.tabId) root.hoveredTab = ""
                        onClicked: root.selected(tabItem.tabId)
                    }
                }
            }
        }
    }
}
