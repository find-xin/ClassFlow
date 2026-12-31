import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Ongoing class card in the tray companion timeline.
Item {
    id: root

    property var entry: ({})
    property int concurrentCount: 0
    signal openRequested(var entry)
    signal focusRequested(var entry)

    height: ongoingContent.implicitHeight + 20

    readonly property color accent: entry.color || "#56A3A6"

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: Theme.alpha(root.accent, Theme.darkMode ? 0.14 : 0.09)
        border.width: 0.75
        border.color: Theme.alpha(root.accent, 0.20)
    }

    Column {
        id: ongoingContent
        x: 10
        y: 10
        width: parent.width - 20
        spacing: 6

        RowLayout {
            width: parent.width
            spacing: 6

            Rectangle {
                Layout.preferredWidth: 6
                Layout.preferredHeight: 6
                Layout.alignment: Qt.AlignVCenter
                radius: 3
                color: root.accent
            }

            Text {
                text: "进行中 · 还剩 " + (root.entry.remainingMinutes || 0) + " 分钟"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: root.accent
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            Rectangle {
                objectName: "ongoingFocusPill"
                visible: appState.settingsMap.enableStudyModule !== false
                Layout.preferredWidth: focusPillRow.implicitWidth + 14
                Layout.preferredHeight: 21
                Layout.alignment: Qt.AlignVCenter
                radius: 10.5
                color: Theme.alpha(root.accent, 0.12)

                Row {
                    id: focusPillRow
                    anchors.centerIn: parent
                    spacing: 3
                    AppIcon {
                        name: "timer"
                        iconSize: 9
                        color: root.accent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "专注"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: root.accent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        appState.startFocusForItem(root.entry.title || "专注", "")
                        root.focusRequested(root.entry)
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
                    width: parent.width
                    text: root.entry.title || ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: {
                        var base = root.entry.subtitleText || ""
                        if (root.concurrentCount > 0) {
                            base = base.length > 0 ? base + " · +" + root.concurrentCount + " 并行"
                                                    : "+" + root.concurrentCount + " 项并行"
                        }
                        return base
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                    elide: Text.ElideRight
                }
            }

            Text {
                width: 96
                text: root.entry.timeRangeText || ""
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
            color: Theme.alpha(root.accent, 0.16)

            Rectangle {
                width: Math.max(4, parent.width * (root.entry.progress || 0))
                height: parent.height
                radius: parent.radius
                color: root.accent
            }
        }
    }

    MouseArea {
        z: -1
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openRequested(root.entry)
    }
}
