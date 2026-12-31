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

    readonly property bool popupOpen: targetMenu.opened || customTargetDialog.opened

    function closePopups() {
        targetMenu.close()
        customTargetDialog.close()
    }

    property int leftInset: 24
    property bool pageActive: true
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
        localMode = (settings.preferredFocusMode === "count_up" || settings.preferredFocusMode === "countUp") ? "countup" : "pomodoro"
        selectedMinutes = Math.max(1, Math.min(360, settings.preferredFocusMinutes || 25))
        applyingPreferences = false
    }

    onLocalModeChanged: {
        if (!applyingPreferences) {
            appState.updateSettings({ preferredFocusMode: localMode === "countup" ? "count_up" : "pomodoro" })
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
            if (studyRoot.selectedSubTab !== "stats" && studyRoot.statsLoaded) {
                studyRoot.statsLoaded = false
                ProcessMemory.scheduleCleanup()
            }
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
            ScrollBar.vertical: SlimScrollBar { autoHide: true }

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

                    StudyFocusClock {
                        width: parent.width
                        effectiveMode: studyRoot.effectiveMode
                        hasSession: studyRoot.hasSession
                        isRunning: studyRoot.isRunning
                        isPaused: studyRoot.isPaused
                        activeTask: studyRoot.activeTask
                        selectedMinutes: studyRoot.selectedMinutes
                        displayTime: studyRoot.displayTime
                        ringProgress: studyRoot.ringProgress
                        focusDetailText: appState.focusDetailText
                        focusPhaseText: appState.focusPhaseText
                        quoteText: studyRoot.studyQuotes[studyRoot.quoteIndex]
                        floatingOn: appState.settingsMap.enableFloatingFocusPill === true
                        onModeSelected: function(mode) { studyRoot.localMode = mode }
                        onMinutesSelected: function(minutes) { studyRoot.selectedMinutes = minutes }
                        onTargetMenuRequested: targetMenu.visible ? targetMenu.close() : targetMenu.open()
                        onFloatingToggled: appState.updateSettings({
                            enableFloatingFocusPill: !(appState.settingsMap.enableFloatingFocusPill === true)
                        })
                        onStartOrPauseRequested: studyRoot.startOrPause()
                        onStopRequested: appState.stopFocus(true)
                        onResetRequested: appState.resetFocus()
                    }

                    StudyTaskListCard {
                        width: parent.width
                        tasks: studyRoot.filteredTasks
                        taskFilter: studyRoot.taskFilter
                        isRunning: studyRoot.isRunning
                        onFilterChanged: function(filter) { studyRoot.taskFilter = filter }
                        onAddTaskRequested: studyRoot.openAddTask()
                        onStartTaskRequested: function(task) { studyRoot.startTask(task) }
                    }

                    StudyRecentRecordsCard {
                        width: parent.width
                        onClearHistoryRequested: clearFocusHistoryDialog.open()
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
        messageText: "将清空全部 " + appState.totalPomodoroRecordCount + " 条专注记录并同步至云端，此操作无法撤销。"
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
            var out = [
                { id: "free", label: "自由专注 (不绑定任务)", icon: "target" },
                { separator: true },
                { id: "custom", label: "自定义目标…", icon: "pencil" },
                { separator: true }
            ]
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
            } else if (actionId === "custom") {
                customTargetDialog.openForInput()
            } else if (actionId.indexOf("task:") === 0) {
                appState.setActiveTask(actionId.substring(5))
            }
        }
    }

    Dialog {
        id: customTargetDialog
        width: 360
        padding: 0
        modal: true
        closePolicy: Popup.CloseOnEscape
        anchors.centerIn: Overlay.overlay
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

        property string targetText: ""

        function openForInput() {
            targetText = ""
            open()
            Qt.callLater(function() { targetInput.focusInput() })
        }

        function submit() {
            var title = targetText.trim()
            if (title.length === 0) return
            if (appState.setFocusTargetTitle(title).length > 0) close()
        }

        background: SheetBackground { sheetColor: Theme.windowBg }

        contentItem: Column {
            width: customTargetDialog.availableWidth
            spacing: 0

            EditorSheetHeader {
                width: parent.width
                title: "自定义专注目标"
                confirmText: "确定"
                confirmEnabled: customTargetDialog.targetText.trim().length > 0
                onCanceled: customTargetDialog.close()
                onConfirmed: customTargetDialog.submit()
            }

            Column {
                x: 20
                width: parent.width - 40
                topPadding: 16
                bottomPadding: 16
                spacing: 10

                Text {
                    width: parent.width
                    text: "输入目标名称；确认后会设为番茄钟 / 正向计时的当前目标，并保存为待办。"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                    lineHeight: 1.25
                }

                ValueField {
                    id: targetInput
                    width: parent.width
                    text: customTargetDialog.targetText
                    placeholderText: "例如：高数复习、背单词"
                    showClearButton: true
                    onTextEdited: function(value) { customTargetDialog.targetText = value }
                    onAccepted: customTargetDialog.submit()
                }
            }
        }
    }

    Timer {
        interval: 45000
        repeat: true
        running: studyRoot.isRunning && studyRoot.pageActive
                 && studyRoot.selectedSubTab === "focus"
        onTriggered: studyRoot.quoteIndex = (studyRoot.quoteIndex + 1) % studyRoot.studyQuotes.length
    }
}
