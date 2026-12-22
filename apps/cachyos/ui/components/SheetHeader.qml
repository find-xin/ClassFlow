import QtQuick
import ClassFlow

/// Canonical dialog header: title (and optional subtitle) left, trailing actions right.
/// Height 48, transparent over the sheet surface, hairline divider at the bottom.
Item {
    id: root

    default property alias actions: actionRow.data
    property string title: ""
    property string subtitle: ""
    property int titleFontSize: 16

    width: parent ? parent.width : 0
    height: 48

    Column {
        id: titleColumn
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.right: actionRow.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        Text {
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: root.titleFontSize
            font.weight: Font.Bold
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
        id: actionRow
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.separator
    }
}
