import QtQuick
import QtQuick.Effects
import ClassFlow

/// Frosted rounded panel used by popovers and menus.
Item {
    id: root

    property real panelRadius: 14
    property color panelColor: Theme.popoverBg
    property color panelBorder: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.55)
    property real shadowBlur: 34
    property real shadowOffsetY: 12
    property Item backdrop: null
    property bool frosted: true
    property real tintOpacity: 0.80
    property real blurAmount: 0.55
    property bool liveBackdrop: false

    Rectangle {
        id: panel
        anchors.fill: parent
        radius: root.panelRadius
        color: "transparent"
        border.width: 0

        FrostedMaterial {
            anchors.fill: parent
            radius: root.panelRadius
            tint: root.panelColor
            tintOpacity: root.tintOpacity
            backdrop: root.backdrop
            frosted: root.frosted
            blurAmount: root.blurAmount
            liveBackdrop: root.liveBackdrop
        }

        Rectangle {
            anchors.fill: parent
            radius: root.panelRadius
            color: "transparent"
            enabled: false
            border.width: 0.75
            border.color: root.panelBorder
        }
    }

    RectangularShadow {
        anchors.fill: panel
        radius: panel.radius
        blur: root.shadowBlur
        color: Theme.darkMode ? Qt.rgba(0, 0, 0, 0.50) : Qt.rgba(0, 0, 0, 0.16)
        offset: Qt.point(0, root.shadowOffsetY)
        z: -1
    }
}
