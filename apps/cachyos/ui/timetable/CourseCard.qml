import QtQuick
import ClassFlow

/// Pastel course/event card matching macOS CourseCardView.
Item {
    id: root

    property var item: ({})
    property real cardHeight: 64
    property var settings: appState.settingsMap

    readonly property color themeColor: item.color || "#5B7FB5"
    readonly property bool currentWeek: item.isCurrentWeek !== false
    readonly property bool cancelled: item.status === "cancelled"
    readonly property bool rescheduled: item.status === "rescheduled"
    readonly property bool isEvent: item.sourceType === "calendarEvent"
    readonly property real baseOpacity: currentWeek
                                         ? (settings.cardOpacity !== undefined ? settings.cardOpacity : 0.88)
                                         : ((settings.cardOpacity !== undefined ? settings.cardOpacity : 0.88)
                                            * (settings.nonCurrentWeekOpacityRatio !== undefined ? settings.nonCurrentWeekOpacityRatio : 0.5))
    readonly property color fgColor: Theme.cardTextColor(themeColor, currentWeek,
                                                         settings.cardTextColorMode || "auto",
                                                         !!settings.cardTextBlendCardColor)
    readonly property color secondaryColor: Theme.alpha(fgColor, fgColor.a * 0.82)
    readonly property real fontSize: settings.cardFontSize !== undefined ? settings.cardFontSize : 13
    readonly property bool centerText: !!settings.cardTextHorizontalCenter
    readonly property bool centerVertical: !!settings.cardTextVerticalCenter

    implicitHeight: cardHeight
    scale: mouse.pressed ? 0.98 : (mouse.containsMouse ? 1.015 : 1.0)
    transformOrigin: Item.Center

    signal clicked()

    Behavior on scale {
        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
    }

    // Soft two-tier vector drop shadow replaces per-card offscreen RectangularShadow shader passes.
    Rectangle {
        visible: currentWeek || mouse.containsMouse
        anchors.fill: card
        anchors.topMargin: mouse.containsMouse ? 2.5 : 1.5
        anchors.bottomMargin: mouse.containsMouse ? -2.5 : -1.5
        anchors.leftMargin: mouse.containsMouse ? -0.5 : 0
        anchors.rightMargin: mouse.containsMouse ? -0.5 : 0
        radius: card.radius + 1
        color: Qt.rgba(0, 0, 0, mouse.containsMouse ? 0.14 : 0.06)
        z: -1
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: settings.cardCornerRadius !== undefined ? settings.cardCornerRadius : 6
        color: Theme.alpha(themeColor, Theme.darkMode ? Math.min(baseOpacity, 0.82) : baseOpacity)
        border.width: settings.cardUseDottedBorder ? 1.2 : 0.5
        border.color: Theme.cardBorderColor(themeColor,
                                            settings.cardBorderColorMode || "none",
                                            settings.cardBorderUseCardColor !== false)
        clip: true
        opacity: cancelled ? 0.48 : 1.0

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.18)
                }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.0) }
            }
        }

        Column {
            id: contentColumn
            width: parent.width - 14
            x: 7
            y: root.centerVertical ? Math.max(6, (parent.height - implicitHeight) / 2) : 6
            spacing: 3

            Row {
                width: parent.width
                spacing: 4

                Text {
                    id: titleText
                    width: parent.width - (statusPill.visible ? statusPill.width + 4 : 0)
                    text: root.item.title || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSize
                    font.weight: Font.Bold
                    color: root.fgColor
                    wrapMode: Text.Wrap
                    maximumLineCount: root.cardHeight < 55 ? 1 : (root.cardHeight < 76 ? 2 : 3)
                    elide: Text.ElideRight
                    horizontalAlignment: root.centerText ? Text.AlignHCenter : Text.AlignLeft
                    textFormat: Text.PlainText
                    font.strikeout: root.cancelled
                }

                Rectangle {
                    id: statusPill
                    visible: root.cancelled || root.rescheduled
                    width: statusLabel.implicitWidth + 8
                    height: 15
                    radius: 7.5
                    color: root.cancelled ? Qt.rgba(1, 0, 0, 0.75) : Qt.rgba(1, 0.6, 0.1, 0.9)
                    anchors.verticalCenter: titleText.verticalCenter

                    Text {
                        id: statusLabel
                        anchors.centerIn: parent
                        text: root.cancelled ? "已停" : "调课"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: "#FFFFFF"
                    }
                }
            }

            Text {
                width: parent.width
                visible: settings.showLocationInCard !== false && !!(root.item.location || "").length
                text: (settings.showAtPrefixForRoom !== false ? "@" : "") + (root.item.location || "")
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, root.fontSize - 2.5)
                font.weight: Font.Medium
                color: root.secondaryColor
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: root.centerText ? Text.AlignHCenter : Text.AlignLeft
            }

            Text {
                width: parent.width
                visible: settings.showTeacherInCard !== false && root.cardHeight >= 75
                         && !!(root.item.teacher || "").length
                text: root.item.teacher || ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(8.5, root.fontSize - 3.5)
                color: Theme.alpha(root.fgColor, root.fgColor.a * 0.74)
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: root.centerText ? Text.AlignHCenter : Text.AlignLeft
            }

            Text {
                width: parent.width
                visible: settings.showTimeInCard === true && root.cardHeight >= 85
                         && !!(root.item.startTime || "").length
                text: (root.item.startTime || "") + "-" + (root.item.endTime || "")
                font.family: Theme.monoFamily
                font.pixelSize: 9
                font.weight: Font.Medium
                color: Theme.alpha(root.fgColor, root.fgColor.a * 0.65)
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: root.centerText ? Text.AlignHCenter : Text.AlignLeft
            }

            Text {
                width: parent.width
                visible: settings.showNotesInCard === true && root.cardHeight >= 95
                         && !!(root.item.notes || "").length
                text: root.item.notes || ""
                font.family: Theme.fontFamily
                font.pixelSize: 9
                color: Theme.alpha(root.fgColor, root.fgColor.a * 0.6)
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: root.centerText ? Text.AlignHCenter : Text.AlignLeft
            }
        }
    }

    Rectangle {
        visible: root.item.hasConflict === true && !root.cancelled
        width: 16
        height: 16
        radius: 8
        color: Qt.rgba(0, 0, 0, 0.34)
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 3
        z: 5

        AppIcon {
            anchors.centerIn: parent
            name: "alert-triangle"
            iconSize: 10
            color: Theme.amberAccent
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
