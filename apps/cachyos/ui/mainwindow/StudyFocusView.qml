import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import ClassFlow

/// Study tab: focus clock and Pomodoro statistics, matching macOS StudyFocusView
/// and PomodoroStatisticsView.
Item {
    id: studyRoot

    signal openAddTask()

    readonly property bool popupOpen: targetMenu.opened

    function closePopups() {
        targetMenu.close()
    }

    property int leftInset: 24
    property string selectedSubTab: "focus"
    property bool statsLoaded: selectedSubTab === "stats"
    property int quoteIndex: 0
    readonly property var studyQuotes: [
        "自律给自由，专注致远方。",
        "星光不问赶路人，时光不负有心人。",
        "流水不争先，争的是滔滔不绝。",
        "保持热爱，奔赴山海。",
        "所有努力的痕迹，时间都看得见。"
    ]
    property string taskFilter: "inProgress"
    property string localMode: "pomodoro"
    property int selectedMinutes: 25
    property bool applyingPreferences: false

    Component.onCompleted: {
        applyingPreferences = true
        localMode = settings.preferredFocusMode === "countUp" ? "countup" : "pomodoro"
        selectedMinutes = Math.max(1, Math.min(360, settings.preferredFocusMinutes || 25))
        applyingPreferences = false
    }

    onLocalModeChanged: {
        if (!applyingPreferences) {
            appState.updateSettings({ preferredFocusMode: localMode === "countup" ? "countUp" : "pomodoro" })
        }
    }
    onSelectedMinutesChanged: {
        if (!applyingPreferences) {
            appState.updateSettings({ preferredFocusMinutes: selectedMinutes })
        }
    }
    property string selectedHeatmapDate: ""

    onSelectedSubTabChanged: {
        if (selectedSubTab === "stats") {
            statsLoaded = true
            if (statsUnloadTimer) statsUnloadTimer.stop()
        } else if (statsLoaded && statsUnloadTimer) {
            statsUnloadTimer.restart()
        }
    }

    // Statistics needs a lot of item/graphics resources; release it after the
    // user has spent a couple of minutes back on the focus clock.
    Timer {
        id: statsUnloadTimer
        interval: 120000
        repeat: false
        onTriggered: {
            if (studyRoot.selectedSubTab !== "stats")
                studyRoot.statsLoaded = false
        }
    }

    readonly property var settings: appState.settingsMap
    readonly property var analytics: appState.focusAnalytics
    readonly property var tasks: appState.tasksModel || []

    readonly property string effectiveMode: appState.focusHasSession
                                             ? appState.focusMode
                                             : (localMode === "countup" ? "count_up" : "pomodoro")
    readonly property bool hasSession: appState.focusHasSession
    readonly property bool isRunning: appState.focusIsRunning
    readonly property bool isPaused: appState.focusIsPaused
    readonly property int sessionMinutes: appState.focusTargetMinutes
    readonly property string displayTime: {
        if (hasSession) return appState.focusDisplayTime
        return (selectedMinutes < 10 ? "0" : "") + selectedMinutes + ":00"
    }
    readonly property real ringProgress: {
        if (!hasSession) return 0.0
        if (effectiveMode === "count_up") return 1.0
        return Math.max(0.0, Math.min(1.0, appState.focusProgress))
    }

    readonly property var activeTask: {
        var id = appState.activeTaskId
        if (!id) return null
        for (var i = 0; i < tasks.length; ++i) {
            if (tasks[i].id === id) return tasks[i]
        }
        return null
    }

    readonly property var filteredTasks: {
        var out = []
        for (var i = 0; i < tasks.length; ++i) {
            var t = tasks[i]
            if (taskFilter === "inProgress" && t.isCompleted) continue
            if (taskFilter === "completed" && !t.isCompleted) continue
            out.push(t)
        }
        return out
    }

    readonly property int completedTaskCount: analytics.completedTaskCount || 0
    readonly property int totalTaskCount: analytics.totalTaskCount || 0
    readonly property int completionPercent: totalTaskCount > 0
                                                  ? Math.round(completedTaskCount * 100 / totalTaskCount) : 0

    function startOrPause() {
        if (hasSession) {
            if (isPaused) appState.resumeFocus()
            else appState.pauseFocus()
            return
        }
        var title = activeTask ? activeTask.title : "自由专注"
        var taskId = activeTask ? activeTask.id : ""
        var mode = localMode === "countup" ? "count_up" : "pomodoro"
        var minutes = localMode === "countup" ? 25 : selectedMinutes
        appState.startFocus(mode, minutes, title, taskId)
    }

    function startTask(task) {
        appState.setActiveTask(task.id)
        selectedMinutes = task.targetMinutes && task.targetMinutes > 0 ? task.targetMinutes : 25
        localMode = "pomodoro"
        if (hasSession) appState.resetFocus()
        appState.startFocus("pomodoro", selectedMinutes, task.title, task.id)
    }

    function initHeatmapSelection() {
        var weeks = analytics.heatmapWeeks || []
        for (var w = weeks.length - 1; w >= 0; --w) {
            var days = weeks[w].days || []
            for (var d = 0; d < days.length; ++d) {
                if (days[d].isToday) {
                    selectedHeatmapDate = days[d].dateKey
                    return
                }
            }
        }
        if (weeks.length > 0 && weeks[weeks.length - 1].days.length > 0) {
            var lastDays = weeks[weeks.length - 1].days
            selectedHeatmapDate = lastDays[lastDays.length - 1].dateKey
        }
    }

    Column {
        anchors.fill: parent
        spacing: 0

        // ===== Top segmented sub tabs =====
        Item {
            width: parent.width
            height: 56

            SegmentedControl {
                anchors.left: parent.left
                anchors.leftMargin: studyRoot.leftInset
                anchors.verticalCenter: parent.verticalCenter
                options: [
                    { id: "focus", label: "专注时钟" },
                    { id: "stats", label: "统计与热力图" }
                ]
                currentIndex: studyRoot.selectedSubTab === "focus" ? 0 : 1
                segmentWidth: 108
                segmentHeight: 28
                fontSize: 13
                onActivated: function(index) {
                    studyRoot.selectedSubTab = index === 0 ? "focus" : "stats"
                }
            }
        }

        ScrollView {
            id: studyScroll
            width: parent.width
            height: parent.height - 56
            clip: true
            contentWidth: availableWidth
            contentHeight: studyContent.height
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: SlimScrollBar {}

            Item {
                id: studyContent
                implicitWidth: studyScroll.availableWidth
                implicitHeight: studyRoot.selectedSubTab === "focus"
                                ? focusContent.implicitHeight + 96
                                : (statsLoader.item ? statsLoader.item.implicitHeight + 96 : 460)
                width: studyScroll.availableWidth
                height: implicitHeight

                // ===== Focus clock =====
                Column {
                    id: focusContent
                    visible: studyRoot.selectedSubTab === "focus"
                    x: studyRoot.leftInset
                    y: 4
                    width: studyRoot.width - studyRoot.leftInset * 2
                    spacing: 20

                    Rectangle {
                        width: parent.width
                        height: Math.max(540, focusCardContent.implicitHeight + 48)
                        radius: 16
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
                        border.width: 0.6
                        border.color: Theme.alpha(Theme.textPrimary, 0.09)

                        Column {
                            id: focusCardContent
                            x: 22
                            y: 20
                            width: parent.width - 44
                            spacing: 16

                            // top controls
                            Item {
                                width: parent.width
                                height: 34

                                Rectangle {
                                    id: modeTrack
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    width: modeRow.implicitWidth + 6
                                    height: 32
                                    radius: 16
                                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.60)

                                    Row {
                                        id: modeRow
                                        anchors.centerIn: parent
                                        spacing: 2

                                        Repeater {
                                            model: [
                                                { id: "pomodoro", label: "番茄钟", icon: "timer" },
                                                { id: "countup", label: "正向计时", icon: "alarm-clock" }
                                            ]

                                            delegate: Item {
                                                id: modeItem
                                                required property var modelData
                                                readonly property bool selected: studyRoot.effectiveMode === "count_up"
                                                                                ? modelData.id === "countup"
                                                                                : modelData.id === "pomodoro"

                                                width: modelData.id === "countup" ? 100 : 86
                                                height: 28

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 14
                                                    color: modeItem.selected ? Theme.accent : "transparent"
                                                }

                                                Row {
                                                    anchors.centerIn: parent
                                                    spacing: 5

                                                    AppIcon {
                                                        name: modeItem.modelData.icon
                                                        iconSize: 11
                                                        color: modeItem.selected
                                                               ? (Theme.isLightColor(Theme.accent) ? "#1C1C1E" : "#FFFFFF")
                                                               : Theme.textPrimary
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                    Text {
                                                        text: modeItem.modelData.label
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 13
                                                        font.weight: modeItem.selected ? Font.DemiBold : Font.Medium
                                                        color: modeItem.selected
                                                               ? (Theme.isLightColor(Theme.accent) ? "#1C1C1E" : "#FFFFFF")
                                                               : Theme.textPrimary
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    enabled: !studyRoot.hasSession
                                                    cursorShape: studyRoot.hasSession ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                    onClicked: studyRoot.localMode = modeItem.modelData.id
                                                }
                                            }
                                        }
                                    }
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    spacing: 10

                                    Rectangle {
                                        id: targetButton
                                        width: targetRow.implicitWidth + 24
                                        height: 28
                                        radius: 14
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.70)

                                        Row {
                                            id: targetRow
                                            anchors.centerIn: parent
                                            spacing: 6

                                            AppIcon {
                                                name: "target"
                                                iconSize: 12
                                                color: Theme.accent
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            Text {
                                                text: studyRoot.activeTask
                                                      ? ("目标：" + studyRoot.activeTask.title)
                                                      : "点击关联目标待办..."
                                                font.family: Theme.fontFamily
                                                font.pixelSize: studyRoot.activeTask ? 13 : 12
                                                font.weight: studyRoot.activeTask ? Font.DemiBold : Font.Medium
                                                color: studyRoot.activeTask ? Theme.textPrimary : Theme.textSecondary
                                                elide: Text.ElideRight
                                                width: Math.min(implicitWidth, 260)
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            Rectangle {
                                                visible: studyRoot.activeTask !== null
                                                         && !!(studyRoot.activeTask.courseName || "").length
                                                width: activeCourseTag.implicitWidth + 10
                                                height: 16
                                                radius: 8
                                                color: Theme.alpha(Theme.accent, 0.12)
                                                anchors.verticalCenter: parent.verticalCenter
                                                Text {
                                                    id: activeCourseTag
                                                    anchors.centerIn: parent
                                                    text: studyRoot.activeTask ? (studyRoot.activeTask.courseName || "") : ""
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 9
                                                    font.weight: Font.DemiBold
                                                    color: Theme.accent
                                                }
                                            }

                                            Text {
                                                visible: studyRoot.activeTask !== null
                                                text: (studyRoot.activeTask
                                                       ? (studyRoot.activeTask.totalFocusMinutes + "/" + studyRoot.activeTask.targetMinutes + "m")
                                                       : "")
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 11
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            AppIcon {
                                                name: "chevron-down"
                                                iconSize: 9
                                                color: Theme.textSecondary
                                                iconOpacity: 0.6
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: targetMenu.visible ? targetMenu.close() : targetMenu.open()
                                        }
                                    }

                                    PillButton {
                                        readonly property bool floatingOn: appState.settingsMap.enableFloatingFocusPill === true
                                        text: "悬浮计时"
                                        variant: floatingOn ? "tinted" : "material"
                                        fillColor: floatingOn ? "transparent"
                                                              : Theme.alpha(Theme.textPrimary, 0.10)
                                        iconName: "smartphone"
                                        iconSize: 12
                                        fontSize: 12
                                        horizontalPadding: 10
                                        verticalPadding: 5
                                        colorOverride: floatingOn ? Theme.accent : Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
                                        onClicked: appState.updateSettings({
                                            enableFloatingFocusPill: !(appState.settingsMap.enableFloatingFocusPill === true)
                                        })
                                    }

                                    Rectangle {
                                        width: phaseLabel.implicitWidth + 18
                                        height: 26
                                        radius: 13
                                        color: studyRoot.isRunning ? Theme.alpha(Theme.accent, 0.12)
                                               : (studyRoot.isPaused ? Theme.alpha(Theme.amberAccent, 0.12)
                                                  : Theme.alpha(Theme.textSecondary, 0.12))
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            id: phaseLabel
                                            anchors.centerIn: parent
                                            text: studyRoot.hasSession ? appState.focusPhaseText : "准备就绪"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: studyRoot.isRunning ? Theme.accent
                                                   : (studyRoot.isPaused ? Theme.amberAccent : Theme.textSecondary)
                                        }
                                    }
                                }
                            }

                            // ring (hardware vector Shape avoids per-second 220x220 Canvas FBO repaints)
                            Item {
                                width: parent.width
                                height: 244

                                Shape {
                                    id: ringCanvas
                                    width: 220
                                    height: 220
                                    anchors.centerIn: parent
                                    preferredRendererType: Shape.CurveRenderer

                                    property real progress: studyRoot.ringProgress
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
                                        text: studyRoot.displayTime
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 46
                                        font.weight: Font.Bold
                                        color: Theme.textPrimary
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: {
                                            if (studyRoot.effectiveMode === "count_up")
                                                return studyRoot.isRunning ? "已专注" : "正向计时"
                                            if (studyRoot.isPaused) return "已暂停"
                                            return studyRoot.isRunning ? "剩余时间" : "准备就绪"
                                        }
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: Theme.textSecondary
                                    }
                                }
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: planLabel.implicitWidth + 24
                                height: 26
                                radius: 13
                                color: Theme.alpha(Theme.textPrimary, 0.05)

                                Text {
                                    id: planLabel
                                    anchors.centerIn: parent
                                    text: {
                                        if (studyRoot.hasSession) return appState.focusDetailText
                                        if (studyRoot.effectiveMode === "count_up") {
                                            return studyRoot.activeTask
                                                ? ("目标 " + studyRoot.activeTask.targetMinutes + " 分钟 · 随时可结算")
                                                : "正向心流 · 实时记录专注时长"
                                        }
                                        return "计划专注 " + studyRoot.selectedMinutes + " 分钟"
                                    }
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Theme.textSecondary
                                }
                            }

                            // duration presets
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 8
                                visible: !studyRoot.isRunning && studyRoot.effectiveMode !== "count_up"

                                Repeater {
                                    model: [15, 25, 45, 60]

                                    delegate: PillButton {
                                        required property int modelData
                                        text: modelData + "m"
                                        variant: studyRoot.selectedMinutes === modelData ? "primary" : "material"
                                        fontSize: 12
                                        horizontalPadding: 12
                                        verticalPadding: 5
                                        onClicked: {
                                            if (!studyRoot.hasSession) {
                                                studyRoot.selectedMinutes = modelData
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: 62
                                    height: 28
                                    radius: 14
                                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 3
                                        TextInput {
                                            id: customMinutes
                                            width: 28
                                            text: String(studyRoot.selectedMinutes)
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.textPrimary
                                            horizontalAlignment: TextInput.AlignHCenter
                                            anchors.verticalCenter: parent.verticalCenter
                                            onEditingFinished: {
                                                var value = parseInt(text, 10)
                                                if (!isNaN(value)) studyRoot.selectedMinutes = Math.max(1, Math.min(360, value))
                                                text = String(studyRoot.selectedMinutes)
                                            }
                                        }
                                        Text {
                                            text: "m"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            color: Theme.textSecondary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width - 40
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: studyRoot.studyQuotes[studyRoot.quoteIndex]
                                font.family: "Noto Serif CJK SC"
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.textSecondary
                                opacity: 0.85
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 12

                                PillButton {
                                    text: studyRoot.isRunning ? "暂停专注"
                                          : (studyRoot.hasSession ? "继续专注" : "开始专注")
                                    iconName: studyRoot.isRunning ? "pause" : "play"
                                    iconSize: 13
                                    variant: "primary"
                                    fontSize: 15
                                    horizontalPadding: 32
                                    verticalPadding: 10
                                    onClicked: studyRoot.startOrPause()
                                }

                                PillButton {
                                    visible: studyRoot.hasSession
                                    text: "结算"
                                    variant: "material"
                                    iconName: "check"
                                    iconSize: 12
                                    fontSize: 13
                                    horizontalPadding: 16
                                    verticalPadding: 8
                                    onClicked: appState.stopFocus(true)
                                }

                                GhostIconButton {
                                    visible: studyRoot.hasSession
                                    iconName: "rotate-ccw"
                                    iconSize: 14
                                    buttonSize: 34
                                    tip: "重置当前专注"
                                    onClicked: appState.resetFocus()
                                }
                            }
                        }
                    }

                    // Task list card
                    Rectangle {
                        width: parent.width
                        height: Math.max(170, taskCardContent.implicitHeight + 36)
                        radius: 16
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
                        border.width: 0.6
                        border.color: Theme.alpha(Theme.textPrimary, 0.09)

                        Column {
                            id: taskCardContent
                            x: 18
                            y: 18
                            width: parent.width - 36
                            spacing: 14

                            Item {
                                width: parent.width
                                height: 28

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "待办清单"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                    color: Theme.textPrimary
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10

                                    SegmentedControl {
                                        options: ["进行中", "全部", "已完成"]
                                        currentIndex: studyRoot.taskFilter === "inProgress" ? 0
                                                      : (studyRoot.taskFilter === "all" ? 1 : 2)
                                        segmentWidth: 58
                                        segmentHeight: 24
                                        fontSize: 11
                                        onActivated: function(index) {
                                            studyRoot.taskFilter = index === 0 ? "inProgress" : (index === 1 ? "all" : "completed")
                                        }
                                    }

                                    PillButton {
                                        text: "新建待办"
                                        iconName: "plus"
                                        iconSize: 10
                                        variant: "material"
                                        fontSize: 12
                                        horizontalPadding: 12
                                        verticalPadding: 5
                                        onClicked: studyRoot.openAddTask()
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 9

                                Repeater {
                                    model: studyRoot.filteredTasks

                                    delegate: Rectangle {
                                        id: studyTaskRow
                                        required property var modelData

                                        width: parent.width
                                        height: 56
                                        radius: 11
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.54)

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 10
                                            spacing: 10

                                            Item {
                                                width: 20
                                                height: 20
                                                anchors.verticalCenter: parent.verticalCenter
                                                AppIcon {
                                                    anchors.centerIn: parent
                                                    name: modelData.isCompleted ? "circle-check" : "circle"
                                                    iconSize: 20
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
                                                width: parent.width - 20 - 10 - 10 - 70 - 160
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 3

                                                Row {
                                                    spacing: 6

                                                    Text {
                                                        text: modelData.title || ""
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 14
                                                        font.weight: Font.DemiBold
                                                        color: modelData.isCompleted ? Theme.textSecondary : Theme.textPrimary
                                                        font.strikeout: !!modelData.isCompleted
                                                    }

                                                    Rectangle {
                                                        visible: !!(modelData.courseName || "").length
                                                        width: taskCourseTag.implicitWidth + 12
                                                        height: 16
                                                        radius: 8
                                                        color: Theme.alpha(Theme.accent, 0.12)
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        Text {
                                                            id: taskCourseTag
                                                            anchors.centerIn: parent
                                                            text: modelData.courseName || ""
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 10
                                                            font.weight: Font.DemiBold
                                                            color: Theme.accent
                                                        }
                                                    }

                                                    Rectangle {
                                                        width: taskPriorityTag.implicitWidth + 10
                                                        height: 16
                                                        radius: 8
                                                        color: Theme.alpha(Theme.priorityColor(modelData.priority), 0.12)
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        Text {
                                                            id: taskPriorityTag
                                                            anchors.centerIn: parent
                                                            text: modelData.priority || ""
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 9
                                                            font.weight: Font.DemiBold
                                                            color: Theme.priorityColor(modelData.priority)
                                                        }
                                                    }

                                                    Text {
                                                        visible: !!(modelData.notes || "").length
                                                        text: modelData.notes || ""
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 11
                                                        color: Theme.textSecondary
                                                        elide: Text.ElideRight
                                                        width: 160
                                                    }
                                                }

                                                Row {
                                                    spacing: 8
                                                    Text {
                                                        visible: !!(modelData.dueDate || "").length
                                                        text: "截止 " + (modelData.dueDate || "")
                                                        font.family: Theme.monoFamily
                                                        font.pixelSize: 10
                                                        color: Theme.textSecondary
                                                    }
                                                    Text {
                                                        visible: (modelData.frequency || "none") !== "none"
                                                        text: Theme.frequencyLabel(modelData.frequency)
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 10
                                                        color: Theme.textSecondary
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                width: focusBadge.implicitWidth + 14
                                                height: 22
                                                radius: 11
                                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                                                anchors.verticalCenter: parent.verticalCenter

                                                Row {
                                                    id: focusBadge
                                                    anchors.centerIn: parent
                                                    spacing: 3
                                                    AppIcon {
                                                        name: "clock"
                                                        iconSize: 10
                                                        color: Theme.textSecondary
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                    Text {
                                                        text: (modelData.totalFocusMinutes || 0) + "/"
                                                              + (modelData.targetMinutes || 45) + "m"
                                                        font.family: Theme.monoFamily
                                                        font.pixelSize: 11
                                                        color: Theme.textSecondary
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                }
                                            }

                                            PillButton {
                                                visible: !modelData.isCompleted
                                                text: (appState.activeTaskId === modelData.id && studyRoot.isRunning)
                                                      ? "计时中" : "开始"
                                                iconName: (appState.activeTaskId === modelData.id && studyRoot.isRunning)
                                                         ? "timer" : "play"
                                                iconSize: 9
                                                variant: (appState.activeTaskId === modelData.id && studyRoot.isRunning)
                                                         ? "primary" : "material"
                                                fontSize: 11
                                                horizontalPadding: 10
                                                verticalPadding: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                onClicked: studyRoot.startTask(modelData)
                                            }

                                            GhostIconButton {
                                                iconName: "trash-2"
                                                iconSize: 12
                                                buttonSize: 26
                                                iconColor: Theme.textSecondary
                                                iconOpacity: 0.55
                                                anchors.verticalCenter: parent.verticalCenter
                                                onClicked: appState.deleteTask(modelData.id)
                                            }
                                        }
                                    }
                                }

                                Item {
                                    visible: studyRoot.filteredTasks.length === 0
                                    width: parent.width
                                    height: 110

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 8
                                        AppIcon {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            name: "check"
                                            iconSize: 28
                                            color: Theme.textSecondary
                                            iconOpacity: 0.4
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: studyRoot.taskFilter === "completed"
                                                  ? "暂无已完成待办"
                                                  : "暂无待办任务，点击上方新建添加"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            color: Theme.textSecondary
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Recent focus history
                    Rectangle {
                        visible: (appState.pomodoroRecordsModel || []).length > 0
                        width: parent.width
                        height: Math.max(120, recentContent.implicitHeight + 36)
                        radius: 16
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
                        border.width: 0.6
                        border.color: Theme.alpha(Theme.textPrimary, 0.09)

                        Column {
                            id: recentContent
                            x: 18
                            y: 18
                            width: parent.width - 36
                            spacing: 14

                            Item {
                                width: parent.width
                                height: 22

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "最近专注记录"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                    color: Theme.textPrimary
                                }

                                Text {
                                    anchors.right: clearHistoryButton.visible ? clearHistoryButton.left : parent.right
                                    anchors.rightMargin: clearHistoryButton.visible ? 8 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "共记录 " + (appState.pomodoroRecordsModel || []).length + " 次专注"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                }

                                Item {
                                    id: clearHistoryButton
                                    visible: (appState.pomodoroRecordsModel || []).length > 0
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: clearHistoryLabel.implicitWidth + 8
                                    height: 22

                                    Text {
                                        id: clearHistoryLabel
                                        anchors.centerIn: parent
                                        text: "清空历史"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: Qt.rgba(1, 0.23, 0.19, 0.85)
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: clearFocusHistoryDialog.open()
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 8

                                Repeater {
                                    model: (appState.pomodoroRecordsModel || []).slice(0, 5)

                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool hasCourse: !!(modelData.courseName || "").length
                                        width: parent.width
                                        height: hasCourse ? 46 : 34
                                        radius: 11
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.56)
                                        border.width: 0.5
                                        border.color: Theme.alpha(Theme.textPrimary, 0.05)

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 10

                                            AppIcon {
                                                Layout.alignment: Qt.AlignVCenter
                                                name: "circle-check"
                                                iconSize: 14
                                                color: Theme.accent
                                            }

                                            Column {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                spacing: 2

                                                Text {
                                                    text: modelData.taskTitle || "自由专注"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                    color: Theme.textPrimary
                                                    elide: Text.ElideRight
                                                    width: parent.width
                                                }
                                                Text {
                                                    visible: hasCourse
                                                    text: modelData.courseName || ""
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 10
                                                    color: Theme.textSecondary
                                                    elide: Text.ElideRight
                                                    width: parent.width
                                                }
                                            }

                                            Rectangle {
                                                Layout.alignment: Qt.AlignVCenter
                                                width: modeText.implicitWidth + 12
                                                height: 18
                                                radius: 9
                                                color: Theme.alpha(Theme.textPrimary, Theme.darkMode ? 0.10 : 0.06)

                                                Text {
                                                    id: modeText
                                                    anchors.centerIn: parent
                                                    text: modelData.focusMode || "番茄钟"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 10
                                                    font.weight: Font.Medium
                                                    color: Theme.textSecondary
                                                }
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignVCenter
                                                text: (modelData.durationMinutes || 0) + " 分钟"
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                                color: Theme.textPrimary
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignVCenter
                                                text: modelData.timeText || ""
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 11
                                                color: Theme.textSecondary
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ===== Statistics (lazy-loaded on first switch) =====
                Loader {
                    id: statsLoader
                    active: studyRoot.statsLoaded
                    visible: studyRoot.selectedSubTab === "stats"
                    x: studyRoot.leftInset
                    y: 4
                    width: studyRoot.width - studyRoot.leftInset * 2
                    onLoaded: {
                        if (studyRoot.selectedHeatmapDate === "") studyRoot.initHeatmapSelection()
                    }
                    sourceComponent: StudyStatsPanel {
                        width: statsLoader.width
                        analytics: studyRoot.analytics
                        completedTaskCount: studyRoot.completedTaskCount
                        totalTaskCount: studyRoot.totalTaskCount
                        completionPercent: studyRoot.completionPercent
                        selectedHeatmapDate: studyRoot.selectedHeatmapDate
                    }
                }
            }
        }
    }

    ConfirmDialog {
        id: clearFocusHistoryDialog
        titleText: "清空专注历史"
        messageText: "将清空全部 " + (appState.pomodoroRecordsModel || []).length + " 条专注记录并同步至云端，此操作无法撤销。"
        actions: [
            { text: "确认清空", value: "clear", destructive: true },
            { text: "取消", value: "cancel" }
        ]
        onActionTriggered: function(value) {
            if (value === "clear") appState.clearPomodoroRecords()
        }
    }

    // target task menu
    MenuPopup {
        id: targetMenu
        x: Math.max(12, studyRoot.width - 430)
        y: 96
        menuWidth: 280
        items: {
            var out = [{ id: "free", label: "自由专注 (不绑定任务)", icon: "target" }]
            for (var i = 0; i < tasks.length; ++i) {
                if (!tasks[i].isCompleted) {
                    out.push({ id: "task:" + tasks[i].id, label: tasks[i].title, icon: "list-checks" })
                }
            }
            return out
        }
        onTriggered: function(actionId) {
            if (actionId === "free") {
                appState.setActiveTask("")
            } else if (actionId.indexOf("task:") === 0) {
                appState.setActiveTask(actionId.substring(5))
            }
        }
    }

    Timer {
        interval: 45000
        repeat: true
        running: studyRoot.isRunning
        onTriggered: studyRoot.quoteIndex = (studyRoot.quoteIndex + 1) % studyRoot.studyQuotes.length
    }
}
