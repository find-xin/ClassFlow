import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "."

/// Medium widget layout: date column + prioritized today rows.
Item {
    property Item host: null
    readonly property var visibleToday: host ? host.prioritizedToday(3) : []
    readonly property int hiddenToday: host ? Math.max(0, host.orderedToday.length - visibleToday.length) : 0
    anchors.fill: parent
    anchors.margins: 14
    visible: host.layoutMode === "medium"

    RowLayout {
        anchors.fill: parent
        spacing: 10

        ColumnLayout {
            Layout.preferredWidth: 86
            Layout.fillHeight: true
            spacing: 0

            Rectangle {
                width: weekMedium.implicitWidth + 12
                height: 22
                radius: 7
                color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.08)
                PlasmaComponents.Label {
                    id: weekMedium
                    anchors.centerIn: parent
                    text: "第" + (host.effectiveData.week || 1) + "周"
                    font.family: "Inter"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: host.primaryColor
                }
            }

            Item { Layout.fillHeight: true }

            PlasmaComponents.Label {
                text: host.dayNumber(host.effectiveData.date || "")
                font.family: "Inter"
                font.pixelSize: 40
                font.weight: Font.Bold
                color: host.primaryColor
            }

            RowLayout {
                spacing: 3
                PlasmaComponents.Label {
                    text: {
                        var value = String(host.effectiveData.date || "")
                        if (value.length < 10) return host.weekdayText()
                        var d = new Date(value + "T00:00:00")
                        if (isNaN(d.getTime())) return host.weekdayText()
                        return ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"][d.getDay()]
                    }
                    font.family: "Inter"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.85)
                }
                PlasmaComponents.Label {
                    text: {
                        var text = String(host.effectiveData.date || "")
                        return text.length >= 7 ? (parseInt(text.substring(5, 7), 10) + "月") : ""
                    }
                    font.family: "Inter"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: host.secondaryColor
                }
            }

            Item { Layout.fillHeight: true }

            Rectangle {
                width: mediumCount.implicitWidth + 16
                height: 21
                radius: 10.5
                color: Qt.rgba(host.primaryColor.r, host.primaryColor.g, host.primaryColor.b, 0.06)
                Row {
                    anchors.centerIn: parent
                    spacing: 3
                    Kirigami.Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 9
                        height: 9
                        source: "bookmarks"
                        color: host.secondaryColor
                    }
                    PlasmaComponents.Label {
                        id: mediumCount
                        anchors.verticalCenter: parent.verticalCenter
                        text: host.todayLabel
                        font.family: "Inter"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: host.secondaryColor
                    }
                }
            }
        }

        Rectangle {
            Layout.fillHeight: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            width: 1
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
            emptyHint: "去图书馆或尽情放松吧"
            onItemActivated: function(item) { host.itemRequested(String(item.id || "")) }
        }
    }
}
