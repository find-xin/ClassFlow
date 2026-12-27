import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects
import ClassFlow

/// Non-activating reminder HUD, mirroring the macOS floating reminder cards.
Window {
    id: hud

    objectName: "reminderHudWindow"
    width: 368
    height: Math.max(1, Math.min(560, Math.max(0, cardColumn.implicitHeight)))
    visible: appState.activeReminders.length > 0
    color: "transparent"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    title: "ClassFlow 提醒"
    x: Math.max(8, Screen.width - width - 16)
    y: 52

    property int tick: 0

    readonly property bool blurAvailable: WindowEffects.blurBehindAvailable()

    function updateBlurRegion() {
        if (!hud.visible) return
        var rects = []
        for (var i = 0; i < cardRepeater.count; ++i) {
            var card = cardRepeater.itemAt(i)
            if (!card || !card.blurRect) continue
            rects.push(card.blurRect())
        }
        WindowEffects.setBlurRegion(hud, rects, 14)
    }

    Component.onCompleted: if (hud.visible) Qt.callLater(updateBlurRegion)
    onVisibleChanged: {
        if (visible) Qt.callLater(updateBlurRegion)
        else WindowEffects.setBlurBehind(hud, false)
    }
    onHeightChanged: if (hud.visible) Qt.callLater(updateBlurRegion)
    onWidthChanged: if (hud.visible) Qt.callLater(updateBlurRegion)

    Connections {
        target: appState
        function onRemindersChanged() { Qt.callLater(hud.updateBlurRegion) }
    }

    Timer {
        interval: 15000
        repeat: true
        running: hud.visible
        onTriggered: hud.tick++
    }

    function categoryLabel(category) {
        if (category === "class_alert") return "课程提醒"
        if (category === "calendar_event") return "日程提醒"
        if (category === "task_due") return "待办截止"
        if (category === "daily_briefing") return "今日概览"
        if (category === "focus_complete") return "专注完成"
        return "提醒预览"
    }

    function categoryIcon(category) {
        if (category === "class_alert") return "book-open"
        if (category === "calendar_event") return "calendar-days"
        if (category === "task_due") return "list-checks"
        if (category === "daily_briefing") return "sun"
        if (category === "focus_complete") return "circle-check"
        return "bell"
    }

    function displayTitle(title) {
        var text = String(title || "")
        var prefixes = ["日程提醒：", "即将上课：", "开始上课：", "待办提醒：", "稍后提醒："]
        for (var i = 0; i < prefixes.length; ++i) {
            if (text.indexOf(prefixes[i]) === 0) return text.substring(prefixes[i].length)
        }
        return text
    }

    function showSubtitle(plan) {
        if (!plan) return false
        return String(plan.subtitle || "").length > 0
    }

    function countdownText(plan) {
        // Read the tick counter so the QML binding re-evaluates on every
        // timer tick; Date.now() alone is not an observable dependency.
        var tick = hud.tick
        if (tick < 0) return ""
        if (!plan || plan.category === "daily_briefing") return plan ? (plan.subtitle || "") : ""
        if (plan.category === "focus_complete") return ""
        var now = Date.now() / 1000
        var delta = (plan.eventStartTime || 0) - now
        if (delta <= 45 && delta >= -180) return "现在开始"
        if (delta < -180) return "已开始 " + Math.floor(-delta / 60) + " 分钟"
        var mins = Math.ceil(delta / 60)
        if (mins < 60) return mins + " 分钟后"
        return Math.floor(mins / 60) + " 小时 " + (mins % 60) + " 分钟后"
    }

    Item {
        anchors.fill: parent

        Column {
            id: cardColumn
            x: 0
            y: 0
            width: parent.width
            spacing: 10

            Repeater {
                id: cardRepeater
                model: appState.activeReminders

                delegate: Item {
                    id: cardDelegate
                    required property var modelData
                    readonly property color accent: modelData.color || Theme.accent
                    width: cardColumn.width
                    height: cardBody.height

                    function blurRect() {
                        var p = cardDelegate.mapToItem(null, 0, 0)
                        return { "x": p.x, "y": p.y, "width": cardDelegate.width, "height": cardDelegate.height }
                    }

                    onHeightChanged: if (hud.visible) Qt.callLater(hud.updateBlurRegion)

                    Rectangle {
                        id: cardBody
                        width: parent.width
                        height: cardContent.implicitHeight + 24
                        radius: 14
                        color: Theme.darkMode
                            ? Qt.rgba(0.10, 0.11, 0.14, hud.blurAvailable ? 0.90 : 0.98)
                            : Qt.rgba(1, 1, 1, hud.blurAvailable ? 0.88 : 0.98)
                        border.width: 1
                        border.color: Theme.alpha(cardDelegate.accent, 0.32)

                        Rectangle {
                            width: 4
                            radius: 2
                            color: cardDelegate.accent
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.top: parent.top
                            anchors.topMargin: 12
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 12
                        }

                        Column {
                            id: cardContent
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 26
                            anchors.rightMargin: 12
                            anchors.topMargin: 12
                            spacing: 8

                            RowLayout {
                                width: parent.width
                                spacing: 6

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    height: 20
                                    radius: 10
                                    width: badgeRow.implicitWidth + 14
                                    color: Theme.alpha(cardDelegate.accent, 0.14)

                                    Row {
                                        id: badgeRow
                                        anchors.centerIn: parent
                                        spacing: 4
                                        AppIcon {
                                            name: hud.categoryIcon(cardDelegate.modelData.category)
                                            iconSize: 10
                                            color: cardDelegate.accent
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: hud.categoryLabel(cardDelegate.modelData.category)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: cardDelegate.accent
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    visible: !!hud.countdownText(cardDelegate.modelData)
                                    height: 20
                                    radius: 10
                                    width: countdownLabel.implicitWidth + 14
                                    color: Theme.alpha(cardDelegate.modelData.isStartAlert
                                                       ? Theme.redAccent : Theme.amberAccent, 0.12)

                                    Text {
                                        id: countdownLabel
                                        objectName: "hudCountdownLabel"
                                        anchors.centerIn: parent
                                        text: hud.countdownText(cardDelegate.modelData)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        color: cardDelegate.modelData.isStartAlert ? Theme.redAccent : Theme.amberAccent
                                    }
                                }

                                Item { Layout.fillWidth: true; height: 1 }

                                Item {
                                    Layout.alignment: Qt.AlignTop
                                    width: 22
                                    height: 22

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 11
                                        color: closeMouse.containsMouse
                                               ? Theme.alpha(Theme.textPrimary, 0.12)
                                               : Theme.alpha(Theme.textPrimary, 0.06)
                                    }
                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: "x"
                                        iconSize: 11
                                        color: Theme.textSecondary
                                    }
                                    MouseArea {
                                        id: closeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: appState.dismissReminder(cardDelegate.modelData.id)
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 3

                                Text {
                                    width: parent.width
                                    text: hud.displayTitle(cardDelegate.modelData.title)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                    color: Theme.textPrimary
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Text {
                                    objectName: "hudSubtitle"
                                    visible: hud.showSubtitle(cardDelegate.modelData)
                                    width: parent.width
                                    text: cardDelegate.modelData.subtitle || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    opacity: 0.85
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: !!(cardDelegate.modelData.body || "").length
                                    width: parent.width
                                    text: cardDelegate.modelData.body || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: Theme.textSecondary
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }

                            RowLayout {
                                width: parent.width
                                spacing: 6

                                PillButton {
                                    visible: cardDelegate.modelData.allowsSnooze === true
                                    text: "稍后 5 分钟"
                                    variant: "material"
                                    colorOverride: Theme.textSecondary
                                    tintColor: cardDelegate.accent
                                    fillColor: Theme.alpha(Theme.textPrimary, Theme.darkMode ? 0.10 : 0.06)
                                    cornerRadius: 7
                                    fontSize: 12
                                    horizontalPadding: 9
                                    verticalPadding: 5
                                    minimumHeight: 26
                                    onClicked: appState.snoozeReminder(cardDelegate.modelData.id, 5)
                                }
                                PillButton {
                                    visible: cardDelegate.modelData.allowsSnooze === true
                                    text: "稍后 10 分钟"
                                    variant: "material"
                                    colorOverride: Theme.textSecondary
                                    tintColor: cardDelegate.accent
                                    fillColor: Theme.alpha(Theme.textPrimary, Theme.darkMode ? 0.10 : 0.06)
                                    cornerRadius: 7
                                    fontSize: 12
                                    horizontalPadding: 9
                                    verticalPadding: 5
                                    minimumHeight: 26
                                    onClicked: appState.snoozeReminder(cardDelegate.modelData.id, 10)
                                }

                                Item { Layout.fillWidth: true; height: 1 }

                                PillButton {
                                    text: "查看"
                                    variant: "tinted"
                                    tintColor: cardDelegate.accent
                                    cornerRadius: 7
                                    fontSize: 12
                                    horizontalPadding: 9
                                    verticalPadding: 5
                                    minimumHeight: 26
                                    onClicked: appState.openReminder(cardDelegate.modelData.id)
                                }
                                PillButton {
                                    text: "知道了"
                                    variant: "primary"
                                    tintColor: cardDelegate.accent
                                    cornerRadius: 7
                                    fontSize: 12
                                    horizontalPadding: 9
                                    verticalPadding: 5
                                    minimumHeight: 26
                                    onClicked: appState.dismissReminder(cardDelegate.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
