import QtQuick
import ClassFlow

/// Pastel course/event card matching macOS CourseCardView.
Item {
    id: root

    property var item: ({})
    property real cardHeight: 64
    property var settings: appState.settingsMap
    property bool isSelected: false

    readonly property color themeColor: item.color || "#5B7FB5"
    readonly property bool currentWeek: item.isCurrentWeek !== false
    readonly property bool cancelled: item.status === "cancelled"
    readonly property bool rescheduled: item.status === "rescheduled"
    readonly property bool isEvent: item.sourceType === "calendarEvent"
    readonly property bool hasPhotoWallpaper: !!(settings.customBackgroundPath || "").length
    readonly property real baseOpacity: {
        var value = currentWeek
                ? (settings.cardOpacity !== undefined ? settings.cardOpacity : 0.88)
                : ((settings.cardOpacity !== undefined ? settings.cardOpacity : 0.88)
                   * (settings.nonCurrentWeekOpacityRatio !== undefined ? settings.nonCurrentWeekOpacityRatio : 0.5))
        return hasPhotoWallpaper ? Math.min(0.97, value + 0.06) : value
    }
    readonly property color fgColor: isEvent
                                     ? (Theme.darkMode ? Qt.rgba(1, 1, 1, currentWeek ? 0.95 : 0.76)
                                                       : Theme.textPrimary)
                                     : Theme.cardTextColor(themeColor, currentWeek,
                                                           settings.cardTextColorMode || "auto",
                                                           !!settings.cardTextBlendCardColor)
    readonly property color secondaryColor: isEvent
                                           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.72) : Theme.textSecondary)
                                           : Theme.alpha(fgColor, fgColor.a * 0.82)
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
        color: isEvent
               ? Theme.alpha(themeColor, Theme.darkMode
                             ? (currentWeek ? 0.30 : 0.22)
                             : (currentWeek ? 0.16 : 0.10))
               : Theme.alpha(themeColor, Theme.darkMode ? Math.min(baseOpacity, 0.82) : baseOpacity)
        border.width: isSelected ? 2 : (settings.cardUseDottedBorder ? 1.2 : 0.5)
        border.color: isSelected
                      ? Theme.accent
                      : (isEvent
                         ? Theme.alpha(themeColor, Theme.darkMode ? 0.28 : 0.16)
                         : Theme.cardBorderColor(themeColor,
                                                 settings.cardBorderColorMode || "none",
                                                 settings.cardBorderUseCardColor !== false))
        clip: true
        opacity: cancelled ? 0.48 : 1.0

        Rectangle {
            visible: !root.isEvent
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

        Rectangle {
            visible: root.isEvent
            x: 0
            y: 1.5
            width: 3
            height: parent.height - 3
            radius: 1.5
            color: root.themeColor
            opacity: root.currentWeek ? 1.0 : 0.62
        }

        Column {
            id: contentColumn
            width: parent.width - (root.isEvent ? 18 : 14)
            x: root.isEvent ? 10 : 7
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
                    font.weight: root.isEvent ? Font.DemiBold : Font.Bold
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
        width: 13
        height: 13
        radius: 6.5
        color: Theme.amberAccent
        border.width: 0.75
        border.color: Qt.rgba(1, 1, 1, 0.85)
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 4
        z: 5

        Text {
            anchors.centerIn: parent
            text: "!"
            font.family: Theme.fontFamily
            font.pixelSize: 9
            font.weight: Font.Black
            color: "#FFFFFF"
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
