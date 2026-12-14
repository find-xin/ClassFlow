import QtQuick
import QtQuick.Layouts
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

    property var widgetData: ({})
    property bool loading: true
    property string loadError: ""

    function entry() {
        return widgetData.ongoing || widgetData.next || null
    }

    function statusText() {
        if (widgetData.ongoing) return "进行中 · 还剩 " + (widgetData.ongoing.remainingMinutes || 0) + " 分钟"
        if (widgetData.next) return "下一项 · " + (widgetData.next.startsInText || "") + "后"
        return "今日暂无安排"
    }

    function refresh() {
        if (loading && Object.keys(widgetData).length > 0) return
        loading = true
        var source = "classflow --widget-data"
        if (executable.connectedSources.indexOf(source) < 0)
            executable.connectSource(source)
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

    onExpandedChanged: function(expanded) {
        if (expanded) refresh()
    }

    Component.onCompleted: refresh()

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
                    if (root.widgetData.ongoing) return (root.widgetData.ongoing.remainingMinutes || 0) + "m"
                    if (root.widgetData.next) return (root.widgetData.next.startsInMinutes || 0) + "m"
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
            onOpenRequested: root.openApp()
            onItemRequested: function(itemId) { root.openItem(itemId) }
        }

        // Only poll while the full widget is instantiated. Compact panel
        // representations use the data fetched at load/expand time.
        Timer {
            interval: 60000
            repeat: true
            running: true
            triggeredOnStart: true
            onTriggered: root.refresh()
        }

        // Roll the bundled 14-day payload over at local midnight without
        // waiting for the next `classflow --widget-data` refresh.
        Timer {
            id: midnightRolloverTimer
            interval: Math.max(1000, root.msUntilNextMidnight())
            repeat: false
            running: true
            onTriggered: {
                widgetCard.clockTick += 1
                interval = Math.max(1000, root.msUntilNextMidnight())
                restart()
            }
        }
    }
}
