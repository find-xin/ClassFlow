import QtQuick
import QtQuick.Layouts
import ClassFlow

/// All-day event strip at the top of the tray companion timeline.
Item {
    id: root
    objectName: "companionAllDayStrip"

    property var items: []
    signal openRequested(var item)

    visible: (items || []).length > 0
    height: 32


    Rectangle {
        anchors.fill: parent
        radius: 8
        color: Qt.rgba(0, 0, 0, Theme.darkMode ? 0.18 : 0.04)
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 6

        AppIcon {
            name: "sun"
            iconSize: 10
            color: Theme.amberAccent
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            text: "全天"
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Theme.textSecondary
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            text: {
                var titles = []
                var list = root.items || []
                for (var i = 0; i < list.length; ++i) titles.push(list[i].title)
                return titles.join("、")
            }
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
            color: Theme.textPrimary
            width: parent.width - 70
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            var list = root.items || []
            if (list.length > 0) {
                root.openRequested(list[0])
            }
        }
    }
}
