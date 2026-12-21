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
    property string subjectRange: "30days"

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
        var records = appState.statisticsRecordsModel || []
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

    function aggregateSubjects(range) {
        if (range === "all") return analytics.subjectDistribution || []
        var days = range === "30days" ? 30 : (range === "year" ? 365 : 7)
        var cutoff = new Date()
        cutoff = new Date(cutoff.getFullYear(), cutoff.getMonth(), cutoff.getDate() - (days - 1))
        var records = appState.statisticsRecordsModel || []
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

    spacing: 16

    StudyMetricCards {
        width: parent.width
        analytics: statsContent.analytics
        completedTaskCount: statsContent.completedTaskCount
        totalTaskCount: statsContent.totalTaskCount
        completionPercent: statsContent.completionPercent
    }

    StudyHeatmapCard {
        width: parent.width
        weeks: statsContent.heatmapWeeks
        selectedDate: statsContent.selectedHeatmapDate
        onDateSelected: function(date) { statsContent.selectedHeatmapDate = date }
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
