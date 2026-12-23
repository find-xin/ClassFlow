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

    width: 360
    padding: 0
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    function openConfirm(title, message, actionList) {
        titleText = title
        messageText = message
        actions = actionList || []
        open()
    }

    background: SheetBackground { sheetColor: Theme.windowBg }

    contentItem: Column {
        width: root.availableWidth
        spacing: 0

        SheetHeader {
            width: parent.width
            title: root.titleText
        }

        Item {
            width: parent.width
            height: messageLabel.implicitHeight + 28

            Text {
                id: messageLabel
                x: 20
                y: 14
                width: parent.width - 40
                text: root.messageText
                font.family: Theme.fontFamily
                font.pixelSize: 13
                color: Theme.textSecondary
                wrapMode: Text.Wrap
                lineHeight: 1.25
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.separator
        }

        Column {
            width: parent.width
            spacing: 8
            topPadding: 12
            bottomPadding: 14

            Repeater {
                model: root.actions

                delegate: PillButton {
                    required property var modelData

                    width: parent.width - 40
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.text || ""
                    variant: modelData.value === "cancel"
                             ? "material"
                             : (modelData.destructive ? "danger" : "primary")
                    fontSize: 13
                    horizontalPadding: 14
                    verticalPadding: 7
                    onClicked: {
                        root.close()
                        if (modelData.value !== "cancel") root.actionTriggered(modelData.value)
                    }
                }
            }
        }
    }
}
