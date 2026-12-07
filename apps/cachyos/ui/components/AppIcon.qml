import QtQuick
import ClassFlow

/// Monochrome SVG icon rendered through the C++ tinted icon provider.
Item {
    id: root

    property string name: ""
    property color color: Theme.textPrimary
    property int iconSize: 18
    property real iconOpacity: 1.0

    implicitWidth: iconSize
    implicitHeight: iconSize

    Image {
        anchors.fill: parent
        source: (root.name.length > 0 && root.visible)
                ? "image://icon/" + Theme.colorHex(root.color) + "/" + root.name + ".svg"
                : ""
        sourceSize: Qt.size(Math.max(1, root.iconSize * 2),
                            Math.max(1, root.iconSize * 2))
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: root.iconOpacity
    }
}
