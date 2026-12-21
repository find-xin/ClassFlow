import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Qt.labs.platform as Platform
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami
import "."

PlasmoidItem {
    id: root

    Plasmoid.icon: "org.classflow.ClassFlow"
    Plasmoid.title: "ClassFlow 课表"
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            id: smartModeAction
            text: "智能双视图"
            checkable: true
            onTriggered: root.setWidgetDisplayMode("smart")
        },
        PlasmaCore.Action {
            id: coursesOnlyModeAction
            text: "仅课程"
            checkable: true
            onTriggered: root.setWidgetDisplayMode("coursesOnly")
        },
        PlasmaCore.Action {
            id: focusedGridModeAction
            text: "聚焦周表"
            checkable: true
            onTriggered: root.setWidgetDisplayMode("focusedGrid")
        },
        PlasmaCore.Action {
            id: modeSeparator
            isSeparator: true
        },
        PlasmaCore.Action {
            id: autoRangeAction
            text: "时间轴：智能适配"
            checkable: true
            onTriggered: root.setWidgetTimeRangeMode("auto")
        },
        PlasmaCore.Action {
            id: fullDayRangeAction
            text: "时间轴：全天 08:00-23:00"
            checkable: true
            onTriggered: root.setWidgetTimeRangeMode("fullDay")
        }
    ]

    property var widgetData: ({})
    property var liveSnapshot: ({})
    property bool loading: true
    property bool refreshPending: false
    property string loadError: ""
    property string widgetLayoutMode: "large"

    // Watch the local ClassFlow database so settings/schedule saves refresh
    // the desktop widget immediately instead of waiting for the 5-minute poll.
    readonly property url databaseFolder: {
        var base = String(Platform.StandardPaths.writableLocation(Platform.StandardPaths.GenericDataLocation))
        if (base.length > 0 && base.charAt(base.length - 1) === "/")
            base = base.substring(0, base.length - 1)
        return base + "/classflow"
    }

    readonly property bool extraLargeLayout: widgetLayoutMode === "xl"

    readonly property string widgetDisplayMode: {
        var data = activeData()
        var extra = data.extraLargeDisplayMode
        var raw = extraLargeLayout && extra !== undefined && extra !== null && extra !== ""
                  ? extra : data.weekDisplayMode
        return (raw === "smart" || raw === "coursesOnly") ? raw : "focusedGrid"
    }

    readonly property string widgetTimeRangeMode: {
        var data = activeData()
        var extra = data.extraLargeTimeRangeMode
        var raw = extraLargeLayout && extra !== undefined && extra !== null && extra !== ""
                  ? extra : data.weekTimeRangeMode
        return raw === "fullDay" ? "fullDay" : "auto"
    }

    function activeData() {
        return (liveSnapshot && liveSnapshot.date) ? liveSnapshot : widgetData
    }

    function entry() {
        var data = activeData()
        return data.ongoing || data.next || null
    }

    function minutesText(minutes) {
        var m = Math.max(0, Math.round(Number(minutes) || 0))
        if (m < 60) return m + " 分钟"
        var h = Math.floor(m / 60)
        var rem = m % 60
        return rem === 0 ? (h + " 小时") : (h + " 小时 " + rem + " 分钟")
    }

    function statusText() {
        var data = activeData()
        if (data.ongoing) return "进行中 · 还剩 " + (data.ongoing.remainingMinutes || 0) + " 分钟"
        if (data.next) return "下一项 · " + minutesText(data.next.startsInMinutes) + "后"
        return "今日暂无安排"
    }

    function refresh(force) {
        if (loading && executable.connectedSources.length > 0) {
            if (force) refreshPending = true
            return
        }
        if (!force && loading && Object.keys(widgetData).length > 0) return
        loading = true
        var source = "classflow --widget-data"
        if (executable.connectedSources.indexOf(source) < 0)
            executable.connectSource(source)
    }

    function syncModeActions() {
        smartModeAction.checked = widgetDisplayMode === "smart"
        coursesOnlyModeAction.checked = widgetDisplayMode === "coursesOnly"
        focusedGridModeAction.checked = widgetDisplayMode === "focusedGrid"
        autoRangeAction.checked = widgetTimeRangeMode !== "fullDay"
        fullDayRangeAction.checked = widgetTimeRangeMode === "fullDay"
    }

    function runWidgetCommand(command) {
        if (commandRunner.connectedSources.indexOf(command) < 0)
            commandRunner.connectSource(command)
    }

    function setWidgetDisplayMode(mode) {
        var flag = extraLargeLayout ? "--set-widget-extra-large-display-mode"
                                    : "--set-widget-display-mode"
        runWidgetCommand("classflow " + flag + " " + mode)
    }

    function setWidgetTimeRangeMode(range) {
        var flag = extraLargeLayout ? "--set-widget-extra-large-time-range"
                                    : "--set-widget-time-range"
        runWidgetCommand("classflow " + flag + " " + range)
    }

    function openApp() {
        var source = "classflow"
        if (launcher.connectedSources.indexOf(source) < 0)
            launcher.connectSource(source)
    }

    function msUntilNextMidnight() {
        var now = new Date()
        var next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 0, 0, 1, 0)
        return Math.max(1000, next.getTime() - now.getTime())
    }

    function msUntilNextMinute() {
        var now = new Date()
        return Math.max(1000, (60 - now.getSeconds()) * 1000 - now.getMilliseconds() + 50)
    }

    function openItem(itemId) {
        var id = String(itemId || "").replace(/[^A-Za-z0-9_-]/g, "")
        var source = id.length > 0 ? ("classflow --open-item " + id) : "classflow"
        if (launcher.connectedSources.indexOf(source) < 0)
            launcher.connectSource(source)
    }

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            try {
                var parsed = JSON.parse(String(data["stdout"] || "{}"))
                if (parsed.error) {
                    loadError = String(parsed.error)
                } else {
                    root.widgetData = parsed
                    loadError = ""
                }
            } catch (e) {
                root.loadError = String(e)
            }
            root.loading = false
            executable.disconnectSource(sourceName)
            if (root.refreshPending) {
                root.refreshPending = false
                root.refresh(true)
            }
        }
    }

    Plasma5Support.DataSource {
        id: launcher
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            launcher.disconnectSource(sourceName)
        }
    }

    Plasma5Support.DataSource {
        id: commandRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            commandRunner.disconnectSource(sourceName)
            root.refresh(true)
            root.syncModeActions()
        }
    }

    FolderListModel {
        id: databaseWatcher
        folder: root.databaseFolder
        nameFilters: ["database.json"]
        showDirs: false
        showFiles: true
        showHidden: false
    }

    Repeater {
        model: databaseWatcher
        delegate: Item {
            required property var modelData
            readonly property string signature: String(modelData.fileModified || "")
                                                + ":" + String(modelData.fileSize || "")
            onSignatureChanged: databaseRefreshTimer.restart()
        }
    }

    Timer {
        id: databaseRefreshTimer
        interval: 300
        repeat: false
        onTriggered: root.refresh(true)
    }

    onExpandedChanged: function(expanded) {
        if (expanded) refresh()
    }

    Component.onCompleted: {
        refresh()
        syncModeActions()
        Plasmoid.contextualActionsAboutToShow.connect(syncModeActions)
    }

    toolTipMainText: "ClassFlow 课表"
    toolTipSubText: statusText()

    compactRepresentation: Item {
        implicitWidth: compactRow.implicitWidth + Kirigami.Units.smallSpacing * 2
        implicitHeight: Kirigami.Units.iconSizes.smallMedium

        RowLayout {
            id: compactRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                source: "org.classflow.ClassFlow"
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: implicitWidth
            }

            PlasmaComponents.Label {
                visible: !!root.entry()
                text: {
                    var data = root.activeData()
                    if (data.ongoing) return (data.ongoing.remainingMinutes || 0) + "m"
                    if (data.next) return (data.next.startsInMinutes || 0) + "m"
                    return ""
                }
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                opacity: 0.85
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: Item {
        id: fullRoot

        // Compact desktop default: a 5-day timetable at ~648×360. Wider
        // widgets switch to the full 7-day grid; very short ones fall back
        // to the agenda instead of squeezing seven unreadable columns.
        implicitWidth: Kirigami.Units.gridUnit * 31
        implicitHeight: Kirigami.Units.gridUnit * 15
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        Layout.minimumHeight: Kirigami.Units.gridUnit * 14
        Layout.preferredWidth: Kirigami.Units.gridUnit * 31
        Layout.preferredHeight: Kirigami.Units.gridUnit * 15
        Layout.maximumWidth: Kirigami.Units.gridUnit * 46
        Layout.maximumHeight: Kirigami.Units.gridUnit * 28

        WidgetCard {
            id: widgetCard
            anchors.fill: parent
            widgetData: root.widgetData
            onEffectiveDataChanged: root.liveSnapshot = effectiveData
            onLayoutModeChanged: root.widgetLayoutMode = layoutMode
            Component.onCompleted: {
                root.liveSnapshot = effectiveData
                root.widgetLayoutMode = layoutMode
            }
            onOpenRequested: root.openApp()
            onItemRequested: function(itemId) { root.openItem(itemId) }
        }

        // Update countdowns/ongoing state from the bundled 14-day payload
        // locally each wall-clock minute; no subprocess is needed.
        Timer {
            id: minuteClockTimer
            interval: Math.max(1000, root.msUntilNextMinute())
            repeat: false
            running: true
            onTriggered: {
                widgetCard.clockTick += 1
                interval = Math.max(1000, root.msUntilNextMinute())
                restart()
            }
        }

        // Only poll the database periodically while the full widget is
        // instantiated (expanding the applet also refreshes immediately).
        Timer {
            id: dataRefreshTimer
            interval: 300000
            repeat: true
            running: true
            onTriggered: root.refresh()
        }

        // Roll the bundled 14-day payload over at local midnight and fetch the
        // new day's all-day/next-week data without waiting for the next poll.
        Timer {
            id: midnightRolloverTimer
            interval: Math.max(1000, root.msUntilNextMidnight())
            repeat: false
            running: true
            onTriggered: {
                root.refresh()
                widgetCard.clockTick += 1
                interval = Math.max(1000, root.msUntilNextMidnight())
                restart()
            }
        }
    }
}
