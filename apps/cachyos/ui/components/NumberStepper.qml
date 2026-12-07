import QtQuick
import ClassFlow

/// Compact macOS-style numeric stepper used in settings sheets.
Item {
    id: root

    property int value: 0
    property int from: 0
    property int to: 999
    property int stepSize: 1
    property string suffix: ""

    signal valueModified(int value)

    implicitWidth: 74
    implicitHeight: 28

    function applyValue(next) {
        var clamped = Math.max(from, Math.min(to, next))
        if (clamped !== value) {
            value = clamped
            valueModified(clamped)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
        border.width: 0.75
        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.72, 0.72, 0.76, 0.55)
    }

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        text: root.value + root.suffix
        font.family: Theme.monoFamily
        font.pixelSize: 12
        font.weight: Font.Medium
        color: Theme.textPrimary
    }

    Column {
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        Item {
            width: 16
            height: 11
            AppIcon {
                anchors.centerIn: parent
                name: "chevron-up"
                iconSize: 8
                color: Theme.textSecondary
                iconOpacity: 0.8
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.applyValue(root.value + root.stepSize)
            }
        }

        Item {
            width: 16
            height: 11
            AppIcon {
                anchors.centerIn: parent
                name: "chevron-down"
                iconSize: 8
                color: Theme.textSecondary
                iconOpacity: 0.8
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.applyValue(root.value - root.stepSize)
            }
        }
    }
}
