import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Focus-session banner shown at the top of the tray companion window.
/// Mirrors the macOS MenuBarCompanionView focus subview.
Item {
    id: root

    property string focusSubtitle: ""
    signal openStudyRequested()

    visible: appState.focusHasSession
    height: 86
    implicitHeight: height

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
        onClicked: root.openStudyRequested()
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
                    text: root.focusSubtitle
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
