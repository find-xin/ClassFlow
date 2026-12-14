import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Non-modal occurrence inspector matching macOS CoursePopoverView.
Popup {
    id: root

    width: 340
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    padding: 20

    property var item: ({})
    property bool contentLoaded: false
    property string arrowEdge: "bottom"

    onAboutToShow: contentLoaded = true

    signal requestEdit(var item)
    signal requestReschedule(var item)
    signal requestCancelThis(var item)
    signal requestRestore(var item)
    signal requestConfirmStop(var item)
    signal requestConfirmDelete(var item)
    signal requestDeleteScope(var item, string scope)
    signal requestStartFocus(var item)

    readonly property color themeColor: item.color || "#5B7FB5"
    readonly property bool isEvent: item.sourceType === "calendarEvent"
    readonly property bool isRecurring: item.isRecurring === true
    readonly property bool cancelled: item.status === "cancelled"
    readonly property string startTimeText: item.startTime || "--:--"
    readonly property string endTimeText: item.endTime || "--:--"
    readonly property bool showsSections: item.sourceType === "course" && item.startSection > 0


    background: Item {
        Rectangle {
            width: 12
            height: 12
            rotation: 45
            radius: 2
            color: Theme.darkMode ? "#1C1C1E" : "#F8F4F0"
            border.width: 0.75
            border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.55)

            x: root.arrowEdge === "left" ? -5
               : (root.arrowEdge === "right" ? root.width - 7 : root.width / 2 - 6)
            y: root.arrowEdge === "top" ? -5
               : (root.arrowEdge === "bottom" ? root.height - 7 : root.height / 2 - 6)
        }

        GlassPanel { anchors.fill: parent; panelRadius: 16; shadowBlur: 34; shadowOffsetY: 12 }

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Theme.darkMode ? "#1C1C1E" : "#F8F4F0"
        }
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110 } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }

    contentItem: Item {
        implicitWidth: root.width - 40
        implicitHeight: popoverLoader.item ? popoverLoader.item.implicitHeight : 140

        Loader {
            id: popoverLoader
            active: root.contentLoaded
            width: parent.width
            sourceComponent: Column {
                width: popoverLoader.width
                spacing: 12

        // Header
        Item {
            width: parent.width
            height: headerColumn.implicitHeight

            Column {
                id: headerColumn
                width: parent.width - 20
                spacing: 3

                Row {
                    spacing: 6

                    Text {
                        text: root.item.title || ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 17
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                        wrapMode: Text.Wrap
                        width: Math.min(implicitWidth, root.width - 76)
                    }

                    Rectangle {
                        visible: root.isEvent
                        width: eventTag.implicitWidth + 10
                        height: 17
                        radius: 8.5
                        color: Qt.rgba(0.20, 0.78, 0.35, 0.14)
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            id: eventTag
                            anchors.centerIn: parent
                            text: "日程"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Theme.greenAccent
                        }
                    }

                    Rectangle {
                        visible: root.cancelled
                        width: cancelTag.implicitWidth + 10
                        height: 17
                        radius: 8.5
                        color: Qt.rgba(1, 0.23, 0.19, 0.12)
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            id: cancelTag
                            anchors.centerIn: parent
                            text: "已停课"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Theme.redAccent
                        }
                    }
                }

                Text {
                    visible: !!(root.item.teacher || "").length
                    text: root.item.teacher || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                width: 9
                height: 38
                radius: 4.5
                color: root.themeColor
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.separator }

        // Details
        Column {
            width: parent.width
            spacing: 12

            RowLayout {
                width: parent.width
                spacing: 10
                AppIcon {
                    name: "clock"
                    iconSize: 16
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    Layout.alignment: Qt.AlignVCenter
                }
                Text {
                    Layout.preferredWidth: 38
                    text: "时间"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                Text {
                    Layout.fillWidth: true
                    text: root.showsSections
                          ? ("第 " + root.item.startSection + "-" + root.item.endSection + " 节 ("
                             + root.startTimeText + " ~ " + root.endTimeText + ")")
                          : (root.startTimeText + " ~ " + root.endTimeText)
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                }
            }

            RowLayout {
                width: parent.width
                visible: !!(root.item.location || "").length
                spacing: 10
                AppIcon {
                    name: "map-pin"
                    iconSize: 16
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    Layout.alignment: Qt.AlignVCenter
                }
                Text {
                    Layout.preferredWidth: 38
                    text: "地点"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                Text {
                    Layout.fillWidth: true
                    text: root.item.location || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                }
            }

            RowLayout {
                width: parent.width
                visible: !root.isEvent && (root.item.credit || 0) > 0
                spacing: 10
                AppIcon {
                    name: "graduation-cap"
                    iconSize: 16
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    Layout.alignment: Qt.AlignVCenter
                }
                Text {
                    Layout.preferredWidth: 38
                    text: "学分"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                Text {
                    Layout.fillWidth: true
                    text: {
                        var credit = root.item.credit || 0
                        return (Math.abs(credit - Math.round(credit)) < 0.001 ? String(Math.round(credit)) : String(credit)) + " 学分"
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textPrimary
                }
            }

            RowLayout {
                width: parent.width
                spacing: 10
                AppIcon {
                    name: "calendar-days"
                    iconSize: 16
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    Layout.alignment: Qt.AlignVCenter
                }
                Text {
                    Layout.preferredWidth: 38
                    text: "日期"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                Text {
                    Layout.fillWidth: true
                    text: (root.item.date || "") + " (第 " + (root.item.weekNumber || 1) + " 周)"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                }
            }

            RowLayout {
                width: parent.width
                visible: !!(root.item.notes || "").length
                spacing: 10
                AppIcon {
                    name: "sticky-note"
                    iconSize: 16
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 2
                }
                Text {
                    Layout.preferredWidth: 38
                    text: "备注"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                Text {
                    Layout.fillWidth: true
                    text: root.item.notes || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                }
            }
        }

        // Warning banners
        Rectangle {
            visible: root.cancelled
            width: parent.width
            height: 34
            radius: 8
            color: Qt.rgba(1, 0.62, 0.04, 0.12)

            Item {
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    AppIcon {
                        name: "pause"
                        iconSize: 13
                        color: Theme.amberAccent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "本次课程已停课"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "恢复上课"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.tealAccent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.requestRestore(root.item)
                    }
                }
            }
        }

        Rectangle {
            visible: root.item.hasConflict === true
            width: parent.width
            height: 34
            radius: 8
            color: Qt.rgba(1, 0.62, 0.04, 0.10)

            Row {
                anchors.fill: parent
                anchors.leftMargin: 9
                spacing: 7
                AppIcon {
                    name: "alert-triangle"
                    iconSize: 13
                    color: Theme.amberAccent
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "该时间段与其他课程发生重叠冲突"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        // One-click focus
        Rectangle {
            id: focusButton
            visible: !root.isEvent && !root.cancelled
                     && appState.settingsMap.enableStudyModule !== false
            width: parent.width
            height: 38
            radius: 8
            color: focusMouse.pressed ? Qt.darker(Theme.accent, 1.12) : Theme.accent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 7

                AppIcon { name: "timer"; iconSize: 14; color: "#FFFFFF" }
                Text {
                    text: "开启课程专注"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: "#FFFFFF"
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    width: focusTag.implicitWidth + 12
                    height: 20
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.20)
                    Text {
                        id: focusTag
                        anchors.centerIn: parent
                        text: "番茄钟"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: "#FFFFFF"
                    }
                }
            }

            MouseArea {
                id: focusMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.requestStartFocus(root.item)
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.separator }

        // Normal actions
        Item {
            width: parent.width
            height: 36

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 34
                radius: 8
                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : "#FFFFFF"
                border.width: 0.75
                border.color: Theme.separator

                GhostIconButton {
                    id: trashButton
                    anchors.centerIn: parent
                    iconName: "trash-2"
                    iconSize: 16
                    iconColor: Theme.redAccent
                    buttonSize: 32
                    onClicked: root.requestConfirmDelete(root.item)
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                PillButton {
                    visible: !root.isEvent && root.cancelled
                    text: "恢复本次上课"
                    variant: "success"
                    fontSize: 13
                    horizontalPadding: 12
                    verticalPadding: 6
                    minimumHeight: 32
                    cornerRadius: 8
                    iconName: "rotate-ccw"
                    iconSize: 12
                    onClicked: root.requestRestore(root.item)
                }

                PillButton {
                    visible: !root.isEvent && !root.cancelled
                    text: "临时调课"
                    variant: "material"
                    fontSize: 13
                    horizontalPadding: 12
                    verticalPadding: 6
                    minimumHeight: 32
                    cornerRadius: 8
                    iconName: "arrow-left-right"
                    iconSize: 12
                    onClicked: root.requestReschedule(root.item)
                }

                PillButton {
                    visible: !root.isEvent && !root.cancelled
                    text: "本次停课"
                    variant: "material"
                    fontSize: 13
                    horizontalPadding: 12
                    verticalPadding: 6
                    minimumHeight: 32
                    cornerRadius: 8
                    onClicked: root.requestConfirmStop(root.item)
                }

                PillButton {
                    text: root.isEvent ? "编辑日程" : "编辑"
                    variant: "primary"
                    fontSize: 13
                    horizontalPadding: 14
                    verticalPadding: 6
                    minimumHeight: 32
                    cornerRadius: 8
                    iconName: "pencil"
                    iconSize: 12
                    onClicked: root.requestEdit(root.item)
                }
            }
        }
            }
        }
    }
}
