import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.icon: "org.classflow.ClassFlow"
    Plasmoid.title: "ClassFlow 课表"
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    property var widgetData: ({})
    property bool loading: true
    property string loadError: ""

    function colorFromHex(hexValue, alpha) {
        var hex = String(hexValue || "#56A3A6").replace("#", "")
        if (hex.length !== 6) hex = "56A3A6"
        var r = parseInt(hex.substring(0, 2), 16) / 255
        var g = parseInt(hex.substring(2, 4), 16) / 255
        var b = parseInt(hex.substring(4, 6), 16) / 255
        return Qt.rgba(r, g, b, alpha === undefined ? 1.0 : alpha)
    }

    // Height-aware card typography mirrored from macOS Build 50-53 widget rules.
    function cardTitlePixelSize(cardHeight) {
        if (cardHeight >= 44) return 9.5
        if (cardHeight >= 30) return 8.5
        return 8
    }

    function cardTitleLineLimit(cardHeight) {
        return cardHeight >= 44 ? 3 : 2
    }

    function cardFooterPixelSize(cardHeight) {
        return cardHeight >= 30 ? 7.5 : 7
    }

    function entry() {
        return widgetData.ongoing || widgetData.next || null
    }

    function statusText() {
        if (widgetData.ongoing) return "进行中 · 还剩 " + (widgetData.ongoing.remainingMinutes || 0) + " 分钟"
        if (widgetData.next) return "下一项 · " + (widgetData.next.startsInText || "") + "后"
        return "今日暂无安排"
    }

    function weekdayText() {
        var value = String(widgetData.date || "")
        if (value.length < 10) return ""
        var d = new Date(value + "T00:00:00")
        if (isNaN(d.getTime())) return ""
        return ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][d.getDay()]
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

    Timer {
        interval: 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    onExpandedChanged: {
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

        implicitWidth: Kirigami.Units.gridUnit * 22
        implicitHeight: Kirigami.Units.gridUnit * 15
        Layout.minimumWidth: Kirigami.Units.gridUnit * 17
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.preferredHeight: Kirigami.Units.gridUnit * 15
        Layout.maximumWidth: Kirigami.Units.gridUnit * 40
        Layout.maximumHeight: Kirigami.Units.gridUnit * 24

        readonly property bool darkTheme: (Kirigami.Theme.backgroundColor.r
                                           + Kirigami.Theme.backgroundColor.g
                                           + Kirigami.Theme.backgroundColor.b) < 1.5
        readonly property var entryData: root.entry()
        readonly property var todayData: root.widgetData.today || []
        readonly property var weekData: root.widgetData.weekSchedule || []
        readonly property color accent: entryData ? root.colorFromHex(entryData.color)
                                                  : root.colorFromHex("#FF5A5F")
        readonly property color secondary: Qt.rgba(Kirigami.Theme.textColor.r,
                                                   Kirigami.Theme.textColor.g,
                                                   Kirigami.Theme.textColor.b, 0.62)
        readonly property string layoutMode: (width >= 600 && height >= 340) ? "week"
                                             : (width >= 500 && height >= 280 ? "today" : "next")
        readonly property real cardWidth: layoutMode === "week" ? Math.min(width, 660)
                                          : (layoutMode === "today" ? Math.min(width, 620)
                                                                    : Math.min(width, 360))
        readonly property real cardHeight: layoutMode === "week" ? Math.min(height, 410)
                                           : (layoutMode === "today" ? Math.min(height, 320)
                                                                     : Math.min(height, 260))

        Item {
            id: widgetCard
            width: fullRoot.cardWidth
            height: fullRoot.cardHeight
            anchors.centerIn: parent

            Rectangle {
                anchors.fill: parent
                radius: 18
                gradient: Gradient {
                    GradientStop { position: 0.0; color: fullRoot.darkTheme ? "#2B2D33" : "#FCFDFF" }
                    GradientStop { position: 1.0; color: fullRoot.darkTheme ? "#1D1F24" : "#ECF1F8" }
                }
                border.width: 1
                border.color: fullRoot.darkTheme ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.72)
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.openApp()
            }

            Loader {
                anchors.fill: parent
                sourceComponent: fullRoot.layoutMode === "week" ? weekComponent
                                 : (fullRoot.layoutMode === "today" ? todayComponent : nextComponent)
            }
        }

        Component {
            id: nextComponent

            Item {
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            text: root.widgetData.week ? ("第" + root.widgetData.week + "周 · " + root.weekdayText()) : "ClassFlow"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: fullRoot.secondary
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            implicitWidth: nextStatus.implicitWidth + 16
                            implicitHeight: 20
                            radius: 10
                            color: root.widgetData.ongoing ? Qt.rgba(0.20, 0.78, 0.35, 0.16)
                                   : (root.widgetData.next ? Qt.rgba(1, 0.62, 0.04, 0.16)
                                      : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06))
                            PlasmaComponents.Label {
                                id: nextStatus
                                anchors.centerIn: parent
                                text: root.widgetData.ongoing ? "上课中"
                                      : (root.widgetData.next ? "下一节" : "已结课")
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                color: root.widgetData.ongoing ? "#248A3D"
                                       : (root.widgetData.next ? "#D97706" : fullRoot.secondary)
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        visible: !!fullRoot.entryData
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            Layout.alignment: Qt.AlignTop
                            width: 3.5
                            height: 24
                            radius: 2
                            color: fullRoot.accent
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: fullRoot.entryData ? (fullRoot.entryData.title || "") : ""
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            color: Kirigami.Theme.textColor
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        visible: !!fullRoot.entryData
                        Layout.fillWidth: true
                        spacing: 5
                        Rectangle {
                            visible: !!(fullRoot.entryData && fullRoot.entryData.location)
                            implicitWidth: nextRoom.implicitWidth + 12
                            implicitHeight: 20
                            radius: 6
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
                            Row {
                                id: nextRoom
                                anchors.centerIn: parent
                                spacing: 3
                                PlasmaComponents.Label { text: "📍"; font.pixelSize: 8; anchors.verticalCenter: parent.verticalCenter }
                                PlasmaComponents.Label {
                                    text: fullRoot.entryData ? (fullRoot.entryData.location || "") : ""
                                    font.pixelSize: 10
                                    color: fullRoot.secondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                        Rectangle {
                            visible: !!(fullRoot.entryData && fullRoot.entryData.teacher)
                            implicitWidth: nextTeacher.implicitWidth + 12
                            implicitHeight: 20
                            radius: 6
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
                            Row {
                                id: nextTeacher
                                anchors.centerIn: parent
                                spacing: 3
                                PlasmaComponents.Label { text: "👤"; font.pixelSize: 8; anchors.verticalCenter: parent.verticalCenter }
                                PlasmaComponents.Label {
                                    text: fullRoot.entryData ? (fullRoot.entryData.teacher || "") : ""
                                    font.pixelSize: 10
                                    color: fullRoot.secondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    ColumnLayout {
                        visible: !fullRoot.entryData
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignLeft
                        spacing: 4
                        Kirigami.Icon {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            source: root.widgetData.completedCount > 0 ? "checkmark" : "view-calendar"
                            color: "#FF5A5F"
                        }
                        PlasmaComponents.Label {
                            text: root.widgetData.completedCount > 0 ? "今日课程已结束" : "今日暂无课程"
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            color: Kirigami.Theme.textColor
                        }
                        PlasmaComponents.Label {
                            text: root.widgetData.completedCount > 0 ? "享受美好的空闲时光吧 ✨" : "点击打开 ClassFlow 查看完整周课表"
                            font.pixelSize: 11
                            color: fullRoot.secondary
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            text: fullRoot.entryData
                                  ? ("第 " + (fullRoot.entryData.startSection || 1) + "-" + (fullRoot.entryData.endSection || 1) + " 节")
                                  : ""
                            font.pixelSize: 10
                            color: fullRoot.secondary
                        }
                        Item { Layout.fillWidth: true }
                        PlasmaComponents.Label {
                            text: fullRoot.entryData ? (fullRoot.entryData.timeRangeText || "") : ""
                            font.family: "monospace"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Kirigami.Theme.textColor
                        }
                    }
                }
            }
        }

        Component {
            id: todayComponent

            Item {
                Row {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 12

                    Item {
                        width: 86
                        height: parent.height

                        Rectangle {
                            width: 46
                            height: 20
                            radius: 10
                            color: Qt.rgba(1, 0.35, 0.37, 0.12)
                            PlasmaComponents.Label {
                                anchors.centerIn: parent
                                text: root.widgetData.week ? ("第" + root.widgetData.week + "周") : "本周"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: "#FF5A5F"
                            }
                        }

                        PlasmaComponents.Label {
                            id: todayDayNumber
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -14
                            text: {
                                var value = String(root.widgetData.date || "")
                                return value.length >= 10 ? String(parseInt(value.substring(8, 10), 10)) : ""
                            }
                            font.pixelSize: 34
                            font.weight: Font.Bold
                            color: Kirigami.Theme.textColor
                        }

                        Row {
                            anchors.top: todayDayNumber.bottom
                            anchors.topMargin: 2
                            spacing: 3
                            PlasmaComponents.Label {
                                text: root.weekdayText()
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: Kirigami.Theme.textColor
                            }
                            PlasmaComponents.Label {
                                text: {
                                    var value = String(root.widgetData.date || "")
                                    return value.length >= 10 ? (parseInt(value.substring(5, 7), 10) + "月") : ""
                                }
                                font.pixelSize: 10
                                color: fullRoot.secondary
                                anchors.baseline: parent.bottom
                            }
                        }

                        Rectangle {
                            width: todayCountLabel.implicitWidth + 12
                            height: 19
                            radius: 9.5
                            anchors.bottom: parent.bottom
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
                            PlasmaComponents.Label {
                                id: todayCountLabel
                                anchors.centerIn: parent
                                text: "今日 " + fullRoot.todayData.length + " 项"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: fullRoot.secondary
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        height: parent.height
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
                    }

                    Item {
                        width: parent.width - 86 - 1 - 24
                        height: parent.height

                        Column {
                            width: parent.width
                            spacing: 5
                            visible: fullRoot.todayData.length > 0

                            Repeater {
                                model: fullRoot.todayData.slice(0, 4)
                                delegate: Item {
                                    required property var modelData
                                    width: parent.width
                                    height: 42

                                    Row {
                                        anchors.fill: parent
                                        spacing: 7
                                        Rectangle {
                                            width: 3.5
                                            height: 28
                                            radius: 2
                                            color: root.colorFromHex(modelData.color)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Item {
                                            width: parent.width - 11
                                            height: parent.height
                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width
                                                spacing: 1
                                                Row {
                                                    spacing: 4
                                                    PlasmaComponents.Label {
                                                        text: modelData.title || ""
                                                        font.pixelSize: 11
                                                        font.weight: Font.Bold
                                                        color: Kirigami.Theme.textColor
                                                        elide: Text.ElideRight
                                                        width: Math.min(implicitWidth, parent.parent.width - 52)
                                                    }
                                                    Rectangle {
                                                        visible: !!modelData.isOngoing
                                                        width: ongoingLabel.implicitWidth + 8
                                                        height: 15
                                                        radius: 7.5
                                                        color: Qt.rgba(0.20, 0.78, 0.35, 0.16)
                                                        PlasmaComponents.Label {
                                                            id: ongoingLabel
                                                            anchors.centerIn: parent
                                                            text: "上课中"
                                                            font.pixelSize: 8
                                                            font.weight: Font.Bold
                                                            color: "#248A3D"
                                                        }
                                                    }
                                                }
                                                PlasmaComponents.Label {
                                                    width: parent.width
                                                    text: (modelData.startTime || "") + " - " + (modelData.endTime || "")
                                                          + " · 第" + (modelData.startSection || 1) + "-" + (modelData.endSection || 1) + "节"
                                                          + (modelData.location ? (" · " + modelData.location) : "")
                                                    font.pixelSize: 9
                                                    color: fullRoot.secondary
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            visible: fullRoot.todayData.length === 0
                            anchors.centerIn: parent
                            spacing: 5
                            Kirigami.Icon {
                                width: 24
                                height: 24
                                anchors.horizontalCenter: parent.horizontalCenter
                                source: root.widgetData.completedCount > 0 ? "checkmark" : "view-calendar"
                                color: root.widgetData.completedCount > 0 ? "#34C759" : "#FF9500"
                            }
                            PlasmaComponents.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.widgetData.completedCount > 0 ? "今日安排已结束" : "今日无安排"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: Kirigami.Theme.textColor
                            }
                            PlasmaComponents.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.widgetData.completedCount > 0 ? "早点休息，明天加油 ✨" : "去图书馆或尽情放松吧 ☕"
                                font.pixelSize: 9
                                color: fullRoot.secondary
                            }
                        }
                    }
                }
            }
        }

        Component {
            id: weekComponent

            Item {
                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    Row {
                        width: parent.width
                        height: 18
                        spacing: 6
                        PlasmaComponents.Label {
                            text: root.widgetData.semester || "ClassFlow"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Kirigami.Theme.textColor
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Rectangle {
                            width: 46
                            height: 18
                            radius: 9
                            color: Qt.rgba(1, 0.35, 0.37, 0.12)
                            anchors.verticalCenter: parent.verticalCenter
                            PlasmaComponents.Label {
                                anchors.centerIn: parent
                                text: root.widgetData.week ? ("第" + root.widgetData.week + "周") : ""
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: "#FF5A5F"
                            }
                        }
                        Item { width: Math.max(1, parent.width - 300); height: 1 }
                        PlasmaComponents.Label {
                            text: {
                                var value = String(root.widgetData.date || "")
                                if (value.length < 10) return ""
                                return (parseInt(value.substring(5, 7), 10) + "月"
                                        + parseInt(value.substring(8, 10), 10) + "日 " + root.weekdayText())
                            }
                            font.pixelSize: 10
                            color: fullRoot.secondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
                    }

                    Row {
                        width: parent.width
                        height: parent.height - 27
                        spacing: 4

                        Repeater {
                            model: fullRoot.weekData
                            delegate: Item {
                                required property var modelData
                                width: (parent.width - 24) / 7
                                height: parent.height

                                Column {
                                    width: parent.width
                                    spacing: 2

                                    PlasmaComponents.Label {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: (modelData.dayName || "").replace("周", "")
                                        font.pixelSize: 8.5
                                        font.weight: modelData.date === root.widgetData.date ? Font.Bold : Font.Medium
                                        color: modelData.date === root.widgetData.date ? "#FF5A5F" : fullRoot.secondary
                                    }

                                    Item {
                                        width: parent.width
                                        height: 15

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 15
                                            height: 15
                                            radius: 7.5
                                            color: modelData.date === root.widgetData.date ? "#FF5A5F" : "transparent"
                                        }

                                        PlasmaComponents.Label {
                                            anchors.centerIn: parent
                                            text: {
                                                var value = String(modelData.date || "")
                                                return value.length >= 10 ? String(parseInt(value.substring(8, 10), 10)) : ""
                                            }
                                            font.pixelSize: 8.5
                                            font.weight: Font.Bold
                                            color: modelData.date === root.widgetData.date ? "#FFFFFF" : fullRoot.secondary
                                        }
                                    }

                                    Column {
                                        width: parent.width
                                        spacing: 2
                                        Repeater {
                                            model: modelData.courses.slice(0, 5)
                                            delegate: Rectangle {
                                                required property var modelData
                                                width: parent.width
                                                height: Math.max(24, (modelData.endSection - modelData.startSection + 1) * 10)
                                                radius: 4
                                                color: root.colorFromHex(modelData.color)

                                                Column {
                                                    anchors.fill: parent
                                                    anchors.margins: 3
                                                    spacing: 1
                                                    PlasmaComponents.Label {
                                                        width: parent.width
                                                        text: modelData.title || ""
                                                        font.pixelSize: root.cardTitlePixelSize(parent.parent.height)
                                                        font.weight: Font.Bold
                                                        color: "#FFFFFF"
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: root.cardTitleLineLimit(parent.parent.height)
                                                        elide: Text.ElideRight
                                                    }
                                                    PlasmaComponents.Label {
                                                        width: parent.width
                                                        visible: !!modelData.location && parent.parent.height >= 24
                                                        text: modelData.location || ""
                                                        font.pixelSize: root.cardFooterPixelSize(parent.parent.height)
                                                        color: Qt.rgba(1, 1, 1, 0.85)
                                                        elide: Text.ElideRight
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
        }
    }
}
