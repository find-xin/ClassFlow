import SwiftUI
import ClassFlowCore

/// Comprehensive Pomodoro ToDo (番茄ToDo) style Heatmap & Analytics View.
/// Features a full-semester GitHub-style contribution heatmap, multi-period trend analytics
/// (7-day, weekly, monthly combined Bar + Line charts), circular Donut chart for subject distribution,
/// and core streak metrics.
public struct PomodoroStatisticsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var appState: AppState

    // 1. Trend Period Selection (近7天, 按周趋势, 按月趋势)
    public enum TrendPeriod: String, CaseIterable, Identifiable {
        case past7Days = "近7天"
        case weekly = "按周趋势"
        case monthly = "按月趋势"
        public var id: String { rawValue }
    }

    public enum DonutTimeRange: String, CaseIterable, Identifiable {
        case week = "近7天"
        case month = "近30天"
        case year = "按年查看"
        case all = "全部"
        public var id: String { rawValue }
    }

    public init(appState: AppState) {
        self.appState = appState
        _cachedAnalytics = State(initialValue: .empty)
    }

    // MARK: - Thread-Safe Cached DateFormatters
    enum DateFormatters {
        static let monthOnly: DateFormatter = {
            let df = DateFormatter()
            df.dateFormat = "M月"
            df.calendar = Calendar.current
            return df
        }()
        static let weekdayShort: DateFormatter = {
            let df = DateFormatter()
            df.locale = Locale(identifier: "zh_CN")
            df.dateFormat = "EEE"
            df.calendar = Calendar.current
            return df
        }()
    }

    private var calendar: Calendar {
        Calendar.current
    }

    // MARK: - Pre-Calculated Analytics Snapshot for 120Hz Fluid Scrolling

    public struct HeatmapDayItem: Identifiable, Sendable {
        public var id: String { dateKey }
        public let dateKey: String
        public let minutes: Int
        public let count: Int
        public let isFuture: Bool
        public let isToday: Bool
    }

    public struct HeatmapWeekItem: Identifiable, Sendable {
        public var id: Int { weekOffset }
        public let weekOffset: Int
        public let days: [HeatmapDayItem]
    }

    public struct AnalyticsSnapshot: Sendable {
        public let dailyMinutes: [String: Int]
        public let dailyCounts: [String: Int]
        public let streakDays: Int
        public let totalActiveDays: Int
        public let totalMinutes: Int
        public let totalPomodoros: Int
        public let dailyAverageMinutes: Double
        public let completedTaskCount: Int
        public let totalTaskCount: Int
        public let completedPercentage: Int
        public let heatmapWeeks: [HeatmapWeekItem]
        public let dataSignature: Int

        public static let empty = AnalyticsSnapshot(
            dailyMinutes: [:],
            dailyCounts: [:],
            streakDays: 0,
            totalActiveDays: 0,
            totalMinutes: 0,
            totalPomodoros: 0,
            dailyAverageMinutes: 0,
            completedTaskCount: 0,
            totalTaskCount: 0,
            completedPercentage: 0,
            heatmapWeeks: [],
            dataSignature: 0
        )
    }

    @State private var cachedAnalytics: AnalyticsSnapshot

    private static func computeAnalytics(records: [PomodoroRecord], tasks: [PomodoroTask]) -> AnalyticsSnapshot {
        let calendar = Calendar.current
        let now = Date()
        let todayComps = calendar.dateComponents([.year, .month, .day], from: now)
        let todayDayNumber = FastISODate.daysFromCivil(
            year: todayComps.year ?? 1970,
            month: todayComps.month ?? 1,
            day: todayComps.day ?? 1
        )

        var minutesByDay: [Int: Int] = [:]
        var minutesMap: [String: Int] = [:]
        var countsMap: [String: Int] = [:]
        minutesByDay.reserveCapacity(records.count)
        minutesMap.reserveCapacity(records.count)
        countsMap.reserveCapacity(records.count)

        for rec in records {
            let comps = calendar.dateComponents([.year, .month, .day], from: rec.completedAt)
            let dayNum = FastISODate.daysFromCivil(
                year: comps.year ?? 1970,
                month: comps.month ?? 1,
                day: comps.day ?? 1
            )
            minutesByDay[dayNum, default: 0] += rec.durationMinutes
            let key = FastISODate.formatDayNumber(dayNum)
            minutesMap[key, default: 0] += rec.durationMinutes
            countsMap[key, default: 0] += 1
        }

        // Streak using O(1) civil day-number arithmetic
        var streak = 0
        var checkDayNumber = todayDayNumber
        if (minutesByDay[todayDayNumber] ?? 0) > 0 {
            streak = 1
            checkDayNumber = todayDayNumber - 1
        } else if (minutesByDay[todayDayNumber - 1] ?? 0) > 0 {
            streak = 1
            checkDayNumber = todayDayNumber - 2
        }
        if streak > 0 {
            while (minutesByDay[checkDayNumber] ?? 0) > 0 {
                streak += 1
                checkDayNumber -= 1
            }
        }

        let activeDays = minutesMap.filter { $0.value > 0 }.count
        let totMinutes = records.reduce(0) { $0 + $1.durationMinutes }
        let totPomodoros = records.count
        let avgMins = activeDays > 0 ? Double(totMinutes) / Double(activeDays) : 0

        let completed = tasks.filter { $0.isCompleted }.count
        let totTasks = tasks.count
        let pct = totTasks > 0 ? Int(Double(completed) / Double(totTasks) * 100.0) : 0

        // Precompute 24 weeks of Heatmap cells via FastISODate without per-day DateFormatter/Calendar allocations
        let totalWeeks = 24
        let weekdayISO = FastISODate.weekdayISO(dayNumber: todayDayNumber) // 1 = Mon ... 7 = Sun
        let thisMondayDayNumber = todayDayNumber - (weekdayISO - 1)
        let startMondayDayNumber = thisMondayDayNumber - (totalWeeks - 1) * 7

        var weeks: [HeatmapWeekItem] = []
        weeks.reserveCapacity(totalWeeks)

        for weekOffset in 0..<totalWeeks {
            let weekStartDayNumber = startMondayDayNumber + weekOffset * 7
            var days: [HeatmapDayItem] = []
            days.reserveCapacity(7)
            for dayOffset in 0..<7 {
                let dayNumber = weekStartDayNumber + dayOffset
                let key = FastISODate.formatDayNumber(dayNumber)
                let mins = minutesMap[key] ?? 0
                let count = countsMap[key] ?? 0
                let isFuture = dayNumber > todayDayNumber
                let isToday = (dayNumber == todayDayNumber)
                days.append(HeatmapDayItem(
                    dateKey: key,
                    minutes: mins,
                    count: count,
                    isFuture: isFuture,
                    isToday: isToday
                ))
            }
            weeks.append(HeatmapWeekItem(weekOffset: weekOffset, days: days))
        }

        var signatureHasher = Hasher()
        signatureHasher.combine(todayDayNumber)
        for rec in records.sorted(by: { ($0.completedAt, $0.id.uuidString) < ($1.completedAt, $1.id.uuidString) }) {
            signatureHasher.combine(rec.id)
            signatureHasher.combine(rec.durationMinutes)
            signatureHasher.combine(Int(rec.completedAt.timeIntervalSince1970))
            signatureHasher.combine(rec.courseName)
            signatureHasher.combine(rec.tag)
            signatureHasher.combine(rec.taskTitle)
        }
        for task in tasks.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            signatureHasher.combine(task.id)
            signatureHasher.combine(task.title)
            signatureHasher.combine(task.isCompleted)
            signatureHasher.combine(task.dueDate)
        }

        return AnalyticsSnapshot(
            dailyMinutes: minutesMap,
            dailyCounts: countsMap,
            streakDays: streak,
            totalActiveDays: activeDays,
            totalMinutes: totMinutes,
            totalPomodoros: totPomodoros,
            dailyAverageMinutes: avgMins,
            completedTaskCount: completed,
            totalTaskCount: totTasks,
            completedPercentage: pct,
            heatmapWeeks: weeks,
            dataSignature: signatureHasher.finalize()
        )
    }

    // MARK: - Body

    public var body: some View {
        let stats = cachedAnalytics

        return VStack(alignment: .leading, spacing: 20) {
            // 1. Metric Overview Cards
            HStack(spacing: 12) {
                metricBox(
                    title: "连续专注",
                    value: "\(stats.streakDays)",
                    unit: "天",
                    subtitle: stats.streakDays > 0 ? "心流保持中 🔥" : "今日待打卡",
                    color: .accentColor
                )
                metricBox(
                    title: "累计专注天数",
                    value: "\(stats.totalActiveDays)",
                    unit: "天",
                    subtitle: "日均 \(String(format: "%.0f", stats.dailyAverageMinutes)) 分钟",
                    color: colorScheme == .dark ? Color(hex: "#E8A87C") : Color(hex: "#C47A45")
                )
                metricBox(
                    title: "累计专注时长",
                    value: String(format: "%.1f", Double(stats.totalMinutes) / 60.0),
                    unit: "小时",
                    subtitle: "共 \(stats.totalPomodoros) 个番茄钟",
                    color: Color(hex: "#5B7FB5")
                )
                metricBox(
                    title: "任务完成率",
                    value: stats.totalTaskCount > 0 ? "\(stats.completedPercentage)%" : "—",
                    unit: "",
                    subtitle: stats.totalTaskCount > 0 ? "已完成 \(stats.completedTaskCount)/\(stats.totalTaskCount) 项" : "暂无待办任务",
                    color: Color(hex: "#56A3A6")
                )
            }

            // 2. Full-Width Heatmap Card (专注热力图谱) - Isolated hover scope
            HeatmapCardSection(weeks: stats.heatmapWeeks)

            // 3. Multi-Period Trend (Bar + Line Chart) & Subject Distribution (Donut Chart)
            HStack(alignment: .top, spacing: 16) {
                FocusTrendChartSection(
                    dailyMinutes: stats.dailyMinutes,
                    dailyCounts: stats.dailyCounts,
                    dataSignature: stats.dataSignature
                )
                .frame(maxWidth: .infinity)

                SubjectDonutChartSection(
                    records: appState.pomodoroRecords,
                    dataSignature: stats.dataSignature
                )
                    .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            cachedAnalytics = Self.computeAnalytics(records: appState.pomodoroRecords, tasks: appState.currentSemesterPomodoroTasks)
        }
        .onChange(of: appState.pomodoroRecords) { _, _ in
            cachedAnalytics = Self.computeAnalytics(records: appState.pomodoroRecords, tasks: appState.currentSemesterPomodoroTasks)
        }
        .onChange(of: appState.pomodoroTasks) { _, _ in
            cachedAnalytics = Self.computeAnalytics(records: appState.pomodoroRecords, tasks: appState.currentSemesterPomodoroTasks)
        }
        .onChange(of: appState.currentSemesterId) { _, _ in
            cachedAnalytics = Self.computeAnalytics(records: appState.pomodoroRecords, tasks: appState.currentSemesterPomodoroTasks)
        }
        .onChange(of: appState.currentCalendarDay) { _, _ in
            cachedAnalytics = Self.computeAnalytics(records: appState.pomodoroRecords, tasks: appState.currentSemesterPomodoroTasks)
        }
    }

    // MARK: - Metric Box Component

    private func metricBox(title: String, value: String, unit: String, subtitle: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(color)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(color.opacity(0.8))
                }
            }

            Text(subtitle)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .classFlowCard(cornerRadius: 14, padding: 15)
    }
}
