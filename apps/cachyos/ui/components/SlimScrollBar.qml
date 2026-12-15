import QtQuick
import QtQuick.Controls
import ClassFlow

/// Slim scrollbar for long settings and content sheets. Set autoHide for
/// macOS-style overlay behavior (visible only on hover/scroll).
ScrollBar {
    id: root

    policy: ScrollBar.AsNeeded
    property bool autoHide: false
    width: 12
    padding: 3
    minimumSize: 0.08
    orientation: Qt.Vertical
    z: 100
    x: parent ? parent.width - width : 0
    y: parent && parent.topPadding !== undefined ? parent.topPadding : 0
    height: parent && parent.availableHeight !== undefined
            ? parent.availableHeight
            : (parent ? parent.height : implicitHeight)

    contentItem: Rectangle {
        implicitWidth: 6
        implicitHeight: 6
        radius: 3
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.38)
        opacity: root.pressed ? 1.0
                 : (root.active ? 0.95
                    : (root.autoHide && !root.hovered ? 0.0 : 0.80))
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }

    background: Rectangle {
        implicitWidth: 12
        color: "transparent"
    }
}
