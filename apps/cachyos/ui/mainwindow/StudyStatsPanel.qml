import QtQuick
import QtQuick.Controls
import ClassFlow

/// Lazy-loaded Pomodoro statistics, 26-week heatmap, trend chart and subject distribution.
Column {
    id: statsContent

    property var analytics: ({})
    property int completedTaskCount: 0
    property int totalTaskCount: 0
    property int completionPercent: 0
    property string selectedHeatmapDate: ""
    property string trendMode: "7days"
    property string subjectRange: "7days"

    readonly property var heatmapWeeks: analytics.heatmapWeeks || []
    readonly property var trendDays: analytics.trend7Days || []

    function parseIsoDate(value) {
        var parts = String(value || "").split("-")
        if (parts.length !== 3) return null
        var d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10))
        return isNaN(d.getTime()) ? null : d
    }

    function isoDay(date) {
        return date.getFullYear() + "-" + ("0" + (date.getMonth() + 1)).slice(-2)
               + "-" + ("0" + date.getDate()).slice(-2)
    }

    function aggregateTrend(mode) {
        var records = appState.pomodoroRecordsModel || []
        var buckets = []
        var lookup = ({})
        var now = new Date()
        if (mode === "week") {
            var monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7))
            for (var w = 7; w >= 0; --w) {
                var start = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() - w * 7)
                var key = isoDay(start)
                lookup[key] = { label: (start.getMonth() + 1) + "/" + start.getDate(), minutes: 0, count: 0 }
                buckets.push(key)
            }
        } else {
            for (var m = 5; m >= 0; --m) {
                var monthDate = new Date(now.getFullYear(), now.getMonth() - m, 1)
                var monthKey = monthDate.getFullYear() + "-" + ("0" + (monthDate.getMonth() + 1)).slice(-2)
                lookup[monthKey] = { label: (monthDate.getMonth() + 1) + "月", minutes: 0, count: 0 }
                buckets.push(monthKey)
            }
        }

        for (var i = 0; i < records.length; ++i) {
            var rec = records[i]
            var recDate = parseIsoDate(rec.date)
            if (!recDate) continue
            var bucketKey = ""
            if (mode === "week") {
                var recMonday = new Date(recDate.getFullYear(), recDate.getMonth(), recDate.getDate() - ((recDate.getDay() + 6) % 7))
                bucketKey = isoDay(recMonday)
            } else {
                bucketKey = recDate.getFullYear() + "-" + ("0" + (recDate.getMonth() + 1)).slice(-2)
            }
            if (lookup[bucketKey]) {
                lookup[bucketKey].minutes += rec.durationMinutes || 0
                lookup[bucketKey].count += 1
            }
        }

        var out = []
        for (var b = 0; b < buckets.length; ++b) {
            var bucket = lookup[buckets[b]]
            out.push({ label: bucket.label, minutes: bucket.minutes, count: bucket.count })
        }
        return out
    }

    readonly property var trendPoints: {
        var points
        if (trendMode === "week") points = aggregateTrend("week")
        else if (trendMode === "month") points = aggregateTrend("month")
        else points = trendDays
        var out = []
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            out.push({
                label: p.label,
                minutes: p.minutes,
                count: p.count,
                isCurrent: i === points.length - 1
            })
        }
        return out
    }

    readonly property bool trendHasData: {
        var points = trendPoints || []
        for (var i = 0; i < points.length; ++i) {
            if ((points[i].minutes || 0) > 0) return true
        }
        return false
    }

    function aggregateSubjects(range) {
        if (range === "all") return analytics.subjectDistribution || []
        var days = range === "30days" ? 30 : (range === "year" ? 365 : 7)
        var cutoff = new Date()
        cutoff = new Date(cutoff.getFullYear(), cutoff.getMonth(), cutoff.getDate() - (days - 1))
        var records = appState.pomodoroRecordsModel || []
        var totals = ({})
        var totalMinutes = 0
        for (var i = 0; i < records.length; ++i) {
            var rec = records[i]
            var d = parseIsoDate(rec.date)
            if (!d || d < cutoff) continue
            var subject = rec.courseName && rec.courseName.length > 0 ? rec.courseName : "未关联课程"
            totals[subject] = (totals[subject] || 0) + (rec.durationMinutes || 0)
            totalMinutes += rec.durationMinutes || 0
        }
        var out = []
        for (var key in totals) {
            out.push({
                subject: key,
                minutes: totals[key],
                ratio: totalMinutes > 0 ? totals[key] / totalMinutes : 0
            })
        }
        out.sort(function(a, b) { return b.minutes - a.minutes })
        return out
    }

    readonly property var subjectPoints: aggregateSubjects(subjectRange)
    readonly property int subjectTotalMinutes: {
        var total = 0
        var points = subjectPoints || []
        for (var i = 0; i < points.length; ++i) total += points[i].minutes || 0
        return total
    }

    function selectedHeatmapDay() {
        for (var w = 0; w < heatmapWeeks.length; ++w) {
            var days = heatmapWeeks[w].days || []
            for (var d = 0; d < days.length; ++d) {
                if (days[d].dateKey === selectedHeatmapDate) return days[d]
            }
        }
        return null
    }

    function heatmapColor(level) {
        // Mirrors macOS FocusHeatmapCard: accent-blue intensity ramp.
        switch (level) {
        case 1: return Theme.alpha(Theme.accent, 0.32)
        case 2: return Theme.alpha(Theme.accent, 0.58)
        case 3: return Theme.alpha(Theme.accent, 0.82)
        case 4: return Theme.accent
        default: return Theme.alpha(Theme.textPrimary, 0.05)
        }
    }

    spacing: 16

    Row {
        width: parent.width
        spacing: 12

        Repeater {
            model: [
                {
                    title: "连续专注",
                    value: String(statsContent.analytics.streakDays || 0),
                    unit: "天",
                    subtitle: (statsContent.analytics.streakDays || 0) > 0 ? "心流保持中 🔥" : "今日待打卡",
                    color: Theme.accent
                },
                {
                    title: "累计专注天数",
                    value: String(statsContent.analytics.totalActiveDays || 0),
                    unit: "天",
                    subtitle: "日均 " + Math.round(statsContent.analytics.dailyAverageMinutes || 0) + " 分钟",
                    color: Theme.darkMode ? "#E8A87C" : "#C47A45"
                },
                {
                    title: "累计专注时长",
                    value: ((statsContent.analytics.totalMinutes || 0) / 60).toFixed(1),
                    unit: "小时",
                    subtitle: "共 " + (statsContent.analytics.totalPomodoros || 0) + " 个番茄钟",
                    color: "#5B7FB5"
                },
                {
                    title: "任务完成率",
                    value: statsContent.totalTaskCount > 0
                           ? String(statsContent.completionPercent) : "—",
                    unit: statsContent.totalTaskCount > 0 ? "%" : "",
                    subtitle: statsContent.totalTaskCount > 0
                              ? "已完成 " + statsContent.completedTaskCount + "/" + statsContent.totalTaskCount + " 项"
                              : "暂无待办任务",
                    color: "#56A3A6"
                }
            ]

            delegate: Rectangle {
                required property var modelData
                width: (statsContent.width - 3 * 12) / 4
                height: 96
                radius: 14
                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
                border.width: 0.6
                border.color: Theme.alpha(Theme.textPrimary, 0.09)

                Column {
                    x: 15
                    y: 15
                    width: parent.width - 30
                    spacing: 6

                    Text {
                        text: modelData.title
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }
                    Row {
                        spacing: 3
                        Text {
                            text: modelData.value
                            font.family: Theme.fontFamily
                            font.pixelSize: 26
                            font.weight: Font.Bold
                            color: modelData.color
                        }
                        Text {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            text: modelData.unit
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: Theme.alpha(modelData.color, 0.8)
                        }
                    }
                    Text {
                        text: modelData.subtitle
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                        opacity: 0.85
                    }
                }
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 242
        radius: 16
        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
        border.width: 0.6
        border.color: Theme.alpha(Theme.textPrimary, 0.09)

        Column {
            x: 18
            y: 14
            width: parent.width - 36
            spacing: 10

            Item {
                width: parent.width
                height: 22

                Row {
                    spacing: 7
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    AppIcon { name: "flame"; iconSize: 16; color: Theme.accent }
                    Text {
                        text: "专注热力图谱"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Text {
                        text: "少"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.textSecondary
                    }
                    Repeater {
                        model: 4
                        delegate: Rectangle {
                            required property int index
                            width: 12
                            height: 12
                            radius: 3
                            color: statsContent.heatmapColor(index + 1)
                        }
                    }
                    Text {
                        text: "多"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.textSecondary
                    }
                }
            }

            Row {
                spacing: 4

                Column {
                    spacing: 4
                    Repeater {
                        model: ["一", "二", "三", "四", "五", "六", "日"]
                        delegate: Text {
                            required property var modelData
                            width: 14
                            height: 12
                            text: modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            color: Theme.textSecondary
                            opacity: 0.7
                        }
                    }
                }

                Row {
                    spacing: 4

                    Repeater {
                        model: statsContent.heatmapWeeks

                        delegate: Column {
                            required property var modelData
                            spacing: 4

                            Repeater {
                                model: modelData.days

                                delegate: Rectangle {
                                    required property var modelData
                                    width: 12
                                    height: 12
                                    radius: 3
                                    color: statsContent.heatmapColor(modelData.level || 0)
                                    border.width: statsContent.selectedHeatmapDate === modelData.dateKey ? 1.5 : 0
                                    border.color: Theme.accent

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: statsContent.selectedHeatmapDate = modelData.dateKey || ""
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 28
                radius: 8
                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.035)

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        var d = statsContent.selectedHeatmapDay()
                        if (!d) return "暂无专注记录"
                        return (d.dateKey || "") + "  ·  专注 " + (d.minutes || 0) + " 分钟 ("
                               + (d.count || 0) + " 次番茄专注)"
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                }
            }
        }
    }

    Row {
        width: parent.width
        spacing: 16

        Rectangle {
            width: (parent.width - 16) / 2
            height: 260
            radius: 16
            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
            border.width: 0.5
            border.color: Qt.rgba(1, 1, 1, 0.42)

            Column {
                x: 18
                y: 14
                width: parent.width - 36
                spacing: 10

                Item {
                    width: parent.width
                    height: 26

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "专注趋势洞察"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    SegmentedControl {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        options: ["近7天", "按周趋势", "按月趋势"]
                        currentIndex: statsContent.trendMode === "week" ? 1
                                      : (statsContent.trendMode === "month" ? 2 : 0)
                        segmentWidth: 64
                        segmentHeight: 22
                        fontSize: 11
                        onActivated: function(index) {
                            statsContent.trendMode = index === 1 ? "week" : (index === 2 ? "month" : "7days")
                        }
                    }
                }

                Canvas {
                    id: trendCanvas
                    width: parent.width
                    height: 150
                    property var chartData: statsContent.trendPoints
                    property string accentBarColor: Theme.darkMode ? "rgba(10,132,255,0.92)"
                                                                   : "rgba(0,122,255,0.92)"
                    property string mutedBarColor: "rgba(91,127,181,0.92)"
                    property string lineStrokeColor: Theme.darkMode ? "rgba(232,168,124,0.9)"
                                                                    : "rgba(196,122,69,0.9)"
                    onChartDataChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onVisibleChanged: if (visible) requestPaint()
                    Component.onCompleted: requestPaint()

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        if (!chartData || chartData.length === 0) return
                        var padLeft = 8
                        var padBottom = 22
                        var chartH = height - padBottom - 8
                        var step = (width - padLeft * 2) / chartData.length
                        var barW = Math.min(18, step * 0.45)
                        var maxMins = 30
                        var maxCount = 1
                        for (var i = 0; i < chartData.length; ++i) {
                            maxMins = Math.max(maxMins, chartData[i].minutes || 0)
                            maxCount = Math.max(maxCount, chartData[i].count || 0)
                        }
                        for (var j = 0; j < chartData.length; ++j) {
                            var cx = padLeft + step * (j + 0.5)
                            var h = ((chartData[j].minutes || 0) / maxMins) * chartH
                            ctx.fillStyle = chartData[j].isCurrent ? accentBarColor : mutedBarColor
                            ctx.fillRect(cx - barW / 2, height - padBottom - h, barW, h)
                        }
                        ctx.beginPath()
                        for (var k = 0; k < chartData.length; ++k) {
                            var x = padLeft + step * (k + 0.5)
                            var y = height - padBottom - ((chartData[k].count || 0) / maxCount) * chartH
                            if (k === 0) ctx.moveTo(x, y)
                            else ctx.lineTo(x, y)
                        }
                        ctx.strokeStyle = lineStrokeColor
                        ctx.lineWidth = 1.8
                        ctx.stroke()
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: statsContent.trendPoints
                        delegate: Text {
                            required property var modelData
                            width: (trendCanvas.width) / Math.max(1, statsContent.trendPoints.length)
                            text: modelData.label || ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: Theme.textSecondary
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    visible: !statsContent.trendHasData
                    text: "暂无专注趋势数据"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textSecondary
                    opacity: 0.7
                }

                Row {
                    spacing: 14
                    Rectangle { width: 8; height: 8; radius: 2; color: Theme.alpha(Theme.accent, 0.55) }
                    Text {
                        text: "专注时长 (柱状)"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.textSecondary
                    }
                    Rectangle { width: 8; height: 2; color: Theme.amberAccent }
                    Text {
                        text: "专注频次 (趋势折线)"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.textSecondary
                    }
                }
            }
        }

        Rectangle {
            width: (parent.width - 16) / 2
            height: 260
            radius: 16
            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
            border.width: 0.5
            border.color: Qt.rgba(1, 1, 1, 0.42)

            Column {
                x: 18
                y: 14
                width: parent.width - 36
                spacing: 10

                Item {
                    width: parent.width
                    height: 26

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "学科投入环形分布"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    SegmentedControl {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        options: ["近7天", "近30天", "按年查看", "全部"]
                        currentIndex: statsContent.subjectRange === "30days" ? 1
                                      : (statsContent.subjectRange === "year" ? 2
                                         : (statsContent.subjectRange === "all" ? 3 : 0))
                        segmentWidth: 46
                        segmentHeight: 22
                        fontSize: 11
                        onActivated: function(index) {
                            statsContent.subjectRange = index === 1 ? "30days"
                                                   : (index === 2 ? "year"
                                                      : (index === 3 ? "all" : "7days"))
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 190

                    Row {
                        visible: statsContent.subjectPoints.length > 0
                        width: parent.width
                        height: 178
                        spacing: 14

                        Item {
                            width: 154
                            height: 154
                            anchors.verticalCenter: parent.verticalCenter

                            Canvas {
                                id: donutCanvas
                                width: 150
                                height: 150
                                anchors.centerIn: parent
                                property var chartData: statsContent.subjectPoints
                                property var chartPalette: [Theme.darkMode ? "#0A84FF" : "#007AFF", "#5B7FB5", "#56A3A6",
                                                            (Theme.darkMode ? "#E8A87C" : "#C47A45"), "#9B59B6", "#3498DB"]
                                onChartDataChanged: requestPaint()
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                onVisibleChanged: if (visible) requestPaint()
                                Component.onCompleted: requestPaint()

                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var cx = width / 2
                                    var cy = height / 2
                                    var outer = 66
                                    var inner = 44
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, outer, 0, Math.PI * 2)
                                    ctx.arc(cx, cy, inner, 0, Math.PI * 2, true)
                                    ctx.fillStyle = "rgba(128,128,128,0.18)"
                                    ctx.fill()

                                    if (!chartData || chartData.length === 0) return
                                    var colors = chartPalette
                                    var start = -Math.PI / 2
                                    for (var i = 0; i < chartData.length; ++i) {
                                        var sweep = Math.PI * 2 * (chartData[i].ratio || 0)
                                        ctx.beginPath()
                                        ctx.arc(cx, cy, outer, start, start + sweep)
                                        ctx.arc(cx, cy, inner, start + sweep, start, true)
                                        ctx.fillStyle = colors[i % colors.length]
                                        ctx.fill()
                                        start += sweep
                                    }
                                }
                            }

                            Column {
                                anchors.centerIn: donutCanvas
                                spacing: 1
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "总投入"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    color: Theme.textSecondary
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: (statsContent.subjectTotalMinutes / 60.0).toFixed(1)
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    color: Theme.textPrimary
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "小时"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    color: Theme.textSecondary
                                }
                            }
                        }

                        Column {
                            width: parent.width - 168
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Repeater {
                                model: statsContent.subjectPoints.slice(0, 5)
                                delegate: Item {
                                    required property var modelData
                                    required property int index
                                    width: parent.width
                                    height: 24

                                    Rectangle {
                                        id: legendDot
                                        width: 8
                                        height: 8
                                        radius: 4
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: [Theme.accent, "#5B7FB5", "#56A3A6",
                                                (Theme.darkMode ? "#E8A87C" : "#C47A45"), "#9B59B6", "#3498DB"][index % 6]
                                    }

                                    Text {
                                        id: legendPercent
                                        anchors.right: legendMinutes.left
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Math.round((modelData.ratio || 0) * 100) + "%"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: Theme.textSecondary
                                    }

                                    Text {
                                        id: legendMinutes
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (modelData.minutes || 0) + "m"
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 9
                                        color: Theme.textSecondary
                                        opacity: 0.8
                                    }

                                    Text {
                                        anchors.left: legendDot.right
                                        anchors.leftMargin: 7
                                        anchors.right: legendPercent.left
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.subject || "未关联课程"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }

                    Column {
                        visible: statsContent.subjectPoints.length === 0
                        anchors.centerIn: parent
                        spacing: 6
                        AppIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: "pie-chart"
                            iconSize: 34
                            color: Theme.textSecondary
                            iconOpacity: 0.35
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "暂无学科专注数据"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: Theme.textSecondary
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "在待办中关联课表课程即可生成环形投入图"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: Theme.textSecondary
                            opacity: 0.8
                        }
                    }
                }
            }
        }
    }
}
