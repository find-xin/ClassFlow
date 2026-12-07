import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Unified entity manager matching macOS UnifiedEntityManagerSheet:
/// courses / calendar events / tasks with search, edit and delete actions.
Dialog {
    id: dlg

    width: 560
    height: 600
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    property string selectedTab: "courses"
    property string searchText: ""
    property string pendingDeleteType: ""
    property var pendingDeleteTarget: null
    property bool confirmDeleteOpen: false
    readonly property bool pendingRecurringEvent: pendingDeleteType === "event"
                                                    && pendingDeleteTarget !== null
                                                    && pendingDeleteTarget.frequency !== undefined
                                                    && pendingDeleteTarget.frequency !== "none"

    readonly property var currentCourses: {
        var q = searchText.trim().toLowerCase()
        var list = appState.coursesModel || []
        if (q.length === 0) return list
        if (selectedTab !== "courses") return list
        var out = []
        for (var i = 0; i < list.length; ++i) {
            var c = list[i]
            var match = (c.name || "").toLowerCase().indexOf(q) >= 0
                    || (c.teacher || "").toLowerCase().indexOf(q) >= 0
            if (!match) {
                var scheds = c.schedules || []
                for (var j = 0; j < scheds.length; ++j) {
                    if ((scheds[j].classroom || "").toLowerCase().indexOf(q) >= 0) {
                        match = true
                        break
                    }
                }
            }
            if (match) out.push(c)
        }
        return out
    }

    readonly property var currentEvents: {
        var q = searchText.trim().toLowerCase()
        var list = appState.calendarEventsModel || []
        if (q.length === 0) return list
        if (selectedTab !== "events") return list
        var out = []
        for (var i = 0; i < list.length; ++i) {
            var ev = list[i]
            if ((ev.title || "").toLowerCase().indexOf(q) >= 0
                    || (ev.location || "").toLowerCase().indexOf(q) >= 0
                    || (ev.notes || "").toLowerCase().indexOf(q) >= 0
                    || (ev.frequency || "").toLowerCase().indexOf(q) >= 0) {
                out.push(ev)
            }
        }
        return out
    }

    readonly property var currentTasks: {
        var q = searchText.trim().toLowerCase()
        var list = appState.tasksModel || []
        if (q.length === 0) return list
        if (selectedTab !== "tasks") return list
        var out = []
        for (var i = 0; i < list.length; ++i) {
            var t = list[i]
            if ((t.title || "").toLowerCase().indexOf(q) >= 0
                    || (t.courseName || "").toLowerCase().indexOf(q) >= 0
                    || (t.notes || "").toLowerCase().indexOf(q) >= 0) {
                out.push(t)
            }
        }
        return out
    }

    signal openAddCourse()
    signal openAddEvent()
    signal openAddTask()
    signal requestEditCourse(var course)
    signal requestEditEvent(var event)
    signal requestEditTask(var task)

    function addTitle() {
        if (selectedTab === "courses") return "添加课程"
        if (selectedTab === "events") return "添加日程"
        return "添加待办"
    }

    function placeholderText() {
        if (selectedTab === "courses") return "搜索课程名称、授课教师、教室..."
        if (selectedTab === "events") return "搜索日程标题、地点、频次、备注..."
        return "搜索待办标题、关联课程、备注..."
    }

    function weekSummary(schedule) {
        var type = schedule.weekType || "all"
        var start = schedule.startWeek || 1
        var end = schedule.endWeek || appState.totalWeeks
        if (type === "odd") return start + "-" + end + "周(单)"
        if (type === "even") return start + "-" + end + "周(双)"
        if (type === "custom") {
            var weeks = (schedule.customWeeks || []).slice().sort(function(a, b) { return a - b })
            if (weeks.length === 0) return start + "-" + end + "周"
            var parts = []
            var rangeStart = weeks[0]
            var prev = weeks[0]
            for (var i = 1; i < weeks.length; ++i) {
                if (weeks[i] === prev + 1) {
                    prev = weeks[i]
                } else {
                    parts.push(rangeStart === prev ? String(rangeStart) : (rangeStart + "-" + prev))
                    rangeStart = weeks[i]
                    prev = weeks[i]
                }
            }
            parts.push(rangeStart === prev ? String(rangeStart) : (rangeStart + "-" + prev))
            return parts.join(",") + "周"
        }
        return start + "-" + end + "周"
    }

    function formatTimePart(value) {
        var text = String(value || "")
        if (text.indexOf("T") >= 0) {
            var pieces = text.split("T")
            return pieces[pieces.length - 1].substring(0, 5)
        }
        if (text.indexOf(" ") >= 0) {
            var p = text.split(" ")
            return p[p.length - 1].substring(0, 5)
        }
        return text.substring(0, 5)
    }

    function askDelete(type, target) {
        pendingDeleteType = type
        pendingDeleteTarget = target
        confirmDeleteOpen = true
    }

    background: SheetBackground {}

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            // Header
            Item {
                width: parent.width
                height: 64

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: "事项管理"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "当前学期：" + (appState.currentSemester.name || "未指定")
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    PillButton {
                        text: dlg.addTitle()
                        iconName: "plus"
                        iconSize: 12
                        variant: "coral"
                        fontSize: 13
                        horizontalPadding: 12
                        verticalPadding: 6
                        onClicked: {
                            if (dlg.selectedTab === "courses") dlg.openAddCourse()
                            else if (dlg.selectedTab === "events") dlg.openAddEvent()
                            else dlg.openAddTask()
                        }
                    }

                    Text {
                        text: "完成"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dlg.close()
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Theme.separator
                }
            }

            // Tabs
            Item {
                width: parent.width
                height: 52

                SegmentedControl {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    options: [
                        { id: "courses", label: "课程 (" + dlg.currentCourses.length + ")" },
                        { id: "events", label: "日程 (" + dlg.currentEvents.length + ")" },
                        { id: "tasks", label: "待办 (" + dlg.currentTasks.length + ")" }
                    ]
                    currentIndex: dlg.selectedTab === "courses" ? 0 : (dlg.selectedTab === "events" ? 1 : 2)
                    segmentWidth: (width - 4) / 3
                    segmentHeight: 28
                    fontSize: 12
                    onActivated: function(index) {
                        dlg.selectedTab = index === 0 ? "courses" : (index === 1 ? "events" : "tasks")
                        dlg.searchText = ""
                    }
                }
            }

            // Search
            Item {
                width: parent.width
                height: 48

                SearchField {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    height: 32
                    text: dlg.searchText
                    placeholderText: dlg.placeholderText()
                    onTextEdited: function(value) { dlg.searchText = value }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
            }

            // Lists (virtualized per active tab)
            Item {
                id: listArea
                width: parent.width
                height: parent.height - 64 - 52 - 48 - 1
                clip: true

                // Courses
                ListView {
                    visible: dlg.selectedTab === "courses" && dlg.currentCourses.length > 0
                    x: 20
                    y: 0
                    width: parent.width - 40
                    height: parent.height
                    topMargin: 12
                    bottomMargin: 12
                    spacing: 12
                    cacheBuffer: 240
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: SlimScrollBar {}
                    model: dlg.selectedTab === "courses" ? dlg.currentCourses : []

                    delegate: Rectangle {
                        id: courseCard
                        required property var modelData

                        width: ListView.view.width
                        height: courseContent.implicitHeight + 28
                                radius: 14
                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                                border.width: 0.5
                                border.color: Theme.separator

                                Rectangle {
                                    x: 14
                                    y: 14
                                    width: 5
                                    height: 50
                                    radius: 2.5
                                    color: courseCard.modelData.color || "#5B7FB5"
                                }

                                Column {
                                    id: courseContent
                                    x: 32
                                    y: 14
                                    width: parent.width - 32 - 80
                                    spacing: 5

                                    Row {
                                        spacing: 8

                                        Text {
                                            text: courseCard.modelData.name || ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 15
                                            font.weight: Font.Bold
                                            color: Theme.textPrimary
                                        }

                                        Rectangle {
                                            visible: (courseCard.modelData.credit || 0) > 0
                                            width: creditTag.implicitWidth + 12
                                            height: 17
                                            radius: 8.5
                                            color: Qt.rgba(1, 0.35, 0.37, 0.12)
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                id: creditTag
                                                anchors.centerIn: parent
                                                text: {
                                                    var credit = courseCard.modelData.credit || 0
                                                    return (Math.abs(credit - Math.round(credit)) < 0.001
                                                            ? String(Math.round(credit)) : String(credit)) + " 学分"
                                                }
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: Theme.coralAccent
                                            }
                                        }

                                        Rectangle {
                                            visible: !!(courseCard.modelData.notes || "").length
                                            width: noteTag.implicitWidth + 12
                                            height: 17
                                            radius: 8.5
                                            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                id: noteTag
                                                anchors.centerIn: parent
                                                text: courseCard.modelData.notes || ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 9
                                                color: Theme.textSecondary
                                            }
                                        }
                                    }

                                    Row {
                                        spacing: 8

                                        Row {
                                            spacing: 4
                                            visible: !!(courseCard.modelData.teacher || "").length
                                            AppIcon {
                                                name: "user-round"
                                                iconSize: 11
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            Text {
                                                text: courseCard.modelData.teacher || ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        Text {
                                            text: (courseCard.modelData.scheduleCount || 0) + " 个上课时段"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            color: Theme.textSecondary
                                            opacity: 0.85
                                        }
                                    }

                                    Column {
                                        width: parent.width
                                        spacing: 3

                                        Repeater {
                                            model: courseCard.modelData.schedules || []

                                            delegate: Text {
                                                required property var modelData
                                                width: parent.width
                                                text: Theme.weekdaysLong(modelData.dayOfWeek)
                                                      + " 第" + modelData.startSection + "-" + modelData.endSection + "节 ("
                                                      + dlg.weekSummary(modelData) + ") · @"
                                                      + (modelData.classroom || "")
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 11
                                                color: Theme.textPrimary
                                                opacity: 0.82
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.top: parent.top
                                    anchors.topMargin: 18
                                    spacing: 8

                                    Rectangle {
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                                        AppIcon {
                                            anchors.centerIn: parent
                                            name: "pencil"
                                            iconSize: 13
                                            color: Theme.textSecondary
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.requestEditCourse(courseCard.modelData)
                                        }
                                    }

                                    Rectangle {
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: Qt.rgba(1, 0.23, 0.19, 0.08)
                                        AppIcon {
                                            anchors.centerIn: parent
                                            name: "trash-2"
                                            iconSize: 13
                                            color: Theme.redAccent
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.askDelete("course", courseCard.modelData)
                                        }
                                    }
                                }
                            }
                }

                // Events
                ListView {
                    visible: dlg.selectedTab === "events" && dlg.currentEvents.length > 0
                    x: 20
                    y: 0
                    width: parent.width - 40
                    height: parent.height
                    topMargin: 12
                    bottomMargin: 12
                    spacing: 12
                    cacheBuffer: 240
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: SlimScrollBar {}
                    model: dlg.selectedTab === "events" ? dlg.currentEvents : []

                    delegate: Rectangle {
                        id: eventCard
                        required property var modelData

                        width: ListView.view.width
                        height: eventContent.implicitHeight + 28
                                radius: 14
                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                                border.width: 0.5
                                border.color: Theme.separator

                                Rectangle {
                                    x: 14
                                    y: 14
                                    width: 5
                                    height: 50
                                    radius: 2.5
                                    color: eventCard.modelData.color || "#FF5A5F"
                                }

                                Column {
                                    id: eventContent
                                    x: 32
                                    y: 14
                                    width: parent.width - 32 - 80
                                    spacing: 5

                                    Row {
                                        spacing: 8
                                        Text {
                                            text: eventCard.modelData.title || ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 15
                                            font.weight: Font.Bold
                                            color: Theme.textPrimary
                                        }
                                        Rectangle {
                                            width: freqTag.implicitWidth + 12
                                            height: 17
                                            radius: 8.5
                                            color: Qt.rgba(0.20, 0.78, 0.35, 0.12)
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                id: freqTag
                                                anchors.centerIn: parent
                                                text: Theme.frequencyLabel(eventCard.modelData.frequency)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: Theme.greenAccent
                                            }
                                        }
                                    }

                                    Text {
                                        visible: !!(eventCard.modelData.notes || "").length
                                        width: parent.width
                                        text: eventCard.modelData.notes || ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 3
                                        elide: Text.ElideRight
                                    }

                                    Row {
                                        spacing: 10
                                        AppIcon {
                                            name: "clock"
                                            iconSize: 11
                                            color: Theme.textSecondary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: eventCard.modelData.isAllDay
                                                  ? "全天日程"
                                                  : (dlg.formatTimePart(eventCard.modelData.startTime)
                                                     + " ~ " + dlg.formatTimePart(eventCard.modelData.endTime))
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 11
                                            color: Theme.textSecondary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Row {
                                            spacing: 3
                                            visible: !!(eventCard.modelData.location || "").length
                                            AppIcon {
                                                name: "map-pin"
                                                iconSize: 11
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            Text {
                                                text: eventCard.modelData.location || ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    Text {
                                        text: {
                                            var start = eventCard.modelData.startDate || ""
                                            var end = eventCard.modelData.endRepeatUntil
                                                      || eventCard.modelData.endDate || ""
                                            if (start && end && start !== end) return "日期范围：" + start + " ~ " + end
                                            if (start) return "起始日期：" + start
                                            return end ? ("截止日期：" + end) : ""
                                        }
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        opacity: 0.85
                                    }
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.top: parent.top
                                    anchors.topMargin: 18
                                    spacing: 8

                                    Rectangle {
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                                        AppIcon { anchors.centerIn: parent; name: "pencil"; iconSize: 13; color: Theme.textSecondary }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.requestEditEvent(eventCard.modelData)
                                        }
                                    }

                                    Rectangle {
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: Qt.rgba(1, 0.23, 0.19, 0.08)
                                        AppIcon { anchors.centerIn: parent; name: "trash-2"; iconSize: 13; color: Theme.redAccent }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.askDelete("event", eventCard.modelData)
                                        }
                                    }
                                }
                            }
                }

                // Tasks
                ListView {
                    visible: dlg.selectedTab === "tasks" && dlg.currentTasks.length > 0
                    x: 20
                    y: 0
                    width: parent.width - 40
                    height: parent.height
                    topMargin: 12
                    bottomMargin: 12
                    spacing: 12
                    cacheBuffer: 240
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: SlimScrollBar {}
                    model: dlg.selectedTab === "tasks" ? dlg.currentTasks : []

                    delegate: Rectangle {
                        id: taskCard
                        required property var modelData

                        width: ListView.view.width
                        height: 70
                                radius: 14
                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                                border.width: 0.5
                                border.color: Theme.separator

                                Item {
                                    x: 14
                                    width: 22
                                    height: 22
                                    anchors.verticalCenter: parent.verticalCenter

                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: taskCard.modelData.isCompleted ? "circle-check" : "circle"
                                        iconSize: 19
                                        color: taskCard.modelData.isCompleted ? Theme.tealAccent : Theme.textSecondary
                                        iconOpacity: 0.6
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: appState.toggleTaskCompleted(taskCard.modelData.id)
                                    }
                                }

                                Column {
                                    x: 46
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 46 - 80
                                    spacing: 3

                                    Row {
                                        spacing: 8
                                        Text {
                                            text: taskCard.modelData.title || ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 15
                                            font.weight: Font.Bold
                                            color: taskCard.modelData.isCompleted ? Theme.textSecondary : Theme.textPrimary
                                            font.strikeout: !!taskCard.modelData.isCompleted
                                        }
                                        Rectangle {
                                            visible: !!(taskCard.modelData.courseName || "").length
                                            width: taskCourseTag.implicitWidth + 12
                                            height: 17
                                            radius: 8.5
                                            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                id: taskCourseTag
                                                anchors.centerIn: parent
                                                text: taskCard.modelData.courseName || ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                color: Theme.textSecondary
                                            }
                                        }
                                    }

                                    Row {
                                        spacing: 10
                                        Text {
                                            text: (taskCard.modelData.targetMinutes || 45) + " 分钟 ("
                                                  + (taskCard.modelData.estimatedPomodoros || 0) + " 番茄)"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            color: Theme.textSecondary
                                        }
                                        Text {
                                            visible: !!(taskCard.modelData.dueDate || "").length
                                            text: "截止 " + (taskCard.modelData.dueDate || "")
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 11
                                            color: Theme.textSecondary
                                        }
                                    }
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    Rectangle {
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                                        AppIcon { anchors.centerIn: parent; name: "pencil"; iconSize: 13; color: Theme.textSecondary }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.requestEditTask(taskCard.modelData)
                                        }
                                    }

                                    Rectangle {
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: Qt.rgba(1, 0.23, 0.19, 0.08)
                                        AppIcon { anchors.centerIn: parent; name: "trash-2"; iconSize: 13; color: Theme.redAccent }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.askDelete("task", taskCard.modelData)
                                        }
                                    }
                                }
                            }
                }

                // Empty state
                Item {
                    anchors.fill: parent
                    visible: (dlg.selectedTab === "courses" && dlg.currentCourses.length === 0)
                             || (dlg.selectedTab === "events" && dlg.currentEvents.length === 0)
                             || (dlg.selectedTab === "tasks" && dlg.currentTasks.length === 0)

                            Column {
                                anchors.centerIn: parent
                                spacing: 12

                                AppIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    name: dlg.selectedTab === "courses" ? "book-open"
                                          : (dlg.selectedTab === "events" ? "calendar-days" : "list-checks")
                                    iconSize: 42
                                    color: Theme.textSecondary
                                    iconOpacity: 0.4
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: {
                                        var isSearch = dlg.searchText.trim().length > 0
                                        if (dlg.selectedTab === "courses") return isSearch ? "未找到匹配的课程" : "当前学期尚未添加任何课程"
                                        if (dlg.selectedTab === "events") return isSearch ? "未找到匹配的日程" : "当前学期尚未添加任何日程"
                                        return isSearch ? "未找到匹配的待办" : "当前学期尚未添加任何待办"
                                    }
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    color: Theme.textSecondary
                                }
                            }
                }
            }
        }
    }

    // Delete confirmation
    Popup {
        id: confirmPopup
        width: 360
        height: dlg.pendingRecurringEvent ? 276 : 178
        modal: true
        focus: true
        padding: 0
        anchors.centerIn: Overlay.overlay
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }
        closePolicy: Popup.CloseOnEscape
        visible: dlg.confirmDeleteOpen
        onClosed: dlg.confirmDeleteOpen = false

        background: SheetBackground {}

        contentItem: Item {
            implicitWidth: confirmPopup.width
            implicitHeight: confirmPopup.height

            Column {
                x: 20
                y: 18
                width: parent.width - 40
                spacing: 10

                Text {
                    text: dlg.pendingDeleteType === "course" ? "删除课程"
                          : (dlg.pendingDeleteType === "event" ? "删除日程" : "删除待办")
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Text {
                    width: parent.width
                    text: {
                        var title = dlg.pendingDeleteTarget ? (dlg.pendingDeleteTarget.name
                                   || dlg.pendingDeleteTarget.title || "") : ""
                        if (dlg.pendingDeleteType === "course") return "确定要删除「" + title + "」及其所有上课时段吗？此操作无法撤销。"
                        if (dlg.pendingDeleteType === "event") {
                            return dlg.pendingRecurringEvent
                                    ? "「" + title + "」是重复日程，请选择删除范围。"
                                    : "确定要删除「" + title + "」吗？此操作无法撤销。"
                        }
                        return "确定要删除待办「" + title + "」吗？"
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                }

                Column {
                    visible: dlg.pendingRecurringEvent
                    width: parent.width
                    spacing: 6

                    PillButton {
                        width: parent.width
                        text: "仅删除本次日程"
                        variant: "material"
                        fontSize: 11
                        onClicked: {
                            appState.deleteCalendarEvent(dlg.pendingDeleteTarget.id, "thisOnly", appState.todayDate)
                            dlg.confirmDeleteOpen = false
                        }
                    }
                    PillButton {
                        width: parent.width
                        text: "删除本次及以后的所有日程"
                        variant: "material"
                        fontSize: 11
                        onClicked: {
                            appState.deleteCalendarEvent(dlg.pendingDeleteTarget.id, "thisAndFuture", appState.todayDate)
                            dlg.confirmDeleteOpen = false
                        }
                    }
                    PillButton {
                        width: parent.width
                        text: "彻底删除所有重复日程"
                        variant: "danger"
                        fontSize: 11
                        onClicked: {
                            appState.deleteCalendarEvent(dlg.pendingDeleteTarget.id, "all", "")
                            dlg.confirmDeleteOpen = false
                        }
                    }
                    PillButton {
                        width: parent.width
                        text: "取消"
                        variant: "plain"
                        fontSize: 11
                        onClicked: dlg.confirmDeleteOpen = false
                    }
                }

                Row {
                    visible: !dlg.pendingRecurringEvent
                    width: parent.width
                    spacing: 8

                    Item { width: parent.width - 190; height: 1 }

                    PillButton {
                        text: "取消"
                        variant: "material"
                        fontSize: 12
                        onClicked: {
                            dlg.confirmDeleteOpen = false
                        }
                    }

                    PillButton {
                        text: "确认删除"
                        variant: "coral"
                        fontSize: 12
                        onClicked: {
                            if (dlg.pendingDeleteType === "course") {
                                appState.deleteCourse(dlg.pendingDeleteTarget.id)
                            } else if (dlg.pendingDeleteType === "event") {
                                appState.deleteCalendarEvent(dlg.pendingDeleteTarget.id, "all", "")
                            } else if (dlg.pendingDeleteType === "task") {
                                appState.deleteTask(dlg.pendingDeleteTarget.id)
                            }
                            dlg.confirmDeleteOpen = false
                        }
                    }
                }
            }
        }
    }
}
