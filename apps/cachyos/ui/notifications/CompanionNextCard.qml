import QtQuick
import QtQuick.Layouts
import ClassFlow

/// Next-class card in the tray companion timeline.
Item {
    id: root

    property var entry: ({})
    signal openRequested(var entry)

    height: nextContent.implicitHeight + 20

    readonly property bool soon: (entry.startsInMinutes || 999) <= 20
    readonly property color accent: soon ? Theme.amberAccent : (entry.color || "#56A3A6")

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: root.soon
               ? Qt.rgba(1, 0.62, 0.04, Theme.darkMode ? 0.14 : 0.08)
               : Qt.rgba(0, 0, 0, Theme.darkMode ? 0.16 : 0.035)
        border.width: root.soon ? 0.75 : 0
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
                color: root.accent
            }
            Text {
                Layout.fillWidth: true
                text: (root.soon ? "即将开始 · " : "下一项 · ")
                      + (root.entry.startsInText || "") + "后"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                color: root.soon ? Theme.amberAccent : Theme.textSecondary
                elide: Text.ElideRight
            }
            Text {
                Layout.preferredWidth: 86
                text: root.entry.timeRangeText || ""
                font.family: Theme.monoFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                color: Theme.textSecondary
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
        }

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
            objectName: "nextSubtitle"
            width: parent.width
            visible: text.length > 0
            text: root.entry.subtitleText || ""
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.textSecondary
            elide: Text.ElideRight
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openRequested(root.entry)
    }
}
