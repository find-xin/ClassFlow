import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Completed section of the tray companion timeline.
Column {
    id: root
    objectName: "companionCompletedSection"

    property var entries: []
    property int count: 0
    property bool expanded: false
    signal toggleRequested()
    signal openRequested(var entry)

    visible: count > 0

    spacing: 3

    Item {
        width: parent.width
        height: 26

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: Qt.rgba(0, 0, 0, Theme.darkMode ? 0.16 : 0.035)
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 6

            AppIcon {
                name: "circle-check"
                iconSize: 10
                color: Theme.textSecondary
                iconOpacity: 0.75
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: "已结束 " + (root.count || 0) + " 项"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textSecondary
                anchors.verticalCenter: parent.verticalCenter
            }
            Item { width: parent.width - 190; height: 1 }
            Text {
                text: {
                    var list = root.entries || []
                    if (list.length === 0) return ""
                    var first = String(list[0].timeRangeText || "")
                    var last = String(list[list.length - 1].timeRangeText || "")
                    if (first.length === 0 || last.length === 0) return ""
                    var a = first.split("–")[0]
                    var b = last.split("–").pop()
                    return a + "–" + b
                }
                font.family: Theme.monoFamily
                font.pixelSize: 10
                color: Theme.textSecondary
                opacity: 0.75
                anchors.verticalCenter: parent.verticalCenter
            }
            AppIcon {
                name: root.expanded ? "chevron-down" : "chevron-right"
                iconSize: 9
                color: Theme.textSecondary
                iconOpacity: 0.7
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleRequested()
        }
    }

    ScrollView {
        visible: root.expanded
        width: parent.width
        height: Math.min(148, (root.entries || []).length * 34)
        clip: true
        contentWidth: availableWidth
        contentHeight: completedColumn.implicitHeight
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: SlimScrollBar { autoHide: true }

        Column {
            id: completedColumn
            width: parent.width
            spacing: 2

            Repeater {
                model: root.expanded ? (root.entries || []) : []
                delegate: CompanionTimelineRow {
                    onActivated: function(item) { root.openRequested(item) }
                }
            }
        }
    }
}
