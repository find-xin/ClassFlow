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
    property Item backdropItem: null

    signal selected(string id)

    onSelectedTabChanged: if (tabMaterialRefresh) tabMaterialRefresh.restart()

    implicitHeight: 48
    property string hoveredTab: ""

    Rectangle {
        id: capsule
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -2
        width: tabRow.implicitWidth + 8
        height: 40
        radius: 20
        color: "transparent"
        border.width: 0

        FrostedMaterial {
            id: tabFrost
            anchors.fill: parent
            radius: parent.radius
            tint: Theme.darkMode ? "#1C1C1E" : "#FFFFFF"
            tintOpacity: 0.70
            backdrop: root.backdropItem
            liveBackdrop: false
            blurAmount: 0.55
        }

        Timer {
            id: tabMaterialRefresh
            interval: 180
            repeat: false
            onTriggered: tabFrost.refresh()
        }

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
            spacing: 6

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

                    width: Math.max(62, label.implicitWidth + 36)
                    height: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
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
                        font.pixelSize: 13
                        font.weight: tabItem.selected ? Font.Bold : Font.Medium
                        color: tabItem.selected ? Theme.accent : Theme.textSecondary
                    }

                    Rectangle {
                        width: tabItem.selected ? 16 : 0
                        height: 2.5
                        radius: 1.25
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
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

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            enabled: false
            border.width: 0.6
            border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.72)
        }
    }
}
