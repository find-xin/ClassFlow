import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "."

/// ExtraLarge smart layout: today dashboard + proportional week grid.
Item {
    property Item host: null
    readonly property var visibleToday: host ? host.prioritizedToday(6) : []
    readonly property int hiddenToday: host ? Math.max(0, host.activeToday.length - visibleToday.length) : 0
    anchors.fill: parent
    anchors.margins: 10
    visible: host.layoutMode === "xl" && host.gridReadable && !host.fullGridMode

    RowLayout {
        anchors.fill: parent
        spacing: 9

        Item {
            Layout.preferredWidth: Math.max(190, Math.min(232, Math.round(host.width * 0.34)))
            Layout.minimumWidth: 190
            Layout.fillHeight: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    PlasmaComponents.Label {
                        text: host.todayShortText
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: host.primaryColor
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        implicitWidth: weekBadgeXL.implicitWidth + 12
                        Layout.preferredWidth: weekBadgeXL.implicitWidth + 12
                        height: 16
                        radius: 6
                        color: host.headerColor

                        PlasmaComponents.Label {
                            id: weekBadgeXL
                            anchors.centerIn: parent
                            text: "第" + (host.effectiveData.week || 1) + "周"
                            font.family: "Inter"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: host.headerTextColor
                        }
                    }

                    Item { Layout.fillWidth: true }

                    PlasmaComponents.Label {
                        text: "今日 " + host.orderedToday.length + "项"
                        font.family: "Inter"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: host.secondaryColor
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.08)
                }

                WidgetTodayList {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    items: visibleToday
                    trailingCount: hiddenToday
                    allCourses: host.allCoursesToday
                    compact: true
                    darkTheme: host.darkTheme
                    primaryColor: host.primaryColor
                    secondaryColor: host.secondaryColor
                    accentColor: host.accentColor
                    cardCornerRadius: host.cardCornerRadius
                    showAtPrefix: host.showAtPrefix
                    dayCompleted: (host.effectiveData.completedCount || 0) > 0
                    emptyHint: "右侧周表可一览本周课程分布"
                    onItemActivated: function(item) { host.itemRequested(String(item.id || "")) }
                }
            }
        }

        Rectangle {
            Layout.fillHeight: true
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            width: 1
            color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.08)
        }

        // macOS Build 53: the left agenda pane owns the date/week title, so
        // the right grid drops its duplicate header bar and gains grid height.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            WidgetWeekGrid {
                Layout.fillWidth: true
                Layout.fillHeight: true
                days: host.weekdayDays
                todayDate: String(host.effectiveData.date || "")
                startMinutes: host.visibleGridStart
                endMinutes: host.visibleGridEnd
                nowMinutes: Number(host.effectiveData.nowMinutes) || -1
                includeEvents: false
                darkTheme: host.darkTheme
                primaryColor: host.primaryColor
                secondaryColor: host.secondaryColor
                accentColor: host.accentColor
                headerColor: host.headerColor
                headerTextColor: host.headerTextColor
                cardOpacity: host.cardOpacity
                cardCornerRadius: host.cardCornerRadius
                showAtPrefix: host.showAtPrefix
                scale: host.fullGridScale
                denseMode: 1
                emptyPrompt: "本周暂无课程"
                onCourseActivated: function(itemId) { host.itemRequested(itemId) }
            }
        }
    }
}
