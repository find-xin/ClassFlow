import QtQuick
import QtQuick.Layouts
import ClassFlow

/// macOS Form-style row: label on the left, control on the right, separator below.
Item {
    id: root

    property string label: ""
    property string hint: ""
    property int labelWidth: 78
    property int rowHeight: hint.length > 0 ? 56 : 46
    property bool showSeparator: true
    property int leftMargin: 0
    property int rightMargin: 0
    property int controlWidth: -1

    default property alias content: controlHost.data

    implicitHeight: rowHeight

    Text {
        id: titleLabel
        anchors.left: parent.left
        anchors.leftMargin: root.leftMargin
        anchors.verticalCenter: parent.verticalCenter
        width: root.labelWidth
        text: root.label
        font.family: Theme.fontFamily
        font.pixelSize: 14
        font.weight: Font.Medium
        color: Theme.textPrimary
        elide: Text.ElideRight
    }

    Text {
        visible: root.hint.length > 0
        anchors.left: titleLabel.left
        anchors.top: titleLabel.bottom
        anchors.topMargin: 1
        text: root.hint
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.textSecondary
    }

    Item {
        id: controlHost
        x: root.controlWidth > 0
           ? parent.width - root.controlWidth - root.rightMargin
           : root.leftMargin + root.labelWidth + 8
        width: root.controlWidth > 0
               ? root.controlWidth
               : parent.width - root.leftMargin - root.labelWidth - 8 - root.rightMargin
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: childrenRect.height
    }

    Rectangle {
        visible: root.showSeparator
        anchors.left: parent.left
        anchors.leftMargin: root.leftMargin
        anchors.right: parent.right
        anchors.rightMargin: root.rightMargin
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.20) : "#D9D9DF"
    }
}
