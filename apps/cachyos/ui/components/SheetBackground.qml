import QtQuick
import QtQuick.Effects
import ClassFlow

/// Rounded sheet surface with the soft macOS window shadow.
Item {
    id: root

    property color sheetColor: Theme.sheetBg
    property bool shadowEnabled: true

    Rectangle {
        id: panel
        anchors.fill: parent
        radius: 14
        color: root.sheetColor
        border.width: 0.5
        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
        clip: true
    }

    RectangularShadow {
        visible: root.shadowEnabled
        anchors.fill: panel
        radius: panel.radius
        blur: 34
        color: Theme.darkMode ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.18)
        offset: Qt.point(0, 12)
        z: -1
    }
}
