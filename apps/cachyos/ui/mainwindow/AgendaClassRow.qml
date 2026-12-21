import QtQuick
import ClassFlow

/// Mirrors macOS agenda class row. Selection and popover navigation are page
/// concerns; the row owns its two-line time/title/tags layout and hover styling.
Rectangle {
    id: root

    required property var modelData
    property bool selected: false

    signal rowClicked(real sceneX, real sceneY, real sceneWidth, real sceneHeight)


    width: parent.width
    height: 62
    radius: 12
    color: rootMouse.containsMouse
           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.84))
           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.56))
    border.width: root.selected ? 1.5 : 0.6
    border.color: root.selected
                  ? Theme.accent
                  : (rootMouse.containsMouse
                     ? Theme.alpha(Theme.textPrimary, 0.10)
                     : Theme.alpha(Theme.textPrimary, 0.06))
    Behavior on color { ColorAnimation { duration: 90 } }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        Column {
            width: 48
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                anchors.right: parent.right
                text: modelData.isAllDay ? "全天" : (modelData.startTime || "--:--")
                font.family: Theme.monoFamily
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Theme.textPrimary
            }
            Text {
                anchors.right: parent.right
                visible: !modelData.isAllDay
                text: modelData.endTime || ""
                font.family: Theme.monoFamily
                font.pixelSize: 10
                font.weight: Font.Medium
                color: Theme.textSecondary
            }
        }

        Rectangle {
            width: 4
            height: 42
            radius: 2
            color: modelData.color || Theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            width: parent.width - 48 - 4 - 11 - 4 * 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Row {
                spacing: 6

                Text {
                    text: modelData.title || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Rectangle {
                    visible: modelData.sourceType === "calendarEvent"
                    width: eventTag2.implicitWidth + 10
                    height: 16
                    radius: 8
                    color: Theme.alpha(Theme.greenAccent, 0.12)
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        id: eventTag2
                        anchors.centerIn: parent
                        text: "日程"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Theme.greenAccent
                    }
                }

                Rectangle {
                    visible: modelData.isCurrentWeek === false
                    width: 34
                    height: 16
                    radius: 8
                    color: Qt.rgba(0, 0, 0, 0.06)
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        anchors.centerIn: parent
                        text: "非本周"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: Theme.textSecondary
                    }
                }
            }

            Row {
                spacing: 8

                Text {
                    visible: !!(modelData.location || "").length
                    text: "@" + (modelData.location || "")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                Text {
                    visible: !!(modelData.teacher || "").length
                    text: modelData.teacher || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                    opacity: 0.85
                }
                Text {
                    visible: modelData.showsSections === true
                    text: "第" + modelData.startSection + "-" + modelData.endSection + "节"
                    font.family: Theme.monoFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                    opacity: 0.7
                }
            }
        }

        AppIcon {
            name: "chevron-right"
            iconSize: 11
            color: Theme.textSecondary
            iconOpacity: 0.45
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: rootMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            var p = root.mapToItem(null, 0, 0)
            root.rowClicked(p.x, p.y, root.width, root.height)
        }
    }
}
