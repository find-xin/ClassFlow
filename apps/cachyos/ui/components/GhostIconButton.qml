import QtQuick
import QtQuick.Controls
import ClassFlow

/// Circular ghost action button matching the macOS toolbar icon treatment.
Item {
    id: root

    property string iconName: ""
    property int buttonSize: 32
    property int iconSize: 16
    property color iconColor: Theme.textPrimary
    property real iconOpacity: 0.86
    property color hoverColor: Theme.hoverFill
    property string tip: ""

    signal clicked()

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    opacity: enabled ? 1.0 : 0.38
    scale: (mouse.pressed && enabled) ? 0.92 : 1.0
    Behavior on scale { NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }

    Rectangle {
        id: hoverCircle
        anchors.centerIn: parent
        width: root.buttonSize
        height: root.buttonSize
        radius: width / 2
        color: root.hoverColor
        opacity: (mouse.containsMouse && root.enabled) ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 85 } }
    }

    AppIcon {
        anchors.centerIn: parent
        name: root.iconName
        iconSize: root.iconSize
        color: root.iconColor
        opacity: mouse.containsMouse && root.enabled ? 1.0 : root.iconOpacity
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: root.enabled
        onClicked: root.clicked()
    }

    ToolTip.visible: mouse.containsMouse && tip.length > 0
    ToolTip.text: tip
    ToolTip.delay: 500
}
