import QtQuick
import QtQuick.Controls
import ClassFlow

/// macOS-style slider with tick marks and a floating thumb.
Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property int tickCount: 20

    signal valueModified(real value)

    implicitHeight: 26

    function positionFor(v) {
        var ratio = (v - from) / Math.max(0.0001, to - from)
        return Math.max(0, Math.min(1, ratio))
    }

    function applyMouseX(x) {
        var ratio = Math.max(0, Math.min(1, x / Math.max(1, width)))
        var raw = from + ratio * (to - from)
        var snapped = Math.round(raw / stepSize) * stepSize
        snapped = Math.max(from, Math.min(to, snapped))
        if (Math.abs(snapped - value) > 0.0001) {
            value = snapped
            valueModified(snapped)
        }
    }

    Item {
        id: trackArea
        anchors.fill: parent

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 2
            radius: 1
            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.12)
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 0

            Repeater {
                model: root.tickCount

                delegate: Item {
                    required property int index
                    width: trackArea.width / root.tickCount
                    height: 8
                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: 8
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.14)
                    }
                }
            }
        }

        Rectangle {
            width: 14
            height: 14
            radius: 7
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(trackArea.width - width,
                                   root.positionFor(root.value) * trackArea.width - width / 2))
            color: "#FFFFFF"
            border.width: 0.5
            border.color: Qt.rgba(0, 0, 0, 0.14)

            Behavior on x { NumberAnimation { duration: 80 } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: function(mouse) { root.applyMouseX(mouse.x) }
            onPositionChanged: function(mouse) {
                if (pressed) root.applyMouseX(mouse.x)
            }
        }
    }
}
