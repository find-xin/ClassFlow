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

        StudyTrendChart {
            width: (parent.width - 16) / 2
            points: statsContent.trendPoints
            mode: statsContent.trendMode
            onModeSelected: function(mode) { statsContent.trendMode = mode }
        }

        StudySubjectDonut {
            width: (parent.width - 16) / 2
            points: statsContent.subjectPoints
            totalMinutes: statsContent.subjectTotalMinutes
            range: statsContent.subjectRange
            onRangeSelected: function(range) { statsContent.subjectRange = range }
        }
    }
}
