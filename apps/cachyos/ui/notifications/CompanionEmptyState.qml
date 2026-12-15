import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Empty/no-more-items state for the tray companion timeline.
Item {
    id: root
    objectName: "companionEmptyState"

    property int completedCount: 0
    property bool hasOngoing: false
    property bool hasNext: false

    visible: !hasOngoing && !hasNext
    height: 56


    Rectangle {
        anchors.fill: parent
        radius: 10
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        AppIcon {
            name: (root.completedCount || 0) > 0 ? "circle-check" : "coffee"
            iconSize: 18
            color: (root.completedCount || 0) > 0 ? Theme.greenAccent : Theme.tealAccent
            iconOpacity: 0.85
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                text: (root.completedCount || 0) > 0 ? "今日安排已全部完成" : "今日暂无安排"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }
            Text {
                text: (root.completedCount || 0) > 0
                      ? "已完成 " + root.completedCount + " 项"
                      : "点击下方 + 快速添加"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.textSecondary
            }
        }
    }
}
