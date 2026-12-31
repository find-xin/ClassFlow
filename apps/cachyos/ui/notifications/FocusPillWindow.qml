import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import ClassFlow

/// Compact app-level focus pill, mirroring the macOS floating focus HUD while
/// remaining a normal Qt tool window on Linux.
Window {
    id: pill

    objectName: "focusPillWindow"
    width: 304
    height: 56
    visible: appState.focusHasSession
             && !!appState.settingsMap.enableFloatingFocusPill
             && !appState.focusPillHiddenForSession
    color: "transparent"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    title: "ClassFlow 专注"
    x: Math.max(8, Screen.width - width - 18)
    y: 18

    readonly property bool blurAvailable: WindowEffects.blurBehindAvailable()

    function updateBlurRegion() {
        if (!pill.visible) return
        WindowEffects.setBlurRegion(pill, [
            { "x": 0, "y": 0, "width": pill.width, "height": pill.height }
        ], 14)
    }

    Component.onCompleted: if (pill.visible) Qt.callLater(updateBlurRegion)
    onVisibleChanged: {
        if (visible) Qt.callLater(updateBlurRegion)
        else WindowEffects.setBlurBehind(pill, false)
    }
    onWidthChanged: if (visible) Qt.callLater(updateBlurRegion)
    onHeightChanged: if (visible) Qt.callLater(updateBlurRegion)

    readonly property string accentHex: appState.focusIsPaused
                                        ? "#FF9F0A"
                                        : (appState.focusMode === "count_up" ? "#56A3A6" : ("#" + Theme.colorHex(Theme.accent)))

    readonly property string secondaryLine: {
        if (!appState.focusHasSession) return ""
        var title = appState.activeTaskTitle || ""
        if (appState.focusMode === "count_up") {
            var target = appState.focusTargetMinutes
            return target > 0 ? title + " · 目标 " + target + "m" : title
        }
        var total = Math.max(0, appState.focusElapsedSeconds)
        var hours = Math.floor(total / 3600)
        var mins = Math.floor((total % 3600) / 60)
        var secs = total % 60
        var elapsed = hours > 0
                    ? hours + "小时" + (mins > 0 ? mins + "分" : "")
                    : (mins > 0
                       ? (secs > 0 && mins < 10 ? mins + "分" + secs + "秒" : mins + "分钟")
                       : secs + "秒")
        return "已专注 " + elapsed + " · " + title
    }

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Theme.darkMode
            ? Qt.rgba(0.10, 0.11, 0.14, pill.blurAvailable ? 0.88 : 0.98)
            : Qt.rgba(1, 1, 1, pill.blurAvailable ? 0.86 : 0.98)
        border.width: 1
        border.color: Theme.alpha(pill.accentHex, 0.28)

        Rectangle {
            id: progressTrack
            height: 3
            radius: 1.5
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            color: Theme.alpha(Theme.textPrimary, 0.08)

            Rectangle {
                id: progress
                height: parent.height
                radius: parent.radius
                anchors.left: parent.left
                anchors.top: parent.top
                width: parent.width * (appState.focusMode === "count_up"
                                       ? 1.0 : Math.max(0.001, appState.focusProgress))
                color: pill.accentHex
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
        }

        RowLayout {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: progressTrack.top
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Item {
                Layout.preferredWidth: 12
                Layout.fillHeight: true
                AppIcon {
                    anchors.centerIn: parent
                    name: "menu"
                    iconSize: 10
                    color: Theme.textSecondary
                    iconOpacity: 0.65
                }
                DragHandler {
                    target: null
                    onActiveChanged: if (active) pill.startSystemMove()
                }
            }

            Rectangle {
                Layout.preferredWidth: 8
                Layout.preferredHeight: 8
                Layout.alignment: Qt.AlignVCenter
                radius: 4
                color: pill.accentHex
            }

            Column {
                Layout.fillWidth: true
                Layout.minimumWidth: 90
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Row {
                    spacing: 5
                    Text {
                        text: appState.focusDisplayTime
                        font.family: Theme.monoFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }
                    Rectangle {
                        height: 15
                        radius: 7.5
                        width: modeLabel.implicitWidth + 10
                        color: Theme.alpha(pill.accentHex, 0.14)
                        Text {
                            id: modeLabel
                            anchors.centerIn: parent
                            text: appState.focusIsPaused ? "已暂停"
                                  : (appState.focusMode === "count_up" ? "正向" : "剩余")
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: pill.accentHex
                        }
                    }
                }
                Text {
                    width: parent.width
                    text: pill.secondaryLine
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                    elide: Text.ElideRight
                }
            }

            Row {
                Layout.preferredWidth: 88
                Layout.alignment: Qt.AlignVCenter
                spacing: 5

                Repeater {
                    model: [
                        { icon: appState.focusIsPaused ? "play" : "pause",
                          tint: pill.accentHex, action: "toggle" },
                        { icon: "check", tint: Theme.greenAccent, action: "finish" },
                        { icon: "x", tint: Theme.textSecondary, action: "hide" }
                    ]

                    delegate: Item {
                        required property var modelData
                        width: 26
                        height: 26
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: 13
                            color: Theme.alpha(modelData.tint, 0.14)
                        }
                        AppIcon {
                            anchors.centerIn: parent
                            name: modelData.icon
                            iconSize: 11
                            color: modelData.tint
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.action === "toggle") {
                                    if (appState.focusIsPaused) appState.resumeFocus()
                                    else appState.pauseFocus()
                                } else if (modelData.action === "finish") {
                                    appState.stopFocus(true)
                                } else {
                                    appState.hideFocusPillForSession()
                                }
                            }
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.rightMargin: 104
            cursorShape: Qt.PointingHandCursor
            onClicked: appState.requestOpenTab("study")
        }
    }
}
