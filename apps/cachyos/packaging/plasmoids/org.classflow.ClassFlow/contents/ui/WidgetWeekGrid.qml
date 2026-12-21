import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

/// Proportional 7-day x time grid used by the ExtraLarge widget.
/// Mirrors macOS `embeddedWeekGrid` / `proportionalGridView`:
/// month axis + weekday header + soft day columns + hour rules + lane layout.
Item {
    id: root

    property var days: []
    property string todayDate: ""
    property bool darkTheme: false
    property color primaryColor: Kirigami.Theme.textColor
    property color secondaryColor: Qt.rgba(primaryColor.r, primaryColor.g, primaryColor.b, 0.62)
    property color accentColor: "#56A3A6"
    property color headerColor: "#1F1F1F"
    property color headerTextColor: "#FFFFFF"
    property int startMinutes: 8 * 60
    property int endMinutes: 22 * 60
    property int nowMinutes: -1
    property bool includeEvents: true
    property bool filterToRange: false
    property real cardOpacity: 0.88
    property real cardCornerRadius: 6
    property bool showAtPrefix: true
    property real scale: 1.0
    property int denseMode: -1 // -1 auto, 0 comfortable (XL), 1 dense (Large)
    property string emptyPrompt: "本周暂无课程安排"

    signal courseActivated(string itemId)

    readonly property bool dense: denseMode >= 0 ? denseMode === 1 : width < 720
    readonly property real blockScale: Math.min(dense ? 1.2 : 1.5, scale)
    readonly property real chromeScale: dense ? Math.min(1.2, scale) : Math.min(1.6, scale)
    readonly property real axisWidth: Math.round((dense ? 23 : 33) * chromeScale)
    // macOS keeps a 4pt gutter between the hour labels and the day columns;
    // the hour rules start after that gutter instead of under the labels.
    readonly property real axisGap: Math.round(4 * scale)
    readonly property real columnSpacing: Math.round((dense ? 3 : 4) * scale)
    readonly property real headerHeight: Math.round(26 * scale)
    readonly property real topMinutes: startMinutes
    readonly property real bottomMinutes: endMinutes
    readonly property real minuteSpan: Math.max(60, bottomMinutes - topMinutes)
    // macOS maps the time range across the full grid height; the first and last
    // hour rules sit on the grid edges instead of being inset by extra padding.
    readonly property real verticalPadding: 0
    readonly property int columnCount: Math.max(1, days.length)
    readonly property real columnsWidth: Math.max(40, width - axisWidth - axisGap)
    readonly property real columnWidth: Math.max(8, (columnsWidth - columnSpacing * (columnCount - 1)) / columnCount)
    readonly property var hourTicks: {
        var out = []
        var first = Math.ceil(topMinutes / 120) * 2
        var last = Math.floor(bottomMinutes / 60)
        for (var h = first; h <= last; h += 2) out.push(h)
        if (out.length === 0) out.push(Math.floor(topMinutes / 60))
        return out
    }
    readonly property string monthNumber: {
        if (days.length === 0) return ""
        var first = String(days[0].date || "")
        if (first.length < 7) return ""
        return String(parseInt(first.substring(5, 7), 10))
    }
    readonly property int totalBlocks: {
        // Cheap visibility count for the empty state; blocksFor() runs the
        // full lane placement pass and is reserved for the visible delegates.
        var count = 0
        for (var i = 0; i < days.length; ++i) {
            var list = (days[i] && days[i].courses) || []
            for (var j = 0; j < list.length; ++j) {
                var item = list[j]
                if (!includeEvents && item.isEvent) continue
                var start = timeMinutes(item.startTime)
                var end = timeMinutes(item.endTime)
                if (start < 0 || end <= start) continue
                if (filterToRange && (end <= topMinutes || start >= bottomMinutes)) continue
                count += 1
            }
        }
        return count
    }

    function colorFromHex(hexValue, alpha) {
        var hex = String(hexValue || "#56A3A6").replace("#", "")
        if (hex.length !== 6) hex = "56A3A6"
        var r = parseInt(hex.substring(0, 2), 16) / 255
        var g = parseInt(hex.substring(2, 4), 16) / 255
        var b = parseInt(hex.substring(4, 6), 16) / 255
        return Qt.rgba(r, g, b, alpha === undefined ? 1.0 : alpha)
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

    function yFor(minutes) {
        var fraction = Math.max(0, Math.min(1, (minutes - topMinutes) / minuteSpan))
        return verticalPadding + fraction * Math.max(0, gridArea.height - 1)
    }

    function isLight(color) {
        return (color.r * 0.299 + color.g * 0.587 + color.b * 0.114) > 0.62
    }

    function roomLabel(item) {
        var location = String((item && item.location) || "")
        if (location.length === 0) return ""
        return showAtPrefix ? ("@" + location) : location
    }

    function estimatedGlyphWidth(code, fontSize) {
        if (code === 0x20) return fontSize * 0.35
        if (code >= 0x21 && code <= 0x7E) return fontSize * 0.56
        if (code === 0x3000 || (code >= 0x3400 && code <= 0x4DBF)
            || (code >= 0x4E00 && code <= 0x9FFF)
            || (code >= 0xAC00 && code <= 0xD7AF)
            || (code >= 0xFF00 && code <= 0xFFEF)) return fontSize
        return fontSize * 0.78
    }

    function estimatedTitleLineCount(title, fontSize, availableWidth) {
        var text = String(title || "")
        if (text.length === 0 || fontSize <= 0 || availableWidth <= 0) return 1
        var lines = 1
        var used = 0
        for (var i = 0; i < text.length; ++i) {
            var glyph = estimatedGlyphWidth(text.charCodeAt(i), fontSize)
            if (used > 0 && used + glyph > availableWidth) {
                lines += 1
                used = glyph
            } else {
                used += glyph
            }
        }
        return lines
    }

    /// Port of macOS Build 50 `WidgetWeekLayoutEngine.gridCardTypography`:
    /// derive a 1-9 line title budget from measured card height/width and let
    /// the footer yield when removing it buys another title line.
    function gridCardTypography(height, width, isDenseWidth, isCourse, hasFooter,
                                laneCount, title, leadingPadding, trailingPadding) {
        var padV = 2.5
        // macOS Build 52: taller cards step the title font up at 52pt/70pt
        // (+1pt per tier) instead of only stacking more tiny 8pt lines; footer
        // size steps +0.5pt and line height follows fontSize * 1.2.
        var sizeTier = height >= 70 ? 2 : (height >= 52 ? 1 : 0)
        var fontSize = (isDenseWidth ? 8.0 : 8.5) + sizeTier * 1.0
        var footerFont = (isDenseWidth ? 6.5 : 7.0) + (sizeTier >= 1 ? 0.5 : 0.0)
        var estLineH = fontSize * 1.2

        function build(withFooter) {
            if (height >= 30) {
                var reserve = withFooter ? (footerFont + 3.5) : 0.0
                var avail = Math.max(0, height - padV * 2 - reserve)
                var lines = Math.max(1, Math.min(9, Math.floor((avail + 0.5) / estLineH)))
                return {
                    showsTitle: true,
                    titleFontSize: fontSize,
                    titleLineLimit: lines,
                    showFooter: withFooter,
                    footerFontSize: footerFont,
                    paddingVertical: padV,
                    minimumScaleFactor: lines >= 2 ? 0.85 : 0.80
                }
            }
            if (height >= 19) {
                padV = 1.5
                fontSize = isDenseWidth ? 7.5 : 8.0
                estLineH = isDenseWidth ? 9.0 : 9.6
                var allowFooter = isCourse && withFooter && height >= 26 && width >= 30
                var reserve2 = allowFooter ? 8.5 : 0.0
                var avail2 = Math.max(0, height - padV * 2 - reserve2)
                var lines2 = Math.max(1, Math.min(9, Math.floor((avail2 + 0.5) / estLineH)))
                return {
                    showsTitle: true,
                    titleFontSize: fontSize,
                    titleLineLimit: lines2,
                    showFooter: allowFooter,
                    footerFontSize: 6.5,
                    paddingVertical: padV,
                    minimumScaleFactor: lines2 >= 2 ? 0.84 : 0.80
                }
            }
            if (height >= 10 || laneCount === 1) {
                return {
                    showsTitle: true,
                    titleFontSize: isDenseWidth ? 6.8 : 7.2,
                    titleLineLimit: 1,
                    showFooter: false,
                    footerFontSize: 6.5,
                    paddingVertical: 0.5,
                    minimumScaleFactor: 0.78
                }
            }
            return {
                showsTitle: false,
                titleFontSize: 6.5,
                titleLineLimit: 1,
                showFooter: false,
                footerFontSize: 6.5,
                paddingVertical: 0.5,
                minimumScaleFactor: 0.78
            }
        }

        var base = build(hasFooter)
        if (!title || title.length === 0 || !base.showFooter || !hasFooter) return base
        var textWidth = Math.max(1, width - leadingPadding - trailingPadding)
        var required = estimatedTitleLineCount(title, base.titleFontSize * base.minimumScaleFactor, textWidth)
        if (required <= base.titleLineLimit) return base
        var withoutFooter = build(false)
        return withoutFooter.titleLineLimit > base.titleLineLimit ? withoutFooter : base
    }

    /// Greedy lane assignment per overlap cluster, matching the macOS layout engine.
    function blocksFor(day) {
        var raw = []
        var source = (day && day.courses) || []
        for (var i = 0; i < source.length; ++i) {
            var item = source[i]
            if (!includeEvents && item.isEvent) continue
            var start = timeMinutes(item.startTime)
            var end = timeMinutes(item.endTime)
            if (start < 0 || end <= start) continue
            if (filterToRange && (end <= topMinutes || start >= bottomMinutes)) continue
            raw.push({ item: item, start: Math.max(start, topMinutes), end: Math.min(end, bottomMinutes) })
        }
        raw.sort(function(a, b) {
            if (a.start !== b.start) return a.start - b.start
            return a.end - b.end
        })

        var groups = []
        var current = null
        for (var j = 0; j < raw.length; ++j) {
            var block = raw[j]
            if (!current || block.start >= current.end) {
                current = { blocks: [], end: block.end }
                groups.push(current)
            }
            current.blocks.push(block)
            current.end = Math.max(current.end, block.end)
        }

        var out = []
        for (var g = 0; g < groups.length; ++g) {
            var lanes = []
            var groupBlocks = groups[g].blocks
            for (var b = 0; b < groupBlocks.length; ++b) {
                var entry = groupBlocks[b]
                var placed = false
                for (var l = 0; l < lanes.length; ++l) {
                    if (lanes[l] <= entry.start) {
                        lanes[l] = entry.end
                        entry.laneIndex = l
                        placed = true
                        break
                    }
                }
                if (!placed) {
                    entry.laneIndex = lanes.length
                    lanes.push(entry.end)
                }
            }
            for (var k = 0; k < groupBlocks.length; ++k) {
                groupBlocks[k].laneCount = Math.max(1, lanes.length)
                out.push(groupBlocks[k])
            }
        }
        return out
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Math.max(2, Math.round(3 * scale))

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: root.headerHeight
            clip: false

            Item {
                x: 0
                width: root.axisWidth
                height: root.headerHeight

                Column {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: Math.round(-2 * root.chromeScale)
                    spacing: -1
                    PlasmaComponents.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.monthNumber
                        font.family: "Inter"
                        font.pixelSize: Math.round((root.dense ? 9 : 9.5) * root.chromeScale)
                        font.weight: Font.Bold
                        color: root.primaryColor
                    }
                    PlasmaComponents.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "月"
                        font.family: "Inter"
                        font.pixelSize: Math.round((root.dense ? 7 : 7.5) * root.chromeScale)
                        font.weight: Font.Medium
                        color: root.secondaryColor
                    }
                }
            }

            Repeater {
                model: root.days
                delegate: Item {
                    required property var modelData
                    required property int index
                    x: root.axisWidth + root.axisGap + index * (root.columnWidth + root.columnSpacing)
                    width: root.columnWidth
                    height: root.headerHeight

                    Column {
                        anchors.centerIn: parent
                        spacing: 1

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 1.5
                            PlasmaComponents.Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.shortDay(modelData.dayName)
                                font.family: "Inter"
                                font.pixelSize: Math.round((root.dense ? 8.5 : 9) * root.scale)
                                font.weight: modelData.date === root.todayDate ? Font.Bold : Font.Medium
                                color: modelData.date === root.todayDate
                                       ? root.primaryColor
                                       : Qt.rgba(root.secondaryColor.r, root.secondaryColor.g, root.secondaryColor.b, 0.88)
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !root.includeEvents
                                         && (modelData.courses || []).some(function(item) { return item.isEvent })
                                width: 2.5
                                height: 2.5
                                radius: 1.25
                                color: Qt.rgba(root.secondaryColor.r, root.secondaryColor.g, root.secondaryColor.b, 0.55)
                            }
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: root.dense ? 15 : 16
                            height: root.dense ? 15 : 16
                            radius: 5
                            color: modelData.date === root.todayDate ? root.headerColor : "transparent"
                            PlasmaComponents.Label {
                                anchors.centerIn: parent
                                text: root.dayNumber(modelData.date)
                                font.family: "Inter"
                                font.pixelSize: Math.round((root.dense ? 8.5 : 9) * root.scale)
                                font.weight: modelData.date === root.todayDate ? Font.Bold : Font.Normal
                                color: modelData.date === root.todayDate ? root.headerTextColor : root.secondaryColor
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: gridArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Repeater {
                model: root.days
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    x: root.axisWidth + root.axisGap + index * (root.columnWidth + root.columnSpacing)
                    y: 0
                    width: root.columnWidth
                    height: gridArea.height
                    radius: Math.round(4 * root.scale)
                    color: modelData.date === root.todayDate
                           ? Qt.rgba(root.primaryColor.r, root.primaryColor.g, root.primaryColor.b, 0.035)
                           : Qt.rgba(root.primaryColor.r, root.primaryColor.g, root.primaryColor.b, 0.014)
                }
            }

            Repeater {
                model: root.hourTicks
                delegate: Item {
                    required property int modelData
                    required property int index
                    readonly property real lineY: root.yFor(modelData * 60)
                    readonly property real labelHeight: Math.round(10 * root.scale)
                    readonly property real labelY: Math.min(Math.max(0, root.yFor(modelData * 60) - labelHeight / 2),
                                                           Math.max(0, gridArea.height - labelHeight))
                    x: root.axisWidth + root.axisGap
                    y: lineY
                    width: root.columnsWidth
                    height: 1

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Qt.rgba(root.primaryColor.r, root.primaryColor.g, root.primaryColor.b,
                                       (index === 0 || index === root.hourTicks.length - 1) ? 0.10 : 0.06)
                    }
                    PlasmaComponents.Label {
                        x: -(root.axisWidth + root.axisGap)
                        y: Math.round(labelY - lineY)
                        width: root.axisWidth - Math.round(4 * root.scale)
                        height: labelHeight
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignRight
                        text: root.dense
                              ? (modelData < 10 ? ("0" + modelData) : String(modelData))
                              : (modelData < 10 ? ("0" + modelData + ":00") : (modelData + ":00"))
                        font.family: "monospace"
                        font.pixelSize: Math.round((root.dense ? 8 : 8.5) * root.chromeScale)
                        font.weight: Font.Medium
                        color: Qt.rgba(root.secondaryColor.r, root.secondaryColor.g, root.secondaryColor.b, 0.85)
                    }
                }
            }

            Repeater {
                model: root.days
                delegate: Item {
                    required property var modelData
                    required property int index

                    x: root.axisWidth + root.axisGap + index * (root.columnWidth + root.columnSpacing)
                    y: 0
                    width: root.columnWidth
                    height: gridArea.height
                    clip: true

                    Repeater {
                        model: root.blocksFor(modelData)
                        delegate: Rectangle {
                            id: blockCard
                            required property var modelData
                            readonly property var blockItem: modelData.item
                            readonly property bool eventItem: !!blockItem.isEvent
                            readonly property real laneGap: Math.max(1.5, Math.round(2 * root.scale))
                            readonly property real laneWidth: Math.max(4, (parent.width - (modelData.laneCount - 1) * laneGap) / modelData.laneCount)
                            readonly property real logicalWidth: laneWidth / root.blockScale
                            readonly property color baseColor: root.colorFromHex(blockItem.color)
                            readonly property bool lightCourse: !eventItem && root.isLight(baseColor)
                            // Mirrors Color+Hex.swift deepShade: pastel course cards use
                            // a 45%-brightness foreground instead of plain black.
                            readonly property color deepShade: Qt.rgba(baseColor.r * 0.45,
                                                                       baseColor.g * 0.45,
                                                                       baseColor.b * 0.45, 1.0)
                            // Calendar events always use a pale tint, so their text must
                            // follow the theme foreground; only solid course cards switch
                            // to white on saturated colors.
                            readonly property color textColor: eventItem
                                ? (root.darkTheme ? Qt.rgba(1, 1, 1, 0.95)
                                                  : Qt.rgba(root.primaryColor.r, root.primaryColor.g,
                                                            root.primaryColor.b, 0.90))
                                : (lightCourse ? deepShade : Qt.rgba(1, 1, 1, 0.96))
                            readonly property color metaColor: eventItem
                                ? root.secondaryColor
                                : Qt.rgba(textColor.r, textColor.g, textColor.b, 0.82)
                            readonly property real padLeading: (eventItem ? (root.dense ? 4.5 : 5.5)
                                                                          : (root.dense ? 3.0 : 4.5)) * root.scale
                            readonly property real padTrailing: (root.dense ? 2.5 : 4.0) * root.scale
                            readonly property int radiusPx: Math.max(4, Math.round(
                                Math.min(root.dense ? 5.5 : 7.0, Math.max(3.5, root.cardCornerRadius))
                                * Math.min(root.scale, 1.5)))
                            readonly property string roomText: root.roomLabel(blockItem)
                            // Mirrors WidgetWeekGridView.swift footer thresholds:
                            // room >= 24pt, clock >= 28pt, start-end range >= 66pt.
                            readonly property string metaText: {
                                if (roomText.length > 0 && logicalWidth >= 24) return roomText
                                var start = String(blockItem.startTime || "")
                                var end = String(blockItem.endTime || "")
                                if (start.length > 0 && logicalWidth >= 28) {
                                    if (!root.dense && logicalWidth >= 66 && end.length > 0)
                                        return start + "-" + end
                                    return start
                                }
                                return ""
                            }
                            readonly property bool roomFooter: roomText.length > 0 && logicalWidth >= 24
                            readonly property bool hasFooter: metaText.length > 0
                            readonly property var typography: root.gridCardTypography(
                                height / root.blockScale,
                                logicalWidth,
                                root.dense,
                                !eventItem,
                                hasFooter,
                                modelData.laneCount,
                                blockItem.title || "",
                                padLeading / root.blockScale,
                                padTrailing / root.blockScale
                            )
                            readonly property int titlePixelSize: Math.max(6, Math.round(
                                typography.titleFontSize * root.blockScale))
                            readonly property int footerPixelSize: Math.max(6, Math.round(
                                typography.footerFontSize * root.blockScale))

                            x: modelData.laneIndex * (laneWidth + laneGap)
                            y: root.yFor(modelData.start)
                            width: laneWidth
                            height: Math.max(Math.round((root.dense ? 9 : 11) * root.scale),
                                             root.yFor(modelData.end) - root.yFor(modelData.start) - Math.max(1, Math.round(1.5 * root.scale)))
                            radius: radiusPx
                            color: eventItem
                                   ? root.colorFromHex(blockItem.color, root.darkTheme ? 0.30 : 0.16)
                                   : root.colorFromHex(blockItem.color,
                                                       root.darkTheme ? Math.min(0.82, root.cardOpacity) : root.cardOpacity)
                            border.width: 0.5
                            border.color: root.colorFromHex(blockItem.color,
                                                            eventItem ? (root.darkTheme ? 0.28 : 0.16)
                                                                      : (root.darkTheme ? 0.35 : 0.22))
                            clip: true

                            // Course cards keep the macOS top-edge sheen while
                            // event cards stay flat and pale.
                            Rectangle {
                                anchors.fill: parent
                                radius: blockCard.radiusPx
                                visible: !eventItem
                                gradient: Gradient {
                                    GradientStop {
                                        position: 0.0
                                        color: root.darkTheme ? Qt.rgba(1, 1, 1, 0.08)
                                                              : Qt.rgba(1, 1, 1, 0.18)
                                    }
                                    GradientStop {
                                        position: 0.5
                                        color: "transparent"
                                    }
                                }
                            }

                            // Event cards use the macOS leading 2.5-3pt accent bar.
                            Rectangle {
                                visible: eventItem
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: Math.max(0.5, Math.round(root.scale))
                                width: Math.max(2.5, Math.round(2.5 * root.scale))
                                radius: Math.round(1.25 * root.scale)
                                color: blockCard.baseColor
                            }

                            // Mirror macOS Build 56/60: on very dense grids
                            // (90+ routine cards) keep only courses clickable
                            // so event handlers stay bounded on focusedGrid.
                            MouseArea {
                                anchors.fill: parent
                                enabled: root.totalBlocks <= 36 || !blockCard.eventItem
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.courseActivated(blockItem.id || "")
                            }

                            PlasmaComponents.Label {
                                id: blockTitle
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.bottom: blockCard.typography.showFooter ? blockFooter.top : parent.bottom
                                anchors.leftMargin: Math.round(blockCard.padLeading)
                                anchors.rightMargin: Math.round(blockCard.padTrailing)
                                anchors.topMargin: Math.round(blockCard.typography.paddingVertical * root.blockScale)
                                anchors.bottomMargin: blockCard.typography.showFooter ? 0 : Math.round(blockCard.typography.paddingVertical * root.blockScale)
                                visible: blockCard.typography.showsTitle
                                         && blockCard.laneWidth >= 16 * root.scale
                                text: blockItem.title || ""
                                font.family: "Inter"
                                font.pixelSize: blockCard.titlePixelSize
                                lineHeight: blockCard.titlePixelSize * 1.2
                                lineHeightMode: Text.FixedHeight
                                font.weight: blockItem.isEvent ? Font.DemiBold : Font.Bold
                                color: blockCard.textColor
                                wrapMode: Text.Wrap
                                maximumLineCount: blockCard.typography.titleLineLimit
                                elide: Text.ElideRight
                                clip: true
                            }

                            PlasmaComponents.Label {
                                id: blockFooter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: Math.round(blockCard.padLeading)
                                anchors.rightMargin: Math.round(blockCard.padTrailing)
                                anchors.bottomMargin: Math.round(blockCard.typography.paddingVertical * root.blockScale)
                                visible: blockCard.typography.showFooter
                                text: blockCard.metaText
                                font.family: blockCard.roomFooter ? "Inter" : "monospace"
                                font.pixelSize: blockCard.footerPixelSize
                                lineHeight: blockCard.footerPixelSize * 1.2
                                lineHeightMode: Text.FixedHeight
                                font.weight: blockCard.roomFooter ? Font.DemiBold : Font.Medium
                                color: blockCard.metaColor
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }
                    }
                }
            }

            // Current-time marker for today's column.
            Item {
                visible: root.nowMinutes >= root.topMinutes && root.nowMinutes <= root.bottomMinutes
                x: {
                    if (!root.todayDate) return 0
                    for (var i = 0; i < root.days.length; ++i) {
                        if (root.days[i].date === root.todayDate)
                            return root.axisWidth + root.axisGap
                                   + i * (root.columnWidth + root.columnSpacing)
                    }
                    return 0
                }
                y: root.yFor(root.nowMinutes)
                width: root.columnWidth
                height: 1

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.rgba(1, 0.23, 0.19, 0.85)
                }
                Rectangle {
                    x: -1.5
                    y: -1.5
                    width: 4
                    height: 4
                    radius: 2
                    color: "#FF3B30"
                }
            }

            Rectangle {
                visible: root.totalBlocks === 0
                anchors.centerIn: parent
                width: emptyRow.implicitWidth + Math.round(24 * root.scale)
                height: emptyRow.implicitHeight + Math.round(16 * root.scale)
                radius: Math.round(9 * root.scale)
                color: root.darkTheme ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.72)
                border.width: 0.75
                border.color: Qt.rgba(root.primaryColor.r, root.primaryColor.g, root.primaryColor.b, 0.08)

                Row {
                    id: emptyRow
                    anchors.centerIn: parent
                    spacing: 6
                    Kirigami.Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(16 * root.scale)
                        height: Math.round(16 * root.scale)
                        source: "view-calendar"
                        color: root.secondaryColor
                    }
                    PlasmaComponents.Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.emptyPrompt
                        font.family: "Inter"
                        font.pixelSize: Math.round(10 * root.scale)
                        font.weight: Font.Bold
                        color: root.primaryColor
                    }
                }
            }
        }
    }
}
