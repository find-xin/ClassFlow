import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Mirrors macOS `TodayAgendaHeroCard`: next-class banner with color-derived
/// foreground computation and an explicit "inspect" signal.
Item {
    id: root

    property var item: null

    signal inspectRequested(var item)
    signal addEventRequested()

    readonly property color heroColor: item ? (item.color || "#B1A695") : "#B1A695"
    readonly property bool heroIsLight: Theme.isLightColor(heroColor)
    readonly property color heroFg: heroIsLight ? Theme.deepShadeColor(heroColor) : "#FFFFFF"
    readonly property color heroSubFg: Theme.alpha(heroFg, 0.86)

    width: parent.width
    height: 116

    Rectangle {
        visible: root.item !== null
        anchors.fill: parent
        anchors.topMargin: 3
        radius: 18
        color: Qt.rgba(0, 0, 0, 0.16)
        opacity: 0.5
    }

    Rectangle {
        visible: root.item !== null
        anchors.fill: parent
        radius: 18
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.heroColor }
            GradientStop { position: 1.0; color: Theme.alpha(root.heroColor, 0.85) }
        }
    }

    Column {
        visible: root.item !== null
        anchors.fill: parent
        anchors.margins: 18
        spacing: 10

        Item {
            width: parent.width
            height: 18

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: root.heroFg
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "今日即将开始 / 正在进行"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: root.heroFg
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.item !== null && !!(root.item.startTime || "").length
                text: (root.item && root.item.sourceType === "calendarEvent"
                       ? "开始时间: " : "开课时间: ")
                      + (root.item ? (root.item.startTime || "") : "")
                font.family: Theme.monoFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: root.heroSubFg
            }
        }

        Item {
            width: parent.width
            height: heroContentCol.implicitHeight

            Column {
                id: heroContentCol
                anchors.left: parent.left
                anchors.right: heroDetailBtn.left
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Text {
                    text: root.item ? (root.item.title || "") : ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    color: root.heroFg
                    elide: Text.ElideRight
                    width: parent.width
                }

                Row {
                    spacing: 14

                    Row {
                        spacing: 4
                        visible: root.item !== null && !!(root.item.location || "").length
                        AppIcon {
                            name: "map-pin"
                            iconSize: 13
                            color: root.heroFg
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.item ? (root.item.location || "") : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: root.heroFg
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        spacing: 4
                        visible: root.item !== null && !!(root.item.teacher || "").length
                        AppIcon {
                            name: "user-round"
                            iconSize: 13
                            color: root.heroSubFg
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.item ? (root.item.teacher || "") : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: root.heroSubFg
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Text {
                        visible: root.item && root.item.showsSections === true
                        text: root.item
                              ? ("第" + root.item.startSection + "-" + root.item.endSection + "节")
                              : ""
                        font.family: Theme.monoFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.heroFg
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            PillButton {
                id: heroDetailBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "查看详情"
                iconName: "info"
                iconSize: 13
                variant: "material"
                fontSize: 13
                horizontalPadding: 16
                verticalPadding: 8
                colorOverride: root.heroIsLight
                               ? Theme.deepShadeColor(root.heroColor)
                               : (Theme.darkMode ? "#FFFFFF" : Theme.textPrimary)
                onClicked: {
                    if (root.item) root.inspectRequested(root.item)
                }
            }
        }
    }

    // Empty hero
    Rectangle {
        visible: root.item === null
        anchors.fill: parent
        radius: 16
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
        border.width: 0.6
        border.color: Theme.alpha(Theme.textPrimary, 0.09)

        Item {
            anchors.fill: parent
            anchors.margins: 18

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                Rectangle {
                    width: 48
                    height: 48
                    radius: 24
                    color: Qt.rgba(0.34, 0.64, 0.65, 0.15)
                    anchors.verticalCenter: parent.verticalCenter

                    AppIcon {
                        anchors.centerIn: parent
                        name: "sparkles"
                        iconSize: 22
                        color: Theme.tealAccent
                    }
                }

                Text {
                    text: "今日暂无未结课表日程"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            PillButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "添加今日安排"
                iconName: "plus"
                iconSize: 11
                variant: "material"
                fontSize: 13
                horizontalPadding: 14
                verticalPadding: 7
                onClicked: root.addEventRequested()
            }
        }
    }
}
