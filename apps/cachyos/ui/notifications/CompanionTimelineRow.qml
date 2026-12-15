import QtQuick
import QtQuick.Layouts
import ClassFlow

/// One timeline row in the tray companion (completed/later sections).
Item {
    id: root

    required property var modelData
    signal activated(var item)

    width: parent ? parent.width : 280
    height: 34


    Rectangle {
        anchors.fill: parent
        radius: 7
        color: rowMouse.containsMouse ? Theme.hoverFill : "transparent"
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 7

        Rectangle {
            Layout.preferredWidth: 6.5
            Layout.preferredHeight: 6.5
            Layout.alignment: Qt.AlignVCenter
            radius: 3.25
            color: modelData.color || Theme.accent
        }
        Column {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1
            Text {
                text: modelData.title || ""
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textPrimary
                width: parent.width
                elide: Text.ElideRight
            }
            Text {
                visible: !!(modelData.subtitleText || "").length
                text: modelData.subtitleText || ""
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.textSecondary
                width: parent.width
                elide: Text.ElideRight
            }
        }
        Text {
            Layout.alignment: Qt.AlignVCenter
            text: modelData.timeRangeText || ""
            font.family: Theme.monoFamily
            font.pixelSize: 10
            color: Theme.textSecondary
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated(root.modelData)
    }
}
