import QtQuick
import ClassFlow

/// Reusable 5-column week matrix with quick presets (全选/单周/双周/前八周/后八周/清空).
Column {
    id: root

    property var selectedWeeks: []
    property int totalWeeks: appState.totalWeeks
    property int rangeStart: 1
    property int rangeEnd: totalWeeks
    property color accentColor: Theme.accent
    property int cellHeight: 28
    property int pillFontSize: 10
    property int pillHorizontalPadding: 9
    property int pillVerticalPadding: 3
    property bool showRangeSummary: false

    signal presetSelected(string preset, var nextWeeks)
    signal weekToggled(int week, var nextWeeks)

    function computePreset(preset) {
        var total = Math.max(1, totalWeeks)
        var lo = Math.max(1, rangeStart)
        var hi = Math.max(lo, Math.min(total, rangeEnd))
        var weeks = []
        if (preset === "all") {
            for (var i = 1; i <= total; ++i) weeks.push(i)
        } else if (preset === "odd") {
            for (var o = lo; o <= hi; ++o) if (o % 2 === 1) weeks.push(o)
        } else if (preset === "even") {
            for (var e = lo; e <= hi; ++e) if (e % 2 === 0) weeks.push(e)
        } else if (preset === "first8") {
            for (var f = 1; f <= Math.min(8, total); ++f) weeks.push(f)
        } else if (preset === "last8") {
            for (var l = Math.max(1, total - 7); l <= total; ++l) weeks.push(l)
        }
        return weeks
    }

    function formattedSummary() {
        var weeks = (selectedWeeks || []).slice().sort(function(a, b) { return a - b })
        if (weeks.length === 0) return "未选择"
        var parts = []
        var start = weeks[0]
        var prev = weeks[0]
        for (var i = 1; i < weeks.length; ++i) {
            if (weeks[i] === prev + 1) {
                prev = weeks[i]
            } else {
                parts.push(start === prev ? String(start) : (start + "-" + prev))
                start = weeks[i]
                prev = weeks[i]
            }
        }
        parts.push(start === prev ? String(start) : (start + "-" + prev))
        return parts.join(",") + " 周"
    }

    spacing: 8

    Row {
        spacing: 6
        Repeater {
            model: [
                { id: "all", label: "全选" },
                { id: "odd", label: "单周" },
                { id: "even", label: "双周" },
                { id: "first8", label: "前八周" },
                { id: "last8", label: "后八周" },
                { id: "empty", label: "清空" }
            ]
            delegate: PillButton {
                required property var modelData
                text: modelData.label
                variant: "material"
                fontSize: root.pillFontSize
                horizontalPadding: root.pillHorizontalPadding
                verticalPadding: root.pillVerticalPadding
                onClicked: root.presetSelected(modelData.id, root.computePreset(modelData.id))
            }
        }
    }

    Grid {
        width: parent.width
        columns: 5
        columnSpacing: 6
        rowSpacing: root.cellHeight >= 30 ? 6 : 5

        Repeater {
            model: Math.max(1, root.totalWeeks)

            delegate: Item {
                required property int index
                readonly property int week: index + 1
                readonly property bool selected: (root.selectedWeeks || []).indexOf(week) >= 0

                width: (root.width - 4 * 6) / 5
                height: root.cellHeight

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: parent.selected
                           ? root.accentColor
                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.045))
                }

                Text {
                    anchors.centerIn: parent
                    text: parent.week
                    font.family: Theme.monoFamily
                    font.pixelSize: 11
                    font.weight: parent.selected ? Font.Bold : Font.Medium
                    color: parent.selected ? "#FFFFFF" : Theme.textPrimary
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var weeks = (root.selectedWeeks || []).slice()
                        var pos = weeks.indexOf(parent.week)
                        if (pos >= 0) weeks.splice(pos, 1)
                        else weeks.push(parent.week)
                        weeks.sort(function(a, b) { return a - b })
                        root.weekToggled(parent.week, weeks)
                    }
                }
            }
        }
    }

    Item {
        width: parent.width
        height: summaryRow.implicitHeight
        visible: root.showRangeSummary

        Row {
            id: summaryRow
            width: parent.width
            Text {
                text: "已选: " + root.formattedSummary()
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.textSecondary
            }
            Item { width: Math.max(0, parent.width - 280); height: 1 }
            Text {
                text: "共 " + (root.selectedWeeks || []).length + " 周"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: root.accentColor
            }
        }
    }

    Text {
        visible: !root.showRangeSummary
        text: "已选 " + (root.selectedWeeks || []).length + " 周"
        font.family: Theme.fontFamily
        font.pixelSize: 10
        color: Theme.textSecondary
    }
}
