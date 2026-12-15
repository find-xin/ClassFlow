import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Later section of the tray companion timeline.
Column {
    id: root
    objectName: "companionLaterSection"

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
        visible: (root.count || 0) > 2

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: Qt.rgba(0, 0, 0, Theme.darkMode ? 0.14 : 0.035)
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 6
            AppIcon {
                name: "clock"
                iconSize: 10
                color: Theme.textSecondary
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: "稍后还有 " + (root.count || 0) + " 项"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                color: Theme.textPrimary
                opacity: 0.86
                anchors.verticalCenter: parent.verticalCenter
            }
            Item { width: parent.width - 130; height: 1 }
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
        width: parent.width
        height: Math.min(184, ((root.count || 0) <= 2 || root.expanded
                                ? (root.entries || []).length : 0) * 34)
        visible: height > 0
        clip: true
        contentWidth: availableWidth
        contentHeight: laterColumn.implicitHeight
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: SlimScrollBar { autoHide: true }

        Column {
            id: laterColumn
            width: parent.width
            spacing: 2

            Repeater {
                model: (root.count || 0) <= 2 || root.expanded ? (root.entries || []) : []
                delegate: CompanionTimelineRow {
                    onActivated: function(item) { root.openRequested(item) }
                }
            }
        }
    }
}
