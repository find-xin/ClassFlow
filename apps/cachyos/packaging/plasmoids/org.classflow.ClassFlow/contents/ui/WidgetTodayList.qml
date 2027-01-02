import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

/// Today's prioritized schedule rows, mirroring the macOS WidgetTimelineRowCard.
/// Rows keep their natural height and the list clips, just like WidgetKit.
Item {
    id: root

    property var items: []
    property int trailingCount: 0
    property bool allCourses: false
    property bool compact: false
    property bool darkTheme: false
    property color primaryColor: Kirigami.Theme.textColor
    property color secondaryColor: Qt.rgba(primaryColor.r, primaryColor.g, primaryColor.b, 0.62)
    property color accentColor: "#56A3A6"
    property real cardCornerRadius: 6
    property bool showAtPrefix: true
    property string emptyHint: "上方周条可一览本周课程分布"
    property bool dayCompleted: false

    signal itemActivated(var item)

    readonly property int rowSpacing: compact ? 4 : 4
    readonly property int rowHeight: {
        var count = Math.min(items.length, 6)
        if (count <= 0) return compact ? 36 : 40
        var available = height - 18 - (count - 1) * rowSpacing
        return Math.max(compact ? 34 : 38, Math.min(compact ? 38 : 46, Math.floor(available / count)))
    }
    readonly property int shownCount: {
        var h = Math.max(0, height)
        if (items.length === 0) return 0
        var fit = Math.floor((h + rowSpacing) / (rowHeight + rowSpacing))
        if (items.length > fit || trailingCount > 0) {
            // Reserve one line for the "+ 后续还有 N 项" hint.
            var withHint = Math.floor((h - 14 + rowSpacing) / (rowHeight + rowSpacing))
            fit = Math.min(fit, Math.max(1, withHint))
        }
        return Math.max(0, Math.min(items.length, fit))
    }
    readonly property int hiddenCount: Math.max(0, items.length - shownCount) + Math.max(0, trailingCount)

    function colorFromHex(hexValue, alpha) {
        var hex = String(hexValue || "#56A3A6").replace("#", "")
        if (hex.length !== 6) hex = "56A3A6"
        var r = parseInt(hex.substring(0, 2), 16) / 255
        var g = parseInt(hex.substring(2, 4), 16) / 255
        var b = parseInt(hex.substring(4, 6), 16) / 255
        return Qt.rgba(r, g, b, alpha === undefined ? 1.0 : alpha)
    }

    function roomLabel(item) {
        var location = String((item && item.location) || "")
        if (location.length === 0) return ""
        return root.showAtPrefix ? ("@" + location) : location
    }

    function metaText(item) {
        var parts = []
        if (item && !item.isEvent && (item.startSection || 0) > 0)
            parts.push("第" + item.startSection + "-" + item.endSection + "节")
        var room = roomLabel(item)
        if (room.length > 0) parts.push(room)
        return parts.join(" · ")
    }

    function statusText(item) {
        if (!item) return ""
        if (item.isOngoing) return item.isEvent ? "进行中" : "上课中"
        var minutes = Number(item.startsInMinutes)
        if (isFinite(minutes) && minutes > 0 && minutes <= 180) return Math.round(minutes) + "分后"
        if (item.isEvent) return ""
        return "课程"
    }

    function statusColor(item) {
        if (!item) return root.secondaryColor
        if (item.isOngoing) return root.darkTheme ? "#30D158" : "#248A3D"
        var minutes = Number(item.startsInMinutes)
        if (isFinite(minutes) && minutes > 0 && minutes <= 180) {
            return root.darkTheme ? "#FFB340" : "#D97706"
        }
        if (item.isEvent) return root.secondaryColor
        var base = colorFromHex(item.color)
        return root.darkTheme ? Qt.rgba(1, 1, 1, 0.92) : Qt.darker(base, 1.35)
    }

    function statusBackground(item) {
        if (!item) return "transparent"
        if (item.isOngoing) return Qt.rgba(0.20, 0.78, 0.35, 0.18)
        var minutes = Number(item.startsInMinutes)
        if (isFinite(minutes) && minutes > 0 && minutes <= 180) return Qt.rgba(1, 0.58, 0.04, 0.16)
        if (item.isEvent) return "transparent"
        return colorFromHex(item.color, root.darkTheme ? 0.30 : 0.18)
    }

    function cardBackground(item) {
        if (!item) return "transparent"
        if (item.isOngoing) return colorFromHex(item.color, root.darkTheme ? 0.28 : 0.16)
        if (item.isEvent) return colorFromHex(item.color, root.darkTheme ? 0.16 : 0.08)
        return colorFromHex(item.color, root.darkTheme ? 0.22 : 0.12)
    }

    Column {
        id: rowsColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: root.rowSpacing

        Repeater {
            // Integer model + index lookup keeps delegates alive across the
            // per-minute payload refresh; only the visible rows' bindings
            // update instead of destroying and recreating every delegate.
            model: Math.min(root.items ? root.items.length : 0, root.shownCount)

            delegate: Rectangle {
                required property int index
                readonly property var modelData: (root.items && root.items[index]) || ({})

                width: rowsColumn.width
                height: root.rowHeight
                radius: Math.min(8, Math.max(5, root.cardCornerRadius + 1))
                color: root.cardBackground(modelData)
                border.width: modelData.isOngoing ? 0.75 : 0.5
                border.color: modelData.isOngoing
                              ? root.colorFromHex(modelData.color, 0.35)
                              : Qt.rgba(root.primaryColor.r, root.primaryColor.g, root.primaryColor.b, 0.05)
                clip: true

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: root.compact ? 6 : 8
                    anchors.rightMargin: root.compact ? 6 : 8
                    anchors.topMargin: root.compact ? 4 : 5
                    anchors.bottomMargin: root.compact ? 4 : 5
                    spacing: root.compact ? 6 : 8

                    Column {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: root.compact ? 32 : 35

                        PlasmaComponents.Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            text: modelData.startTime || "--:--"
                            font.family: "monospace"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Qt.rgba(root.primaryColor.r, root.primaryColor.g, root.primaryColor.b, 0.90)
                        }
                        PlasmaComponents.Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            text: modelData.endTime || "--:--"
                            font.family: "monospace"
                            font.pixelSize: root.compact ? 8 : 9
                            color: root.secondaryColor
                        }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        width: 3
                        height: root.compact ? 22 : 25
                        radius: 1.5
                        color: root.colorFromHex(modelData.color)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1.5

                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: modelData.title || ""
                            font.family: "Inter"
                            font.pixelSize: 11
                            lineHeight: 13
                            lineHeightMode: Text.FixedHeight
                            font.weight: Font.DemiBold
                            color: root.primaryColor
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: root.metaText(modelData)
                            font.family: "Inter"
                            font.pixelSize: 9
                            lineHeight: 11
                            lineHeightMode: Text.FixedHeight
                            font.weight: Font.Medium
                            color: root.secondaryColor
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }

                    Rectangle {
                        visible: root.statusText(modelData).length > 0
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: statusRow.implicitWidth + 10
                        Layout.preferredWidth: statusRow.implicitWidth + 10
                        height: 15
                        radius: 7.5
                        color: root.statusBackground(modelData)

                        Row {
                            id: statusRow
                            anchors.centerIn: parent
                            spacing: 2.5

                            Rectangle {
                                visible: modelData.isOngoing
                                anchors.verticalCenter: parent.verticalCenter
                                width: 4.5
                                height: 4.5
                                radius: 2.25
                                color: "#1E8E3E"
                            }
                            PlasmaComponents.Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.statusText(modelData)
                                font.family: "Inter"
                                font.pixelSize: 8
                                font.weight: Font.Bold
                                color: root.statusColor(modelData)
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.itemActivated(modelData)
                }
            }
        }

        PlasmaComponents.Label {
            visible: root.hiddenCount > 0
            width: parent.width
            height: visible ? 14 : 0
            leftPadding: 4
            verticalAlignment: Text.AlignVCenter
            text: root.allCourses
                  ? ("+ 后续还有 " + root.hiddenCount + " 节课")
                  : ("+ 后续还有 " + root.hiddenCount + " 项日程")
            font.family: "Inter"
            font.pixelSize: 10
            font.weight: Font.Medium
            color: root.secondaryColor
        }
    }

    Column {
        visible: root.items.length === 0
        anchors.centerIn: parent
        spacing: 4

        Kirigami.Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 22
            height: 22
            source: root.dayCompleted ? "checkmark" : "weather-clear"
            color: "#FF9500"
        }
        PlasmaComponents.Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dayCompleted ? "今日安排已结束" : "今日暂无课程或日程"
            font.family: "Inter"
            font.pixelSize: 12
            font.weight: Font.Bold
            color: root.primaryColor
        }
        PlasmaComponents.Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dayCompleted ? "享受美好的空闲时光吧" : root.emptyHint
            font.family: "Inter"
            font.pixelSize: 10
            color: root.secondaryColor
        }
    }
}
