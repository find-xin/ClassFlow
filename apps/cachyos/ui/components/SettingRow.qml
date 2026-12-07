import QtQuick
import ClassFlow

/// A macOS Form/List row with a left-hand title and right-hand control slot.
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property int rowHeight: subtitle.length > 0 ? 48 : 44
    property int leftPadding: 16
    property int rightPadding: 16

    default property alias content: controlRow.data

    implicitHeight: rowHeight

    Column {
        anchors.left: parent.left
        anchors.leftMargin: root.leftPadding
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(80, parent.width - root.leftPadding - root.rightPadding - controlRow.width - 16)
        spacing: 1

        Text {
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: 14
            color: Theme.textPrimary
            elide: Text.ElideRight
            width: parent.width
        }

        Text {
            visible: root.subtitle.length > 0
            text: root.subtitle
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.textSecondary
            elide: Text.ElideRight
            width: parent.width
        }
    }

    Row {
        id: controlRow
        anchors.right: parent.right
        anchors.rightMargin: root.rightPadding
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
