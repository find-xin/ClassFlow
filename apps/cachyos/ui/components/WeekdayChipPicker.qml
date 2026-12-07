import QtQuick
import ClassFlow

/// 7-day Monday..Sunday chip selector shared by event and task recurrence editors.
Row {
    id: root

    property var selectedDays: []
    signal daysToggled(var nextDays)

    spacing: 6

    Repeater {
        model: ["一", "二", "三", "四", "五", "六", "日"]

        delegate: Item {
            required property string modelData
            required property int index
            readonly property int day: index + 1
            readonly property bool selected: (root.selectedDays || []).indexOf(day) >= 0

            width: (root.width - 6 * 6) / 7
            height: 30

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: parent.selected
                       ? Qt.rgba(0.23, 0.51, 0.96, 0.18)
                       : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.045))
            }

            Text {
                anchors.centerIn: parent
                text: modelData
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: parent.selected ? Theme.accent : Theme.textPrimary
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var list = (root.selectedDays || []).slice()
                    var pos = list.indexOf(parent.day)
                    if (pos >= 0) list.splice(pos, 1)
                    else list.push(parent.day)
                    list.sort(function(a, b) { return a - b })
                    root.daysToggled(list)
                }
            }
        }
    }
}
