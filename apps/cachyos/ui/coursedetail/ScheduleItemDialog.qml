import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import ClassFlow

/// Combined event / study-task editor matching macOS ScheduleItemCreateSheet:
/// inset form rows, weekday chips, duration chips and repeat controls.
Dialog {
    id: dlg

    width: 480
    height: 580
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    property string mode: "event" // event | task
    property bool standaloneTask: false
    property bool isEdit: false
    property string entityId: ""

    // Event fields
    property string eTitle: ""
    property string eColor: "#FF5A5F"
    property string eStartDate: appState.todayDate
    property string eEndDate: appState.todayDate
    property bool eAllDay: false
    property string eTimeMode: "sections"
    property int eStartSection: 1
    property int eEndSection: 2
    property string eStartTime: "09:00"
    property string eEndTime: "10:00"
    property string eFrequency: "none"
    property var eCustomDays: []
    property var eCustomWeeks: []
    property string eEndRepeatType: "never"
    property string eEndRepeatUntil: ""
    property int eEndRepeatCount: 10
    property int eAlertMinutes: 15
    property int eExcludedCount: 0
    property string eLocation: ""
    property string eNotes: ""
    property var cachedEventTitles: []
    property var cachedLocations: []
    property var cachedTaskTitles: []

    onOpened: refreshSuggestionCaches()

    // Task fields
    property string tTitle: ""
    property string tCourseId: ""
    property string tCourseName: ""
    property string tNotes: ""
    property int tTargetMinutes: 45
    property string tPriority: "日常重要"
    property bool tHasStartDate: false
    property string tStartDate: appState.todayDate
    property bool tHasDueDate: false
    property string tDueDate: appState.todayDate
    property string tFrequency: "none"
    property var tCustomDays: []
    property var tCustomWeeks: []
    property string tEndRepeatType: "never"
    property string tEndRepeatUntil: ""
    property int tEndRepeatCount: 10
    property int tDurationPreset: 45

    readonly property int totalSections: Math.max(12, appState.sectionsModel.length)
    readonly property bool isEvent: mode === "event"

    function resetEvent() {
        eTitle = ""
        eColor = "#FF5A5F"
        eStartDate = appState.todayDate
        eEndDate = appState.todayDate
        eAllDay = false
        eTimeMode = "sections"
        eStartSection = 1
        eEndSection = 2
        eStartTime = "09:00"
        eEndTime = "10:00"
        eFrequency = "none"
        eCustomDays = []
        eCustomWeeks = dlg.weekRange(1, appState.totalWeeks)
        eEndRepeatType = "never"
        eEndRepeatUntil = ""
        eEndRepeatCount = 10
        var reminder = appState.settingsMap.calendarReminderMinutes
        eAlertMinutes = reminder !== undefined ? reminder : 15
        eExcludedCount = 0
        eLocation = ""
        eNotes = ""
    }

    function openNewEvent() {
        mode = "event"
        standaloneTask = false
        isEdit = false
        entityId = ""
        resetEvent()
        open()
    }

    function openNewTask() {
        mode = "task"
        standaloneTask = false
        isEdit = false
        entityId = ""
        tTitle = ""
        tCourseId = ""
        tCourseName = ""
        tNotes = ""
        tTargetMinutes = 45
        tDurationPreset = 45
        tPriority = "日常重要"
        tHasStartDate = false
        tStartDate = appState.todayDate
        tHasDueDate = false
        tDueDate = appState.todayDate
        tFrequency = "none"
        tCustomDays = [1, 2, 3, 4, 5]
        tCustomWeeks = weekRange(1, appState.totalWeeks)
        tEndRepeatType = "never"
        tEndRepeatUntil = ""
        tEndRepeatCount = 10
        open()
    }

    function openNewTaskStandalone() {
        openNewTask()
        standaloneTask = true
        mode = "task"
    }

    function openEditEvent(eventId) {
        mode = "event"
        isEdit = true
        entityId = eventId
        var list = appState.calendarEventsModel || []
        for (var i = 0; i < list.length; ++i) {
            var ev = list[i]
            if (ev.id !== eventId) continue
            eTitle = ev.title || ""
            eColor = ev.color || "#FF5A5F"
            eStartDate = ev.startDate || appState.todayDate
            eEndDate = ev.endDate || eStartDate
            eAllDay = !!ev.isAllDay
            eTimeMode = ev.timeMode || "time"
            eStartSection = ev.startSection > 0 ? ev.startSection : 1
            eEndSection = Math.max(eStartSection, ev.endSection > 0 ? ev.endSection : 2)
            eStartTime = ev.startTime || "09:00"
            eEndTime = ev.endTime || "10:00"
            eFrequency = ev.frequency || "none"
            eCustomDays = (ev.customDaysOfWeek || []).slice()
            var weeks = (ev.customWeeks || []).slice()
            eCustomWeeks = weeks.length > 0 ? weeks : dlg.weekRange(1, appState.totalWeeks)
            eEndRepeatType = ev.endRepeatType || "never"
            eEndRepeatUntil = ev.endRepeatUntil || ""
            eEndRepeatCount = ev.endRepeatCount > 0 ? ev.endRepeatCount : 10
            eAlertMinutes = ev.alertMinutesBefore !== undefined ? ev.alertMinutesBefore : -1
            eExcludedCount = ev.excludedCount || 0
            eLocation = ev.location || ""
            eNotes = ev.notes || ""
            break
        }
        open()
    }

    function openEditTask(task) {
        mode = "task"
        isEdit = true
        entityId = task.id || ""
        tTitle = task.title || ""
        tCourseId = task.courseId || ""
        tCourseName = task.courseName || ""
        tNotes = task.notes || ""
        tTargetMinutes = task.targetMinutes || 45
        tDurationPreset = tTargetMinutes
        tPriority = task.priority || "日常重要"
        tHasStartDate = !!(task.startDate || "").length
        tStartDate = task.startDate || appState.todayDate
        tHasDueDate = !!(task.dueDate || "").length
        tDueDate = task.dueDate || appState.todayDate
        tFrequency = task.frequency || "none"
        tCustomDays = (task.customDaysOfWeek || []).slice()
        var weeks = (task.customWeeks || []).slice()
        tCustomWeeks = weeks.length > 0 ? weeks : weekRange(1, appState.totalWeeks)
        tEndRepeatType = task.endRepeatType || "never"
        tEndRepeatUntil = task.endRepeatUntil || ""
        tEndRepeatCount = task.endRepeatCount > 0 ? task.endRepeatCount : 10
        open()
    }

    function refreshSuggestionCaches() {
        cachedEventTitles = eventTitleSuggestions()
        cachedLocations = locationSuggestions()
        cachedTaskTitles = taskTitleSuggestions()
    }

    function openEventColorPicker() {
        if (!eventColorPickerLoader.active) eventColorPickerLoader.active = true
        if (eventColorPickerLoader.item) {
            eventColorPickerLoader.item.color = dlg.eColor
            eventColorPickerLoader.item.open()
        }
    }

    function eventTitleSuggestions() {
        var out = []
        var events = appState.calendarEventsModel || []
        for (var i = 0; i < events.length; ++i) out.push(events[i].title || "")
        out.push("学院例会", "期中考试", "小组讨论")
        return out
    }

    function locationSuggestions() {
        var out = []
        var courses = appState.coursesModel || []
        for (var i = 0; i < courses.length; ++i) {
            var schedules = courses[i].schedules || []
            for (var s = 0; s < schedules.length; ++s) out.push(schedules[s].classroom || "")
        }
        out.push("线上会议", "图书馆研讨间")
        return out
    }

    function taskTitleSuggestions() {
        var out = []
        var tasks = appState.tasksModel || []
        for (var i = 0; i < tasks.length; ++i) out.push(tasks[i].title || "")
        var courses = appState.coursesModel || []
        for (var c = 0; c < courses.length; ++c) out.push((courses[c].name || "") + " 复习")
        return out
    }

    function shiftDate(dateText, delta) {
        var parts = String(dateText || "").split("-")
        if (parts.length !== 3) return dateText
        var date = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10))
        if (isNaN(date.getTime())) return dateText
        date.setDate(date.getDate() + delta)
        var y = date.getFullYear()
        var m = ("0" + (date.getMonth() + 1)).slice(-2)
        var d = ("0" + date.getDate()).slice(-2)
        return y + "-" + m + "-" + d
    }

    function sectionOptions(fromSection) {
        var out = []
        var sections = appState.effectiveSectionsModel || []
        var start = fromSection !== undefined && fromSection > 0 ? fromSection : 1
        for (var i = 0; i < sections.length; ++i) {
            var sec = sections[i]
            if (sec.number < start) continue
            out.push("第 " + sec.number + " 节 (" + (sec.startTime || "") + ")")
        }
        return out
    }

    function weekRange(start, end) {
        var out = []
        for (var w = start; w <= end; ++w) out.push(w)
        return out
    }

    function save() {
        if (mode === "event") {
            if (eTitle.trim().length === 0) return
            var recurring = eFrequency !== "none"
            var payload = {
                title: eTitle,
                color: eColor,
                startDate: eStartDate,
                endDate: (eFrequency === "none" && eAllDay) ? eEndDate : "",
                isAllDay: eAllDay,
                timeMode: eTimeMode,
                startSection: eStartSection,
                endSection: Math.max(eStartSection, eEndSection),
                startTime: eStartTime,
                endTime: eEndTime,
                frequency: eFrequency,
                customDaysOfWeek: eFrequency === "customDays" ? eCustomDays : [],
                customWeeks: eFrequency === "customWeeks" ? eCustomWeeks : [],
                endRepeatType: recurring ? eEndRepeatType : "never",
                endRepeatUntil: (recurring && eEndRepeatType === "untilDate") ? eEndRepeatUntil : "",
                endRepeatCount: (recurring && eEndRepeatType === "count") ? Math.max(1, eEndRepeatCount) : 0,
                alertMinutesBefore: eAlertMinutes,
                location: eLocation,
                notes: eNotes
            }
            var ok = isEdit ? appState.updateCalendarEvent(entityId, payload)
                            : (appState.addCalendarEvent(payload).length > 0)
            if (ok) close()
            return
        }
        if (tTitle.trim().length === 0) return
        var taskPayload = {
            title: tTitle,
            courseId: tCourseId,
            courseName: tCourseName,
            notes: tNotes,
            targetMinutes: tTargetMinutes,
            estimatedPomodoros: Math.max(1, Math.round(tTargetMinutes / 25)),
            priority: tPriority,
            startDate: tHasStartDate ? tStartDate : "",
            dueDate: tHasDueDate ? tDueDate : "",
            frequency: tFrequency,
            customDaysOfWeek: tFrequency === "customDays" ? tCustomDays : [],
            customWeeks: tFrequency === "customWeeks" ? tCustomWeeks : [],
            endRepeatType: tEndRepeatType,
            endRepeatUntil: tEndRepeatType === "untilDate" ? tEndRepeatUntil : "",
            endRepeatCount: tEndRepeatType === "count" ? tEndRepeatCount : 0
        }
        var taskOk = isEdit ? appState.updateTask(entityId, taskPayload)
                            : (appState.addTask(taskPayload).length > 0)
        if (taskOk) close()
    }

    background: SheetBackground {}

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: parent.forceActiveFocus()
        }

        Column {
            anchors.fill: parent
            spacing: 0

            Item {
                width: parent.width
                height: 56

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "取消"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    color: Theme.textSecondary
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.close()
                    }
                }

                Text {
                    visible: dlg.isEdit
                    anchors.centerIn: parent
                    text: dlg.mode === "event" ? "编辑日程" : "编辑待办"
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Text {
                    visible: !dlg.isEdit && dlg.standaloneTask
                    anchors.centerIn: parent
                    text: "新建专注待办"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                SegmentedControl {
                    visible: !dlg.isEdit && !dlg.standaloneTask
                    anchors.centerIn: parent
                    options: ["日程", "待办"]
                    currentIndex: dlg.mode === "event" ? 0 : 1
                    segmentWidth: 68
                    segmentHeight: 26
                    fontSize: 12
                    onActivated: function(index) { dlg.mode = index === 0 ? "event" : "task" }
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: dlg.isEdit ? "保存" : (dlg.mode === "task" ? "创建" : "添加")
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: (mode === "event" ? eTitle : tTitle).trim().length > 0 ? Theme.accent : Theme.textSecondary
                    opacity: (mode === "event" ? eTitle : tTitle).trim().length > 0 ? 1.0 : 0.4
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.save()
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

            ScrollView {
                id: formScroll
                width: parent.width
                height: parent.height - 56
                clip: true
                background: Rectangle {
                    color: Theme.darkMode ? "#15161A" : "#F2F2F7"
                }
                contentWidth: availableWidth
                contentHeight: formColumn.implicitHeight + 28
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar {}

                Item {
                    implicitWidth: formScroll.availableWidth
                    implicitHeight: formColumn.implicitHeight + 28
                    width: formScroll.availableWidth
                    height: formColumn.implicitHeight + 28

                    Rectangle {
                        x: formColumn.x - 12
                        y: formColumn.y - 8
                        width: formColumn.width + 24
                        height: formColumn.implicitHeight + 16
                        radius: 12
                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                        border.width: 0.5
                        border.color: Theme.separator
                    }

                    Column {
                        id: formColumn
                        x: 20
                        y: 12
                        width: parent.width - 40
                        spacing: 0

                        // ================= Event =================
                        Column {
                            visible: dlg.mode === "event"
                            width: parent.width
                            spacing: 0

                            Item {
                                width: parent.width
                                height: 46
                                ValueField {
                                    id: eventTitleField
                                    anchors.left: parent.left
                                    anchors.right: colorDot.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    variant: "plain"
                                    fontSize: 15
                                    text: dlg.eTitle
                                    placeholderText: "日程标题（如：学院例会 / 期中考试）"
                                    showClearButton: true
                                    suggestions: dlg.cachedEventTitles
                                    onTextEdited: function(value) { dlg.eTitle = value }
                                }

                                Rectangle {
                                    id: colorDot
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: dlg.eColor
                                }
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Theme.separator
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "标记颜色"
                                controlWidth: 270
                                Column {
                                    width: parent.width
                                    Row {
                                        spacing: 9
                                        Repeater {
                                            model: Theme.pastelPalette.slice(0, 9)
                                            delegate: Item {
                                                required property string modelData
                                                readonly property bool chosen: Theme.normalizedHex(dlg.eColor) === Theme.normalizedHex(modelData)
                                                width: 20
                                                height: 20
                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 10
                                                    color: modelData
                                                    border.width: chosen ? 2.5 : 0
                                                    border.color: "#FFFFFF"
                                                }
                                                Rectangle {
                                                    visible: parent.chosen
                                                    anchors.fill: parent
                                                    anchors.margins: -3
                                                    radius: width / 2
                                                    color: "transparent"
                                                    border.width: 1
                                                    border.color: Qt.rgba(0, 0, 0, 0.30)
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: dlg.eColor = modelData
                                                }
                                            }
                                        }
                                        Item {
                                            width: 20
                                            height: 20
                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 10
                                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                                                border.width: 1
                                                border.color: Theme.separator
                                                AppIcon {
                                                    anchors.centerIn: parent
                                                    name: "plus"
                                                    iconSize: 12
                                                    color: Theme.textSecondary
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: dlg.openEventColorPicker()
                                            }
                                        }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: dlg.eFrequency === "none" ? "日期" : "起始日期"
                                Row {
                                    width: parent.width
                                    spacing: 10
                                    DatePickerField {
                                        id: startDateField
                                        width: 172
                                        plain: true
                                        date: dlg.eStartDate
                                        onDateSelected: function(isoDate) { dlg.eStartDate = isoDate }
                                    }
                                    Item { width: parent.width - 300; height: 1 }
                                    Rectangle {
                                        width: 17
                                        height: 17
                                        radius: 4
                                        color: dlg.eAllDay ? Theme.accent : "transparent"
                                        border.width: 1.5
                                        border.color: dlg.eAllDay ? Theme.accent : Qt.rgba(0, 0, 0, 0.25)
                                        anchors.verticalCenter: parent.verticalCenter
                                        AppIcon {
                                            visible: dlg.eAllDay
                                            anchors.centerIn: parent
                                            name: "check"
                                            iconSize: 11
                                            color: "#FFFFFF"
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.eAllDay = !dlg.eAllDay
                                        }
                                    }
                                    Text {
                                        text: "全天日程"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        color: Theme.textPrimary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: dlg.eAllDay
                                label: "结束日期"
                                Row {
                                    width: parent.width
                                    spacing: 6
                                    DatePickerField {
                                        width: 172
                                        plain: true
                                        date: dlg.eEndDate
                                        onDateSelected: function(isoDate) { dlg.eEndDate = isoDate }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: !dlg.eAllDay
                                label: "时间模式"

                                Item {
                                    width: parent.width
                                    height: 28

                                    SegmentedControl {
                                        anchors.right: parent.right
                                        width: 178
                                        options: ["按作息节次", "按具体时间"]
                                        currentIndex: dlg.eTimeMode === "time" ? 1 : 0
                                        segmentWidth: 86
                                        segmentHeight: 26
                                        fontSize: 11
                                        onActivated: function(index) {
                                            dlg.eTimeMode = index === 1 ? "time" : "sections"
                                        }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: !dlg.eAllDay && dlg.eTimeMode !== "time"
                                label: "节次范围"
                                Row {
                                    width: parent.width
                                    spacing: 8
                                    SelectField {
                                        width: 142
                                        options: dlg.sectionOptions(1)
                                        currentIndex: Math.max(0, dlg.eStartSection - 1)
                                        onActivated: function(index) {
                                            dlg.eStartSection = index + 1
                                            if (dlg.eEndSection < dlg.eStartSection) dlg.eEndSection = dlg.eStartSection
                                        }
                                    }
                                    Text {
                                        text: "至"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    SelectField {
                                        width: 142
                                        options: dlg.sectionOptions(dlg.eStartSection)
                                        currentIndex: Math.max(0, dlg.eEndSection - dlg.eStartSection)
                                        onActivated: function(index) { dlg.eEndSection = dlg.eStartSection + index }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: !dlg.eAllDay && dlg.eTimeMode === "time"
                                label: "单次起止时间"
                                Row {
                                    width: parent.width
                                    spacing: 8
                                    ValueField {
                                        width: 88
                                        mono: true
                                        text: dlg.eStartTime
                                        placeholderText: "09:00"
                                        onTextEdited: function(value) { dlg.eStartTime = value }
                                    }
                                    Text {
                                        text: "至"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    ValueField {
                                        width: 88
                                        mono: true
                                        text: dlg.eEndTime
                                        placeholderText: "10:00"
                                        onTextEdited: function(value) { dlg.eEndTime = value }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "重复频次"
                                SelectField {
                                    width: parent.width
                                    options: [
                                        { id: "none", label: "不重复" },
                                        { id: "daily", label: "每天" },
                                        { id: "workdays", label: "工作日（周一至周五）" },
                                        { id: "weekends", label: "周末（周六日）" },
                                        { id: "weekly", label: "每周" },
                                        { id: "biweekly", label: "每两周" },
                                        { id: "monthly", label: "每月" },
                                        { id: "customDays", label: "自定义每周某几天" },
                                        { id: "customWeeks", label: "按周次重复" }
                                    ]
                                    currentIndex: {
                                        var ids = ["none", "daily", "workdays", "weekends", "weekly", "biweekly", "monthly", "customDays", "customWeeks"]
                                        var pos = ids.indexOf(dlg.eFrequency)
                                        return pos >= 0 ? pos : 0
                                    }
                                    onActivated: function(index) {
                                        dlg.eFrequency = ["none", "daily", "workdays", "weekends", "weekly", "biweekly", "monthly", "customDays", "customWeeks"][index]
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: dlg.eFrequency === "customDays" || dlg.eFrequency === "weekly" || dlg.eFrequency === "biweekly"
                                label: "生效星期"
                                WeekdayChipPicker {
                                    width: parent.width
                                    selectedDays: dlg.eCustomDays
                                    onDaysToggled: function(nextDays) { dlg.eCustomDays = nextDays }
                                }
                            }

                            Item {
                                width: parent.width
                                height: visible ? weekPicker.implicitHeight + 30 : 0
                                visible: dlg.eFrequency === "customWeeks"

                                Column {
                                    id: weekPicker
                                    width: parent.width
                                    spacing: 8
                                    topPadding: 4

                                    Text {
                                        text: "重复周次"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                    }

                                    WeekMatrixPicker {
                                        width: parent.width
                                        selectedWeeks: dlg.eCustomWeeks
                                        accentColor: dlg.eColor
                                        onPresetSelected: function(_preset, nextWeeks) { dlg.eCustomWeeks = nextWeeks }
                                        onWeekToggled: function(_week, nextWeeks) { dlg.eCustomWeeks = nextWeeks }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: dlg.eFrequency !== "none"
                                label: "重复终止条件"
                                Row {
                                    width: parent.width
                                    spacing: 8
                                    SelectField {
                                        width: 190
                                        options: ["从不终止（一直重复）", "按日期终止", "按次数终止"]
                                        currentIndex: dlg.eEndRepeatType === "untilDate" ? 1 : (dlg.eEndRepeatType === "count" ? 2 : 0)
                                        onActivated: function(index) {
                                            dlg.eEndRepeatType = index === 1 ? "untilDate" : (index === 2 ? "count" : "never")
                                        }
                                    }
                                    DatePickerField {
                                        visible: dlg.eEndRepeatType === "untilDate"
                                        width: 158
                                        date: dlg.eEndRepeatUntil.length > 0 ? dlg.eEndRepeatUntil : dlg.eStartDate
                                        onDateSelected: function(isoDate) { dlg.eEndRepeatUntil = isoDate }
                                    }
                                    NumberStepper {
                                        visible: dlg.eEndRepeatType === "count"
                                        width: 100
                                        value: dlg.eEndRepeatCount
                                        from: 1
                                        to: 365
                                        suffix: " 次"
                                        onValueModified: function(value) { dlg.eEndRepeatCount = value }
                                    }
                                }
                            }

                            Item {
                                visible: dlg.isEdit && dlg.eExcludedCount > 0
                                width: parent.width
                                height: 66

                                Column {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text {
                                        text: "已单独跳过 " + dlg.eExcludedCount + " 个日期"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: Theme.textPrimary
                                    }
                                    Text {
                                        text: "可在详情卡片中恢复全部"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                    }
                                }

                                PillButton {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "恢复全部"
                                    variant: "material"
                                    fontSize: 11
                                    onClicked: {
                                        var newId = appState.restoreAllCalendarExclusions(dlg.entityId)
                                        if (newId && newId.length > 0) {
                                            dlg.entityId = newId
                                            dlg.eExcludedCount = 0
                                        }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "提醒通知"
                                SelectField {
                                    width: parent.width
                                    options: [
                                        { id: -1, label: "不提醒" },
                                        { id: 5, label: "提前 5 分钟" },
                                        { id: 10, label: "提前 10 分钟" },
                                        { id: 15, label: "提前 15 分钟" },
                                        { id: 30, label: "提前 30 分钟" },
                                        { id: 60, label: "提前 1 小时" }
                                    ]
                                    currentIndex: {
                                        var values = [-1, 5, 10, 15, 30, 60]
                                        var pos = values.indexOf(dlg.eAlertMinutes)
                                        return pos >= 0 ? pos : 3
                                    }
                                    onActivated: function(index) {
                                        dlg.eAlertMinutes = [-1, 5, 10, 15, 30, 60][index]
                                    }
                                }
                            }

                            Item {
                                width: parent.width
                                height: 46
                                ValueField {
                                    anchors.fill: parent
                                    variant: "plain"
                                    iconName: "map-pin"
                                    suggestions: dlg.cachedLocations
                                    text: dlg.eLocation
                                    placeholderText: "地点 / 线上会议房间号（选填）"
                                    onTextEdited: function(value) { dlg.eLocation = value }
                                }
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Theme.separator
                                }
                            }

                            Item {
                                width: parent.width
                                height: 46
                                ValueField {
                                    anchors.fill: parent
                                    variant: "plain"
                                    iconName: "sticky-note"
                                    text: dlg.eNotes
                                    placeholderText: "备注说明（选填）"
                                    onTextEdited: function(value) { dlg.eNotes = value }
                                }
                            }

                            Item {
                                width: parent.width
                                height: 34
                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 7
                                    AppIcon { name: "calendar-days"; iconSize: 13; color: Theme.textSecondary; iconOpacity: 0.8 }
                                    Text {
                                        text: "来源日历：" + (appState.settingsMap.calendarName || "ClassFlow 课程表")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                    }
                                }
                            }
                        }

                        // ================= Task =================
                        Column {
                            visible: dlg.mode === "task"
                            width: parent.width
                            spacing: 0

                            FormRow {
                                width: parent.width
                                label: "待办内容"
                                rowHeight: 52
                                ValueField {
                                    width: parent.width
                                    variant: "plain"
                                    showClearButton: true
                                    showChevron: true
                                    suggestions: dlg.cachedTaskTitles
                                    text: dlg.tTitle
                                    placeholderText: "例如：高等数学 习题册第 4 章复习"
                                    onTextEdited: function(value) { dlg.tTitle = value }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "关联课程"
                                rowHeight: 52
                                SelectField {
                                    width: parent.width
                                    options: {
                                        var out = [{ id: "", label: "不关联课程（自习/通用）" }]
                                        var courses = appState.coursesModel || []
                                        for (var i = 0; i < courses.length; ++i) {
                                            out.push({ id: courses[i].id, label: courses[i].name })
                                        }
                                        return out
                                    }
                                    currentIndex: {
                                        var courses = appState.coursesModel || []
                                        for (var i = 0; i < courses.length; ++i) {
                                            if (courses[i].id === dlg.tCourseId) return i + 1
                                        }
                                        return 0
                                    }
                                    onActivated: function(index) {
                                        if (index <= 0) {
                                            dlg.tCourseId = ""
                                            dlg.tCourseName = ""
                                        } else {
                                            var course = appState.coursesModel[index - 1]
                                            dlg.tCourseId = course.id
                                            dlg.tCourseName = course.name
                                        }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "任务备注"
                                rowHeight: 52
                                ValueField {
                                    width: parent.width
                                    variant: "plain"
                                    text: dlg.tNotes
                                    placeholderText: "例如：重点攻克多元微分例题（选填）"
                                    onTextEdited: function(value) { dlg.tNotes = value }
                                }
                            }

                            Item {
                                width: parent.width
                                height: 88

                                Text {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.topMargin: 14
                                    text: "预计专注时长"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.topMargin: 8
                                    spacing: 7

                                    NumberStepper {
                                        width: 76
                                        value: dlg.tTargetMinutes
                                        from: 5
                                        to: 600
                                        stepSize: 5
                                        onValueModified: function(value) { dlg.tTargetMinutes = value }
                                    }
                                    Text {
                                        text: "分钟"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                Row {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    spacing: 8

                                    Repeater {
                                        model: [15, 30, 45, 60, 90, 120]
                                        delegate: PillButton {
                                            required property int modelData
                                            text: modelData + "m"
                                            variant: dlg.tTargetMinutes === modelData ? "primary" : "plain"
                                            fontSize: 13
                                            horizontalPadding: 10
                                            verticalPadding: 5
                                            onClicked: dlg.tTargetMinutes = modelData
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

                            FormRow {
                                width: parent.width
                                label: "优先级"
                                rowHeight: 52
                                SegmentedControl {
                                    width: parent.width
                                    options: ["重要且紧急", "日常重要", "普通备忘"]
                                    currentIndex: dlg.tPriority === "重要且紧急" ? 0 : (dlg.tPriority === "普通备忘" ? 2 : 1)
                                    segmentWidth: (parent.width - 4) / 3
                                    segmentHeight: 28
                                    fontSize: 11
                                    onActivated: function(index) {
                                        dlg.tPriority = ["重要且紧急", "日常重要", "普通备忘"][index]
                                    }
                                }
                            }

                            Item {
                                width: parent.width
                                height: 50

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8
                                    Rectangle {
                                        width: 17
                                        height: 17
                                        radius: 4
                                        color: dlg.tHasStartDate ? Theme.accent : "transparent"
                                        border.width: 1.5
                                        border.color: dlg.tHasStartDate ? Theme.accent : Qt.rgba(0, 0, 0, 0.25)
                                        AppIcon {
                                            visible: dlg.tHasStartDate
                                            anchors.centerIn: parent
                                            name: "check"
                                            iconSize: 11
                                            color: "#FFFFFF"
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.tHasStartDate = !dlg.tHasStartDate
                                        }
                                    }
                                    Text {
                                        text: "设置开始日期"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        color: Theme.textPrimary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                DatePickerField {
                                    visible: dlg.tHasStartDate
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 168
                                    showStepper: false
                                    date: dlg.tStartDate
                                    onDateSelected: function(isoDate) { dlg.tStartDate = isoDate }
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Theme.separator
                                }
                            }

                            Item {
                                width: parent.width
                                height: 50

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8
                                    Rectangle {
                                        width: 17
                                        height: 17
                                        radius: 4
                                        color: dlg.tHasDueDate ? Theme.accent : "transparent"
                                        border.width: 1.5
                                        border.color: dlg.tHasDueDate ? Theme.accent : Qt.rgba(0, 0, 0, 0.25)
                                        AppIcon {
                                            visible: dlg.tHasDueDate
                                            anchors.centerIn: parent
                                            name: "check"
                                            iconSize: 11
                                            color: "#FFFFFF"
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.tHasDueDate = !dlg.tHasDueDate
                                        }
                                    }
                                    Text {
                                        text: "设置截止时间"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        color: Theme.textPrimary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                DatePickerField {
                                    visible: dlg.tHasDueDate
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 168
                                    showStepper: false
                                    date: dlg.tDueDate
                                    onDateSelected: function(isoDate) { dlg.tDueDate = isoDate }
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Theme.separator
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "重复频次"
                                rowHeight: 52
                                showSeparator: false
                                SelectField {
                                    width: parent.width
                                    options: ["不重复", "每天", "工作日（周一至周五）", "周末（周六日）", "每周", "每两周", "每月", "自定义每周某几天", "按周次重复"]
                                    currentIndex: {
                                        var ids = ["none", "daily", "workdays", "weekends", "weekly", "biweekly", "monthly", "customDays", "customWeeks"]
                                        var pos = ids.indexOf(dlg.tFrequency)
                                        return pos >= 0 ? pos : 0
                                    }
                                    onActivated: function(index) {
                                        dlg.tFrequency = ["none", "daily", "workdays", "weekends", "weekly", "biweekly", "monthly", "customDays", "customWeeks"][index]
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: dlg.tFrequency === "customDays"
                                label: "生效星期"
                                rowHeight: 46
                                WeekdayChipPicker {
                                    width: parent.width
                                    selectedDays: dlg.tCustomDays
                                    onDaysToggled: function(nextDays) { dlg.tCustomDays = nextDays }
                                }
                            }

                            Item {
                                width: parent.width
                                height: dlg.tFrequency === "customWeeks" ? taskWeekPicker.implicitHeight + 28 : 0
                                visible: dlg.tFrequency === "customWeeks"

                                Column {
                                    id: taskWeekPicker
                                    width: parent.width
                                    spacing: 8
                                    topPadding: 4

                                    Text {
                                        text: "重复周次"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                    }

                                    WeekMatrixPicker {
                                        width: parent.width
                                        selectedWeeks: dlg.tCustomWeeks
                                        accentColor: Theme.accent
                                        onPresetSelected: function(_preset, nextWeeks) { dlg.tCustomWeeks = nextWeeks }
                                        onWeekToggled: function(_week, nextWeeks) { dlg.tCustomWeeks = nextWeeks }
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                visible: dlg.tFrequency !== "none"
                                label: "重复终止条件"
                                rowHeight: 46
                                showSeparator: false
                                Row {
                                    width: parent.width
                                    spacing: 8
                                    SelectField {
                                        width: 176
                                        options: ["从不终止（一直重复）", "按日期终止", "按次数终止"]
                                        currentIndex: dlg.tEndRepeatType === "untilDate" ? 1 : (dlg.tEndRepeatType === "count" ? 2 : 0)
                                        onActivated: function(index) {
                                            dlg.tEndRepeatType = index === 1 ? "untilDate" : (index === 2 ? "count" : "never")
                                        }
                                    }
                                    DatePickerField {
                                        visible: dlg.tEndRepeatType === "untilDate"
                                        width: 150
                                        date: dlg.tEndRepeatUntil.length > 0 ? dlg.tEndRepeatUntil : dlg.tDueDate
                                        onDateSelected: function(isoDate) { dlg.tEndRepeatUntil = isoDate }
                                    }
                                    NumberStepper {
                                        visible: dlg.tEndRepeatType === "count"
                                        width: 96
                                        value: dlg.tEndRepeatCount
                                        from: 1
                                        to: 365
                                        suffix: " 次"
                                        onValueModified: function(value) { dlg.tEndRepeatCount = value }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    

        Rectangle {
            anchors.fill: parent
            z: 900
            visible: eventColorPickerLoader.item ? eventColorPickerLoader.item.opened : false
            color: Qt.rgba(0, 0, 0, 0.30)
        }
}

    Loader {
        id: eventColorPickerLoader
        active: false
        sourceComponent: Component {
            ColorPickerDialog {
                color: dlg.eColor
                onColorSelected: function(hex) { dlg.eColor = hex }
            }
        }
    }
}
