import QtQuick
import QtQuick.Controls
import ClassFlow

/// Rounded search field used by the unified entity manager.
Item {
    id: root

    property string text: ""
    property string placeholderText: "搜索..."
    property int fontSize: 13

    signal accepted()
    signal textEdited(string value)

    implicitHeight: 34

    Rectangle {
        anchors.fill: parent
        radius: 9
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.04)
        border.width: input.activeFocus ? 1 : 0
        border.color: Theme.accent
    }

    AppIcon {
        id: searchIcon
        anchors.left: parent.left
        anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        name: "search"
        iconSize: 14
        color: Theme.textSecondary
        iconOpacity: 0.8
    }

    TextInput {
        id: input
        anchors.left: searchIcon.right
        anchors.leftMargin: 8
        anchors.right: clearButton.visible ? clearButton.left : parent.right
        anchors.rightMargin: clearButton.visible ? 8 : 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        font.family: Theme.fontFamily
        font.pixelSize: root.fontSize
        color: Theme.textPrimary
        selectionColor: Theme.accent
        selectedTextColor: "#FFFFFF"
        clip: true
        onTextChanged: root.textEdited(text)
        onAccepted: root.accepted()

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0
            text: root.placeholderText
            font: input.font
            color: Theme.textSecondary
            opacity: 0.72
        }
    }

    Item {
        id: clearButton
        visible: input.text.length > 0
        width: 24
        height: 24
        anchors.right: parent.right
        anchors.rightMargin: 5
        anchors.verticalCenter: parent.verticalCenter

        AppIcon {
            anchors.centerIn: parent
            name: "x"
            iconSize: 11
            color: Theme.textSecondary
            iconOpacity: 0.7
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                input.text = ""
                input.forceActiveFocus()
            }
        }
    }
}
