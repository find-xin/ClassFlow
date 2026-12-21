import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "."

/// CachyOS/Plasma counterpart of the macOS widget families.
///
/// Small  : next/ongoing class card.
/// Medium : date column + prioritized today rows.
/// Large  : WakeUp header + 7-day strip + prioritized today rows.
/// XL     : today dashboard + proportional 7-day grid.
///
/// Kept separate from PlasmoidItem so each family can be rendered in a test
/// harness with the exact payload produced by `classflow --widget-data`.
Item {
    id: root

    property var widgetData: ({})
    /// Deterministic clock override for offscreen render tests; null uses local wall time.
    property var referenceDate: null
    /// Bumped at midnight by main.qml so the widget rolls over from bundled
    /// weekSchedule / nextWeekSchedule without spawning `classflow --widget-data`.
    property int clockTick: 0
    readonly property var effectiveData: {
        var tick = clockTick
        var now = (referenceDate !== null && referenceDate !== undefined) ? referenceDate : new Date()
        return recomputeLiveData(widgetData || ({}), now)
    }
    property bool darkTheme: (Kirigami.Theme.backgroundColor.r
                              + Kirigami.Theme.backgroundColor.g
                              + Kirigami.Theme.backgroundColor.b) < 1.5
    property color primaryColor: Kirigami.Theme.textColor
    property color secondaryColor: Qt.rgba(primaryColor.r, primaryColor.g, primaryColor.b, 0.62)
    property color tertiaryColor: Qt.rgba(primaryColor.r, primaryColor.g, primaryColor.b, 0.06)
    property color accentColor: firstEntry ? colorFromHex(firstEntry.color) : colorFromHex("#56A3A6")

    signal openRequested()
    signal itemRequested(string itemId)

    readonly property var weekData: effectiveData.weekSchedule || []
    readonly property var todayData: effectiveData.today || []
    readonly property bool showAtPrefix: effectiveData.showAtPrefixForRoom === undefined
                                         ? true : !!effectiveData.showAtPrefixForRoom
    readonly property real cardCornerRadius: Number(effectiveData.cardCornerRadius) || 6
    readonly property real cardOpacity: {
        var value = Number(effectiveData.cardOpacity)
        if (!isFinite(value) || value <= 0) return 0.88
        return Math.min(0.92, Math.max(0.75, value))
    }
    readonly property color headerColor: darkTheme
                                         ? colorFromHex("#E86C62")
                                         : colorFromHex(effectiveData.headerColor || "#1F1F1F")
    readonly property color headerTextColor: isLight(headerColor)
                                             ? Qt.rgba(0, 0, 0, 0.88)
                                             : "#FFFFFF"

    function colorFromHex(hexValue, alpha) {
        var hex = String(hexValue || "#56A3A6").replace("#", "")
        if (hex.length !== 6) hex = "56A3A6"
        var r = parseInt(hex.substring(0, 2), 16) / 255
        var g = parseInt(hex.substring(2, 4), 16) / 255
        var b = parseInt(hex.substring(4, 6), 16) / 255
        return Qt.rgba(r, g, b, alpha === undefined ? 1.0 : alpha)
    }

    function isLight(color) {
        return (color.r * 0.299 + color.g * 0.587 + color.b * 0.114) > 0.62
    }

    function shortDay(value) {
        return String(value || "").replace("周", "")
    }

    function dayNumber(value) {
        var text = String(value || "")
        return text.length >= 10 ? String(parseInt(text.substring(8, 10), 10)) : ""
    }

    function timeMinutes(value) {
        var text = String(value || "")
        if (text.length < 5) return -1
        var h = parseInt(text.substring(0, 2), 10)
        var m = parseInt(text.substring(3, 5), 10)
        if (isNaN(h) || isNaN(m)) return -1
        return h * 60 + m
    }

    function isToday(dateString) {
        return String(dateString || "") === String(effectiveData.date || "")
    }

    function weekdayText() {
        var value = String(effectiveData.date || "")
        if (value.length < 10) return ""
        var d = new Date(value + "T00:00:00")
        if (isNaN(d.getTime())) return ""
        return ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][d.getDay()]
    }

    function rangeText() {
        if (weekData.length === 0) return ""
        function compact(v) {
            var text = String(v || "")
            if (text.length < 10) return ""
            return parseInt(text.substring(5, 7), 10) + "/" + parseInt(text.substring(8, 10), 10)
        }
        var first = compact(weekData[0].date)
        var last = compact(weekData[weekData.length - 1].date)
        return first + (last.length > 0 ? " – " + last : "")
    }

    function overlaps(a, b) {
        var aStart = timeMinutes(a.startTime)
        var aEnd = timeMinutes(a.endTime)
        var bStart = timeMinutes(b.startTime)
        var bEnd = timeMinutes(b.endTime)
        if (aStart < 0 || aEnd <= aStart || bStart < 0 || bEnd <= bStart) return false
        return aStart < bEnd && bStart < aEnd
    }

    function pad2(value) {
        return value < 10 ? "0" + value : String(value)
    }

    function localDateString(date) {
        return date.getFullYear() + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate())
    }

    function copyPlainObject(source) {
        var copy = {}
        if (!source) return copy
        for (var key in source) {
            if (Object.prototype.hasOwnProperty.call(source, key)) copy[key] = source[key]
        }
        return copy
    }

    function recomputeDayCourses(courses, nowMinutes) {
        var out = []
        var source = courses || []
        for (var i = 0; i < source.length; ++i) {
            var copy = copyPlainObject(source[i])
            var start = timeMinutes(copy.startTime)
            var end = timeMinutes(copy.endTime)
            var ongoing = start >= 0 && nowMinutes >= start
                          && (end <= start || nowMinutes < end)
            copy.isOngoing = ongoing
            copy.startsInMinutes = start > nowMinutes ? (start - nowMinutes) : -1
            copy.remainingMinutes = ongoing ? Math.max(0, end - nowMinutes) : 0
            out.push(copy)
        }
        return out
    }

    function applyRolledDay(working, day, nowMinutes, preserveAllDay) {
        var items = recomputeDayCourses(day && day.courses, nowMinutes)
        working.today = items
        var sorted = items.slice().sort(function(a, b) {
            var aStart = timeMinutes(a.startTime)
            var bStart = timeMinutes(b.startTime)
            if (aStart !== bStart) return aStart - bStart
            return String(a.id || a.title || "").localeCompare(String(b.id || b.title || ""))
        })
        var ongoing = null
        var next = null
        var later = []
        var completed = []
        for (var i = 0; i < sorted.length; ++i) {
            var item = sorted[i]
            var start = timeMinutes(item.startTime)
            var end = timeMinutes(item.endTime)
            if (start < 0) continue
            var endMinutes = end > start ? end : start
            if (endMinutes <= nowMinutes) {
                completed.push(item)
            } else if (start <= nowMinutes) {
                if (!ongoing) ongoing = item
            } else if (!next) {
                next = item
            } else {
                later.push(item)
            }
        }
        working.ongoing = ongoing
        working.next = next
        working.later = later
        working.completed = completed
        working.completedCount = completed.length
        working.laterCount = later.length
        if (!preserveAllDay) working.allDay = []
        return working
    }

    /// Port of macOS WidgetWeekLayoutEngine.recomputeLivePayload: roll a cached
    /// snapshot across midnight using the bundled 14-day window, promoting
    /// nextWeekSchedule when crossing Sunday -> Monday. On the same calendar
    /// day it still refreshes nowMinutes/ongoing/next/completed from the
    /// bundled day schedule so a local minute clock can advance countdowns
    /// without spawning `classflow --widget-data`.
    function recomputeLiveData(source, now) {
        if (!source || !source.date) return source || {}
        var dateString = localDateString(now)
        var nowMinutes = now.getHours() * 60 + now.getMinutes()
        var weekDays = source.weekSchedule || []

        if (String(source.date) === dateString) {
            for (var i = 0; i < weekDays.length; ++i) {
                if (String(weekDays[i].date || "") === dateString) {
                    var sameDay = copyPlainObject(source)
                    sameDay.nowMinutes = nowMinutes
                    return applyRolledDay(sameDay, weekDays[i], nowMinutes, true)
                }
            }
            var unchanged = copyPlainObject(source)
            unchanged.nowMinutes = nowMinutes
            return unchanged
        }

        var working = copyPlainObject(source)
        working.nowMinutes = nowMinutes
        for (var w = 0; w < weekDays.length; ++w) {
            if (String(weekDays[w].date || "") === dateString) {
                working.date = dateString
                return applyRolledDay(working, weekDays[w], nowMinutes, false)
            }
        }
        var nextDays = source.nextWeekSchedule
        if (nextDays && nextDays.length > 0) {
            for (var j = 0; j < nextDays.length; ++j) {
                if (String(nextDays[j].date || "") === dateString) {
                    working.week = Number(source.nextWeekNumber) || (Number(source.week || 1) + 1)
                    working.weekSchedule = nextDays
                    working.nextWeekNumber = null
                    working.nextWeekSchedule = null
                    working.date = dateString
                    return applyRolledDay(working, nextDays[j], nowMinutes, false)
                }
            }
        }
        // Offline snapshot aged beyond the bundled 14-day window: never show
        // yesterday's classes as today's.
        working.date = dateString
        working.today = []
        working.ongoing = null
        working.next = null
        working.later = []
        working.completed = []
        working.allDay = []
        working.completedCount = 0
        working.laterCount = 0
        // Clear the expired timetable too, so the grid never keeps rendering
        // a stale week after the bundled 14-day window has elapsed.
        working.weekSchedule = []
        working.nextWeekNumber = null
        working.nextWeekSchedule = null
        return working
    }

    /// Mirrors WidgetWeekLayoutEngine.prioritizeTodayItems: suppress events that
    /// collide with courses, sort chronologically and keep a stable time window.
    readonly property var orderedToday: {
        var seen = {}
        var unique = []
        for (var i = 0; i < todayData.length; ++i) {
            var entry = todayData[i]
            var key = String(entry.id || (entry.title + "|" + entry.startTime + "|" + entry.endTime))
            if (seen[key]) continue
            seen[key] = true
            unique.push(entry)
        }
        var courses = []
        for (var c = 0; c < unique.length; ++c) {
            if (!unique[c].isEvent) courses.push(unique[c])
        }
        var filtered = []
        for (var f = 0; f < unique.length; ++f) {
            var item = unique[f]
            if (!item.isEvent) {
                filtered.push(item)
                continue
            }
            var overlapsCourse = false
            for (var q = 0; q < courses.length; ++q) {
                if (overlaps(item, courses[q])) {
                    overlapsCourse = true
                    break
                }
            }
            if (!overlapsCourse) filtered.push(item)
        }
        filtered.sort(function(a, b) {
            var aStart = timeMinutes(a.startTime)
            var bStart = timeMinutes(b.startTime)
            if (aStart !== bStart) return aStart - bStart
            if (a.isEvent !== b.isEvent) return a.isEvent ? 1 : -1
            return String(a.title || "").localeCompare(String(b.title || ""))
        })
        return filtered
    }

    function isActive(item) {
        return !!item && (!!item.isOngoing || Number(item.startsInMinutes) >= 0)
    }

    /// Active (ongoing or upcoming) entries only; finished classes never pad
    /// or reappear in the widget list once the whole day has concluded.
    readonly property var activeToday: {
        var source = orderedToday
        var out = []
        for (var i = 0; i < source.length; ++i) {
            if (isActive(source[i])) out.push(source[i])
        }
        return out
    }

    function prioritizedToday(limit) {
        if (limit <= 0) return []
        var source = activeToday
        if (source.length <= limit) return source
        return source.slice(0, limit)
    }

    function remainingToday(limit) {
        if (limit <= 0) return activeToday.length
        return Math.max(0, activeToday.length - Math.min(limit, activeToday.length))
    }

    readonly property var firstEntry: effectiveData.ongoing || effectiveData.next
                                       || (orderedToday.length > 0 ? orderedToday[0] : null)
    readonly property var smallEntry: effectiveData.ongoing || effectiveData.next
    readonly property bool allCoursesToday: orderedToday.length > 0
                                            && orderedToday.every(function(item) { return !item.isEvent })
    readonly property int courseCount: weekData.reduce(function(total, day) {
        return total + (day.courses || []).filter(function(item) { return !item.isEvent }).length
    }, 0)
    readonly property int weekItemCount: weekData.reduce(function(total, day) {
        return total + (day.courses || []).length
    }, 0)

    function normalizeDisplayMode(value) {
        return (value === "smart" || value === "coursesOnly") ? value : "focusedGrid"
    }

    function normalizeTimeRangeMode(value) {
        return value === "fullDay" ? "fullDay" : "auto"
    }

    function resolvedDisplayMode(isExtraLarge) {
        var extra = effectiveData.extraLargeDisplayMode
        var raw = isExtraLarge && extra !== undefined && extra !== null && extra !== ""
                  ? extra : effectiveData.weekDisplayMode
        return normalizeDisplayMode(raw)
    }

    function resolvedTimeRangeMode(isExtraLarge) {
        var extra = effectiveData.extraLargeTimeRangeMode
        var raw = isExtraLarge && extra !== undefined && extra !== null && extra !== ""
                  ? extra : effectiveData.weekTimeRangeMode
        return normalizeTimeRangeMode(raw)
    }

    readonly property bool isExtraLargeLayout: layoutMode === "xl"
    readonly property string displayMode: resolvedDisplayMode(isExtraLargeLayout)
    readonly property string timeRangeMode: resolvedTimeRangeMode(isExtraLargeLayout)
    readonly property bool fullGridMode: displayMode === "coursesOnly" || displayMode === "focusedGrid"
    // A 7-column time grid is only legible above the macOS XL footprint.
    // Below that, keep the timetable idea but show Monday–Friday at a readable
    // column width; below the XL footprint entirely, fall back to the agenda.
    readonly property bool gridReadable: width >= 520 && height >= 250
    // macOS XL is 560x274. Keep the real 7-day grid at that footprint and
    // only fall back below it, where seven columns are genuinely unreadable.
    readonly property bool compactAgenda: width < 520 || height < 250
    readonly property var gridDays: weekData
    readonly property var weekdayDays: weekData
    readonly property string focusedRangeLabel: {
        var now = Number(effectiveData.nowMinutes)
        if (!isFinite(now) || now < 13 * 60) return "上午–午后"
        if (now < 18 * 60) return "午后–傍晚"
        return "傍晚–夜间"
    }
    // macOS XL is 560x274pt; grow type gently when a Plasma widget is stretched
    // far beyond that so it does not look like a postage stamp on a billboard.
    // At the macOS reference footprint (648x308) keep the exact macOS point
    // sizes; only stretch type once the widget grows beyond that reference.
    readonly property real fullGridScale: Math.max(1.0, Math.min(1.9, width / 700))

    readonly property int visibleGridStart: {
        if (timeRangeMode === "fullDay") {
            var earliest = 8 * 60
            for (var d = 0; d < weekData.length; ++d) {
                var dayItems = weekData[d].courses || []
                for (var i = 0; i < dayItems.length; ++i) {
                    if (dayItems[i].isEvent) continue
                    var start = timeMinutes(dayItems[i].startTime)
                    if (start >= 0) earliest = Math.min(earliest, start)
                }
            }
            return Math.max(6 * 60, Math.min(8 * 60, Math.floor(earliest / 120) * 120))
        }
        if (displayMode === "focusedGrid") {
            var now = effectiveData.nowMinutes || 10 * 60
            if (now < 13 * 60) return 8 * 60
            if (now < 18 * 60) return 12 * 60
            return 16 * 60
        }
        var first = 8 * 60
        for (var d2 = 0; d2 < weekData.length; ++d2) {
            var list = weekData[d2].courses || []
            for (var j = 0; j < list.length; ++j) {
                if (list[j].isEvent) continue
                var s = timeMinutes(list[j].startTime)
                if (s >= 0) first = Math.min(first, s)
            }
        }
        return Math.max(6 * 60, Math.min(8 * 60, Math.floor(first / 120) * 120))
    }
    readonly property int visibleGridEnd: {
        if (timeRangeMode === "fullDay") return 24 * 60
        if (displayMode === "focusedGrid") return Math.min(24 * 60, visibleGridStart + 8 * 60)
        var latest = 20 * 60
        for (var d = 0; d < weekData.length; ++d) {
            var list = weekData[d].courses || []
            for (var i = 0; i < list.length; ++i) {
                if (list[i].isEvent) continue
                var end = timeMinutes(list[i].endTime)
                if (end > latest) latest = end
            }
        }
        return Math.min(24 * 60, Math.max(20 * 60, Math.ceil(latest / 120) * 120))
    }

    readonly property string layoutMode: {
        // Plasma reserves theme margins around the full representation, so the
        // content rect is smaller than the applet frame. Keep Large reachable
        // at the default desktop footprint (~288x252 content in plasmawindowed).
        // Landscape extra-large footprints (including Plasma's 656x432
        // desktop slot) get full hour labels and start-end footers; only
        // near-square / portrait sizes fall back to the dense Large grid.
        if (width >= 540 && height >= 240 && width > height * 1.25) return "xl"
        if (width >= 276 && height >= 196) return "large"
        if (width >= 260 && height >= 130 && width > height * 1.2) return "medium"
        return "small"
    }

    readonly property string smallStatus: {
        if (!smallEntry) return "已结束"
        if (smallEntry.isOngoing) return "进行中"
        var minutes = Number(smallEntry.startsInMinutes)
        if (isFinite(minutes) && minutes > 0) return Math.round(minutes) + "分后"
        return smallEntry.isEvent ? "下个日程" : "下节课"
    }
    readonly property string headerTitle: "第" + (effectiveData.week || 1) + "周 · " + (weekdayText() || "")
    readonly property string headerSubtitle: {
        var parts = []
        if (rangeText().length > 0) parts.push(rangeText())
        if ((effectiveData.semester || "").length > 0) parts.push(effectiveData.semester)
        return parts.join(" · ")
    }
    readonly property string fullGridSubtitle: {
        var parts = []
        if (gridDays.length > 0) {
            function compact(value) {
                var text = String(value || "")
                if (text.length < 10) return ""
                return parseInt(text.substring(5, 7), 10) + "/" + parseInt(text.substring(8, 10), 10)
            }
            var first = compact(gridDays[0].date)
            var last = compact(gridDays[gridDays.length - 1].date)
            if (first.length > 0) parts.push(first + (last.length > 0 ? " – " + last : ""))
        }
        if ((effectiveData.semester || "").length > 0) parts.push(effectiveData.semester)
        return parts.join(" · ")
    }
    readonly property string todayLabel: "今日 " + orderedToday.length + (allCoursesToday ? " 节" : " 项")
    readonly property string todayShortText: {
        var date = String(effectiveData.date || "")
        if (date.length < 10) return ""
        return (parseInt(date.substring(5, 7), 10) + "月"
                + parseInt(date.substring(8, 10), 10) + "日 " + weekdayText())
    }

    FontLoader { id: interRegular; source: "../fonts/Inter-Regular.ttf" }
    FontLoader { id: interMedium; source: "../fonts/Inter-Medium.ttf" }
    FontLoader { id: interSemiBold; source: "../fonts/Inter-SemiBold.ttf" }
    FontLoader { id: interBold; source: "../fonts/Inter-Bold.ttf" }

    // ---------- Shared floating card ----------
    // Plasma has no WidgetKit material, so draw a crisp macOS-like card with
    // a soft drop shadow and let the wallpaper breathe around it.
    RectangularShadow {
        anchors.fill: card
        anchors.margins: -4
        z: -1
        radius: card.radius + 4
        blur: 12
        color: root.darkTheme ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.14)
        offset: Qt.vector2d(0, 5)
    }

    Rectangle {
        id: card
        anchors.fill: parent
        // Leave room for the soft shadow inside the applet so the widget reads
        // as a floating macOS-style card instead of a full-bleed panel.
        anchors.margins: 8
        radius: 20
        border.width: 1
        border.color: root.darkTheme ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.07, 0.09, 0.13, 0.06)
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: root.darkTheme ? "#1E1F23" : "#FFFFFF"
            }
            GradientStop {
                position: 1.0
                color: root.darkTheme ? "#141518" : "#F8F9FB"
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.openRequested()
    }

    // Views are laid out inside the visible card bounds (not the applet frame)
    // so their padding is measured from the rounded card edge. The 8px outer
    // margin belongs to the shadow, not to the content safe area.
    Item {
        id: contentLayer
        anchors.fill: card

        // Instantiate only the active widget family; keeping every layout tree
        // alive in plasmashell wastes memory and binding work on mode changes.
        Loader {
            anchors.fill: parent
            active: (root.layoutMode === "large"
                     || (root.layoutMode === "xl" && !root.gridReadable))
                    && (!root.fullGridMode || !root.gridReadable)
            sourceComponent: Component { WidgetLargeView { host: root } }
        }

        Loader {
            anchors.fill: parent
            active: root.layoutMode === "xl" && root.gridReadable && !root.fullGridMode
            sourceComponent: Component { WidgetSmartXlView { host: root } }
        }

        Loader {
            anchors.fill: parent
            active: (root.layoutMode === "large" || root.layoutMode === "xl")
                    && root.fullGridMode && root.gridReadable
            sourceComponent: Component { WidgetFocusedGridView { host: root } }
        }

        Loader {
            anchors.fill: parent
            active: root.layoutMode === "medium"
            sourceComponent: Component { WidgetMediumView { host: root } }
        }

        Loader {
            anchors.fill: parent
            active: root.layoutMode === "small"
            sourceComponent: Component { WidgetSmallView { host: root } }
        }
    }

}
