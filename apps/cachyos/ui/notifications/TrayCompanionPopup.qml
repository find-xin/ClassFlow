import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import ClassFlow

/// 300px tray companion, aligned with the macOS MenuBarCompanionView hierarchy:
/// focus banner → all-day → completed → ongoing → next → later → toolbar.
Window {
    id: popupWin
    objectName: "companionWindow"

    width: 300
    height: Math.min(568, Math.max(96, (contentLoader.item ? contentLoader.item.implicitHeight : 120) + 28))
    minimumWidth: 300
    maximumWidth: 300
    transientParent: null
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"

    property bool showCompleted: false
    property bool showLater: false
    property bool contentLoaded: false
    property double openedAtMs: 0

    onActiveChanged: {
        if (!active && visible && (Date.now() - openedAtMs > 350)) {
            visible = false
        }
    }

    onVisibleChanged: {
        if (visible) {
            openedAtMs = Date.now()
            contentLoaded = true
            WindowEffects.setBlurBehind(popupWin, true)
        } else {
            showCompleted = false
            showLater = false
        }
    }

    signal requestOpenMainWindow()
    signal requestOpenOccurrence(var item)
    signal requestQuickAdd()
    signal requestOpenSettings()
    signal requestQuit()

    Shortcut {
        sequences: ["Escape"]
        context: Qt.WindowShortcut
        onActivated: popupWin.visible = false
    }

    readonly property var snap: appState.companionSnapshot
    readonly property bool blurAvailable: WindowEffects.blurBehindAvailable()
    readonly property color surfaceColor: Theme.darkMode
        ? Qt.rgba(0.165, 0.165, 0.173, blurAvailable ? 0.86 : 0.98)
        : Qt.rgba(0.965, 0.965, 0.973, blurAvailable ? 0.84 : 0.98)

    Component.onCompleted: WindowEffects.setBlurBehind(popupWin, true)

    function compactDuration(totalSeconds) {
        var total = Math.max(0, totalSeconds)
        var hours = Math.floor(total / 3600)
        var mins = Math.floor((total % 3600) / 60)
        var secs = total % 60
        if (hours > 0) return hours + "小时" + (mins > 0 ? mins + "分" : "")
        if (mins > 0) return (secs > 0 && mins < 10) ? (mins + "分" + secs + "秒") : (mins + "分钟")
        return secs + "秒"
    }

    readonly property string focusSubtitle: {
        if (!appState.focusHasSession) return ""
        var elapsed = "已专注 " + compactDuration(appState.focusElapsedSeconds)
        if (appState.focusMode === "count_up") {
            return appState.focusTargetMinutes > 0
                   ? elapsed + " · 目标 " + appState.focusTargetMinutes + "m"
                   : elapsed
        }
        return elapsed + " · 还剩 " + compactDuration(appState.focusSecondsRemaining)
    }

    RectangularShadow {
        anchors.fill: panel
        radius: panel.radius
        blur: 30
        color: Qt.rgba(0, 0, 0, 0.24)
        offset: Qt.point(0, 10)
        z: -1
    }

    Rectangle {
        id: panel
        anchors.fill: parent
        anchors.topMargin: 8
        radius: 14
        color: popupWin.surfaceColor
        border.width: 0.75
        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.60)

        Loader {
            id: contentLoader
            active: popupWin.contentLoaded
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            sourceComponent: Column {
                id: mainColumn
                width: contentLoader.width
                spacing: 8

            // Focus session banner
            Item {
                visible: appState.focusHasSession
                width: parent.width
                height: 86

                Rectangle {
                    anchors.fill: parent
                    radius: 9
                    color: Theme.alpha(Theme.accent, 0.10)
                    border.width: 0.75
                    border.color: Theme.alpha(Theme.accent, 0.22)
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        appState.requestOpenTab("study")
                        popupWin.visible = false
                    }
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    Row {
                        width: parent.width
                        spacing: 7

                        AppIcon {
                            name: appState.focusIsPaused ? "pause" : "timer"
                            iconSize: 12
                            color: appState.focusIsPaused ? Theme.amberAccent : Theme.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            width: parent.width - 84
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text {
                                width: parent.width
                                text: appState.activeTaskTitle
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: popupWin.focusSubtitle
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                            }
                        }

                        Item { width: 1; height: 1 }

                        Text {
                            text: (appState.focusIsPaused ? "已暂停 " : "") + appState.focusDisplayTime
                            font.family: Theme.monoFamily
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: appState.focusIsPaused ? Theme.amberAccent : Theme.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 2.5
                        radius: 1.25
                        color: Theme.alpha(Theme.accent, 0.16)

                        Rectangle {
                            width: parent.width * (appState.focusMode === "count_up"
                                                   ? 1.0 : Math.max(0.001, appState.focusProgress))
                            height: parent.height
                            radius: parent.radius
                            color: Theme.accent
                        }
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 6

                        PillButton {
                            text: appState.focusIsPaused ? "继续" : "暂停"
                            iconName: appState.focusIsPaused ? "play" : "pause"
                            variant: "material"
                            fillColor: Theme.alpha(Theme.textPrimary, Theme.darkMode ? 0.14 : 0.08)
                            colorOverride: Theme.textPrimary
                            fontSize: 11
                            iconSize: 9
                            horizontalPadding: 8
                            verticalPadding: 3
                            minimumHeight: 22
                            onClicked: appState.focusIsPaused ? appState.resumeFocus() : appState.pauseFocus()
                        }

                        PillButton {
                            text: "结算"
                            iconName: "check"
                            variant: "material"
                            fillColor: Theme.alpha(Theme.greenAccent, 0.14)
                            colorOverride: Theme.greenAccent
                            fontSize: 11
                            iconSize: 9
                            horizontalPadding: 8
                            verticalPadding: 3
                            minimumHeight: 22
                            onClicked: appState.stopFocus(true)
                        }

                        Item { Layout.fillWidth: true }

                        PillButton {
                            text: "隐藏浮窗"
                            iconName: "panel-top"
                            variant: "material"
                            fillColor: Theme.alpha(Theme.textPrimary, Theme.darkMode ? 0.10 : 0.05)
                            colorOverride: Theme.textSecondary
                            fontSize: 11
                            iconSize: 9
                            horizontalPadding: 7
                            verticalPadding: 3
                            minimumHeight: 22
                            onClicked: appState.hideFocusPillForSession()
                        }
                    }
                }
            }

            // All-day strip
            Item {
                visible: (snap.allDayItems || []).length > 0
                width: parent.width
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: Qt.rgba(0, 0, 0, Theme.darkMode ? 0.18 : 0.04)
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    AppIcon {
                        name: "sun"
                        iconSize: 10
                        color: Theme.amberAccent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "全天"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Theme.textSecondary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: {
                            var titles = []
                            var list = snap.allDayItems || []
                            for (var i = 0; i < list.length; ++i) titles.push(list[i].title)
                            return titles.join("、")
                        }
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                        width: parent.width - 70
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var list = snap.allDayItems || []
                        if (list.length > 0) {
                            popupWin.visible = false
                            popupWin.requestOpenOccurrence(list[0])
                        }
                    }
                }
            }

            // Completed collapsible
            Column {
                visible: (snap.completedCount || 0) > 0
                width: parent.width
                spacing: 3

                Item {
                    width: parent.width
                    height: 26

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: Qt.rgba(0, 0, 0, Theme.darkMode ? 0.16 : 0.035)
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        AppIcon {
                            name: "circle-check"
                            iconSize: 10
                            color: Theme.textSecondary
                            iconOpacity: 0.75
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "已结束 " + (snap.completedCount || 0) + " 项"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Item { width: parent.width - 190; height: 1 }
                        Text {
                            text: {
                                var list = snap.completed || []
                                if (list.length === 0) return ""
                                var first = String(list[0].timeRangeText || "")
                                var last = String(list[list.length - 1].timeRangeText || "")
                                if (first.length === 0 || last.length === 0) return ""
                                var a = first.split("–")[0]
                                var b = last.split("–").pop()
                                return a + "–" + b
                            }
                            font.family: Theme.monoFamily
                            font.pixelSize: 10
                            color: Theme.textSecondary
                            opacity: 0.75
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        AppIcon {
                            name: popupWin.showCompleted ? "chevron-down" : "chevron-right"
                            iconSize: 9
                            color: Theme.textSecondary
                            iconOpacity: 0.7
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popupWin.showCompleted = !popupWin.showCompleted
                    }
                }

                ScrollView {
                    visible: popupWin.showCompleted
                    width: parent.width
                    height: Math.min(148, (snap.completed || []).length * 34)
                    clip: true
                    contentWidth: availableWidth
                    contentHeight: completedColumn.implicitHeight
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: SlimScrollBar { autoHide: true }

                    Column {
                        id: completedColumn
                        width: parent.width
                        spacing: 2

                        Repeater {
                            model: popupWin.showCompleted ? (snap.completed || []) : []
                            delegate: companionRow
                        }
                    }
                }
            }

            // Ongoing card
            Item {
                id: ongoingCard
                visible: !!snap.hasOngoing
                width: parent.width
                height: ongoingContent.implicitHeight + 20

                readonly property var entry: snap.ongoing || ({})
                readonly property color accent: entry.color || "#56A3A6"

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: Theme.alpha(ongoingCard.accent, Theme.darkMode ? 0.14 : 0.09)
                    border.width: 0.75
                    border.color: Theme.alpha(ongoingCard.accent, 0.20)
                }

                Column {
                    id: ongoingContent
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 6

                    Row {
                        width: parent.width
                        spacing: 6

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: ongoingCard.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "进行中 · 还剩 " + (ongoingCard.entry.remainingMinutes || 0) + " 分钟"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: ongoingCard.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Item { width: parent.width - 210; height: 1 }

                        Rectangle {
                            visible: appState.settingsMap.enableStudyModule !== false
                            width: focusPillRow.implicitWidth + 14
                            height: 21
                            radius: 10.5
                            color: Theme.alpha(ongoingCard.accent, 0.12)

                            Row {
                                id: focusPillRow
                                anchors.centerIn: parent
                                spacing: 3
                                AppIcon {
                                    name: "timer"
                                    iconSize: 9
                                    color: ongoingCard.accent
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: "专注"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: ongoingCard.accent
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    appState.startFocusForItem(ongoingCard.entry.title || "专注", "")
                                    popupWin.visible = false
                                    popupWin.requestOpenMainWindow()
                                }
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        Column {
                            width: parent.width - 110
                            spacing: 2

                            Text {
                                text: ongoingCard.entry.title || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                width: parent.width
                            }
                            Text {
                                visible: text.length > 0
                                text: {
                                    var base = ongoingCard.entry.subtitleText || ""
                                    if ((snap.concurrentCount || 0) > 0) {
                                        base = base.length > 0 ? base + " · +" + snap.concurrentCount + " 并行"
                                                                : "+" + snap.concurrentCount + " 项并行"
                                    }
                                    return base
                                }
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }

                        Text {
                            width: 96
                            text: ongoingCard.entry.timeRangeText || ""
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                            opacity: 0.8
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 2.5
                        radius: 1.25
                        color: Theme.alpha(ongoingCard.accent, 0.16)

                        Rectangle {
                            width: Math.max(4, parent.width * (ongoingCard.entry.progress || 0))
                            height: parent.height
                            radius: parent.radius
                            color: ongoingCard.accent
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        popupWin.visible = false
                        popupWin.requestOpenOccurrence(ongoingCard.entry)
                    }
                }
            }

            // Next card
            Item {
                id: nextCard
                visible: !!snap.hasNext
                width: parent.width
                height: nextContent.implicitHeight + 20

                readonly property var entry: snap.next || ({})
                readonly property bool soon: (entry.startsInMinutes || 999) <= 20
                readonly property color accent: soon ? Theme.amberAccent : (entry.color || "#56A3A6")

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: nextCard.soon
                           ? Qt.rgba(1, 0.62, 0.04, Theme.darkMode ? 0.14 : 0.08)
                           : Qt.rgba(0, 0, 0, Theme.darkMode ? 0.16 : 0.035)
                    border.width: nextCard.soon ? 0.75 : 0
                    border.color: Qt.rgba(1, 0.62, 0.04, 0.22)
                }

                Column {
                    id: nextContent
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 5

                    RowLayout {
                        width: parent.width
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            Layout.alignment: Qt.AlignVCenter
                            radius: 3
                            color: nextCard.accent
                        }
                        Text {
                            Layout.fillWidth: true
                            text: (nextCard.soon ? "即将开始 · " : "下一项 · ")
                                  + (nextCard.entry.startsInText || "") + "后"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: nextCard.soon ? Theme.amberAccent : Theme.textSecondary
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.preferredWidth: 86
                            text: nextCard.entry.timeRangeText || ""
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        text: nextCard.entry.title || ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        width: parent.width
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: text.length > 0
                        text: nextCard.entry.subtitleText || ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                        width: parent.width
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        popupWin.visible = false
                        popupWin.requestOpenOccurrence(nextCard.entry)
                    }
                }
            }

            // Later section
            Column {
                visible: (snap.laterCount || 0) > 0
                width: parent.width
                spacing: 3

                Item {
                    width: parent.width
                    height: 26
                    visible: (snap.laterCount || 0) > 2

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: Qt.rgba(0, 0, 0, Theme.darkMode ? 0.14 : 0.035)
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6
                        AppIcon {
                            name: "clock"
                            iconSize: 10
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "稍后还有 " + (snap.laterCount || 0) + " 项"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textPrimary
                            opacity: 0.86
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Item { width: parent.width - 130; height: 1 }
                        AppIcon {
                            name: popupWin.showLater ? "chevron-down" : "chevron-right"
                            iconSize: 9
                            color: Theme.textSecondary
                            iconOpacity: 0.7
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popupWin.showLater = !popupWin.showLater
                    }
                }

                ScrollView {
                    width: parent.width
                    height: Math.min(184, ((snap.laterCount || 0) <= 2 || popupWin.showLater
                                            ? (snap.later || []).length : 0) * 34)
                    visible: height > 0
                    clip: true
                    contentWidth: availableWidth
                    contentHeight: laterColumn.implicitHeight
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: SlimScrollBar { autoHide: true }

                    Column {
                        id: laterColumn
                        width: parent.width
                        spacing: 2

                        Repeater {
                            model: (snap.laterCount || 0) <= 2 || popupWin.showLater ? (snap.later || []) : []
                            delegate: companionRow
                        }
                    }
                }
            }

            // Empty state
            Item {
                visible: !snap.hasOngoing && !snap.hasNext
                width: parent.width
                height: 56

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    AppIcon {
                        name: (snap.completedCount || 0) > 0 ? "circle-check" : "coffee"
                        iconSize: 18
                        color: (snap.completedCount || 0) > 0 ? Theme.greenAccent : Theme.tealAccent
                        iconOpacity: 0.85
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            text: (snap.completedCount || 0) > 0 ? "今日安排已全部完成" : "今日暂无安排"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: (snap.completedCount || 0) > 0
                                  ? "已完成 " + snap.completedCount + " 项"
                                  : "点击下方 + 快速添加"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: Theme.textSecondary
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
                opacity: 0.4
            }

            // Footer
            RowLayout {
                width: parent.width
                height: 26
                spacing: 6

                PillButton {
                    text: "打开主课表"
                    variant: "primary"
                    fontSize: 12
                    horizontalPadding: 11
                    verticalPadding: 4
                    minimumHeight: 24
                    Layout.alignment: Qt.AlignVCenter
                    onClicked: {
                        popupWin.visible = false
                        popupWin.requestOpenMainWindow()
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    width: 24
                    height: 24
                    radius: 6
                    Layout.alignment: Qt.AlignVCenter
                    color: plusMouse.containsMouse
                           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10))
                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05))

                    AppIcon {
                        anchors.centerIn: parent
                        name: "plus"
                        iconSize: 12
                        color: plusMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
                    }
                    MouseArea {
                        id: plusMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            popupWin.visible = false
                            popupWin.requestQuickAdd()
                        }
                    }
                }

                Rectangle {
                    width: 24
                    height: 24
                    radius: 6
                    Layout.alignment: Qt.AlignVCenter
                    color: settingsMouse.containsMouse
                           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10))
                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05))

                    AppIcon {
                        anchors.centerIn: parent
                        name: "settings"
                        iconSize: 12
                        color: settingsMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
                    }
                    MouseArea {
                        id: settingsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            popupWin.visible = false
                            popupWin.requestOpenSettings()
                        }
                    }
                }

                Rectangle {
                    id: quitButton
                    width: quitLabel.implicitWidth + 16
                    height: 24
                    radius: 6
                    Layout.alignment: Qt.AlignVCenter
                    color: quitMouse.containsMouse
                           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10))
                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05))

                    Text {
                        id: quitLabel
                        anchors.centerIn: parent
                        text: "退出"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: quitMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
                    }

                    MouseArea {
                        id: quitMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            popupWin.visible = false
                            popupWin.requestQuit()
                        }
                    }
                }
            }
        }
        }
    }

    Component {
        id: companionRow

        Item {
            id: rowRoot
            width: parent ? parent.width : 280
            height: 34

            Rectangle {
                anchors.fill: parent
                radius: 7
                color: rowMouse.containsMouse ? Theme.hoverFill : "transparent"
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 7

                Rectangle {
                    Layout.preferredWidth: 6.5
                    Layout.preferredHeight: 6.5
                    Layout.alignment: Qt.AlignVCenter
                    radius: 3.25
                    color: modelData.color || Theme.accent
                }
                Column {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 1
                    Text {
                        text: modelData.title || ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                        width: parent.width
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: !!(modelData.subtitleText || "").length
                        text: modelData.subtitleText || ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.textSecondary
                        width: parent.width
                        elide: Text.ElideRight
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: modelData.timeRangeText || ""
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                    color: Theme.textSecondary
                }
            }

            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    popupWin.visible = false
                    popupWin.requestOpenOccurrence(modelData)
                }
            }
        }
    }

    Window {
        id: companionDismissLayer
        objectName: "companionDismissLayer"
        transientParent: null
        visible: popupWin.visible && Qt.platform.pluginName.indexOf("wayland") >= 0
        flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        color: "transparent"
        width: Screen.width
        height: Screen.height

        MouseArea {
            anchors.fill: parent
            onClicked: popupWin.visible = false
        }
    }
}
