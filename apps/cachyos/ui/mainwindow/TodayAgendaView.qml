import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Agenda tab matching macOS TodayAgendaTimelineView: native date pager,
/// next-class hero, selected-day schedule column and today's task column.
Item {
    id: agendaRoot

    signal openAddEvent()
    signal openAddTask()
    signal openEditTask(string taskId)
    signal inspectOccurrence(var item)

    property string taskFilter: "inProgress"
    property string selectedOccurrenceId: ""
    property int leftInset: 24

    readonly property var settings: appState.settingsMap
    readonly property var dayItems: appState.agendaDayItemsModel
    readonly property var heroItem: appState.agendaUpcomingHero.length > 0
                                     ? appState.agendaUpcomingHero[0] : null
    readonly property bool selectedDayIsToday: appState.selectedDayOfWeek === appState.todayWeekday
                                              && appState.selectedWeek === appState.currentWeekOfSemester

    function selectedDateTitle() {
        var days = appState.weekDaysModel || []
        for (var i = 0; i < days.length; ++i) {
            if (days[i].dayOfWeek !== appState.selectedDayOfWeek) continue
            var text = String(days[i].date || "")
            if (text.length < 10) return appState.formattedDateTitle
            var d = new Date(text + "T00:00:00")
            if (isNaN(d.getTime())) return appState.formattedDateTitle
            return (d.getMonth() + 1) + "月" + d.getDate() + "日 星期"
                   + ["日", "一", "二", "三", "四", "五", "六"][d.getDay()]
        }
        return appState.formattedDateTitle
    }

    readonly property var filteredTasks: {
        var list = appState.tasksModel || []
        var out = []
        for (var i = 0; i < list.length; ++i) {
            var t = list[i]
            if (taskFilter === "inProgress" && t.isCompleted) continue
            if (taskFilter === "completed" && !t.isCompleted) continue
            out.push(t)
        }
        return out
    }

    function dayDateLabel(dayOfWeek) {
        for (var i = 0; i < appState.weekDaysModel.length; ++i) {
            var d = appState.weekDaysModel[i]
            if (d.dayOfWeek === dayOfWeek) return d.shortDate || ""
        }
        return ""
    }

    Column {
        anchors.fill: parent
        spacing: 0

        // ===== Top header =====
        Item {
            width: parent.width
            height: 62

            Row {
                anchors.left: parent.left
                anchors.leftMargin: agendaRoot.leftInset
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    text: agendaRoot.selectedDateTitle()
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: Theme.chromeText
                    anchors.verticalCenter: parent.verticalCenter
                }

                Row {
                    spacing: 4
                    anchors.verticalCenter: parent.verticalCenter

                    GhostIconButton {
                        iconName: "chevron-left"
                        iconSize: 10
                        buttonSize: 24
                        iconColor: Theme.chromeText
                        enabled: appState.selectedWeek > 1
                        onClicked: appState.previousWeek()
                    }

                    Rectangle {
                        width: weekPillRow.implicitWidth + 14
                        height: 24
                        radius: 12
                        color: Theme.darkMode ? Qt.rgba(0.12, 0.13, 0.15, 0.92)
                                              : Qt.rgba(1, 1, 1, 0.88)
                        border.width: 0.5
                        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.60)

                        Row {
                            id: weekPillRow
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                text: "第 " + appState.selectedWeek + " 周"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: Theme.textPrimary
                            }
                            AppIcon {
                                name: "chevron-down"
                                iconSize: 8
                                color: Theme.textPrimary
                                iconOpacity: 0.55
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: weekPicker.visible ? weekPicker.close() : weekPicker.open()
                        }
                    }

                    GhostIconButton {
                        iconName: "chevron-right"
                        iconSize: 10
                        buttonSize: 24
                        iconColor: Theme.chromeText
                        enabled: appState.selectedWeek < appState.totalWeeks
                        onClicked: appState.nextWeek()
                    }
                }
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                PillButton {
                    visible: !agendaRoot.selectedDayIsToday
                    text: "回到今日"
                    variant: "tinted"
                    fontSize: 11
                    horizontalPadding: 7
                    verticalPadding: 4
                    minimumHeight: 22
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: appState.jumpToCurrentWeek()
                }

                Rectangle {
                    width: daySelectorRow.implicitWidth + 6
                    height: 40
                    radius: 10
                    color: Theme.darkMode ? Qt.rgba(0.12, 0.13, 0.15, 0.92)
                                          : Qt.rgba(1, 1, 1, 0.90)
                    border.width: 0.5
                    border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.62)

                    Row {
                        id: daySelectorRow
                        anchors.centerIn: parent
                        spacing: 2

                        Repeater {
                            model: appState.weekDaysModel

                            delegate: Item {
                                id: dayPill
                                required property var modelData
                                readonly property bool selected: modelData.dayOfWeek === appState.selectedDayOfWeek
                                readonly property bool today: !!modelData.isToday

                                width: 52
                                height: 36

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    radius: 7
                                    color: dayPill.selected
                                           ? Theme.alpha(Theme.accent, 0.16)
                                           : (dayPill.today ? Theme.alpha(Theme.accent, 0.08) : "transparent")
                                    border.width: dayPill.selected ? 0.5 : 0
                                    border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.06)
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "周" + Theme.weekdaysShort(dayPill.modelData.dayOfWeek)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: dayPill.selected ? Font.DemiBold : Font.Medium
                                        color: dayPill.selected ? Theme.accent
                                               : (dayPill.today ? Theme.textPrimary : Theme.textSecondary)
                                        opacity: dayPill.selected || dayPill.today ? 1.0 : 0.86
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: dayPill.modelData.shortDate || ""
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 9
                                        font.weight: dayPill.selected ? Font.DemiBold : Font.Normal
                                        color: dayPill.selected ? Theme.accent : Theme.textSecondary
                                        opacity: 0.86
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: appState.setSelectedDayOfWeek(dayPill.modelData.dayOfWeek)
                                }
                            }
                        }
                    }
                }

                PillButton {
                    text: "新建"
                    variant: "material"
                    iconName: "plus"
                    iconSize: 11
                    fontSize: 12
                    horizontalPadding: 14
                    verticalPadding: 7
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: agendaRoot.openAddEvent()
                }
            }
        }

        // ===== Scrollable content =====
        ScrollView {
            id: agendaScroll
            width: parent.width
            height: parent.height - 62
            clip: true
            contentWidth: availableWidth
            contentHeight: agendaColumn.implicitHeight + 96
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: SlimScrollBar {}

            Column {
                id: agendaColumn
                x: agendaRoot.leftInset
                y: 4
                width: agendaRoot.width - agendaRoot.leftInset * 2
                spacing: 20

                // Hero card
                Item {
                    width: parent.width
                    height: 116

                    Rectangle {
                        visible: agendaRoot.heroItem !== null
                        anchors.fill: parent
                        anchors.topMargin: 3
                        radius: 18
                        color: Qt.rgba(0, 0, 0, 0.16)
                        opacity: 0.5
                    }

                    Rectangle {
                        visible: agendaRoot.heroItem !== null
                        anchors.fill: parent
                        radius: 18
                        gradient: Gradient {
                            GradientStop {
                                position: 0.0
                                color: agendaRoot.heroItem ? (agendaRoot.heroItem.color || "#B1A695") : "#B1A695"
                            }
                            GradientStop {
                                position: 1.0
                                color: Qt.darker(agendaRoot.heroItem ? (agendaRoot.heroItem.color || "#B1A695") : "#B1A695", 1.18)
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 18
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.08) }
                                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.06) }
                            }
                        }
                    }

                    Column {
                        visible: agendaRoot.heroItem !== null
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
                                    color: "#FFFFFF"
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: "今日即将开始 / 正在进行"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: Qt.rgba(1, 1, 1, 0.92)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: agendaRoot.heroItem !== null && !!(agendaRoot.heroItem.startTime || "").length
                                text: (agendaRoot.heroItem && agendaRoot.heroItem.sourceType === "calendarEvent"
                                       ? "开始时间: " : "开课时间: ")
                                      + (agendaRoot.heroItem ? (agendaRoot.heroItem.startTime || "") : "")
                                font.family: Theme.monoFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Qt.rgba(1, 1, 1, 0.88)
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
                                    text: agendaRoot.heroItem ? (agendaRoot.heroItem.title || "") : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 22
                                    font.weight: Font.Bold
                                    color: "#FFFFFF"
                                    elide: Text.ElideRight
                                    width: parent.width
                                }

                                Row {
                                    spacing: 14

                                    Row {
                                        spacing: 4
                                        visible: agendaRoot.heroItem !== null && !!(agendaRoot.heroItem.location || "").length
                                        AppIcon {
                                            name: "map-pin"
                                            iconSize: 13
                                            color: Qt.rgba(1, 1, 1, 0.92)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: agendaRoot.heroItem ? (agendaRoot.heroItem.location || "") : ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            color: Qt.rgba(1, 1, 1, 0.92)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    Row {
                                        spacing: 4
                                        visible: agendaRoot.heroItem !== null && !!(agendaRoot.heroItem.teacher || "").length
                                        AppIcon {
                                            name: "user-round"
                                            iconSize: 13
                                            color: Qt.rgba(1, 1, 1, 0.85)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: agendaRoot.heroItem ? (agendaRoot.heroItem.teacher || "") : ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            color: Qt.rgba(1, 1, 1, 0.85)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    Text {
                                        visible: agendaRoot.heroItem && agendaRoot.heroItem.showsSections === true
                                        text: agendaRoot.heroItem
                                              ? ("第" + agendaRoot.heroItem.startSection + "-" + agendaRoot.heroItem.endSection + "节")
                                              : ""
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: Qt.rgba(1, 1, 1, 0.93)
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
                                colorOverride: Theme.accent
                                onClicked: {
                                    if (agendaRoot.heroItem) agendaRoot.inspectOccurrence(agendaRoot.heroItem)
                                }
                            }
                        }
                    }

                    // Empty hero
                    Rectangle {
                        visible: agendaRoot.heroItem === null
                        anchors.fill: parent
                        radius: 18
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.96)
                        border.width: 0.5
                        border.color: Qt.rgba(1, 1, 1, 0.40)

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
                                onClicked: agendaRoot.openAddEvent()
                            }
                        }
                    }
                }

                // Two columns
                Row {
                    width: parent.width
                    spacing: 18

                    // Left schedule card
                    Rectangle {
                        width: (parent.width - 18) / 2
                        height: Math.max(300, dayListColumn.implicitHeight + 40)
                        radius: 16
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.96)
                        border.width: 0.5
                        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.50)

                        Column {
                            id: dayListColumn
                            x: 18
                            y: 18
                            width: parent.width - 36
                            spacing: 14

                            Item {
                                width: parent.width
                                height: 24

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Theme.weekdaysLong(appState.selectedDayOfWeek) + " 课程日程"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                    color: Theme.textPrimary
                                }

                                Item {
                                    width: 62
                                    height: 18
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 3
                                        Text {
                                            text: "全周课表"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            color: Theme.textPrimary
                                            opacity: 0.8
                                        }
                                        AppIcon {
                                            name: "chevron-right"
                                            iconSize: 10
                                            color: Theme.textPrimary
                                            iconOpacity: 0.55
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: appState.updateSettings({ selectedTab: "timetable" })
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 10

                                Repeater {
                                    model: agendaRoot.dayItems

                                    delegate: Rectangle {
                                        id: agendaRow
                                        required property var modelData

                                        width: parent.width
                                        height: 62
                                        radius: 12
                                        color: agendaRowMouse.containsMouse
                                               ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.98))
                                               : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.90))
                                        border.width: String(modelData.id || "") === agendaRoot.selectedOccurrenceId ? 2 : 0.5
                                        border.color: String(modelData.id || "") === agendaRoot.selectedOccurrenceId
                                                      ? Theme.accent
                                                      : (agendaRowMouse.containsMouse
                                                         ? Theme.alpha(Theme.accent, 0.32)
                                                         : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.72)))
                                        Behavior on color { ColorAnimation { duration: 90 } }

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 10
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
                                                        color: Qt.rgba(0.20, 0.78, 0.35, 0.12)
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
                                            id: agendaRowMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                agendaRoot.selectedOccurrenceId = String(agendaRow.modelData.id || "")
                                                agendaRoot.inspectOccurrence(agendaRow.modelData)
                                            }
                                        }
                                    }
                                }
                            }

                            Item {
                                visible: agendaRoot.dayItems.length === 0
                                width: parent.width
                                height: 240

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 10
                                    AppIcon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        name: "coffee"
                                        iconSize: 36
                                        color: Theme.textSecondary
                                        iconOpacity: 0.4
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "这一天没有课表课程安排"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: Theme.textSecondary
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "享受自习与休息时光，或在右侧安排待办"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        opacity: 0.8
                                    }
                                }
                            }
                        }
                    }

                    // Right tasks card
                    Rectangle {
                        width: (parent.width - 18) / 2
                        height: Math.max(300, taskListColumn.implicitHeight + 40)
                        radius: 16
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.96)
                        border.width: 0.5
                        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.50)

                        Column {
                            id: taskListColumn
                            x: 18
                            y: 18
                            width: parent.width - 36
                            spacing: 14

                            Item {
                                width: parent.width
                                height: 24

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "学期待办"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                    color: Theme.textPrimary
                                }

                                SegmentedControl {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    options: ["待办中", "全部", "已完成"]
                                    currentIndex: agendaRoot.taskFilter === "inProgress" ? 0
                                                  : (agendaRoot.taskFilter === "all" ? 1 : 2)
                                    segmentWidth: 54
                                    segmentHeight: 24
                                    fontSize: 11
                                    onActivated: function(index) {
                                        agendaRoot.taskFilter = index === 0 ? "inProgress" : (index === 1 ? "all" : "completed")
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 9

                                Repeater {
                                    model: agendaRoot.filteredTasks

                                    delegate: Rectangle {
                                        id: taskRow
                                        required property var modelData

                                        width: parent.width
                                        height: 56
                                        radius: 10
                                        color: taskHover.containsMouse
                                               ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.82))
                                               : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.52))
                                        border.width: taskHover.containsMouse ? 0.5 : 0
                                        border.color: Theme.alpha(Theme.accent, 0.20)
                                        Behavior on color { ColorAnimation { duration: 90 } }

                                        MouseArea {
                                            id: taskHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: agendaRoot.openEditTask(modelData.id)
                                        }

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 10

                                            Item {
                                                width: 20
                                                height: 20
                                                anchors.verticalCenter: parent.verticalCenter
                                                AppIcon {
                                                    anchors.centerIn: parent
                                                    name: modelData.isCompleted ? "circle-check" : "circle"
                                                    iconSize: 19
                                                    color: modelData.isCompleted ? Theme.tealAccent : Theme.textSecondary
                                                    iconOpacity: modelData.isCompleted ? 1.0 : 0.55
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: appState.toggleTaskCompleted(modelData.id)
                                                }
                                            }

                                            Column {
                                                width: parent.width - 20 - 10 - 26 - 30
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 3

                                                Row {
                                                    spacing: 6

                                                    Text {
                                                        text: modelData.title || ""
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 13
                                                        font.weight: Font.Bold
                                                        color: modelData.isCompleted ? Theme.textSecondary : Theme.textPrimary
                                                        font.strikeout: !!modelData.isCompleted
                                                    }

                                                    Rectangle {
                                                        visible: !!(modelData.courseName || "").length
                                                        width: courseTag.implicitWidth + 12
                                                        height: 16
                                                        radius: 8
                                                        color: Qt.rgba(0.23, 0.51, 0.96, 0.12)
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        Text {
                                                            id: courseTag
                                                            anchors.centerIn: parent
                                                            text: modelData.courseName || ""
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 10
                                                            font.weight: Font.DemiBold
                                                            color: Theme.accent
                                                        }
                                                    }

                                                    Rectangle {
                                                        width: priorityTag.implicitWidth + 10
                                                        height: 16
                                                        radius: 8
                                                        color: Theme.alpha(Theme.priorityColor(modelData.priority), 0.12)
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        Text {
                                                            id: priorityTag
                                                            anchors.centerIn: parent
                                                            text: modelData.priority || ""
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 9
                                                            font.weight: Font.DemiBold
                                                            color: Theme.priorityColor(modelData.priority)
                                                        }
                                                    }
                                                }

                                                Row {
                                                    spacing: 8
                                                    visible: !!(modelData.notes || "").length || !!(modelData.dueDate || "").length
                                                    Text {
                                                        visible: !!(modelData.dueDate || "").length
                                                        text: "截止 " + (modelData.dueDate || "")
                                                        font.family: Theme.monoFamily
                                                        font.pixelSize: 10
                                                        color: Theme.textSecondary
                                                    }
                                                    Text {
                                                        visible: !!(modelData.notes || "").length
                                                        width: parent.width - 100
                                                        text: modelData.notes || ""
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 11
                                                        color: Theme.textSecondary
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }

                                            GhostIconButton {
                                                visible: !modelData.isCompleted
                                                         && appState.settingsMap.enableStudyModule !== false
                                                iconName: "timer"
                                                iconSize: 12
                                                buttonSize: 24
                                                tip: "开始专注"
                                                anchors.verticalCenter: parent.verticalCenter
                                                onClicked: appState.startFocusForItem(modelData.title, modelData.id)
                                            }
                                        }
                                    }
                                }

                                Item {
                                    visible: agendaRoot.filteredTasks.length === 0
                                    width: parent.width
                                    height: 230

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 10
                                        AppIcon {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            name: "list-checks"
                                            iconSize: 36
                                            color: Theme.textSecondary
                                            iconOpacity: 0.4
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: agendaRoot.taskFilter === "completed" ? "暂无已完成的任务" : "今日暂无待办任务"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            color: Theme.textSecondary
                                        }
                                        PillButton {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "新建待办目标"
                                            iconName: "plus"
                                            iconSize: 10
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: agendaRoot.openAddTask()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: 1
                    height: 20
                }
            }
        }
    }

    // ===== Week picker popover =====
    Popup {
        id: weekPicker
        property bool contentLoaded: false
        x: Math.max(12, agendaRoot.leftInset + 130)
        y: 58
        width: 230
        padding: 14
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: GlassPanel { panelRadius: 14; shadowBlur: 26; shadowOffsetY: 9 }
        onAboutToShow: contentLoaded = true

        contentItem: Item {
            implicitWidth: weekPicker.availableWidth
            implicitHeight: weekPickerLoader.item ? weekPickerLoader.item.implicitHeight : 140

            Loader {
                id: weekPickerLoader
                active: weekPicker.contentLoaded
                width: parent.width
                sourceComponent: Column {
                    width: weekPickerLoader.width
                    spacing: 10

            Text {
                text: "跳转至周次"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Theme.textSecondary
            }

            Grid {
                id: weekPickerGrid
                width: parent.width
                columns: 5
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: appState.totalWeeks

                    delegate: Item {
                        required property int index
                        readonly property int week: index + 1
                        readonly property bool selected: week === appState.selectedWeek
                        readonly property bool current: week === appState.currentWeekOfSemester

                        width: 36
                        height: 32

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: parent.selected ? Theme.accent
                                                   : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.055))
                        }

                        Text {
                            anchors.centerIn: parent
                            text: parent.week
                            font.family: Theme.monoFamily
                            font.pixelSize: 12
                            font.weight: parent.selected ? Font.DemiBold : Font.Medium
                            color: parent.selected ? "#FFFFFF" : Theme.textPrimary
                        }

                        Rectangle {
                            visible: parent.current
                            width: 3.5
                            height: 3.5
                            radius: 1.75
                            color: parent.selected ? "#FFFFFF" : Theme.accent
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                appState.selectWeek(parent.week)
                                weekPicker.close()
                            }
                        }
                    }
                }
            }
                }
            }
        }
    }
}
