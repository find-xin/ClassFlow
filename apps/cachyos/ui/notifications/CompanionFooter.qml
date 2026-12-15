import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Footer actions for the tray companion window.
RowLayout {
    id: root
    objectName: "companionFooter"

    signal openMainRequested()
    signal quickAddRequested()
    signal settingsRequested()
    signal quitRequested()

    height: 26
    spacing: 6

    PillButton {
        text: "打开主课表"
        variant: "primary"
        fontSize: 12
        horizontalPadding: 11
        verticalPadding: 4
        minimumHeight: 24
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.openMainRequested()
    }

    Item { Layout.fillWidth: true }

    Rectangle {
        width: 24
        height: 24
        radius: 6
        Layout.alignment: Qt.AlignVCenter
        color: plusMouse.containsMouse
               ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10))
               : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05))

        AppIcon {
            anchors.centerIn: parent
            name: "plus"
            iconSize: 12
            color: plusMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
        }
        MouseArea {
            id: plusMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.quickAddRequested()
        }
    }

    Rectangle {
        width: 24
        height: 24
        radius: 6
        Layout.alignment: Qt.AlignVCenter
        color: settingsMouse.containsMouse
               ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10))
               : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05))

        AppIcon {
            anchors.centerIn: parent
            name: "settings"
            iconSize: 12
            color: settingsMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
        }
        MouseArea {
            id: settingsMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.settingsRequested()
        }
    }

    Rectangle {
        id: quitButton
        width: quitLabel.implicitWidth + 16
        height: 24
        radius: 6
        Layout.alignment: Qt.AlignVCenter
        color: quitMouse.containsMouse
               ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10))
               : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05))

        Text {
            id: quitLabel
            anchors.centerIn: parent
            text: "退出"
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
            color: quitMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
        }

        MouseArea {
            id: quitMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.quitRequested()
        }
    }
}
