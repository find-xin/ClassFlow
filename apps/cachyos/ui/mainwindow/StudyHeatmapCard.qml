import QtQuick
import ClassFlow

/// 26-week focus heatmap card. Mirrors macOS FocusHeatmapCard; selection is
/// reported upward so the statistics view keeps ownership of the chosen date.
Rectangle {
    id: root

    property var weeks: []
    property string selectedDate: ""

    signal dateSelected(string date)

    height: 242
    radius: 16
    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
    border.width: 0.6
    border.color: Theme.alpha(Theme.textPrimary, 0.09)

    readonly property int cellWidth: 15
    readonly property int cellHeight: 14
    readonly property int cellSpacing: 5

    function selectedDay() {
        for (var w = 0; w < weeks.length; ++w) {
            var days = weeks[w].days || []
            for (var d = 0; d < days.length; ++d) {
                if (days[d].dateKey === selectedDate) return days[d]
            }
        }
        return null
    }

    function heatmapColor(level) {
        // Mirrors macOS FocusHeatmapCard: accent-blue intensity ramp.
        switch (level) {
        case 1: return Theme.alpha(Theme.accent, 0.32)
        case 2: return Theme.alpha(Theme.accent, 0.58)
        case 3: return Theme.alpha(Theme.accent, 0.82)
        case 4: return Theme.accent
        default: return Theme.alpha(Theme.textPrimary, 0.05)
        }
    }

    Column {
        x: 18
        y: 14
        width: parent.width - 36
        spacing: 10

        Item {
            width: parent.width
            height: 22

            Row {
                spacing: 7
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                AppIcon { name: "flame"; iconSize: 16; color: Theme.accent }
                Text {
                    text: "专注热力图谱"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    text: "少"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.textSecondary
                }
                Repeater {
                    model: 5
                    delegate: Rectangle {
                        required property int index
                        width: 10
                        height: 10
                        radius: 2
                        color: root.heatmapColor(index)
                    }
                }
                Text {
                    text: "多"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.textSecondary
                }
            }
        }

        Row {
            spacing: 8

            Column {
                spacing: root.cellSpacing
                Repeater {
                    model: ["一", "二", "三", "四", "五", "六", "日"]
                    delegate: Text {
                        required property var modelData
                        width: 14
                        height: root.cellHeight
                        text: modelData
                        verticalAlignment: Text.AlignVCenter
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        color: Theme.textSecondary
                        opacity: 0.7
                    }
                }
            }

            Row {
                spacing: root.cellSpacing

                Repeater {
                    model: root.weeks

                    delegate: Column {
                        required property var modelData
                        spacing: root.cellSpacing

                        Repeater {
                            model: modelData.days

                            delegate: Rectangle {
                                required property var modelData
                                width: root.cellWidth
                                height: root.cellHeight
                                radius: 3.5
                                color: root.heatmapColor(modelData.isFuture ? 0 : (modelData.level || 0))
                                opacity: modelData.isFuture ? 0 : 1
                                border.width: (!modelData.isFuture && root.selectedDate === modelData.dateKey) ? 1.5 : 0
                                border.color: Theme.accent

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !modelData.isFuture
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.dateSelected(modelData.dateKey || "")
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 28
            radius: 8
            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.035)

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    var d = root.selectedDay()
                    if (!d) return "点击任意方格查看当日专注详情"
                    return (d.dateKey || "") + "  ·  专注 " + (d.minutes || 0) + " 分钟 ("
                           + (d.count || 0) + " 次番茄专注)"
                }
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.textSecondary
            }
        }
    }
}
