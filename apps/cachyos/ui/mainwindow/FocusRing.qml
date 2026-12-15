import QtQuick
import QtQuick.Shapes
import ClassFlow

/// macOS-style focus timer ring. Pure vector Shape with a bound progress value;
/// display text and phase are provided by the page so this component stays
/// presentational.
Item {
    id: root

    property real progress: 0
    property string displayTime: "00:00"
    property string phaseText: ""

    readonly property color accentColor: Theme.accent
    readonly property color trackColor: Theme.darkMode
                                          ? Qt.rgba(1, 1, 1, 0.08)
                                          : Qt.rgba(0, 0, 0, 0.06)

    width: parent ? parent.width : 0
    height: 244

    Shape {
        id: ringCanvas
        width: 220
        height: 220
        anchors.centerIn: parent
        preferredRendererType: Shape.CurveRenderer

        property real progress: root.progress
        readonly property color accentColor: Theme.accent
        readonly property color trackColor: Theme.darkMode
                                              ? Qt.rgba(1, 1, 1, 0.08)
                                              : Qt.rgba(0, 0, 0, 0.06)

        ShapePath {
            strokeWidth: 14
            strokeColor: ringCanvas.trackColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: 110
                centerY: 110
                radiusX: 103
                radiusY: 103
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: 14
            strokeColor: ringCanvas.progress > 0.001 ? ringCanvas.accentColor : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: 110
                centerY: 110
                radiusX: 103
                radiusY: 103
                startAngle: -90
                sweepAngle: Math.max(0, Math.min(1, ringCanvas.progress)) * 360
                Behavior on sweepAngle {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.displayTime
            font.family: Theme.monoFamily
            font.pixelSize: 46
            font.weight: Font.Bold
            color: Theme.textPrimary
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.phaseText
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            color: Theme.textSecondary
        }
    }
}
