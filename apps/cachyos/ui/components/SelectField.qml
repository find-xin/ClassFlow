import QtQuick
import QtQuick.Controls
import ClassFlow

/// Compact pop-up selector used in edit sheets.
Item {
    id: root

    property var options: []
    property int currentIndex: 0
    property int fieldHeight: 34
    property int fontSize: 14
    property string placeholder: ""

    signal activated(int index)

    implicitHeight: fieldHeight

    function currentLabel() {
        if (!options || options.length === 0) return placeholder
        if (currentIndex < 0 || currentIndex >= options.length) return placeholder
        var item = options[currentIndex]
        if (typeof item === "object" && item !== null) return item.label !== undefined ? item.label : String(item)
        return String(item)
    }

    function buildMenuItems() {
        var out = []
        for (var i = 0; i < root.options.length; ++i) {
            var item = root.options[i]
            out.push({
                id: String(i),
                label: (typeof item === "object" && item !== null)
                       ? (item.label !== undefined ? item.label : String(item))
                       : String(item)
            })
        }
        return out
    }

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: Theme.darkMode
               ? (fieldMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.07))
               : "#FFFFFF"
        border.width: fieldMouse.containsMouse ? 1 : 0.75
        border.color: fieldMouse.containsMouse
                      ? Theme.accent
                      : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.72, 0.72, 0.76, 0.55))
        Behavior on border.color { ColorAnimation { duration: 90 } }
    }

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.right: chevronCircle.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.currentLabel()
        font.family: Theme.fontFamily
        font.pixelSize: root.fontSize
        color: Theme.textPrimary
        elide: Text.ElideRight
    }

    Rectangle {
        id: chevronCircle
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
        radius: 9
        color: Theme.accent

        AppIcon {
            id: chevron
            anchors.centerIn: parent
            name: "chevron-down"
            iconSize: 9
            color: "#FFFFFF"
        }
    }

    MouseArea {
        id: fieldMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (menu.visible) {
                menu.close()
            } else {
                menu.items = root.buildMenuItems()
                menu.open()
            }
        }
    }

    MenuPopup {
        id: menu
        x: 0
        y: root.height + 2
        menuWidth: Math.max(160, root.width)
        items: []
        onTriggered: function(actionId) {
            var index = parseInt(actionId, 10)
            if (!isNaN(index)) {
                root.currentIndex = index
                root.activated(index)
            }
        }
    }
}
