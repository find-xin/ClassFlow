import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "."

/// Large widget layout: WakeUp header + 7-day strip + today's rows.
Item {
    property Item host: null
    readonly property var visibleToday: host ? host.prioritizedToday(6) : []
    readonly property int hiddenToday: host ? Math.max(0, host.orderedToday.length - visibleToday.length) : 0
    anchors.fill: parent
    anchors.margins: 10
    visible: (host.layoutMode === "large"
              || (host.layoutMode === "xl" && !host.gridReadable))
             && (!host.fullGridMode || !host.gridReadable)

    ColumnLayout {
        anchors.fill: parent
        spacing: 4

        WidgetHeaderBar {
            Layout.fillWidth: true
            Layout.preferredHeight: 20
            title: host.headerTitle
            subtitle: host.headerSubtitle
            badge: host.todayLabel
            darkTheme: host.darkTheme
            primaryColor: host.primaryColor
            secondaryColor: host.secondaryColor
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 9
            color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.03)

            RowLayout {
                anchors.fill: parent
                anchors.margins: 2
                spacing: 0

                Repeater {
                    model: host.weekData

                    delegate: Item {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: 7
                            color: host.isToday(modelData.date)
                                   ? Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.05)
                                   : "transparent"
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 1

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredHeight: 11
                                spacing: 2

                                PlasmaComponents.Label {
                                    text: host.shortDay(modelData.dayName)
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                    font.weight: host.isToday(modelData.date) ? Font.Bold : Font.Medium
                                    color: host.isToday(modelData.date)
                                           ? host.primaryColor
                                           : Qt.rgba(host.secondaryColor.r, host.secondaryColor.g, host.secondaryColor.b, 0.88)
                                }
                            }

                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                width: 15
                                height: 15
                                radius: 5
                                color: host.isToday(modelData.date) ? host.headerColor : "transparent"

                                PlasmaComponents.Label {
                                    anchors.centerIn: parent
                                    text: host.dayNumber(modelData.date)
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                    font.weight: host.isToday(modelData.date) ? Font.Bold : Font.Normal
                                    color: host.isToday(modelData.date) ? host.headerTextColor : host.secondaryColor
                                }
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredHeight: 4
                                spacing: 1.5

                                Repeater {
                                    model: (modelData.courses || []).filter(function(item) { return !item.isEvent }).slice(0, 3)
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: 3.5
                                        height: 3.5
                                        radius: 1.75
                                        color: host.colorFromHex(modelData.color)
                                    }
                                }
                                Rectangle {
                                    visible: !(modelData.courses || []).some(function(item) { return !item.isEvent })
                                             && (modelData.courses || []).some(function(item) { return item.isEvent })
                                    width: 3
                                    height: 3
                                    radius: 1.5
                                    color: Qt.rgba(host.secondaryColor.r, host.secondaryColor.g, host.secondaryColor.b, 0.40)
                                }
                            }
                        }
                    }
                }
            }
        }

        WidgetTodayList {
            Layout.fillWidth: true
            Layout.fillHeight: true
            items: visibleToday
            trailingCount: hiddenToday
            allCourses: host.allCoursesToday
            darkTheme: host.darkTheme
            primaryColor: host.primaryColor
            secondaryColor: host.secondaryColor
            accentColor: host.accentColor
            cardCornerRadius: host.cardCornerRadius
            showAtPrefix: host.showAtPrefix
            dayCompleted: (host.effectiveData.completedCount || 0) > 0
            emptyHint: "上方周条可一览本周课程分布"
            onItemActivated: function(item) { host.itemRequested(String(item.id || "")) }
        }
    }
}
