import QtQuick
import ClassFlow

/// Capsule button matching WakeUp / macOS pill actions.
Item {
    id: root

    property string text: ""
    property string iconName: ""
    property string variant: "material" // coral | primary | tinted | material | dark | plain | danger | softBlue
    property bool selected: false
    property int fontSize: 13
    property int iconSize: 13
    property int horizontalPadding: 14
    property int verticalPadding: 7
    property string colorOverride: ""
    property color tintColor: Theme.accent
    property color fillColor: "transparent"
    property color borderColor: "transparent"
    property int borderWidth: -1
    property int cornerRadius: -1
    property int minimumHeight: 28

    signal clicked()

    readonly property bool isCoral: variant === "coral"
    readonly property bool isPrimary: variant === "primary"
    readonly property bool isDark: variant === "dark" || selected
    readonly property bool isPlain: variant === "plain"
    readonly property bool isDanger: variant === "danger"
    readonly property bool isSoftBlue: variant === "softBlue"
    readonly property bool isTinted: variant === "tinted"
    readonly property bool isSuccess: variant === "success"

    implicitWidth: contentRow.implicitWidth + horizontalPadding * 2
    implicitHeight: Math.max(minimumHeight, contentRow.implicitHeight + verticalPadding * 2)
    opacity: enabled ? 1.0 : 0.45
    scale: (mouse.pressed && enabled) ? 0.965 : 1.0
    Behavior on scale { NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: root.cornerRadius >= 0 ? root.cornerRadius : height / 2
        color: {
            if (root.isCoral) return mouse.pressed ? Theme.coralPressed : Theme.accent
            if (root.isPrimary) return mouse.pressed ? Qt.darker(root.tintColor, 1.12) : root.tintColor
            if (root.isDark) return Theme.textPrimary
            if (root.isDanger) return Qt.rgba(1, 0.23, 0.19, 0.10)
            if (root.isTinted) return Theme.alpha(root.tintColor, mouse.pressed ? 0.20 : 0.13)
            if (root.isSoftBlue) return Theme.alpha(root.tintColor, 0.12)
            if (root.isSuccess) return Theme.alpha(Theme.greenAccent, 0.12)
            if (root.isPlain) return "transparent"
            if (root.fillColor.a > 0) return mouse.pressed ? Qt.darker(root.fillColor, 1.08) : root.fillColor
            return mouse.containsMouse
                   ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.90))
                   : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.58))
        }
        border.width: root.borderWidth >= 0
                      ? root.borderWidth
                      : ((root.isPlain || root.isCoral || root.isPrimary || root.isDark || root.fillColor.a > 0) ? 0 : 1)
        border.color: root.borderColor.a > 0
                      ? root.borderColor
                      : (root.isTinted
                         ? Theme.alpha(root.tintColor, 0.22)
                         : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.58)))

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
            font.weight: (root.isCoral || root.isPrimary || root.isDark || root.isTinted) ? Font.DemiBold : Font.Medium
            color: {
                if (root.colorOverride.length > 0) return root.colorOverride
                if (root.isDark) return Theme.darkMode ? "#1C1C1E" : "#FFFFFF"
                if (root.isCoral || root.isPrimary) return "#FFFFFF"
                if (root.isDanger) return Theme.redAccent
                if (root.isTinted || root.isSoftBlue) return root.tintColor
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
