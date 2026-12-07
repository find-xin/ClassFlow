import QtQuick
import ClassFlow

/// Capsule button matching WakeUp / macOS pill actions.
Item {
    id: root

    property string text: ""
    property string iconName: ""
    property string variant: "material" // coral | primary | material | dark | plain | danger | softBlue
    property bool selected: false
    property int fontSize: 13
    property int iconSize: 13
    property int horizontalPadding: 14
    property int verticalPadding: 7
    property string colorOverride: ""

    signal clicked()

    readonly property bool isCoral: variant === "coral"
    readonly property bool isPrimary: variant === "primary"
    readonly property bool isDark: variant === "dark" || selected
    readonly property bool isPlain: variant === "plain"
    readonly property bool isDanger: variant === "danger"
    readonly property bool isSoftBlue: variant === "softBlue"
    readonly property bool isSuccess: variant === "success"

    implicitWidth: contentRow.implicitWidth + horizontalPadding * 2
    implicitHeight: Math.max(28, contentRow.implicitHeight + verticalPadding * 2)
    opacity: enabled ? 1.0 : 0.45
    scale: (mouse.pressed && enabled) ? 0.965 : 1.0
    Behavior on scale { NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: height / 2
        color: {
            if (root.isCoral) return mouse.pressed ? Theme.coralPressed : Theme.coralAccent
            if (root.isPrimary) return mouse.pressed ? Theme.accentPressed : Theme.accent
            if (root.isDark) return Theme.textPrimary
            if (root.isDanger) return Qt.rgba(1, 0.23, 0.19, 0.10)
            if (root.isSoftBlue) return Qt.rgba(0.23, 0.51, 0.96, 0.12)
            if (root.isSuccess) return Qt.rgba(0.20, 0.78, 0.35, 0.12)
            if (root.isPlain) return "transparent"
            return mouse.containsMouse
                   ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.90))
                   : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.58))
        }
        border.width: (root.isPlain || root.isCoral || root.isPrimary || root.isDark) ? 0 : 1
        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.58)
        Behavior on color { ColorAnimation { duration: 85 } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: !root.isPlain && !root.isCoral && !root.isPrimary && !root.isDark && !root.isDanger
            color: "transparent"
            border.width: 1
            border.color: Theme.darkMode ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(0, 0, 0, 0.04)
            opacity: 0.4
            anchors.margins: 0.5
        }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 5

        AppIcon {
            visible: root.iconName.length > 0
            name: root.iconName
            iconSize: root.iconSize
            color: textLabel.color
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: textLabel
            text: root.text
            font.family: Theme.fontFamily
            font.pixelSize: root.fontSize
            font.weight: (root.isCoral || root.isPrimary || root.isDark) ? Font.DemiBold : Font.Medium
            color: {
                if (root.colorOverride.length > 0) return root.colorOverride
                if (root.isCoral || root.isPrimary || root.isDark) return "#FFFFFF"
                if (root.isDanger) return Theme.redAccent
                if (root.isSoftBlue) return Theme.accent
                if (root.isSuccess) return Theme.tealAccent
                return Theme.textPrimary
            }
            verticalAlignment: Text.AlignVCenter
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: root.enabled
        onClicked: root.clicked()
    }
}
