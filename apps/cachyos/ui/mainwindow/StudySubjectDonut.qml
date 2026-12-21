import QtQuick
import QtQuick.Shapes
import ClassFlow

/// Mirrors macOS `SubjectDonutChartCard`: a stroked QML donut ring with the
/// same macOS palette and a compact top-five legend. Replaces the old Canvas
/// chart so the ring renders reliably in a lazily loaded view.
Rectangle {
    id: root

    property var points: []
    property int totalMinutes: 0
    property string range: "7days"

    signal rangeSelected(string range)

    readonly property var chartPalette: [
        Theme.darkMode ? "#0A84FF" : "#007AFF",
        "#5B7FB5",
        "#56A3A6",
        Theme.darkMode ? "#E8A87C" : "#C47A45",
        "#9B59B6",
        "#3498DB"
    ]

    readonly property var slices: {
        var out = []
        var cursor = -90
        for (var i = 0; i < points.length; ++i) {
            var sweep = Math.max(0, Math.min(1, points[i].ratio || 0)) * 360
            out.push({
                start: cursor,
                sweep: sweep,
                color: chartPalette[i % chartPalette.length]
            })
            cursor += sweep
        }
        return out
    }

    readonly property int overflowCount: Math.max(0, points.length - 5)
    readonly property real overflowRatio: {
        var sum = 0
        for (var i = 5; i < points.length; ++i) sum += points[i].ratio || 0
        return sum
    }
    readonly property int overflowMinutes: {
        var sum = 0
        for (var i = 5; i < points.length; ++i) sum += points[i].minutes || 0
        return sum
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
                text: "学科投入环形分布"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                color: Theme.textPrimary
            }

            SegmentedControl {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                options: ["近7天", "近30天", "按年查看", "全部"]
                currentIndex: root.range === "30days" ? 1
                              : (root.range === "year" ? 2 : (root.range === "all" ? 3 : 0))
                segmentWidth: 46
                segmentHeight: 22
                fontSize: 11
                onActivated: function(index) {
                    root.rangeSelected(index === 1 ? "30days"
                                      : (index === 2 ? "year" : (index === 3 ? "all" : "7days")))
                }
            }
        }

        Item {
            width: parent.width
            height: 190

            Row {
                visible: root.points.length > 0
                width: parent.width
                height: 178
                spacing: 14

                Item {
                    width: 154
                    height: 154
                    anchors.verticalCenter: parent.verticalCenter

                    Item {
                        id: donut
                        width: 150
                        height: 150
                        anchors.centerIn: parent

                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer

                            ShapePath {
                                strokeColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10)
                                                            : Qt.rgba(0.12, 0.13, 0.16, 0.08)
                                strokeWidth: 22
                                fillColor: "transparent"

                                PathAngleArc {
                                    centerX: 75
                                    centerY: 75
                                    radiusX: 55
                                    radiusY: 55
                                    startAngle: 0
                                    sweepAngle: 360
                                }
                            }
                        }

                        Repeater {
                            model: root.slices

                            delegate: Shape {
                                required property var modelData
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer

                                ShapePath {
                                    strokeColor: modelData.color
                                    strokeWidth: 22
                                    fillColor: "transparent"
                                    capStyle: ShapePath.FlatCap

                                    PathAngleArc {
                                        centerX: 75
                                        centerY: 75
                                        radiusX: 55
                                        radiusY: 55
                                        startAngle: modelData.start
                                        sweepAngle: modelData.sweep
                                    }
                                }
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: donut
                        spacing: 1

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "总投入"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            color: Theme.textSecondary
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: (root.totalMinutes / 60.0).toFixed(1)
                            font.family: Theme.monoFamily
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "小时"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            color: Theme.textSecondary
                        }
                    }
                }

                Column {
                    width: parent.width - 168
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Repeater {
                        model: root.points.slice(0, 5)

                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: parent.width
                            height: 24

                            Rectangle {
                                id: legendDot
                                width: 8
                                height: 8
                                radius: 4
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.chartPalette[index % root.chartPalette.length]
                            }

                            Text {
                                id: legendPercent
                                anchors.right: legendMinutes.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round((modelData.ratio || 0) * 100) + "%"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                            }

                            Text {
                                id: legendMinutes
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: (modelData.minutes || 0) + "m"
                                font.family: Theme.monoFamily
                                font.pixelSize: 9
                                color: Theme.textSecondary
                                opacity: 0.8
                            }

                            Text {
                                anchors.left: legendDot.right
                                anchors.leftMargin: 7
                                anchors.right: legendPercent.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.subject || "未关联课程"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Item {
                        visible: root.overflowCount > 0
                        width: parent.width
                        height: 24

                        Rectangle {
                            id: overflowDot
                            width: 8
                            height: 8
                            radius: 4
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.rgba(0.5, 0.5, 0.5, 0.45)
                        }

                        Text {
                            id: overflowPercent
                            anchors.right: overflowMinutes.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(root.overflowRatio * 100) + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Theme.textSecondary
                        }

                        Text {
                            id: overflowMinutes
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.overflowMinutes + "m"
                            font.family: Theme.monoFamily
                            font.pixelSize: 9
                            color: Theme.textSecondary
                            opacity: 0.8
                        }

                        Text {
                            anchors.left: overflowDot.right
                            anchors.leftMargin: 7
                            anchors.right: overflowPercent.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+ 其余 " + root.overflowCount + " 项"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            Column {
                visible: root.points.length === 0
                anchors.centerIn: parent
                spacing: 6

                AppIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "pie-chart"
                    iconSize: 34
                    color: Theme.textSecondary
                    iconOpacity: 0.35
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "暂无学科专注数据"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.textSecondary
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "在待办中关联课表课程即可生成环形投入图"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.textSecondary
                    opacity: 0.8
                }
            }
        }
    }
}
