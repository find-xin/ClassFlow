import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Top toolbar matching the macOS WakeUpHeaderView: large week title, week
/// matrix popover, week/day segmented control and delicate ghost actions.
Item {
    id: toolbar

    property int leftInset: 24
    property var settings: appState.settingsMap
    property Item backdropItem: null

    signal openAddCourse()
    signal openAddCalendarEvent()
    signal openAddTask()
    signal openSectionProfiles()
    signal openSettings()
    signal openEntityManager()
    signal openAppearance()
    signal openWidgets()
    signal openManageSemesters()
    signal openCreateSemester()
    signal openImportFile()
    signal openPasteJson()
    signal openExportIcs()
    signal openExportBackup()
    signal openSyncSettings()

    implicitHeight: 62

    readonly property bool popupOpen: weekPopup.opened || addMenu.opened
                                      || importMenu.opened || exportMenu.opened
                                      || quickMenu.opened

    function closePopups() {
        weekPopup.close()
        addMenu.close()
        importMenu.close()
        exportMenu.close()
        quickMenu.close()
    }

    function anchoredMenuX(buttonItem, menuWidth) {
        var raw = buttonItem.mapToItem(toolbar, 0, 0).x - 12
        return Math.max(8, Math.min(toolbar.width - menuWidth - 8, raw))
    }

    function openWeekPopover() {
        weekPopup.visible ? weekPopup.close() : weekPopup.open()
    }

    function openQuickMenu() {
        quickMenu.visible ? quickMenu.close() : quickMenu.open()
    }

    function weekNumberForX(mouseX, trackWidth) {
        if (trackWidth <= 0) return 1
        var ratio = Math.max(0, Math.min(1, mouseX / trackWidth))
        return Math.max(1, Math.min(appState.totalWeeks, Math.round(ratio * (appState.totalWeeks - 1)) + 1))
    }

    Item {
        id: titleButton
        anchors.left: parent.left
        anchors.leftMargin: toolbar.leftInset
        anchors.top: parent.top
        anchors.topMargin: 8
        width: titleRow.implicitWidth + 16
        height: titleColumn.implicitHeight + 8

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: titleMouse.containsMouse ? Theme.hoverFill : "transparent"
            Behavior on color { ColorAnimation { duration: 85 } }
        }

        Column {
            id: titleColumn
            anchors.centerIn: parent
            spacing: 1

            Row {
                id: titleRow
                spacing: 6

                Text {
                    text: "第" + appState.selectedWeek + "周"
                          + (appState.selectedWeek === appState.currentWeekOfSemester
                             ? " · 周" + Theme.weekdaysShort(appState.todayWeekday) : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    color: Theme.chromeText
                }

                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: weekPopup.visible ? "chevron-up" : "chevron-down"
                    iconSize: 11
                    color: Theme.chromeTextSecondary
                    iconOpacity: 0.7
                }
            }

            Row {
                spacing: 6

                Text {
                    text: {
                        var days = appState.weekDaysModel || []
                        if (days.length === 0) return (appState.todayDate || "").replace(/-/g, "/")
                        function compactDate(value) {
                            var parts = String(value || "").split("/")
                            if (parts.length !== 2) return String(value || "")
                            return parseInt(parts[0], 10) + "/" + parseInt(parts[1], 10)
                        }
                        return compactDate(days[0].shortDate) + " – " + compactDate(days[days.length - 1].shortDate)
                    }
                    font.family: Theme.monoFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.chromeTextSecondary
                    opacity: 0.88
                }

                Text {
                    visible: !!appState.currentSemester.name
                    text: "·"
                    font.pixelSize: 12
                    color: Theme.chromeTextSecondary
                    opacity: 0.5
                }

                Text {
                    visible: !!appState.currentSemester.name
                    text: appState.currentSemester.name || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.chromeTextSecondary
                    opacity: 0.75
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: titleMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: toolbar.openWeekPopover()
        }
    }

    RowLayout {
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.top: parent.top
        anchors.topMargin: 10
        spacing: 10

        PillButton {
            id: todayPill
            visible: appState.selectedWeek !== appState.currentWeekOfSemester
                     || (appState.displayMode === "day" && appState.selectedDayOfWeek !== appState.todayWeekday)
            text: appState.displayMode === "day" ? "今天" : "本周"
            variant: "tinted"
            fontSize: 12
            horizontalPadding: 11
            verticalPadding: 5
            onClicked: appState.jumpToCurrentWeek()
        }

        SegmentedControl {
            id: viewModeSegment
            options: ["周", "日"]
            currentIndex: appState.displayMode === "day" ? 1 : 0
            segmentWidth: 44
            segmentHeight: 28
            fontSize: 13
            onActivated: function(index) {
                appState.setDisplayMode(index === 1 ? "day" : "week")
            }
        }

        Row {
            spacing: 10

            GhostIconButton {
                id: plusBtn
                iconColor: Theme.chromeText
                iconSize: 17
                iconName: "plus"
                tip: "添加课程或日程待办"
                onClicked: addMenu.open()
            }

            GhostIconButton {
                id: importBtn
                iconColor: Theme.chromeText
                iconName: "download"
                iconSize: 17
                tip: "导入课表"
                onClicked: importMenu.open()
            }

            GhostIconButton {
                id: exportBtn
                iconColor: Theme.chromeText
                iconName: "share"
                iconSize: 17
                tip: "导出或备份课表"
                onClicked: exportMenu.open()
            }

            GhostIconButton {
                id: quickBtn
                iconColor: Theme.chromeText
                iconName: "ellipsis"
                iconSize: 17
                tip: "快捷功能与设置"
                onClicked: quickMenu.visible ? quickMenu.close() : quickMenu.open()
            }
        }
    }

    // ===== Week & semester popover =====
    Popup {
        id: weekPopup
        property bool contentLoaded: false
        y: titleButton.y + titleButton.height + 8
        x: Math.max(12, titleButton.x - 8)
        width: 396
        height: 490
        padding: 0
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: contentLoaded = true

        background: Item {
            Rectangle {
                width: 14
                height: 14
                rotation: 45
                radius: 2
                x: Math.max(22, Math.min(weekPopup.width - 36, titleButton.width / 2 - 7))
                y: -6
                color: Theme.darkMode ? "#2B2B2D" : "#F2F2F3"
                border.width: 0.75
                border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.55)
            }

            GlassPanel {
                anchors.fill: parent
                panelRadius: 14
                shadowBlur: 34
                shadowOffsetY: 12
                backdrop: toolbar.backdropItem
                liveBackdrop: false
            }

            Rectangle {
                anchors.fill: parent
                radius: 16
                color: Theme.darkMode ? Qt.rgba(0.169, 0.169, 0.176, 1)
                                      : Qt.rgba(0.949, 0.949, 0.957, 1)
            }
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }

        contentItem: Item {
            implicitWidth: weekPopup.width
            implicitHeight: weekPopup.height

            Loader {
                active: weekPopup.contentLoaded
                x: 16
                y: 16
                width: parent.width - 32
                sourceComponent: Column {
                    id: weekColumn
                    width: parent ? parent.width : weekPopup.width - 32
                    spacing: 14

                RowLayout {
                    width: parent.width
                    spacing: 8

                    Text {
                        text: "周次选择"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        visible: appState.selectedWeek !== appState.currentWeekOfSemester
                        text: "回到本周"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: appState.jumpToCurrentWeek()
                        }
                    }

                    Text {
                        visible: appState.selectedWeek === appState.currentWeekOfSemester
                        text: "当前正是本周"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.textSecondary
                    }
                }

                Column {
                    width: parent.width
                    spacing: 5

                    Rectangle {
                        id: weekTrack
                        width: parent.width
                        height: 32
                        radius: 16
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.055)

                        readonly property real thumbTravel: Math.max(1, width - weekThumb.width - 2)

                        Rectangle {
                            id: weekThumb
                            width: 48
                            height: 30
                            y: 1
                            radius: 15
                            color: Theme.darkMode ? Qt.rgba(0.28, 0.29, 0.33, 1) : "#FFFFFF"
                            border.width: 0.5
                            border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10)
                            x: 1 + (appState.totalWeeks > 1
                                    ? ((appState.selectedWeek - 1) / (appState.totalWeeks - 1)) * weekTrack.thumbTravel
                                    : 0)

                            Text {
                                anchors.centerIn: parent
                                text: appState.selectedWeek
                                font.family: Theme.monoFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }

                            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) { setWeekAt(mouse.x) }
                            onPositionChanged: function(mouse) {
                                if (pressed) setWeekAt(mouse.x)
                            }
                            function setWeekAt(x) {
                                var wk = toolbar.weekNumberForX(x - weekThumb.width / 2, weekTrack.thumbTravel)
                                appState.selectWeek(wk)
                            }
                        }
                    }

                    RowLayout {
                        width: parent.width

                        Text {
                            text: "第1周"
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            color: Theme.textSecondary
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "第" + appState.totalWeeks + "周"
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            color: Theme.textSecondary
                        }
                    }
                }

                Grid {
                    id: weekGrid
                    width: parent.width
                    columns: 5
                    columnSpacing: 7
                    rowSpacing: 7

                    Repeater {
                        model: appState.totalWeeks

                        delegate: Item {
                            required property int index
                            readonly property int week: index + 1
                            readonly property bool selected: week === appState.selectedWeek
                            readonly property bool current: week === appState.currentWeekOfSemester

                            width: (weekGrid.width - 4 * 7) / 5
                            height: 34

                            Rectangle {
                                anchors.fill: parent
                                radius: 9
                                color: parent.selected
                                       ? Theme.accent
                                       : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05))
                            }

                            Text {
                                anchors.centerIn: parent
                                text: parent.week
                                font.family: Theme.monoFamily
                                font.pixelSize: 13
                                font.weight: parent.selected ? Font.DemiBold : Font.Medium
                                color: parent.selected ? "#FFFFFF" : Theme.textPrimary
                            }

                            Rectangle {
                                visible: parent.current && !parent.selected
                                width: 4
                                height: 4
                                radius: 2
                                color: Theme.accent
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 4
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: appState.selectWeek(parent.week)
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.separator
                }

                Item {
                    width: parent.width
                    height: 22

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "切换课表"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 14

                        Text {
                            text: "新建课表"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: Theme.accent
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    weekPopup.close()
                                    toolbar.openCreateSemester()
                                }
                            }
                        }

                        Text {
                            text: "管理"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    weekPopup.close()
                                    toolbar.openManageSemesters()
                                }
                            }
                        }
                    }
                }

                Flickable {
                    width: parent.width
                    height: 100
                    contentWidth: semesterTiles.width
                    contentHeight: 100
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: semesterTiles
                        spacing: 12

                        Repeater {
                            model: appState.semestersList

                            delegate: Item {
                                required property var modelData
                                readonly property bool selected: !!modelData.isCurrent

                                width: 112
                                height: 100

                                Rectangle {
                                    id: semesterTile
                                    width: 64
                                    height: 64
                                    radius: 12
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: selected ? "#2C2C2E" : "#5B7FB5" }
                                        GradientStop { position: 1.0; color: selected ? "#1F1F21" : "#7A68A5" }
                                    }

                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: selected ? "check" : "calendar-days"
                                        iconSize: selected ? 22 : 18
                                        color: "#FFFFFF"
                                        iconOpacity: selected ? 1.0 : 0.86
                                    }
                                }

                                Text {
                                    anchors.left: parent.left
                                    anchors.top: semesterTile.bottom
                                    anchors.topMargin: 5
                                    width: parent.width
                                    text: modelData.name || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: selected ? Font.DemiBold : Font.Medium
                                    color: selected ? Theme.textPrimary : Theme.textSecondary
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!selected) appState.switchSemester(modelData.id)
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

    // ===== Add menu =====
    MenuPopup {
        id: addMenu
        backdrop: toolbar.backdropItem
        x: toolbar.anchoredMenuX(plusBtn, 292)
        y: plusBtn.mapToItem(toolbar, 0, 0).y + plusBtn.height + 2
        menuWidth: 292
        large: true
        items: [
            { id: "course", label: "添加课程...", icon: "book-open" },
            { id: "event", label: "添加日程...", icon: "calendar-plus" },
            { id: "task", label: "添加待办...", icon: "list-checks" }
        ]
        onTriggered: function(actionId) {
            if (actionId === "course") toolbar.openAddCourse()
            else if (actionId === "task") toolbar.openAddTask()
            else toolbar.openAddCalendarEvent()
        }
    }

    MenuPopup {
        id: importMenu
        backdrop: toolbar.backdropItem
        x: toolbar.anchoredMenuX(importBtn, 270)
        y: importBtn.mapToItem(toolbar, 0, 0).y + importBtn.height + 2
        menuWidth: 270
        items: [
            { id: "backup", label: "从 .classflow 备份包导入...", icon: "archive" },
            { id: "ics", label: "从 .ics 日历文件导入...", icon: "calendar-days" },
            { id: "json", label: "从 AISchedule / WakeUp JSON 导入...", icon: "download" },
            { id: "paste", label: "粘贴教务脚本 JSON 快速导入...", icon: "sticky-note" }
        ]
        onTriggered: function(actionId) {
            if (actionId === "paste") toolbar.openPasteJson()
            else toolbar.openImportFile()
        }
    }

    MenuPopup {
        id: exportMenu
        backdrop: toolbar.backdropItem
        x: toolbar.anchoredMenuX(exportBtn, 250)
        y: exportBtn.mapToItem(toolbar, 0, 0).y + exportBtn.height + 2
        menuWidth: 250
        items: [
            { id: "ics", label: "导出当前课表为日历 (.ics)...", icon: "calendar-days" },
            { id: "backup", label: "导出完整备份包 (.classflow)...", icon: "archive" }
        ]
        onTriggered: function(actionId) {
            if (actionId === "ics") toolbar.openExportIcs()
            else toolbar.openExportBackup()
        }
    }

    // ===== Quick actions grid =====
    Popup {
        id: quickMenu
        property bool contentLoaded: false
        x: parent.width - width - 18
        y: 50
        width: 300
        height: 232
        padding: 0
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: contentLoaded = true

        background: Item {
            Rectangle {
                width: 14
                height: 14
                rotation: 45
                radius: 3
                color: Theme.darkMode ? "#2B2B2D" : "#F2F2F3"
                border.width: 0.75
                border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.55)
                x: parent.width - 57
                y: -6
            }

            GlassPanel {
                anchors.fill: parent
                panelRadius: 14
                shadowBlur: 34
                shadowOffsetY: 12
                panelColor: Theme.darkMode ? "#2B2B2D" : "#F2F2F3"
            }
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }

        contentItem: Item {
            Loader {
                active: quickMenu.contentLoaded
                anchors.fill: parent
                sourceComponent: Item {
                    Grid {
                anchors.centerIn: parent
                columns: 3
                columnSpacing: 12
                rowSpacing: 12

                Repeater {
                    model: [
                        { id: "profiles", label: "上课时间", icon: "clock" },
                        { id: "settings", label: "偏好设置", icon: "sliders-horizontal" },
                        { id: "entities", label: "事项管理", icon: "archive" },
                        { id: "appearance", label: "课表外观", icon: "paintbrush" },
                        { id: "widgets", label: "桌面小组件", icon: "smartphone" },
                        { id: "theme", label: "夜间模式", icon: Theme.darkMode ? "sun" : "moon" }
                    ]

                    delegate: Item {
                        id: quickItem
                        required property var modelData

                        width: 78
                        height: 74

                        Rectangle {
                            id: circle
                            width: 44
                            height: 44
                            radius: 22
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            color: quickMouse.containsMouse
                                   ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.09))
                                   : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.055))
                            Behavior on color { ColorAnimation { duration: 120 } }

                            AppIcon {
                                anchors.centerIn: parent
                                name: modelData.icon
                                iconSize: 18
                                color: Theme.textPrimary
                                iconOpacity: 0.88
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: circle.bottom
                            anchors.topMargin: 7
                            text: modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textPrimary
                            opacity: 0.88
                        }

                        MouseArea {
                            id: quickMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                quickMenu.close()
                                if (modelData.id === "profiles") toolbar.openSectionProfiles()
                                else if (modelData.id === "settings") toolbar.openSettings()
                                else if (modelData.id === "entities") toolbar.openEntityManager()
                                else if (modelData.id === "appearance") toolbar.openAppearance()
                                else if (modelData.id === "widgets") toolbar.openWidgets()
                                else if (modelData.id === "theme") {
                                    appState.updateSettings({ themeMode: Theme.darkMode ? "light" : "dark" })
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
}
