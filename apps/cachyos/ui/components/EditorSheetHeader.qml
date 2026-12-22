import QtQuick
import ClassFlow

/// Canonical editor sheet header: 取消 left, centered title (+ optional subtitle),
/// primary pill confirm right. Height 48 with a hairline divider.
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string cancelText: "取消"
    property string confirmText: "保存"
    property bool confirmEnabled: true
    property bool customCenter: false
    default property alias centerData: centerSlot.data

    signal canceled()
    signal confirmed()

    width: parent ? parent.width : 0
    height: 48

    Item {
        id: cancelArea
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: cancelLabel.implicitWidth + 24
        height: 48

        Text {
            id: cancelLabel
            anchors.centerIn: parent
            text: root.cancelText
            font.family: Theme.fontFamily
            font.pixelSize: 14
            font.weight: Font.Medium
            color: Theme.textSecondary
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.canceled()
        }
    }

    Column {
        visible: !root.customCenter
        anchors.centerIn: parent
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: 16
            font.weight: Font.Bold
            color: Theme.textPrimary
        }

        Text {
            visible: root.subtitle.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.subtitle
            font.family: Theme.fontFamily
            font.pixelSize: 10
            color: Theme.textSecondary
        }
    }

    Item {
        id: centerSlot
        visible: root.customCenter
        anchors.centerIn: parent
        width: childrenRect.width
        height: childrenRect.height
    }

    PillButton {
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        text: root.confirmText
        variant: "primary"
        fontSize: 13
        horizontalPadding: 14
        verticalPadding: 5
        enabled: root.confirmEnabled
        onClicked: root.confirmed()
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.separator
    }
}
