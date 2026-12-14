import QtQuick
import ClassFlow

/// 7-day Monday..Sunday chip selector shared by event and task recurrence editors.
Row {
    id: root

    property var selectedDays: []
    signal daysToggled(var nextDays)

    spacing: 4

    Repeater {
        model: ["日", "一", "二", "三", "四", "五", "六"]

        delegate: Item {
            required property string modelData
            required property int index
            readonly property int day: index === 0 ? 7 : index
            readonly property bool selected: (root.selectedDays || []).indexOf(day) >= 0

            width: (root.width - 6 * 4) / 7
            height: 28

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: parent.selected
                       ? Theme.accent
                       : Theme.alpha(Theme.textPrimary, Theme.darkMode ? 0.10 : 0.06)
            }

            Text {
                anchors.centerIn: parent
                text: modelData
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: parent.selected ? Font.Bold : Font.Normal
                color: parent.selected ? "#FFFFFF" : Theme.textPrimary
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
