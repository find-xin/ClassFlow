import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "."

/// ExtraLarge focused grid: full-width 7-day proportional timetable.
Item {
    property Item host: null
    anchors.fill: parent
    // contentLayer is anchored to the 8px-inset card, so subtract that old
    // outer margin to preserve the established full-grid content geometry.
    anchors.leftMargin: Math.round(20 * host.fullGridScale)
    anchors.rightMargin: Math.round(20 * host.fullGridScale)
    anchors.topMargin: Math.round(18 * host.fullGridScale)
              + (host.layoutMode === "large" ? Math.round(8 * host.fullGridScale) : 0)
    anchors.bottomMargin: Math.round(18 * host.fullGridScale)
                 + (host.layoutMode === "large" ? Math.round(16 * host.fullGridScale) : 0)
    visible: (host.layoutMode === "large" || host.layoutMode === "xl")
             && host.fullGridMode && host.gridReadable

    ColumnLayout {
        anchors.fill: parent
        spacing: Math.round(3 * host.fullGridScale)

        WidgetHeaderBar {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(22 * host.fullGridScale)
            compact: host.layoutMode !== "xl"
            scale: host.fullGridScale
            title: host.headerTitle
            subtitle: host.fullGridSubtitle
            badge: host.displayMode === "coursesOnly"
                   ? ("本周 " + host.courseCount + " 节")
                   : host.focusedRangeLabel
            darkTheme: host.darkTheme
            primaryColor: host.primaryColor
            secondaryColor: host.secondaryColor
        }

        WidgetWeekGrid {
            Layout.fillWidth: true
            Layout.fillHeight: true
            days: host.gridDays
            todayDate: String(host.effectiveData.date || "")
            startMinutes: host.visibleGridStart
            endMinutes: host.visibleGridEnd
            nowMinutes: Number(host.effectiveData.nowMinutes) || -1
            includeEvents: host.displayMode !== "coursesOnly"
            filterToRange: host.displayMode === "focusedGrid"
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
            denseMode: host.layoutMode === "large" ? 1 : 0
            emptyPrompt: host.displayMode === "focusedGrid"
                          ? "当前时段暂无日程"
                          : "本周暂无课程安排"
            onCourseActivated: function(itemId) { host.itemRequested(itemId) }
        }
    }
}
