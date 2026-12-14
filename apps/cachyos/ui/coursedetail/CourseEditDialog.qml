import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import ClassFlow

/// macOS-styled course editor with "全课程与所有时段 / 仅临时调课本次" tabs,
/// multi-schedule cards, inset form rows and a color/week matrix.
Dialog {
    id: dlg

    width: 500
    height: 600
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    property string mode: "course" // course | reschedule
    property bool isEdit: false
    property string entityId: ""
    property string scheduleId: ""
    property string occurrenceDate: ""
    property string occurrenceSummary: ""

    property string fTitle: ""
    property string fTeacher: ""
    property real fCredit: 0
    property string fColor: "#5B7FB5"
    property string fNotes: ""
    property var fSchedules: []

    // Reschedule fields
    property int rDayOfWeek: 1
    property int rStartSection: 1
    property int rEndSection: 2
    property string rClassroom: ""
    property string fScope: "thisOnly"
    property var cachedCourseNames: []
    property var cachedTeachers: []
    property var cachedClassrooms: []

    readonly property int totalSections: Math.max(12, appState.sectionsModel.length)
    readonly property bool canReschedule: isEdit && !!entityId
    readonly property string sheetTitle: {
        if (mode === "reschedule") return "临时调课设置"
        return isEdit ? "编辑课程" : "新建课程"
    }

    onOpened: {
        refreshSuggestionCaches()
        if (mode === "course" && fSchedules.length === 0) {
            fSchedules = [defaultSchedule()]
        }
    }

    function defaultSchedule() {
        return {
            id: "",
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            classroom: "",
            teacher: "",
            timeMode: "section",
            customStartTime: "08:00",
            customEndTime: "09:35",
            startWeek: 1,
            endWeek: appState.totalWeeks,
            weekType: "all",
            customWeeks: []
        }
    }

    function cloneSchedules(list) {
        var out = []
        for (var i = 0; i < list.length; ++i) {
            var source = list[i]
            out.push({
                id: source.id || "",
                dayOfWeek: source.dayOfWeek || 1,
                startSection: source.startSection || 1,
                endSection: source.endSection || (source.startSection || 1),
                classroom: source.classroom || "",
                teacher: source.teacher || "",
                timeMode: source.timeMode || (source.customStartTime ? "custom" : "section"),
                customStartTime: source.customStartTime || "08:00",
                customEndTime: source.customEndTime || "09:35",
                startWeek: source.startWeek || 1,
                endWeek: source.endWeek || appState.totalWeeks,
                weekType: source.weekType || "all",
                customWeeks: (source.customWeeks || []).filter(function(w) {
                    return w >= 1 && w <= appState.totalWeeks
                })
            })
        }
        return out
    }

    function activeWeeks(schedule) {
        var total = appState.totalWeeks
        var start = Math.max(1, schedule.startWeek || 1)
        var end = Math.min(total, Math.max(start, schedule.endWeek || total))
        var type = schedule.weekType || "all"
        var custom = schedule.customWeeks || []
        var out = []
        for (var w = 1; w <= total; ++w) {
            if (type === "custom") {
                if (custom.indexOf(w) >= 0) out.push(w)
            } else if (w < start || w > end) {
                continue
            } else if (type === "odd") {
                if (w % 2 === 1) out.push(w)
            } else if (type === "even") {
                if (w % 2 === 0) out.push(w)
            } else {
                out.push(w)
            }
        }
        return out
    }

    function openNewCourse(day, section) {
        mode = "course"
        isEdit = false
        entityId = ""
        scheduleId = ""
        fTitle = ""
        fTeacher = ""
        fCredit = 0
        fColor = "#5B7FB5"
        fNotes = ""
        var first = defaultSchedule()
        first.dayOfWeek = day > 0 ? day : 1
        first.startSection = section > 0 ? section : 1
        first.endSection = Math.min(totalSections, first.startSection + 1)
        fSchedules = [first]
        open()
    }

    function openEditCourse(item, rescheduleOnly) {
        mode = rescheduleOnly ? "reschedule" : "course"
        isEdit = true
        entityId = item.courseId || ""
        scheduleId = item.scheduleId || ""
        occurrenceDate = item.date || ""
        fTitle = item.title || ""
        fTeacher = item.teacher || ""
        fColor = item.color || "#5B7FB5"
        fNotes = item.notes || ""
        fCredit = item.credit || 0
        var courses = appState.coursesModel || []
        for (var i = 0; i < courses.length; ++i) {
            if (courses[i].id === entityId) {
                fTitle = courses[i].name || fTitle
                fTeacher = courses[i].teacher || fTeacher
                fCredit = courses[i].credit || fCredit
                fNotes = courses[i].notes || fNotes
                fColor = courses[i].color || fColor
                fSchedules = cloneSchedules(courses[i].schedules || [])
            }
        }
        if (fSchedules.length === 0) fSchedules = [defaultSchedule()]
        rDayOfWeek = item.dayOfWeek || 1
        rStartSection = item.startSection || 1
        rEndSection = item.endSection || 2
        rClassroom = item.location || ""
        fScope = "thisOnly"
        occurrenceSummary = "本次课时（" + occurrenceDate + " 第" + rStartSection + "-" + rEndSection + "节）"
        open()
    }

    function updateSchedule(index, key, value) {
        if (index < 0 || index >= fSchedules.length) return
        // Text fields must mutate in place: replacing the array on every
        // keystroke destroys the delegate and steals focus after one digit.
        if (key === "classroom" || key === "teacher"
                || key === "customStartTime" || key === "customEndTime") {
            fSchedules[index][key] = value
            return
        }
        var copy = cloneSchedules(fSchedules)
        copy[index][key] = value
        if (key === "weekType" && value === "custom" && copy[index].customWeeks.length === 0) {
            var all = []
            for (var w = copy[index].startWeek; w <= copy[index].endWeek; ++w) all.push(w)
            copy[index].customWeeks = all
        }
        if (key === "startSection" && copy[index].endSection < value) {
            copy[index].endSection = value
        }
        if (key === "startWeek" || key === "endWeek") {
            var low = Math.min(copy[index].startWeek, copy[index].endWeek)
            var high = Math.max(copy[index].startWeek, copy[index].endWeek)
            var previousType = copy[index].weekType || "all"
            var range = []
            for (var r = low; r <= high; ++r) {
                if (previousType === "odd" && r % 2 === 0) continue
                if (previousType === "even" && r % 2 === 1) continue
                range.push(r)
            }
            copy[index].customWeeks = range
            copy[index].weekType = "custom"
        }
        fSchedules = copy
    }

    function addSchedule() {
        var copy = cloneSchedules(fSchedules)
        var last = copy.length > 0 ? copy[copy.length - 1] : defaultSchedule()
        copy.push({
            id: "",
            dayOfWeek: last.dayOfWeek,
            startSection: last.startSection,
            endSection: last.endSection,
            classroom: last.classroom,
            teacher: last.teacher,
            timeMode: last.timeMode,
            customStartTime: last.customStartTime,
            customEndTime: last.customEndTime,
            startWeek: last.startWeek,
            endWeek: last.endWeek,
            weekType: "all",
            customWeeks: []
        })
        fSchedules = copy
    }

    function removeSchedule(index) {
        if (fSchedules.length <= 1) return
        var copy = cloneSchedules(fSchedules)
        copy.splice(index, 1)
        fSchedules = copy
    }

    function applyWeeks(index, weeks, weekType) {
        var copy = cloneSchedules(fSchedules)
        copy[index].customWeeks = weeks
        copy[index].weekType = weekType
        fSchedules = copy
    }

    function uniqueStrings(values) {
        var out = []
        var seen = ({})
        for (var i = 0; i < values.length; ++i) {
            var value = String(values[i] || "").trim()
            if (value.length === 0 || seen[value]) continue
            seen[value] = true
            out.push(value)
        }
        return out
    }

    function refreshSuggestionCaches() {
        cachedCourseNames = courseNameSuggestions()
        cachedTeachers = teacherSuggestions()
        cachedClassrooms = classroomSuggestions()
    }

    function openColorPicker() {
        if (!colorPickerLoader.active) colorPickerLoader.active = true
        if (colorPickerLoader.item) {
            colorPickerLoader.item.color = dlg.fColor
            colorPickerLoader.item.open()
        }
    }

    function courseNameSuggestions() {
        var out = []
        var courses = appState.coursesModel || []
        for (var i = 0; i < courses.length; ++i) out.push(courses[i].name || "")
        out.push("高等数学", "大学英语", "程序设计基础")
        return uniqueStrings(out)
    }

    function teacherSuggestions() {
        var out = []
        var courses = appState.coursesModel || []
        for (var i = 0; i < courses.length; ++i) {
            out.push(courses[i].teacher || "")
            var schedules = courses[i].schedules || []
            for (var s = 0; s < schedules.length; ++s) out.push(schedules[s].teacher || "")
        }
        out.push("王老师", "李老师", "张老师")
        return uniqueStrings(out)
    }

    function classroomSuggestions() {
        var out = []
        var courses = appState.coursesModel || []
        for (var i = 0; i < courses.length; ++i) {
            var schedules = courses[i].schedules || []
            for (var s = 0; s < schedules.length; ++s) out.push(schedules[s].classroom || "")
        }
        var items = appState.agendaDayItemsModel || []
        for (var j = 0; j < items.length; ++j) out.push(items[j].location || "")
        out.push("A101", "A415", "理学楼 302")
        return uniqueStrings(out)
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

    function weekOptions() {
        var out = []
        for (var w = 1; w <= appState.totalWeeks; ++w) out.push("第 " + w + " 周")
        return out
    }

    function save() {
        if (mode === "reschedule") {
            if (appState.applyCourseMutation(entityId, scheduleId, fScope, occurrenceDate,
                                             rDayOfWeek, rStartSection, rEndSection, rClassroom)) {
                close()
            }
            return
        }
        var schedulesPayload = []
        for (var si = 0; si < fSchedules.length; ++si) {
            var source = fSchedules[si]
            schedulesPayload.push({
                id: source.id || "",
                dayOfWeek: source.dayOfWeek || 1,
                startSection: source.startSection || 1,
                endSection: source.endSection || source.startSection || 1,
                classroom: source.classroom || "",
                teacher: source.teacher || "",
                timeMode: source.timeMode || "section",
                customStartTime: source.timeMode === "custom" ? (source.customStartTime || "08:00") : "",
                customEndTime: source.timeMode === "custom" ? (source.customEndTime || "09:35") : "",
                startWeek: source.startWeek || 1,
                endWeek: source.endWeek || appState.totalWeeks,
                weekType: source.weekType || "all",
                customWeeks: (source.customWeeks || []).filter(function(w) {
                    return w >= 1 && w <= appState.totalWeeks
                })
            })
        }
        var payload = {
            name: fTitle,
            teacher: fTeacher,
            credit: fCredit,
            color: fColor,
            notes: fNotes,
            schedules: schedulesPayload
        }
        var ok = isEdit ? appState.updateCourse(entityId, payload)
                        : (appState.addCourse(payload).length > 0)
        if (ok) close()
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

            // Sheet header
            Item {
                width: parent.width
                height: 56

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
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
                    anchors.centerIn: parent
                    text: dlg.sheetTitle
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    text: mode === "reschedule" ? "保存" : (isEdit ? "保存" : "创建")
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: fTitle.trim().length > 0 ? Theme.accent : Theme.textSecondary
                    opacity: fTitle.trim().length > 0 ? 1.0 : 0.45
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        enabled: dlg.fTitle.trim().length > 0 || dlg.mode === "reschedule"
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

            // Full course / temporary tabs
            Item {
                visible: dlg.canReschedule
                width: parent.width
                height: 48

                SegmentedControl {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    options: ["全课程与所有时段", "仅临时调课本次"]
                    currentIndex: dlg.mode === "reschedule" ? 1 : 0
                    segmentWidth: (dlg.width - 40 - 4) / 2
                    segmentHeight: 30
                    fontSize: 13
                    onActivated: function(index) {
                        dlg.mode = index === 1 ? "reschedule" : "course"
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
                id: editorScroll
                width: parent.width
                height: parent.height - 56 - (dlg.canReschedule ? 46 : 0)
                clip: true
                background: Rectangle {
                    color: Theme.darkMode ? "#15161A" : "#F2F2F7"
                }
                contentWidth: availableWidth
                contentHeight: editorColumn.implicitHeight + 28
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar {}

                Item {
                    implicitWidth: editorScroll.availableWidth
                    implicitHeight: editorColumn.implicitHeight + 28
                    width: editorScroll.availableWidth
                    height: editorColumn.implicitHeight + 28

                    Column {
                        id: editorColumn
                        x: 16
                        y: 12
                        width: parent.width - 32
                        spacing: 10

                        // ===== Reschedule panel =====
                        Column {
                            visible: dlg.mode === "reschedule"
                            width: parent.width
                            spacing: 10

                            Text {
                                text: dlg.occurrenceSummary
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: Theme.accent
                            }

                            Text {
                                text: "生效范围"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.textSecondary
                                topPadding: 4
                            }

                            Column {
                                width: parent.width
                                spacing: 8

                                Repeater {
                                    model: [
                                        { id: "thisOnly", label: "仅修改本次（" + dlg.occurrenceDate + "）" },
                                        { id: "thisAndFuture", label: "修改本次及后续周次" },
                                        { id: "all", label: "修改整学期全部安排" }
                                    ]

                                    delegate: Item {
                                        id: scopeItem
                                        required property var modelData
                                        readonly property bool selected: dlg.fScope === modelData.id

                                        width: parent.width
                                        height: 26

                                        Row {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8

                                            Rectangle {
                                                width: 18
                                                height: 18
                                                radius: 9
                                                color: scopeItem.selected ? Theme.accent : "transparent"
                                                border.width: scopeItem.selected ? 0 : 1.5
                                                border.color: Qt.rgba(0, 0, 0, 0.25)
                                                anchors.verticalCenter: parent.verticalCenter

                                                Rectangle {
                                                    visible: scopeItem.selected
                                                    anchors.centerIn: parent
                                                    width: 7
                                                    height: 7
                                                    radius: 3.5
                                                    color: "#FFFFFF"
                                                }
                                            }

                                            Text {
                                                text: parent.parent.modelData.label
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                color: Theme.textPrimary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dlg.fScope = parent.modelData.id
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 1
                                color: Theme.separator
                            }

                            Row {
                                width: parent.width
                                spacing: 10

                                Text {
                                    text: "调整至星期"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                SelectField {
                                    width: 108
                                    options: ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
                                    currentIndex: dlg.rDayOfWeek - 1
                                    onActivated: function(index) { dlg.rDayOfWeek = index + 1 }
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 10

                                Text {
                                    text: "调整至节次"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                SelectField {
                                    width: 132
                                    fontSize: 12
                                    options: dlg.sectionOptions(1)
                                    currentIndex: Math.max(0, dlg.rStartSection - 1)
                                    onActivated: function(index) {
                                        dlg.rStartSection = index + 1
                                        if (dlg.rEndSection < dlg.rStartSection) dlg.rEndSection = dlg.rStartSection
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
                                    width: 132
                                    fontSize: 12
                                    options: dlg.sectionOptions(dlg.rStartSection)
                                    currentIndex: Math.max(0, dlg.rEndSection - dlg.rStartSection)
                                    onActivated: function(index) { dlg.rEndSection = dlg.rStartSection + index }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "调整后教室"
                                showSeparator: false
                                ValueField {
                                    width: parent.width
                                    iconName: "map-pin"
                                    suggestions: dlg.cachedClassrooms
                                    text: dlg.rClassroom
                                    placeholderText: "例如：新主楼 A205（选填）"
                                    onTextEdited: function(value) { dlg.rClassroom = value }
                                }
                            }
                        }

                        // ===== Course basic information =====
                        Item {
                            visible: dlg.mode === "course"
                            width: parent.width
                            height: basicInfoColumn.implicitHeight + 16

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                                border.width: 0.5
                                border.color: Theme.separator
                            }

                            Column {
                                id: basicInfoColumn
                                x: 8
                                y: 8
                                width: parent.width - 16
                                spacing: 0

                            FormRow {
                                width: parent.width
                                label: "课程名称"
                                labelWidth: 72
                                rowHeight: 46
                                ValueField {
                                    id: courseNameField
                                    width: parent.width
                                    variant: "plain"
                                    text: dlg.fTitle
                                    placeholderText: "课程名称"
                                    showClearButton: true
                                    showChevron: true
                                    suggestions: dlg.cachedCourseNames
                                    onTextEdited: function(value) { dlg.fTitle = value }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "课程学分"
                                labelWidth: 72
                                rowHeight: 46
                                ValueField {
                                    width: 150
                                    variant: "plain"
                                    text: dlg.fCredit > 0 ? String(dlg.fCredit) : ""
                                    placeholderText: "例如：1.5（选填）"
                                    onTextEdited: function(value) {
                                        var parsed = parseFloat(value)
                                        dlg.fCredit = isNaN(parsed) ? 0 : Math.max(0, parsed)
                                    }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "课程备注"
                                labelWidth: 72
                                rowHeight: 46
                                ValueField {
                                    width: parent.width
                                    variant: "plain"
                                    text: dlg.fNotes
                                    placeholderText: "课程备注（选填）"
                                    onTextEdited: function(value) { dlg.fNotes = value }
                                }
                            }

                            FormRow {
                                width: parent.width
                                label: "卡片颜色"
                                labelWidth: 72
                                rowHeight: 48
                                showSeparator: false
                                controlWidth: 352

                                Row {
                                    spacing: 7
                                    Repeater {
                                        model: Theme.pastelPalette.slice(0, 8)
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool chosen: Theme.normalizedHex(dlg.fColor) === Theme.normalizedHex(modelData)
                                            width: 22
                                            height: 22
                                            radius: 11
                                            color: modelData
                                            border.width: chosen ? 2.5 : 0
                                            border.color: "#FFFFFF"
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
                                                onClicked: dlg.fColor = modelData
                                            }
                                        }
                                    }

                                    Item {
                                        width: 22
                                        height: 22
                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 11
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
                                            onClicked: dlg.openColorPicker()
                                        }
                                    }
                                }
                            }
                            }
                        }

                        // ===== Schedule cards =====
                        Column {
                            visible: dlg.mode === "course"
                            width: parent.width
                            spacing: 10

                            Item {
                                width: parent.width
                                height: 24
                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "上课安排（" + dlg.fSchedules.length + " 个时段）"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: Theme.textSecondary
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "+ 添加时段"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: Theme.accent
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: dlg.addSchedule()
                                    }
                                }
                            }

                            Repeater {
                                model: dlg.fSchedules

                                delegate: Rectangle {
                                    id: scheduleCard
                                    required property var modelData
                                    required property int index

                                    width: parent.width
                                    height: scheduleBody.implicitHeight + 28
                                    radius: 14
                                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                                    border.width: 0.5
                                    border.color: Theme.separator

                                    Column {
                                        id: scheduleBody
                                        x: 14
                                        y: 14
                                        width: parent.width - 28
                                        spacing: 9

                                        Item {
                                            width: parent.width
                                            height: 22

                                            Rectangle {
                                                width: scheduleTag.implicitWidth + 16
                                                height: 22
                                                radius: 11
                                                color: Theme.alpha(dlg.fColor, 0.14)
                                                Text {
                                                    id: scheduleTag
                                                    anchors.centerIn: parent
                                                    text: "时段 " + (scheduleCard.index + 1)
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 12
                                                    font.weight: Font.Bold
                                                    color: dlg.fColor
                                                }
                                            }

                                            GhostIconButton {
                                                visible: dlg.fSchedules.length > 1
                                                anchors.right: parent.right
                                                iconName: "trash-2"
                                                iconSize: 13
                                                buttonSize: 24
                                                iconColor: Theme.redAccent
                                                onClicked: dlg.removeSchedule(scheduleCard.index)
                                            }
                                        }

                                        FormRow {
                                            width: parent.width
                                            label: "星期"
                                            labelWidth: 42
                                            rowHeight: 42
                                            showSeparator: false

                                            Row {
                                                spacing: 8
                                                SelectField {
                                                    width: 96
                                                    options: ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
                                                    currentIndex: Math.max(0, Math.min(6, (scheduleCard.modelData.dayOfWeek || 1) - 1))
                                                    onActivated: function(index) {
                                                        dlg.updateSchedule(scheduleCard.index, "dayOfWeek", index + 1)
                                                    }
                                                }
                                                SegmentedControl {
                                                    options: ["按节次", "具体时间"]
                                                    currentIndex: scheduleCard.modelData.timeMode === "custom" ? 1 : 0
                                                    segmentWidth: 72
                                                    segmentHeight: 26
                                                    fontSize: 10
                                                    onActivated: function(index) {
                                                        dlg.updateSchedule(scheduleCard.index, "timeMode",
                                                                           index === 1 ? "custom" : "section")
                                                    }
                                                }
                                            }
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 8

                                            Text {
                                                text: scheduleCard.modelData.timeMode === "custom" ? "时间:" : "时段:"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                width: 46
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            SelectField {
                                                visible: scheduleCard.modelData.timeMode !== "custom"
                                                width: 148
                                                options: dlg.sectionOptions()
                                                currentIndex: Math.max(0, (scheduleCard.modelData.startSection || 1) - 1)
                                                onActivated: function(index) {
                                                    dlg.updateSchedule(scheduleCard.index, "startSection", index + 1)
                                                }
                                            }
                                            Text {
                                                visible: scheduleCard.modelData.timeMode !== "custom"
                                                text: "至"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            SelectField {
                                                visible: scheduleCard.modelData.timeMode !== "custom"
                                                width: 148
                                                options: dlg.sectionOptions(scheduleCard.modelData.startSection || 1)
                                                currentIndex: Math.max(0, (scheduleCard.modelData.endSection || 1)
                                                                          - (scheduleCard.modelData.startSection || 1))
                                                onActivated: function(index) {
                                                    dlg.updateSchedule(scheduleCard.index, "endSection",
                                                                       (scheduleCard.modelData.startSection || 1) + index)
                                                }
                                            }

                                            ValueField {
                                                visible: scheduleCard.modelData.timeMode === "custom"
                                                width: 92
                                                text: scheduleCard.modelData.customStartTime || "08:00"
                                                placeholderText: "08:00"
                                                onTextEdited: function(value) {
                                                    dlg.updateSchedule(scheduleCard.index, "customStartTime", value)
                                                }
                                            }
                                            Text {
                                                visible: scheduleCard.modelData.timeMode === "custom"
                                                text: "至"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            ValueField {
                                                visible: scheduleCard.modelData.timeMode === "custom"
                                                width: 92
                                                text: scheduleCard.modelData.customEndTime || "09:35"
                                                placeholderText: "09:35"
                                                onTextEdited: function(value) {
                                                    dlg.updateSchedule(scheduleCard.index, "customEndTime", value)
                                                }
                                            }
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 8

                                            ValueField {
                                                width: (parent.width - 8) / 2
                                                iconName: "map-pin"
                                                suggestions: dlg.cachedClassrooms
                                                text: scheduleCard.modelData.classroom || ""
                                                placeholderText: "教室 (如：理学楼 302)"
                                                onTextEdited: function(value) {
                                                    dlg.updateSchedule(scheduleCard.index, "classroom", value)
                                                }
                                            }
                                            ValueField {
                                                width: (parent.width - 8) / 2
                                                iconName: "user-round"
                                                suggestions: dlg.cachedTeachers
                                                text: scheduleCard.modelData.teacher || ""
                                                placeholderText: "任课教师（可选）"
                                                onTextEdited: function(value) {
                                                    dlg.updateSchedule(scheduleCard.index, "teacher", value)
                                                }
                                            }
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 8

                                            Text {
                                                text: "周次范围"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                width: 60
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            SelectField {
                                                width: 96
                                                options: dlg.weekOptions()
                                                currentIndex: Math.max(0, (scheduleCard.modelData.startWeek || 1) - 1)
                                                onActivated: function(index) {
                                                    dlg.updateSchedule(scheduleCard.index, "startWeek", index + 1)
                                                }
                                            }
                                            Text {
                                                text: "至"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            SelectField {
                                                width: 96
                                                options: dlg.weekOptions()
                                                currentIndex: Math.max(0, (scheduleCard.modelData.endWeek || appState.totalWeeks) - 1)
                                                onActivated: function(index) {
                                                    dlg.updateSchedule(scheduleCard.index, "endWeek", index + 1)
                                                }
                                            }
                                        }

                                        WeekMatrixPicker {
                                            width: parent.width
                                            selectedWeeks: dlg.activeWeeks(scheduleCard.modelData)
                                            rangeStart: scheduleCard.modelData.startWeek || 1
                                            rangeEnd: scheduleCard.modelData.endWeek || appState.totalWeeks
                                            accentColor: dlg.fColor
                                            cellHeight: 30
                                            pillFontSize: 11
                                            pillHorizontalPadding: 10
                                            pillVerticalPadding: 4
                                            showRangeSummary: true
                                            onPresetSelected: function(preset, nextWeeks) {
                                                dlg.applyWeeks(scheduleCard.index, nextWeeks,
                                                               preset === "all" ? "all" : "custom")
                                            }
                                            onWeekToggled: function(_week, nextWeeks) {
                                                dlg.applyWeeks(scheduleCard.index, nextWeeks, "custom")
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
    

        Rectangle {
            anchors.fill: parent
            z: 900
            visible: colorPickerLoader.item ? colorPickerLoader.item.opened : false
            color: Qt.rgba(0, 0, 0, 0.30)
        }
}

    Loader {
        id: colorPickerLoader
        active: false
        sourceComponent: Component {
            ColorPickerDialog {
                color: dlg.fColor
                onColorSelected: function(hex) { dlg.fColor = hex }
            }
        }
    }
}
