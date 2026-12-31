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
    height: Math.min(568, Math.max(96, (contentLoader.item ? contentLoader.item.implicitHeight : 120) + 20))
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

    function updateBlurRegion() {
        if (!visible) return
        WindowEffects.setBlurRegion(popupWin, [
            { "x": 0, "y": 0, "width": popupWin.width, "height": popupWin.height }
        ], 14)
    }

    onVisibleChanged: {
        if (visible) {
            openedAtMs = Date.now()
            appState.refreshLiveSnapshots()
            contentLoaded = true
            companionContentUnloadTimer.stop()
            Qt.callLater(updateBlurRegion)
        } else {
            showCompleted = false
            showLater = false
            WindowEffects.setBlurBehind(popupWin, false)
            if (contentLoaded) companionContentUnloadTimer.restart()
        }
    }
    onHeightChanged: if (visible) Qt.callLater(updateBlurRegion)
    onWidthChanged: if (visible) Qt.callLater(updateBlurRegion)

    // Keep the companion instant on quick reopen, but release its full tree
    // (lists, cards and effects) after it has stayed closed for a while.
    Timer {
        id: companionContentUnloadTimer
        interval: 300000
        repeat: false
        onTriggered: {
            if (!popupWin.visible && popupWin.contentLoaded) {
                popupWin.contentLoaded = false
                ProcessMemory.scheduleCleanup()
            }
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

    Component.onCompleted: if (visible) Qt.callLater(updateBlurRegion)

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

    Rectangle {
        id: panel
        anchors.fill: parent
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
            CompanionFocusBanner {
                width: parent.width
                focusSubtitle: popupWin.focusSubtitle
                onOpenStudyRequested: {
                    appState.requestOpenTab("study")
                    popupWin.visible = false
                }
            }

            // All-day strip
            CompanionAllDayStrip {
                width: parent.width
                items: snap.allDayItems || []
                onOpenRequested: function(item) {
                    popupWin.visible = false
                    popupWin.requestOpenOccurrence(item)
                }
            }

            // Completed collapsible
            CompanionCompletedSection {
                width: parent.width
                entries: snap.completed || []
                count: snap.completedCount || 0
                expanded: popupWin.showCompleted
                onToggleRequested: popupWin.showCompleted = !popupWin.showCompleted
                onOpenRequested: function(entry) {
                    popupWin.visible = false
                    popupWin.requestOpenOccurrence(entry)
                }
            }

            // Ongoing card
            CompanionOngoingCard {
                width: parent.width
                visible: !!snap.hasOngoing
                entry: snap.ongoing || ({})
                concurrentCount: snap.concurrentCount || 0
                onOpenRequested: function(entry) {
                    popupWin.visible = false
                    popupWin.requestOpenOccurrence(entry)
                }
                onFocusRequested: function(entry) {
                    popupWin.visible = false
                    popupWin.requestOpenMainWindow()
                }
            }

            // Next card
            CompanionNextCard {
                width: parent.width
                visible: !!snap.hasNext
                entry: snap.next || ({})
                onOpenRequested: function(entry) {
                    popupWin.visible = false
                    popupWin.requestOpenOccurrence(entry)
                }
            }

            // Later section
            CompanionLaterSection {
                width: parent.width
                entries: snap.later || []
                count: snap.laterCount || 0
                expanded: popupWin.showLater
                onToggleRequested: popupWin.showLater = !popupWin.showLater
                onOpenRequested: function(entry) {
                    popupWin.visible = false
                    popupWin.requestOpenOccurrence(entry)
                }
            }

            // Empty state
            CompanionEmptyState {
                width: parent.width
                completedCount: snap.completedCount || 0
                hasOngoing: !!snap.hasOngoing
                hasNext: !!snap.hasNext
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
                opacity: 0.4
            }

            // Footer
            CompanionFooter {
                width: parent.width
                onOpenMainRequested: {
                    popupWin.visible = false
                    popupWin.requestOpenMainWindow()
                }
                onQuickAddRequested: {
                    popupWin.visible = false
                    popupWin.requestQuickAdd()
                }
                onSettingsRequested: {
                    popupWin.visible = false
                    popupWin.requestOpenSettings()
                }
                onQuitRequested: {
                    popupWin.visible = false
                    popupWin.requestQuit()
                }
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
