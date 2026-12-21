import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// macOS-style focus clock card: mode switch, target selection, ring, plan,
/// duration presets, quote and session actions. Session state and persistence
/// stay in StudyFocusView; this card emits intent and receives bound values.
Rectangle {
    id: root

    property string effectiveMode: "pomodoro"
    property bool hasSession: false
    property bool isRunning: false
    property bool isPaused: false
    property var activeTask: null
    property int selectedMinutes: 25
    property string displayTime: "00:00"
    property real ringProgress: 0
    property string focusDetailText: ""
    property string focusPhaseText: ""
    property string quoteText: ""
    property bool floatingOn: false

    signal modeSelected(string mode)
    signal minutesSelected(int minutes)
    signal targetMenuRequested()
    signal floatingToggled()
    signal startOrPauseRequested()
    signal stopRequested()
    signal resetRequested()

    width: parent ? parent.width : 0
    height: Math.max(540, focusCardContent.implicitHeight + 48)
    radius: 16
    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
    border.width: 0.6
    border.color: Theme.alpha(Theme.textPrimary, 0.09)

    Column {
        id: focusCardContent
        x: 22
        y: 20
        width: parent.width - 44
        spacing: 16

        // top controls
        Item {
            width: parent.width
            height: 34

            FocusModeSelector {
                anchors.left: parent.left
                anchors.top: parent.top
                effectiveMode: root.effectiveMode
                locked: root.hasSession
                onModeSelected: function(mode) { root.modeSelected(mode) }
            }

            Row {
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: 10

                Rectangle {
                    id: targetButton
                    width: targetRow.implicitWidth + 24
                    height: 28
                    radius: 14
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.70)

                    Row {
                        id: targetRow
                        anchors.centerIn: parent
                        spacing: 6

                        AppIcon {
                            name: "target"
                            iconSize: 12
                            color: Theme.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: root.activeTask
                                  ? ("目标：" + root.activeTask.title)
                                  : "点击关联目标待办..."
                            font.family: Theme.fontFamily
                            font.pixelSize: root.activeTask ? 13 : 12
                            font.weight: root.activeTask ? Font.DemiBold : Font.Medium
                            color: root.activeTask ? Theme.textPrimary : Theme.textSecondary
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, 260)
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Rectangle {
                            visible: root.activeTask !== null
                                     && !!(root.activeTask.courseName || "").length
                            width: activeCourseTag.implicitWidth + 10
                            height: 16
                            radius: 8
                            color: Theme.alpha(Theme.accent, 0.12)
                            anchors.verticalCenter: parent.verticalCenter
                            Text {
                                id: activeCourseTag
                                anchors.centerIn: parent
                                text: root.activeTask ? (root.activeTask.courseName || "") : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                color: Theme.accent
                            }
                        }

                        Text {
                            visible: root.activeTask !== null
                            text: (root.activeTask
                                   ? (root.activeTask.totalFocusMinutes + "/" + root.activeTask.targetMinutes + "m")
                                   : "")
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        AppIcon {
                            name: "chevron-down"
                            iconSize: 9
                            color: Theme.textSecondary
                            iconOpacity: 0.6
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.targetMenuRequested()
                    }
                }

                PillButton {
                    text: "悬浮计时"
                    variant: root.floatingOn ? "tinted" : "material"
                    fillColor: root.floatingOn ? "transparent"
                                          : Theme.alpha(Theme.textPrimary, 0.10)
                    iconName: "smartphone"
                    iconSize: 12
                    fontSize: 12
                    horizontalPadding: 10
                    verticalPadding: 5
                    colorOverride: root.floatingOn ? Theme.accent : Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: root.floatingToggled()
                }

                Rectangle {
                    width: phaseLabel.implicitWidth + 18
                    height: 26
                    radius: 13
                    color: root.isRunning ? Theme.alpha(Theme.accent, 0.12)
                           : (root.isPaused ? Theme.alpha(Theme.amberAccent, 0.12)
                              : Theme.alpha(Theme.textSecondary, 0.12))
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        id: phaseLabel
                        anchors.centerIn: parent
                        text: root.hasSession ? root.focusPhaseText : "准备就绪"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: root.isRunning ? Theme.accent
                               : (root.isPaused ? Theme.amberAccent : Theme.textSecondary)
                    }
                }
            }
        }

        FocusRing {
            progress: root.ringProgress
            displayTime: root.displayTime
            phaseText: {
                if (root.effectiveMode === "count_up")
                    return root.isRunning ? "已专注" : "正向计时"
                if (root.isPaused) return "已暂停"
                return root.isRunning ? "剩余时间" : "准备就绪"
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: planLabel.implicitWidth + 24
            height: 26
            radius: 13
            color: Theme.alpha(Theme.textPrimary, 0.05)

            Text {
                id: planLabel
                anchors.centerIn: parent
                text: {
                    if (root.hasSession) return root.focusDetailText
                    if (root.effectiveMode === "count_up") {
                        return root.activeTask
                            ? ("目标 " + root.activeTask.targetMinutes + " 分钟 · 随时可结算")
                            : "正向心流 · 实时记录专注时长"
                    }
                    return "计划专注 " + root.selectedMinutes + " 分钟"
                }
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textSecondary
            }
        }

        // duration presets
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            visible: !root.isRunning && !root.hasSession && root.effectiveMode !== "count_up"

            Repeater {
                model: [15, 25, 45, 60]

                delegate: PillButton {
                    required property int modelData
                    text: modelData + "m"
                    variant: root.selectedMinutes === modelData ? "primary" : "material"
                    fontSize: 12
                    horizontalPadding: 12
                    verticalPadding: 5
                    onClicked: {
                        if (!root.hasSession) {
                            root.minutesSelected(modelData)
                        }
                    }
                }
            }

            Rectangle {
                width: 62
                height: 28
                radius: 14
                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)

                Row {
                    anchors.centerIn: parent
                    spacing: 3
                    TextInput {
                        id: customMinutes
                        width: 28
                        text: String(root.selectedMinutes)
                        font.family: Theme.monoFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        horizontalAlignment: TextInput.AlignHCenter
                        anchors.verticalCenter: parent.verticalCenter
                        onEditingFinished: {
                            var value = parseInt(text, 10)
                            if (!isNaN(value)) root.selectedMinutes = Math.max(1, Math.min(360, value))
                            text = String(root.selectedMinutes)
                        }
                    }
                    Text {
                        text: "m"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 40
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.quoteText
            font.family: "Noto Serif CJK SC"
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.textSecondary
            opacity: 0.85
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12

            PillButton {
                text: root.isRunning ? "暂停专注"
                      : (root.hasSession ? "继续专注" : "开始专注")
                iconName: root.isRunning ? "pause" : "play"
                iconSize: 13
                variant: "primary"
                fontSize: 15
                horizontalPadding: 32
                verticalPadding: 10
                onClicked: root.startOrPauseRequested()
            }

            PillButton {
                visible: root.hasSession
                text: "结算"
                variant: "material"
                iconName: "check"
                iconSize: 12
                fontSize: 13
                horizontalPadding: 16
                verticalPadding: 8
                onClicked: root.stopRequested()
            }

            GhostIconButton {
                visible: root.hasSession
                iconName: "rotate-ccw"
                iconSize: 14
                buttonSize: 34
                tip: "重置当前专注"
                onClicked: root.resetRequested()
            }
        }
    }
}
