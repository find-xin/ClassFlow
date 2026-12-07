import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Non-modal occurrence inspector matching macOS CoursePopoverView.
Popup {
    id: root

    width: 332
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    padding: 16

    property var item: ({})
    property bool contentLoaded: false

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
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -5
            radius: 2
            color: Theme.popoverBg
            border.width: 0.75
            border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.55)
        }

        GlassPanel { anchors.fill: parent; panelRadius: 16; shadowBlur: 34; shadowOffsetY: 12 }

        Rectangle {
            anchors.fill: parent
            radius: 16
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.alpha(root.themeColor, 0.22) }
                GradientStop { position: 0.52; color: Theme.alpha(root.themeColor, 0.08) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110 } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }

    contentItem: Item {
        implicitWidth: root.width - 32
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
                        width: Math.min(implicitWidth, root.width - 60)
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
                width: 8
                height: 28
                radius: 4
                color: root.themeColor
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.separator }

        // Details
        Column {
            width: parent.width
            spacing: 8

            Row {
                width: parent.width
                spacing: 8
                AppIcon {
                    name: "clock"
                    iconSize: 12
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: 30
                    text: "时间"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: parent.width - 62
                    text: root.showsSections
                          ? ("第 " + root.item.startSection + "-" + root.item.endSection + " 节 ("
                             + root.startTimeText + " ~ " + root.endTimeText + ")")
                          : (root.startTimeText + " ~ " + root.endTimeText)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                width: parent.width
                visible: !!(root.item.location || "").length
                spacing: 8
                AppIcon {
                    name: "map-pin"
                    iconSize: 12
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: 30
                    text: "教室"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: parent.width - 62
                    text: root.item.location || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                width: parent.width
                visible: (root.item.credit || 0) > 0
                spacing: 8
                AppIcon {
                    name: "graduation-cap"
                    iconSize: 12
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: 30
                    text: "学分"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: parent.width - 62
                    text: {
                        var credit = root.item.credit || 0
                        return (Math.abs(credit - Math.round(credit)) < 0.001 ? String(Math.round(credit)) : String(credit)) + " 学分"
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                width: parent.width
                spacing: 8
                AppIcon {
                    name: "calendar-days"
                    iconSize: 12
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: 30
                    text: "日期"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: parent.width - 62
                    text: (root.item.date || "") + " (第 " + (root.item.weekNumber || 1) + " 周)"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                width: parent.width
                visible: !!(root.item.notes || "").length
                spacing: 8
                AppIcon {
                    name: "info"
                    iconSize: 12
                    color: Theme.textSecondary
                    iconOpacity: 0.9
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: 30
                    text: "备注"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: parent.width - 62
                    text: root.item.notes || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                    anchors.verticalCenter: parent.verticalCenter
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
        Item {
            visible: !root.isEvent && !root.cancelled
                     && appState.settingsMap.enableStudyModule !== false
            width: parent.width
            height: 34

            Rectangle {
                anchors.fill: parent
                radius: 8
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.coralAccent }
                    GradientStop { position: 1.0; color: "#FF7B54" }
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 6
                AppIcon { name: "timer"; iconSize: 13; color: "#FFFFFF" }
                Text {
                    text: "开启课程专注"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: "#FFFFFF"
                }
                Rectangle {
                    width: focusTag.implicitWidth + 10
                    height: 16
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.20)
                    Text {
                        id: focusTag
                        anchors.centerIn: parent
                        text: "番茄钟"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: "#FFFFFF"
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.requestStartFocus(root.item)
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.separator }

        // Normal actions
        Item {
            width: parent.width
            height: 32

            GhostIconButton {
                id: trashButton
                anchors.left: parent.left
                iconName: "trash-2"
                iconSize: 15
                iconColor: Theme.redAccent
                buttonSize: 30
                onClicked: root.requestConfirmDelete(root.item)
            }

            Row {
                anchors.right: parent.right
                spacing: 6

                PillButton {
                    visible: !root.isEvent && root.cancelled
                    text: "恢复本次上课"
                    variant: "success"
                    fontSize: 12
                    horizontalPadding: 10
                    iconName: "rotate-ccw"
                    iconSize: 11
                    onClicked: root.requestRestore(root.item)
                }

                PillButton {
                    visible: !root.isEvent && !root.cancelled
                    text: "临时调课"
                    variant: "material"
                    fontSize: 12
                    horizontalPadding: 10
                    iconName: "arrow-left-right"
                    iconSize: 11
                    onClicked: root.requestReschedule(root.item)
                }

                PillButton {
                    visible: !root.isEvent && !root.cancelled
                    text: "本次停课"
                    variant: "material"
                    fontSize: 12
                    horizontalPadding: 10
                    onClicked: root.requestConfirmStop(root.item)
                }

                PillButton {
                    text: root.isEvent ? "编辑日程" : "编辑"
                    variant: "coral"
                    fontSize: 12
                    horizontalPadding: 12
                    iconName: "pencil"
                    iconSize: 11
                    onClicked: root.requestEdit(root.item)
                }
            }
        }
            }
        }
    }
}
