import QtQuick
import ClassFlow

/// macOS-style segmented control. Accepts an array of strings or {label,id} objects.
Item {
    id: root

    property var options: []
    property int currentIndex: 0
    property int segmentWidth: 0
    property int segmentHeight: 28
    property int fontSize: 12

    signal activated(int index)

    readonly property int count: options ? options.length : 0

    function optionLabel(index) {
        if (!options || index < 0 || index >= options.length) return ""
        var item = options[index]
        if (typeof item === "object" && item !== null) return item.label !== undefined ? item.label : item.title
        return String(item)
    }

    function optionId(index) {
        if (!options || index < 0 || index >= options.length) return ""
        var item = options[index]
        if (typeof item === "object" && item !== null) return item.id !== undefined ? item.id : optionLabel(index)
        return String(item)
    }

    implicitWidth: segments.implicitWidth + 4
    implicitHeight: segmentHeight + 4

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.065)
    }

    Row {
        id: segments
        anchors.centerIn: parent
        spacing: 0

        Repeater {
            model: root.options

            delegate: Item {
                id: segment
                required property int index
                required property var modelData

                readonly property bool selected: root.currentIndex === index
                readonly property var labelMetrics: TextMetrics {
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSize
                    font.weight: Font.DemiBold
                    text: root.optionLabel(segment.index)
                }

                width: root.segmentWidth > 0
                       ? root.segmentWidth
                       : Math.max(38, Math.ceil(labelMetrics.advanceWidth) + 24)
                height: root.segmentHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: 6
                    visible: segment.selected
                    color: {
                        if (Theme.darkMode) return Qt.rgba(1, 1, 1, 0.20)
                        return "#FFFFFF"
                    }
                    border.width: Theme.darkMode ? 0 : 0.5
                    border.color: Theme.darkMode ? "transparent" : Qt.rgba(0, 0, 0, 0.08)

                    Behavior on opacity { NumberAnimation { duration: 100 } }
                }

                Rectangle {
                    visible: segment.selected && !Theme.darkMode
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: 6
                    color: "transparent"
                    border.color: Qt.rgba(0, 0, 0, 0.06)
                    border.width: 1
                }

                Text {
                    anchors.centerIn: parent
                    text: root.optionLabel(segment.index)
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSize
                    font.weight: segment.selected ? Font.DemiBold : Font.Medium
                    color: segment.selected
                           ? Theme.textPrimary
                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.72) : Qt.rgba(0, 0, 0, 0.72))
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.currentIndex !== segment.index) {
                            root.currentIndex = segment.index
                            root.activated(segment.index)
                        }
                    }
                }
            }
        }
    }
}
