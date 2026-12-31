import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Full-width week/day timetable canvas mirroring macOS TimetableGridView:
/// WakeUp header, wallpaper-transparent slots, overlap lanes and current-time line.
Item {
    id: gridRoot

    signal cardClicked(var item, real sceneX, real sceneY)
    signal emptySlotClicked(int dayOfWeek, int section, string kind)
    signal quickImport()

    property string selectedOccurrenceId: ""

    readonly property bool popupOpen: slotPopup.opened

    function closePopups() {
        slotPopup.close()
    }

    readonly property var settings: appState.settingsMap
    readonly property var sections: appState.effectiveSectionsModel
    readonly property var weekDays: appState.weekDaysModel
    readonly property var allDayItems: appState.allDayItemsModel
    readonly property bool dayMode: appState.displayMode === "day"
    readonly property int horizontalPadding: 10
    readonly property real axisWidth: 44
    readonly property real columnSpacing: 4

    readonly property var visibleDays: {
        var out = []
        for (var i = 0; i < weekDays.length; ++i) {
            var d = weekDays[i]
            if (d.dayOfWeek === 6 && (!settings.showWeekends || !settings.showSaturday)) continue
            if (d.dayOfWeek === 7 && (!settings.showWeekends || !settings.showSunday)) continue
            out.push(d)
        }
        return out
    }

    readonly property var gridDays: dayMode ? [] : visibleDays
    readonly property int gridDayCount: dayMode ? 1 : Math.max(1, visibleDays.length)
    readonly property real columnWidth: {
        if (dayMode) {
            return Math.max(240, width - horizontalPadding * 2 - axisWidth - 8)
        }
        var spacing = gridDayCount * columnSpacing
        return Math.max(50, (width - horizontalPadding * 2 - axisWidth - spacing) / gridDayCount)
    }

    readonly property real headerHeight: 58
    readonly property bool hasAllDay: allDayItems.length > 0
    readonly property int maxAllDayPerDay: {
        var counts = ({})
        var best = 0
        for (var i = 0; i < allDayItems.length; ++i) {
            var d = allDayItems[i].dayOfWeek
            var c = (counts[d] || 0) + 1
            counts[d] = c
            if (c > best) best = c
        }
        return best
    }
    readonly property real allDayHeight: hasAllDay ? Math.max(24, 6 + maxAllDayPerDay * 19) : 0

    readonly property real configuredPeriodHeight: {
        var configured = settings.gridHeight !== undefined ? settings.gridHeight : 64
        return Math.max(44, Math.min(110, configured))
    }
    readonly property real periodHeight: {
        // macOS stretches rows to fill the window height when there is room,
        // while keeping the user's configured grid height as the minimum.
        var configured = configuredPeriodHeight
        var count = Math.max(1, sections.length)
        if (height > 160) {
            var spacingTotal = Math.max(0, count - 1) * columnSpacing
            var available = height - headerHeight - allDayHeight - 64 - spacingTotal
            var computed = Math.floor(available / count)
            return Math.max(configured, computed)
        }
        return configured
    }

    readonly property real totalGridHeight: sections.length === 0
                                                 ? 0
                                                 : sections.length * periodHeight
                                                   + (sections.length - 1) * columnSpacing

    property int clockRevision: 0
    readonly property real nowY: {
        clockRevision
        return appState.timetableTimeOffset(appState.currentMinutesOfDay(), periodHeight, columnSpacing)
    }
    readonly property bool showNowLine: appState.selectedWeek === appState.currentWeekOfSemester
                                        && (!dayMode || (selectedDayObject && selectedDayObject.isToday))

    readonly property var baseLayoutCards: {
        var rev = appState.revision
        var mode = dayMode
        var w = columnWidth
        var ph = periodHeight
        if (w <= 0 || ph <= 0) return []
        return appState.computeTimetableLayout(w, ph, columnSpacing, "")
    }

    readonly property var layoutCards: {
        // Selecting an already-visible card must not rebuild every course card.
        // Only a hidden overlapping calendar event changes the computed layout.
        var base = baseLayoutCards
        var selected = selectedOccurrenceId
        if (!selected) return base
        for (var i = 0; i < base.length; ++i) {
            if (String(base[i].id || "") === selected) return base
        }
        for (var j = 0; j < allDayItems.length; ++j) {
            if (String(allDayItems[j].id || "") === selected) return base
        }
        return appState.computeTimetableLayout(columnWidth, periodHeight, columnSpacing, selected)
    }

    function dayNumber(dateText) {
        if (!dateText || dateText.length < 10) return ""
        return String(parseInt(dateText.substring(8, 10), 10))
    }

    function columnX(index) {
        return horizontalPadding + axisWidth + columnSpacing
               + index * (columnWidth + columnSpacing)
    }

    function cardForItem(item) {
        var itemId = String(item.id || "")
        var courseId = String(item.courseId || "")
        var date = String(item.date || "")
        var startSection = item.startSection || 0
        for (var i = 0; i < layoutCards.length; ++i) {
            var card = layoutCards[i]
            var match = (itemId.length > 0 && String(card.id || "") === itemId)
                        || (courseId.length > 0 && String(card.courseId || "") === courseId
                            && String(card.date || "") === date
                            && (card.startSection || 0) === startSection)
            if (match) return card
        }
        return null
    }

    function isOccurrenceSelected(item) {
        if (!selectedOccurrenceId) return false
        var id = String(item.id || "")
        if (id === selectedOccurrenceId) return true
        var card = cardForItem(item)
        return !!card && String(card.id || "") === selectedOccurrenceId
    }

    function cardRectForItem(item) {
        var card = cardForItem(item)
        if (!card) {
            var p = gridCanvas.mapToItem(null, gridCanvas.width / 2, 180)
            return { x: p.x - 80, y: p.y, width: 160, height: 60 }
        }
        var localX = columnX(card.columnIndex) + (card.xOffset || 0)
        // Return window coordinates: the card model lives in gridCanvas content
        // space, so a raw local offset ignores the toolbar height and scroll.
        var windowPoint = gridCanvas.mapToItem(null, localX, 4 + (card.topOffset || 0))
        return { x: windowPoint.x, y: windowPoint.y, width: card.cardWidth,
                 height: card.cardHeight, centerX: windowPoint.x + card.cardWidth / 2 }
    }

    function scrollToCardById(itemId) {
        var wanted = String(itemId || "")
        if (wanted.length === 0) return
        for (var i = 0; i < layoutCards.length; ++i) {
            var card = layoutCards[i]
            if (String(card.id || "") !== wanted) continue
            var flick = gridScroll.contentItem
            if (!flick) return
            var target = 4 + (card.topOffset || 0) + (card.cardHeight || 0) / 2 - flick.height / 2
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, target))
            return
        }
    }

    function preferredPopoverEdge(item) {
        var rect = cardRectForItem(item)
        if (dayMode) return rect.y + rect.height / 2 > gridCanvas.height * 0.52 ? "top" : "bottom"
        return rect.centerX < width / 2 ? "right" : "left"
    }

    function popoverPointForItem(item) {
        var rect = cardRectForItem(item)
        return gridCanvas.mapToItem(null, rect.x + rect.width / 2,
                                    rect.y + Math.min(30, Math.max(18, rect.height / 2)))
    }

    function todayColumnIndex() {
        if (dayMode) return 0
        for (var i = 0; i < visibleDays.length; ++i) {
            if (visibleDays[i].isToday) return i
        }
        return -1
    }

    Connections {
        target: appState
        function onLiveClockChanged() { gridRoot.clockRevision++ }
    }

    property real swipeAccumulator: 0
    property double lastSwipeAt: 0

    WheelHandler {
        id: horizontalSwipe
        acceptedDevices: PointerDevice.TouchPad
        orientation: Qt.Horizontal
        acceptedModifiers: Qt.NoModifier
        enabled: !gridRoot.popupOpen

        onWheel: function(event) {
            var now = Date.now()
            if (now - gridRoot.lastSwipeAt > 350) gridRoot.swipeAccumulator = 0
            var dx = event.pixelDelta.x
            if (dx === 0) dx = event.angleDelta.x / 3
            var dy = Math.abs(event.pixelDelta.y)
            if (Math.abs(dx) < Math.abs(dy)) return
            gridRoot.swipeAccumulator += dx
            if (Math.abs(gridRoot.swipeAccumulator) < 45) return
            var next = gridRoot.swipeAccumulator < 0
            gridRoot.swipeAccumulator = 0
            gridRoot.lastSwipeAt = now
            if (gridRoot.dayMode) {
                var days = gridRoot.visibleDays
                if (days.length === 0) return
                var index = 0
                for (var i = 0; i < days.length; ++i) {
                    if (days[i].dayOfWeek === appState.selectedDayOfWeek) { index = i; break }
                }
                index = Math.max(0, Math.min(days.length - 1, index + (next ? 1 : -1)))
                appState.setSelectedDayOfWeek(days[index].dayOfWeek)
            } else if (next) {
                appState.nextWeek()
            } else {
                appState.previousWeek()
            }
            event.accepted = true
        }
    }




    Column {
        anchors.fill: parent
        spacing: 0

        // ===== Unified week/day header =====
        Item {
            id: headerRoot
            width: parent.width
            height: gridRoot.headerHeight

            readonly property var headerDays: gridRoot.visibleDays
            readonly property real headerColumnWidth: gridRoot.dayMode
                ? Math.max(40, (gridRoot.width - gridRoot.horizontalPadding * 2
                                - gridRoot.axisWidth - Math.max(1, headerDays.length) * gridRoot.columnSpacing) / Math.max(1, headerDays.length))
                : gridRoot.columnWidth
            readonly property string headerMonth: {
                var date = gridRoot.dayMode
                           ? (gridRoot.selectedDayObject ? gridRoot.selectedDayObject.date : "")
                           : (gridRoot.weekDays.length > 0 ? gridRoot.weekDays[0].date : "")
                return (date && date.length >= 7) ? String(parseInt(date.substring(5, 7), 10)) : ""
            }

            Row {
                x: gridRoot.horizontalPadding
                y: 0
                spacing: gridRoot.columnSpacing

                Item {
                    width: gridRoot.axisWidth
                    height: 58

                    Column {
                        anchors.centerIn: parent
                        spacing: 0
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: headerRoot.headerMonth
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Theme.chromeText
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "月"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Theme.chromeTextSecondary
                        }
                    }
                }

                Repeater {
                    model: headerRoot.headerDays

                    delegate: Item {
                        id: headerCell
                        required property var modelData
                        readonly property bool isToday: !!modelData.isToday
                        readonly property bool isSelected: gridRoot.dayMode
                                                         && modelData.dayOfWeek === appState.selectedDayOfWeek
                        readonly property bool filled: isSelected || (!gridRoot.dayMode && isToday)
                        readonly property bool outlinedToday: isToday && !filled

                        width: headerRoot.headerColumnWidth
                        height: 58

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 9
                            color: headerMouse.containsMouse ? Theme.hoverFill : "transparent"
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Theme.weekdaysShort(headerCell.modelData.dayOfWeek)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: headerCell.filled ? Font.DemiBold : Font.Medium
                                color: Theme.chromeText
                                opacity: headerCell.filled ? 1.0 : 0.80
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 22
                                height: 22
                                radius: 6
                                visible: headerCell.filled || headerCell.outlinedToday
                                color: headerCell.filled
                                       ? ((Theme.darkMode
                                           && (!settings.headerColorHex || settings.headerColorHex === "#1F1F1F"))
                                          ? "#E86C62"
                                          : (settings.headerColorHex || "#1F1F1F"))
                                       : "transparent"
                                border.width: headerCell.outlinedToday ? 1.2 : 0
                                border.color: Theme.alpha(settings.headerColorHex || "#1F1F1F", 0.65)

                                Text {
                                    anchors.centerIn: parent
                                    text: gridRoot.dayNumber(headerCell.modelData.date)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: headerCell.filled || headerCell.outlinedToday ? Font.Bold : Font.Normal
                                    color: headerCell.filled
                                           ? (Theme.isLightHex(settings.headerColorHex || "#1F1F1F")
                                              ? Qt.rgba(0, 0, 0, 0.88) : "#FFFFFF")
                                           : Theme.textPrimary
                                }
                            }

                            Text {
                                visible: !headerCell.filled && !headerCell.outlinedToday
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: gridRoot.dayNumber(headerCell.modelData.date)
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: Theme.chromeText
                                opacity: 0.74
                            }
                        }

                        MouseArea {
                            id: headerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: appState.setSelectedDayOfWeek(headerCell.modelData.dayOfWeek)
                        }
                    }
                }
            }
        }

        // ===== All-day strip =====
        Item {
            id: allDayRow
            width: parent.width
            height: gridRoot.allDayHeight
            visible: gridRoot.hasAllDay

            Row {
                x: gridRoot.horizontalPadding
                y: 3
                spacing: gridRoot.columnSpacing

                Item {
                    width: gridRoot.axisWidth
                    height: gridRoot.allDayHeight - 6
                    Text {
                        anchors.centerIn: parent
                        text: "全天"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: Theme.chromeTextSecondary
                    }
                }

                Repeater {
                    model: gridRoot.dayMode ? [gridRoot.selectedDayObject] : gridRoot.visibleDays

                    delegate: Column {
                        id: allDayRowContent
                        required property var modelData
                        width: gridRoot.columnWidth
                        spacing: 2

                        Repeater {
                            model: gridRoot.allDayItemsForDay(modelData.dayOfWeek)

                            delegate: Rectangle {
                                required property var modelData
                                width: allDayRowContent.width
                                height: 17
                                radius: 5
                                color: modelData.color || Theme.accent
                                border.width: gridRoot.isOccurrenceSelected(modelData) ? 1.8 : 0
                                border.color: Theme.accent

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    text: modelData.title || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: "#FFFFFF"
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var p = mapToItem(gridRoot, width / 2, height / 2)
                                        gridRoot.cardClicked(modelData, p.x, p.y)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ===== Main grid =====
        ScrollView {
            id: gridScroll
            width: parent.width
            height: Math.max(0, parent.height - gridRoot.headerHeight - gridRoot.allDayHeight)
            clip: true
            contentWidth: availableWidth
            contentHeight: gridCanvas.height
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: SlimScrollBar { autoHide: true }

            Item {
                id: gridCanvas
                width: gridScroll.availableWidth
                height: Math.max(gridRoot.totalGridHeight + 92, 220)

                // section axis
                Column {
                    x: gridRoot.horizontalPadding
                    y: 4
                    width: gridRoot.axisWidth
                    spacing: gridRoot.columnSpacing

                    Repeater {
                        model: gridRoot.sections

                        delegate: Item {
                            required property var modelData
                            width: gridRoot.axisWidth
                            height: gridRoot.periodHeight

                            Column {
                                anchors.centerIn: parent
                                spacing: 1

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.number <= 0 ? "早"
                                          : (modelData.number >= 90 ? "晚" : String(modelData.number))
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: Theme.chromeText
                                    opacity: 0.92
                                }

                                Text {
                                    visible: gridRoot.settings.showSectionTimeInAxis !== false
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.startTime || ""
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 9
                                    font.weight: Font.Medium
                                    color: Theme.chromeTextSecondary
                                    opacity: 0.88
                                }

                                Text {
                                    visible: gridRoot.settings.showSectionTimeInAxis !== false
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.endTime || ""
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 9
                                    color: Theme.chromeTextSecondary
                                    opacity: 0.62
                                }
                            }
                        }
                    }
                }

                // day columns, empty slots
                Repeater {
                    model: gridRoot.dayMode ? 1 : gridRoot.visibleDays.length

                    delegate: Item {
                        id: dayColumn
                        required property int index
                        readonly property var dayInfo: gridRoot.dayMode
                                                        ? gridRoot.selectedDayObject
                                                        : gridRoot.visibleDays[index]
                        readonly property bool isToday: dayInfo ? !!dayInfo.isToday : false
                        readonly property bool highlightToday: !gridRoot.dayMode && isToday
                        readonly property real colX: gridRoot.columnX(index)
                        readonly property real slotRadius: gridRoot.settings.cardCornerRadius !== undefined
                                                           ? gridRoot.settings.cardCornerRadius : 6
                        property int hoveredIdx: -1

                        x: colX
                        y: 4
                        width: gridRoot.columnWidth
                        height: gridRoot.totalGridHeight

                        function sectionIndexAt(mouseY) {
                            var stride = gridRoot.periodHeight + gridRoot.columnSpacing
                            if (stride <= 0) return -1
                            var idx = Math.floor(mouseY / stride)
                            if (idx < 0 || idx >= gridRoot.sections.length) return -1
                            var localY = mouseY - idx * stride
                            return localY <= gridRoot.periodHeight ? idx : -1
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: dayColumn.slotRadius
                            color: dayColumn.highlightToday
                                   ? Theme.alpha(Theme.accent, 0.045)
                                   : "transparent"
                            border.width: dayColumn.highlightToday ? 0.8 : 0
                            border.color: Theme.alpha(Theme.accent, 0.16)
                        }

                        // Lightweight slot outlines only when guide lines or today highlight are active.
                        Column {
                            anchors.fill: parent
                            spacing: gridRoot.columnSpacing
                            visible: !!gridRoot.settings.showGridGuideLines || dayColumn.highlightToday

                            Repeater {
                                model: (!!gridRoot.settings.showGridGuideLines || dayColumn.highlightToday)
                                       ? gridRoot.sections.length : 0

                                delegate: Rectangle {
                                    width: dayColumn.width
                                    height: gridRoot.periodHeight
                                    radius: dayColumn.slotRadius
                                    color: dayColumn.highlightToday ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
                                    border.width: gridRoot.settings.showGridGuideLines ? 0.5 : 0
                                    border.color: Qt.rgba(1, 1, 1, 0.12)
                                }
                            }
                        }

                        // Single shared hover highlight & '+' icon per day column instead of 98 per-slot Images.
                        Rectangle {
                            visible: dayColumn.hoveredIdx >= 0
                            x: 0
                            y: Math.max(0, dayColumn.hoveredIdx) * (gridRoot.periodHeight + gridRoot.columnSpacing)
                            width: dayColumn.width
                            height: gridRoot.periodHeight
                            radius: dayColumn.slotRadius
                            color: Qt.rgba(1, 1, 1, Theme.darkMode ? 0.10 : 0.18)
                            border.width: 0.5
                            border.color: Qt.rgba(1, 1, 1, 0.35)

                            AppIcon {
                                anchors.centerIn: parent
                                name: "plus"
                                iconSize: 14
                                color: Theme.textPrimary
                                iconOpacity: 0.55
                            }
                        }

                        MouseArea {
                            id: colMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: function(mouse) {
                                dayColumn.hoveredIdx = dayColumn.sectionIndexAt(mouse.y)
                            }
                            onEntered: dayColumn.hoveredIdx = dayColumn.sectionIndexAt(colMouse.mouseY)
                            onExited: dayColumn.hoveredIdx = -1
                            onClicked: function(mouse) {
                                var idx = dayColumn.sectionIndexAt(mouse.y)
                                if (idx < 0 || idx >= gridRoot.sections.length) return
                                var sec = gridRoot.sections[idx]
                                var slotCenterY = idx * (gridRoot.periodHeight + gridRoot.columnSpacing)
                                                  + gridRoot.periodHeight / 2
                                var p = mapToItem(gridRoot, width / 2, slotCenterY)
                                slotPopup.dayOfWeek = dayColumn.dayInfo ? dayColumn.dayInfo.dayOfWeek : 1
                                slotPopup.section = sec.number
                                slotPopup.x = Math.max(8, Math.min(gridRoot.width - slotPopup.width - 8, p.x))
                                slotPopup.y = Math.max(8, Math.min(gridRoot.height - slotPopup.height - 8, p.y))
                                slotPopup.open()
                            }
                        }
                    }
                }

                // cards
                Repeater {
                    model: gridRoot.layoutCards

                    delegate: CourseCard {
                        id: cardDelegate
                        required property var modelData

                        x: gridRoot.columnX(modelData.columnIndex) + modelData.xOffset
                        y: 4 + modelData.topOffset
                        width: Math.max(28, modelData.cardWidth)
                        height: Math.max(24, modelData.cardHeight)
                        cardHeight: modelData.cardHeight
                        item: modelData
                        settings: gridRoot.settings
                        isSelected: gridRoot.isOccurrenceSelected(modelData)

                        onClicked: {
                            var p = mapToItem(gridRoot, width / 2, Math.min(height / 2, 30))
                            gridRoot.cardClicked(modelData, p.x, p.y)
                        }
                    }
                }

                // current time indicator
                Repeater {
                    model: gridRoot.showNowLine && gridRoot.todayColumnIndex() >= 0 ? 1 : 0

                    delegate: Item {
                        readonly property int colIndex: gridRoot.todayColumnIndex()
                        x: gridRoot.columnX(colIndex)
                        y: 4 + gridRoot.nowY - 3.5
                        width: gridRoot.columnWidth
                        height: 7
                        z: 10

                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: Theme.accent
                            x: -3.5
                        }

                        Rectangle {
                            x: 3
                            width: parent.width - 3
                            height: 1.5
                            y: 2.75
                            color: Theme.alpha(Theme.accent, 0.8)
                        }
                    }
                }

                // empty state
                Column {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -30
                    spacing: 12
                    visible: gridRoot.layoutCards.length === 0 && gridRoot.allDayItems.length === 0

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "无课表，通过教务导课"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                        opacity: 0.75
                    }

                    PillButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "一键导入"
                        variant: "material"
                        fontSize: 13
                        onClicked: gridRoot.quickImport()
                    }
                }
            }
        }
    }

    readonly property var selectedDayObject: {
        for (var i = 0; i < weekDays.length; ++i) {
            if (weekDays[i].dayOfWeek === appState.selectedDayOfWeek) return weekDays[i]
        }
        return weekDays.length > 0 ? weekDays[0] : null
    }

    function allDayItemsForDay(dayOfWeek) {
        var out = []
        for (var i = 0; i < allDayItems.length; ++i) {
            if (allDayItems[i].dayOfWeek === dayOfWeek) out.push(allDayItems[i])
        }
        return out
    }

    // ===== Empty-slot add popover =====
    Popup {
        id: slotPopup
        property int dayOfWeek: 1
        property int section: 1
        property bool contentLoaded: false

        width: 150
        height: 82
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: GlassPanel { panelRadius: 12; shadowBlur: 18; shadowOffsetY: 6 }
        onAboutToShow: contentLoaded = true

        contentItem: Item {
            width: slotPopup.availableWidth
            height: slotPopup.availableHeight

            Loader {
                active: slotPopup.contentLoaded
                anchors.fill: parent
                sourceComponent: Column {
                    width: slotPopup.availableWidth
                    spacing: 1

            Item {
                width: 138
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: courseMouse.containsMouse ? Theme.hoverFill : "transparent"
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    AppIcon { name: "book-open"; iconSize: 14; color: Theme.accent }
                    Text {
                        text: "添加课程"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.textPrimary
                    }
                }

                MouseArea {
                    id: courseMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        slotPopup.close()
                        gridRoot.emptySlotClicked(slotPopup.dayOfWeek, slotPopup.section, "course")
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.separator }

            Item {
                width: 138
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: eventMouse.containsMouse ? Theme.hoverFill : "transparent"
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    AppIcon { name: "calendar-plus"; iconSize: 14; color: Theme.accent }
                    Text {
                        text: "添加日程"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.textPrimary
                    }
                }

                MouseArea {
                    id: eventMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        slotPopup.close()
                        gridRoot.emptySlotClicked(slotPopup.dayOfWeek, slotPopup.section, "event")
                    }
                }
            }
                }
            }
        }
    }
}
