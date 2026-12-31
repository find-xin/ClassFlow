import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Small custom menu with SF-like rows and optional separators.
Popup {
    id: menu

    property var items: []
    property bool large: false
    property int menuWidth: 220
    property Item backdrop: null

    signal triggered(string actionId)

    width: menuWidth
    padding: 6
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: GlassPanel {
        panelRadius: 12
        shadowBlur: 18
        shadowOffsetY: 6
        backdrop: menu.backdrop
        liveBackdrop: false
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 100 } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }

    contentItem: Column {
        width: menu.availableWidth
        spacing: 1

        Repeater {
            model: menu.visible ? menu.items : []

            delegate: Item {
                id: row
                required property var modelData
                readonly property bool isSeparator: !!modelData.separator

                width: menu.width - 12
                height: isSeparator ? 9 : (menu.large ? 44 : 30)

                Rectangle {
                    visible: row.isSeparator
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 1
                    color: Theme.separator
                }

                Rectangle {
                    visible: !row.isSeparator
                    anchors.fill: parent
                    radius: 6
                    color: rowMouse.containsMouse ? Theme.hoverFill : "transparent"
                }

                Row {
                    visible: !row.isSeparator
                    anchors.left: parent.left
                    anchors.leftMargin: 9
                    anchors.right: parent.right
                    anchors.rightMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    AppIcon {
                        visible: !!row.modelData.icon
                        name: row.modelData.icon || ""
                        iconSize: menu.large ? 17 : 14
                        color: row.modelData.destructive ? Theme.redAccent : Theme.textPrimary
                        iconOpacity: 0.9
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        width: Math.max(0, parent.width - (row.modelData.icon ? ((menu.large ? 17 : 14) + 8) : 0))
                        text: row.modelData.label || ""
                        font.family: Theme.fontFamily
                        font.pixelSize: menu.large ? 17 : 13
                        color: row.modelData.destructive ? Theme.redAccent : Theme.textPrimary
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: !row.isSeparator
                    cursorShape: Qt.PointingHandCursor
                    enabled: !row.isSeparator
                    onClicked: {
                        menu.close()
                        menu.triggered(row.modelData.id || row.modelData.label || "")
                    }
                }
            }
        }
    }
}
