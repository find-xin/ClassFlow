import QtQuick
import QtQuick.Shapes
import ClassFlow

/// Mirrors macOS `FocusTrendChartCard`: accent-blue duration bars with an
/// amber frequency polyline. Pure QML items avoid the old Canvas FBO and keep
/// the chart drawing deterministic inside the lazily loaded statistics view.
Rectangle {
    id: root

    property var points: []
    property string mode: "7days"

    signal modeSelected(string mode)

    readonly property bool hasData: {
        for (var i = 0; i < points.length; ++i) {
            if ((points[i].minutes || 0) > 0) return true
        }
        return false
    }

    implicitWidth: 320
    implicitHeight: 260
    height: 260
    radius: 16
    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
    border.width: 0.6
    border.color: Theme.alpha(Theme.textPrimary, 0.09)

    Column {
        x: 18
        y: 14
        width: parent.width - 36
        spacing: 10

        Item {
            width: parent.width
            height: 26

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "专注趋势洞察"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                color: Theme.textPrimary
            }

            SegmentedControl {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                options: ["近7天", "按周趋势", "按月趋势"]
                currentIndex: root.mode === "week" ? 1 : (root.mode === "month" ? 2 : 0)
                segmentWidth: 64
                segmentHeight: 22
                fontSize: 11
                onActivated: function(index) {
                    root.modeSelected(index === 1 ? "week" : (index === 2 ? "month" : "7days"))
                }
            }
        }

        Item {
            id: plot
            width: parent.width
            height: 150

            readonly property real padLeft: 8
            readonly property real padBottom: 22
            readonly property real padTop: 14
            readonly property real chartH: height - padBottom - padTop
            readonly property int count: Math.max(1, root.points.length)
            readonly property real step: (width - padLeft * 2) / count
            readonly property real maxMinutes: {
                var maxValue = 60
                for (var i = 0; i < root.points.length; ++i)
                    maxValue = Math.max(maxValue, root.points[i].minutes || 0)
                return maxValue
            }
            readonly property real maxCount: {
                var maxValue = 4
                for (var i = 0; i < root.points.length; ++i)
                    maxValue = Math.max(maxValue, root.points[i].count || 0)
                return maxValue
            }

            Repeater {
                model: root.points

                delegate: Rectangle {
                    id: bar
                    required property var modelData
                    required property int index

                    readonly property real value: modelData.minutes || 0
                    x: plot.padLeft + plot.step * (index + 0.5) - width / 2
                    width: Math.min(18, plot.step * 0.45)
                    height: Math.max(3, value / plot.maxMinutes * plot.chartH)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: plot.padBottom
                    radius: 5
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: modelData.isCurrent ? Theme.accent : "#5B7FB5"
                        }
                        GradientStop {
                            position: 1.0
                            color: modelData.isCurrent ? Theme.alpha(Theme.accent, 0.75) : "#7A9FD3"
                        }
                    }

                    Text {
                        visible: bar.value > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -14
                        width: 34
                        horizontalAlignment: Text.AlignHCenter
                        text: Math.round(bar.value) + "m"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        color: bar.modelData.isCurrent ? Theme.accent : Theme.textSecondary
                    }
                }
            }

            Shape {
                anchors.fill: parent
                visible: root.points.length > 1
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: Theme.darkMode ? "#E8A87C" : "#C47A45"
                    strokeWidth: 2.2
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    strokeStyle: ShapePath.CustomDashLine
                    dashPattern: [4, 3]
                    fillColor: "transparent"

                    PathPolyline {
                        path: {
                            var out = []
                            for (var i = 0; i < root.points.length; ++i) {
                                var x = plot.padLeft + plot.step * (i + 0.5)
                                var y = plot.height - plot.padBottom
                                        - ((root.points[i].count || 0) / plot.maxCount) * plot.chartH
                                out.push(Qt.point(x, y))
                            }
                            return out
                        }
                    }
                }
            }

            Repeater {
                model: root.points.length > 1 ? root.points : 0

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: 5
                    height: 5
                    radius: 2.5
                    color: Theme.darkMode ? "#E8A87C" : "#C47A45"
                    x: plot.padLeft + plot.step * (index + 0.5) - width / 2
                    y: plot.padTop + plot.chartH * (1 - (modelData.count || 0) / plot.maxCount) - height / 2
                }
            }
        }

        Row {
            x: plot.padLeft
            width: plot.width - plot.padLeft * 2
            spacing: 0

            Repeater {
                model: root.points

                delegate: Text {
                    required property var modelData
                    width: plot.step
                    text: modelData.label || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: modelData.isCurrent ? Theme.accent : Theme.textSecondary
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: !root.hasData
            text: "暂无专注趋势数据"
            font.family: Theme.fontFamily
            font.pixelSize: 12
            color: Theme.textSecondary
            opacity: 0.7
        }

        Row {
            spacing: 14
            Rectangle {
                width: 8
                height: 8
                radius: 2
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#5B7FB5" }
                    GradientStop { position: 1.0; color: "#7A9FD3" }
                }
            }
            Text {
                text: "专注时长 (柱状)"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.textSecondary
            }
            Rectangle {
                width: 8
                height: 8
                radius: 4
                color: "transparent"
                border.width: 2
                border.color: Theme.darkMode ? "#E8A87C" : "#C47A45"
            }
            Text {
                text: "专注频次 (趋势折线)"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.textSecondary
            }
        }
    }
}
