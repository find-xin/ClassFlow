import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "."

/// Small widget layout: next/ongoing class card.
Item {
    property Item host: null
    anchors.fill: parent
    anchors.margins: 14
    visible: host.layoutMode === "small"

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: host.headerTitle
                font.family: "Inter"
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: host.secondaryColor
                elide: Text.ElideRight
            }

            Rectangle {
                implicitWidth: smallStatusRow.implicitWidth + 14
                Layout.preferredWidth: smallStatusRow.implicitWidth + 14
                height: 19
                radius: 9.5
                color: host.smallEntry && host.smallEntry.isOngoing
                       ? Qt.rgba(0.20, 0.78, 0.35, 0.18)
                       : (host.smallEntry && Number(host.smallEntry.startsInMinutes) > 0
                          ? Qt.rgba(1, 0.58, 0.04, 0.18)
                          : Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.06))

                Row {
                    id: smallStatusRow
                    anchors.centerIn: parent
                    spacing: 3
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!host.smallEntry && host.smallEntry.isOngoing
                        width: 5
                        height: 5
                        radius: 2.5
                        color: "#1E8E3E"
                    }
                    PlasmaComponents.Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: host.smallStatus
                        font.family: "Inter"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: host.smallEntry && host.smallEntry.isOngoing
                               ? "#248A3D"
                               : (host.smallEntry && Number(host.smallEntry.startsInMinutes) > 0
                                  ? "#D97706" : host.secondaryColor)
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }

        ColumnLayout {
            visible: !!host.smallEntry
            Layout.fillWidth: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 1
                    width: 4
                    height: 20
                    radius: 2
                    color: host.smallEntry ? host.colorFromHex(host.smallEntry.color) : host.accentColor
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: host.smallEntry ? (host.smallEntry.title || "") : ""
                    font.family: "Inter"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                    color: host.primaryColor
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                Layout.leftMargin: 10
                spacing: 5

                Rectangle {
                    visible: !!(host.smallEntry && (host.smallEntry.location || "").length > 0)
                    Layout.preferredWidth: Math.min(150, smallRoomLabel.implicitWidth + 26)
                    Layout.maximumWidth: 150
                    height: 17
                    radius: 5
                    clip: true
                    color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.06)

                    Row {
                        anchors.centerIn: parent
                        spacing: 3
                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 9
                            height: 9
                            source: "mark-location"
                            color: host.secondaryColor
                        }
                        PlasmaComponents.Label {
                            id: smallRoomLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: host.smallEntry
                                  ? ((host.showAtPrefix ? "@" : "") + (host.smallEntry.location || ""))
                                  : ""
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: host.secondaryColor
                            elide: Text.ElideRight
                            width: Math.max(0, Math.min(128, implicitWidth))
                        }
                    }
                }

                Rectangle {
                    visible: !!(host.smallEntry && (host.smallEntry.teacher || "").length > 0)
                    Layout.preferredWidth: Math.min(130, smallTeacherLabel.implicitWidth + 26)
                    Layout.maximumWidth: 130
                    height: 17
                    radius: 5
                    clip: true
                    color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.06)

                    Row {
                        anchors.centerIn: parent
                        spacing: 3
                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 9
                            height: 9
                            source: "im-user"
                            color: host.secondaryColor
                        }
                        PlasmaComponents.Label {
                            id: smallTeacherLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: host.smallEntry ? (host.smallEntry.teacher || "") : ""
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: host.secondaryColor
                            elide: Text.ElideRight
                            width: Math.max(0, Math.min(108, implicitWidth))
                        }
                    }
                }
            }
        }

        ColumnLayout {
            visible: !host.smallEntry
            Layout.fillWidth: true
            spacing: 4
            Kirigami.Icon {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                source: "cup"
                color: host.secondaryColor
            }
            PlasmaComponents.Label {
                text: (host.effectiveData.completedCount || 0) > 0 ? "今日安排已结束" : "今日暂无安排"
                font.family: "Inter"
                font.pixelSize: 14
                font.weight: Font.Bold
                color: host.primaryColor
            }
            PlasmaComponents.Label {
                text: (host.effectiveData.completedCount || 0) > 0
                      ? "享受美好的空闲时光吧 ✨"
                      : "点击打开 ClassFlow"
                font.family: "Inter"
                font.pixelSize: 11
                color: host.secondaryColor
            }
        }

        Item { Layout.fillHeight: true }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.10)
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 5
            spacing: 4

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: host.smallEntry
                      ? (host.smallEntry.isEvent ? "日程"
                         : ("第" + (host.smallEntry.startSection || 1) + "-" + (host.smallEntry.endSection || 1) + "节"))
                      : ""
                font.family: "Inter"
                font.pixelSize: 11
                font.weight: Font.Medium
                color: host.secondaryColor
            }
            PlasmaComponents.Label {
                text: host.smallEntry
                      ? ((host.smallEntry.startTime || "") + (host.smallEntry.endTime ? " – " + host.smallEntry.endTime : ""))
                      : ""
                font.family: "monospace"
                font.pixelSize: 12
                font.weight: Font.Bold
                color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.90)
            }
        }
    }
}
