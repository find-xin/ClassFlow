import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Window
import ClassFlow

ApplicationWindow {
    id: mainWin

    width: Math.min(1360, Screen.width - 48)
    height: Math.min(920, Screen.height - 48)
    minimumWidth: 1000
    minimumHeight: 620
    visible: true
    title: "ClassFlow"
    color: Theme.darkMode ? "#0E1117" : "#E7EFF8"

    readonly property var settings: appState.settingsMap
    readonly property string activeTab: {
        var tab = settings.selectedTab || "timetable"
        if (tab === "study" && !settings.enableStudyModule) return "timetable"
        if (tab !== "schedule" && tab !== "timetable" && tab !== "study") return "timetable"
        return tab
    }

    Binding {
        target: Theme
        property: "darkMode"
        value: themeRevision >= 0 ? Theme.resolveDarkMode(settings.themeMode || "system") : false
    }

    Binding {
        target: Theme
        property: "photoDark"
        value: (settings.customBackgroundPath || "").length > 0
               && appState.customWallpaperLuminance(true) < 0.46
    }

    property int themeRevision: 0
    property bool agendaLoaded: activeTab === "schedule"
    property bool studyLoaded: activeTab === "study"

    onActiveTabChanged: {
        if (activeTab === "schedule") agendaLoaded = true
        if (activeTab === "study") studyLoaded = true
        if (pageUnloadTimer) pageUnloadTimer.restart()
        popover.close()
    }

    // A long-lived process should not keep the off-screen tabs' full QML trees
    // alive forever. Keep switching cheap for five minutes, then let the
    // inactive page loaders drop their items.
    function unloadInactivePages() {
        let unloaded = false
        if (activeTab !== "schedule" && agendaLoaded) {
            agendaLoaded = false
            unloaded = true
        }
        if (activeTab !== "study" && studyLoaded) {
            studyLoaded = false
            unloaded = true
        }
        if (unloaded) ProcessMemory.scheduleCleanup()
    }

    Timer {
        id: pageUnloadTimer
        interval: 300000
        repeat: false
        onTriggered: mainWin.unloadInactivePages()
    }

    onVisibilityChanged: function() {
        const surfaceVisible = mainWin.visible && mainWin.visibility !== Window.Minimized
        appState.setUiSurfaceVisible(surfaceVisible)
        if (!surfaceVisible) mainWin.unloadClosedLazyDialogs()
    }

    Connections {
        target: Qt.styleHints
        function onColorSchemeChanged() { mainWin.themeRevision++ }
    }

    property var confirmCallback: null

    function showConfirm(title, message, actionList, callback) {
        confirmCallback = callback
        confirmDialog.openConfirm(title, message, actionList)
    }

    function openOccurrenceFromCompanion(item) {
        if (!item || !item.id) return
        mainWin.show()
        mainWin.raise()
        mainWin.requestActivate()
        appState.updateSettings({ selectedTab: "timetable" })
        if (item.weekNumber && item.weekNumber > 0) appState.selectWeek(item.weekNumber)
        if (item.dayOfWeek && item.dayOfWeek > 0) appState.setSelectedDayOfWeek(item.dayOfWeek)
        Qt.callLater(function() {
            timetableView.selectedOccurrenceId = String(item.id || "")
            timetableView.scrollToCardById(String(item.id || ""))
            mainWin.placePopoverForItem(item)
        })
    }

    property var popoverAnchorRect: null
    property string popoverPreferredEdge: "bottom"

    function placePopover(x, y) {
        popoverAnchorRect = null
        popover.arrowEdge = "bottom"
        popover.x = Math.max(12, Math.min(mainWin.width - popover.width - 12, x - popover.width / 2))
        popover.y = Math.max(12, Math.min(mainWin.height - popover.height - 80, y - 20))
        popover.open()
    }

    function layoutPopoverAtAnchor() {
        if (!popover.visible || !popoverAnchorRect) return
        var rect = popoverAnchorRect
        var edge = popoverPreferredEdge
        var pw = popover.width
        var ph = popover.height
        var margin = 12
        var bottomLimit = mainWin.height - 72
        var x = rect.x + rect.width / 2 - pw / 2
        var y = rect.y + rect.height / 2 - ph / 2
        if (edge === "left" || edge === "right") {
            if (edge === "left") {
                x = rect.x - pw - margin
                if (x < margin) {
                    edge = "right"
                    x = rect.x + rect.width + margin
                }
            } else {
                x = rect.x + rect.width + margin
                if (x + pw > mainWin.width - margin) {
                    edge = "left"
                    x = rect.x - pw - margin
                }
            }
            if (x < margin || x + pw > mainWin.width - margin) {
                x = rect.x + rect.width / 2 - pw / 2
                edge = "bottom"
                y = rect.y + rect.height + margin
                if (y + ph > bottomLimit) {
                    edge = "top"
                    y = rect.y - ph - margin
                }
            }
        } else if (edge === "top") {
            y = rect.y - ph - margin
            if (y < margin) {
                edge = "bottom"
                y = rect.y + rect.height + margin
            }
        } else {
            y = rect.y + rect.height + margin
            if (y + ph > bottomLimit) {
                edge = "top"
                y = rect.y - ph - margin
            }
        }
        popover.arrowEdge = edge
        popover.x = Math.max(margin, Math.min(mainWin.width - pw - margin, x))
        popover.y = Math.max(margin, Math.min(bottomLimit - ph, y))
    }

    function placePopoverForRect(rect, preferredEdge, item) {
        popoverAnchorRect = rect
        popoverPreferredEdge = preferredEdge || "bottom"
        popover.item = item
        popover.arrowEdge = popoverPreferredEdge
        popover.open()
        // The popup height settles only after its content has been laid out
        // (wrapped text can report a transient height before widths resolve),
        // so position on the next tick and re-center whenever the height changes.
        Qt.callLater(mainWin.layoutPopoverAtAnchor)
    }

    function placePopoverForItem(item) {
        var rect = timetableView.cardRectForItem(item)
        var edge = timetableView.preferredPopoverEdge(item)
        placePopoverForRect(rect, edge, item)
    }

    function openLazyDialog(loader, callback) {
        if (!loader.active) loader.active = true
        if (loader.item) {
            if (callback) callback(loader.item)
            else loader.item.open()
        }
    }

    // Lazily-created dialogs keep their full QML trees (and any charts/fonts)
    // alive after closing. Reclaim that memory once they have been hidden for a
    // while, without sacrificing the fast first open.
    function unloadClosedLazyDialogs() {
        const loaders = [
            courseDlgLoader, itemDlgLoader, pasteJsonDlgLoader,
            entityMgrLoader, settingsDlgLoader, appearanceDlgLoader,
            profilesDlgLoader, semesterCreateDlgLoader, semesterSectionsDlgLoader,
            semesterDlgLoader, importPreviewDlgLoader, widgetDlgLoader
        ]
        let unloaded = false
        for (let i = 0; i < loaders.length; ++i) {
            const loader = loaders[i]
            if (loader && loader.active && loader.item && loader.item.visible === false) {
                loader.active = false
                unloaded = true
            }
        }
        if (unloaded) ProcessMemory.scheduleCleanup()
    }

    function openCourseEditorFor(course) {
        if (!course || !course.id) return
        var scheds = course.schedules || []
        var first = scheds.length > 0 ? scheds[0] : ({})
        openLazyDialog(courseDlgLoader, function(d) {
            d.openEditCourse({
                courseId: course.id,
                scheduleId: first.id || "",
                date: appState.todayDate,
                title: course.name || "",
                teacher: course.teacher || "",
                location: first.classroom || "",
                color: course.color || "#4F46E5",
                notes: course.notes || "",
                credit: course.credit || 0,
                dayOfWeek: first.dayOfWeek || 1,
                startSection: first.startSection || 1,
                endSection: first.endSection || 2
            }, false)
        })
    }

    function toggleCompanionWindow(globalPos) {
        if (companionWin.visible) {
            companionWin.visible = false
            return
        }
        var screenW = mainWin.screen ? mainWin.screen.width : Screen.width
        var screenH = mainWin.screen ? mainWin.screen.height : Screen.height
        if (globalPos && (globalPos.x > 0 || globalPos.y > 0)) {
            companionWin.x = Math.max(12, Math.min(screenW - companionWin.width - 12,
                                                   globalPos.x - companionWin.width / 2))
            companionWin.y = Math.max(32, Math.min(screenH - companionWin.height - 12,
                                                   globalPos.y + 10))
        } else {
            companionWin.x = screenW - companionWin.width - 18
            companionWin.y = 34
        }
        appState.refreshLiveSnapshots()
        companionWin.visible = true
        companionWin.raise()
        companionWin.requestActivate()
    }

    Shortcut { sequences: ["Ctrl+1"]; onActivated: appState.updateSettings({ selectedTab: "timetable" }) }
    Shortcut { sequences: ["Ctrl+2"]; onActivated: appState.updateSettings({ selectedTab: "schedule" }) }
    Shortcut {
        sequences: ["Ctrl+3"]
        onActivated: {
            if (mainWin.settings.enableStudyModule) appState.updateSettings({ selectedTab: "study" })
        }
    }
    Shortcut {
        sequences: ["Ctrl+R", "F5"]
        onActivated: {
            if (appState.syncConfig.provider && appState.syncConfig.provider !== "none") {
                appState.triggerCloudSync()
            } else {
                appState.jumpToCurrentWeek()
            }
        }
    }
    Shortcut { sequences: ["Ctrl+T"]; onActivated: appState.jumpToCurrentWeek() }
    Shortcut { sequences: ["Ctrl+[", "Alt+Left"]; onActivated: appState.previousWeek() }
    Shortcut { sequences: ["Ctrl+]", "Alt+Right"]; onActivated: appState.nextWeek() }
    Shortcut { sequences: ["Ctrl+N"]; onActivated: mainWin.openLazyDialog(courseDlgLoader, function(d) { d.openNewCourse(appState.selectedDayOfWeek, 1) }) }
    Shortcut { sequences: ["Ctrl+,"]; onActivated: mainWin.openLazyDialog(settingsDlgLoader) }

    // Wallpaper background (ApplicationWindow.color already fills the base surface)
    WallpaperBackground {
        anchors.fill: parent
    }

    // Main content
    Column {
        anchors.fill: parent
        spacing: 0

        Item {
            id: contentHost
            width: parent.width
            height: parent.height

            MainToolbar {
                id: toolbar
                width: parent.width
                visible: mainWin.activeTab === "timetable"
                leftInset: 40
                backdropItem: contentHost
                onOpenAddCourse: mainWin.openLazyDialog(courseDlgLoader, function(d) { d.openNewCourse(appState.selectedDayOfWeek, 1) })
                onOpenAddCalendarEvent: mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewEvent() })
                onOpenAddTask: mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewTask() })
                onOpenSectionProfiles: mainWin.openLazyDialog(profilesDlgLoader)
                onOpenSettings: mainWin.openLazyDialog(settingsDlgLoader)
                onOpenEntityManager: mainWin.openLazyDialog(entityMgrLoader)
                onOpenAppearance: mainWin.openLazyDialog(appearanceDlgLoader)
                onOpenWidgets: mainWin.openLazyDialog(widgetDlgLoader)
                onOpenManageSemesters: mainWin.openLazyDialog(semesterDlgLoader)
                onOpenCreateSemester: mainWin.openLazyDialog(semesterCreateDlgLoader, function(d) { d.openCreate() })
                onOpenImportFile: importFileDialog.open()
                onOpenPasteJson: mainWin.openLazyDialog(pasteJsonDlgLoader)
                onOpenExportIcs: exportIcsDialog.open()
                onOpenExportBackup: exportBackupDialog.open()
                onOpenSyncSettings: mainWin.openLazyDialog(settingsDlgLoader, function(d) { d.openCategory("sync") })
            }

            TimetableGridView {
                id: timetableView
                objectName: "timetableView"
                anchors.top: toolbar.visible ? toolbar.bottom : parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                visible: opacity > 0.01
                opacity: mainWin.activeTab === "timetable" ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                onCardClicked: function(item, x, y) {
                    timetableView.selectedOccurrenceId = String(item.id || "")
                    mainWin.placePopoverForItem(item)
                }
                onEmptySlotClicked: function(day, section, kind) {
                    if (kind === "event") mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewEvent() })
                    else mainWin.openLazyDialog(courseDlgLoader, function(d) { d.openNewCourse(day, section) })
                }
                onQuickImport: importFileDialog.open()
            }

            Loader {
                id: agendaLoader
                objectName: "agendaLoader"
                anchors.fill: parent
                active: mainWin.agendaLoaded
                visible: opacity > 0.01
                opacity: mainWin.activeTab === "schedule" ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                sourceComponent: TodayAgendaView {
                    leftInset: 40
                    onOpenAddEvent: mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewEvent() })
                    onOpenAddTask: mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewTaskStandalone() })
                    onOpenEditTask: function(taskId) {
                        mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openEditTask(taskId) })
                    }
                    onInspectOccurrence: function(item) {
                        popover.item = item
                        popover.arrowEdge = "bottom"
                        mainWin.placePopover(mainWin.width / 2, 180)
                    }
                    onInspectOccurrenceAt: function(item, x, y, w, h) {
                        mainWin.placePopoverForRect({ x: x, y: y, width: w, height: h }, "right", item)
                    }
                }
            }

            Loader {
                id: studyLoader
                objectName: "studyLoader"
                anchors.fill: parent
                active: mainWin.studyLoaded
                visible: opacity > 0.01
                opacity: mainWin.activeTab === "study" ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                sourceComponent: StudyFocusView {
                    leftInset: 40
                    pageActive: mainWin.activeTab === "study" && mainWin.visible
                                && mainWin.visibility !== Window.Minimized
                    onOpenAddTask: mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewTaskStandalone() })
                }
            }
        }
    }

    // Bottom WakeUp tab bar
    BottomTabBar {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 7
        height: 54
        selectedTab: mainWin.activeTab
        backdropItem: contentHost
        tabs: {
            var out = [
                { id: "schedule", label: "日程" },
                { id: "timetable", label: "课程" }
            ]
            if (!!mainWin.settings.enableStudyModule) out.push({ id: "study", label: "学习" })
            return out
        }
        onSelected: function(id) {
            if (id === "schedule") appState.jumpToCurrentWeek()
            appState.updateSettings({ selectedTab: id })
        }
    }

    // Toast
    Rectangle {
        id: toast
        property bool isError: false
        visible: opacity > 0.01
        opacity: 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 72
        width: Math.min(mainWin.width - 48, toastLabel.implicitWidth + 32)
        height: 36
        radius: 18
        color: isError ? "#E11D48" : (Theme.darkMode ? "#1E232B" : "#0F172A")
        border.width: 0.5
        border.color: isError ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.14)
        z: 5000

        Behavior on opacity { NumberAnimation { duration: 150 } }

        Text {
            id: toastLabel
            anchors.centerIn: parent
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            color: "#FFFFFF"
            elide: Text.ElideRight
            width: Math.min(implicitWidth, mainWin.width - 80)
        }

        Timer {
            id: toastTimer
            interval: 3200
            onTriggered: toast.opacity = 0
        }
    }

    Connections {
        target: appState
        function onMinuteTick() {
            mainWin.unloadClosedLazyDialogs()
        }
        function onToastChanged() {
            if (appState.toastMessage.length > 0) {
                toastLabel.text = appState.toastMessage
                toast.isError = appState.toastIsError
                toast.opacity = 1
                toastTimer.restart()
            } else {
                toast.opacity = 0
            }
        }
        function onShowMainWindowRequested(tab) {
            companionWin.visible = false
            mainWin.show()
            mainWin.raise()
            mainWin.requestActivate()
        }
        function onOpenSettingsRequested() {
            companionWin.visible = false
            mainWin.show()
            mainWin.raise()
            mainWin.requestActivate()
            mainWin.openLazyDialog(settingsDlgLoader)
        }
        function onOpenReminderRequested(plan) {
            var tab = String(plan.targetTab || "timetable")
            mainWin.show()
            mainWin.raise()
            mainWin.requestActivate()
            if (tab === "timetable") {
                var item = appState.reminderOccurrence(plan)
                Qt.callLater(function() {
                    timetableView.selectedOccurrenceId = String(item.id || "")
                    mainWin.placePopoverForItem(item)
                })
            } else if (tab === "schedule") {
                Qt.callLater(function() {
                    popover.item = plan
                    mainWin.placePopover(mainWin.width / 2, 180)
                })
            }
        }
    }

    CoursePopover {
        id: popover
        backdropItem: contentHost
        parent: mainWin.contentItem
        onHeightChanged: if (visible && mainWin.popoverAnchorRect) Qt.callLater(mainWin.layoutPopoverAtAnchor)
        onWidthChanged: if (visible && mainWin.popoverAnchorRect) Qt.callLater(mainWin.layoutPopoverAtAnchor)
        onClosed: {
            mainWin.popoverAnchorRect = null
            timetableView.selectedOccurrenceId = ""
            if (agendaLoader.item) agendaLoader.item.selectedOccurrenceId = ""
        }
        onRequestEdit: function(item) {
            popover.close()
            if (item.sourceType === "calendarEvent") {
                mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openEditEvent(item.calendarEventId) })
            } else {
                mainWin.openLazyDialog(courseDlgLoader, function(d) { d.openEditCourse(item, false) })
            }
        }
        onRequestReschedule: function(item) {
            popover.close()
            mainWin.openLazyDialog(courseDlgLoader, function(d) { d.openEditCourse(item, true) })
        }
        onRequestRestore: function(item) {
            popover.close()
            appState.restoreCancelledOccurrence(item.courseId, item.scheduleId, item.date)
        }
        onRequestConfirmStop: function(item) {
            mainWin.showConfirm("确定停掉本次课程吗？",
                                "停课仅影响本次课时，您可以在详情卡片中随时点击「恢复本次上课」改回。",
                                [
                                    { text: "确认停课 (可随时恢复)", value: "stop", destructive: true },
                                    { text: "取消", value: "cancel" }
                                ],
                                function(value) {
                                    if (value !== "stop") return
                                    popover.close()
                                    appState.cancelCourseOccurrence(item.courseId, item.scheduleId, "thisOnly", item.date)
                                })
        }
        onRequestConfirmDelete: function(item) {
            var recurring = item.isRecurring === true
            var actions = []
            var msg = "确定要删除「" + (item.title || "") + "」吗？此操作无法撤销。"
            if (recurring) {
                msg = item.sourceType === "calendarEvent"
                        ? "此日程为周期性重复安排，请选择要删除的范围。"
                        : "此课程在学期中多次上课，请选择要删除的课时范围。"
                actions.push({ text: item.sourceType === "calendarEvent" ? "仅删除此日程" : "仅删除本次课时", value: "thisOnly" })
                actions.push({ text: item.sourceType === "calendarEvent" ? "删除此日程及随后的所有日程" : "删除本次及随后所有课时", value: "thisAndFuture" })
                actions.push({ text: item.sourceType === "calendarEvent" ? "删除所有日程" : "彻底删除课程", value: "all", destructive: true })
            } else {
                actions.push({ text: item.sourceType === "calendarEvent" ? "删除日程" : "删除课程", value: "all", destructive: true })
            }
            actions.push({ text: "取消", value: "cancel" })
            mainWin.showConfirm(item.sourceType === "calendarEvent" ? "删除日程" : "删除课程", msg, actions,
                                function(value) {
                                    if (value === "cancel") return
                                    popover.close()
                                    if (item.sourceType === "calendarEvent") {
                                        appState.deleteCalendarEvent(item.calendarEventId, value, item.recurrenceOriginDate || item.date)
                                    } else if (value === "all") {
                                        appState.deleteCourse(item.courseId)
                                    } else {
                                        appState.cancelCourseOccurrence(item.courseId, item.scheduleId, value, item.date)
                                    }
                                })
        }
        onRequestDeleteScope: function(item, scope) {
            popover.close()
            if (item.sourceType === "calendarEvent") {
                appState.deleteCalendarEvent(item.calendarEventId, scope, item.recurrenceOriginDate || item.date)
            } else if (scope === "all") {
                appState.deleteCourse(item.courseId)
            } else {
                appState.cancelCourseOccurrence(item.courseId, item.scheduleId, scope, item.date)
            }
        }
        onRequestStartFocus: function(item) {
            popover.close()
            appState.startFocusForCourse(item.courseId || "", item.title || "")
        }
    }

    ConfirmDialog {
        id: confirmDialog
        onActionTriggered: function(value) {
            if (typeof mainWin.confirmCallback === "function") mainWin.confirmCallback(value)
            mainWin.confirmCallback = null
        }
    }

    TrayCompanionPopup {
        id: companionWin
        visible: false
        onRequestOpenMainWindow: { mainWin.show(); mainWin.raise(); mainWin.requestActivate() }
        onRequestOpenOccurrence: function(item) { mainWin.openOccurrenceFromCompanion(item) }
        onRequestQuickAdd: {
            mainWin.show()
            mainWin.raise()
            mainWin.openLazyDialog(courseDlgLoader, function(d) { d.openNewCourse(appState.selectedDayOfWeek, 1) })
        }
        onRequestOpenSettings: {
            mainWin.show()
            mainWin.raise()
            mainWin.openLazyDialog(settingsDlgLoader)
        }
        onRequestQuit: Qt.quit()
    }

    // Lazy-loaded modal sheets: instantiated on first open for fast startup and lower idle RSS.
    Loader {
        id: courseDlgLoader
        active: false
        sourceComponent: CourseEditDialog {}
    }
    Loader {
        id: itemDlgLoader
        active: false
        sourceComponent: ScheduleItemDialog {}
    }
    Loader {
        id: pasteJsonDlgLoader
        active: false
        sourceComponent: PasteJsonDialog {
            onImportStaged: mainWin.openLazyDialog(importPreviewDlgLoader)
        }
    }
    Loader {
        id: entityMgrLoader
        active: false
        sourceComponent: EntityManagerDialog {
            onOpenAddCourse: mainWin.openLazyDialog(courseDlgLoader, function(d) { d.openNewCourse(appState.selectedDayOfWeek, 1) })
            onOpenAddEvent: mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewEvent() })
            onOpenAddTask: mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openNewTask() })
            onRequestEditCourse: function(course) {
                close()
                mainWin.openCourseEditorFor(course)
            }
            onRequestEditEvent: function(event) {
                close()
                mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openEditEvent(event.id) })
            }
            onRequestEditTask: function(task) {
                close()
                mainWin.openLazyDialog(itemDlgLoader, function(d) { d.openEditTask(task) })
            }
        }
    }
    Loader {
        id: settingsDlgLoader
        objectName: "settingsDlgLoader"
        active: false
        sourceComponent: SettingsDialog {
            onOpenAppearance: mainWin.openLazyDialog(appearanceDlgLoader)
            onOpenProfiles: mainWin.openLazyDialog(profilesDlgLoader)
        }
    }
    Loader {
        id: appearanceDlgLoader
        active: false
        sourceComponent: AppearanceDialog {
            onChooseWallpaperFile: wallpaperFileDialog.open()
        }
    }
    Loader {
        id: profilesDlgLoader
        active: false
        sourceComponent: TimetableProfilesDialog {}
    }
    Loader {
        id: semesterCreateDlgLoader
        active: false
        sourceComponent: SemesterCreateDialog {
            onCreated: {
                if (semesterDlgLoader.item) semesterDlgLoader.item.close()
            }
        }
    }
    Loader {
        id: semesterSectionsDlgLoader
        active: false
        sourceComponent: SemesterSectionsDialog {}
    }
    Loader {
        id: semesterDlgLoader
        active: false
        sourceComponent: SemesterManagerDialog {
            onRequestCreateSemester: mainWin.openLazyDialog(semesterCreateDlgLoader, function(d) { d.openCreate() })
            onOpenSemesterSections: mainWin.openLazyDialog(semesterSectionsDlgLoader, function(d) { d.openEditor() })
            onRequestConfirmDeleteSemester: function(semester) {
                mainWin.showConfirm("删除课表", "确定要删除「" + semester.name + "」吗？此操作无法撤销。",
                                    [
                                        { text: "删除课表", value: "delete", destructive: true },
                                        { text: "取消", value: "cancel" }
                                    ],
                                    function(value) {
                                        if (value === "delete") appState.deleteSemester(semester.id)
                                    })
            }
        }
    }
    Loader {
        id: widgetDlgLoader
        active: false
        sourceComponent: WidgetDialog {}
    }
    Loader {
        id: importPreviewDlgLoader
        active: false
        sourceComponent: ImportPreviewDialog {}
    }

    FileDialog {
        id: importFileDialog
        title: "选择要导入的课表或日历文件"
        nameFilters: ["ClassFlow / ICS / JSON (*.classflow *.ics *.json)", "All files (*)"]
        onAccepted: {
            if (appState.stageImportFile(selectedFile)) {
                mainWin.openLazyDialog(importPreviewDlgLoader)
            }
        }
    }

    FileDialog {
        id: exportIcsDialog
        title: "导出为 ICS 日历"
        fileMode: FileDialog.SaveFile
        nameFilters: ["iCalendar (*.ics)"]
        onAccepted: appState.exportIcsFile(selectedFile)
    }

    FileDialog {
        id: exportBackupDialog
        title: "导出完整 .classflow 备份"
        fileMode: FileDialog.SaveFile
        nameFilters: ["ClassFlow Backup (*.classflow)"]
        onAccepted: appState.exportBackupFile(selectedFile)
    }

    FileDialog {
        id: wallpaperFileDialog
        title: "选择自定义壁纸图片"
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: appState.chooseWallpaperAsync(selectedFile)
    }

    ReminderHudWindow {}
    FocusPillWindow {}

}
