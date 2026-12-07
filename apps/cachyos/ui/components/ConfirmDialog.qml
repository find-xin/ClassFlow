import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import ClassFlow

/// macOS-style modal alert with the app icon and stacked capsule actions.
/// Used for stop-class and delete confirmations, mirroring SwiftUI's
/// `.confirmationDialog` presentation on macOS.
Dialog {
    id: root

    property string titleText: ""
    property string messageText: ""
    property var actions: []

    signal actionTriggered(string value)

    width: 380
    padding: 0
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.24) }

    function openConfirm(title, message, actionList) {
        titleText = title
        messageText = message
        actions = actionList || []
        open()
    }

    background: Item {
        RectangularShadow {
            anchors.fill: panel
            radius: panel.radius
            blur: 44
            color: Qt.rgba(0, 0, 0, 0.30)
            offset: Qt.point(0, 18)
            z: -1
        }
        Rectangle {
            id: panel
            anchors.fill: parent
            radius: 20
            color: Theme.sheetBg
            border.width: 0.5
            border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)
        }
    }

    contentItem: Column {
        width: root.availableWidth
        spacing: 8
        topPadding: 26
        bottomPadding: 20

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 72
            height: 72
            source: "qrc:/app/org.classflow.ClassFlow.svg"
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        Item { width: 1; height: 2 }

        Text {
            width: parent.width - 48
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.titleText
            font.family: Theme.fontFamily
            font.pixelSize: 16
            font.weight: Font.Bold
            color: Theme.textPrimary
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }

        Text {
            width: parent.width - 56
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.messageText
            font.family: Theme.fontFamily
            font.pixelSize: 13
            color: Theme.textSecondary
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            lineHeight: 1.25
        }

        Item { width: 1; height: 6 }

        Repeater {
            model: root.actions

            delegate: Item {
                required property var modelData

                width: root.width - 48
                height: 38
                anchors.horizontalCenter: parent.horizontalCenter

                Rectangle {
                    anchors.fill: parent
                    radius: 9
                    color: actionMouse.containsMouse
                           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0.90, 0.90, 0.92, 1.0))
                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.94, 0.94, 0.95, 1.0))
                }

                Text {
                    anchors.centerIn: parent
                    text: modelData.text || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: modelData.destructive ? Font.DemiBold : Font.Medium
                    color: modelData.destructive ? Theme.redAccent : Theme.textPrimary
                }

                MouseArea {
                    id: actionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.close()
                        if (modelData.value !== "cancel") root.actionTriggered(modelData.value)
                    }
                }
            }
        }
    }
}
